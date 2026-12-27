--!strict
-- LobEffects: things that are fired and fly: the firework rocket and its stars, Thermite, the Plasma Drill's shot, which flies
-- on through the ice, and the falling sun. Only looks: the server melts when they land. A helper module.
-- They are real little models with a flame of sharp tongues behind them, solid, because the clear ice is drawn over
-- everything see-through. Low Performance: the thing itself only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local CrystalEffects = require(script.Parent.CrystalEffects)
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
function LobEffects.Build(name: string, size: number, look: Look, rock: Color3?, glow: number?): Model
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
				if part.Name == "Core" then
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

export type Throw = { Model: string?, Size: number, Height: number, Look: Look, Embers: boolean?, Tail: number?, Burning: number?, Smoky: boolean? } -- Burning: studs, real fire behind it instead of a tongue

-- `Height`: studs of arc above the straight line. `landed` runs when it arrives.
function LobEffects.Throw(from: Vector3, to: Vector3, seconds: number, config: Throw, landed: () -> ())
	local name, look = config.Model or "Ball", config.Look
	local model = LobEffects.Build(name, config.Size, look)
	addLight(model, look, 14)
	model.Parent = workspace.Terrain
	local burning = if config.Burning then FireEffects.newTail(config.Burning, look, config.Smoky == true) else nil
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
		local moved = at - before
		before = at
		place(model, name, at, if moved.Magnitude > 0.001 then moved else to - from, flown * 7)
		if tail and moved.Magnitude > 0.001 then
			local back = -moved.Unit
			local long = (config.Tail or 1) * config.Size * math.min(1 + flown * 6, 2) * (1 + 0.12 * math.sin(flown * 47))
			tail:Set(at + back * (if name == "Rocket" then config.Size * 0.42 else config.Size * 0.12), at + back * long, wide, Vector3.new(math.sin(flown * 31), math.cos(flown * 27), 0) * 0.08 * config.Size)
		end
		if burning then
			burning.Point.WorldPosition = at - (if moved.Magnitude > 0.001 then moved.Unit else Vector3.zero) * config.Size * 0.45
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

-- A shot that flies through the ice in an arc (ToolConfig.Shot). `crossed(place, from)` runs where it goes into the ice and
-- where it comes out, `ended(place, blast)` on the ground, when the server says it is stuck, or when it is set off.
type Flight = { Owner: Player, Look: Look, Stop: (Vector3?, number?) -> (), Freeze: () -> Vector3 }
local flights: { Flight } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true
local LOOK_AHEAD = 0.25 -- seconds: the server breaks ice as a shot touches it or a moment early, so it is looked up before

function LobEffects.Shoot(owner: Player, shot: ToolConfig.Shot, eye: Vector3, tip: Vector3, point: Vector3, look: Look, form: number, crossed: (Vector3, Vector3) -> (), ended: (Vector3, number?) -> ())
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local low = isLow()
	local contact: RaycastResult? = nil
	local velocity = ToolConfig.GetShotVelocity(shot, eye, point)
	-- A drill bit that glows in its grooves and spins, with a tail of plasma behind it.
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local bit: { BasePart }, shapes: { Vector3 } = {}, {}
	for index, name in { "DrillBit", "DrillGlow" } do
		local source = folder and folder:FindFirstChild(name)
		if source and source:IsA("BasePart") then
			local part = source:Clone()
			plain(part)
			part.Material = if index == 1 then Enum.Material.Metal else Enum.Material.Neon
			part.Color = if index == 1 then Color3.fromRGB(84, 74, 116) else BLACK:Lerp(look.Color:Lerp(look.Core, 0.25), 0.72)
			part.Parent = workspace.Terrain
			table.insert(bit, part)
			table.insert(shapes, source.Size * Vector3.new(1.3, 1.3, 1))
		end
	end
	local plasma = FireEffects.newTail(shot.Size * 1.15, look, false)
	local crystals: { Model } = {}
	if form >= 3 and not low then
		for index = 1, 3 do
			local crystal = LobEffects.Build("Comet", 0.8, look)
			crystal.Parent = workspace.Terrain
			crystals[index] = crystal
		end
	end
	local source = Instance.new("Attachment")
	source.Name = "ShotLight"
	source.Parent = workspace.Terrain
	if not low then
		local light = Instance.new("PointLight")
		light.Color = look.Color
		light.Range = 18
		light.Brightness = 0.4 + look.Light * 0.5
		light.Shadows = false
		light.Parent = source
	end
	local aside = tip - eye -- it leaves from the tool and joins the true way soon
	local flown, frozen = 0, 0
	local isFrozen = false
	local at, before = tip, eye
	local connection: RBXScriptConnection
	local flight: Flight
	local function stop(where: Vector3?, blast: number?)
		local index = table.find(flights, flight)
		if not index then
			return
		end
		table.remove(flights, index)
		connection:Disconnect()
		FireEffects.EndTail(plasma)
		for _, part in bit do
			part:Destroy()
		end
		source:Destroy()
		for _, crystal in crystals do
			crystal:Destroy()
		end
		if where then
			ended(where, blast)
		end
	end
	local function draw(way: Vector3)
		local shown = at + aside * math.max(1 - flown / 0.25, 0)
		-- It shrinks and thickens for a moment before it goes off.
		local size = shot.Size * (if isFrozen then 1 + math.min(frozen / 0.15, 1) * 0.5 else 1)
		local ahead = if way.Magnitude > 0.001 then way.Unit else Vector3.zAxis
		plasma.Point.WorldPosition = shown - ahead * size * 0.4
		source.WorldPosition = shown
		local frame = CFrame.lookAlong(shown, ahead)
		for index, part in bit do
			part.Size = shapes[index] * size * 1.45
			part.CFrame = frame * CFrame.Angles(0, 0, -(flown + frozen * 2) * 26)
		end
		for index, crystal in crystals do
			local turn = flown * 16 + index / #crystals * math.pi * 2
			crystal:PivotTo(frame * CFrame.new(math.cos(turn) * size * 0.9, math.sin(turn) * size * 0.9, 0) * CFrame.Angles(turn, turn, 0))
		end
	end
	flight = {
		Owner = owner,
		Look = look,
		Stop = stop,
		Freeze = function()
			isFrozen = true
			return at
		end,
	}
	table.insert(flights, flight)
	local direction = velocity
	connection = RunService.PreRender:Connect(function(dt)
		if isFrozen then
			frozen += dt
			draw(direction)
			return
		end
		flown += dt
		at = ToolConfig.GetShotPlace(shot, eye, velocity, flown)
		local way = at - before
		direction = way
		draw(way)
		local into = workspace:Raycast(before, way, rayParams)
		if into and into.Instance == workspace.Terrain and not MeltConfig.IsIceHit(into) then
			stop(into.Position)
			return
		end
		local out = workspace:Raycast(at, -way, rayParams)
		local touched = contact ~= nil and (at - contact.Position):Dot(way) >= 0
		for _, hit in { if touched then contact else nil, out } :: { [number]: RaycastResult } do
			if MeltConfig.IsIceHit(hit) or hit == contact then
				crossed(hit.Position, hit.Position + hit.Normal * 4)
			end
		end
		if touched or not contact then
			local ahead = workspace:Raycast(if touched then at else before, way / math.max(dt, 1 / 240) * LOOK_AHEAD, rayParams)
			contact = if ahead and MeltConfig.IsIceHit(ahead) then ahead else nil
		end
		before = at
		if flown >= shot.Seconds then
			stop(nil)
		end
	end)
end

function LobEffects.IsFlying(owner: Player): boolean
	for _, flight in flights do
		if flight.Owner == owner then
			return true
		end
	end
	return false
end

-- Your own shot is set off: it swells for `seconds`, until the server's answer can be here, and bursts.
function LobEffects.SetOff(owner: Player, seconds: number, blast: number)
	for _, flight in flights do
		if flight.Owner == owner then
			local where = flight.Freeze()
			FireEffects.Collapse(where, blast * 0.5, math.max(seconds, 0.12), flight.Look)
			task.delay(seconds, flight.Stop, where, blast)
			return
		end
	end
end

-- The server: this player's oldest shot got stuck here, or was set off (`blast`: studs).
function LobEffects.Stop(owner: Player, where: Vector3, blast: number?)
	for _, flight in flights do
		if flight.Owner == owner then
			flight.Stop(where, blast)
			return
		end
	end
end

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

-- A ring of light that runs out over a surface where something heavy hits. `form`: 1 to 4, how strong (ToolConfig.GetForm).
-- `slow`: seconds, for a mark that closes in instead.
function LobEffects.Ring(position: Vector3, normal: Vector3, radius: number, color: Color3, form: number, slow: number?)
	if isLow() and not slow then
		return
	end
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
	local seconds = slow or 0.28 + 0.05 * form
	local gone = 0
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		gone += dt
		local way = math.min(gone / seconds, 1)
		local size = if slow then radius * (1.25 - 0.4 * way) else radius * (0.15 + 0.85 * (1 - (1 - way) ^ 3))
		ends[1].WorldPosition = middle + side * size
		ends[2].WorldPosition = middle - side * size
		for _, beam in beams do
			local bow = (beam:GetAttribute("Bow") :: number) * size * 4 / 3
			beam.CurveSize0, beam.CurveSize1 = bow, -bow
			-- Stays sharp: it gets thinner instead of fading.
			beam.Width0 = if slow then 0.3 * math.min(way * 4, 1) * math.min((1 - way) * 6, 1) else (0.1 + 0.025 * form) * (1 - way)
			beam.Width1 = beam.Width0
		end
		if way >= 1 then
			connection:Disconnect()
			ends[1]:Destroy()
			ends[2]:Destroy()
		end
	end)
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
