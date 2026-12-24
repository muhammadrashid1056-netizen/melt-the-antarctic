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

-- Zone 2: an ice castle (CastleConfig) on a slab of ice: eight-sided towers with needle spires, a gate and pointed niches in
-- the outer wall, and a great stepped tower with a hall inside. Bands: 1 foundation, 2 and 3 spires, 4 and 5 walls, 6 trims.
local BASE, ROOF_LOW, ROOF_HIGH, WALL_LOW, WALL_HIGH, TRIM = 0.05, 0.25, 0.42, 0.58, 0.75, 0.92

-- How far a spot is from the middle of an eight-sided tower, measured to its flat sides.
local function eightSided(x: number, z: number): number
	x, z = math.abs(x), math.abs(z)
	return math.max(x, z, (x + z) * 0.7071)
end

local function inArch(along: number, y: number, half: number, height: number): boolean
	return along < half and y < height + (half - along) * CastleConfig.ArchRise
end

local function isTooth(along: number): boolean
	return along // CastleConfig.Tooth % 2 == 0
end

-- The band at a spot of the castle, or nil where there is no ice.
local function castleAt(at: Vector3): number?
	local side = math.abs(at.X - CastleConfig.Middle)
	local y, z = at.Y, at.Z
	local terrace = CastleConfig.Terrace
	if y <= terrace.Height then
		local corner = math.max(side - (terrace.Side - terrace.CutCorner), 0) + math.max(terrace.Front + terrace.CutCorner - z, z - (terrace.Back - terrace.CutCorner), 0)
		if side <= terrace.Side and z >= terrace.Front and z <= terrace.Back and corner <= terrace.CutCorner then
			local onRamp = side < terrace.RampHalf and z < terrace.Front + terrace.RampLength
			if not onRamp or y <= (z - terrace.Front) / terrace.RampLength * terrace.Height then
				return BASE
			end
		end
	end
	-- The gate, the hall and its door stay open, whatever stands above them.
	local wall, gate = CastleConfig.Wall, CastleConfig.Gate
	local centre, hall, door = CastleConfig.Centre, CastleConfig.Hall, CastleConfig.Door
	if z < wall.Front + wall.Half + 4 and inArch(side, y, gate.Half, gate.Height) then
		return nil
	end
	if side < hall.Half and z > hall.Front and z < hall.Back and y < hall.Height + 5 * math.sqrt(1 - (side / hall.Half) ^ 2) then
		return nil
	end
	if z >= centre.Z - centre.Tiers[1].Radius - 8 and z <= hall.Front and inArch(side, y, door.Half, door.Height) then
		return nil
	end
	local wallBand = if y < 9 then BASE elseif y + math.noise(at.X / 24, z / 24) * 10 > 44 then WALL_HIGH else WALL_LOW
	local skirt = CastleConfig.Skirt
	for _, tower in CastleConfig.Towers do
		local away = eightSided(side - tower.Side, z - tower.Z)
		if y <= tower.Top then
			local head = y > tower.Top - CastleConfig.HeadHeight
			local out = if head then CastleConfig.Flare else skirt.Out * math.max(1 - y / skirt.Height, 0)
			if away <= tower.Radius + out then
				return if head then TRIM else wallBand
			end
		elseif y <= tower.Tip then
			local up = (y - tower.Top) / (tower.Tip - tower.Top)
			if away <= (tower.Radius + CastleConfig.SpireFoot) * (1 - up) ^ CastleConfig.SpireCurve + 1.8 then
				return if up > 0.8 then TRIM elseif up > 0.35 then ROOF_HIGH else ROOF_LOW
			end
		end
	end
	local aroundCentre = eightSided(side, z - centre.Z)
	for _, tier in centre.Tiers do
		if aroundCentre <= tier.Radius then
			if y <= tier.Height then
				return if y > tier.Height - 4 then TRIM else wallBand
			elseif y <= tier.Height + 4 and aroundCentre > tier.Radius - 4 and isTooth(side + z) then
				return TRIM
			end
		end
	end
	local inFront = math.abs(z - wall.Front) <= wall.Half and side <= wall.Side
	local inBack = math.abs(z - wall.Back) <= wall.Half and side <= wall.Side
	local inSide = math.abs(side - wall.Side) <= wall.Half and z >= wall.Front and z <= wall.Back
	if inFront or inBack or inSide then
		local niche = CastleConfig.Niche
		if inFront and z < wall.Front - wall.Half + niche.Depth then
			for _, place in niche.Fronts do
				if inArch(math.abs(side - place), y, niche.Half, niche.Height) then
					return nil
				end
			end
		elseif inSide and side > wall.Side + wall.Half - niche.Depth then
			for _, place in niche.Sides do
				if inArch(math.abs(z - place), y, niche.Half, niche.Height) then
					return nil
				end
			end
		end
		if y <= wall.Height then
			return if y > wall.Height - 4 then TRIM else wallBand
		elseif y <= wall.Height + 4 and isTooth(if inSide then z else side) then
			return TRIM
		end
	end
	local buttress = CastleConfig.Buttress
	if y <= buttress.Top and z >= wall.Back and z <= wall.Back + wall.Half + buttress.Out * (1 - y / buttress.Top * 0.7) then
		for _, place in buttress.Backs do
			if math.abs(side - place) <= buttress.Half then
				return wallBand
			end
		end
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
	GetToughness = function(at: Vector3): number
		if at.Y < CastleConfig.Terrace.Height and castleAt(at + Vector3.new(0, 6, 0)) == nil then
			return CastleConfig.FloorFactor
		end
		for _, step in CastleConfig.Tough do
			if at.Y < step.Height then
				return step.Factor
			end
		end
		return 1
	end,
} :: Shape

function IceShapes.Get(name: string): Shape
	local shape = (IceShapes :: any)[name]
	assert(type(shape) == "table", `IceShapes: no shape {name}`)
	return shape
end

return IceShapes
