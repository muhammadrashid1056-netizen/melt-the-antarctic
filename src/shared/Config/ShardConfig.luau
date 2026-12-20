--!strict
-- Shard types. Sell price = BaseValue * Value * zone SellMultiplier * the player's boosts.
-- Milestone 2 only drops Ice; the others are here so saves and the backpack already know them.

export type Shard = {
	Id: string,
	DisplayName: string,
	Value: number, -- multiplier on BaseValue
	Color: Color3, -- used by client effects
	Order: number,
}

local ShardConfig = {}

ShardConfig.BaseValue = 1 -- Meltwater for one Ice shard in Zone 1
ShardConfig.DespawnTime = 60 -- seconds an uncollected drop stays in the world
ShardConfig.MaxDropsPerBlock = 10 -- extra shards are merged into fewer, bigger drops
ShardConfig.PickupTick = 0.2 -- seconds between the server's pickup checks
ShardConfig.PickupDelay = 0.4 -- seconds after dropping before a shard can be collected (lets it land)
ShardConfig.ScatterRadius = 3 -- studs from the block's centre that drops land

ShardConfig.Shards = {
	Snow = {
		Id = "Snow",
		DisplayName = "Snow",
		Value = 0.5,
		Color = Color3.fromRGB(245, 250, 255),
		Order = 1,
	},
	Ice = {
		Id = "Ice",
		DisplayName = "Ice shard",
		Value = 1,
		Color = Color3.fromRGB(170, 220, 255),
		Order = 2,
	},
	BlueIce = {
		Id = "BlueIce",
		DisplayName = "Blue ice",
		Value = 3,
		Color = Color3.fromRGB(60, 140, 255),
		Order = 3,
	},
	AncientIce = {
		Id = "AncientIce",
		DisplayName = "Ancient ice",
		Value = 10,
		Color = Color3.fromRGB(150, 110, 255),
		Order = 4,
	},
	FossilChip = {
		Id = "FossilChip",
		DisplayName = "Fossil chip",
		Value = 25,
		Color = Color3.fromRGB(210, 180, 130),
		Order = 5,
	},
} :: { [string]: Shard }

function ShardConfig.Get(shardId: string): Shard
	local shard = ShardConfig.Shards[shardId]
	assert(shard, `ShardConfig: no shard {shardId}`)
	return shard
end

function ShardConfig.GetSellValue(shardId: string, zoneSellMultiplier: number): number
	return ShardConfig.BaseValue * ShardConfig.Get(shardId).Value * zoneSellMultiplier
end

return ShardConfig
