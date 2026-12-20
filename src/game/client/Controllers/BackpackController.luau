--!strict
-- BackpackController: shows "Backpack full" while the backpack is full. The server already stops
-- collecting at that point; this tells the player why and what to do.
-- Reads the BackpackCount and BackpackCapacity player attributes set by InventoryService.

local Players = game:GetService("Players")

local NotificationController = require(script.Parent.NotificationController)

local BackpackController = {}

local player = Players.LocalPlayer

local FULL_KEY = "BackpackFull"
local FULL_TEXT = "Backpack full! Sell your shards at the deposit."
local FULL_COLOR = Color3.fromRGB(190, 70, 40)

local function isFull(): boolean
	local count = player:GetAttribute("BackpackCount")
	local capacity = player:GetAttribute("BackpackCapacity")
	return type(count) == "number" and type(capacity) == "number" and capacity > 0 and count >= capacity
end

local function refresh()
	if isFull() then
		NotificationController.Pin(FULL_KEY, FULL_TEXT, FULL_COLOR)
	else
		NotificationController.Unpin(FULL_KEY)
	end
end

function BackpackController.IsFull(): boolean
	return isFull()
end

function BackpackController.Start()
	player:GetAttributeChangedSignal("BackpackCount"):Connect(refresh)
	player:GetAttributeChangedSignal("BackpackCapacity"):Connect(refresh)
	refresh()
end

return BackpackController
