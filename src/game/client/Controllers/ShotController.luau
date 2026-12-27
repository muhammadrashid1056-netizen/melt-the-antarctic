--!strict
-- ShotController: what weapons that fire something look like (ToolConfig.IsShot): the rocket and its stars, the drill's bolt,
-- lightning, the gush of lava and the falling sun. Your own shot starts at once (ToolHitEffects.Show); everyone else's, and what only the
-- server knows (where sparks and lightning go), comes with ShotFired. Only looks and sound: ShotService breaks the ice.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local BoltEffects = require(script.Parent.BoltEffects)
local CameraController = require(script.Parent.CameraController)
local CrackController = require(script.Parent.CrackController)
local CrystalEffects = require(script.Parent.CrystalEffects)
local FireEffects = require(script.Parent.FireEffects)
local IceBreakController = require(script.Parent.IceBreakController)
local LavaEffects = require(script.Parent.LavaEffects)
local LobEffects = require(script.Parent.LobEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local ShotController = {}

local player = Players.LocalPlayer
local random = Random.new()
type Look = WeaponLookConfig.Form

local sparkSpots: { [Player]: { Vector3 } } = {} -- from the server, while a rocket still flies
local detonateRemote: RemoteEvent

-- The surface at a spot, seen from the `eye`.
local function getNormal(point: Vector3, eye: Vector3): Vector3
	local way = eye - point
	return if way.Magnitude > 0.1 then (way.Unit + Vector3.yAxis * 0.5).Unit else Vector3.yAxis
end

local function breakIce(point: Vector3, eye: Vector3, size: number)
	CrackController.Hit(point, eye, true)
	IceBreakController.Chip(point, eye, math.round(3 + size * 0.2))
	IceBreakController.Shatter(point, math.round(2 + size * 0.25))
	MeltEffectsController.Burst(point)
end

local function shake(owner: Player, point: Vector3, studs: number, seconds: number)
	local far = (point - workspace.CurrentCamera.CFrame.Position).Magnitude
	CameraController.Shake(studs * (if owner == player then 1 else 0.6) * math.clamp(1.3 - far / 140, 0, 1), seconds)
end

-- Fire, smoke and sparks out of the barrel. `size`: studs.
local function muzzle(owner: Player, tip: Vector3, point: Vector3, size: number, look: Look, smoke: number)
	local way = point - tip
	way = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	FireEffects.Burst(tip + way * 0.4, way, { Fire = 14, Smoke = smoke, Sparks = 22, Size = size, Speed = size * 13, Spread = 13, Seconds = 0.24, Front = 0.3 }, look)
	FireEffects.Light(tip + way, look, 22, 0.2)
	SoundController.Play("Muzzle", tip)
	shake(owner, tip, 0.1 * size, 0.32)
end

-- Something heavy goes into the ice: pieces of it are thrown back at you.
local function smash(point: Vector3, eye: Vector3, size: number, pieces: number, force: number)
	breakIce(point, eye, size)
	local back = eye - point
	back = if back.Magnitude > 0.1 then back.Unit else Vector3.yAxis
	IceBreakController.Blast(point + back * 1.5, Vector3.one * size * 0.3, (back * 0.6 + Vector3.yAxis) * force, pieces)
end

-- Firework ---------------------------------------------------------------------------------------------------------------

local function fireRocket(owner: Player, tool: ToolConfig.Tool, form: number, eye: Vector3, tip: Vector3, point: Vector3)
	local lob, spread = tool.Lob :: ToolConfig.Lob, tool.Spread :: ToolConfig.Spread
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	local colors = WeaponLookConfig.Sparks[form]
	sparkSpots[owner] = nil
	SoundController.Play("RocketLaunch", tip)
	muzzle(owner, tip, point, 2.4, WeaponLookConfig.Fire, 9)
	LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), { Model = "Rocket", Size = 2.4, Height = lob.Height, Look = WeaponLookConfig.Fire, Burning = 1.5, Smoky = true }, function()
		local normal = getNormal(point, eye)
		local spots = sparkSpots[owner]
		if not spots then
			-- The server's answer isn't here yet: any ring will do.
			spots = { point }
			local frame = CFrame.lookAlong(point, normal)
			for index = 1, spread.Sparks[form] - 1 do
				local turn = index / (spread.Sparks[form] - 1) * math.pi * 2
				spots[index + 1] = point + (frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)) * spread.Away
			end
		end
		sparkSpots[owner] = nil
		local function pop(index: number, spot: Vector3)
			local middle = index == 1
			local color, other = colors[(index - 1) % #colors + 1], colors[index % #colors + 1]
			local size = radius * (if middle then 1 else spread.Radius)
			FireEffects.Firework(spot + normal, normal, size * (if middle then 1.5 else 1.15), color, other, if middle then 230 else 75)
			FireEffects.Burst(spot + normal, normal, { Fire = if middle then 16 else 6, Smoke = if middle then 7 else 2, Size = size * 0.55, Speed = size * 1.6, Spread = 75, Seconds = 0.42 }, if middle then WeaponLookConfig.Fire else color)
			smash(spot, eye, size, if middle then 12 else 5, 26)
			SoundController.Play(if middle then "RocketBurst" else "SparkPop", spot)
			if form >= 3 then
				task.delay(0.3 + random:NextNumber(0, 0.15), function()
					local near = spot + normal * 2 + random:NextUnitVector() * 3
					FireEffects.Firework(near, normal, size * 0.55, other, color, 16)
					SoundController.Play("SparkCrackle", near)
				end)
			end
			shake(owner, spot, if middle then 0.3 else 0.07, if middle then 0.45 else 0.18)
		end
		for index, spot in spots do
			if index == 1 then
				pop(1, spot)
			else
				local color = colors[(index - 1) % #colors + 1]
				LobEffects.Throw(point + normal * 1.5, spot, ToolConfig.GetSparkSeconds(spread, index), { Model = "Comet", Size = 0.8, Height = 4, Look = color, Burning = 1.1 }, function()
					pop(index, spot)
				end)
			end
		end
	end)
end

-- Plasma -----------------------------------------------------------------------------------------------------------------

local function firePlasma(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	SoundController.Play("PlasmaBolt", tip)
	muzzle(owner, tip, point, 2.2, look, 5)
	local heading = if (point - eye).Magnitude > 0.1 then (point - eye).Unit else Vector3.zAxis
	local mouth: Vector3? = nil -- where it went in
	LobEffects.Shoot(owner, tool.Shot :: ToolConfig.Shot, eye, tip, point, look, form, function(place, from)
		-- Into the ice, or out of it on the other side. The first time it hits like a truck.
		local first = mouth == nil
		mouth = mouth or place
		local out = from - place
		FireEffects.Burst(place, out, { Fire = if first then 40 else 8, Smoke = if first then 6 else 2, Sparks = if first then 80 else 14, Size = if first then 8 else 3.5, Speed = if first then 62 else 34, Spread = 65, Seconds = if first then 0.5 else 0.38 }, look)
		smash(place, from, 11, if first then 24 else 5, if first then 46 else 20)
		SoundController.Play("MeltHit", place)
		if first then
			FireEffects.Light(place + out, look, 40, 0.35)
			LobEffects.Ring(place, if out.Magnitude > 0.1 then out.Unit else -heading, 11, look.Color, form)
			SoundController.Play("Crash", place, 0.4)
			shake(owner, place, 0.38, 0.4)
		end
	end, function(place, blast)
		local radius = blast or 6
		FireEffects.Burst(place, -heading, { Fire = if blast then 44 else 14, Smoke = if blast then 12 else 4, Sparks = if blast then 80 else 20, Size = radius * 0.55, Speed = radius * 3.4, Spread = 180, Seconds = if blast then 0.6 else 0.35 }, look)
		MeltEffectsController.Burst(place)
		if blast then
			FireEffects.Light(place, look, 55, 0.6)
			LobEffects.Ring(place, heading, radius * 1.1, look.Color, form)
			if form >= 4 then
				LobEffects.Ring(place, Vector3.xAxis, radius, look.Core, form)
				LobEffects.Ring(place, Vector3.zAxis, radius, look.Core, form)
			end
			IceBreakController.Shatter(place, 12)
			IceBreakController.Blast(place, Vector3.one * radius * 0.35, -heading * 22 + Vector3.yAxis * 34, 22)
			SoundController.Play("Blast", place)
			SoundController.Play("Crash", place, 0.6)
			shake(owner, place, 0.45, 0.6)
			if mouth and (mouth - place).Magnitude > radius then
				-- The blast comes back out of the tunnel.
				local hole = mouth
				task.delay((hole - place).Magnitude / 420, function()
					FireEffects.Burst(hole, -heading, { Fire = 34, Smoke = 10, Sparks = 70, Size = 9, Speed = 95, Spread = 16, Seconds = 0.55 }, look)
					FireEffects.Light(hole - heading * 4, look, 50, 0.5)
					IceBreakController.Blast(hole - heading * 2, Vector3.one * 5, -heading * 46 + Vector3.yAxis * 16, 14)
				end)
			end
		end
	end)
end

-- Lightning --------------------------------------------------------------------------------------------------------------

local function strikeChain(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, spots: { Vector3 })
	local chain = tool.Chain :: ToolConfig.Chain
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	for index, spot in spots do
		-- As the ice breaks.
		task.delay(ToolConfig.ShowSeconds + (index - 1) * chain.Step, function()
			local from = if index == 1 then tip else spots[index - 1]
			BoltEffects.Strike(from, spot, (if form >= 2 then 0.32 else 0.22) * (1 - 0.08 * index), look.Color, look.Core, 0.24)
			local normal = getNormal(spot, eye)
			CrystalEffects.Star(spot, normal, radius * 0.7, look.Color, look.Core, 6)
			CrystalEffects.Shards(spot, normal, 5, look.Color, look.Core, 1.5)
			breakIce(spot, eye, radius)
			SoundController.Play(if index == 1 then "Zap" else "ZapJump", spot)
			if index == 1 then
				shake(owner, spot, 0.09, 0.2)
			end
		end)
	end
end

-- Lava -------------------------------------------------------------------------------------------------------------------

local function fireLava(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	local flow = tool.Flow :: ToolConfig.Flow
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	SoundController.Play("LavaShot", tip)
	muzzle(owner, tip, point, 2, look, 6)
	LavaEffects.Pour(flow, eye, tip, point, function()
		local normal = getNormal(point, eye)
		LavaEffects.Splash(point, normal, radius)
		FireEffects.Burst(point + normal * 2, normal, { Fire = 30, Smoke = 14, Sparks = if form >= 3 then 70 else 40, Size = radius * 0.28, Speed = radius * 2.6, Spread = 70, Seconds = 0.55 }, look)
		FireEffects.Light(point + normal * 4, look, 55, 0.9)
		smash(point, eye, radius, 18, 32)
		SoundController.Play("Blast", point)
		SoundController.Play("Crash", point, 0.5)
		shake(owner, point, 0.42, 0.7)
	end, function(place)
		MeltEffectsController.Burst(place)
		-- Once the hole is there.
		task.delay(0.3, LavaEffects.Pool, place, radius * 0.5, if form >= 4 then 6.5 else 4.5, if form >= 4 then 12 else 6)
	end)
end

-- The sun ----------------------------------------------------------------------------------------------------------------

local function sunrise(color: Color3)
	if game:GetService("GuiService").ReducedMotionEnabled then
		return
	end
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "Sunrise"
	tint.Parent = Lighting
	local up = TweenService:Create(tint, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { TintColor = Color3.new(1, 1, 1):Lerp(color, 0.35), Brightness = 0.03 })
	up.Completed:Once(function()
		local down = TweenService:Create(tint, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { TintColor = Color3.new(1, 1, 1), Brightness = 0 })
		down.Completed:Once(function()
			tint:Destroy()
		end)
		down:Play()
	end)
	up:Play()
end

local function dropSun(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	local fall = tool.Fall :: ToolConfig.Fall
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	SoundController.Play("SunCall", tip)
	LobEffects.Ring(point + Vector3.yAxis, Vector3.yAxis, radius * 0.55, look.Color, form, fall.Seconds)
	if form >= 3 then
		task.delay(fall.Seconds * 0.55, LobEffects.Ring, point + Vector3.yAxis, Vector3.yAxis, radius, look.Core, 4)
	end
	LobEffects.DropSun(point, fall, look, form, function()
		LobEffects.Blast(point, Vector3.yAxis, radius * 0.8, look)
		LobEffects.Ring(point, Vector3.yAxis, radius, look.Color, 4)
		breakIce(point, eye, radius)
		IceBreakController.Blast(point, Vector3.one * radius * 0.35, Vector3.new(0, 34, 0), 12)
		SoundController.Play("Blast", point)
		SoundController.Play("Crash", point, 0.7)
		shake(owner, point, 0.3, 0.7)
		if form >= 4 then
			sunrise(look.Color)
		end
	end)
end

-- One shot of any of them. `eye`: where the player looks from. `tip`: the tool's tip.
function ShotController.Fire(owner: Player, tool: ToolConfig.Tool, eye: Vector3, tip: Vector3, point: Vector3)
	local form = ToolConfig.GetPlayerForm(owner, tool.Id)
	local look = WeaponLookConfig.Get(tool.Id, form, tool.FlameColor)
	if tool.Spread then
		fireRocket(owner, tool, form, eye, tip, point)
	elseif tool.Flow then
		fireLava(owner, tool, form, look, eye, tip, point)
	elseif tool.Shot then
		firePlasma(owner, tool, form, look, eye, tip, point)
	elseif tool.Fall then
		dropSun(owner, tool, form, look, eye, tip, point)
	end
	-- Lightning waits for the server, which chooses where it jumps.
end

-- Sets off your own drill shot on its way. Returns false if there is none.
function ShotController.SetOff(tool: ToolConfig.Tool): boolean
	local shot = tool.Shot
	if not shot or not LobEffects.IsFlying(player) then
		return false
	end
	detonateRemote:FireServer()
	LobEffects.SetOff(player, math.min(player:GetNetworkPing(), ToolConfig.MostPing) + ToolConfig.ShowSeconds + ToolConfig.CutSeconds, shot.Blast)
	return true
end

-- `getTip(player)`: the tip of a player's tool, for the ones that start late.
function ShotController.Start(getTip: (Player) -> Vector3?)
	LavaEffects.Preload()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	detonateRemote = remotes:WaitForChild("Detonate") :: RemoteEvent;
	(remotes:WaitForChild("ShotFired") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, toolId: string, eye: Vector3, point: Vector3, spots: { Vector3 }?)
		local tool = ToolConfig.Tools[toolId]
		if not owner or not tool then
			return
		end
		local tip = getTip(owner) or eye
		if tool.Chain then
			local form = ToolConfig.GetPlayerForm(owner, toolId)
			strikeChain(owner, tool, form, WeaponLookConfig.Get(toolId, form, tool.FlameColor), eye, tip, spots or { point })
			return
		end
		if owner ~= player then
			ShotController.Fire(owner, tool, eye, tip, point)
		end
		if tool.Spread then
			sparkSpots[owner] = spots
		end
	end);
	(remotes:WaitForChild("ShotStopped") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, place: Vector3, blast: number?)
		if owner then
			LobEffects.Stop(owner, place, blast)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner)
		sparkSpots[owner] = nil
	end)
end

return ShotController
