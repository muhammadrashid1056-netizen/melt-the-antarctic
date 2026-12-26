--!strict
-- Selling and Meltwater. Sell price per shard = ShardConfig value * zone SellMultiplier * boosts.
-- Start values: tune in playtests.

local EconomyConfig = {}

EconomyConfig.RefreezeSellBonus = 0.5 -- each refreeze adds +50% sell value, permanently

-- Refreeze (rebirth): resets Meltwater, tools and zone unlocks (upgrades are kept) for a permanent
-- sell boost. The server asks for a confirm within RefreezeConfirmWindow seconds of the request.
EconomyConfig.RefreezeMinZone = 2 -- the highest zone you must have unlocked to refreeze
EconomyConfig.RefreezeConfirmWindow = 15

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
	[1] = Vector3.new(-25, 0, 69),
	[2] = Vector3.new(32, 0, 294), -- near the bridge to the castle
	[3] = Vector3.new(180, 0, 534),
	[4] = Vector3.new(-124, -109.2, 1104), -- past the foot of the ramp in the cave
	[5] = Vector3.new(-46, 62.3, 1410), -- at the foot of the mountain, behind the lake
} :: { [number]: Vector3 }

-- Sell multiplier from a player's boosts (refreezes now; game passes and events later).
function EconomyConfig.GetSellBoost(refreezes: number): number
	return 1 + EconomyConfig.RefreezeSellBonus * math.max(refreezes, 0)
end

return EconomyConfig
