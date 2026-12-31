--!strict
-- Pets: the species, their rarities, and the equip slots. Start values: tune in playtests.
-- Every pet is one entry in the save: a species, a rolled rarity inside the species' range, and a Golden flag.
-- A pet's auto-melt power (HP per second, see GetPower) = species BaseDps x rarity multiplier x Golden bonus.
-- Eggs (EggOdds, a later task) decide which species and rarity a hatch gives.

export type Species = {
	Id: string,
	DisplayName: string,
	Zone: number, -- the zone whose eggs drop it
	MinRarity: number, -- index into PetConfig.Rarities
	MaxRarity: number,
	BaseDps: number, -- HP per second at the multiplier 1 (Common), before Golden
	Color: Color3, -- placeholder body colour
}

export type Rarity = {
	Id: string,
	Multiplier: number, -- on the species' BaseDps
	Color: Color3, -- shown on the pets panel
}

local PetConfig = {}

PetConfig.BaseSlots = 3 -- pets equipped at the start (more from upgrades and a game pass later)
PetConfig.MaxSlots = 8
PetConfig.MaxOwned = 200 -- pets in a save; a hatch is refused when full
PetConfig.GoldenMultiplier = 2 -- a Golden pet melts at 2x (5 copies of one pet merge into a Golden)
PetConfig.MergeCount = 5
PetConfig.ActionCooldown = 0.2 -- seconds between a player's pet actions (server-checked)

-- Pets melt on their own, slowly: each goes to a spot of ice near its owner and strikes until it is gone, then takes the next,
-- wherever the owner walks or looks meanwhile (server: PetWork). A strike takes power x StrikeEvery HP.
PetConfig.AutoMeltTick = 0.25 -- seconds between the server's looks at them
PetConfig.Work = {
	Range = 70, -- studs from the owner in which they look for ice
	Leash = 110, -- an owner farther than this from the spot calls them back
	Sight = 65, -- how far a pet sees from where it stands
	Looks = 24, -- directions it looks in
	Apart = 9, -- studs between two pets' spots
	Climb = 9, -- ice this much above or below the owner's feet at most, where none is at eye height
	BlockFirst = 30, -- event blocks and the like this near go before other ice
	RunSpeed = 13, -- studs per second on the way (clients show the same)
	Settle = 0.7, -- seconds from arriving to the first strike
	StrikeEvery = 1.1,
	Stay = NumberRange.new(12, 22), -- seconds at one spot at most
	Pause = NumberRange.new(0.4, 1.4), -- seconds before the next
	SearchEvery = 1, -- when there was no ice
}
PetConfig.HitEventsPerTick = 64 -- most hit effects sent to clients per tick, server-wide

-- Weakest first. A species' range is MinRarity to MaxRarity.
PetConfig.Rarities = {
	{ Id = "Common", Multiplier = 1, Color = Color3.fromRGB(190, 200, 210) },
	{ Id = "Rare", Multiplier = 1.6, Color = Color3.fromRGB(80, 160, 255) },
	{ Id = "Epic", Multiplier = 2.6, Color = Color3.fromRGB(170, 100, 255) },
	{ Id = "Legendary", Multiplier = 4.2, Color = Color3.fromRGB(255, 180, 50) },
	{ Id = "Mythic", Multiplier = 7, Color = Color3.fromRGB(255, 80, 120) },
} :: { Rarity }

-- The pets of zones 1 to 5 (one or two per zone).
PetConfig.Species = {
	SnowOwl = {
		Id = "SnowOwl",
		DisplayName = "Snow Owl",
		Zone = 1,
		MinRarity = 1, -- Common
		MaxRarity = 2, -- Rare
		BaseDps = 1,
		Color = Color3.fromRGB(235, 240, 245),
	},
	Penguin = {
		Id = "Penguin",
		DisplayName = "Penguin",
		Zone = 1,
		MinRarity = 1,
		MaxRarity = 2,
		BaseDps = 1.2,
		Color = Color3.fromRGB(40, 45, 60),
	},
	ArcticFox = {
		Id = "ArcticFox",
		DisplayName = "Arctic Fox",
		Zone = 2,
		MinRarity = 2, -- Rare
		MaxRarity = 5, -- Mythic: the nine-tailed fox
		BaseDps = 3,
		Color = Color3.fromRGB(245, 245, 250),
	},
	DireWolfPup = {
		Id = "DireWolfPup",
		DisplayName = "Dire Wolf Pup",
		Zone = 2,
		MinRarity = 3, -- Epic
		MaxRarity = 4, -- Legendary
		BaseDps = 6,
		Color = Color3.fromRGB(120, 125, 135),
	},
	SealPup = {
		Id = "SealPup",
		DisplayName = "Seal Pup",
		Zone = 3,
		MinRarity = 2, -- Rare
		MaxRarity = 4, -- Legendary
		BaseDps = 20,
		Color = Color3.fromRGB(150, 160, 175),
	},
	BabySabertooth = {
		Id = "BabySabertooth",
		DisplayName = "Snow Leopard", -- the id stays, for saves
		Zone = 4,
		MinRarity = 3, -- Epic
		MaxRarity = 5, -- Mythic
		BaseDps = 80,
		Color = Color3.fromRGB(215, 170, 100),
	},
	BabyMammoth = {
		Id = "BabyMammoth",
		DisplayName = "Baby Mammoth",
		Zone = 5,
		MinRarity = 3, -- Epic
		MaxRarity = 5, -- Mythic
		BaseDps = 120,
		Color = Color3.fromRGB(150, 100, 70),
	},
} :: { [string]: Species }

-- Species in a fixed order, for lists.
PetConfig.SpeciesOrder = { "SnowOwl", "Penguin", "ArcticFox", "DireWolfPup", "SealPup", "BabySabertooth", "BabyMammoth" }

function PetConfig.Get(speciesId: string): Species
	local species = PetConfig.Species[speciesId]
	assert(species, `PetConfig: no species {speciesId}`)
	return species
end

-- The rarity at an index, or nil when the index is not a rarity.
function PetConfig.GetRarity(index: number): Rarity?
	return PetConfig.Rarities[index]
end

-- True when the species can have this rarity index.
function PetConfig.IsValidRarity(speciesId: string, rarity: number): boolean
	local species = PetConfig.Species[speciesId]
	return species ~= nil and rarity == math.floor(rarity) and rarity >= species.MinRarity and rarity <= species.MaxRarity
end

-- HP per second this pet chips off ice (auto-melt, a later task).
function PetConfig.GetPower(speciesId: string, rarity: number, golden: boolean): number
	local species = PetConfig.Get(speciesId)
	local info = PetConfig.Rarities[math.clamp(rarity, 1, #PetConfig.Rarities)]
	return species.BaseDps * info.Multiplier * (if golden then PetConfig.GoldenMultiplier else 1)
end

-- Equip slots for a player with this many bought slot upgrades.
function PetConfig.GetSlots(extraSlots: number): number
	return math.clamp(PetConfig.BaseSlots + math.max(extraSlots, 0), PetConfig.BaseSlots, PetConfig.MaxSlots)
end

return PetConfig
