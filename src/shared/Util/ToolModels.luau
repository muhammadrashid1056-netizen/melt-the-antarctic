--!strict
-- ToolModels: the model of each melting tool: a real one from ReplicatedStorage.WeaponModels (kept in the place, made ready so
-- that the grip is the pivot), or else one built from a few parts. The server puts one in a character's hand (what others see), the
-- client puts one in the first-person hand. The grip is at the model's pivot and the tool points along -Z.
-- The attachment "Tip" on the Handle is where the flame comes out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)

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
-- What the stronger forms change on the real models.
local DRESS: { [string]: (Model, number, WeaponLookConfig.Form) -> () } = {
	Lighter = function(model, form, look)
		-- Dark steel with brass, then bronze, gold and white gold.
		local body = if form == 2 then Color3.fromRGB(112, 88, 54) elseif form == 3 then Color3.fromRGB(226, 160, 48) else Color3.fromRGB(240, 232, 214)
		for _, part in model:GetChildren() do
			if form >= 2 and part:IsA("BasePart") then
				if part.Name == "Body" or part.Name == "Handle" then
					part.Color = body
					part.Reflectance = 0.2
				elseif part.Name == "Gold" and form >= 3 then
					part.Color = if form == 3 then Color3.fromRGB(70, 44, 30) else Color3.fromRGB(232, 172, 66)
				elseif part.Name == "Amber" or part.Name == "Core" then
					part.Color = look.Color
				end
			end
		end
	end,
	EmberAxe = function(model, _, look)
		-- The crystals take the form's colour; facets in two shades, so that they catch the eye.
		local light = false
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") then
				if part.Name == "Crystal" then
					part.Color = look.Color:Lerp(look.Core, 0.15)
				elseif part.Name == "Facet" then
					light = not light
					part.Color = look.Color:Lerp(look.Core, if light then 0.2 else 0.42)
				elseif part.Name == "Core" then
					part.Color = look.Color:Lerp(look.Core, 0.45)
				end
			end
		end
	end,
}

-- The other weapons: every part takes the colour of its form (WeaponLookConfig.Parts), what glows that of its flame, and the
-- rocket at the muzzle is painted like the one that flies.
for toolId, forms in WeaponLookConfig.Parts do
	DRESS[toolId] = function(model, form, look)
		local colors = forms[form] or {}
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				local kind = part:GetAttribute("Kind") or part.Name -- the drill's bit is a Load, and painted too
				local color = colors[kind]
				if part:GetAttribute("Paint") then
					ToolModels.PaintRocket(part, form)
				elseif kind == "Core" then
					part.Color = Color3.new(0, 0, 0):Lerp(look.Color:Lerp(look.Core, if part:GetAttribute("From") then 0 else 0.35), if part:GetAttribute("From") then 0.42 else 0.58) -- at full brightness it would glare
				elseif color then
					part.Color = color
				end
			end
		end
	end
end

-- A piece of a paper rocket: its attribute Paint says which of the colours it has (WeaponLookConfig.Rockets).
function ToolModels.PaintRocket(part: BasePart, form: number)
	local paint = part:GetAttribute("Paint")
	local color = if type(paint) == "number" then WeaponLookConfig.Rockets[form][paint] else nil
	if color then
		part.Color = color
	end
end

local function cloneReal(toolId: string, form: number, name: string?): Model?
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local real = folder and folder:FindFirstChild(name or toolId)
	if not real or not real:IsA("Model") or not real.PrimaryPart then
		return nil
	end
	local model = real:Clone()
	model:PivotTo(CFrame.identity)
	-- Parts that only some forms have.
	for _, part in model:GetDescendants() do
		local first, last = part:GetAttribute("From"), part:GetAttribute("Upto")
		if (type(first) == "number" and form < first) or (type(last) == "number" and form > last) then
			part:Destroy()
		end
	end
	local dress = DRESS[toolId]
	if dress then
		dress(model, form, WeaponLookConfig.Get(toolId, form, Color3.new(1, 1, 1)))
	end
	return model
end

-- What goes with a weapon on the back of who carries it (the Flamethrower's tanks), at the middle of the back, or nil.
function ToolModels.BuildBack(toolId: string, form: number): Model?
	return cloneReal(toolId, form, toolId .. "Back")
end

-- The Storm Ring, round the Y axis of its pivot, or nil.
function ToolModels.BuildRing(form: number): Model?
	return cloneReal("StormCoil", form, "StormRing")
end

-- `form`: 1 to 4, how strong it looks (ToolConfig.GetForm).
function ToolModels.Build(toolId: string, form: number?): Model
	local real = cloneReal(toolId, form or 1)
	if real then
		return real
	end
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
