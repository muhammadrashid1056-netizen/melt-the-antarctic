--!strict
-- ShotController: what weapons that fire something look like (ToolConfig.IsShot): the rocket and its stars, the plasma drill,
-- the gush of lava and the falling sun. Your own shot starts at once (ToolHitEffects.Show); everyone else's, and what only the
-- server knows (where sparks go), comes with ShotFired. Only looks and sound: ShotService breaks the ice.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local SunfallConfig = require(Shared.Config.SunfallConfig)
local ViewConfig = require(Shared.Config.ViewConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ShotPath = require(Shared.Util.ShotPath)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local BoltEffects = require(script.Parent.BoltEffects)
local CameraController = require(script.Parent.CameraController)
local CrackController = require(script.Parent.CrackController)
local DrillEffects = require(script.Parent.DrillEffects)
local FireEffects = require(script.Parent.FireEffects)
local HapticController = require(script.Parent.HapticController)
local IceBreakController = require(script.Parent.IceBreakController)
local ImpactFrame = require(script.Parent.ImpactFrame)
local LavaEffects = require(script.Parent.LavaEffects)
local LobEffects = require(script.Parent.LobEffects)
local MarkEffects = require(script.Parent.MarkEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)
local SunfallEffects = require(script.Parent.SunfallEffects)

local ShotController = {}

local player = Players.LocalPlayer
local random = Random.new()
type Look = WeaponLookConfig.Form

local sparkSpots: { [Player]: { Vector3 } } = {} -- from the server, while a rocket still flies
local growRemote: RemoteEvent
-- Stars of the Sunfall Staff that still fall. Players whose stars have merged share one.
export type Sky = { Owner: Player, Point: Vector3, Radius: number, LandsAt: number, Count: number, Star: SunfallEffects.Falling, Settle: () -> () }
local skies: { [Player]: Sky } = {}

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

local function shake(owner: Player, point: Vector3, studs: number, seconds: number, barrel: boolean?)
	local far = (point - workspace.CurrentCamera.CFrame.Position).Magnitude
	if owner == player and not barrel then -- a shot has its own (HapticConfig.Shots)
		HapticController.Blast(studs * math.clamp(1.3 - far / 140, 0, 1), seconds)
	end
	CameraController.Shake(studs * (if owner == player then 1 else 0.6) * math.clamp(1.3 - far / 140, 0, 1), seconds)
end

-- Fire, smoke and sparks out of the barrel. `size`: studs.
local function muzzle(owner: Player, tip: Vector3, point: Vector3, size: number, look: Look, smoke: number, sound: string)
	local way = point - tip
	way = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	FireEffects.Burst(tip + way * 0.4, way, { Fire = 14, Smoke = smoke, Sparks = 22, Size = size, Speed = size * 13, Spread = 13, Seconds = 0.24, Front = 0.3 }, look)
	FireEffects.Light(tip + way, look, 22, 0.2)
	SoundController.Play(sound, tip)
	shake(owner, tip, 0.1 * size, 0.32, true)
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
	local icy = ShotPath.IsIceNear(point, radius) -- now: once it is there the ice may be gone already
	sparkSpots[owner] = nil
	SoundController.Play("RocketLaunch", tip)
	muzzle(owner, tip, point, 2.4, WeaponLookConfig.Fire, 9, "RocketThump")
	-- A shower of sparks out of the tube, in gold and in the rocket's own colours.
	local out = point - tip
	for index, look in { WeaponLookConfig.Gold, colors[random:NextInteger(1, #colors)] } do
		FireEffects.Burst(tip, out, { Sparks = if index == 1 then 80 else 45, Size = 2.2, Speed = 24, Spread = 20 + index * 12, Seconds = 0.3, Front = 0.4 }, look)
	end
	LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), { Model = "Rocket", Size = 4.2, Height = lob.Height, Look = WeaponLookConfig.Gold, Sparkle = colors[#colors], Smoky = true, Form = form }, function()
		local normal = getNormal(point, eye)
		local spots = sparkSpots[owner]
		if not spots then
			-- The server's answer isn't here yet: any places will do.
			spots = { point }
			local frame = CFrame.lookAlong(point, normal)
			for index = 2, spread.Sparks[form] do
				local turn = random:NextNumber(0, math.pi * 2)
				spots[index] = point + (frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)) * spread.Away * random:NextNumber(0.5, 1.25)
			end
		end
		sparkSpots[owner] = nil
		-- The rocket itself only cracks open: a soft glow and drifting grains. The show is the small rockets it throws out.
		local heart = point + normal
		FireEffects.Crackle(heart, radius * 1.3, { WeaponLookConfig.Gold, colors[1], colors[2] }, 90)
		FireEffects.Light(heart + normal * 2, WeaponLookConfig.Fire, 28, 0.3)
		if icy then
			smash(point, eye, radius, 12, 26)
			MarkEffects.Scatter("Scorch", point, normal, radius, 8)
		end
		SoundController.Play("RocketBurst", point)
		shake(owner, point, 0.2, 0.35)

		local size = radius * spread.Radius
		local function pop(index: number, spot: Vector3, ice: boolean)
			local color, other = colors[(index - 1) % #colors + 1], colors[index % #colors + 1]
			-- Small: a crackle of grains in its own colour, never one big flower.
			FireEffects.Crackle(spot + normal, 6.5, { color }, if #spots > 12 then 34 else 46)
			if ice then
				smash(spot, eye, size, if #spots > 12 then 3 else 5, 26)
				MarkEffects.Scatter("Scorch", spot, normal, size, 2)
			end
			SoundController.Play("SparkPop", spot)
			if form >= 3 then
				task.delay(0.3 + random:NextNumber(0, 0.15), function()
					local near = spot + normal * 2 + random:NextUnitVector() * 3
					FireEffects.Crackle(near, 4, { other }, 14)
					SoundController.Play("SparkCrackle", near)
				end)
			end
			shake(owner, spot, 0.06, 0.18)
		end
		local first = point + normal * 1.5
		for index = 2, #spots do
			local spot = spots[index]
			local color = colors[(index - 1) % #colors + 1]
			local ice = ShotPath.IsIceNear(spot, size)
			-- Out to any side but into the ice, and then round to where it lands.
			local out = random:NextUnitVector()
			if out:Dot(normal) < 0 then
				out -= normal * out:Dot(normal) * 2
			end
			local bow = first + (out + normal * 0.25).Unit * spread.Away * random:NextNumber(0.6, 1.3)
			LobEffects.Throw(first, spot, ToolConfig.GetSparkSeconds(spread, index), { Model = "Rocket", Size = random:NextNumber(2.8, 3.6), Height = 0, Bow = bow, Look = color, Tint = color, Sparkle = color, Line = 0.55, Form = form }, function()
				pop(index, spot, ice)
			end)
		end
	end)
end

-- Plasma -----------------------------------------------------------------------------------------------------------------

local function fireDrill(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	muzzle(owner, tip, point, 2.4, look, 5, "DrillLaunch")
	local entered = false
	DrillEffects.Launch(owner, tool.Shot :: ToolConfig.Shot, eye, tip, point, look, form, {
		Crossed = function(place, from, size)
			-- Into the ice, or out of it on the other side. The first time it hits like a truck.
			local first = not entered
			entered = true
			local out = from - place
			FireEffects.Burst(place, out, { Fire = if first then 34 else 14, Smoke = 5, Sparks = if first then 80 else 40, Size = size * 1.5 + 2, Speed = 50 + size * 2, Spread = 65, Seconds = 0.45 }, look)
			smash(place, from, size * 2 + 4, if first then 22 else 14, if first then 44 else 34)
			SoundController.Play("MeltHit", place)
			local shot = tool.Shot :: ToolConfig.Shot
			MarkEffects.Scatter("Drill", place, if out.Magnitude > 0.1 then out.Unit else Vector3.yAxis, if size > shot.Size * 2 then shot.GrowRadius else MeltConfig.GetBrush(tool.Id, form).Radius, 16, look.Color)
			LobEffects.Ring(place, if out.Magnitude > 0.1 then out.Unit else Vector3.yAxis, size * 1.6 + 4, look.Color, form)
			if first then
				FireEffects.Light(place + out, look, 40, 0.35)
				SoundController.Play("Crash", place, 0.4)
				shake(owner, place, 0.34, 0.4)
			end
		end,
		Grinding = function(place, from, size)
			-- It throws the ice back past itself.
			local back = (from - place).Unit
			IceBreakController.Blast(place, Vector3.one * size * 0.35, back * (20 + size * 1.5) + Vector3.yAxis * 10, if size > 8 then 5 else 3)
			FireEffects.Burst(place, back, { Sparks = if size > 8 then 26 else 12, Size = size * 0.5 + 1, Speed = 26 + size * 1.6, Spread = 60, Seconds = 0.4 }, look)
			SoundController.Play("MeltHit", place)
			shake(owner, place, 0.035 + size * 0.007, 0.2)
		end,
		Grown = function(model, larger, place, way, size)
			local own = owner == player
			SoundController.Play("Zap", place)
			-- Thrown back past you, so that the drill itself stays in sight.
			FireEffects.Burst(place - way * size * 0.5, -way, { Fire = 34, Smoke = 5, Sparks = 150, Size = size * 0.4, Speed = size * 6, Spread = 78, Seconds = 0.42 }, look)
			FireEffects.Light(place, look, 55, 0.7)
			for index = 0, 2 do
				task.delay(index * 0.045, LobEffects.Ring, place - way * size * (0.7 * index - 0.5), way, size * (1.7 - 0.3 * index), if index == 0 then look.Core else look.Color, 4)
			end
			-- Lightning that breaks out of it to all sides.
			local frame = CFrame.lookAlong(place, way)
			for index = 1, 9 do
				local turn = index / 9 * math.pi * 2 + random:NextNumber(-0.25, 0.25)
				local out = frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)
				BoltEffects.Strike(place + out * size * 0.4, place + out * size * random:NextNumber(0.95, 1.5) - way * size * random:NextNumber(0, 0.5), size * 0.012, look.Color, look.Core, 0.24 + random:NextNumber(0, 0.14))
			end
			-- Only you see the impact frame of your own drill. The rest starts in the same frame, not after it.
			if own then
				ImpactFrame.Show(model, size * 0.7, larger)
			end
			SoundController.Play("PlasmaGrow", place)
			SoundController.Play("Crash", place, 0.45)
			shake(owner, place, 0.6, 0.6)
			if own then
				CameraController.Kick(2.6)
				CameraController.Widen(ViewConfig.Impact.Widen)
				task.delay(ViewConfig.Impact.Seconds, CameraController.Widen, 0)
			end
		end,
		Ended = function(place, way, size, big)
			local radius = if big then size * 0.9 else size * 2
			FireEffects.Burst(place, Vector3.yAxis, { Fire = if big then 50 else 26, Smoke = if big then 14 else 7, Sparks = if big then 120 else 60, Size = radius * 0.6, Speed = radius * 3.6, Spread = 85, Seconds = 0.6 }, look)
			FireEffects.Light(place + Vector3.yAxis * 4, look, 55, 0.6)
			LobEffects.Ring(place + Vector3.yAxis, Vector3.yAxis, radius * 1.7, look.Color, form)
			if form >= 4 then
				LobEffects.Ring(place + Vector3.yAxis, Vector3.xAxis, radius * 1.3, look.Core, form)
				LobEffects.Ring(place + Vector3.yAxis, Vector3.zAxis, radius * 1.3, look.Core, form)
			end
			if ShotPath.IsIceNear(place, radius * 1.2) then
				MeltEffectsController.Burst(place)
				IceBreakController.Shatter(place, if big then 14 else 7)
				IceBreakController.Blast(place, Vector3.one * radius * 0.4, -way * 16 + Vector3.yAxis * 36, if big then 24 else 12)
			end
			SoundController.Play("Blast", place)
			SoundController.Play("Crash", place, if big then 0.8 else 0.4)
			shake(owner, place, if big then 0.55 else 0.3, 0.6)
		end,
	})
end

-- Lava -------------------------------------------------------------------------------------------------------------------

-- `air`: aimed at nothing: it falls to the ground somewhere.
local function fireLava(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3, air: boolean)
	local flow = tool.Flow :: ToolConfig.Flow
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	local icy = not air and ShotPath.IsIceNear(point, radius)
	SoundController.Play("LavaShot", tip)
	muzzle(owner, tip, point, 2, look, 6, "LavaThump")
	LavaEffects.Pour(flow, eye, tip, point, air, look, function(point)
		local normal = getNormal(point, eye)
		LavaEffects.Splash(point, normal, radius)
		FireEffects.Burst(point + normal * 2, normal, { Fire = 30, Smoke = 14, Sparks = if form >= 3 then 70 else 40, Size = radius * 0.28, Speed = radius * 2.6, Spread = 70, Seconds = 0.55 }, look)
		FireEffects.Light(point + normal * 4, look, 55, 0.9)
		icy = icy or ShotPath.IsIceNear(point, radius)
		if icy then
			smash(point, eye, radius, 18, 32)
			MarkEffects.Scatter("Lava", point, normal, radius, 10)
		end
		LavaEffects.Seep(point, eye, radius)
		SoundController.Play("LavaSplat", point)
		SoundController.Play("Vent", point, 1.6)
		SoundController.Play("Blast", point, 0.55)
		shake(owner, point, 0.42, 0.7)
	end, function(place)
		if icy then
			MeltEffectsController.Burst(place)
		end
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

-- The Sunfall Staff's star. Its owner watches from above (SunfallController).
local function dropSun(owner: Player, tool: ToolConfig.Tool, form: number, look: Look, eye: Vector3, tip: Vector3, point: Vector3)
	local fall = tool.Fall :: ToolConfig.Fall
	local radius = MeltConfig.GetBrush(tool.Id, form).Radius
	local icy = ShotPath.IsIceNear(point, radius)
	local ahead = (point - eye) * Vector3.new(1, 0, 1)
	ahead = if ahead.Magnitude > 0.5 then ahead.Unit else Vector3.zAxis
	SoundController.Play("SunCall", tip)
	if owner ~= player then
		LobEffects.Ring(point + Vector3.yAxis, Vector3.yAxis, radius * 0.55, look.Color, form, fall.Seconds)
	end
	local sky: Sky
	local star_ = SunfallEffects.Drop(point, ahead, fall, look, form, function(star)
		local mine = skies[player] == sky
		radius = sky.Radius
		for other, theirs in skies do
			if theirs == sky then
				skies[other] = nil
			end
		end
		if mine then
			-- Two drawings, one after the other, while the land breaks.
			ImpactFrame.Show(star, fall.Size * 2.4, 1.3, 2)
			HapticController.Blast(0.6, 0.8)
			CameraController.Shake(if CameraController.IsCutscene() then 2.4 else 0.8, 0.9)
		else
			shake(owner, point, 0.5, 0.8)
		end
		SunfallEffects.Land(point, radius, look, form)
		if icy then
			breakIce(point, eye, radius)
			IceBreakController.Blast(point, Vector3.one * radius * 0.4, Vector3.new(0, 46, 0), 18)
		end
		SoundController.Play("StarLand", point)
		SoundController.Play("Crash", point, 0.7)
		if form >= 4 or sky.Count > 1 then
			sunrise(look.Color)
		end
	end)
	sky = { Owner = owner, Point = point, Radius = radius, LandsAt = os.clock() + fall.Seconds, Count = 1, Star = star_, Settle = SunfallEffects.Gather(point, radius, look, fall.Seconds) }
	skies[owner] = sky
end

-- `joiner`'s star flies into the one of `lead`.
local function mergeStars(lead: Player, joiner: Player, from: Vector3, count: number, radius: number)
	local tool = ToolConfig.Get(SunfallConfig.Id)
	local fall = tool.Fall :: ToolConfig.Fall
	local sky = skies[lead]
	if not sky then
		return
	end
	local form = ToolConfig.GetPlayerForm(joiner, tool.Id)
	local look = WeaponLookConfig.Get(tool.Id, form, tool.FlameColor)
	local own = if joiner ~= lead then skies[joiner] else nil
	if own == sky then
		return
	end
	if own then
		own.Settle()
	end
	local star = if own then own.Star else SunfallEffects.Drop(from, -workspace.CurrentCamera.CFrame.RightVector, fall, look, form, function() end)
	skies[joiner] = sky
	sky.Count, sky.Radius = count, radius
	local left = sky.LandsAt - os.clock()
	star:Merge(sky.Star, math.clamp(left * 0.7, 0.3, 1.7), function()
		local size = fall.Size * (1 + SunfallConfig.Party.Swell * (count - 1))
		sky.Star:Swell(size / fall.Size)
		SunfallEffects.Meet(function()
			return sky.Star.At
		end, size, look)
		SoundController.Play("StarsMeet", sky.Star.At)
		if skies[player] == sky then
			HapticController.Blast(0.4, 0.4)
			CameraController.Shake(0.5, 0.5)
		end
	end)
	if left > 1.2 then
		SunfallEffects.Gather(sky.Point, radius, look, left)
	end
end

-- The star you called down, or the one it has joined.
function ShotController.GetStar(owner: Player): Sky?
	return skies[owner]
end

-- Someone else's star that yours would join if you struck `place` now.
function ShotController.FindStar(place: Vector3): Sky?
	for _, sky in skies do
		local first = MeltConfig.GetBrush(SunfallConfig.Id, ToolConfig.GetPlayerForm(sky.Owner, SunfallConfig.Id)).Radius
		if sky.Owner ~= player and sky.LandsAt - os.clock() > SunfallConfig.Party.Least + 0.15 and SunfallConfig.IsNear(sky.Point, first, place) then
			return sky
		end
	end
	return nil
end

-- One shot of any of them. `eye`: where the player looks from. `tip`: the tool's tip.
function ShotController.Fire(owner: Player, tool: ToolConfig.Tool, eye: Vector3, tip: Vector3, point: Vector3, air: boolean)
	local form = ToolConfig.GetPlayerForm(owner, tool.Id)
	local look = WeaponLookConfig.Get(tool.Id, form, tool.FlameColor)
	if tool.Spread then
		fireRocket(owner, tool, form, eye, tip, point)
	elseif tool.Flow then
		fireLava(owner, tool, form, look, eye, tip, point, air)
	elseif tool.Shot then
		fireDrill(owner, tool, form, look, eye, tip, point)
	elseif tool.Fall then
		dropSun(owner, tool, form, look, eye, tip, point)
	end
end

-- Makes your own drill swell up on its way. Returns false if there is none that can.
function ShotController.Grow(tool: ToolConfig.Tool): boolean
	if not tool.Shot or not DrillEffects.CanGrow(player) then
		return false
	end
	growRemote:FireServer()
	DrillEffects.Grow(player)
	return true
end

-- `getTip(player)`: the tip of a player's tool, for the ones that start late.
function ShotController.Start(getTip: (Player) -> Vector3?)
	LavaEffects.Preload()
	ImpactFrame.Preload()
	FireEffects.Preload()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	growRemote = remotes:WaitForChild("GrowShot") :: RemoteEvent;
	(remotes:WaitForChild("ShotFired") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, toolId: string, eye: Vector3, point: Vector3, spots: { Vector3 }?, air: boolean?)
		local tool = ToolConfig.Tools[toolId]
		if not owner or not tool then
			return
		end
		local tip = getTip(owner) or eye
		if owner ~= player then
			ShotController.Fire(owner, tool, eye, tip, point, air == true)
		end
		if tool.Spread then
			sparkSpots[owner] = spots
		end
	end);
	(remotes:WaitForChild("StarsMerged") :: RemoteEvent).OnClientEvent:Connect(function(lead: Player, joiner: Player, from: Vector3, count: number, radius: number)
		if lead and joiner then
			mergeStars(lead, joiner, from, count, radius)
		end
	end);
	(remotes:WaitForChild("ShotGrew") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player)
		if owner and owner ~= player then
			DrillEffects.Grow(owner)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner)
		sparkSpots[owner], skies[owner] = nil, nil
	end)
end

return ShotController
