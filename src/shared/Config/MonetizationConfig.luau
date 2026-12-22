--!strict
-- MonetizationConfig: the game passes and developer products (design doc: "Monetization").
-- Sell speed, convenience and cosmetics, never the zones themselves.
--
-- PassId and ProductId are the Creator Hub ids. They stay 0 until the passes and products exist: with 0 an item cannot be
-- bought in a live game ("Not on sale yet"), and in Studio a purchase becomes a clearly marked TEST grant so the whole
-- flow can be tried. SuggestedPrice is only a suggestion for when they are created (Roblox shows the real price).
-- Paid random items (the Premium egg) must also pass the PolicyService check, see MonetizationService and task 5.

export type Pass = {
	Id: string,
	Name: string,
	Description: string,
	PassId: number,
	SuggestedPrice: number, -- Robux
	Order: number,
}

export type BoostInfo = {
	Kind: string, -- a BoostConfig kind
	Multiplier: number,
	Seconds: number,
}

export type Product = {
	Id: string,
	Boost: BoostInfo?, -- set for the boost products
	Name: string,
	Description: string,
	ProductId: number,
	SuggestedPrice: number, -- Robux
	Order: number,
}

local MonetizationConfig = {}

-- Player attribute set to true on the player for each owned pass: "Pass_<Id>" (replicated, read by the client).
MonetizationConfig.PassAttributePrefix = "Pass_"

-- What the stat passes do (tuning numbers; the services read them).
MonetizationConfig.SellMultiplier = 2 -- Meltwater2x: everything sold is worth this much more (stacks with Refreeze)
MonetizationConfig.BackpackMultiplier = 2 -- GiantBackpack
MonetizationConfig.PickupRangeMultiplier = 2 -- SuperMagnet
MonetizationConfig.ExtraPetSlots = 3 -- PetSlots (PetConfig.MaxSlots still caps the total)

MonetizationConfig.PaidBoostSourcePrefix = "Paid_" -- BoostService source of a bought boost: Paid_<kind>

MonetizationConfig.ReceiptHistory = 200 -- handled purchase ids kept in the save, so a repeated receipt never pays twice

MonetizationConfig.Passes = {
	Meltwater2x = { Id = "Meltwater2x", Name = "2x Meltwater", Description = "Everything you sell is worth double. Forever.", PassId = 0, SuggestedPrice = 399, Order = 1 },
	AutoSell = { Id = "AutoSell", Name = "Auto-Sell", Description = "Sells your shards from anywhere when your backpack is full.", PassId = 0, SuggestedPrice = 199, Order = 2 },
	GiantBackpack = { Id = "GiantBackpack", Name = "Giant Backpack", Description = "Your backpack holds twice as many shards.", PassId = 0, SuggestedPrice = 149, Order = 3 },
	SuperMagnet = { Id = "SuperMagnet", Name = "Super Magnet", Description = "Twice the pickup range for shards.", PassId = 0, SuggestedPrice = 149, Order = 4 },
	AutoMelt = { Id = "AutoMelt", Name = "Auto-Melt", Description = "Your tool fires on its own while you aim.", PassId = 0, SuggestedPrice = 299, Order = 5 },
	PetSlots = { Id = "PetSlots", Name = "+3 Pet Slots", Description = "Equip three more pets at once.", PassId = 0, SuggestedPrice = 249, Order = 6 },
	VIP = { Id = "VIP", Name = "VIP", Description = "Chat tag, the VIP lounge in the lobby and a daily gift.", PassId = 0, SuggestedPrice = 399, Order = 7 },
} :: { [string]: Pass }

MonetizationConfig.Products = {
	BoostMelt = { Id = "BoostMelt", Name = "2x Melt (15 min)", Description = "Double melt power for 15 minutes.", Boost = { Kind = "MeltPower", Multiplier = 2, Seconds = 900 }, ProductId = 0, SuggestedPrice = 49, Order = 1 },
	BoostShards = { Id = "BoostShards", Name = "2x Shards (15 min)", Description = "Double shards from every block for 15 minutes.", Boost = { Kind = "ShardYield", Multiplier = 2, Seconds = 900 }, ProductId = 0, SuggestedPrice = 49, Order = 2 },
	BoostEggLuck = { Id = "BoostEggLuck", Name = "2x Egg Luck (15 min)", Description = "Double egg luck for 15 minutes.", Boost = { Kind = "EggLuck", Multiplier = 2, Seconds = 900 }, ProductId = 0, SuggestedPrice = 49, Order = 3 },
	PremiumEgg = { Id = "PremiumEgg", Name = "Premium Frozen Egg", Description = "A frozen egg with better odds. Odds are shown before you buy.", ProductId = 0, SuggestedPrice = 99, Order = 4 },
} :: { [string]: Product }

local function sorted<T>(map: { [string]: T }, orderOf: (T) -> number): { T }
	local list = {}
	for _, item in map do
		table.insert(list, item)
	end
	table.sort(list, function(a, b)
		return orderOf(a) < orderOf(b)
	end)
	return list
end

function MonetizationConfig.SortedPasses(): { Pass }
	return sorted(MonetizationConfig.Passes, function(p: Pass)
		return p.Order
	end)
end

function MonetizationConfig.SortedProducts(): { Product }
	return sorted(MonetizationConfig.Products, function(p: Product)
		return p.Order
	end)
end

return MonetizationConfig
