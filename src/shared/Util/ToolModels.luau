--!strict
-- ToolModels: builds each melting tool from a few parts. The server puts one in a character's hand (what others see), the
-- client puts one in the first-person hand. The grip is at the model's pivot and the tool points along -Z.
-- The attachment "Tip" on the Handle is where the flame comes out.

local ToolModels = {}

type Piece = { Shape: Enum.PartType, Size: Vector3, At: CFrame, Color: Color3, Material: Enum.Material }

local BLOCK, BALL, TUBE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local PLASTIC, METAL, NEON, GLASS = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon, Enum.Material.Glass
local STEEL = Color3.fromRGB(176, 184, 196)
local DARK = Color3.fromRGB(52, 56, 68)
local BRASS = Color3.fromRGB(232, 180, 72)

local function piece(shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Piece
	return { Shape = shape, Size = size, At = at, Color = color, Material = material }
end

-- A tube along the tool's length (Z), and one standing upright (Y).
local function barrel(length: number, width: number, x: number, y: number, z: number, color: Color3, material: Enum.Material): Piece
	return piece(TUBE, Vector3.new(length, width, width), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), color, material)
end
local function post(length: number, width: number, x: number, y: number, z: number, color: Color3, material: Enum.Material): Piece
	return piece(TUBE, Vector3.new(length, width, width), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2), color, material)
end

local RED = Color3.fromRGB(222, 56, 52)
local PURPLE = Color3.fromRGB(190, 90, 255)
local LAVA = Color3.fromRGB(255, 110, 30)

-- The first piece is the Handle.
local MODELS: { [string]: { Tip: Vector3, Pieces: { Piece } } } = {
	-- A chunky pocket lighter, held upright with the flame on top.
	Lighter = {
		Tip = Vector3.new(0, 0.86, -0.02),
		Pieces = {
			piece(BLOCK, Vector3.new(0.44, 0.86, 0.28), CFrame.new(0, 0.12, 0), RED, PLASTIC),
			piece(BLOCK, Vector3.new(0.46, 0.08, 0.3), CFrame.new(0, 0.56, 0), Color3.fromRGB(255, 236, 214), PLASTIC),
			piece(BLOCK, Vector3.new(0.4, 0.18, 0.26), CFrame.new(0, 0.68, 0), STEEL, METAL),
			piece(TUBE, Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0.78, 0.09), DARK, METAL),
			piece(BLOCK, Vector3.new(0.09, 0.12, 0.09), CFrame.new(0, 0.8, -0.06), BRASS, METAL),
		},
	},
	-- A gas bottle you hold, with a bent brass nozzle.
	Blowtorch = {
		Tip = Vector3.new(0, 0.62, -1.3),
		Pieces = {
			post(1.1, 0.5, 0, -0.1, 0, Color3.fromRGB(58, 132, 214), PLASTIC),
			post(0.12, 0.54, 0, 0.2, 0, Color3.fromRGB(255, 236, 214), PLASTIC),
			post(0.22, 0.3, 0, 0.54, 0, DARK, METAL),
			barrel(0.8, 0.17, 0, 0.62, -0.42, STEEL, METAL),
			barrel(0.44, 0.3, 0, 0.62, -1.06, BRASS, METAL),
			piece(BALL, Vector3.one * 0.24, CFrame.new(0.2, 0.6, 0.04), RED, PLASTIC),
		},
	},
	-- A big magnifying glass that focuses sunlight.
	SolarLens = {
		Tip = Vector3.new(0, 0.98, -0.16),
		Pieces = {
			post(0.9, 0.22, 0, -0.05, 0, Color3.fromRGB(124, 78, 48), Enum.Material.Wood),
			post(0.1, 0.28, 0, 0.4, 0, BRASS, METAL),
			barrel(0.16, 1.2, 0, 0.98, 0, BRASS, METAL),
			barrel(0.2, 1, 0, 0.98, 0, Color3.fromRGB(196, 238, 255), GLASS),
			barrel(0.22, 0.3, 0, 0.98, 0, Color3.fromRGB(255, 240, 150), NEON),
		},
	},
	Flamethrower = {
		Tip = Vector3.new(0, 0.42, -2),
		Pieces = {
			piece(BLOCK, Vector3.new(0.26, 0.7, 0.34), CFrame.new(0, -0.05, 0.05) * CFrame.Angles(-0.25, 0, 0), DARK, PLASTIC),
			barrel(1.5, 0.42, 0, 0.42, -0.35, RED, PLASTIC),
			barrel(0.8, 0.24, 0, 0.42, -1.4, STEEL, METAL),
			barrel(0.28, 0.42, 0, 0.42, -1.85, BRASS, METAL),
			barrel(1, 0.46, 0.4, 0.3, 0.05, Color3.fromRGB(255, 196, 60), PLASTIC),
		},
	},
	PlasmaDrill = {
		Tip = Vector3.new(0, 0.42, -1.95),
		Pieces = {
			piece(BLOCK, Vector3.new(0.26, 0.7, 0.34), CFrame.new(0, -0.05, 0.05) * CFrame.Angles(-0.25, 0, 0), DARK, PLASTIC),
			barrel(1.1, 0.62, 0, 0.42, -0.2, Color3.fromRGB(236, 238, 248), PLASTIC),
			barrel(0.12, 0.7, 0, 0.42, -0.42, PURPLE, NEON),
			barrel(0.12, 0.7, 0, 0.42, 0.05, PURPLE, NEON),
			barrel(0.4, 0.5, 0, 0.42, -0.95, DARK, METAL),
			barrel(0.4, 0.34, 0, 0.42, -1.3, STEEL, METAL),
			barrel(0.5, 0.16, 0, 0.42, -1.7, PURPLE, NEON),
		},
	},
	LavaCannon = {
		Tip = Vector3.new(0, 0.5, -1.95),
		Pieces = {
			piece(BLOCK, Vector3.new(0.28, 0.7, 0.36), CFrame.new(0, -0.05, 0.05) * CFrame.Angles(-0.25, 0, 0), DARK, PLASTIC),
			barrel(2, 0.8, 0, 0.5, -0.5, Color3.fromRGB(74, 60, 60), Enum.Material.Slate),
			barrel(0.16, 0.88, 0, 0.5, -0.9, LAVA, NEON),
			barrel(0.16, 0.88, 0, 0.5, -0.3, LAVA, NEON),
			barrel(0.45, 1, 0, 0.5, -1.7, DARK, METAL),
			barrel(0.47, 0.66, 0, 0.5, -1.71, LAVA, NEON),
		},
	},
}

-- An unwelded model at the origin. Unknown ids get the Lighter.
function ToolModels.Build(toolId: string): Model
	local spec = MODELS[toolId] or MODELS.Lighter
	local model = Instance.new("Model")
	model.Name = toolId
	for index, item in spec.Pieces do
		local part = Instance.new("Part")
		part.Name = if index == 1 then "Handle" else "Piece"
		part.Shape = item.Shape
		part.Size = item.Size
		part.CFrame = item.At
		part.Color = item.Color
		part.Material = item.Material
		part.Transparency = if item.Material == GLASS then 0.45 else 0
		part.CastShadow = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.Parent = model
		if index == 1 then
			model.PrimaryPart = part
			part.PivotOffset = item.At:Inverse()
			local tip = Instance.new("Attachment")
			tip.Name = "Tip"
			tip.CFrame = item.At:ToObjectSpace(CFrame.new(spec.Tip))
			tip.Parent = part
		end
	end
	return model
end

return ToolModels
