--!strict
-- Zone tuning. Each zone's ice has about 8 to 10x the HP of the last, and its shards
-- are worth about 8 to 10x more (design doc, "Progression math"). Start values: tune in playtests.
-- ZoneService builds each zone's ice grid from these values at server start.

export type Zone = {
	Id: number,
	Name: string,
	BlockHp: number, -- HP of one ice block for a solo player
	ShardsPerHp: number, -- shards dropped per block = BlockHp * ShardsPerHp * Mining Yield
	DropShard: string, -- ShardConfig id dropped by this zone's ice
	SellMultiplier: number, -- multiplies every shard's base value in this zone
	GridSize: Vector2, -- blocks across (X) and deep (Z)
	BlockSize: number, -- studs, cube edge
	BlockGap: number, -- studs between blocks, so they read as separate chunks
	Origin: Vector3, -- centre of the field's bottom face
	IceColor: Color3,
	IceReflectance: number, -- 0 to 1: how much of the sky the ice blocks mirror (lakes shine most)
	ResetDelay: number, -- seconds between 100% melted and the zone refreezing
	GatePrice: number, -- Meltwater to unlock the zone (0 = open from the start); zones unlock in order
	Reach: number?, -- studs from Origin (flat) that count as being in the zone; 160 if left out
	Area: Rect?, -- ground (X, Z) that is this zone's, whichever origin is nearest
	SnowFraction: number?, -- share of the zone's blocks that are soft snow (0 to 1): vehicles plow them, tools melt them fast
	Open: Vector2?, -- open ground without any ice yet, studs across (X) and deep (Z) round Origin: no blocks are built
	OpenAt: Vector3?, -- the middle of the open ground, if it is not Origin
	From: number?, -- everything above ground from this Z on belongs to the zone, however far from Origin
	Underground: boolean?, -- a cave: no random events there (they need the sky and open ground)
	GatePosition: Vector3?, -- centre of the gate on the ground, on the way to the zone (nil when open)
}

local ZoneConfig = {}

-- Ice HP scales with party size so a solo player and a party of 8 clear a zone in a similar time.
-- HP = BlockHp * (1 + PartyHpScale * (partySize - 1))
ZoneConfig.PartyHpScale = 0.6

-- Event timers (milestone 7) scale too: a party gets this much extra time per extra player, because a bigger
-- party is spread over a bigger area. Use ZoneConfig.GetEventSeconds for every party-sized event timer.
ZoneConfig.PartyEventTimeScale = 0.15

-- Snow blocks are soft: a fraction of an ice block's HP, and fewer shards. Vehicles plow them (VehicleService); tools
-- melt them quickly. The same blocks are snow after every refreeze (they come from the template).
ZoneConfig.SnowHpFactor = 0.1
ZoneConfig.SnowShardFactor = 0.25

-- Studs high: everything above ground is over this, also the floor of the dug-out lake.
ZoneConfig.SurfaceAbove = -68

-- Open zones: events keep this far (studs) inside the open ground, so what they put around "the field" still fits.
ZoneConfig.OpenMargin = 12

ZoneConfig.Zones = {
	[1] = {
		Id = 1,
		Name = "Frozen Shore",
		BlockHp = 10,
		ShardsPerHp = 0.4, -- 4 shards per block at Mining Yield 1
		DropShard = "Ice",
		SellMultiplier = 2, -- worth more rather than more of them, so the backpack fills slower: docs/balance/wave.py
		GridSize = Vector2.new(20, 20),
		BlockSize = 6,
		BlockGap = 0.2,
		Origin = Vector3.new(0, 0, 144), -- in front of the spawn, on the baseplate
		IceColor = Color3.fromRGB(175, 220, 245),
		IceReflectance = 0.16,
		GatePrice = 0,
		SnowFraction = 0.35,
		ResetDelay = 10,
	},
	-- About 9x the HP of Zone 1 and about 9x the Meltwater per HP: 9 BlueIce shards per block,
	-- each worth 3 (BlueIce) * 6 (this zone's multiplier) = 18. Start values: tune in the balance pass.
	[2] = {
		Id = 2,
		Name = "Frozen Forest",
		BlockHp = 90,
		ShardsPerHp = 0.1,
		DropShard = "BlueIce",
		SellMultiplier = 12,
		GridSize = Vector2.new(30, 25),
		BlockSize = 6,
		BlockGap = 0.2,
		Origin = Vector3.new(0, 0, 332), -- on the path, before the village square
		Open = Vector2.new(64, 60), -- the village square: events happen here
		OpenAt = Vector3.new(0, 0, 374),
		Reach = 330,
		Area = Rect.new(-200, 240, 504, 468), -- the town and the castle
		IceColor = Color3.fromRGB(150, 205, 215),
		IceReflectance = 0.12,
		ResetDelay = 10,
		GatePrice = 0, -- thawing Zone 1 opens it (FinaleConfig.Walls)
		SnowFraction = 0.3,
	},
	-- Each zone is about 9x the HP and about 9x the Meltwater per HP of the last, in 8 bigger shards a block
	-- (so a block fits a backpack). Zone 3 is one frozen lake (MeltConfig.Fields): AncientIce (10) x 36 = 360 per shard,
	-- docs/balance/lake.py. Zone 5 has no ice until I5c, only its old prices.
	[3] = {
		Id = 3,
		Name = "Ice Lakes",
		BlockHp = 800,
		ShardsPerHp = 0.01,
		DropShard = "AncientIce",
		SellMultiplier = 36,
		GridSize = Vector2.new(14, 14),
		BlockSize = 6,
		BlockGap = 0.2,
		Origin = Vector3.new(132, 0, 684),
		Reach = 255,
		IceColor = Color3.fromRGB(110, 170, 230),
		IceReflectance = 0.28,
		ResetDelay = 10,
		GatePrice = 0, -- thawing Zone 2 opens it (FinaleConfig.Walls)
		SnowFraction = 0.2,
	},
	-- Zone 4, the cave under the ice behind the lake ("zone 3.5"): ice pillars and spires around a big pool (MeltConfig.Fields).
	-- FossilChip (25) x 120 = 3,000 per shard, docs/balance/cavern.py.
	[4] = {
		Id = 4,
		Name = "Crystal Cavern",
		BlockHp = 2400,
		ShardsPerHp = 0.0033333,
		DropShard = "FossilChip",
		SellMultiplier = 120,
		GridSize = Vector2.new(14, 14),
		BlockSize = 6,
		BlockGap = 0.2,
		Origin = Vector3.new(0, -110, 1052),
		Reach = 175,
		IceColor = Color3.fromRGB(120, 190, 235),
		IceReflectance = 0.2,
		ResetDelay = 10,
		GatePrice = 0, -- thawing Zone 3 opens it (FinaleConfig.Walls)
		Underground = true,
	},
	-- Zone 5, Glacier Fields: FossilChip (25) x 9,720 = 243,000 per shard, 1,944,000 per block.
	[5] = {
		Id = 5,
		Name = "Glacier Fields",
		BlockHp = 7200,
		ShardsPerHp = 0.0011111,
		DropShard = "FossilChip",
		SellMultiplier = 9720,
		GridSize = Vector2.new(12, 12),
		BlockSize = 6,
		BlockGap = 0.2,
		Origin = Vector3.new(0, 60.2, 1332), -- the middle of the mirror lake
		Open = Vector2.new(120, 80), -- the lake: events happen here. The ice is the mountain behind it (MeltConfig.Fields)
		From = 960, -- from the crevice on the hill to the foot of the mountain
		Reach = 430,
		IceColor = Color3.fromRGB(205, 235, 240),
		IceReflectance = 0.2,
		ResetDelay = 10,
		GatePrice = 0, -- thawing Zone 4 opens it (FinaleConfig.Walls), by the geyser
		SnowFraction = 0.1,
	},
} :: { [number]: Zone }

function ZoneConfig.Get(zoneId: number): Zone
	local zone = ZoneConfig.Zones[zoneId]
	assert(zone, `ZoneConfig: no zone {zoneId}`)
	return zone
end

-- A player counts as "in the zone" within this many studs of its origin (flat).
function ZoneConfig.GetReach(zoneId: number): number
	return ZoneConfig.Get(zoneId).Reach or 160
end

local function inArea(zone: Zone, position: Vector3): boolean
	local area = zone.Area
	return area ~= nil and position.X >= area.Min.X and position.X <= area.Max.X and position.Z >= area.Min.Y and position.Z <= area.Max.Y
end

-- The cavern lies under the last zone, so flat distance is not enough: is a height in studs on this zone's level?
function ZoneConfig.IsAtLevel(zoneId: number, height: number): boolean
	return if ZoneConfig.Get(zoneId).Underground then height < 0 else height > ZoneConfig.SurfaceAbove
end

-- Whether a spot counts as in the zone: within its reach or on its own ground, and on its level.
function ZoneConfig.IsNear(zoneId: number, position: Vector3): boolean
	local zone = ZoneConfig.Get(zoneId)
	local offset = Vector3.new(position.X - zone.Origin.X, 0, position.Z - zone.Origin.Z)
	return (offset.Magnitude <= ZoneConfig.GetReach(zoneId) or inArea(zone, position)) and ZoneConfig.IsAtLevel(zoneId, position.Y)
end

-- The zone a spot belongs to: the nearest one on its level.
function ZoneConfig.Nearest(position: Vector3): number
	for zoneId, zone in ZoneConfig.Zones do
		if inArea(zone, position) and ZoneConfig.IsAtLevel(zoneId, position.Y) then
			return zoneId
		end
	end
	local best, bestDistance = 1, math.huge
	for zoneId, zone in ZoneConfig.Zones do
		if zone.From and position.Z >= zone.From and position.Y > 0 then
			return zoneId
		end
		local distance = Vector3.new(zone.Origin.X - position.X, 0, zone.Origin.Z - position.Z).Magnitude
		if distance < bestDistance and ZoneConfig.IsAtLevel(zoneId, position.Y) then
			best, bestDistance = zoneId, distance
		end
	end
	return best
end

function ZoneConfig.GetEventSeconds(baseSeconds: number, partySize: number): number
	return math.ceil(baseSeconds * (1 + ZoneConfig.PartyEventTimeScale * (math.max(partySize, 1) - 1)))
end

function ZoneConfig.GetBlockHp(zoneId: number, partySize: number, snow: boolean?): number
	local zone = ZoneConfig.Get(zoneId)
	local size = math.max(partySize, 1)
	local hp = zone.BlockHp * (1 + ZoneConfig.PartyHpScale * (size - 1))
	if snow then
		hp *= ZoneConfig.SnowHpFactor
	end
	return math.max(math.ceil(hp), 1)
end

return ZoneConfig
