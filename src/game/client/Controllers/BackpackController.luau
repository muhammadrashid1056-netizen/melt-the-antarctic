--!strict
-- BackpackController: shows "Backpack full" while the backpack is full (the server already stops
-- collecting at that point; this tells the player why and what to do), and a banner for each sale.
-- Reads the BackpackCount and BackpackCapacity player attributes set by InventoryService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local SOLD_COLOR = Color3.fromRGB(30, 140, 90)

local function onSold(count: number, meltwater: number)
	local shards = if count == 1 then "1 shard" else `{count} shards`
	NotificationController.Show(`Sold {shards} for {meltwater} Meltwater`, 2, SOLD_COLOR)
end

function BackpackController.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild("Sold") :: RemoteEvent).OnClientEvent:Connect(onSold)

	player:GetAttributeChangedSignal("BackpackCount"):Connect(refresh)
	player:GetAttributeChangedSignal("BackpackCapacity"):Connect(refresh)
	refresh()
end

return BackpackController
