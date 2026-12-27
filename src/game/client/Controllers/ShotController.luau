--!strict
-- ShotController: what weapons that fire something look like (ToolConfig.IsShot): the rocket and its sparks, the drill's bolt,
-- lightning, the lava bomb and the falling sun. Your own shot starts at once (ToolHitEffects.Show); everyone else's, and what only the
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
local IceBreakController = require(script.Parent.IceBreakController)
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

-- Firework ---------------------------------------------------------------------------------------------------------------

local function fireRocket(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	local lob, spread = tool.Lob :: ToolConfig.Lob, tool.Spread :: ToolConfig.Spread
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	local colors = WeaponLookConfig.Sparks[form]
	sparkSpots[owner] = nil
	SoundController.Play("RocketLaunch", tip)
	LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), { Model = "Rocket", Size = 2.1, Height = lob.Height, Look = WeaponLookConfig.Fire }, function()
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
			local color = colors[(index - 1) % #colors + 1]
			LobEffects.Blast(spot, normal, radius * 0.8, color, true)
			LobEffects.Ring(spot, normal, radius * 0.7, color.Color, form)
			breakIce(spot, eye, radius)
			SoundController.Play(if index == 1 then "RocketBurst" else "SparkPop", spot)
			if form >= 3 then
				task.delay(0.28 + random:NextNumber(0, 0.12), function()
					local near = spot + normal * 2 + random:NextUnitVector() * 2.5
					CrystalEffects.Star(near, normal, radius * 0.4, color.Color, color.Core, 6)
					CrystalEffects.Shards(near, normal, 6, color.Color, color.Core, 1.6)
					SoundController.Play("SparkCrackle", near)
				end)
			end
		end
		shake(owner, point, 0.12, 0.3)
		for index, spot in spots do
			if index == 1 then
				pop(1, spot)
			else
				local color = colors[(index - 1) % #colors + 1]
				LobEffects.Throw(point + normal * 1.5, spot, spread.Seconds, { Model = "Comet", Size = 0.9, Height = 3, Look = color, Tail = 3 }, function()
					pop(index, spot)
				end)
			end
		end
	end)
end

-- Plasma -----------------------------------------------------------------------------------------------------------------

local function firePlasma(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	SoundController.Play("PlasmaBolt", tip)
	LobEffects.Shoot(owner, tool.Shot :: ToolConfig.Shot, eye, tip, point, look, form, function(place, from)
		-- Into the ice, or out of it on the other side.
		MeltEffectsController.Burst(place)
		IceBreakController.Chip(place, from, 6)
		CrackController.Hit(place, from, true)
		CrystalEffects.Star(place, (from - place).Unit, 5, look.Color, look.Core)
		SoundController.Play("MeltHit", place)
	end, function(place, blast)
		local radius = blast or 5
		LobEffects.Blast(place, Vector3.yAxis, radius, look, true)
		MeltEffectsController.Burst(place)
		if blast then
			CrystalEffects.Star(place, -Vector3.yAxis, radius * 0.7, look.Color, look.Core, if form >= 4 then 14 else 7)
			LobEffects.Ring(place, Vector3.yAxis, radius, look.Color, form)
			if form >= 4 then
				LobEffects.Ring(place, Vector3.xAxis, radius, look.Core, form)
				LobEffects.Ring(place, Vector3.zAxis, radius, look.Core, form)
			end
			IceBreakController.Shatter(place, 9)
			SoundController.Play("Blast", place)
			shake(owner, place, 0.14, 0.32)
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
	local lob = tool.Lob :: ToolConfig.Lob
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	SoundController.Play("LavaShot", tip)
	LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), { Model = "Comet", Size = lob.Size, Height = lob.Height, Look = look, Embers = form >= 3, Tail = 1.5 }, function()
		local normal = getNormal(point, eye)
		LobEffects.Blast(point, normal, radius * 0.85, look)
		LobEffects.Ring(point, normal, radius * 0.9, look.Color, form)
		breakIce(point, eye, radius)
		SoundController.Play("Blast", point)
		shake(owner, point, 0.2, 0.4)
		if form >= 4 then
			-- The crater bubbles for a moment.
			for index = 1, 9 do
				task.delay(0.25 + index * 0.16, function()
					local spot = point - normal * radius * 0.35 + Vector3.new(random:NextNumber(-0.5, 0.5), random:NextNumber(-0.2, 0.1), random:NextNumber(-0.5, 0.5)) * radius
					CrystalEffects.Flames(spot, Vector3.yAxis, 2.6, look.Color, look.Core, look.Tail)
					CrystalEffects.Drops(spot, Vector3.yAxis, 2, 0.5, look.Color, look.Tail)
				end)
			end
		end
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
		fireRocket(owner, tool, form, look, eye, tip, point)
	elseif tool.Lob then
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
