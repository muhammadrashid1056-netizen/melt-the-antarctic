--!strict
-- Player save settings and the default save. New fields added to Template are filled in
-- automatically for old saves when they load, so adding a field never needs a migration.

export type Pet = {
	Id: number, -- unique within this save
	Species: string, -- PetConfig species id
	Rarity: number, -- index into PetConfig.Rarities
	Golden: boolean,
}

export type PlayerData = {
	Meltwater: number,
	Backpack: { [string]: number }, -- shard id -> count carried
	Upgrades: { [string]: number }, -- upgrade id -> level (0 = not bought)
	Tools: {
		Equipped: string,
		Levels: { [string]: number }, -- tool id -> level; owning a tool = having a level
	},
	Pets: { Pet }, -- every pet owned
	EquippedPets: { number }, -- Pet ids, at most the player's slots
	NextPetId: number,
	Eggs: { [string]: number }, -- egg id -> found eggs held (see EggOdds)
	Vehicles: { [string]: boolean }, -- vehicle id -> owned (see VehicleConfig)
	Gadgets: { [string]: boolean }, -- gadget id -> owned (see GrenadeConfig)
	HighestZone: number, -- the furthest zone unlocked (1 = only Zone 1)
	Refreezes: number,
	Receipts: { string }, -- Robux purchase ids already handled (newest last), so a repeated receipt never pays twice
	Daily: { LastClaimDay: number, Streak: number }, -- UTC day number of the last daily gift claim, and the streak it reached
	Settings: { Music: number, Sfx: number, Performance: string, Camera: string, Vibration: string }, -- see SettingsConfig
	Tutorial: { EggGiven: boolean, Skipped: boolean, PenguinFound: boolean, ShipDown: boolean }, -- the guaranteed first egg was given; the player skipped the tutorial; the shore's lone penguin was freed; ShipDown: picked a giant (it was a ship once)
	Story: { FreedGiant: string, Seen: { [string]: boolean }, EverSeen: { [string]: boolean }, Relics: { [string]: boolean }, PipRides: boolean }, -- see StoryService; EverSeen outlives a Refreeze; PipRides: on your shoulder (PipService)
	Codes: { [string]: boolean }, -- redeem codes this player has used (upper case)
	PaidBoosts: { [string]: number }, -- bought boost kind -> os.time() when it ends (counts while offline)
	TamedCreatures: { [string]: boolean }, -- pet species id -> already tamed from a creature thaw (once per save)
	Stats: {
		BlocksMelted: number,
		ShardsSold: number,
		MeltwaterEarned: number,
		EventsJoined: number, -- events the player took part in (got a reward from)
		EggsHatched: number, -- pets hatched from eggs (thawed or bought)
	},
	Quests: {
		Day: number, -- UTC day the daily quests were handed out
		Week: number, -- UTC week the weekly quests were handed out
		Daily: { QuestState },
		Weekly: { QuestState },
	},
}

export type QuestState = {
	Id: string, -- QuestConfig id
	Base: number, -- the stat's value when the quest was handed out
	Target: number, -- resolved count
	Reward: number, -- Meltwater, resolved
	Claimed: boolean,
}

local DataConfig = {}

DataConfig.StoreName = "PlayerData_v1"
DataConfig.KeyPrefix = "User_" -- key = "User_" .. UserId, for Roblox's right-to-be-forgotten deletion
DataConfig.SchemaVersion = 1

DataConfig.AutosaveInterval = 120 -- seconds
DataConfig.LoadAttempts = 6 -- tries before giving up (or before waiting out another server's lock)
DataConfig.SaveAttempts = 4
DataConfig.RetryDelay = 2 -- seconds, doubled after each failed try (capped at 8)
DataConfig.SessionLockTimeout = 600 -- seconds; a lock older than this is treated as abandoned
DataConfig.CloseTimeout = 25 -- seconds BindToClose waits for final saves

DataConfig.Template = {
	Meltwater = 0,
	Backpack = {},
	Upgrades = {
		MiningYield = 0,
		MeltPower = 0,
		BackpackSize = 0,
		PickupRange = 0,
		MoveSpeed = 0,
		DepositSlots = 0,
		StormReach = 0,
		StormChain = 0,
	},
	Tools = {
		Equipped = "Lighter",
		Levels = { Lighter = 1 },
	},
	Pets = {},
	EquippedPets = {},
	NextPetId = 1,
	Eggs = {},
	Vehicles = {},
	Gadgets = {},
	HighestZone = 1,
	Refreezes = 0,
	TamedCreatures = {},
	PaidBoosts = {},
	Codes = {},
	Tutorial = { EggGiven = false, Skipped = false, PenguinFound = false, ShipDown = false },
	Story = { FreedGiant = "", Seen = {}, EverSeen = {}, Relics = {}, PipRides = false },
	Settings = { Music = 0.7, Sfx = 1, Performance = "Auto", Camera = "First", Vibration = "On" },
	Daily = { LastClaimDay = 0, Streak = 0 },
	Receipts = {},
	Stats = {
		BlocksMelted = 0,
		ShardsSold = 0,
		MeltwaterEarned = 0,
		EventsJoined = 0,
		EggsHatched = 0,
	},
	Quests = { Day = 0, Week = -1, Daily = {}, Weekly = {} },
} :: PlayerData

return DataConfig
