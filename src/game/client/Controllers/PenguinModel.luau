--!strict
-- PenguinModel: a small penguin from simple parts, moved by setting its place every frame (client only, no physics).
-- A helper module for FinaleController; it is not started by Main.client. The origin is between the feet, front is -Z.

local PenguinModel = {}
PenguinModel.__index = PenguinModel

local BACK = Color3.fromRGB(44, 52, 78)
local BELLY = Color3.fromRGB(250, 250, 255)
local ORANGE = Color3.fromRGB(255, 160, 50)
local CHEEK = Color3.fromRGB(255, 205, 90)
local EYE = Color3.fromRGB(18, 20, 32)

export type Pose = { Waddle: number, Flap: number, Lean: number } -- radians; Lean 0 stands, about 1.4 lies flat

local function build(size: number)
	local model = Instance.new("Model")
	model.Name = "Penguin"
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local function piece(name: string, scale: Vector3, offset: CFrame, color: Color3)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = scale * size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = name == "Body"
		local round = Instance.new("SpecialMesh") -- an egg shape from a plain part
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = part
		part.Parent = model
		table.insert(parts, part)
		table.insert(offsets, CFrame.new(offset.Position * size) * offset.Rotation)
	end
	piece("FlipperLeft", Vector3.new(0.2, 1.3, 0.55), CFrame.new(-0.82, 2, 0), BACK)
	piece("FlipperRight", Vector3.new(0.2, 1.3, 0.55), CFrame.new(0.82, 2, 0), BACK)
	piece("Body", Vector3.new(1.7, 2.5, 1.6), CFrame.new(0, 1.4, 0), BACK)
	piece("Belly", Vector3.new(1.36, 2.1, 1.2), CFrame.new(0, 1.3, -0.28), BELLY)
	piece("Head", Vector3.new(1.3, 1.25, 1.25), CFrame.new(0, 2.85, -0.05), BACK)
	piece("Face", Vector3.new(1.02, 0.85, 0.7), CFrame.new(0, 2.76, -0.4), BELLY)
	piece("Beak", Vector3.new(0.32, 0.2, 0.5), CFrame.new(0, 2.68, -0.82), ORANGE)
	piece("EyeLeft", Vector3.new(0.17, 0.22, 0.12), CFrame.new(-0.26, 2.92, -0.69), EYE)
	piece("EyeRight", Vector3.new(0.17, 0.22, 0.12), CFrame.new(0.26, 2.92, -0.69), EYE)
	piece("Scarf", Vector3.new(1.3, 0.3, 1.25), CFrame.new(0, 2.28, -0.03), CHEEK)
	piece("FootLeft", Vector3.new(0.55, 0.2, 0.85), CFrame.new(-0.4, 0.1, -0.2), ORANGE)
	piece("FootRight", Vector3.new(0.55, 0.2, 0.85), CFrame.new(0.4, 0.1, -0.2), ORANGE)
	return setmetatable({ Model = model, Size = size, _parts = parts, _offsets = offsets }, PenguinModel)
end

export type PenguinModel = typeof(build(1))

function PenguinModel.new(size: number): PenguinModel
	return build(size)
end

function PenguinModel.Place(self: PenguinModel, at: CFrame, pose: Pose)
	local base = at * CFrame.Angles(-pose.Lean, 0, pose.Waddle)
	local places = table.create(#self._offsets)
	for index, offset in self._offsets do
		if index <= 2 then
			-- Flippers turn at the shoulder.
			local side = if index == 1 then -1 else 1
			local shoulder = CFrame.new(offset.Position + Vector3.new(0, 0.55 * self.Size, 0))
			places[index] = base * shoulder * CFrame.Angles(0, 0, side * (0.25 + pose.Flap)) * CFrame.new(0, -0.55 * self.Size, 0)
		else
			places[index] = base * offset
		end
	end
	workspace:BulkMoveTo(self._parts, places, Enum.BulkMoveMode.FireCFrameChanged)
end

function PenguinModel.Destroy(self: PenguinModel)
	self.Model:Destroy()
end

return PenguinModel
