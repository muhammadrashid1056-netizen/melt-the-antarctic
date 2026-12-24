--!strict
--!native
-- IceShapes: the shape of every ice structure (server only). A shape answers, for a spot in studs from the field's corner,
-- whether there is ice, and which colour band it has (0 = first band, 1 = last). MeltField samples it once at the start.
-- To add a structure: write its two functions here and name it in MeltConfig.Fields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)

export type Shape = {
	IsSolid: (Vector3) -> boolean,
	GetBand: (Vector3) -> number,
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

-- Zone 2: an ice castle (CastleConfig). Four corner towers and a gate in the outer wall, a keep with a hall inside, and a tall
-- spire. Bands: 1 foundation, 2 and 3 roofs, 4 and 5 walls, 6 trims.
local ROOF_LOW, ROOF_HIGH, WALL_LOW, WALL_HIGH, TRIM = 0.25, 0.42, 0.58, 0.75, 0.92

-- A wall's battlements: teeth of one cell on every second cell.
local function isTooth(along: number): boolean
	return along // 4 % 2 == 0
end

-- The band at a spot of the castle, or nil where there is no ice.
local function castleAt(at: Vector3): number?
	local side = math.abs(at.X - CastleConfig.Middle)
	local y, z = at.Y, at.Z
	local wallBand = if y < 5 then 0.05 elseif y + math.noise(at.X / 15, z / 15) * 14 > 24 then WALL_HIGH else WALL_LOW
	-- The hall and its door stay open, whatever stands above them.
	local keep, hall, door = CastleConfig.Keep, CastleConfig.Hall, CastleConfig.Door
	local inHall = side < hall.Half and z > hall.Front and z < hall.Back and y < hall.Height + 4 * math.sqrt(1 - (side / hall.Half) ^ 2)
	local inDoor = side < door.Half and z >= keep.Front - 4 and z <= hall.Front and y < door.Height + math.sqrt(door.Half ^ 2 - side ^ 2)
	if inHall or inDoor then
		return nil
	end
	for _, tower in CastleConfig.Towers do
		local away = math.sqrt((side - tower.Side) ^ 2 + (z - tower.Z) ^ 2)
		if y <= tower.Top then
			local head = y > tower.Top - CastleConfig.HeadHeight
			if away <= tower.Radius + (if head then CastleConfig.Flare else 0) then
				return if head then TRIM else wallBand
			end
		elseif y <= tower.Tip then
			local up = (y - tower.Top) / (tower.Tip - tower.Top)
			if away <= (tower.Radius + CastleConfig.Eaves) * (1 - up) + 0.9 then
				return if up > 0.82 then TRIM elseif up > 0.4 then ROOF_HIGH else ROOF_LOW
			end
		end
	end
	local wall, gate = CastleConfig.Wall, CastleConfig.Gate
	local inFront = math.abs(z - wall.Front) <= wall.Half and side <= wall.Side
	local inBack = math.abs(z - wall.Back) <= wall.Half and side <= wall.Side
	local inSide = math.abs(side - wall.Side) <= wall.Half and z >= wall.Front and z <= wall.Back
	if inFront or inBack or inSide then
		local isGate = inFront and side < gate.Half and y < gate.Height + math.sqrt(gate.Half ^ 2 - side ^ 2)
		if not isGate then
			if y <= wall.Height then
				return if y > wall.Height - 4 then TRIM else wallBand
			elseif y <= wall.Height + 4 and isTooth(if inSide then z else at.X) then
				return TRIM
			end
		end
	end
	if side <= keep.Half and z >= keep.Front and z <= keep.Back then
		if y <= keep.Height then
			return if y > keep.Height - 4 then TRIM else wallBand
		elseif y <= keep.Height + 4 and isTooth(if side > keep.Half - 4 then z else at.X) and (side > keep.Half - 4 or z < keep.Front + 4 or z > keep.Back - 4) then
			return TRIM
		end
	end
	local upper = CastleConfig.UpperKeep
	if side <= upper.Half and z >= upper.Front and z <= upper.Back and y <= upper.Height then
		return if y > upper.Height - 4 then TRIM else wallBand
	end
	return nil
end

IceShapes.Castle = {
	IsSolid = function(at: Vector3): boolean
		return castleAt(at) ~= nil
	end,
	GetBand = function(at: Vector3): number
		return castleAt(at) or WALL_HIGH
	end,
} :: Shape

function IceShapes.Get(name: string): Shape
	local shape = (IceShapes :: any)[name]
	assert(type(shape) == "table", `IceShapes: no shape {name}`)
	return shape
end

return IceShapes
