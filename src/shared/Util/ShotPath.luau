--!strict
-- ShotPath: where something that flies in an arc (ToolConfig.GetShotPlace) comes down. The server and the clients both use
-- it for shots that are not aimed at anything near: into the sky, or too far.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)

local ShotPath = {}

local PIECE = 0.05 -- seconds between two looks

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function look(from: Vector3, way: Vector3): RaycastResult?
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	return workspace:Raycast(from, way, rayParams)
end

-- Seconds after `from` seconds until it touches ice or ground, and the place; after `most` seconds it ends in the air.
function ShotPath.FindLanding(arc: { Speed: number, Gravity: number }, eye: Vector3, velocity: Vector3, from: number, most: number): (number, Vector3, boolean)
	local seconds = from
	local before = ToolConfig.GetShotPlace(arc, eye, velocity, seconds)
	while seconds < most do
		local place = ToolConfig.GetShotPlace(arc, eye, velocity, seconds + PIECE)
		local hit = look(before, place - before)
		if hit then
			return seconds + PIECE * hit.Distance / math.max((place - before).Magnitude, 0.01), hit.Position, true
		end
		seconds += PIECE
		before = place
	end
	return seconds, before, false
end

local MOST_NEAR = 24 -- studs: further round is never looked

-- Is there anything that melts within `radius` studs? Blasts throw pieces of ice only then.
function ShotPath.IsIceNear(place: Vector3, radius: number): boolean
	radius = math.min(radius, MOST_NEAR)
	for _, part in workspace:GetPartBoundsInRadius(place, radius) do
		if part:GetAttribute("Melts") == true or part:GetAttribute("Hp") ~= nil then
			return true
		end
	end
	local region = Region3.new(place - Vector3.one * radius, place + Vector3.one * radius):ExpandToGrid(4)
	local materials, filled = workspace.Terrain:ReadVoxels(region, 4)
	local size = materials.Size
	local corner = region.CFrame.Position - region.Size / 2 + Vector3.one * 2
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				local material = materials[x][y][z]
				if filled[x][y][z] > 0.1 and material ~= Enum.Material.Air and material ~= Enum.Material.Water then
					local at = corner + Vector3.new(x - 1, y - 1, z - 1) * 4
					if (at - place).Magnitude <= radius + 2 and MeltConfig.IsIce(at, material) then
						return true
					end
				end
			end
		end
	end
	return false
end

-- The ground (rock, earth, snow, not ice that melts) between two places.
function ShotPath.FindGround(from: Vector3, to: Vector3): Vector3?
	local hit = look(from, to - from)
	if hit and hit.Instance == workspace.Terrain and not MeltConfig.IsIceHit(hit) then
		return hit.Position
	end
	-- Inside ice that is still there a ray meets nothing: there it is the floor under the ice.
	for _, field in MeltConfig.Fields do
		local a, b = from - field.Corner, to - field.Corner
		if a.Y > MeltConfig.BareHeight and b.Y <= MeltConfig.BareHeight and b.X >= 0 and b.X <= field.CellsX * MeltConfig.Cell and b.Z >= 0 and b.Z <= field.CellsZ * MeltConfig.Cell then
			return from:Lerp(to, (a.Y - MeltConfig.BareHeight) / (a.Y - b.Y))
		end
	end
	return nil
end

return ShotPath
