--!strict
-- Frozen eggs: what each egg can hatch, and the odds. This is the ONE place the odds live: the server's roll
-- and the percentages shown to players both come from GetOutcomes, so they can never disagree.
-- An egg is found while melting (FindChance per block broken) or bought at the zone's Thaw Station.
-- Start values: tune in playtests.

export type Outcome = {
	Species: string, -- PetConfig species id
	Rarity: number, -- index into PetConfig.Rarities (must be valid for the species)
	Weight: number, -- relative chance; the shown percent is Weight / sum of weights (after luck)
}

export type Egg = {
	Id: string,
	DisplayName: string,
	Zone: number, -- the zone whose Thaw Station sells it, and where it is found
	Price: number, -- Meltwater to buy and thaw one at the station
	FindChance: number, -- chance per block broken in its zone to find one (0 to 1)
	Paid: boolean?, -- sold only for Robux (a PAID random item): no zone, no station, never thawed with Meltwater
	RobuxProductId: number?, -- set only if the egg is ever sold for Robux: then it is a PAID random item (EggService.CanSellPaidEggs, odds shown first)
	Outcomes: { Outcome },
}

export type ShownOutcome = {
	Species: string,
	Rarity: number,
	Percent: number, -- 0 to 100
}

local EggOdds = {}

EggOdds.ThawRange = 18 -- studs from the Thaw Station within which the server accepts a thaw
EggOdds.ThawCooldown = 1 -- seconds between a player's thaws (server-checked)
EggOdds.MaxPerEgg = 99 -- found eggs a player can hold of one kind

EggOdds.Eggs = {
	FrozenEgg = {
		Id = "FrozenEgg",
		DisplayName = "Frozen Egg",
		Zone = 1,
		Price = 200, -- Zone 1 is played once: docs/balance/wave.py
		FindChance = 0.01,
		Outcomes = {
			{ Species = "SnowOwl", Rarity = 1, Weight = 40 },
			{ Species = "Penguin", Rarity = 1, Weight = 40 },
			{ Species = "SnowOwl", Rarity = 2, Weight = 10 },
			{ Species = "Penguin", Rarity = 2, Weight = 10 },
		},
	},
	ForestEgg = {
		Id = "ForestEgg",
		DisplayName = "Forest Egg",
		Zone = 2,
		Price = 4000,
		FindChance = 0.01,
		Outcomes = {
			{ Species = "ArcticFox", Rarity = 2, Weight = 37.5 },
			{ Species = "ArcticFox", Rarity = 3, Weight = 25 },
			{ Species = "ArcticFox", Rarity = 4, Weight = 2 }, -- three tails
			{ Species = "ArcticFox", Rarity = 5, Weight = 0.5 }, -- nine tails: 1 in 200
			{ Species = "DireWolfPup", Rarity = 3, Weight = 25 },
			{ Species = "DireWolfPup", Rarity = 4, Weight = 10 },
		},
	},
	LakeEgg = {
		Id = "LakeEgg",
		DisplayName = "Lake Egg",
		Zone = 3,
		Price = 50000,
		FindChance = 0.01,
		Outcomes = {
			{ Species = "SealPup", Rarity = 2, Weight = 55 },
			{ Species = "SealPup", Rarity = 3, Weight = 35 },
			{ Species = "SealPup", Rarity = 4, Weight = 10 },
		},
	},
	CavernEgg = {
		Id = "CavernEgg",
		DisplayName = "Cavern Egg",
		Zone = 4,
		Price = 400000,
		FindChance = 0.01,
		Outcomes = {
			{ Species = "SealPup", Rarity = 4, Weight = 35 },
			{ Species = "BabySabertooth", Rarity = 3, Weight = 40 },
			{ Species = "BabySabertooth", Rarity = 4, Weight = 20 },
			{ Species = "BabySabertooth", Rarity = 5, Weight = 5 },
		},
	},
	GlacierEgg = {
		Id = "GlacierEgg",
		DisplayName = "Glacier Egg",
		Zone = 5,
		Price = 320000000,
		FindChance = 0.01,
		Outcomes = {
			{ Species = "BabySabertooth", Rarity = 3, Weight = 30 },
			{ Species = "BabyMammoth", Rarity = 3, Weight = 30 },
			{ Species = "BabySabertooth", Rarity = 4, Weight = 15 },
			{ Species = "BabyMammoth", Rarity = 4, Weight = 15 },
			{ Species = "BabySabertooth", Rarity = 5, Weight = 5 },
			{ Species = "BabyMammoth", Rarity = 5, Weight = 5 },
		},
	},

	-- Sold for Robux in the shop's Store tab (MonetizationConfig.Products.PremiumEgg). Better than a Zone 1 egg, but only
	-- pets from Zones 1 to 3, so it never skips the zones. The shop shows these percents before the player can buy.
	PremiumEgg = {
		Id = "PremiumEgg",
		DisplayName = "Premium Frozen Egg",
		Zone = 0,
		Price = 0,
		FindChance = 0,
		Paid = true,
		Outcomes = {
			{ Species = "SnowOwl", Rarity = 2, Weight = 20 },
			{ Species = "Penguin", Rarity = 2, Weight = 20 },
			{ Species = "ArcticFox", Rarity = 3, Weight = 25 },
			{ Species = "DireWolfPup", Rarity = 3, Weight = 20 },
			{ Species = "DireWolfPup", Rarity = 4, Weight = 10 },
			{ Species = "SealPup", Rarity = 4, Weight = 5 },
		},
	},
} :: { [string]: Egg }

-- The egg sold in each zone.
EggOdds.EggOfZone = { [1] = "FrozenEgg", [2] = "ForestEgg", [3] = "LakeEgg", [4] = "CavernEgg", [5] = "GlacierEgg" } :: { [number]: string }

-- Where each zone's Thaw Station stands: beside the zone's base deposit, on the ground.
EggOdds.StationPositions = {
	[1] = Vector3.new(-45, 0, 69),
	[2] = Vector3.new(-22, 0, 330),
	[3] = Vector3.new(160, 0, 548),
	[4] = Vector3.new(-108, -109.7, 1116),
	[5] = Vector3.new(46, 62.3, 1410), -- at the foot of the mountain
} :: { [number]: Vector3 }

function EggOdds.Get(eggId: string): Egg?
	return EggOdds.Eggs[eggId]
end

-- The odds as shown to players, for a luck multiplier (1 = normal). Luck multiplies the weight of every outcome
-- above the egg's lowest rarity, so a boost makes better pets likelier and the common ones less likely.
-- Percents add up to 100. Sorted best rarity first.
function EggOdds.GetOutcomes(eggId: string, luck: number?): { ShownOutcome }
	local egg = EggOdds.Eggs[eggId]
	assert(egg, `EggOdds: no egg {eggId}`)
	local boost = math.max(luck or 1, 0)
	local lowest = math.huge
	for _, outcome in egg.Outcomes do
		lowest = math.min(lowest, outcome.Rarity)
	end
	local weights = {}
	local total = 0
	for index, outcome in egg.Outcomes do
		local weight = outcome.Weight * (if outcome.Rarity > lowest then boost else 1)
		weights[index] = weight
		total += weight
	end
	local shown: { ShownOutcome } = {}
	for index, outcome in egg.Outcomes do
		table.insert(shown, { Species = outcome.Species, Rarity = outcome.Rarity, Percent = weights[index] / total * 100 })
	end
	table.sort(shown, function(a, b)
		if a.Rarity ~= b.Rarity then
			return a.Rarity > b.Rarity
		end
		return a.Species < b.Species
	end)
	return shown
end

-- Rolls one hatch using the same percents GetOutcomes shows. Pass a Random so the caller owns the seed.
function EggOdds.Roll(eggId: string, luck: number?, random: Random): (string, number)
	local outcomes = EggOdds.GetOutcomes(eggId, luck)
	local pick = random:NextNumber() * 100
	local running = 0
	for _, outcome in outcomes do
		running += outcome.Percent
		if pick < running then
			return outcome.Species, outcome.Rarity
		end
	end
	local last = outcomes[#outcomes] -- rounding at the very end
	return last.Species, last.Rarity
end

return EggOdds
