--!strict
-- ShardService: shard drops from broken blocks, and automatic pickup.
--
-- Drops exist only as server data; clients draw them. Any player can collect any drop.
--   ShardsDropped(drops)            server -> clients: new drops, as { {id, shardId, amount, x, y, z, fromX, fromY, fromZ} }
--   ShardsCollected(ids, collector) server -> clients: these drops were collected by that player
--   ShardsRemoved(ids)              server -> clients: these drops expired or were cleared
-- Pickup: every PickupTick, a drop within a player's Pickup Range (upgrade) goes into their backpack
-- if it has room. If only part fits, the rest stays on the ground.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local InventoryService = require(script.Parent.InventoryService)
local MonetizationService = require(script.Parent.MonetizationService)
local Remotes = require(script.Parent.Parent.Remotes)

type Drop = {
	Id: number,
	ZoneId: number,
	ShardId: string,
	Amount: number,
	Position: Vector3,
	From: Vector3,
	CollectableAt: number,
	ExpiresAt: number,
}

local ShardService = {}

local drops: { [number]: Drop } = {}
local nextId = 0
local random = Random.new()

local droppedRemote: RemoteEvent
local collectedRemote: RemoteEvent
local removedRemote: RemoteEvent

local function encode(drop: Drop): { any }
	return {
		drop.Id,
		drop.ShardId,
		drop.Amount,
		drop.Position.X,
		drop.Position.Y,
		drop.Position.Z,
		drop.From.X,
		drop.From.Y,
		drop.From.Z,
	}
end

-- Rounds a fractional shard count up or down at random, so 2.4 gives 3 shards 40% of the time.
local function randomRound(value: number): number
	local whole = math.floor(value)
	return if random:NextNumber() < value - whole then whole + 1 else whole
end

local function spawnDrops(zoneId: number, centre: Vector3, groundY: number, shardId: string, total: number)
	if total <= 0 then
		return
	end
	local count = math.min(total, ShardConfig.MaxDropsPerBlock)
	local base = math.floor(total / count)
	local extra = total - base * count
	local now = os.clock()
	local encoded = {}

	for i = 1, count do
		nextId += 1
		local angle = random:NextNumber() * math.pi * 2
		local distance = random:NextNumber() * ShardConfig.ScatterRadius
		local drop: Drop = {
			Id = nextId,
			ZoneId = zoneId,
			ShardId = shardId,
			Amount = base + (if i <= extra then 1 else 0),
			Position = Vector3.new(centre.X + math.cos(angle) * distance, groundY, centre.Z + math.sin(angle) * distance),
			From = centre,
			CollectableAt = now + ShardConfig.PickupDelay,
			ExpiresAt = now + ShardConfig.DespawnTime,
		}
		drops[drop.Id] = drop
		table.insert(encoded, encode(drop))
	end
	droppedRemote:FireAllClients(encoded)
end

local function onBlockBroken(player: Player, broken: IceService.BrokenBlock)
	local zone = ZoneConfig.Zones[broken.ZoneId]
	local data = DataService.GetData(player)
	if not zone or not data then
		return
	end
	-- Based on the zone's solo HP, so the shards per block don't change with party size.
	local yield = UpgradeConfig.GetValue("MiningYield", data.Upgrades.MiningYield) * BoostService.GetMultiplier(player, "ShardYield")
	local total = randomRound(zone.BlockHp * zone.ShardsPerHp * yield * (if broken.Snow then ZoneConfig.SnowShardFactor else 1))
	local groundY = broken.Position.Y - zone.BlockSize / 2 + 0.5
	spawnDrops(broken.ZoneId, broken.Position, groundY, zone.DropShard, total)
end

local function pickupTick()
	local now = os.clock()
	local expired = {}
	for id, drop in drops do
		if now >= drop.ExpiresAt then
			drops[id] = nil
			table.insert(expired, id)
		end
	end
	if #expired > 0 then
		removedRemote:FireAllClients(expired)
	end

	for _, player in Players:GetPlayers() do
		local data = DataService.IsReady(player) and DataService.GetData(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if data and root and root:IsA("BasePart") then
			local range = UpgradeConfig.GetValue("PickupRange", data.Upgrades.PickupRange)
			if MonetizationService.OwnsPass(player, "SuperMagnet") then
				range *= MonetizationConfig.PickupRangeMultiplier
			end
			local collected = {}
			for id, drop in drops do
				if now >= drop.CollectableAt and (drop.Position - root.Position).Magnitude <= range then
					local added = InventoryService.Add(player, drop.ShardId, drop.Amount)
					if added <= 0 then
						break -- backpack full
					end
					if added >= drop.Amount then
						drops[id] = nil
						table.insert(collected, id)
					else
						drop.Amount -= added -- only part fitted; the rest stays
						break
					end
				end
			end
			if #collected > 0 then
				collectedRemote:FireAllClients(collected, player)
			end
		end
	end
end

-- Public API ----------------------------------------------------------------

-- Removes every drop in a zone, for example when the zone resets.
function ShardService.ClearZone(zoneId: number)
	local removed = {}
	for id, drop in drops do
		if drop.ZoneId == zoneId then
			drops[id] = nil
			table.insert(removed, id)
		end
	end
	if #removed > 0 then
		removedRemote:FireAllClients(removed)
	end
end

function ShardService.GetDropCount(): number
	local count = 0
	for _ in drops do
		count += 1
	end
	return count
end

function ShardService.Start()
	droppedRemote = Remotes.Event("ShardsDropped")
	collectedRemote = Remotes.Event("ShardsCollected")
	removedRemote = Remotes.Event("ShardsRemoved")

	IceService.OnBlockBroken(onBlockBroken)

	-- A player who joins late sees the drops already on the ground.
	DataService.OnPlayerReady(function(player)
		local encoded = {}
		for _, drop in drops do
			table.insert(encoded, encode(drop))
		end
		if #encoded > 0 then
			droppedRemote:FireClient(player, encoded)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(ShardConfig.PickupTick)
			pickupTick()
		end
	end)
end

return ShardService
