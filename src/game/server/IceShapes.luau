--!strict
--!native
-- IceShapes: the shape of every ice structure (server only). A shape answers, for a spot in studs from the field's corner,
-- whether there is ice, and which colour band it has (0 = first band, 1 = last). MeltField samples it once at the start.
-- To add a structure: write its two functions here and name it in MeltConfig.Fields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local CastleLayout = require(script.Parent.CastleLayout)

export type Shape = {
	IsSolid: (Vector3) -> boolean,
	GetBand: (Vector3) -> number,
	IsHidden: ((Vector3) -> boolean)?, -- ice that is not drawn, because a model shows it
	GetGround: ((Vector3) -> number)?, -- height of the hollow's floor, for a shape in a basin (to build it in Studio)
	GetToughness: ((Vector3) -> number)?, -- HP per cell compared with the rest of the structure (1 if left out)
}

local IceShapes = {}

-- Zone 1: a giant wave that froze as it crashed towards the beach (towards -Z). Highest in the middle; its ends bend
-- forward around the player. All numbers in studs.
local WAVE_MIDDLE = 96
local WAVE_HEIGHT = 50

local function waveHeight(x: number): number
	local side = (x - WAVE_MIDDLE) / WAVE_MIDDLE
	return WAVE_HEIGHT * (1 - 0.3 * side * side - 0.32 * side ^ 6) + math.noise(x / 13, 4.2) * 7 + math.noise(x / 5, 9.1) * 2.5
end

-- Where the front stands on the ground.
local function waveFront(x: number): number
	local side = (x - WAVE_MIDDLE) / WAVE_MIDDLE
	return 32 - 16 * side * side + math.noise(x / 17, 1.3) * 4
end

IceShapes.Wave = {
	IsSolid = function(at: Vector3): boolean
		if at.X < 3 or at.X > WAVE_MIDDLE * 2 - 3 then
			return false
		end
		local height = waveHeight(at.X)
		if at.Y > height then
			return false
		end
		local up = at.Y / height
		local scale = height / WAVE_HEIGHT
		local ground = waveFront(at.X)
		-- The face hollows out, then leans over and curls down in a lip.
		local front
		if up < 0.6 then
			front = ground + 9 * scale * math.sin(up / 0.6 * math.pi)
		else
			front = ground - 22 * scale * ((up - 0.6) / 0.4) ^ 0.8
		end
		local back = ground + 45 * scale * (1 - up ^ 1.25) + 5
		local ripple = math.noise(at.X / 6, at.Y / 9, 2.2) * 2.4
		if at.Z >= front + ripple and at.Z <= back + ripple * 1.5 then
			return true
		end
		-- The end of the lip: fingers of frozen water that hang down.
		local tipZ, tipY = ground - 19 * scale, height * 0.93
		local hang = height * (0.12 + 0.2 * math.max(math.noise(at.X / 4.5, 7.7) + 0.25, 0))
		return math.abs(at.Z - tipZ) < 3.4 and at.Y > tipY - hang and at.Y <= tipY
	end,
	GetBand = function(at: Vector3): number
		return at.Y / waveHeight(at.X) * 0.92 + math.noise(at.X / 11, at.Y / 5, at.Z / 11) * 0.3 + 0.04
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

function IceShapes.Get(name: string): Shape
	local shape = (IceShapes :: any)[name]
	assert(type(shape) == "table", `IceShapes: no shape {name}`)
	return shape
end

return IceShapes
