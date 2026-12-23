--!strict
-- IceShardModel: pointed, see-through ice crystals, copied from the shapes in ReplicatedStorage.IceShards (made in Studio).
-- A helper module; it is not started by Main.client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IceShardModel = {}

IceShardModel.Kinds = 4

-- `kind`: 1 to Kinds. A plain wedge stands in while the shapes are missing.
function IceShardModel.new(kind: number): BasePart
	local folder = ReplicatedStorage:FindFirstChild("IceShards")
	local template = folder and folder:FindFirstChild(`Shard{kind}`)
	local part: BasePart
	if template and template:IsA("BasePart") then
		part = template:Clone()
	else
		part = Instance.new("WedgePart")
		part.Material = Enum.Material.Glass
	end
	part.Name = "IceShard"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- The size of a crystal of this length (its long side is Z).
function IceShardModel.GetSize(length: number, thickness: number): Vector3
	return Vector3.new(length * thickness, length * thickness * 0.85, length)
end

return IceShardModel
