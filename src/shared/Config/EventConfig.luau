--!strict
-- Events (milestone 7). The scheduler in EventService rolls one random event every MinGap to MaxGap seconds in the
-- zone where most players are. Zone events (creature thaw, Yeti abduction) are started by ZoneEventService at 100%
-- melted instead. Only events that have an implementation registered with EventService.Register are ever rolled.
--
-- Rules (docs/NOW.md): timers go through ZoneConfig.GetEventSeconds; rewards are counted in "blocks worth" of the
-- current zone (EventConfig.BlockValue) so an event pays about the same share of progress in every zone; nothing
-- is taken away for good, creatures and hazards only chill. Start values: tune in the balance pass.

local ZoneConfig = require(script.Parent.ZoneConfig)
local ShardConfig = require(script.Parent.ShardConfig)

export type Event = {
	Id: string,
	DisplayName: string,
	Kind: string, -- "Zone" (at 100% melted), "Random" (the scheduler rolls it) or "Hazard" (the scheduler rolls it, one zone)
	Goal: string, -- one line for the banner
	Weight: number, -- chance among the random events (0 = never rolled, only forced)
	BaseSeconds: number, -- duration before party scaling (ZoneConfig.GetEventSeconds)
	MinZone: number, -- the lowest zone it can happen in
	OnlyZone: number?, -- set for events that belong to one zone
	RewardBlocks: number, -- Meltwater reward in REWARD UNITS (40 = one minute of the zone's typical income, see RewardUnit)
}

local EventConfig = {}

EventConfig.MinGapSeconds = 180 -- between the end of one event and the start of the next
EventConfig.MaxGapSeconds = 300
EventConfig.FirstEventDelaySeconds = 120 -- after the server starts
EventConfig.RetryDelaySeconds = 20 -- when the roll finds nobody to play for, or a zone event is busy
EventConfig.SchedulerTick = 1 -- seconds between scheduler checks
EventConfig.ResultBannerSeconds = 4

-- Golden Glacier: HP is the party's own melt damage for this many seconds (so it takes a fair effort at any tool
-- level and grows with the party), the timer is longer so a focused party wins with time to spare.
EventConfig.GoldenFightSeconds = 55
EventConfig.GoldenSize = 12 -- studs, a cube
EventConfig.GoldenEdgeOffset = 14 -- studs beyond the far edge of the zone's field

-- Penguin Thief: steals a fraction of the top shard carrier's backpack (never Meltwater, never an empty backpack)
-- and runs along a ring around the zone's field. Catch it in time and the catcher gets the shards back times
-- CatchMultiplier; if it gets away the victim gets them back anyway (nothing is taken for good).
EventConfig.ThiefFraction = 0.2
EventConfig.ThiefCatchMultiplier = 2
EventConfig.ThiefSpeed = 14 -- studs per second; a walking player is faster (16)
EventConfig.ThiefCatchRange = 6 -- studs
EventConfig.ThiefRingOffset = 9 -- studs outside the field's edge
EventConfig.ThiefStartDistance = 28 -- studs from the victim when it starts running
EventConfig.ThiefGraceSeconds = 1.5 -- nobody can catch it in the first moments
EventConfig.ThiefMinCarried = 1 -- shards in the backpack needed to be a target

-- Zone events: when a zone reaches 100% melted, ZoneEventService runs the next of these (they alternate per zone;
-- an event that is not built or cannot start is skipped), then the zone refreezes after its ResetDelay.
EventConfig.ZoneEventOrder = { "YetiAbduction", "CreatureThaw" }

-- Yeti abduction: the round's top melter is carried to a lair beyond the field and shut in an ice cage. The party melts
-- the cage open (HP = everyone's melt damage in the zone for CageSeconds; a lone player breaks out of their own cage
-- with SoloSeconds of their damage). A win gives everyone in the zone a boost and the captive a Most Wanted crown.
EventConfig.YetiLairOffset = 45 -- studs beyond the far edge of the field
EventConfig.YetiCageSize = 13
EventConfig.YetiCageSeconds = 60
EventConfig.YetiSoloSeconds = 30
EventConfig.YetiBoostKind = "MeltPower"
EventConfig.YetiBoostMultiplier = 2
EventConfig.YetiBoostSeconds = 60 -- with the cage payout (2 min) this makes the event about 3 minutes of melting
EventConfig.YetiCaptiveBonusBlocks = 20 -- an honour, so the captive is paid too
EventConfig.YetiCrownSeconds = 600

-- Creature thaw: frozen creatures thaw out and wander in from outside the field. Tools drive them back (each has HP;
-- at 0 it scampers off). Zone 1's colony is friendly; the others chill (never hurt) a player they touch. Everyone who
-- helped is paid by damage share. On a win (all driven back) one creature can be tamed as a pet, once per save per species:
-- Zone 1 gives it to every helper, the other zones to the top helper.
EventConfig.CreatureBaseCount = 3 -- plus one per party member
EventConfig.CreatureMaxCount = 10
EventConfig.CreatureHitSeconds = 12 -- each creature has the strongest player's melt damage x this
EventConfig.CreatureRingOffset = 38 -- studs outside the field edge where they appear
EventConfig.CreatureWalkSpeed = 6
EventConfig.CreatureChillRange = 7
EventConfig.CreatureChillFactor = 0.5
EventConfig.CreatureChillSeconds = 3
EventConfig.CreatureChillCooldown = 4
EventConfig.CreatureFleeSeconds = 1.2
EventConfig.CreatureZones = {
	[1] = { Name = "penguin colony", Species = "Penguin", Friendly = true, Size = 4, Color = Color3.fromRGB(40, 48, 70), Belly = Color3.fromRGB(245, 248, 255) },
	[2] = { Name = "dire wolves", Species = "DireWolfPup", Friendly = false, Size = 6, Color = Color3.fromRGB(120, 128, 140), Belly = Color3.fromRGB(210, 215, 225) },
	[3] = { Name = "sabertooths", Species = "BabySabertooth", Friendly = false, Size = 7, Color = Color3.fromRGB(205, 170, 110), Belly = Color3.fromRGB(240, 225, 190) },
	[5] = { Name = "mammoth herd", Species = "BabyMammoth", Friendly = false, Size = 10, Color = Color3.fromRGB(130, 90, 70), Belly = Color3.fromRGB(175, 135, 110) },
}

-- Fall through the ice (Zone 3): a random player in the zone drops through thin ice and is held in an ice shell
-- (they cannot move). Teammates melt the shell open: its HP is the strongest teammate's melt damage for RescueSeconds.
-- Alone in the zone, the shell is the victim's own to melt (SelfSeconds of their melt damage), a timed self-escape. If
-- the timer runs out the victim wriggles free and slides back to camp (the spawn). The rescuer gets RewardBlocks.
-- This is a separate event from the zone 3 thin-ice patches, which only chill (HazardService) and stay as they are.
EventConfig.FallRescueSeconds = 10
EventConfig.FallSelfSeconds = 18
EventConfig.FallShellSize = 9 -- studs, a cube around the victim

-- Blizzard: some melted ice refreezes and heat beacons appear; shards earned near a beacon count double. The white-out
-- sky is ZoneLookConfig.EventLooks.Blizzard.
EventConfig.BlizzardRefreezeFraction = 0.3 -- of the zone's melted blocks
EventConfig.BlizzardRefreezeMax = 60
EventConfig.BlizzardBeaconCount = 3
EventConfig.BlizzardBeaconRadius = 18 -- studs (flat) within which the shard boost applies
EventConfig.BlizzardBeaconSpacing = 45 -- studs between beacons at least
EventConfig.BlizzardBeaconMultiplier = 2
EventConfig.BlizzardBeaconTick = 0.5

-- Aurora Night: egg luck and egg find chance doubled for everyone for the whole event, and a few crystals worth
-- many blocks of shards. The sky is ZoneLookConfig.EventLooks.AuroraNight (plus EventEffectsController's ribbons).
EventConfig.AuroraEggMultiplier = 2
EventConfig.AuroraCrystalCount = 4
EventConfig.AuroraCrystalHpBlocks = 1.5 -- crystal HP in ice blocks of the zone
EventConfig.AuroraCrystalShardBlocks = 15 -- reward units per crystal, paid as shards (0.4 minute each, 1.5 minutes for all four)
EventConfig.AuroraCrystalEdgeOffset = 9

-- Elf supply drop: a crate parachutes down beside the zone's field. Whoever breaks it open rolls the loot; everyone
-- else who hit it gets a small Meltwater thank-you. HP = the strongest player's melt damage for HitSeconds.
EventConfig.SupplyOpenSeconds = 1.5 -- hold the Open prompt this long
EventConfig.SupplyOpenDistance = 12 -- studs
EventConfig.SupplyThanksRange = 60 -- others within this many studs of the crate get the thank-you
EventConfig.SupplyFallSeconds = 4
EventConfig.SupplyEdgeOffset = 10
EventConfig.SupplyCrateSize = 5
EventConfig.SupplyConsolationBlocks = 4 -- blocks' worth of Meltwater for everyone else who hit the crate
EventConfig.SupplyBoostKind = "MeltPower"
EventConfig.SupplyBoostMultiplier = 2
EventConfig.SupplyBoostSeconds = 120
EventConfig.SupplyLoot = { -- weights; the shard pile is RewardBlocks' worth of the zone's shards
	Boost = 40,
	Egg = 25,
	Shards = 35,
}

EventConfig.Events = {
	CreatureThaw = {
		Id = "CreatureThaw",
		DisplayName = "Creature thaw",
		Kind = "Zone",
		Goal = "Drive the frozen creatures back!",
		Weight = 0,
		BaseSeconds = 120,
		MinZone = 1,
		RewardBlocks = 80,
	},
	YetiAbduction = {
		Id = "YetiAbduction",
		DisplayName = "Yeti abduction",
		Kind = "Zone",
		Goal = "Melt the ice cage and free your teammate!",
		Weight = 0,
		BaseSeconds = 180,
		MinZone = 1,
		RewardBlocks = 80,
	},
	FallThroughIce = {
		Id = "FallThroughIce",
		DisplayName = "Fall through the ice",
		Kind = "Hazard",
		Goal = "Someone fell through the ice! Melt them free!",
		Weight = 10,
		BaseSeconds = 60,
		MinZone = 3,
		OnlyZone = 3,
		RewardBlocks = 40, -- the rescuer's bonus (1 minute)
	},
	SupplyDrop = {
		Id = "SupplyDrop",
		DisplayName = "Elf supply drop",
		Kind = "Random",
		Goal = "A gift crate is falling! Run to it and open it first!",
		Weight = 25,
		BaseSeconds = 90,
		MinZone = 1,
		RewardBlocks = 30, -- the shard pile, and the Meltwater that replaces a prize that cannot be given
	},
	GoldenGlacier = {
		Id = "GoldenGlacier",
		DisplayName = "Golden Glacier",
		Kind = "Random",
		Goal = "A giant golden block! Melt it together!",
		Weight = 20,
		BaseSeconds = 90,
		MinZone = 1,
		RewardBlocks = 80, -- the whole pool; a part-melted block pays that fraction
	},
	PenguinThief = {
		Id = "PenguinThief",
		DisplayName = "Penguin Thief",
		Kind = "Random",
		Goal = "A penguin stole some shards! Catch it for double!",
		Weight = 20,
		BaseSeconds = 45,
		MinZone = 1,
		RewardBlocks = 0,
	},
	Blizzard = {
		Id = "Blizzard",
		DisplayName = "Blizzard",
		Kind = "Random",
		Goal = "Stay near the heat beacons for double shards!",
		Weight = 15,
		BaseSeconds = 105,
		MinZone = 1,
		RewardBlocks = 0,
	},
	AuroraNight = {
		Id = "AuroraNight",
		DisplayName = "Aurora Night",
		Kind = "Random",
		Goal = "Northern lights! Egg luck is doubled!",
		Weight = 15,
		BaseSeconds = 150,
		MinZone = 1,
		RewardBlocks = 0,
	},
	-- Framework test event: never rolled. EventService registers it in Studio only, and ForceEvent can start it.
	DebugPing = {
		Id = "DebugPing",
		DisplayName = "Test event",
		Kind = "Random",
		Goal = "Framework test: a server-wide melt boost, then a small reward.",
		Weight = 0,
		BaseSeconds = 12,
		MinZone = 1,
		RewardBlocks = 1,
	},
} :: { [string]: Event }

-- BALANCE (event rewards): an event should be worth about 1 to 3 minutes of normal melting. A flat "blocks" reward
-- did not do that: with upgrades and better tools a player's income per minute grows far faster than the value of one
-- block (Zone 2: 40 blocks = about 0.1 minute). So rewards are counted in REWARD UNITS, where 40 units = one minute of the
-- zone's typical income. IncomePerMinute comes from the progression model in docs/balance (gate price / minutes spent in
-- the zone: Zone 1 from docs/balance/wave.py, Zone 2 from docs/balance/castle.py, Zone 3 from docs/balance/lake.py, Zone 4 from docs/balance/cavern.py, Zone 5 from the Lava Cannon's 10B over its ~20 minutes
-- with 10% going to upgrades). Re-tune these if the economy numbers change.
EventConfig.IncomePerMinute = { [1] = 300, [2] = 16000, [3] = 190000, [4] = 1500000, [5] = 500000000 } :: { [number]: number }
EventConfig.RewardUnitsPerMinute = 40

-- Meltwater one reward unit is worth in the zone.
function EventConfig.RewardUnit(zoneId: number): number
	return (EventConfig.IncomePerMinute[zoneId] or EventConfig.IncomePerMinute[1]) / EventConfig.RewardUnitsPerMinute
end

-- Shards of the zone worth this many reward units when sold (at least 1).
function EventConfig.ShardsWorth(zoneId: number, units: number): number
	local zone = ZoneConfig.Get(zoneId)
	local perShard = EventConfig.BlockValue(zoneId) / math.max(zone.BlockHp * zone.ShardsPerHp, 0.0001)
	return math.max(1, math.floor(units * EventConfig.RewardUnit(zoneId) / perShard + 0.5))
end

-- Meltwater one broken block of the zone is worth when its shards are sold (solo HP, so it does not change with
-- party size). Used to size event rewards so they scale with the zone.
function EventConfig.BlockValue(zoneId: number): number
	local zone = ZoneConfig.Get(zoneId)
	local shards = zone.BlockHp * zone.ShardsPerHp
	return shards * ShardConfig.GetSellValue(zone.DropShard, zone.SellMultiplier)
end

function EventConfig.Get(eventId: string): Event
	local event = EventConfig.Events[eventId]
	assert(event, `EventConfig: no event {eventId}`)
	return event
end

-- Seconds until the next roll: MinGap to MaxGap.
function EventConfig.RollGap(random: Random): number
	return random:NextNumber(EventConfig.MinGapSeconds, EventConfig.MaxGapSeconds)
end

return EventConfig
