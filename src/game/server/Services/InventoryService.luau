--!strict
-- InventoryService: the shard backpack. Capacity comes from the Backpack Size upgrade.
-- Player attributes (replicated): BackpackCount, BackpackCapacity.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local DataService = require(script.Parent.DataService)

type PlayerData = DataConfig.PlayerData

local InventoryService = {}

local function countOf(data: PlayerData): number
	local total = 0
	for _, amount in data.Backpack do
		total += amount
	end
	return total
end

local function capacityOf(data: PlayerData): number
	return math.floor(UpgradeConfig.GetValue("BackpackSize", data.Upgrades.BackpackSize))
end

local function publish(player: Player, data: PlayerData)
	player:SetAttribute("BackpackCount", countOf(data))
	player:SetAttribute("BackpackCapacity", capacityOf(data))
end

-- Public API ----------------------------------------------------------------

function InventoryService.GetCount(player: Player): number
	local data = DataService.GetData(player)
	return if data then countOf(data) else 0
end

function InventoryService.GetCapacity(player: Player): number
	local data = DataService.GetData(player)
	return if data then capacityOf(data) else 0
end

function InventoryService.GetSpace(player: Player): number
	local data = DataService.GetData(player)
	return if data then math.max(capacityOf(data) - countOf(data), 0) else 0
end

-- Adds up to `amount` shards, as many as fit. Returns how many were added.
function InventoryService.Add(player: Player, shardId: string, amount: number): number
	local data = DataService.GetData(player)
	if not data or not ShardConfig.Shards[shardId] or amount <= 0 then
		return 0
	end
	local added = math.min(math.floor(amount), math.max(capacityOf(data) - countOf(data), 0))
	if added > 0 then
		data.Backpack[shardId] = (data.Backpack[shardId] or 0) + added
		publish(player, data)
	end
	return added
end

-- Empties the backpack and returns what was in it (shard id -> count). Used by deposits.
function InventoryService.TakeAll(player: Player): { [string]: number }
	local data = DataService.GetData(player)
	if not data then
		return {}
	end
	local contents = data.Backpack
	data.Backpack = {}
	publish(player, data)
	return contents
end

-- Removes `fraction` (0 to 1) of every shard type, rounded down, and at least one shard in total when the backpack
-- is not empty. Returns what was removed (shard id -> count); empty when the backpack is empty. Used by the Penguin
-- Thief, which hands the shards back later.
function InventoryService.TakeFraction(player: Player, fraction: number): { [string]: number }
	local data = DataService.GetData(player)
	local taken: { [string]: number } = {}
	if not data or countOf(data) <= 0 then
		return taken
	end
	local total = 0
	local biggestId, biggest = nil, 0
	for shardId, amount in data.Backpack do
		local part = math.floor(amount * math.clamp(fraction, 0, 1))
		if part > 0 then
			taken[shardId] = part
			total += part
		end
		if amount > biggest then
			biggestId, biggest = shardId, amount
		end
	end
	if total == 0 and biggestId then
		taken[biggestId] = 1
	end
	for shardId, amount in taken do
		data.Backpack[shardId] -= amount
		if data.Backpack[shardId] <= 0 then
			data.Backpack[shardId] = nil
		end
	end
	publish(player, data)
	return taken
end

-- Call after anything that changes capacity, such as buying a Backpack Size level.
function InventoryService.Refresh(player: Player)
	local data = DataService.GetData(player)
	if data then
		publish(player, data)
	end
end

function InventoryService.Start()
	DataService.OnPlayerReady(publish)
end

return InventoryService
