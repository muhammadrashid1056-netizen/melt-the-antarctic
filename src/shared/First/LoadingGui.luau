--!strict
-- LoadingGui: the loading screen, drawn with Frames only (no image assets): a night sky with stars, an iceberg made of
-- turned squares clipped at a road line, and the text under it. Used in ReplicatedFirst while a place loads (Loading.client)
-- and as the teleport screen (TeleportService:SetTeleportGui) when the Lobby sends a party to the Game.
-- It lives in ReplicatedFirst, so it keeps its own small palette instead of requiring ReplicatedStorage.Shared.

local LoadingGui = {}

local SKY_TOP = Color3.fromRGB(12, 15, 38)
local SKY_BOTTOM = Color3.fromRGB(30, 38, 78)
local ICE_LIGHT = Color3.fromRGB(214, 232, 250)
local ICE_MID = Color3.fromRGB(150, 182, 216)
local ICE_DARK = Color3.fromRGB(96, 122, 160)
local OUTLINE = Color3.fromRGB(8, 10, 26)
local ROAD = Color3.fromRGB(70, 82, 140)
local ACCENT = Color3.fromRGB(70, 210, 240)

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function round(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeColor3 = OUTLINE
	l.TextStrokeTransparency = 0.25
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

-- Returns the ScreenGui (not yet parented) and a function to set the status line ("Loading 40%").
function LoadingGui.Build(title: string, status: string): (ScreenGui, (string) -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoadingScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000

	local sky = frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1) })
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(SKY_TOP, SKY_BOTTOM)
	gradient.Rotation = 90
	gradient.Parent = sky

	-- stars: a fixed scatter
	for index = 1, 46 do
		local size = 2 + (index * 3) % 3
		frame(sky, {
			Position = UDim2.fromScale(((index * 37) % 100) / 100, ((index * 53) % 60) / 100),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 0.2 + ((index * 7) % 5) / 10,
			BackgroundColor3 = Color3.fromRGB(220, 235, 255),
		})
	end

	-- the iceberg: turned squares clipped by a box that ends at the road line
	local scene = frame(sky, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(300, 190),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	})
	local function peak(x: number, size: number, color: Color3)
		local p = frame(scene, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, x, 1, 0),
			Size = UDim2.fromOffset(size, size),
			Rotation = 45,
			BackgroundColor3 = color,
		})
		local stroke = Instance.new("UIStroke")
		stroke.Color = OUTLINE
		stroke.Thickness = 4
		stroke.Parent = p
		round(p, 6)
		return p
	end
	peak(150, 250, ICE_LIGHT) -- the tall one at the back
	peak(72, 150, ICE_MID)
	peak(232, 120, ICE_DARK)
	local snowCap = frame(scene, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 150, 1, -125),
		Size = UDim2.fromOffset(70, 70),
		Rotation = 45,
		BackgroundColor3 = Color3.new(1, 1, 1),
	})
	round(snowCap, 4)

	local road = frame(sky, {
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0, 0, 0.52, 0),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = ROAD,
	})
	frame(road, { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = Color3.fromRGB(235, 242, 255) })
	frame(road, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = Color3.fromRGB(235, 242, 255) })
	for index = 0, 15 do
		frame(road, {
			Position = UDim2.new(index / 16, 6, 0.5, -2),
			Size = UDim2.new(1 / 16, -28, 0, 5),
			BackgroundColor3 = Color3.fromRGB(240, 246, 255),
		})
	end

	label(sky, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.52, 66),
		Size = UDim2.fromOffset(600, 50),
		Text = title,
		TextSize = 40,
	})
	local statusLabel = label(sky, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.52, 120),
		Size = UDim2.fromOffset(600, 30),
		Text = status,
		TextSize = 24,
		TextColor3 = ACCENT,
	})
	return gui, function(text: string)
		statusLabel.Text = text
	end
end

return LoadingGui
