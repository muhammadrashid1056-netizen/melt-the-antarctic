--!strict
-- IceShardModel: pointed, see-through ice crystals, copied from the shapes in ReplicatedStorage.IceShards (made in Studio):
-- Shard1 to 4 are single splinters, Cluster1 to 3 upright groups. Their facets have their own shades of blue.
-- A helper module; it is not started by Main.client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IceShardModel = {}

IceShardModel.Kinds = 4
IceShardModel.ClusterKinds = 3

-- A copy of one shape. A plain wedge stands in while the shapes are missing.
local function copy(name: string): BasePart
	local folder = ReplicatedStorage:FindFirstChild("IceShards")
	local template = folder and folder:FindFirstChild(name)
	local part: BasePart
	if template and template:IsA("BasePart") then
		part = template:Clone()
	else
		part = Instance.new("WedgePart")
		part.Material = Enum.Material.Glass
		part.Color = Color3.fromRGB(196, 238, 255)
	end
	part.Name = "IceShard"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- `kind`: 1 to Kinds.
function IceShardModel.new(kind: number): BasePart
	return copy(`Shard{kind}`)
end

-- A group of crystals. Also returns its size for a height of 1 stud, and how it is turned when it stands upright.
function IceShardModel.newCluster(kind: number): (BasePart, Vector3, CFrame)
	local part = copy(`Cluster{kind}`)
	return part, part.Size / math.max(part.Size.Z, 0.1), part.CFrame.Rotation
end

-- The size of a crystal of this length (its long side is Z).
function IceShardModel.GetSize(length: number, thickness: number): Vector3
	return Vector3.new(length * thickness, length * thickness * 0.85, length)
end

return IceShardModel
