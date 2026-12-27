--!strict
-- LobEffects: things that are fired and fly: the firework rocket and its stars, Thermite and the falling sun. Only looks: the server melts when they land. A helper module.
-- They are real little models with a flame of sharp tongues behind them, solid, because the clear ice is drawn over
-- everything see-through. Low Performance: the thing itself only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local ToolConfig = require(Shared.Config.ToolConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local CrystalEffects = require(script.Parent.CrystalEffects)
local ToolModels = require(ReplicatedStorage.Shared.Util.ToolModels)
local FireEffects = require(script.Parent.FireEffects)
local FlameTongue = require(script.Parent.FlameTongue)

local LobEffects = {}

type Look = WeaponLookConfig.Form
local BLACK = Color3.new(0, 0, 0)

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function plain(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- A projectile, `size` studs across or long, at the origin and pointing along -Z: "Comet", "Rocket" or a round ball. The
-- meteor's rock is `rock`, or dark; its cracks glow in the look's colour.
-- `glow`: how much of the glowing middle shows through the rock, 1 = normal.
function LobEffects.Build(name: string, size: number, look: Look, rock: Color3?, glow: number?, form: number?): Model
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(name)
	local big = size > 6 -- the sun: a large bright thing glares much more
	local model: Model
	if source and source:IsA("BasePart") then
		-- One painted shape: the lump of lava.
		model = Instance.new("Model")
		local part = source:Clone()
		plain(part)
		part.Size = source.Size * size
		part.CFrame = CFrame.identity
		part.Parent = model
		model.PrimaryPart = part
	elseif source and source:IsA("Model") then
		model = source:Clone()
		local most = model:GetExtentsSize()
		model:ScaleTo(model:GetScale() * size / math.max(most.X, most.Y, most.Z))
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				plain(part)
				if part:GetAttribute("Paint") then
					ToolModels.PaintRocket(part, form or 1)
				elseif part.Name == "Core" then
					part.Material = Enum.Material.Neon
					part.Color = BLACK:Lerp(look.Color:Lerp(look.Core, if big then 0.1 else 0.3), if big then 0.6 else 0.75)
					part.Size *= glow or 1
				elseif part.Name == "Rock" then
					part.Color = rock or Color3.fromRGB(62, 58, 72)
				end
			end
		end
	else
		model = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * size
		ball.Material = Enum.Material.SmoothPlastic
		ball.Color = look.Color
		plain(ball)
		ball.Parent = model
		model.PrimaryPart = ball
	end
	model.Name = "Projectile"
	return model
end

local function addLight(model: Model, look: Look, range: number)
	local part = model.PrimaryPart
	if part and not isLow() then
		local light = Instance.new("PointLight")
		light.Color = look.Color
		light.Range = range
		light.Brightness = 0.35 + look.Light * 0.6
		light.Shadows = false
		light.Parent = part
	end
end

-- The Rocket flies nose first; everything else is round and tumbles.
local function place(model: Model, name: string, at: Vector3, way: Vector3, spin: number)
	local frame = if way.Magnitude > 0.01 then CFrame.lookAlong(at, way) else CFrame.new(at)
	if name == "Rocket" then
		model:PivotTo(frame * CFrame.Angles(0, 0, spin))
	else
		model:PivotTo(frame * CFrame.Angles(-spin, spin * 0.4, 0))
	end
end

export type Throw = { Model: string?, Size: number, Height: number, Look: Look, Embers: boolean?, Tail: number?, Burning: number?, Smoky: boolean?, Sparkle: Look?, Form: number?, Bow: Vector3?, Tint: Look?, Line: number? } -- Tint: a rocket all in this colour. Line: seconds that the burning line behind it lasts. Bow: a place that it shoots out towards before it bends round to its goal.
-- Form: how a rocket is painted. Sparkle: it trails glittering grains in its own and this colour. Burning: studs, real fire behind it instead of a tongue

-- `Height`: studs of arc above the straight line. `landed` runs when it arrives.
function LobEffects.Throw(from: Vector3, to: Vector3, seconds: number, config: Throw, landed: () -> ())
	local name, look = config.Model or "Ball", config.Look
	local model = LobEffects.Build(name, config.Size, look, nil, nil, config.Form)
	if config.Tint then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part:GetAttribute("Paint") then
				part.Color = if part:GetAttribute("Paint") == 2 then config.Tint.Core else config.Tint.Color -- a pale tube, the rest in its colour
			end
		end
	end
	addLight(model, look, 14)
	place(model, name, from, (config.Bow or to) - from, 0) -- first of all: its line is drawn from wherever it was before
	model.Parent = workspace.Terrain
	local burning = if config.Sparkle then FireEffects.newSparkler(config.Size * (if name == "Rocket" then 0.42 else 1.5), look, config.Sparkle, config.Smoky == true) elseif config.Burning then FireEffects.newTail(config.Burning, look, config.Smoky == true) else nil
	if burning then
		burning.Point.WorldPosition = from
	end
	-- A rocket draws a burning line behind it.
	local first = model.PrimaryPart
	if name == "Rocket" and first and not isLow() then
		local ends = {}
		for index, side in { 1, -1 } do
			local one = Instance.new("Attachment")
			one.Parent = first -- before its place in the world, which it would not keep
			one.WorldPosition = from + Vector3.new(0, 0.1 * config.Size * side, 0)
			ends[index] = one
		end
		local line = Instance.new("Trail")
		line.Attachment0, line.Attachment1 = ends[1], ends[2]
		line.FaceCamera = true
		line.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, look.Core), ColorSequenceKeypoint.new(0.3, look.Color), ColorSequenceKeypoint.new(1, (config.Sparkle or look).Color) })
		line.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) })
		line.WidthScale = NumberSequence.new(1, 0.1)
		line.Lifetime, line.LightEmission, line.LightInfluence, line.Brightness = config.Line or 0.32, 0.2, 0, 1.3
		line.Parent = first
	end
	local tail = if isLow() or burning then nil else FlameTongue.new()
	if tail then
		tail:SetColors(look.Core:Lerp(look.Color, 0.35), look.Color, look.Tail)
		tail:SetOn(true)
	end
	local flown, before, nextEmber = 0, from, 0.12 -- drips not right in front of your eyes
	local wide = if name == "Rocket" then config.Size * 0.24 else config.Size * 0.85
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		flown += dt
		local way = math.min(flown / seconds, 1)
		local at = from:Lerp(to, way) + Vector3.new(0, math.sin(way * math.pi) * config.Height, 0)
		if config.Bow then
			at = from:Lerp(config.Bow, way):Lerp(config.Bow:Lerp(to, way), way)
		end
		local moved = at - before
		before = at
		place(model, name, at, if moved.Magnitude > 0.001 then moved else to - from, flown * 7)
		if tail and moved.Magnitude > 0.001 then
			local back = -moved.Unit
			local long = (config.Tail or 1) * config.Size * math.min(1 + flown * 6, 2) * (1 + 0.12 * math.sin(flown * 47))
			tail:Set(at + back * (if name == "Rocket" then config.Size * 0.42 else config.Size * 0.12), at + back * long, wide, Vector3.new(math.sin(flown * 31), math.cos(flown * 27), 0) * 0.08 * config.Size)
		end
		if burning then
			local on = if moved.Magnitude > 0.001 then moved.Unit else (to - from).Unit
			burning.Point.WorldCFrame = CFrame.lookAlong(at - on * config.Size * 0.3, -on)
		end
		if config.Embers and flown >= nextEmber then
			nextEmber = flown + 0.05
			CrystalEffects.Drops(at, -moved.Unit, 1, 0.24 * config.Size, look.Color, look.Tail)
		end
		if way >= 1 then
			connection:Disconnect()
			model:Destroy()
			if tail then
				tail:Destroy()
			end
			if burning then
				FireEffects.EndTail(burning)
			end
			landed()
		end
	end)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

-- A small sun comes down on a spot and melts its way in. `landed` runs when it touches.
function LobEffects.DropSun(to: Vector3, fall: ToolConfig.Fall, look: Look, form: number, landed: () -> ())
	local low = isLow()
	local size = fall.Size * (1 + 0.08 * (form - 1))
	local up = Vector3.new(0, fall.Height, 0)
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local roof = workspace:Raycast(to + Vector3.new(0, 3, 0), up, rayParams)
	if roof then
		up = Vector3.new(0, math.max(roof.Distance - size / 2, 8), 0)
	end
	local model = LobEffects.Build("Comet", size, look, look.Tail, 1.09)
	addLight(model, look, 60)
	model.Parent = workspace.Terrain
	local flames: { FlameTongue.FlameTongue } = {}
	for index = 1, if low then 0 else 10 do
		local flame = FlameTongue.new(true)
		flame:SetColors(BLACK:Lerp(look.Core:Lerp(look.Color, 0.7), 0.8), BLACK:Lerp(look.Color, 0.8), look.Color:Lerp(look.Tail, if index % 2 == 0 then 0.2 else 0.6))
		flame:SetOn(true)
		flames[index] = flame
	end
	local flown, touched = 0, false
	local full = model:GetScale()
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		flown += dt
		local way = math.min(flown / fall.Seconds, 1)
		local sunk = math.clamp((flown - fall.Seconds) / fall.Sink, 0, 1)
		-- Hangs for a moment, then drops faster and faster; it touches with its lower rim.
		local at = to + Vector3.new(0, size / 2, 0) + up * (1 - way ^ 2.6) - Vector3.new(0, size * 0.8 * sunk, 0)
		local grown = math.min(flown / 0.35, 1) * (1 - 0.75 * sunk ^ 2)
		grown = math.max(grown, 0.03)
		model:ScaleTo(full * grown)
		model:PivotTo(CFrame.new(at) * CFrame.Angles(flown * 0.6, flown * 1.1, 0))
		-- Flames all round its edge, as the camera sees it; they are blown up while it falls.
		local view = CFrame.lookAt(at, workspace.CurrentCamera.CFrame.Position)
		for index, flame in flames do
			local turn = index / #flames * math.pi * 2 + flown * 0.7
			local out = view.RightVector * math.cos(turn) + view.UpVector * math.sin(turn)
			local long = size * grown * (0.28 + 0.08 * math.sin(flown * 9 + index * 2.1))
			flame:Set(at + out * size * grown * 0.42, at + out * (size * grown * 0.42 + long), size * grown * 0.3, Vector3.new(0, long * 0.7 * way * (1 - sunk), 0))
		end
		if way >= 1 and not touched then
			touched = true
			landed()
		end
		if sunk >= 1 then
			connection:Disconnect()
			model:Destroy()
			for _, flame in flames do
				flame:Destroy()
			end
		end
	end)
end

-- A mark that closes in on a spot within `seconds`.
local function closeRing(position: Vector3, normal: Vector3, radius: number, color: Color3, seconds: number)
	-- Two half circles: beams between two points, bowed to both sides.
	local side = normal:Cross(if math.abs(normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local up = side:Cross(normal).Unit
	local middle = position + normal * 0.5
	local ends = {}
	for index, way in { 1, -1 } do
		local point = Instance.new("Attachment")
		point.Name = "HitRing"
		point.Parent = workspace.Terrain
		-- X is the way the beam leaves.
		point.WorldCFrame = CFrame.fromMatrix(middle, up, side * way, up:Cross(side * way))
		ends[index] = point
	end
	local beams = {}
	for _, bow in { 1, -1 } do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
		beam.Color = ColorSequence.new(color)
		beam.LightEmission = 0
		beam.Transparency = NumberSequence.new(0.35)
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Segments = 36
		beam:SetAttribute("Bow", bow)
		beam.Parent = ends[1]
		table.insert(beams, beam)
	end
	local gone = 0
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		gone += dt
		local way = math.min(gone / seconds, 1)
		local size = radius * (1.25 - 0.4 * way)
		ends[1].WorldPosition = middle + side * size
		ends[2].WorldPosition = middle - side * size
		for _, beam in beams do
			local bow = (beam:GetAttribute("Bow") :: number) * size * 4 / 3
			beam.CurveSize0, beam.CurveSize1 = bow, -bow
			beam.Width0 = 0.3 * math.min(way * 4, 1) * math.min((1 - way) * 6, 1)
			beam.Width1 = beam.Width0
		end
		if way >= 1 then
			connection:Disconnect()
			ends[1]:Destroy()
			ends[2]:Destroy()
		end
	end)
end

-- A ring of light that runs out over a surface where something heavy hits. `form`: 1 to 4, how strong (ToolConfig.GetForm).
-- `slow`: seconds, for a mark that closes in instead.
function LobEffects.Ring(position: Vector3, normal: Vector3, radius: number, color: Color3, form: number, slow: number?)
	if slow then
		closeRing(position, normal, radius, color, slow)
	else
		FireEffects.Shock(position + normal * 0.5, normal, radius, color, 0.34 + 0.05 * form)
	end
end

-- A burst with sharp edges, about `radius` studs wide: flames or crystals that shoot out and are gone, with bits that fly.
function LobEffects.Blast(position: Vector3, normal: Vector3, radius: number, look: Look, crystals: boolean?)
	if isLow() then
		return
	end
	if crystals then
		CrystalEffects.Star(position, normal, radius * 0.9, look.Color, look.Core, 9)
		CrystalEffects.Shards(position, normal, 10, look.Color, look.Core, 1 + radius * 0.12)
	else
		CrystalEffects.Flames(position, normal, radius * 0.75, look.Color, look.Core, look.Tail)
		CrystalEffects.Drops(position, normal, 9, 0.25 + radius * 0.025, look.Color, look.Tail)
	end
	local point = Instance.new("Attachment")
	point.Name = "BlastLight"
	point.Parent = workspace.Terrain
	point.WorldPosition = position + normal * 3
	local light = Instance.new("PointLight")
	light.Color = look.Color
	light.Range = math.min(radius * 1.6, 50)
	light.Shadows = false
	light.Parent = point
	local gone = 0
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		gone += dt
		light.Brightness = (0.5 + look.Light * 0.6) * math.max(1 - gone / 0.45, 0)
		if gone >= 0.45 then
			connection:Disconnect()
			point:Destroy()
		end
	end)
end

return LobEffects
