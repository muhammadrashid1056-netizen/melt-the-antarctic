--!strict
-- ShardService: shard drops from broken blocks, and automatic pickup.
--
-- Drops exist only as server data; clients draw them. Any player can collect any drop.
--   ShardsDropped(drops)            server -> clients: new drops, as { {id, shardId, amount, x, y, z, fromX, fromY, fromZ, look} }
--                                   An id that is already out means that drop grew to this amount.
--   ShardsCollected(ids, collector) server -> clients: these drops were collected by that player
--   ShardsRemoved(ids)              server -> clients: these drops expired or were cleared
-- Pickup: every PickupTick, a drop within a player's Pickup Range (upgrade) goes into their backpack
-- if it has room. If only part fits, the rest stays on the ground.
--
-- Ice structures (MeltConfig) drop chunks instead (look "Ice"): each player's melting adds up until it fills
-- a chunk, and a new chunk joins one lying close by, so there are few and big ones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local ZoneService = require(script.Parent.ZoneService)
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
	Look: string?, -- "Ice": a chunk from an ice structure; nil: a shard from a block
}

local ShardService = {}

local drops: { [number]: Drop } = {}
local nextId = 0
local random = Random.new()
local unpaid: { [Player]: { [string]: number } } = {} -- shards melted but not yet a whole chunk, by zone and look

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
		drop.Look,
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

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- One chunk, or a bigger neighbour when one of the same kind lies close (or the zone has too many already).
local function dropChunk(zoneId: number, shardId: string, look: string, centre: Vector3, amount: number): Drop
	local now = os.clock()
	local nearest: Drop? = nil
	local nearestDistance = math.huge
	local count = 0
	for _, drop in drops do
		if drop.ZoneId == zoneId and drop.Look then
			count += 1
			local distance = flatDistance(drop.Position, centre)
			if drop.Look == look and distance < nearestDistance then
				nearest, nearestDistance = drop, distance
			end
		end
	end
	if nearest and (nearestDistance <= MeltConfig.ChunkMergeRadius or count >= MeltConfig.MaxChunksPerZone) then
		nearest.Amount += amount
		nearest.ExpiresAt = now + ShardConfig.DespawnTime
		return nearest
	end
	nextId += 1
	local angle = random:NextNumber() * math.pi * 2
	local distance = random:NextNumber() * MeltConfig.ChunkScatter
	local spot = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
	local drop: Drop = {
		Id = nextId,
		ZoneId = zoneId,
		ShardId = shardId,
		Amount = amount,
		-- On the ground: each client rests it on what it sees there.
		Position = Vector3.new(spot.X, ZoneService.GetGroundHeight(zoneId, spot) + 0.5, spot.Z),
		From = centre,
		CollectableAt = now + ShardConfig.PickupDelay,
		ExpiresAt = now + ShardConfig.DespawnTime,
		Look = look,
	}
	drops[drop.Id] = drop
	return drop
end

local function onFieldMelted(player: Player, melt: IceService.FieldMelt)
	local zone = ZoneConfig.Zones[melt.ZoneId]
	local field = MeltConfig.Fields[melt.ZoneId]
	local data = DataService.GetData(player)
	if not zone or not field or not data then
		return
	end
	-- A zone is thawed once, so a party earns as much per player as a solo player: the payout grows with the party that
	-- the field's HP was scaled for.
	local live = ZoneService.GetField(melt.ZoneId)
	local partySize = if live then 1 + math.max(live.HpTotal / field.Hp - 1, 0) / ZoneConfig.PartyHpScale else 1
	local owed = unpaid[player]
	if not owed then
		owed = {}
		unpaid[player] = owed
	end
	local yield = UpgradeConfig.GetValue("MiningYield", data.Upgrades.MiningYield) * BoostService.GetMultiplier(player, "ShardYield")
	local changed: { [Drop]: boolean } = {}
	-- Chunks tumble out towards the player, not deep into a tunnel or under a collapse.
	local from = melt.Position
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local away = Vector3.new(from.X - root.Position.X, 0, from.Z - root.Position.Z)
		if away.Magnitude > MeltConfig.ChunkMaxDistance then
			local near = root.Position + away.Unit * MeltConfig.ChunkMaxDistance
			from = Vector3.new(near.X, from.Y, near.Z)
		end
	end
	local function pay(look: string, share: number, chunkShards: number)
		local key = `{melt.ZoneId}_{look}`
		local total = (owed[key] or 0) + field.Shards * partySize * share * yield
		local chunks = math.min(math.floor(total / chunkShards), MeltConfig.MaxChunksPerHit)
		if chunks > 0 then
			local amount = math.floor(total / chunks)
			for _ = 1, chunks do
				changed[dropChunk(melt.ZoneId, zone.DropShard, look, from, amount)] = true
			end
			total -= amount * chunks
		end
		owed[key] = total
	end
	pay("Ice", melt.Share, MeltConfig.IceChunkShards)

	local encoded = {}
	for drop in changed do
		table.insert(encoded, encode(drop))
	end
	if #encoded > 0 then
		droppedRemote:FireAllClients(encoded)
	end
end

-- Chunks may lie a bit higher or lower, so only their flat distance counts.
local function inPickupRange(drop: Drop, position: Vector3, range: number): boolean
	if drop.Look then
		return math.abs(drop.Position.Y - position.Y) <= MeltConfig.ChunkPickupHeight and flatDistance(drop.Position, position) <= range
	end
	return (drop.Position - position).Magnitude <= range
end

local function onBlockBroken(player: Player, broken: IceService.BrokenBlock)
	if broken.Field then
		return -- onFieldMelted pays for terrain
	end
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
				if now >= drop.CollectableAt and inPickupRange(drop, root.Position, range) then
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
	IceService.OnFieldMelted(onFieldMelted)
	Players.PlayerRemoving:Connect(function(player)
		unpaid[player] = nil
	end)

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
