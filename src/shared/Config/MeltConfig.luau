--!strict
-- Terrain melting (Milestone 8b, docs/PLAN_OVERHAUL.md section 3). A zone listed in Fields is a field of smooth
-- snow and ice made of Roblox terrain; every other zone keeps the old grid of blocks (ZoneConfig).
--
-- A field has a fixed amount of HP, split between its snow and its ice. Tools remove HP, exactly as with blocks,
-- so upgrades and boosts keep their meaning. Percent melted, payouts and "blocks melted" all come from the share of
-- that HP removed. Start values: tune in playtests.

export type Field = {
	Corner: Vector3, -- low corner in studs; X, Y and Z must be multiples of Cell
	CellsX: number,
	CellsY: number,
	CellsZ: number,
	SnowMinDepth: number, -- studs
	SnowMaxDepth: number,
	EdgeCells: number, -- the snow gets thinner over this many cells at the border, so you can walk up it
	Mounds: { Mound },
	Hp: number, -- of the whole field for a solo player (parties: ZoneConfig.PartyHpScale)
	IceHpShare: number, -- share of Hp (0 to 1) that is in the ice
	Shards: number, -- paid for the whole field at Mining Yield 1
	Blocks: number, -- the whole field counts as this many blocks for stats, quests, eggs and the tutorial
}

-- An ice dome: middle and radii in cells, measured from the corner of the field.
export type Mound = { X: number, Z: number, Radius: number, Height: number }

export type Brush = {
	Radius: number, -- studs around the aim point
	Power: number, -- HP removed = the tool's damage x this (covers the old splash and pierce)
	MeltSeconds: number, -- the least time an untouched spot takes to melt while the tool is held on it, without tool levels
	-- and upgrades. Those shorten it, up to MaxSpeedUp times. A tool that is
	-- stronger than that melts a wider patch instead (up to SpillReach), so one tap never clears a spot
}

local MeltConfig = {}

MeltConfig.Cell = 4 -- studs: Roblox's fixed terrain cell size

-- What you see follows the true amounts on a soft spring (MeltPicture): it starts gently, sinks evenly and settles.
MeltConfig.SettleSeconds = 0.9 -- after the last hit
MeltConfig.BlastSettleSeconds = 0.25 -- plows and grenades
MeltConfig.UpdatesPerSecond = 20 -- amounts sent to the clients, which draw on every frame
-- The server's own terrain, which it needs for what stands on it. Every draw makes Roblox send a big chunk again, so it is
-- quick only for melting snow within ServerNearStuds of somebody.
MeltConfig.ServerDrawsPerSecond = 6
MeltConfig.ServerFarDrawsPerSecond = 1.5
MeltConfig.ServerNearStuds = 3
MeltConfig.ChunkCells = 8
MeltConfig.SpillReach = 1.5 -- times the brush radius

-- What is left of a cell below these amounts goes at once, so no thin crumbs stay behind.
MeltConfig.SnowSnapDepth = 0.3 -- studs
MeltConfig.IceSnapFill = 0.2 -- share of a cell
MeltConfig.BareHeight = 0.3 -- studs above the field's corner: terrain lower than this is ground, not something to melt

-- Looks. A spot gets a little bluer and darker with every step it melts, in steps too small to notice. Each step is one of
-- the terrain's own material slots (23 to 63 are free; 2 to 22 are Roblox's defaults). Variant is a MaterialVariant in
-- MaterialService, saved with the place; without it the plain material shows.
export type Look = { Slot: number, Steps: number, Base: Enum.Material, Variant: string, From: Color3, To: Color3 }
MeltConfig.SnowLook = { Slot = 39, Steps = 16, Base = Enum.Material.Snow, Variant = "MeltSnow", From = Color3.fromRGB(214, 224, 238), To = Color3.fromRGB(188, 208, 228) } :: Look
MeltConfig.IceLook = { Slot = 55, Steps = 8, Base = Enum.Material.Glacier, Variant = "MeltIce", From = Color3.fromRGB(150, 214, 240), To = Color3.fromRGB(92, 164, 216) } :: Look

-- Ground that was just uncovered is frosty and fades to its own look.
MeltConfig.FrostSteps = 4
MeltConfig.FrostFadeSeconds = 0.8
MeltConfig.FrostColor = Color3.fromRGB(176, 200, 222)
MeltConfig.FrostGround = {
	{ Slot = 23, Base = Enum.Material.Sand },
	{ Slot = 27, Base = Enum.Material.LeafyGrass },
	{ Slot = 31, Base = Enum.Material.Ground },
	{ Slot = 35, Base = Enum.Material.Rock },
} :: { { Slot: number, Base: Enum.Material } }

-- Life in the snow (SnowController), and the steam's drift.
MeltConfig.GlintsPerSecond = 26
MeltConfig.VeilsPerSecond = 2.2
MeltConfig.Wind = Vector3.new(1.9, 0, 0.8) -- studs per second squared

-- The fields hold what the old grids held: Zone 1 was 400 blocks, 2,740 HP and 1,180 shards.
-- It has less HP now, because the first two tools are weaker on snow (docs/balance/sweep.py).
MeltConfig.Fields = {
	[1] = {
		Corner = Vector3.new(-64, 0, 16),
		CellsX = 32,
		CellsY = 5,
		CellsZ = 32,
		SnowMinDepth = 2.5,
		SnowMaxDepth = 6.8,
		EdgeCells = 3,
		Mounds = { { X = 22, Z = 20, Radius = 4, Height = 4.2 } },
		Hp = 2000,
		IceHpShare = 0.4,
		Shards = 1180,
		Blocks = 400,
	},
} :: { [number]: Field }

-- Each tool reaches further and melts a wider patch than the one before. The first two are weaker on snow than their
-- damage says (Power): 3 and 12 HP a second.
MeltConfig.MaxSpeedUp = 1.5
MeltConfig.Brushes = {
	Lighter = { Radius = 4.5, Power = 0.75, MeltSeconds = 2 },
	Blowtorch = { Radius = 6.5, Power = 2 / 3, MeltSeconds = 1.1 },
	SolarLens = { Radius = 7.5, Power = 1, MeltSeconds = 1 },
	Flamethrower = { Radius = 9, Power = 3.5, MeltSeconds = 0.9 },
	PlasmaDrill = { Radius = 11, Power = 2.5, MeltSeconds = 0.8 },
	LavaCannon = { Radius = 14, Power = 8, MeltSeconds = 1 },
} :: { [string]: Brush }
MeltConfig.PetBrush = { Radius = 5, Power = 1, MeltSeconds = 2 } :: Brush

-- Chunks: what melting drops. Shards add up per player until they fill a chunk, so there are few and big ones.
MeltConfig.SnowChunkShards = 2
MeltConfig.IceChunkShards = 4
MeltConfig.MaxChunksPerHit = 4 -- a strong hit drops bigger chunks, not more
MeltConfig.ChunkScatter = 4 -- studs from the melted spot
MeltConfig.ChunkMergeRadius = 5 -- a new chunk joins one of the same kind this close
MeltConfig.MaxChunksPerZone = 60 -- above this, new chunks always join the nearest one
MeltConfig.ChunkPickupHeight = 20 -- studs: chunks are collected by flat distance, up to this far above or below

function MeltConfig.GetBrush(toolId: string): Brush
	return MeltConfig.Brushes[toolId] or MeltConfig.Brushes.Lighter
end

return MeltConfig
