--!strict
-- Selling and Meltwater. Sell price per shard = ShardConfig value * zone SellMultiplier * boosts.
-- Start values: tune in playtests.

local EconomyConfig = {}

EconomyConfig.RefreezeSellBonus = 0.5 -- each refreeze adds +50% sell value, permanently

-- Deposits
EconomyConfig.DepositRadius = 7 -- studs from the pad's centre (flat distance) that count as on it
EconomyConfig.DepositHeight = 8 -- studs above the pad that still count
EconomyConfig.DepositTick = 0.25 -- seconds between the server's deposit checks
EconomyConfig.SellCooldown = 1 -- seconds between sales for one player

-- The base deposit of each zone, beside the spawn.
EconomyConfig.BaseDeposits = {
	[1] = Vector3.new(-25, 0, 5),
} :: { [number]: Vector3 }

-- Sell multiplier from a player's boosts (refreezes now; game passes and events later).
function EconomyConfig.GetSellBoost(refreezes: number): number
	return 1 + EconomyConfig.RefreezeSellBonus * math.max(refreezes, 0)
end

return EconomyConfig
