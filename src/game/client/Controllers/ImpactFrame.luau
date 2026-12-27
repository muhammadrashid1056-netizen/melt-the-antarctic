--!strict
-- ImpactFrame: one drawn picture, as in an animated film, at the moment something tremendous happens: for four or five frames
-- there is only black ink and white paper. Fine lines run at the thing; the thing itself, your arms with the weapon and the
-- lightning round it are black shapes with a white edge, and streaks cut through them. Our own drawings, put together in several
-- ways (ViewConfig.Impact.Kinds), turned and mirrored another way every time; never the same kind twice in a row. A single
-- picture, or two that follow each other on the same paper, so nothing blinks. A helper module. Nothing with reduced motion; Low Performance: lines and the thing only.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)

local ImpactFrame = {}

local IMPACT = ViewConfig.Impact
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local BRIGHT = 0.5 -- parts of the weapon brighter than this are white
local random = Random.new()
local showing = false
local last = 0

type Page = { Gui: ScreenGui, Paper: Frame, Quarters: { ImageLabel }, Flare: ImageLabel, Cuts: ImageLabel, Streaks: ImageLabel, Edges: ViewportFrame, Shapes: ViewportFrame, Eye: Camera }
local page: Page? = nil

-- Kept, so that its pictures are there at once.
local function getPage(): Page
	if page then
		return page
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ImpactFrame"
	gui.IgnoreGuiInset, gui.DisplayOrder, gui.ResetOnSpawn, gui.Enabled = true, 50, false, false
	local paper = Instance.new("Frame")
	paper.Size, paper.BorderSizePixel = UDim2.fromScale(1, 1), 0
	paper.Parent = gui
	local function layer(z: number, picture: string?): ImageLabel
		local label = Instance.new("ImageLabel")
		label.BackgroundTransparency, label.ZIndex = 1, z
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Image = picture or ""
		label.Parent = gui
		return label
	end
	local eye = Instance.new("Camera")
	eye.Parent = gui
	-- No light in it: every part has exactly the colour it is given.
	local function window(z: number): ViewportFrame
		local new = Instance.new("ViewportFrame")
		new.BackgroundTransparency, new.ZIndex, new.Size = 1, z, UDim2.fromScale(1, 1)
		new.Ambient, new.LightColor = WHITE, BLACK
		new.CurrentCamera = eye
		new.Parent = gui
		return new
	end
	local new = {
		Gui = gui,
		Paper = paper,
		Flare = layer(2, IMPACT.Flare),
		Quarters = { layer(3), layer(3), layer(3), layer(3) },
		Edges = window(4),
		Shapes = window(5),
		Cuts = layer(6, IMPACT.Cuts),
		Streaks = layer(7, IMPACT.Cuts),
		Eye = eye,
	}
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	page = new
	return new
end

function ImpactFrame.Preload()
	task.spawn(function()
		-- A drawing is only there at once if it is on the screen already: dots in the corner that you can't see.
		local keeper = Instance.new("ScreenGui")
		keeper.Name = "ImpactInks"
		keeper.IgnoreGuiInset, keeper.DisplayOrder, keeper.ResetOnSpawn = true, -10, false
		local labels = {}
		local pictures = { IMPACT.Flare, IMPACT.Cuts }
		for _, picture in IMPACT.Quarters do
			table.insert(pictures, picture)
		end
		for index, id in pictures do
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency, label.ImageTransparency = 1, 0.98
			label.Size, label.Position = UDim2.fromOffset(4, 4), UDim2.fromOffset(index * 5, 0)
			label.Image = id
			label.Parent = keeper
			table.insert(labels, label)
		end
		keeper.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		getPage()
		ContentProvider:PreloadAsync(labels)
	end)
end

-- A copy of one part as a flat shape; `wider`: studs added on every side.
local function flat(part: BasePart, color: Color3, wider: number, parent: Instance)
	local copy = part:Clone()
	for _, child in copy:GetChildren() do
		if not child:IsA("DataModelMesh") then
			child:Destroy()
		end
	end
	copy.Material, copy.MaterialVariant, copy.Reflectance, copy.Transparency = Enum.Material.SmoothPlastic, "", 0, 0
	copy.Color = color
	if copy:IsA("MeshPart") then
		copy.TextureID = ""
	elseif copy:IsA("PartOperation") then
		copy.UsePartColor = true
	end
	if wider > 0 then
		copy.Size += Vector3.one * wider * 2
	end
	copy.Parent = parent
end

local function isBright(part: BasePart): boolean
	local arm = part:FindFirstAncestor("Arm")
	if arm and arm:FindFirstChildWhichIsA("Shirt", true) then
		return part.Name:find("Hand") ~= nil -- a sleeve is a picture: the part under it has the colour of skin
	end
	local color = part.Color
	return part.Material == Enum.Material.Neon or color.R * 0.3 + color.G * 0.59 + color.B * 0.11 > BRIGHT
end

-- Fills the page: `thing` as this kind of picture. False if it isn't in view.
local function draw(thing: Model, size: number, larger: number, kind: typeof(IMPACT.Kinds[1])): boolean
	local camera = workspace.CurrentCamera
	local place = thing:GetPivot().Position
	local at, seen = camera:WorldToViewportPoint(place)
	if not seen then
		return false
	end
	local dark = kind.Dark == true
	local ink = if dark then WHITE else BLACK
	local low = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local view = camera.ViewportSize
	local wide = size * view.Y / (2 * math.tan(math.rad(camera.FieldOfView / 2)) * math.max(at.Z, 1)) -- pixels
	-- Right in front of you it would hide the ink.
	local shrunk = math.min(1, view.Y * IMPACT.Most / wide)
	wide *= shrunk
	local new = getPage()
	new.Paper.BackgroundColor3 = if dark then BLACK else WHITE

	-- The four quarters round the thing, each drawing turned so that its corner is there.
	local focus = Vector2.new(at.X, at.Y)
	local half = Vector2.new(math.max(at.X, view.X - at.X), math.max(at.Y, view.Y - at.Y)).Magnitude * 1.02
	local turn, first = random:NextNumber(0, 360), random:NextInteger(0, 3)
	for number, label in new.Quarters do
		local mirrored = random:NextNumber() < 0.5
		local angle = turn + number * 90 - (if mirrored then 90 else 0)
		local middle = Vector2.new(if mirrored then -half / 2 else half / 2, half / 2)
		local cos, sin = math.cos(math.rad(angle)), math.sin(math.rad(angle))
		label.Image = IMPACT.Quarters[kind.Quarters[(number + first) % 4 + 1]]
		label.ImageRectOffset = Vector2.new(if mirrored then 1024 else 0, 0)
		label.ImageRectSize = if mirrored then Vector2.new(-1024, 1024) else Vector2.zero
		label.ImageColor3 = ink
		label.Size = UDim2.fromOffset(half + 1, half + 1)
		label.Position = UDim2.fromOffset(focus.X + middle.X * cos - middle.Y * sin, focus.Y + middle.X * sin + middle.Y * cos)
		label.Rotation = angle
	end
	local function round(label: ImageLabel, across: number, color: Color3, rotation: number, visible: boolean?)
		label.Visible = visible == true
		label.Size, label.Position = UDim2.fromOffset(across, across), UDim2.fromOffset(focus.X, focus.Y)
		label.ImageColor3, label.Rotation = color, rotation
	end
	round(new.Flare, math.max(wide * 3.4, view.Y * 1.1), ink, random:NextNumber(-12, 12), kind.Flare)
	round(new.Cuts, wide * 1.7, if kind.Pale then BLACK else WHITE, random:NextNumber(0, 360), not low)
	round(new.Streaks, half * 1.9, WHITE, random:NextNumber(0, 360), kind.Streaks and not low)

	-- The shapes.
	new.Eye.CFrame, new.Eye.FieldOfView = camera.CFrame, camera.FieldOfView
	local drawn = thing:Clone()
	drawn:ScaleTo(drawn:GetScale() * larger * shrunk)
	local edge = at.Z * IMPACT.Outline * (if dark then 0.14 else 0.5)
	for _, part in drawn:GetDescendants() do
		if part:IsA("BasePart") then
			local bright = isBright(part)
			flat(part, if bright == (kind.Pale == true) then BLACK else WHITE, 0, new.Shapes)
			if not bright then
				flat(part, if kind.Pale then BLACK else WHITE, edge, new.Edges)
			end
		end
	end
	drawn:Destroy()
	if not low then
		local held = camera:FindFirstChild("Viewmodel")
		for _, part in if held then held:GetDescendants() else {} do
			if part:IsA("BasePart") and part.Transparency < 0.5 and part.Size.Magnitude > 0.05 then
				local bright = isBright(part)
				flat(part, if bright then WHITE else BLACK, 0, new.Shapes)
				flat(part, if bright and not dark then BLACK else WHITE, 0.012, new.Edges)
			end
		end
		for _, part in workspace.Terrain:GetChildren() do
			if part.Name == "Lightning" and part:IsA("BasePart") then
				flat(part, ink, 0, new.Shapes)
			end
		end
	end
	return true
end

-- `thing`: what it is about, which is becoming `size` studs across, `larger` times as big as it is. Call it when the lightning
-- round it is there already (BoltEffects): that is drawn too. `pictures`: how many follow each other, 1 if left out.
function ImpactFrame.Show(thing: Model, size: number, larger: number, pictures: number?)
	if showing or GuiService.ReducedMotionEnabled then
		return
	end
	-- Never the same kind twice in a row; those that follow are on the same paper.
	local function pick(dark: boolean?): number
		local fits = {}
		for index, kind in IMPACT.Kinds do
			if index ~= last and (dark == nil or (kind.Dark == true) == dark) then
				table.insert(fits, index)
			end
		end
		return fits[random:NextInteger(1, #fits)]
	end
	local index = pick(nil)
	local dark = IMPACT.Kinds[index].Dark == true
	if not draw(thing, size, larger, IMPACT.Kinds[index]) then
		return
	end
	last = index
	showing = true
	local new = getPage()
	new.Gui.Enabled = true

	local grey = Instance.new("ColorCorrectionEffect")
	grey.Name = "ImpactFrame"
	grey.Saturation, grey.Contrast, grey.Brightness = -1, IMPACT.Contrast, if dark then -0.12 else 0.02
	grey.Parent = Lighting
	task.spawn(function()
		task.wait(IMPACT.Seconds)
		for _ = 2, pictures or 1 do
			new.Edges:ClearAllChildren()
			new.Shapes:ClearAllChildren()
			last = pick(dark)
			if not draw(thing, size, larger, IMPACT.Kinds[last]) then
				break
			end
			task.wait(IMPACT.Seconds)
		end
		new.Gui.Enabled = false
		new.Edges:ClearAllChildren()
		new.Shapes:ClearAllChildren()
		TweenService:Create(grey, TweenInfo.new(IMPACT.Back, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Saturation = 0, Contrast = 0, Brightness = 0 }):Play()
		task.wait(IMPACT.Back)
		grey:Destroy()
		showing = false
	end)
end

return ImpactFrame
