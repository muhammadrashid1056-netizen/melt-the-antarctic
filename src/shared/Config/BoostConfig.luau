--!strict
-- Timed boosts (BoostService). A boost multiplies one stat for a player, or for everyone on the server, until it
-- runs out. Events (supply drops, Blizzard, Aurora Night, Yeti rescue) hand them out now; Robux boosts in
-- milestone 8 will use the same service.

export type Kind = {
	Id: string,
	DisplayName: string,
}

local BoostConfig = {}

BoostConfig.MaxMultiplier = 10 -- the product of all boosts of one kind never goes past this
BoostConfig.MaxSeconds = 3600 -- no single boost lasts longer than this
BoostConfig.ExpiryTick = 0.5 -- seconds between the server's expiry checks

-- Melt damage of every tool and pet hit, shards dropped per block, egg luck (rarity odds), egg find chance.
BoostConfig.Kinds = {
	MeltPower = { Id = "MeltPower", DisplayName = "Melt power" },
	ShardYield = { Id = "ShardYield", DisplayName = "Shards" },
	EggLuck = { Id = "EggLuck", DisplayName = "Egg luck" },
	EggFind = { Id = "EggFind", DisplayName = "Egg find chance" },
} :: { [string]: Kind }

return BoostConfig
