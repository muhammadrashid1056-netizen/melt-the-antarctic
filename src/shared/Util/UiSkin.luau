--!strict
-- UiSkin: gives every control in the player's PlayerGui the shared look from UiStyleConfig. Called once per place from the
-- client Main. It watches PlayerGui, so controls built later (panels opened on demand, rows in lists) are styled as they appear.
--   Text: round font and a dark outline on light text.
--   Buttons: rounded, outlined, light-to-dark gradient. Frames named "Panel" / "EventPanel": navy, outlined, with a golden
--   header bar (when there is a title and an X button) and snow drips along the top edge.
--   Mark any control with the attribute NoSkin = true to leave it alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)

local UiSkin = {}

local player = Players.LocalPlayer
local skipped = {}
for _, name in UiStyleConfig.SkipGuis do
	skipped[name] = true
end

local function skippedGui(instance: Instance): boolean
	local gui = instance:FindFirstAncestorOfClass("ScreenGui")
	if not gui or skipped[gui.Name] then
		return true
	end
	return false
end

local function isLight(color: Color3): boolean
	return color.R > 0.8 and color.G > 0.8 and color.B > 0.8
end

local function ensure(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function skinText(label: GuiObject)
	local text = label :: any
	if text.Font == Enum.Font.Code or text.Font == Enum.Font.RobotoMono then
		return
	end
	text.Font = UiStyleConfig.Font
	if text.TextStrokeTransparency == 1 and isLight(text.TextColor3) then
		text.TextStrokeColor3 = UiStyleConfig.Outline
		text.TextStrokeTransparency = if text.TextSize >= 18 then 0.2 else 0.55
	end
end

local function skinButton(button: TextButton)
	if button:GetAttribute("Skinned") then
		return
	end
	button:SetAttribute("Skinned", true)
	local circle = button:FindFirstChildOfClass("UICorner")
	if not circle then
		circle = ensure(button, "UICorner", "SkinCorner")
		circle.CornerRadius = UDim.new(0, UiStyleConfig.ButtonCorner)
	end
	local stroke = ensure(button, "UIStroke", "SkinStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyleConfig.Outline
	stroke.Thickness = UiStyleConfig.ButtonStroke
	if not button:FindFirstChildOfClass("UIGradient") then
		local gradient = ensure(button, "UIGradient", "SkinGradient")
		gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 200))
		gradient.Rotation = 90
	end
	if button.Text == "X" then
		button.BackgroundColor3 = UiStyleConfig.CloseRed
	end
end

local function drips(panel: Frame, padLeft: number, padTop: number, padRight: number)
	local cap = ensure(panel, "Frame", "SnowCap") :: Frame
	if cap:GetAttribute("Built") then
		return
	end
	cap:SetAttribute("Built", true)
	cap.BackgroundColor3 = UiStyleConfig.Snow
	cap.Position = UDim2.fromOffset(-padLeft - 4, -padTop - 9)
	cap.Size = UDim2.new(1, padLeft + padRight + 8, 0, 14)
	cap.ZIndex = panel.ZIndex + 4
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = cap
	local count = if player:GetAttribute("LowPerformance") then 4 else UiStyleConfig.SnowDrips
	for index = 1, count do
		local width = 14 + (index * 7) % 13
		local height = 12 + (index * 11) % 14
		local drip = Instance.new("Frame")
		drip.Name = "Drip"
		drip.BackgroundColor3 = UiStyleConfig.Snow
		drip.BorderSizePixel = 0
		drip.AnchorPoint = Vector2.new(0.5, 0)
		drip.Position = UDim2.new(index / (count + 1), 0, 0, 6)
		drip.Size = UDim2.fromOffset(width, height)
		drip.ZIndex = panel.ZIndex + 4
		local dripCorner = Instance.new("UICorner")
		dripCorner.CornerRadius = UDim.new(0.5, 0)
		dripCorner.Parent = drip
		drip.Parent = cap
	end
	panel.ClipsDescendants = false
end

-- A centred panel that fills most of the screen is kept clear of the bottom menu row: HudLayout publishes how tall that row
-- is as the PlayerGui attribute BottomClear (the Lobby has none, so nothing changes there).
local SHORT_SCREEN = 420 -- under this height the menu bar hides while a panel is open, so the panel can use the whole screen
local openPanels: { [Frame]: boolean } = {}

local function fitPanel(panel: Frame)
	if panel:GetAttribute("Fitted") then
		return
	end
	panel:SetAttribute("Fitted", true)
	if panel.AnchorPoint ~= Vector2.new(0.5, 0.5) or panel.Position ~= UDim2.fromScale(0.5, 0.5) or (panel.Size.Y.Scale <= 0 and panel.Size.Y.Offset <= 0) then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local scaleY = panel.Size.Y.Scale
	local offsetY = panel.Size.Y.Offset
	local width = panel.Size.X
	local function update()
		local screen = panel:FindFirstAncestorWhichIsA("ScreenGui")
		local clear = playerGui:GetAttribute("BottomClear")
		if not screen or type(clear) ~= "number" then
			return
		end
		local height = screen.AbsoluteSize.Y
		if height < SHORT_SCREEN and playerGui:GetAttribute("PanelOpen") == true then
			clear = 4
		end
		local top = 4
		local bottom = height - clear
		panel.Position = UDim2.new(0.5, 0, 0, (top + bottom) / 2)
		panel.Size = UDim2.new(width.Scale, width.Offset, 0, math.max(120, math.min(scaleY * height + offsetY, bottom - top)))
	end
	update()
	playerGui:GetAttributeChangedSignal("BottomClear"):Connect(update)
	playerGui:GetAttributeChangedSignal("PanelOpen"):Connect(update)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		openPanels[panel] = if panel.Visible then true else nil
		playerGui:SetAttribute("PanelOpen", next(openPanels) ~= nil)
	end)
	if panel.Visible then
		openPanels[panel] = true
		playerGui:SetAttribute("PanelOpen", true)
	end
	local screen = panel:FindFirstAncestorWhichIsA("ScreenGui")
	if screen then
		screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	end
end

local function skinPanel(panel: Frame)
	if panel:GetAttribute("Skinned") then
		return
	end
	panel:SetAttribute("Skinned", true)
	panel.BackgroundColor3 = UiStyleConfig.Navy
	local corner = panel:FindFirstChildOfClass("UICorner") or ensure(panel, "UICorner", "SkinCorner")
	corner.CornerRadius = UDim.new(0, UiStyleConfig.PanelCorner)
	local padding = panel:FindFirstChildOfClass("UIPadding")
	local padLeft = if padding then padding.PaddingLeft.Offset else 0
	local padRight = if padding then padding.PaddingRight.Offset else 0
	local padTop = if padding then padding.PaddingTop.Offset else 0

	local close: TextButton? = nil
	local title: TextLabel? = nil
	for _, child in panel:GetChildren() do
		if child:IsA("TextButton") and child.Text == "X" then
			close = child
		elseif child:IsA("TextLabel") and not title and child.TextSize >= 18 and child.Position.Y.Offset <= 12 then
			title = child
		end
	end
	if not (close and title) then
		-- a small banner panel (the tutorial): keeps its own coloured stroke, gets no header or snow
		if not panel:FindFirstChildOfClass("UIStroke") then
			local stroke = ensure(panel, "UIStroke", "SkinStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = UiStyleConfig.Outline
			stroke.Thickness = UiStyleConfig.PanelStroke
		end
		return
	end
	local stroke = ensure(panel, "UIStroke", "SkinStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyleConfig.Outline
	stroke.Thickness = UiStyleConfig.PanelStroke
	-- A line of text tucked under the title (the Shop's Meltwater, the Pets count) would sit inside the new header bar: it and
	-- everything below it move down a little, and anything sized to the panel's bottom edge loses the same amount.
	local hasSubtitle = false
	for _, child in panel:GetChildren() do
		if child:IsA("TextLabel") and child ~= title and child.Position.Y.Scale == 0 and child.Position.Y.Offset >= 24 and child.Position.Y.Offset <= 40 then
			hasSubtitle = true
		end
	end
	if hasSubtitle then
		local shift = UiStyleConfig.SubtitleShift
		for _, child in panel:GetChildren() do
			if child:IsA("GuiObject") and child ~= title and child ~= close and child.Position.Y.Scale == 0 and child.Position.Y.Offset >= 24 then
				child.Position = UDim2.new(child.Position.X.Scale, child.Position.X.Offset, 0, child.Position.Y.Offset + shift)
				if child.Size.Y.Scale > 0 then
					child.Size = UDim2.new(child.Size.X.Scale, child.Size.X.Offset, child.Size.Y.Scale, child.Size.Y.Offset - shift)
				end
			end
		end
	end
	do
		local header = ensure(panel, "Frame", "SkinHeader") :: Frame
		header.BackgroundColor3 = Color3.new(1, 1, 1)
		header.BorderSizePixel = 0
		header.Position = UDim2.fromOffset(-padLeft, -padTop)
		header.Size = UDim2.new(1, padLeft + padRight, 0, UiStyleConfig.HeaderHeight)
		header.ZIndex = panel.ZIndex -- the ScreenGui orders by ZIndex (Global); the title and X sit above it
		local headerCorner = Instance.new("UICorner")
		headerCorner.CornerRadius = UDim.new(0, UiStyleConfig.PanelCorner)
		headerCorner.Parent = header
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(UiStyleConfig.GoldTop, UiStyleConfig.GoldBottom)
		gradient.Rotation = 90
		gradient.Parent = header
		-- square off the header's lower corners
		local filler = Instance.new("Frame")
		filler.BackgroundColor3 = Color3.new(1, 1, 1)
		filler.BorderSizePixel = 0
		filler.AnchorPoint = Vector2.new(0, 1)
		filler.Position = UDim2.fromScale(0, 1)
		filler.Size = UDim2.new(1, 0, 0, UiStyleConfig.PanelCorner)
		filler.ZIndex = panel.ZIndex
		local fillerGradient = Instance.new("UIGradient")
		fillerGradient.Color = ColorSequence.new(UiStyleConfig.GoldTop, UiStyleConfig.GoldBottom)
		fillerGradient.Rotation = 90
		fillerGradient.Offset = Vector2.new(0, 0.3)
		fillerGradient.Parent = filler
		filler.Parent = header
		local line = Instance.new("Frame")
		line.BackgroundColor3 = UiStyleConfig.Outline
		line.BorderSizePixel = 0
		line.AnchorPoint = Vector2.new(0, 1)
		line.Position = UDim2.fromScale(0, 1)
		line.Size = UDim2.new(1, 0, 0, 3)
		line.ZIndex = panel.ZIndex
		line.Parent = header
		title.ZIndex = panel.ZIndex + 1
		title.TextSize = math.max(title.TextSize, 24)
		title.TextStrokeColor3 = UiStyleConfig.Outline
		title.TextStrokeTransparency = 0
		title.Position = UDim2.fromOffset(title.Position.X.Offset, 6)
		close.Position = UDim2.new(close.Position.X.Scale, close.Position.X.Offset, close.Position.Y.Scale, close.Position.Y.Offset + 2)
		close.ZIndex = panel.ZIndex + 2
	end
	drips(panel, padLeft, padTop, padRight)
end

-- A small HUD card (stats, melt bar, banners): navy and outlined, no header.
local function skinCard(card: Frame)
	if card:GetAttribute("Skinned") then
		return
	end
	card:SetAttribute("Skinned", true)
	card.BackgroundColor3 = UiStyleConfig.Navy
	local corner = card:FindFirstChildOfClass("UICorner") or ensure(card, "UICorner", "SkinCorner")
	corner.CornerRadius = UDim.new(0, 12)
	local stroke = ensure(card, "UIStroke", "SkinStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyleConfig.Outline
	stroke.Thickness = 2
end

local function skin(instance: Instance)
	if skippedGui(instance) or instance:GetAttribute("NoSkin") then
		return
	end
	if instance:IsA("TextButton") then
		skinText(instance)
		skinButton(instance)
	elseif instance:IsA("TextLabel") or instance:IsA("TextBox") then
		skinText(instance)
	elseif instance:IsA("Frame") and (instance.Name == "Panel" or instance.Name == "EventPanel") then
		fitPanel(instance)
		skinPanel(instance)
	elseif instance:IsA("Frame") and table.find(UiStyleConfig.OldPanelColors, instance.BackgroundColor3) then
		skinCard(instance)
	end
end

function UiSkin.Start()
	local gui = player:WaitForChild("PlayerGui")
	for _, descendant in gui:GetDescendants() do
		local ok, err = pcall(skin, descendant)
		if not ok then
			warn(`[UiSkin] {descendant:GetFullName()}: {err}`)
		end
	end
	gui.DescendantAdded:Connect(function(descendant: Instance)
		-- Properties are set right after an object is created and parented; skin on the next step so the final text, colour and
		-- size are the ones that are looked at.
		task.defer(function()
			local ok, err = pcall(skin, descendant)
			if not ok then
				warn(`[UiSkin] {descendant:GetFullName()}: {err}`)
			end
		end)
	end)
end

return UiSkin
