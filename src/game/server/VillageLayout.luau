--!strict
--!native
-- VillageLayout: where the ice of the village in Zone 2 is, worked out from VillageConfig (server only). Used by IceShapes, which
-- puts it in the zone's field, and by CastleShell, which builds the models around it. All spots are world positions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local VillageConfig = require(ReplicatedStorage.Shared.Config.VillageConfig)

local CELL = MeltConfig.Cell
local MOST_LAYERS = 3 -- of hidden ice in a small thing
local EDGE = 1 -- studs inside its box where the ice of a small thing starts

export type Spot = { Kit: string, Frame: CFrame, Scale: number, Ice: { VillageConfig.Block }? }

local VillageLayout = {}

local spots: { Spot } = {}
local housesNear: { [number]: { Spot } } = {} -- by cell column
local propAt: { [number]: number } = {} -- the small thing that has this cell, by its place in Spots
local propColumn: { [number]: boolean } = {}

local function columnOf(x: number, z: number): number
	return x // CELL * 10000 + z // CELL
end

local function cellOf(at: Vector3): number
	return columnOf(at.X, at.Z) * 100 + at.Y // CELL
end

local kitFolder = ServerStorage:FindFirstChild("VillageKit")

for number, place in VillageConfig.Places do
	local kit = VillageConfig.Kits[place.Kit]
	local frame = CFrame.new(place.X, VillageConfig.Ground, place.Z) * CFrame.Angles(0, math.rad(place.Turn), 0)
	local spot: Spot = { Kit = place.Kit, Frame = frame, Scale = place.Scale or 1, Ice = kit and kit.Ice }
	spots[number] = spot
	if spot.Ice then
		local reach = 0
		for _, block in spot.Ice do
			for _, corner in { block.Low, block.High, Vector3.new(block.Low.X, 0, block.High.Z), Vector3.new(block.High.X, 0, block.Low.Z) } do
				reach = math.max(reach, Vector2.new(corner.X, corner.Z).Magnitude)
			end
		end
		reach *= spot.Scale
		for x = (place.X - reach) // CELL, (place.X + reach) // CELL do
			for z = (place.Z - reach) // CELL, (place.Z + reach) // CELL do
				local key = x * 10000 + z
				housesNear[key] = housesNear[key] or {}
				table.insert(housesNear[key], spot)
			end
		end
	else
		-- Whole cells wherever it stands, or a thin thing between two cells would have none.
		local model = kitFolder and kitFolder:FindFirstChild(place.Kit)
		local size = (model and model:GetAttribute("Size") or Vector3.new(3, 4, 3)) :: Vector3
		local halfX, halfZ = math.max(size.X / 2 - EDGE, 0), math.max(size.Z / 2 - EDGE, 0)
		local stepsX, stepsZ = math.ceil(halfX), math.ceil(halfZ)
		for stepX = -stepsX, stepsX do
			for stepZ = -stepsZ, stepsZ do
				local at = frame * Vector3.new(if stepsX > 0 then stepX / stepsX * halfX else 0, 0, if stepsZ > 0 then stepZ / stepsZ * halfZ else 0)
				propColumn[columnOf(at.X, at.Z)] = true
				for layer = 0, math.clamp(math.ceil(size.Y / CELL), 1, MOST_LAYERS) - 1 do
					local key = cellOf(Vector3.new(at.X, layer * CELL, at.Z))
					propAt[key] = propAt[key] or number
				end
			end
		end
	end
end

local function inBlock(block: VillageConfig.Block, at: Vector3, scale: number): boolean
	local skin = VillageConfig.Skin / scale
	local low, high = block.Low + Vector3.new(skin, 0, skin), block.High - Vector3.new(skin, 0, skin)
	if at.X < low.X or at.X > high.X or at.Y < low.Y or at.Y > high.Y or at.Z < low.Z or at.Z > high.Z then
		return false
	elseif block.Round then
		local middle, half = (low + high) / 2, (high - low) / 2
		return ((at.X - middle.X) / half.X) ^ 2 + ((at.Z - middle.Z) / half.Z) ^ 2 <= 1
	elseif not block.Gable then
		return true
	end
	local up = (at.Y + VillageConfig.RoofSkin / scale - low.Y) / (high.Y - low.Y)
	local middle, half
	if block.Gable == "X" then
		middle, half = (low.Z + high.Z) / 2, (high.Z - low.Z) / 2
		return math.abs(at.Z - middle) <= half * (1 - up)
	end
	middle, half = (low.X + high.X) / 2, (high.X - low.X) / 2
	return math.abs(at.X - middle) <= half * (1 - up)
end

local function inHouse(spot: Spot, at: Vector3): boolean
	local inside = spot.Frame:PointToObjectSpace(at) / spot.Scale
	for _, block in spot.Ice or {} do
		if inBlock(block, inside, spot.Scale) then
			return true
		end
	end
	return false
end

function VillageLayout.IsHidden(at: Vector3): boolean
	return propAt[cellOf(at)] ~= nil
end

function VillageLayout.IsSolid(at: Vector3): boolean
	if propAt[cellOf(at)] then
		return true
	end
	for _, spot in housesNear[columnOf(at.X, at.Z)] or {} do
		if inHouse(spot, at) then
			return true
		end
	end
	return false
end

function VillageLayout.HasColumn(x: number, z: number): boolean
	local key = columnOf(x, z)
	return housesNear[key] ~= nil or propColumn[key] == true
end

-- Sorts cells (world middles by cell number) by the house or thing they are in: lists of cell numbers, by place in Spots.
function VillageLayout.SortCells(places: { [number]: Vector3 }): { { number } }
	local result: { { number } } = {}
	for number in spots do
		result[number] = {}
	end
	local numberOf: { [Spot]: number } = {}
	for number, spot in spots do
		numberOf[spot] = number
	end
	for index, at in places do
		if at.X >= VillageConfig.ToX then
			continue
		end
		local prop = propAt[cellOf(at)]
		if prop then
			table.insert(result[prop], index)
			continue
		end
		-- The middle of a cell at the edge can lie just outside the ice: the nearest house has it.
		local best, bestDistance: number = nil :: Spot?, math.huge
		for _, spot in housesNear[columnOf(at.X, at.Z)] or {} do
			if inHouse(spot, at) then
				best = spot
				break
			end
			local distance = (spot.Frame.Position - at).Magnitude
			if distance < bestDistance then
				best, bestDistance = spot, distance
			end
		end
		if best then
			table.insert(result[numberOf[best]], index)
		end
	end
	return result
end

VillageLayout.Spots = spots

return VillageLayout
