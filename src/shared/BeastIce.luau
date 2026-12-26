--!strict
-- BeastIce: the shape of the ice round the two giants of Zone 1: a coat that follows the frozen animal (BeastConfig.Body),
-- wider at the feet. The server fills it with cells (IceShapes.Beasts);
-- the client draws its surface where this shape runs (ClearIceMesh), so it lies smoothly round the animal.

local BeastConfig = require(script.Parent.Config.BeastConfig)

local BeastIce = {}

local COAT = 3.6 -- studs of ice round the animal
local UNEVEN = 1.1 -- ... give or take
local LEDGE_HEIGHT = 9 -- studs: it froze in layers, that stick out one over the other
local LEDGE_OUT = 2.6 -- ... by up to this much
local CHIP, CHIP_SIZE = 3.4, 10 -- studs: how deep and wide the broken faces are
local MELT = 5 -- studs: how softly the parts of the coat run into each other
local FOOT_FROM, FOOT_WIDER = 14, 0.5 -- below this height the coat gets this much wider for every stud

local MOUND_HEIGHT = 11 -- studs
local MOUND_MELT = 8 -- how softly the coat runs out into the mound

local all: { { BeastConfig.Capsule } } = {}
for _, beast in BeastConfig.Beasts do
	table.insert(all, BeastConfig.PlaceBody(beast))
end

local function join(a: number, b: number, melt: number): number
	local way = math.max(melt - math.abs(a - b), 0) / melt
	return math.min(a, b) - way * way * melt / 4
end

local function getOne(at: Vector3): { BeastConfig.Capsule }
	return all[if at.X < BeastConfig.SplitX then 1 else 2]
end

-- Studs from a spot in the world to the ice's surface: negative in the ice (and in the animal).
function BeastIce.GetDistance(at: Vector3): number
	local one = getOne(at)
	local near = math.huge
	for _, capsule in one do
		local along = capsule.To - capsule.From
		local way = math.clamp((at - capsule.From):Dot(along) / along:Dot(along), 0, 1)
		local far = (at - capsule.From - along * way).Magnitude - capsule.Radius
		near = if near == math.huge then far else join(near, far, MELT)
	end
	local coat = COAT + math.noise(at.X / 15, at.Y / 15, at.Z / 15) * UNEVEN * 2 + math.max(FOOT_FROM - at.Y, 0) * FOOT_WIDER
	-- Layers, a little tilted, each with its own reach.
	local layer = (at.Y + math.noise(at.X / 24, 2, at.Z / 24) * 9 + at.X * 0.12) / LEDGE_HEIGHT
	local reach = math.noise(math.floor(layer) * 7.3, at.X / 30, at.Z / 30)
	coat += (reach + 0.35) * LEDGE_OUT * (1 - (layer % 1) * 0.6)
	-- Broken faces: ridges with flat sides, never deeper than the coat allows.
	coat += (math.abs(math.noise(at.X / CHIP_SIZE, at.Y / (CHIP_SIZE * 1.7), at.Z / CHIP_SIZE + 9)) - 0.12) * CHIP * 2
	near -= math.max(coat, 2.2)
	-- The mound: steep at the edge, flat on top.
	local beast = BeastConfig.Beasts[if at.X < BeastConfig.SplitX then 1 else 2]
	local own = beast.Frozen:PointToObjectSpace(at)
	local from, along = beast.Mound.From, beast.Mound.To - beast.Mound.From
	local way = math.clamp((own - from):Dot(along) / along:Dot(along), 0, 1)
	local off = own - from - along * way
	local out = Vector2.new(off.X, off.Z).Magnitude / (beast.Mound.Radius + math.noise(at.X / 12, 7, at.Z / 12) * 7)
	local up = math.max(own.Y, 0) / (MOUND_HEIGHT + math.noise(at.X / 9, 3, at.Z / 9) * 5)
	near = join(near, ((out ^ 4 + up ^ 4) ^ 0.25 - 1) * MOUND_HEIGHT, MOUND_MELT)
	return near
end

-- Studs to the animal itself: negative inside it.
function BeastIce.GetAnimal(at: Vector3): number
	return BeastConfig.GetDistance(getOne(at), at)
end

-- Where crystals grow out of the foot of its ice: spots on the ground at the edge, and the way out from the animal.
function BeastIce.GetRim(beast: BeastConfig.Beast, count: number, turn: number): { { At: Vector3, Out: Vector3 } }
	local rim = {}
	for step = 1, count do
		local angle = (step + turn) / count * math.pi * 2
		local out = beast.Frozen:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
		local middle = beast.Frozen * beast.Heart
		-- From outside inwards, until there is ice.
		for far = 60, 4, -1 do
			local at = middle + out * far + Vector3.yAxis
			if BeastIce.GetDistance(at) < -2.5 then
				table.insert(rim, { At = at - Vector3.yAxis, Out = out })
				break
			end
		end
	end
	return rim
end

return BeastIce
