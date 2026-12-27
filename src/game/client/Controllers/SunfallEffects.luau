--!strict
-- SunfallEffects: what the Sunfall Staff looks like. A helper module of SunfallController and ShotController.
--   newCircle()    the circle that shows where the star will strike: it lies on the land, as wide as the hole
--   Rouse(...)     the staff is raised: light runs out of the ground into its star
--   Stomp(...)     it strikes: a star is drawn on the ground, spikes of ground shoot up round it, strands wind into the sky
--   Launch(...)    you rise: strands race up round you and strokes fly past
--   Gather(...)    the star is coming: strokes run in over the land to where it will strike
--   Drop(...)      the star comes down, a dark one with burning ones inside it, strands streaming behind; Merge: into another
--   Meet(...)      two stars have become one
--   Land(...)      strokes race out over the land, strands wind up out of the hole, white cracks run on into the ice
-- All of it is thin solid strokes and small models, because the clear ice is drawn over everything see-through. Nothing
-- flickers. Low Performance: far fewer strokes. Numbers: SunfallConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local SunfallConfig = require(ReplicatedStorage.Shared.Config.SunfallConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)

local SunfallEffects = {}

type Look = WeaponLookConfig.Form
type Place = (way: number, age: number) -> (Vector3, Vector3, number) -- from, to, studs wide
type Stroke = { Rod: Part, Age: number, Seconds: number, Place: Place }

local BLACK = Color3.new(0, 0, 0)
local CRACK = Color3.fromRGB(196, 212, 222)
local TAU = math.pi * 2
local AWAY = CFrame.new(0, 9000, 0)
local random = Random.new()
local strokes: { Stroke } = {}
local pool: { Part } = {}
local used = 0
local running: RBXScriptConnection? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

-- At full brightness neon glares.
local function dim(color: Color3, share: number): Color3
	return BLACK:Lerp(color, share)
end

-- Starts and ends softly.
local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * way * (way * (way * 6 - 15) + 10)
end

local function lookForLand()
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
end

-- The ground or ice under a place.
local function findLand(x: number, z: number, top: number): RaycastResult?
	return workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -1000, 0), rayParams)
end

local function setPlain(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function takeRod(color: Color3): Part?
	if used >= (if isLow() then SunfallConfig.MostLow else SunfallConfig.Most) then
		return nil
	end
	used += 1
	local rod = table.remove(pool)
	if not rod then
		rod = Instance.new("Part")
		rod.Name = "SunfallStroke"
		rod.Anchored = true
		rod.CanCollide = false
		rod.CanQuery = false
		rod.CanTouch = false
		rod.CastShadow = false
		rod.Material = Enum.Material.Neon
		rod.CFrame = AWAY
		rod.Parent = workspace.Terrain
	end
	(rod :: Part).Color = color
	return rod
end

local function freeRod(rod: Part)
	used -= 1
	rod.CFrame = AWAY
	table.insert(pool, rod)
end

local function layRod(rod: Part, from: Vector3, to: Vector3, wide: number)
	local way = to - from
	local long = way.Magnitude
	if long < 0.05 or wide < 0.02 then
		rod.CFrame = AWAY
		return
	end
	local middle = (from + to) / 2
	local fine = math.min(wide, (workspace.CurrentCamera.CFrame.Position - middle).Magnitude * SunfallConfig.Finest)
	rod.Size = Vector3.new(fine, fine, long)
	rod.CFrame = CFrame.lookAlong(middle, way)
end

local function step(dt: number)
	for index = #strokes, 1, -1 do
		local stroke = strokes[index]
		stroke.Age += dt
		if stroke.Age >= stroke.Seconds then
			freeRod(stroke.Rod)
			strokes[index] = strokes[#strokes]
			strokes[#strokes] = nil
		elseif stroke.Age >= 0 then
			layRod(stroke.Rod, stroke.Place(stroke.Age / stroke.Seconds, stroke.Age))
		end
	end
	if #strokes == 0 and running then
		running:Disconnect()
		running = nil
	end
end

local function add(color: Color3, seconds: number, wait_: number, place: Place)
	local rod = takeRod(color)
	if not rod then
		return
	end
	table.insert(strokes, { Rod = rod, Age = -wait_, Seconds = seconds, Place = place })
	if not running then
		running = RunService.PreRender:Connect(step)
	end
end

-- Its own colour, calmed.
local function warm(look: Look, share: number): Color3
	return dim(look.Color:Lerp(look.Core, SunfallConfig.Calm), share)
end

-- Pale, in its colour or dark: strands of all three lie side by side.
local function shade(look: Look, index: number): Color3
	local kind = index % 4
	return if kind == 0 then dim(look.Core, 0.7) elseif kind == 2 then SunfallConfig.Dusk else warm(look, 0.62)
end

-- The circle ---------------------------------------------------------------------------------------------------------------

export type Circle = { Set: (Circle, Vector3, number, number, number) -> (), Destroy: (Circle) -> () }

-- Set(middle, radius, top, shown): every frame. `top`: from how high the land is looked for. `shown`: 0 to 1, how far it is drawn.
function SunfallEffects.newCircle(look: Look): Circle
	local config = SunfallConfig.Circle
	local low = isLow()
	local count, marks = if low then 28 else config.Rods, if low then 0 else config.Marks
	local rim: { Part } = {}
	local inner: { Part } = {}
	for index = 1, count do
		local rod = takeRod(dim(look.Core, 0.74))
		if rod then
			table.insert(rim, rod)
		end
	end
	for index = 1, marks + 4 do
		local rod = takeRod(if index > marks then dim(look.Core, 0.74) else warm(look, 0.56))
		if rod then
			table.insert(inner, rod)
		end
	end
	-- Pillars and crags don't hide it.
	local model = Instance.new("Model")
	model.Name = "SunfallCircle"
	for _, rods in { rim, inner } do
		for _, rod in rods do
			rod.Parent = model
		end
	end
	local glow = Instance.new("Highlight")
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.FillColor, glow.FillTransparency, glow.OutlineTransparency = dim(look.Core, 0.95), 0.1, 1
	glow.Adornee = model
	glow.Parent = model
	model.Parent = workspace.Terrain
	local heights: { number } = {}
	local icy: { boolean } = {}
	local nextRay = 0
	local self = {}
	function self.Set(_: Circle, middle: Vector3, radius: number, top: number, shown: number)
		lookForLand()
		-- A third of the land is looked at anew each frame.
		for index = 1, #rim do
			if index % 3 == nextRay or not heights[index] then
				local turn = index / #rim * TAU
				local hit = findLand(middle.X + math.cos(turn) * radius, middle.Z + math.sin(turn) * radius, top)
				local high = if hit then hit.Position.Y else middle.Y
				heights[index] = high
				icy[index] = hit ~= nil and MeltConfig.IsIceHit(hit)
			end
		end
		nextRay = (nextRay + 1) % 3
		local function at(index: number): Vector3
			local slot = (index - 1) % #rim + 1
			local turn = slot / #rim * TAU
			return Vector3.new(middle.X + math.cos(turn) * radius, (heights[slot] or middle.Y) + config.Lift, middle.Z + math.sin(turn) * radius)
		end
		for index, rod in rim do
			if index / #rim > shown then
				rod.CFrame = AWAY
				continue
			end
			local from, to = at(index), at(index + 1)
			-- On steep ice it stays on top: it would run through the inside, where you can't see it.
			if math.abs(from.Y - to.Y) > 5 then
				local high = math.max(from.Y, to.Y) + 1
				from, to = Vector3.new(from.X, high, from.Z), Vector3.new(to.X, high, to.Z)
			end
			layRod(rod, from, to, config.Width * (if icy[index] then 1.25 else 0.7))
		end
		-- Short strokes that turn slowly inside it, and a small cross in the middle.
		local spin = os.clock() * config.Turn
		local lift = middle.Y + config.Lift + 3
		for index, rod in inner do
			if index > marks then
				local turn = (index - marks) * math.pi / 2
				local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
				layRod(rod, Vector3.new(middle.X, lift, middle.Z) + out * 1.6, Vector3.new(middle.X, lift, middle.Z) + out * 5.5, config.Width * 0.8 * shown)
			else
				local turn = index / marks * TAU + spin
				local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
				local long = if index % 6 == 0 then 0.2 elseif index % 3 == 0 then 0.13 else 0.06
				local place = middle + out * radius * 0.9
				local slot = math.clamp(math.round((turn % TAU) / TAU * #rim), 1, math.max(#rim, 1))
				place = Vector3.new(place.X, (heights[slot] or middle.Y) + config.Lift, place.Z)
				layRod(rod, place, place - out * radius * long, config.Width * 0.55 * shown)
			end
		end
	end
	function self.Destroy(_: Circle)
		for _, rods in { rim, inner } do
			for _, rod in rods do
				rod.Parent = workspace.Terrain
				freeRod(rod)
			end
			table.clear(rods)
		end
		model:Destroy()
	end
	return (self :: any) :: Circle
end

-- The stomp ----------------------------------------------------------------------------------------------------------------

-- A strand that winds up from `foot`: three strokes one after the other, so that it bends.
local function wind(foot: Vector3, high: number, wide: number, turn: number, turns: number, thick: number, color: Color3, seconds: number, wait_: number, bends: number)
	local pieces = if isLow() then 3 else bends
	local function at(share: number): Vector3
		local angle = turn + share * turns
		local out = wide * (1 - 0.72 * share) * (0.75 + 0.25 * math.sin(share * 5 + turn))
		return foot + Vector3.new(math.cos(angle) * out, high * share, math.sin(angle) * out)
	end
	for piece = 1, pieces do
		add(color, seconds, wait_, function(way)
			-- Its head runs ahead and its end follows.
			local head, tail = 1 - (1 - math.min(way * 1.4, 1)) ^ 3, ease((way - 0.2) / 0.8)
			local long = math.max(head - tail, 0)
			local from, to = tail + long * (piece - 1) / pieces, tail + long * piece / pieces
			return at(from), at(to), thick * (0.35 + 0.65 * piece / pieces) * (1 - way ^ 3)
		end)
	end
end

-- `getTip`: where the star of the staff is now.
function SunfallEffects.Rouse(foot: Vector3, seconds: number, look: Look, form: number, getTip: () -> Vector3?)
	for index = 1, if isLow() then 5 else 16 + form * 3 do
		local turn, out = random:NextNumber(0, TAU), random:NextNumber(2, 7)
		local from = foot + Vector3.new(math.cos(turn) * out, 0.1, math.sin(turn) * out)
		local bow = Vector3.new(-math.sin(turn), 0.4, math.cos(turn)) * random:NextNumber(0.8, 2)
		local last = foot + Vector3.new(0, 5, 0)
		add(shade(look, index), seconds * 0.55, random:NextNumber(0, seconds * 0.4), function(way)
			last = getTip() or last
			local function at(share: number): Vector3
				return from:Lerp(from:Lerp(last, 0.5) + bow, share):Lerp((from:Lerp(last, 0.5) + bow):Lerp(last, share), share)
			end
			return at(math.max(way ^ 1.6 - 0.16, 0)), at(way ^ 1.6), 0.035 * (1 - 0.5 * way)
		end)
	end
end

-- An eight-pointed star in two circles, drawn like with a pen. It is thicker the farther away you are, so that you still see it from above.
local function drawSeal(foot: Vector3, look: Look, form: number)
	local config = SunfallConfig.Seal
	local radius = config.Radius * (1 + 0.1 * (form - 1))
	local function onGround(turn: number, far: number): Vector3
		local spot = foot + Vector3.new(math.cos(turn), 0, math.sin(turn)) * far
		local hit = findLand(spot.X, spot.Z, foot.Y + 4)
		return Vector3.new(spot.X, (if hit then math.clamp(hit.Position.Y, foot.Y - 1.5, foot.Y + 3) else foot.Y) + 0.14, spot.Z)
	end
	local function line(from: Vector3, to: Vector3, color: Color3, wait_: number, thick: number)
		add(color, config.Seconds - wait_, wait_, function(way, age)
			local far = (workspace.CurrentCamera.CFrame.Position - from).Magnitude
			local gone = ease((way - 0.6) / 0.4)
			return from:Lerp(to, gone), from:Lerp(to, ease(age / 0.16)), math.max(config.Width, far * config.Far) * thick * (1 - 0.6 * gone)
		end)
	end
	local low = isLow()
	local pale, own = dim(look.Core, 0.56), warm(look, 0.54)
	-- From one point to the third next one, so that the pen comes through all eight.
	for index = 0, 7 do
		local from, to = index * 3 / 8 * TAU, (index + 1) * 3 / 8 * TAU
		line(onGround(from, radius * 0.93), onGround(to, radius * 0.93), pale, index * config.Draw / 8, 1)
	end
	for ring, share in if low then { 1 } else { 1, 1.14, 0.36 } do
		local pieces = if ring == 3 then 12 else 32
		for index = 1, pieces do
			line(onGround(index / pieces * TAU, radius * share), onGround((index + 1) / pieces * TAU, radius * share), if ring == 2 then SunfallConfig.Dusk else own, 0.03 + (index % (pieces / 4)) / pieces * config.Draw * 4, 0.7)
		end
	end
	for index = 1, if low then 0 else 24 + form * 4 do
		local turn = index / (24 + form * 4) * TAU
		line(onGround(turn, radius * 1.2), onGround(turn, radius * (if index % 4 == 0 then 1.5 else 1.28)), if index % 4 == 0 then pale else own, config.Draw + 0.05 + (index % 4) * 0.02, 0.7)
	end
end

-- Spikes of the ground itself shoot up in rings, each a moment after the last, and sink again.
local function raiseSpikes(foot: Vector3)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild("Shard")
	if isLow() or not source or not source:IsA("BasePart") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "StompSpikes"
	local spikes: { { Part: BasePart, Size: Vector3, Place: CFrame, Wait: number } } = {}
	for ring, config in SunfallConfig.Spikes do
		for index = 1, config.Count do
			local turn = (index + random:NextNumber(-0.3, 0.3)) / config.Count * TAU
			local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
			local spot = foot + out * config.Out * random:NextNumber(0.88, 1.12)
			local hit = findLand(spot.X, spot.Z, foot.Y + 4)
			if not hit or math.abs(hit.Position.Y - foot.Y) > 3 then
				continue
			end
			local part = source:Clone()
			setPlain(part)
			part.Material, part.MaterialVariant, part.Reflectance = Enum.Material.Slate, "", 0
			local ground = if hit.Instance:IsA("Terrain") then workspace.Terrain:GetMaterialColor(hit.Material) else (hit.Instance :: BasePart).Color
			part.Color = ground:Lerp(Color3.fromRGB(150, 172, 200), random:NextNumber(0.25, 0.6))
			local high = config.High * random:NextNumber(0.7, 1.25)
			local size = Vector3.new(high * 0.36, high, high * 0.36)
			local lean = CFrame.fromAxisAngle(out:Cross(Vector3.yAxis), -random:NextNumber(0.3, 0.6))
			table.insert(spikes, { Part = part, Size = size, Place = CFrame.new(hit.Position) * lean * CFrame.Angles(0, turn, 0), Wait = (ring - 1) * 0.07 + random:NextNumber(0, 0.03) })
			part.CFrame = AWAY
			part.Parent = model
		end
	end
	model.Parent = workspace.Terrain
	local age = 0
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		age += dt
		for _, spike in spikes do
			local now = age - spike.Wait
			if now > 0 then
				-- Up fast and softly to a stop, down slowly.
				local up = 1 - (1 - math.min(now / 0.26, 1)) ^ 4
				local down = ease((now - 0.8) / 0.9)
				local shown = up * (1 - down)
				spike.Part.Size = spike.Size * (0.4 + 0.6 * up)
				spike.Part.CFrame = spike.Place * CFrame.new(0, spike.Size.Y * (shown - 0.62), 0)
			end
		end
		if age > 2.1 then
			connection:Disconnect()
			model:Destroy()
		end
	end)
end

-- `foot`: where the staff strikes. `high`: studs, how far the strands go up.
function SunfallEffects.Stomp(foot: Vector3, high: number, look: Look, form: number)
	lookForLand()
	for index = 1, if isLow() then 6 else 16 + form * 2 do
		local turn = index / (16 + form * 2) * TAU + random:NextNumber(-0.12, 0.12)
		local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
		local far, thick = random:NextNumber(5, 9), random:NextNumber(0.025, 0.055)
		add(shade(look, index), random:NextNumber(0.3, 0.5), 0, function(way)
			local head, tail = 1 - (1 - way) ^ 3, way ^ 1.4
			local lift = Vector3.new(0, 0.15 + 0.5 * way, 0)
			return foot + out * (0.8 + far * tail) + lift, foot + out * (0.8 + far * head) + lift, thick * (1 - way * way)
		end)
	end
	drawSeal(foot, look, form)
	raiseSpikes(foot)
	local count = if isLow() then 2 else 4 + form
	for index = 1, count do
		wind(foot, high * random:NextNumber(0.7, 1), 1.15, index / count * TAU, 13, 0.05, shade(look, index), 1.25, 0.05 + index * 0.03, 20)
	end
end

-- You rise from `place`: strands race up round you, ahead of you, and strokes fly past.
function SunfallEffects.Launch(place: Vector3, look: Look, form: number)
	local config = SunfallConfig.Launch
	local low = isLow()
	local strands, bends = if low then 2 else config.Strands, if low then 4 else 12
	for index = 1, strands do
		local turn = index / strands * TAU
		local function at(share: number): Vector3
			local angle = turn + share * 9
			local out = config.Out * (1 + 1.3 * share)
			return place + Vector3.new(math.cos(angle) * out, config.High * share - 2, math.sin(angle) * out)
		end
		for piece = 1, bends do
			add(shade(look, index), SunfallConfig.Sky.RiseSeconds * 1.1, 0, function(way)
				local head, tail = ease(way * 1.3), ease((way - 0.22) / 0.78)
				local long = math.max(head - tail, 0)
				return at(tail + long * (piece - 1) / bends), at(tail + long * piece / bends), 0.24 * (0.3 + 0.7 * piece / bends) * (1 - way ^ 4)
			end)
		end
	end
	for index = 1, if low then 0 else config.Lines do
		local turn, out = random:NextNumber(0, TAU), random:NextNumber(5, 26)
		local spot = place + Vector3.new(math.cos(turn) * out, 0, math.sin(turn) * out)
		local from, long = random:NextNumber(15, config.High), random:NextNumber(8, 26)
		add(shade(look, index), random:NextNumber(0.3, 0.45), random:NextNumber(0.3, 0.75) * SunfallConfig.Sky.RiseSeconds, function(way)
			local high = from - 50 * way
			return spot + Vector3.new(0, high, 0), spot + Vector3.new(0, high + long * math.sin(way * math.pi), 0), 0.07
		end)
	end
end

-- Strokes run in over the land towards `place`, more and more of them until the star is there after `seconds`.
-- Returns a function that lets them fade: the star went elsewhere.
function SunfallEffects.Gather(place: Vector3, radius: number, look: Look, seconds: number): () -> ()
	lookForLand()
	local stoppedAt: number? = nil
	local function left(): number
		return if stoppedAt then 1 - ease((os.clock() - stoppedAt) / 0.4) else 1
	end
	local count = if isLow() then 8 else SunfallConfig.Gather
	for index = 1, count do
		local turn = random:NextNumber(0, TAU)
		local start, stop = radius * random:NextNumber(0.75, 1), radius * random:NextNumber(0.06, 0.2)
		local curl = random:NextNumber(0.5, 1.1)
		local top = place.Y + 60
		local spots: { Vector3 } = {}
		for piece = 0, 4 do
			local angle, far = turn + curl * piece / 4, start + (stop - start) * piece / 4
			local x, z = place.X + math.cos(angle) * far, place.Z + math.sin(angle) * far
			local hit = findLand(x, z, top)
			spots[piece + 1] = Vector3.new(x, (if hit then math.clamp(hit.Position.Y, place.Y - 40, top) else place.Y) + 1, z)
		end
		local lasts = random:NextNumber(0.6, 0.9)
		local wait_ = (seconds - lasts) * (index / count) ^ 0.6
		-- Each half of it by itself, so that it follows its curve.
		local function at(share: number): Vector3
			local slot = math.min(math.floor(share * 4), 3)
			return spots[slot + 1]:Lerp(spots[slot + 2], share * 4 - slot)
		end
		local thick = random:NextNumber(0.25, 0.6)
		for half = 0, 1 do
			add(shade(look, index), lasts, wait_, function(way)
				local head = way ^ 1.5
				local tail = math.max(head - 0.34 * math.sin(way * math.pi), 0)
				local middle = (head + tail) / 2
				return at(if half == 0 then tail else middle), at(if half == 0 then middle else head), thick * (if half == 0 then 0.6 else 1) * math.min(way * 5, 1) * left()
			end)
		end
	end
	-- A thin ring draws together in the last moment.
	local pieces = if isLow() then 0 else 40
	for index = 1, pieces do
		local a, b = index / pieces * TAU, (index + 1) / pieces * TAU
		add(dim(look.Core, 0.72), 1.2, seconds - 1.2, function(way)
			local far = radius * (1 - ease(way ^ 1.3)) + 1
			local lift = place + Vector3.new(0, 2.5, 0)
			return lift + Vector3.new(math.cos(a), 0, math.sin(a)) * far, lift + Vector3.new(math.cos(b), 0, math.sin(b)) * far, 0.55 * ease(way * 3) * left()
		end)
	end
	return function()
		stoppedAt = os.clock()
	end
end

-- The star -----------------------------------------------------------------------------------------------------------------

type Layer = { Part: BasePart, Across: number, Speed: Vector3, Hot: boolean }
export type Star = {
	Model: Model,
	Layers: { Layer },
	Needles: { { Part: BasePart, Turn: number, Long: number } },
	Rings: { { Part: BasePart, Size: Vector3, Turn: CFrame, Speed: number } },
	Shards: { { Part: BasePart, Turn: number, Out: number, Tilt: CFrame, High: number } },
	Size: number,
}

local function buildStar(size: number, look: Look, form: number): Star
	local config = SunfallConfig.Star
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local model = Instance.new("Model")
	model.Name = "FallingStar"
	local star: Star = { Model = model, Layers = {}, Needles = {}, Rings = {}, Shards = {}, Size = size }
	local function take(name: string, color: Color3, glows: boolean): BasePart?
		local source = folder and folder:FindFirstChild(name)
		if not source or not source:IsA("BasePart") then
			return nil
		end
		local part = source:Clone()
		setPlain(part)
		part.Material, part.MaterialVariant = if glows then Enum.Material.Neon else Enum.Material.Metal, ""
		part.Reflectance = if glows then 0 else 0.08
		part.Color = color
		part.Parent = model
		return part
	end
	-- The dark star, and the burning ones that show between its points. The same mesh, so they are sharp from every side.
	local function layer(name: string, across: number, color: Color3, speed: Vector3, hot: boolean)
		local part = take(name, color, hot)
		if part then
			table.insert(star.Layers, { Part = part, Across = across * size, Speed = speed, Hot = hot })
			model.PrimaryPart = model.PrimaryPart or part
		end
	end
	layer("StarGreat", config.Shell, config.Dark, Vector3.new(0.5, 0.9, 0.2), false)
	layer("StarSmall", config.Pale, dim(look.Core, 0.6), Vector3.new(-0.9, -1.3, 0.4), true)
	if form >= 2 then
		layer("StarGreat", config.Gold, warm(look, 0.5), Vector3.new(-0.7, 0.4, -1.1), true)
	end
	local low = isLow()
	local needles = if low then 4 else config.Needles[form]
	for index = 0, needles - 1 do
		local long = needles == 4 or index % 2 == 0
		local part = take("Shard", if long then dim(look.Core, 0.62) else SunfallConfig.Dusk, long)
		if part then
			table.insert(star.Needles, { Part = part, Turn = index / needles * TAU, Long = size * (if long then 1.7 else 1.15) })
		end
	end
	for index = 1, if low then 0 else config.Shards[form] do
		local bright = index % 3 == 0
		local part = take("Shard", if bright then warm(look, 0.55) else config.Dark, bright)
		if part then
			table.insert(star.Shards, {
				Part = part,
				Turn = index / config.Shards[form] * TAU,
				Out = size * (1.2 + 0.28 * (index % 3)),
				Tilt = CFrame.Angles(0.5 * (index % 2 * 2 - 1), 0, 0.35),
				High = size * (0.2 + 0.08 * (index % 4)),
			})
		end
	end
	-- The staff's own rings.
	local staff = folder and folder:FindFirstChild("SunfallStaff")
	local source: BasePart? = nil
	for _, part in if staff then staff:GetChildren() else {} do
		if part:IsA("BasePart") and part.Name == "Trim" and part:GetAttribute("From") == 2 then
			source = part
		end
	end
	if source then
		for index = 1, if low then 1 else config.Rings[form] do
			local ring = source:Clone()
			setPlain(ring)
			local wide = size * (1.75 + 0.42 * index) / math.max(source.Size.Y, 0.1)
			local second = index % 2 == 0
			ring.Material, ring.MaterialVariant = Enum.Material.Neon, ""
			ring.Color = if second then dim(look.Core, 0.56) else warm(look, 0.52)
			ring.Size = Vector3.new(source.Size.X * wide * 0.22, source.Size.Y * wide, source.Size.Z * wide)
			ring.Parent = model
			table.insert(star.Rings, { Part = ring, Size = ring.Size, Turn = CFrame.Angles(index * 1.1, index * 0.7, index * 2), Speed = if second then -1.9 else 1.5 })
		end
	end
	return star
end

-- `heat`: 0 to 1, how far the burning stars break out between the dark points.
local function placeStar(star: Star, at: Vector3, grown: number, age: number, heat: number)
	local eye = workspace.CurrentCamera.CFrame
	local toEye = eye.Position - at
	toEye = if toEye.Magnitude > 0.1 then toEye.Unit else Vector3.yAxis
	local view = CFrame.lookAlong(at, -toEye, eye.UpVector)
	local spot = CFrame.new(at)
	for _, layer in star.Layers do
		local across = layer.Across * grown * (if layer.Hot then 0.86 + 0.2 * heat + 0.025 * math.sin(age * 5 + layer.Across) else 1)
		layer.Part.Size = Vector3.one * math.max(across, 0.1)
		layer.Part.CFrame = spot * CFrame.Angles(layer.Speed.X * age, layer.Speed.Y * age, layer.Speed.Z * age)
	end
	local thick = star.Size * 0.06 * grown
	for index, needle in star.Needles do
		local long = needle.Long * grown * (1 + 0.06 * math.sin(age * 3.2 + index * 2))
		needle.Part.Size = Vector3.new(thick, long, thick)
		needle.Part.CFrame = view * CFrame.Angles(0, 0, needle.Turn + age * 0.35) * CFrame.new(0, star.Size * 0.35 * grown + long / 2, 0)
	end
	for _, shard in star.Shards do
		local high = shard.High * grown
		shard.Part.Size = Vector3.new(high * 0.32, high, high * 0.32)
		shard.Part.CFrame = spot * shard.Tilt * CFrame.Angles(0, shard.Turn + age * 1.7, 0) * CFrame.new(shard.Out * grown, 0, 0) * CFrame.Angles(math.pi / 2, 0, 0.3)
	end
	for _, ring in star.Rings do
		ring.Part.Size = ring.Size * grown
		ring.Part.CFrame = spot * CFrame.Angles(age * ring.Speed, age * ring.Speed * 0.6, 0) * ring.Turn
	end
end

-- Where the star comes from: high above, beyond the spot and to its side as seen along `ahead` (flat). Lower in a cave.
function SunfallEffects.GetStart(to: Vector3, ahead: Vector3, fall: ToolConfig.Fall): Vector3
	lookForLand()
	local high = fall.Height
	local roof = workspace:Raycast(to + Vector3.new(0, 4, 0), Vector3.new(0, high, 0), rayParams)
	if roof then
		high = math.max(roof.Distance - fall.Size * 0.6, 14)
	end
	local from = CFrame.Angles(0, math.rad(SunfallConfig.Star.Side), 0):VectorToWorldSpace(ahead)
	return to + Vector3.new(0, high, 0) + from * high * SunfallConfig.Star.Slant
end

-- A star on its way. Merge(first, seconds, met): it flies into another one instead of landing. Swell(size): it grows to so many times its size.
export type Falling = { At: Vector3, Done: boolean, Merge: (Falling, Falling, number, () -> ()) -> (), Swell: (Falling, number) -> () }

-- The star falls on `to`, as seen along `ahead` (flat). `landed(model)` runs the moment it touches.
function SunfallEffects.Drop(to: Vector3, ahead: Vector3, fall: ToolConfig.Fall, look: Look, form: number, landed: (Model) -> ()): Falling
	lookForLand()
	local config = SunfallConfig.Star
	local size = fall.Size * (1 + 0.08 * (form - 1))
	local start = SunfallEffects.GetStart(to, ahead, fall)
	local high = start.Y - to.Y
	local goal = to + Vector3.new(0, size * 0.28, 0)
	local way_ = goal - start
	local along = way_.Unit
	local side = along:Cross(ahead)
	side = if side.Magnitude > 0.01 then side.Unit else along:Cross(Vector3.xAxis).Unit
	local up = side:Cross(along)
	local star = buildStar(size, look, form)
	placeStar(star, start, 0.02, 0, 0)
	star.Model.Parent = workspace.Terrain

	local age, touched = 0, false
	local at, speed = start, 0
	local swell, swellTo = 1, 1
	local first: Falling? = nil
	local joinAt, joinFor, met = 0, 1, function() end
	local goneAt = fall.Seconds -- when its strands fade
	local self = { At = start, Done = false }
	function self.Merge(_: Falling, other: Falling, seconds: number, whenMet: () -> ())
		first, joinAt, joinFor, met = other, age, seconds, whenMet
	end
	function self.Swell(_: Falling, times: number)
		swellTo = times
	end
	-- Strands that stream behind it and wind round its way.
	local count = if isLow() then 3 else config.Tail[form]
	local pieces = if isLow() then 1 else 3
	local seconds = fall.Seconds + 0.35
	for index = 1, count do
		local turn, out = index * 2.4, size * random:NextNumber(0.2, 0.72)
		local reach, thick = random:NextNumber(0.55, 1), size * random:NextNumber(0.014, 0.034)
		for piece = 1, pieces do
			add(shade(look, index), seconds, 0, function(_, passed)
				local long = math.min(math.max(speed * 0.34, size), high * 0.8) * reach
				local fade = 1 - ease((passed - goneAt) / 0.35)
				local function spot(share: number): Vector3
					local angle = turn + passed * 3.4 - share * 2.6
					local far = (out * (1 - 0.45 * share) + size * 0.05 * math.sin(share * 6 + turn + passed * 5)) * swell
					return at + (side * math.cos(angle) + up * math.sin(angle)) * far - along * (long * share * fade)
				end
				return spot(piece / pieces), spot((piece - 1) / pieces), thick * (1 - 0.75 * (piece - 0.5) / pieces) * fade * ease(passed / 0.6)
			end)
		end
	end
	local connection: RBXScriptConnection
	local function finish()
		self.Done = true
		connection:Disconnect()
		star.Model:Destroy()
	end
	connection = RunService.PreRender:Connect(function(dt)
		age += dt
		local way = math.min(age / fall.Seconds, 1)
		local before = at
		local grown = ease(age / 1.3)
		swell += (swellTo - swell) * (1 - math.exp(-5 * dt))
		at = start + way_ * way ^ config.Pull
		if first then
			-- In a bow into the other one, softly at both ends.
			local near = ease((age - joinAt) / joinFor)
			local off = CFrame.fromAxisAngle(along, near * 2.4):VectorToWorldSpace(at - first.At)
			at = first.At + off * (1 - near)
			grown *= 1 - 0.6 * near ^ 2
			if near >= 1 or first.Done then
				goneAt = math.min(goneAt, age)
				finish()
				if not first.Done then
					met()
				end
				return
			end
		end
		self.At = at
		speed = (at - before).Magnitude / math.max(dt, 1 / 240)
		local sunk = math.clamp((age - fall.Seconds) / fall.Sink, 0, 1)
		grown *= (1 - ease(sunk)) * swell
		placeStar(star, at - Vector3.new(0, size * 0.7 * ease(sunk), 0), math.max(grown, 0.02), age, way ^ 2)
		if way >= 1 and not touched then
			touched = true
			landed(star.Model)
		end
		if sunk >= 1 then
			finish()
		end
	end)
	return (self :: any) :: Falling
end

-- Two stars have become one: strokes and a ring burst out of it and slow down. `getPlace`: where it is now.
function SunfallEffects.Meet(getPlace: () -> Vector3, size: number, look: Look)
	local low = isLow()
	for index = 1, if low then 8 else 34 do
		local out = random:NextUnitVector()
		local far, thick = size * random:NextNumber(1.8, 3.6), size * random:NextNumber(0.012, 0.03)
		add(shade(look, index), random:NextNumber(0.55, 0.9), 0, function(way)
			local head, tail = 1 - (1 - way) ^ 3, ease(way)
			local place = getPlace()
			return place + out * (size + far * tail), place + out * (size + far * head), thick * (1 - way ^ 2)
		end)
	end
	local pieces = if low then 0 else 36
	for index = 1, pieces do
		local a, b = index / pieces * TAU, (index + 1) / pieces * TAU
		add(dim(look.Core, 0.7), 0.9, 0, function(way)
			local far = size * (1 + 3 * (1 - (1 - way) ^ 3))
			local place = getPlace()
			return place + Vector3.new(math.cos(a), 0.2 * math.sin(a), math.sin(a)) * far, place + Vector3.new(math.cos(b), 0.2 * math.sin(b), math.sin(b)) * far, size * 0.018 * (1 - ease(way))
		end)
	end
end

-- It lands: `radius` studs is the hole.
function SunfallEffects.Land(place: Vector3, radius: number, look: Look, form: number)
	lookForLand()
	local config = SunfallConfig.Burst
	local low = isLow()
	local top = place.Y + 60
	local function onLand(out: Vector3, far: number): Vector3
		local spot = place + out * far
		local hit = findLand(spot.X, spot.Z, top)
		return Vector3.new(spot.X, (if hit then math.clamp(hit.Position.Y, place.Y - 30, top) else place.Y) + 0.7, spot.Z)
	end
	-- Strokes that race out over the land: long ones ahead, short ones close behind.
	local rays = if low then 10 else config.Rays[form]
	for index = 1, rays do
		local turn = index / rays * TAU + random:NextNumber(-0.1, 0.1)
		local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
		local near, far = radius * random:NextNumber(0.1, 0.35), radius * (if index % 3 == 0 then random:NextNumber(1.35, 1.75) else random:NextNumber(0.85, 1.2))
		local from, to = onLand(out, near), onLand(out, far)
		local bend = out:Cross(Vector3.yAxis) * random:NextNumber(-1, 1) * radius * 0.05
		local thick = if index % 5 == 0 then random:NextNumber(1, 1.5) else random:NextNumber(0.3, 0.8)
		add(shade(look, index), random:NextNumber(0.45, 0.75), random:NextNumber(0, 0.06), function(way)
			local head, tail = 1 - (1 - way) ^ 3.2, way ^ 1.5
			local lift = Vector3.new(0, 1.5 + 5 * way, 0)
			return from:Lerp(to, tail) + bend * tail + lift, from:Lerp(to, head) + bend * head + lift, thick * (1 - way ^ 2)
		end)
	end
	-- Two thin rings that run out, the second one later and darker.
	local pieces = if low then 20 else 44
	for ring = 1, if low then 1 else 2 do
		local far = radius * (if ring == 1 then 1.25 else 0.95)
		for index = 1, pieces do
			local a, b = index / pieces * TAU, (index + 1) / pieces * TAU
			local outA, outB = Vector3.new(math.cos(a), 0, math.sin(a)), Vector3.new(math.cos(b), 0, math.sin(b))
			add(if ring == 1 then dim(look.Core, 0.72) else SunfallConfig.Dusk, if ring == 1 then 0.6 else 0.85, (ring - 1) * 0.12, function(way)
				local now = far * (1 - (1 - way) ^ 3)
				local lift = place + Vector3.new(0, 1.6 + 2 * way, 0)
				return lift + outA * now, lift + outB * now, (if ring == 1 then 0.6 else 0.45) * (1 - way ^ 1.6)
			end)
		end
	end
	-- Strands that wind up out of the hole.
	local pillar = if low then 3 else config.Pillar[form]
	for index = 1, pillar do
		wind(place - Vector3.new(0, 4, 0), config.PillarHigh[form] * random:NextNumber(0.55, 1), radius * random:NextNumber(0.16, 0.42), index / pillar * TAU, random:NextNumber(3.5, 6), random:NextNumber(0.28, 0.6), shade(look, index), random:NextNumber(0.9, 1.35), 0.04 + index % 4 * 0.05, 9)
	end
	-- White cracks run on into the ice round it.
	for index = 1, if low then 0 else config.Cracks do
		local turn = index / config.Cracks * TAU + random:NextNumber(-0.2, 0.2)
		local far = radius * 0.86
		local before: Vector3? = nil
		for piece = 1, random:NextInteger(4, 6) do
			local out = Vector3.new(math.cos(turn), 0, math.sin(turn))
			local spot = place + out * far
			local hit = findLand(spot.X, spot.Z, top + 120)
			if not hit or not MeltConfig.IsIceHit(hit) then
				break
			end
			local here = hit.Position + hit.Normal * 0.35
			if before and math.abs(before.Y - here.Y) < 14 then
				local from, thick = before, 0.42 * (1 - piece * 0.12)
				add(CRACK, config.CrackSeconds, 0.05 + piece * 0.035, function(_, age)
					return from, from:Lerp(here, math.min(age / 0.05, 1)), thick * (1 - math.clamp((age - 1.3) / (config.CrackSeconds - 1.3), 0, 1))
				end)
			end
			before = here
			far += radius * random:NextNumber(0.1, 0.2)
			turn += random:NextNumber(-0.14, 0.14)
		end
	end
end

return SunfallEffects
