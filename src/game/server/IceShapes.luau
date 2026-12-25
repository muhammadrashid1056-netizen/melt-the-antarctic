--!strict
--!native
-- IceShapes: the shape of every ice structure (server only). A shape answers, for a spot in studs from the field's corner,
-- whether there is ice, and which colour band it has (0 = first band, 1 = last). MeltField samples it once at the start.
-- To add a structure: write its two functions here and name it in MeltConfig.Fields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local CastleLayout = require(script.Parent.CastleLayout)
local MountainHeights = require(script.Parent.MountainHeights)

export type Shape = {
	IsSolid: (Vector3) -> boolean,
	GetBand: (Vector3) -> number,
	IsHidden: ((Vector3) -> boolean)?, -- ice that is not drawn, because a model shows it
	GetGround: ((Vector3) -> number)?, -- height of the hollow's floor, for a shape in a basin (to build it in Studio)
	GetOpen: ((Vector3) -> number)?, -- for a cave: studs of open air around a spot, negative in the rock (to build it in Studio)
	GetWater: ((Vector3) -> number?)?, -- the height of the water that stands there
	GetTop: ((x: number, z: number) -> number)?, -- no ice above this height in the 4-stud column here (saves time building it)
	GetSure: ((x: number, z: number) -> (number, number, number))?, -- by column: no ice below the first height, ice everywhere from the second to the third (saves time)
	GetHanging: ((Vector3) -> number)?, -- how long the icicle on the roof is there
	GetToughness: ((Vector3) -> number)?, -- HP per cell compared with the rest of the structure (1 if left out)
}

local IceShapes = {}

-- Zone 1: the mammoth and the polar bear (BeastConfig), each shut in its own iceberg: at least a cell of ice all round it,
-- straight down to the ground and wider at the foot, with pointed crystals growing out. Between them a lump with a penguin.
type Spike = { Foot: Vector3, Tip: Vector3, Radius: number }
type Frozen = { Middle: Vector3, Body: { BeastConfig.Capsule }, Spikes: { Spike } }

local COAT = 6.6 -- studs of ice round the animal
local FOOT_FROM = 26 -- below this height the ice goes straight down ...
local FOOT_SLOPE = 0.24 -- ... and gets this much wider for every stud
local LUMP_RADIUS, LUMP_HEIGHT = 7.5, 9

local function buildFrozen(corner: Vector3): { Frozen }
	local all = {}
	for index, beast in BeastConfig.Beasts do
		local body = BeastConfig.PlaceBody(beast)
		for _, capsule in body do
			capsule.From -= corner
			capsule.To -= corner
		end
		local rng = Random.new(40 + index)
		local middle = beast.Frozen.Position - corner
		local along, across = beast.Frozen.LookVector, beast.Frozen.RightVector
		local spikes: { Spike } = {}
		for step = 1, 11 do
			local angle = (step + rng:NextNumber(-0.25, 0.25)) / 11 * math.pi * 2
			local out = along * math.cos(angle) + across * math.sin(angle)
			local foot = middle + along * (math.cos(angle) * 31 + 2) + across * math.sin(angle) * 17
			-- Low on the side of the beach, so the animal stays in sight.
			local tall = if out.Z < -0.2 then rng:NextNumber(12, 19) else rng:NextNumber(26, 44)
			table.insert(spikes, { Foot = foot, Tip = foot + out * tall * rng:NextNumber(0.3, 0.5) + Vector3.new(0, tall, 0), Radius = 4.4 + tall * 0.13 })
		end
		-- Two on its back.
		for step = 0, 1 do
			local foot = middle + along * (-8 - step * 13) + Vector3.new(0, 34 - step * 6, 0)
			table.insert(spikes, { Foot = foot, Tip = foot + along * (-9 - step * 7) + across * (step * 10 - 5) + Vector3.new(0, 31 - step * 9, 0), Radius = 9 })
		end
		table.insert(all, { Middle = middle, Body = body, Spikes = spikes })
	end
	return all
end

local beastCorner = MeltConfig.Fields[BeastConfig.Zone].Corner
local frozen = buildFrozen(beastCorner)
local lump = Vector3.zero
for _, penguin in FinaleConfig.Penguins[BeastConfig.Zone] do
	if not penguin.Colony then
		lump = Vector3.new(penguin.X, 0, penguin.Z) - beastCorner
	end
end

local function inFrozen(one: Frozen, at: Vector3): boolean
	if BeastConfig.GetDistance(one.Body, at) < -3 then
		return false -- the animal itself
	end
	local coat = COAT + math.noise(at.X / 13, at.Y / 13, at.Z / 13) * 5
	local below = math.max(FOOT_FROM - at.Y, 0)
	if BeastConfig.GetDistance(one.Body, Vector3.new(at.X, math.max(at.Y, FOOT_FROM), at.Z)) < coat + below * FOOT_SLOPE then
		return true
	end
	for _, spike in one.Spikes do
		local up = (at.Y - spike.Foot.Y) / (spike.Tip.Y - spike.Foot.Y)
		if up >= 0 and up <= 1 then
			local middle = spike.Foot + (spike.Tip - spike.Foot) * up
			if (at - middle).Magnitude < spike.Radius * (1 - up) + 0.9 then
				return true
			end
		end
	end
	return false
end

IceShapes.Beasts = {
	IsSolid = function(at: Vector3): boolean
		local off = at - lump
		local far = (off * Vector3.new(1, LUMP_RADIUS / LUMP_HEIGHT, 1)).Magnitude
		if far < LUMP_RADIUS then
			return true
		end
		return inFrozen(if at.X + beastCorner.X < BeastConfig.SplitX then frozen[1] else frozen[2], at)
	end,
	GetBand = function(at: Vector3): number
		return at.Y / 58 * 0.92 + math.noise(at.X / 11, at.Y / 5, at.Z / 11) * 0.34 + 0.06
	end,
	GetTop = function(x: number, z: number): number
		if math.abs(x - lump.X) < LUMP_RADIUS + 4 and math.abs(z - lump.Z) < LUMP_RADIUS + 4 then
			return 68
		end
		for _, one in frozen do
			local off = Vector3.new(x, 0, z) - one.Middle
			if off.Magnitude < 62 then
				return 68
			end
		end
		return 0
	end,
} :: Shape

-- Zone 2: the ice palace (CastleConfig) on a slab of ice. Walls and hall are real ice behind their models. The towers are
-- too slender for terrain: their ice is hidden, only the models show (CastleShell).

-- How far a spot is from the middle of an eight-sided tower, measured to its flat sides.
local function eightSided(x: number, z: number): number
	x, z = math.abs(x), math.abs(z)
	return math.max(x, z, (x + z) * 0.7071)
end

local function inArch(along: number, y: number, half: number, height: number): boolean
	return along < half and y < height + (half - along) * CastleConfig.ArchRise
end

local function inTerrace(side: number, y: number, z: number): boolean
	local terrace = CastleConfig.Terrace
	if y > terrace.Height or side > terrace.Side or z < terrace.Front or z > terrace.Back then
		return false
	end
	local corner = math.max(side - (terrace.Side - terrace.CutCorner), 0) + math.max(terrace.Front + terrace.CutCorner - z, z - (terrace.Back - terrace.CutCorner), 0)
	local onRamp = side < terrace.RampHalf and z < terrace.Front + terrace.RampLength
	return corner <= terrace.CutCorner and (not onRamp or y <= (z - terrace.Front) / terrace.RampLength * terrace.Height)
end

local function inWalls(side: number, y: number, z: number): boolean
	local hall, door = CastleConfig.Hall, CastleConfig.Door
	if side < hall.Half and z > hall.Front and z < hall.Back and y < hall.Height + 5 * math.sqrt(1 - (side / hall.Half) ^ 2) then
		return false
	end
	if z <= hall.Front and inArch(side, y, door.Half, door.Height) then
		return false
	end
	for _, box in CastleConfig.Boxes do
		if side >= box.Side0 and side <= box.Side1 and z >= box.Z0 and z <= box.Z1 and y <= box.Top then
			return true
		end
	end
	return false
end

-- The slices of towers near each cell column, so a spot only looks at a few of them.
local drumsNear: { [number]: { CastleLayout.Drum } } = {}
for _, drum in CastleLayout.Drums do
	local reach = drum.Radius + 4
	for x = (drum.X - reach) // 4, (drum.X + reach) // 4 do
		for z = (drum.Z - reach) // 4, (drum.Z + reach) // 4 do
			local key = x * 1000 + z
			drumsNear[key] = drumsNear[key] or {}
			table.insert(drumsNear[key], drum)
		end
	end
end

local function inTower(at: Vector3, margin: number): boolean
	local near = drumsNear[at.X // 4 * 1000 + at.Z // 4]
	if near then
		for _, drum in near do
			if at.Y >= drum.Low - margin and at.Y <= drum.High + margin and eightSided(at.X - drum.X, at.Z - drum.Z) <= drum.Radius + margin then
				return true
			end
		end
	end
	return false
end

local function isPlain(at: Vector3): boolean
	local side = math.abs(at.X - CastleConfig.Middle)
	return inTerrace(side, at.Y, at.Z) or inWalls(side, at.Y, at.Z)
end

local function inCastle(at: Vector3): boolean
	return isPlain(at) or inTower(at, 0)
end

IceShapes.Castle = {
	IsSolid = inCastle,
	IsHidden = function(at: Vector3): boolean
		return not isPlain(at) and inTower(at, 3)
	end,
	GetBand = function(at: Vector3): number
		return at.Y / 66 + math.noise(at.X / 24, at.Y / 12, at.Z / 24) * 0.15
	end,
	GetToughness = function(at: Vector3): number
		if at.Y < CastleConfig.Terrace.Height and not inCastle(at + Vector3.new(0, 6, 0)) then
			return CastleConfig.FloorFactor
		end
		local foot = CastleConfig.TowerFoot
		local more = if at.Y < foot.Height and inTower(at, 0) then foot.Factor else 1
		for _, step in CastleConfig.Tough do
			if at.Y < step.Height then
				return step.Factor * more
			end
		end
		return 1
	end,
} :: Shape

-- Zone 3: a frozen lake in a hollow. An oval with bays and headlands, broken up by pressure ridges. Heights are fills: the
-- terrain's surface shows LAKE_LIFT studs higher.
local LAKE_LIFT = 2
local LAKE_SHORE = 32 - LAKE_LIFT -- the ground around it, at y = 0 in the world
local LAKE_MIDDLE = Vector3.new(216, 0, 144)
local LAKE_HALF = Vector3.new(196, 0, 125)

-- How far out a spot is: 0 in the middle, 1 at the shore.
local function lakeReach(x: number, z: number): number
	local dx, dz = (x - LAKE_MIDDLE.X) / LAKE_HALF.X, (z - LAKE_MIDDLE.Z) / LAKE_HALF.Z
	local angle = math.atan2(dz, dx)
	local edge = 0.98 + 0.05 * math.sin(2 * angle + 0.7) + 0.07 * math.sin(3 * angle + 1.9) + 0.035 * math.sin(5 * angle + 0.4) + math.noise(x / 19, z / 19, 5.5) * 0.07
	return math.sqrt(dx * dx + dz * dz) / edge
end

local function lakeFloor(x: number, z: number): number
	local reach = lakeReach(x, z)
	local up = math.clamp((reach - 0.6) / 0.41, 0, 1)
	local deep = 0.5 + math.noise(x / 23, z / 23, 1.7) * 1.3
	return math.max(deep, 0) + (LAKE_SHORE - math.max(deep, 0)) * up * up * (3 - 2 * up)
end

-- Where the sheet was pushed together, 0 to 1.
local function lakeRidge(x: number, z: number): number
	local line = 1 - math.abs(math.noise(x / 46, z / 46, 3.3)) * 9
	local calm = math.clamp((0.93 - lakeReach(x, z)) / 0.12, 0, 1)
	return math.max(line, 0) * calm
end

local function lakeTop(x: number, z: number): number
	local ridge = lakeRidge(x, z)
	return LAKE_SHORE - 0.8 + math.noise(x / 14, z / 14, 8.1) * 0.7 + ridge * (6 + math.noise(x / 9, z / 9, 2.6) * 11)
end

IceShapes.Lake = {
	IsSolid = function(at: Vector3): boolean
		return at.Y >= lakeFloor(at.X, at.Z) and at.Y <= lakeTop(at.X, at.Z) and lakeReach(at.X, at.Z) < 1
	end,
	GetGround = function(at: Vector3): number
		return lakeFloor(at.X, at.Z)
	end,
	GetBand = function(at: Vector3): number
		local under = lakeTop(at.X, at.Z) - at.Y
		if under < 3.4 then
			-- The top: frost on the ridges, along the shore and in drifts; dark clear ice in between.
			local frost = math.noise(at.X / 30, at.Z / 30, 6.2) + math.noise(at.X / 11, at.Z / 11, 4.4) * 0.45
			if frost > 0.2 or lakeRidge(at.X, at.Z) > 0.25 or lakeReach(at.X, at.Z) > 0.94 then
				return 0.9
			end
			return if frost > -0.1 then 0.3 else 0.1
		end
		return math.clamp(0.76 - under / 30 * 0.72 + math.noise(at.X / 13, at.Y / 7, at.Z / 13) * 0.3, 0, 0.79)
	end,
	GetToughness = function(at: Vector3): number
		return if at.Y < 4 then 0.6 else 1 -- the last layer goes faster
	end,
} :: Shape

-- Zone 4: a vast cave deep under the ice. The cave itself (floor, pools, ramp, walls, roof) is saved with the place; it is
-- drawn from the same functions (ServerStorage.LakeBackup.LakeKit.CaveBuilder), so redraw it when you change them. A tunnel
-- comes in high up on the near side (low Z); from a balcony there a ramp runs down along the wall. In the middle lies a big
-- pool with an island, under a crevice in the high roof that shows the night sky. Behind it low steps with pools lead up to
-- a waterfall on the far wall. The ice: pillars and spires along the walls, frozen edges on the steps, and an ice blossom
-- around the crystal on the island.
local CAVE_MIDDLE = Vector3.new(100, 0, 72)
local CAVE_HALF = Vector3.new(138, 0, 120)
local CAVE_FLOOR = 4.4
local CAVE_BALCONY = 44
local FALLS = Vector3.new(100, 0, 197) -- the wall behind the falls: the steps curve around this spot
local SPRING = 78 -- where the water comes out of the wall
local LEDGE = 47 -- the rock it lands on, halfway down
local POOL = Vector3.new(100, 0, 63) -- the big pool in the middle
local POOL_HALF = Vector3.new(62, 0, 57)
local ISLAND = 13

local function facet(u: number): number
	return math.abs((u % 1) * 2 - 1) - 0.5
end

-- Studs to the foot of the wall (negative outside).
local function caveWall(x: number, z: number): number
	local dx, dz = (x - CAVE_MIDDLE.X) / CAVE_HALF.X, (z - CAVE_MIDDLE.Z) / CAVE_HALF.Z
	local angle = math.atan2(dz, dx)
	local edge = 1 + 0.035 * math.sin(3 * angle + 1.1) + 0.03 * math.sin(5 * angle + 0.3) + math.noise(x / 34, z / 34, 3.9) * 0.09
	return (1 - (math.abs(dx) ^ 2.3 + math.abs(dz) ^ 2.3) ^ (1 / 2.3) / edge) * 125
end

-- The pools, from the foot of the falls down to the big one in the middle. Edge: how far from the falls, Top: the water's
-- height, Half: how far to each side there is water; beyond that a dry, mossy slope leads up.
type Step = { Edge: number, Top: number, Half: number }

local STEPS: { Step } = {
	{ Edge = 43, Top = 18, Half = 34 },
	{ Edge = 58, Top = 14.5, Half = 42 },
	{ Edge = 73, Top = 11, Half = 50 },
	{ Edge = 87, Top = 7.5, Half = 58 },
}
local BIG_POOL: Step = { Edge = 0, Top = 4, Half = 999 }

-- The step a spot is on, and how many studs in from its front edge.
local function caveStep(x: number, z: number): (Step?, number)
	local out = math.sqrt(((x - FALLS.X) / 1.15) ^ 2 + (z - FALLS.Z) ^ 2) + math.noise(x / 17, z / 17, 5.5) * 8
	for _, step in STEPS do
		if out < step.Edge then
			return step, step.Edge - out
		end
	end
	local round = math.sqrt(((x - POOL.X) / POOL_HALF.X) ^ 2 + ((z - POOL.Z) / POOL_HALF.Z) ^ 2) + math.noise(x / 26, z / 26, 7.7) * 0.22
	if round < 1 then
		return BIG_POOL, (1 - round) * POOL_HALF.Z
	end
	return nil, 0
end

-- 1 in the middle of the island in the big pool, 0 at its shore.
local function onIsland(x: number, z: number): number
	return math.clamp(1 - (math.sqrt((x - POOL.X) ^ 2 + (z - POOL.Z) ^ 2) + math.noise(x / 8, z / 8, 3.1) * 4) / ISLAND, 0, 1)
end

-- The notch in a step's edge where its water runs over.
local function inNotch(x: number, step: Step): boolean
	return math.abs(x - FALLS.X + math.sin(step.Top) * 9) < 11
end

-- The height of the water there, if there is any.
local function caveWater(x: number, z: number): number?
	local step, into = caveStep(x, z)
	if step and onIsland(x, z) == 0 and math.abs(x - FALLS.X) < step.Half + math.noise(z / 11, step.Top) * 10 and into > (if step.Top > 4 and not inNotch(x, step) then 4.5 else 2) then
		return step.Top
	end
	return nil
end

local function caveFloor(x: number, z: number): number
	local dx, dz = x - CAVE_MIDDLE.X, z - CAVE_MIDDLE.Z
	local floor = CAVE_FLOOR + math.max(math.noise(x / 17, z / 17, 2.2), 0) * 3
	local step, into = caveStep(x, z)
	if step then
		if step.Top == 4 then
			if caveWater(x, z) then
				floor += (-1 - floor) * math.clamp((into - 1) / 9, 0, 1)
			elseif onIsland(x, z) > 0 then
				floor = 3 + math.min(onIsland(x, z) * 9, 3.5)
			end
		elseif caveWater(x, z) then
			floor = step.Top - 3
		elseif inNotch(x, step) then
			floor = step.Top - 3
		else
			-- The rim, lower in the middle, where the water runs over. Dry ground to both sides.
			floor = step.Top + 0.9 + math.max(math.noise(x / 9, z / 9, 1.7), 0) * 2
			if math.abs(dx) > step.Half then
				floor -= 3.5 * (1 - math.clamp(into / 20, 0, 1))
			end
		end
	end
	if z > 184 + math.noise(x / 7, 2.8) * 4 and math.abs(dx) < 31 then
		floor = LEDGE
	end
	local wall = caveWall(x, z)
	local turn = math.atan2(-dx, -dz) -- 0 at the balcony, a quarter turn further at the foot of the ramp
	if math.abs(dx) < 27 and dz < 0 and wall < 34 + math.noise(x / 9, 5.1) * 7 then
		floor = CAVE_BALCONY
	elseif turn > 0 and turn < 1.6 and wall < 23 + math.noise(x / 13, z / 13, 6.6) * 7 then
		floor = math.max(floor, CAVE_BALCONY + (CAVE_FLOOR - CAVE_BALCONY) * math.clamp((turn - 0.22) / 1.25, 0, 1))
	end
	return floor
end

-- Icicles that hang from the roof, one in every square of 20 studs. Short ones over the middle, where the crevice is.
local function caveHanging(x: number, z: number): number
	local longest = 0
	for i = x // 20 - 1, x // 20 + 1 do
		for k = z // 20 - 1, z // 20 + 1 do
			local a, b, c = math.noise(i * 0.73, k * 0.61, 1.5), math.noise(i * 0.57, k * 0.83, 4.5), math.noise(i * 0.91, k * 0.77, 8.5)
			local length = 17 + 32 * c
			if math.abs((i + 0.5) * 20 - FALLS.X) < 46 then
				length = math.min(length, 15)
			end
			local away = math.sqrt((x - (i + 0.5 + a * 0.7) * 20) ^ 2 + (z - (k + 0.5 + b * 0.7) * 20) ^ 2)
			local thick = 5 + length * 0.14
			if away < thick and length > 5 then
				longest = math.max(longest, length * (1 - away / thick) ^ 1.15)
			end
		end
	end
	return longest
end

type Pillar = { X: number, Z: number, Radius: number, Height: number? } -- Height: a spire that ends in a point

local PILLARS: { Pillar } = {
	{ X = 14, Z = 36, Radius = 12 },
	{ X = 10, Z = 84, Radius = 13 },
	{ X = 18, Z = 134, Radius = 12.5 },
	{ X = 44, Z = 172, Radius = 11 },
	{ X = 156, Z = 173, Radius = 11.5 },
	{ X = 184, Z = 138, Radius = 13 },
	{ X = 189, Z = 90, Radius = 11.5 },
	{ X = 185, Z = 42, Radius = 13 },
	{ X = 158, Z = 10, Radius = 10.5 },
	{ X = 44, Z = 10, Radius = 10 },
	{ X = 32, Z = 110, Radius = 10, Height = 74 },
	{ X = 32, Z = 60, Radius = 8, Height = 48 },
	{ X = 168, Z = 114, Radius = 10, Height = 68 },
	{ X = 168, Z = 66, Radius = 8.5, Height = 54 },
	{ X = 134, Z = 8, Radius = 6.5, Height = 26 },
	{ X = 193, Z = 66, Radius = 7, Height = 40 },
	{ X = 70, Z = 8, Radius = 6, Height = 20 },
	{ X = 48, Z = 140, Radius = 7.5, Height = 46 },
	{ X = 152, Z = 144, Radius = 8, Height = 52 },
}

-- How far a pillar has moved to the side at a height (0 = foot, 1 = roof).
local function lean(index: number, up: number): (number, number)
	return math.sin(index * 2.3) * 5 * up, math.cos(index * 1.7) * 5 * up
end

local function caveRoof(x: number, z: number): number
	local rise = 1 - (1 - math.clamp(caveWall(x, z) / 74, 0, 1)) ^ 2
	-- Low over the balcony; from its edge the cave opens up into a high vault.
	local roof = 70 + 70 * rise * math.clamp((z + 34) / 62, 0.12, 1) + facet((x * 0.8 + z * 0.5) / 44) * 8 + facet((z * 0.9 - x * 0.4) / 27) * 5
	roof = math.min(roof, 141)
	-- It comes down to meet every pillar.
	for index, pillar in PILLARS do
		if not pillar.Height then
			local lx, lz = lean(index, 1)
			local away = math.sqrt((x - pillar.X - lx) ^ 2 + (z - pillar.Z - lz) ^ 2)
			roof = math.min(roof, 84 + math.max(away - 5, 0) ^ 1.25 * 1.1)
		end
	end
	return roof - caveHanging(x, z)
end

-- The crevice over the middle, open to the night sky (ZoneLookConfig.Skies.CavernNight).
local function caveSky(x: number, y: number, z: number): number
	if y < 118 then
		return -99
	end
	local along = (z - 75) / 62
	local middle = 100 + (z - 75) * 0.14 + facet(z / 33) * 9
	local half = 21 * math.sqrt(math.max(1 - along * along, 0)) + facet(z / 14 + 0.3) * 4 - (if math.abs(along) > 1 then 20 else 0)
	return math.min(half - math.abs(x - middle), y - 118)
end

-- The cave mouth in the far wall that the water comes out of.
local function caveSpring(x: number, y: number, z: number): number
	if z < 170 then
		return -99
	end
	local edge = math.sqrt(((x - FALLS.X) / 25) ^ 2 + ((y - SPRING) / 19) ^ 2) + facet((x * 0.7 + y * 0.8) / 13) * 0.16
	return math.min((1 - edge) * 20, y - SPRING, 228 - z)
end

-- How deep in the open air of the cave a spot is, in studs (negative: in the rock).
local function caveOpen(x: number, y: number, z: number): number
	local bulge = 9 * math.sin(math.clamp(y / 72, 0, 1) * math.pi)
	local rough = facet((x * 0.7 + y * 0.6 + z * 0.4) / 37) * 9 + facet((z * 0.8 - y * 0.5 + x * 0.2) / 23) * 5
	local wall = caveWall(x, z)
	local floor = caveFloor(x, z)
	local open = math.max(math.min(wall + bulge + rough, (caveRoof(x, z) - y) * 0.8, y - floor), caveSpring(x, y, z), caveSky(x, y, z))
	if open < -15 and wall > -15 and y > -15 and y < floor then
		return -15 -- solid all the way down under the ramp and the pools
	end
	return open
end

-- An ice blossom around the crystal on the island: petals that lean outward.
local function inBlossom(at: Vector3): boolean
	local dx, dz = at.X - POOL.X, at.Z - POOL.Z
	local out = math.sqrt(dx * dx + dz * dz)
	local up = at.Y - 4
	if out > 26 or up > 30 then
		return false
	end
	local petal = (1 + math.cos(math.atan2(dz, dx) * 6)) / 2
	local tall = 3 + 23 * petal + math.noise(dx / 6, dz / 6, 2.6) * 5
	return up < tall and math.abs(out - (9 + up * 0.36)) < 3.4 - 1.4 * up / 30
end

-- Ice that froze over the edges of the steps, to both sides of the running water.
local function inCascades(at: Vector3): boolean
	local step, into = caveStep(at.X, at.Z)
	local side = math.abs(at.X - FALLS.X)
	if side < 19 + math.noise(at.Z / 9, 2.2) * 8 or side > 84 then
		return false
	end
	local lump = 2.5 + math.abs(math.cos(at.X / 4.6)) * 3 + math.noise(at.X / 9, at.Z / 9, 6.1) * 5
	if step and step.Top > 4 and into < 8 then
		return at.Y < step.Top + lump * (1 - into / 9)
	end
	-- Hanging down in front of the edge.
	for _, above in STEPS do
		local out = math.sqrt(((at.X - FALLS.X) / 1.15) ^ 2 + (at.Z - FALLS.Z) ^ 2) + math.noise(at.X / 17, at.Z / 17, 5.5) * 8 - above.Edge
		if out >= 0 and out < lump then
			return at.Y < above.Top + 1 - out * 0.4
		end
	end
	return false
end

local function inPillars(at: Vector3): boolean
	for index, pillar in PILLARS do
		local dx, dz = at.X - pillar.X, at.Z - pillar.Z
		if math.abs(dx) < 32 and math.abs(dz) < 32 then
			local up = (at.Y - 3) / (pillar.Height or 86)
			local lx, lz = lean(index, up)
			local away = math.sqrt((dx - lx) ^ 2 + (dz - lz) ^ 2)
			local thick
			if pillar.Height then
				thick = pillar.Radius * 1.5 * math.max(1 - up, 0) ^ 0.8
			else
				-- Slim in the middle, wide where it grew out of the floor and the roof.
				thick = pillar.Radius * (0.66 + 0.75 * math.abs(up * 2 - 1.05) ^ 2.4)
			end
			local rings = math.noise(at.Y / 6, index * 3.1) * 1.9 + math.noise(dx / 5, at.Y / 14, dz / 5) * 1.5
			if up < 1 and away < thick + (if pillar.Height then rings * (1 - up) else rings) then
				return true
			end
		end
	end
	return false
end

IceShapes.Cavern = {
	IsSolid = function(at: Vector3): boolean
		if not (inBlossom(at) or inPillars(at) or inCascades(at)) then
			return false -- first, because it is quick and true for most spots
		end
		return at.Y >= caveFloor(at.X, at.Z) - 0.5 and caveOpen(at.X, at.Y, at.Z) >= -2
	end,
	GetGround = function(at: Vector3): number
		return caveFloor(at.X, at.Z)
	end,
	GetOpen = function(at: Vector3): number
		return caveOpen(at.X, at.Y, at.Z)
	end,
	GetWater = function(at: Vector3): number?
		return caveWater(at.X, at.Z)
	end,
	GetHanging = function(at: Vector3): number
		return caveHanging(at.X, at.Z)
	end,
	GetBand = function(at: Vector3): number
		if (at - POOL).Magnitude < 36 then
			return math.clamp(0.45 + at.Y / 40 + math.noise(at.X / 6, at.Y / 6, at.Z / 6) * 0.3, 0, 0.99) -- the blossom: pale tips
		end
		return math.clamp(0.16 + at.Y / 90 * 0.42 + math.noise(at.X / 9, at.Y / 7, at.Z / 9) * 0.5, 0, 0.95)
	end,
	GetToughness = function(at: Vector3): number
		return if at.Y < 12 then 3.6 elseif at.Y < 28 then 2 else 1 -- the feet hold everything up
	end,
} :: Shape

-- Zone 5: the ice mountain. MountainHeights gives its big shape; soft ledges and lumps are added here. Solid
-- ice all the way through.
local LEDGE = 30 -- studs from one ledge to the next
local ROUGH_MOST = 6 -- the most roughAt gives, for each (0.5 + steepness)
local CORE_FROM = 9 -- studs behind the surface: from here on the bright ice inside shows in a hole
local MOUNTAIN_BANDS = 8 -- 1, 2 navy; 3, 4 blue; 5, 6 the bright ice inside; 7 pale; 8 snow
local heightRows = MountainHeights
local mountainWide = #heightRows[1] // 2

local function mountainHeight(x: number, z: number): number
	local row = heightRows[z + 1]
	if not row or x < 0 or x >= mountainWide then
		return 0
	end
	local high, low = string.byte(row, x * 2 + 1, x * 2 + 2)
	return (high - 35) * 50 + low - 35
end

-- The height between the middles of the four columns around a spot, and how steep it is there (studs up per stud).
local function mountainAt(atX: number, atZ: number): (number, number)
	local fx, fz = atX / 4 - 0.5, atZ / 4 - 0.5
	local x, z = math.floor(fx), math.floor(fz)
	local tx, tz = fx - x, fz - z
	local a, b, c, d = mountainHeight(x, z), mountainHeight(x + 1, z), mountainHeight(x, z + 1), mountainHeight(x + 1, z + 1)
	local slopeX, slopeZ = (b + d - a - c) / 8, (c + d - a - b) / 8
	return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz, math.min(math.sqrt(slopeX * slopeX + slopeZ * slopeZ), 4)
end

-- 0 to 1 from the foot of a ledge to its top. The ledges lean and wave.
local function ledgeAt(at: Vector3): number
	return ((at.Y + at.X * 0.22 + math.noise(at.X / 46, 3.7, at.Z / 46) * 40) / LEDGE) % 1
end

-- How far the ledges and lumps push the surface out here, in studs of height.
local function roughAt(at: Vector3, height: number, steep: number): number
	local strength = math.min(height / 30, 1) * (0.5 + steep)
	return strength * ((ledgeAt(at) - 0.5) * 6.5 + math.noise(at.X / 17, at.Y / 32, at.Z / 17) * 3.5)
end

IceShapes.Mountain = {
	IsSolid = function(at: Vector3): boolean
		local height, steep = mountainAt(at.X, at.Z)
		local most = (0.5 + steep) * ROUGH_MOST
		if height < 2 or at.Y > height + most then
			return false
		end
		return at.Y < height - most or at.Y < height + roughAt(at, height, steep)
	end,
	GetTop = function(x: number, z: number): number
		local top = 0
		for dz = -1, 1 do
			for dx = -1, 1 do
				top = math.max(top, mountainHeight(x // 4 + dx, z // 4 + dz))
			end
		end
		return if top < 2 then 0 else top + 40
	end,
	GetSure = function(x: number, z: number): (number, number, number)
		local low, steepest = math.huge, 0
		for dz = -2, 2, 4 do
			for dx = -2, 2, 4 do
				local height, steep = mountainAt(x + dx, z + dz)
				low, steepest = math.min(low, height), math.max(steepest, steep)
			end
		end
		return 0, 0, low - (0.5 + steepest) * ROUGH_MOST
	end,
	GetBand = function(at: Vector3): number
		local height, steep = mountainAt(at.X, at.Z)
		local band: number
		local lumps = math.noise(at.X / 34, at.Y / 34, at.Z / 34)
		if (height - at.Y) / (1 + steep) > CORE_FROM then
			band = if (at.Y / 13 + lumps * 1.6) % 2 < 1 then 5 else 6 -- layers
		else
			-- Ridges stick out over the ice around them and carry snow; clefts are dark.
			local x, z = at.X // 4, at.Z // 4
			local around = mountainHeight(x - 4, z) + mountainHeight(x + 4, z) + mountainHeight(x, z - 4) + mountainHeight(x, z + 4)
			local out = (height - around / 4) / (4 + steep * 7)
			local snow = out * 1.1 + (ledgeAt(at) - 0.5) * 0.45 + lumps * 0.5 + (1.9 - steep) * 0.35 + at.Y / 1000
			band = if snow > 0.72 then 8 elseif snow > 0.52 then 7 elseif snow > 0.22 then 4 elseif snow > -0.1 then 3 elseif snow > -0.55 then 2 else 1
		end
		return (band - 0.5) / MOUNTAIN_BANDS
	end,
	GetToughness = function(at: Vector3): number
		local height, steep = mountainAt(at.X, at.Z)
		return if (height - at.Y) / (1 + steep) > CORE_FROM then 0.6 else 1.2 -- soft inside, so a hole goes deep
	end,
} :: Shape

function IceShapes.Get(name: string): Shape
	local shape = (IceShapes :: any)[name]
	assert(type(shape) == "table", `IceShapes: no shape {name}`)
	return shape
end

return IceShapes
