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
