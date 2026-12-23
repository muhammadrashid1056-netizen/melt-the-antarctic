--!strict
-- IceShapes: the shape of every ice structure (server only). A shape answers, for a spot in studs from the field's corner,
-- whether there is ice, and which colour band it has (0 = first band, 1 = last). MeltField samples it once at the start.
-- To add a structure: write its two functions here and name it in MeltConfig.Fields.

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

function IceShapes.Get(name: string): Shape
	local shape = (IceShapes :: any)[name]
	assert(type(shape) == "table", `IceShapes: no shape {name}`)
	return shape
end

return IceShapes
