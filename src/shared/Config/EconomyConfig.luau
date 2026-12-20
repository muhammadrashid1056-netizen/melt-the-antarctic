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

-- Placeable deposits (the Deposit Slots upgrade sets how many a player can have out at once).
-- A placed deposit sells for everyone, so a party can share them.
EconomyConfig.PlaceMinSpacing = 18 -- studs between the centres of two deposits
EconomyConfig.PlaceFieldMargin = 3 -- studs a deposit's centre must stay clear of the ice field's edge
EconomyConfig.PlaceGroundReach = 12 -- studs below the character that count as ground
EconomyConfig.PlaceCooldown = 1 -- seconds between place or pick-up actions for one player
EconomyConfig.PickupRange = 25 -- studs: how close you must be to pick up your own deposit

-- The base deposit of each zone, beside the spawn.
EconomyConfig.BaseDeposits = {
	[1] = Vector3.new(-25, 0, 5),
	[2] = Vector3.new(-25, 0, 230),
} :: { [number]: Vector3 }

-- Sell multiplier from a player's boosts (refreezes now; game passes and events later).
function EconomyConfig.GetSellBoost(refreezes: number): number
	return 1 + EconomyConfig.RefreezeSellBonus * math.max(refreezes, 0)
end

return EconomyConfig
