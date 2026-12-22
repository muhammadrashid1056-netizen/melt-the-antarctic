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
	RewardBlocks: number, -- Meltwater reward, in blocks worth of the zone (EventConfig.BlockValue)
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
EventConfig.ThiefSpeed = 11 -- studs per second; a walking player is faster (16)
EventConfig.ThiefCatchRange = 6 -- studs
EventConfig.ThiefRingOffset = 9 -- studs outside the field's edge
EventConfig.ThiefStartDistance = 28 -- studs from the victim when it starts running
EventConfig.ThiefGraceSeconds = 1.5 -- nobody can catch it in the first moments
EventConfig.ThiefMinCarried = 1 -- shards in the backpack needed to be a target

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
EventConfig.AuroraCrystalShardBlocks = 10 -- shards per crystal = the shards of this many ice blocks
EventConfig.AuroraCrystalEdgeOffset = 9

-- Elf supply drop: a crate parachutes down beside the zone's field. Whoever breaks it open rolls the loot; everyone
-- else who hit it gets a small Meltwater thank-you. HP = the strongest player's melt damage for HitSeconds.
EventConfig.SupplyHitSeconds = 6
EventConfig.SupplyFallSeconds = 4
EventConfig.SupplyEdgeOffset = 10
EventConfig.SupplyCrateSize = 5
EventConfig.SupplyConsolationBlocks = 2 -- blocks' worth of Meltwater for everyone else who hit the crate
EventConfig.SupplyBoostKind = "MeltPower"
EventConfig.SupplyBoostMultiplier = 2
EventConfig.SupplyBoostSeconds = 300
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
		RewardBlocks = 40,
	},
	YetiAbduction = {
		Id = "YetiAbduction",
		DisplayName = "Yeti abduction",
		Kind = "Zone",
		Goal = "Melt the ice cage and free your teammate!",
		Weight = 0,
		BaseSeconds = 180,
		MinZone = 1,
		RewardBlocks = 40,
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
		RewardBlocks = 15,
	},
	SupplyDrop = {
		Id = "SupplyDrop",
		DisplayName = "Elf supply drop",
		Kind = "Random",
		Goal = "A gift crate is falling! Melt it open first!",
		Weight = 25,
		BaseSeconds = 90,
		MinZone = 1,
		RewardBlocks = 12, -- the shard pile, and the Meltwater that replaces a prize that cannot be given
	},
	GoldenGlacier = {
		Id = "GoldenGlacier",
		DisplayName = "Golden Glacier",
		Kind = "Random",
		Goal = "A giant golden block! Melt it together!",
		Weight = 20,
		BaseSeconds = 90,
		MinZone = 1,
		RewardBlocks = 40, -- the whole pool; a part-melted block pays that fraction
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
