--!strict
-- HudLayout: where the always-on HUD buttons sit, so they never overlap on a small phone screen.
--   Menu bar: Shop, Pets, Rewards, Quests plus two pop-up tiles along the bottom-left: "Rides" (the vehicle buttons) and "More"
--   (Codes, Settings, Credits). A tile opens a small grid above the bar; tapping anything in it closes it again. When the bar would
--   run into the touch melt and jump buttons (bottom right), it wraps to a second row above the first.
--   Left stack (under the HUD panel): deposit buttons, then the grenade button. Constants here keep the controllers in step.
--   Weapon bar (WeaponBarController): beside the menu bar, or above it on a narrow screen (GetBarSpace).
--   The bar's height is published as the PlayerGui attribute BottomClear so centred panels (UiSkin) stop above it.
-- A ModuleScript used by controllers; it is not started by Main.client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)

local HudLayout = {}

HudLayout.MenuButtonSize = Vector2.new(58, 44)
HudLayout.MenuGap = 4
HudLayout.Margin = 8
HudLayout.TouchReserve = 250 -- width kept free at the bottom right for the touch Melt and jump buttons
HudLayout.DepositRowY = 104
HudLayout.GrenadeRowY = 154
HudLayout.PopupGap = 4
HudLayout.PopupPadding = 6
HudLayout.PortraitTouchLift = 130 -- portrait touch: the menu sits above the Melt, jump and thumbstick area instead of beside it
HudLayout.PortraitShift = 60 -- in portrait the zone melt bar sits under the HUD panel, so the left stack moves down

-- The pop-up groups: slot is the tile's place in the menu bar, cols and cell shape the grid inside the pop-up.
local GROUPS = {
	Rides = { slot = 5, label = "Rides", cols = 2, cell = Vector2.new(92, 44), color = Color3.fromRGB(60, 150, 200) },
	More = { slot = 6, label = "More", cols = 3, cell = Vector2.new(70, 44), color = Color3.fromRGB(120, 125, 150) },
}
type GroupConfig = { slot: number, label: string, cols: number, cell: Vector2, color: Color3 }
type Group = { config: GroupConfig, tile: TextButton, popup: Frame, items: number }

local docked: { [number]: GuiObject } = {}
local leftStack: { { object: GuiObject, x: number, y: number } } = {}
local groups: { [string]: Group } = {}
local menuGui: ScreenGui? = nil
local listeners: { () -> () } = {}
local connected = false
local menuRight, menuTop, menuRows, menuHidden = 0, 0, 1, false -- the menu bar as it lies now: pixels from the left and from the bottom
local barAbove = 0 -- pixels the weapon bar takes above the menu (0: it is beside it)

-- PlayerGui.MenuOpen: a pop-up is open, so the mouse is free to click it (CameraController).
local function publishOpen()
	local open = false
	for _, group in groups do
		open = open or group.popup.Visible
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		playerGui:SetAttribute("MenuOpen", open)
	end
end

local function closeAll()
	for _, group in groups do
		group.popup.Visible = false
	end
	publishOpen()
end

function HudLayout.IsPortrait(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and camera.ViewportSize.Y > camera.ViewportSize.X
end

local function usingTouch(): boolean
	local ok, preferred = pcall(function()
		return UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end)
	if ok then
		return preferred
	end
	return UserInputService.TouchEnabled
end

local function layout()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local shift = if HudLayout.IsPortrait() then HudLayout.PortraitShift else 0
	for _, entry in leftStack do
		entry.object.Position = UDim2.fromOffset(entry.x, entry.y + shift)
	end
	local touch = usingTouch()
	local portrait = HudLayout.IsPortrait()
	local reserve = if touch and not portrait then HudLayout.TouchReserve else 0
	local lift = if touch and portrait then HudLayout.PortraitTouchLift else 0
	local width = camera.ViewportSize.X - HudLayout.Margin * 2 - reserve
	local pitchX = HudLayout.MenuButtonSize.X + HudLayout.MenuGap
	local pitchY = HudLayout.MenuButtonSize.Y + HudLayout.MenuGap
	local perRow = math.max(1, math.floor((width + HudLayout.MenuGap) / pitchX))
	local slots = {}
	for slot in docked do
		table.insert(slots, slot)
	end
	table.sort(slots)
	for position, slot in slots do
		local object = docked[slot]
		local column = (position - 1) % perRow
		local row = math.floor((position - 1) / perRow)
		object.AnchorPoint = Vector2.new(0, 1)
		object.Size = UDim2.fromOffset(HudLayout.MenuButtonSize.X, HudLayout.MenuButtonSize.Y)
		object.Position = UDim2.new(0, HudLayout.Margin + column * pitchX, 1, -(HudLayout.Margin + lift + row * pitchY))
	end
	local rows = math.max(1, math.ceil(#slots / perRow))
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		playerGui:SetAttribute("BottomClear", HudLayout.Margin + lift + rows * pitchY + math.max(barAbove, 8) + 4)
	end
	menuRight = HudLayout.Margin + math.min(#slots, perRow) * pitchX
	menuTop, menuRows = HudLayout.Margin + lift + rows * pitchY, rows
	for _, group in groups do
		local config = group.config
		local position = table.find(slots, config.slot) or 1
		local column = (position - 1) % perRow
		local row = math.floor((position - 1) / perRow)
		local cols = math.min(config.cols, math.max(1, group.items))
		local popupRows = math.max(1, math.ceil(group.items / config.cols))
		local pad = HudLayout.PopupPadding
		local popupWidth = cols * config.cell.X + (cols - 1) * HudLayout.PopupGap + pad * 2
		local popupHeight = popupRows * config.cell.Y + (popupRows - 1) * HudLayout.PopupGap + pad * 2
		group.popup.Size = UDim2.fromOffset(popupWidth, popupHeight)
		local maxX = math.max(HudLayout.Margin, camera.ViewportSize.X - popupWidth - HudLayout.Margin)
		local x = math.clamp(HudLayout.Margin + column * pitchX, HudLayout.Margin, maxX)
		group.popup.AnchorPoint = Vector2.new(0, 1)
		group.popup.Position = UDim2.new(0, x, 1, -(HudLayout.Margin + lift + row * pitchY + HudLayout.MenuButtonSize.Y + 6))
	end
	-- On a short screen the bar steps aside while a panel is open (UiSkin sets PanelOpen), so the panel can use the whole height.
	local hidden = camera.ViewportSize.Y < 420 and playerGui ~= nil and playerGui:GetAttribute("PanelOpen") == true
	for _, object in docked do
		object.Visible = not hidden
	end
	menuHidden = hidden
	if hidden then
		closeAll()
	end
	for _, listener in listeners do
		listener()
	end
end

local function connect()
	if connected then
		return
	end
	connected = true
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		playerGui:GetAttributeChangedSignal("PanelOpen"):Connect(layout)
	end
end

-- How much of the right edge the touch Melt and jump buttons use (0 with a mouse, or in portrait).
function HudLayout.RightInset(): number
	return if usingTouch() and not HudLayout.IsPortrait() then HudLayout.TouchReserve else 0
end

-- Where the weapon bar goes: the left and right end and its bottom, in pixels (the last one from the bottom of the screen), and
-- whether it hides. Beside the menu buttons if there is room for `least` pixels there, or else above them, `height` high.
function HudLayout.GetBarSpace(least: number, height: number): (number, number, number, boolean)
	local camera = workspace.CurrentCamera
	local right = (if camera then camera.ViewportSize.X else 0) - HudLayout.Margin - HudLayout.RightInset()
	local left = menuRight + HudLayout.Margin
	local beside = menuRows == 1 and right - left >= least
	local above = if beside then 0 else height
	if above ~= barAbove then
		barAbove = above
		local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			playerGui:SetAttribute("BottomClear", menuTop + math.max(barAbove, 8) + 4)
		end
	end
	if beside then
		return left, right, HudLayout.Margin, menuHidden
	end
	return HudLayout.Margin, right, menuTop + 2, menuHidden
end

-- Calls fn now and every time the layout is recalculated (screen size or input type changed).
function HudLayout.OnLayout(fn: () -> ())
	table.insert(listeners, fn)
	connect()
	fn()
end

-- Puts an object in the left stack: x from the left, y is DepositRowY or GrenadeRowY (moved down in portrait).
function HudLayout.PlaceLeft(object: GuiObject, x: number, y: number)
	table.insert(leftStack, { object = object, x = x, y = y })
	connect()
	layout()
end

-- Puts a button in the menu bar. slot decides the order (1 = leftmost). Pressing it closes any open pop-up.
function HudLayout.Dock(object: GuiObject, slot: number, keepPopups: boolean?)
	docked[slot] = object
	if object:IsA("TextButton") then
		object.TextSize = 12
		object.TextWrapped = true
		if not keepPopups then
			object.Activated:Connect(closeAll)
		end
	end
	connect()
	layout()
end

local function ensureGroup(name: string): Group
	local existing = groups[name]
	if existing then
		return existing
	end
	local config: GroupConfig = GROUPS[name]
	if not menuGui then
		local gui = Instance.new("ScreenGui")
		gui.Name = "HudMenus"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 0 -- under the panels, like the rest of the HUD
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		menuGui = gui
	end
	local gui = menuGui :: ScreenGui

	local tile = Instance.new("TextButton")
	tile.Name = "Menu_" .. name
	tile.Text = config.label
	tile.BackgroundColor3 = config.color
	tile.TextColor3 = Color3.new(1, 1, 1)
	tile.Font = Enum.Font.FredokaOne
	tile.Parent = gui

	local popup = Instance.new("Frame")
	popup.Name = "MenuPopup_" .. name
	popup.BackgroundColor3 = UiStyleConfig.Navy
	popup.Visible = false
	popup.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UiStyleConfig.PanelCorner)
	corner.Parent = popup
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyleConfig.Outline
	stroke.Thickness = UiStyleConfig.PanelStroke
	stroke.Parent = popup
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, HudLayout.PopupPadding)
	padding.PaddingBottom = UDim.new(0, HudLayout.PopupPadding)
	padding.PaddingLeft = UDim.new(0, HudLayout.PopupPadding)
	padding.PaddingRight = UDim.new(0, HudLayout.PopupPadding)
	padding.Parent = popup
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(config.cell.X, config.cell.Y)
	grid.CellPadding = UDim2.fromOffset(HudLayout.PopupGap, HudLayout.PopupGap)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.FillDirectionMaxCells = config.cols
	grid.Parent = popup

	local group: Group = { config = config, tile = tile, popup = popup, items = 0 }
	groups[name] = group
	tile.Activated:Connect(function()
		local open = not popup.Visible
		closeAll()
		popup.Visible = open
		publishOpen()
	end)
	HudLayout.Dock(tile, config.slot, true)
	return group
end

-- Moves a button into a pop-up grid ("Rides" or "More"). order is its place in the grid. Pressing it closes the pop-up.
function HudLayout.AddToGroup(groupName: string, object: GuiObject, order: number)
	local group = ensureGroup(groupName)
	group.items += 1
	object.LayoutOrder = order
	object.AnchorPoint = Vector2.zero
	if object:IsA("TextButton") then
		object.TextSize = 14
		object.TextWrapped = true
	end
	object.Parent = group.popup
	if object:IsA("TextButton") then
		object.Activated:Connect(closeAll)
	end
	connect()
	layout()
end

return HudLayout
