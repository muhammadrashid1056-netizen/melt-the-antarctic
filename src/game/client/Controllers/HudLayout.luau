--!strict
-- HudLayout: where the always-on HUD buttons sit, so they never overlap on a small phone screen.
--   Menu bar: Shop, Pets, Rewards, Quests, Codes, Settings, Credits as small buttons along the bottom-left. When the row would
--   run into the touch melt and jump buttons (bottom right), it wraps to a second row above the first.
--   Left stack (under the HUD panel): vehicle row, then the deposit buttons. Constants here keep the controllers in step.
-- A ModuleScript used by controllers; it is not started by Main.client.

local UserInputService = game:GetService("UserInputService")

local HudLayout = {}

HudLayout.MenuButtonSize = Vector2.new(58, 44)
HudLayout.MenuGap = 4
HudLayout.Margin = 8
HudLayout.TouchReserve = 250 -- width kept free at the bottom right for the touch Melt and jump buttons
HudLayout.VehicleRowY = 104
HudLayout.DepositRowY = 154
HudLayout.PortraitTouchLift = 130 -- portrait touch: the menu sits above the Melt, jump and thumbstick area instead of beside it
HudLayout.PortraitShift = 60 -- in portrait the zone melt bar sits under the HUD panel, so the left stack moves down

local docked: { [number]: GuiObject } = {}
local leftStack: { { object: GuiObject, x: number, y: number } } = {}
local connected = false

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
end

-- Puts an object in the left stack: x from the left, y is one of VehicleRowY or DepositRowY (moved down in portrait).
function HudLayout.PlaceLeft(object: GuiObject, x: number, y: number)
	table.insert(leftStack, { object = object, x = x, y = y })
	connect()
	layout()
end

-- Puts a button in the menu bar. slot decides the order (1 = leftmost).
function HudLayout.Dock(object: GuiObject, slot: number)
	docked[slot] = object
	if object:IsA("TextButton") then
		object.TextSize = 12
		object.TextWrapped = true
	end
	connect()
	layout()
end

return HudLayout
