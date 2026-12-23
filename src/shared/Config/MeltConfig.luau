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
}

local MeltConfig = {}

MeltConfig.Cell = 4 -- studs: Roblox's fixed terrain cell size

-- Hits are collected, then written to the terrain this often, with a cap (measured on a phone in task A1).
MeltConfig.FlushPerSecond = 10
MeltConfig.ChunkCells = 8
MeltConfig.MaxChunksPerFlush = 24

-- What is left of a cell below these amounts goes at once, so no thin crumbs stay behind.
MeltConfig.SnowSnapDepth = 0.5 -- studs
MeltConfig.IceSnapFill = 0.2 -- share of a cell
MeltConfig.BareHeight = 0.3 -- studs above the field's corner: terrain lower than this is ground, not something to melt

-- What the snow, ice and ground look like. Each entry is one of the terrain's own material slots (2 to 22 are Roblox's
-- defaults). Variant is a MaterialVariant in MaterialService, saved with the place; without it the plain material shows.
export type Surface = { Slot: number, Base: Enum.Material, Variant: string, Color: Color3 }
MeltConfig.Surfaces = {
	Snow = { Slot = 40, Base = Enum.Material.Snow, Variant = "MeltSnow", Color = Color3.fromRGB(255, 255, 255) },
	Ice = { Slot = 41, Base = Enum.Material.Glacier, Variant = "MeltIce", Color = Color3.fromRGB(150, 214, 240) },
	CrackedIce = { Slot = 42, Base = Enum.Material.Glacier, Variant = "MeltCrackedIce", Color = Color3.fromRGB(235, 248, 255) },
} :: { [string]: Surface }
MeltConfig.CrackAt = 0.65 -- ice below this share of its first amount shows cracks: it is about to break off

-- Ground that was just uncovered is dark and wet, then dries.
MeltConfig.WetSeconds = 14
MeltConfig.WetGround = {
	{ Slot = 43, Base = Enum.Material.Sand, Variant = "", Color = Color3.fromRGB(170, 146, 106) },
	{ Slot = 44, Base = Enum.Material.LeafyGrass, Variant = "", Color = Color3.fromRGB(80, 116, 58) },
	{ Slot = 45, Base = Enum.Material.Ground, Variant = "", Color = Color3.fromRGB(86, 72, 54) },
	{ Slot = 46, Base = Enum.Material.Rock, Variant = "", Color = Color3.fromRGB(62, 66, 76) },
} :: { Surface }

-- The fields hold what the old grids held: Zone 1 was 400 blocks, 2,740 HP and 1,180 shards.
MeltConfig.Fields = {
	[1] = {
		Corner = Vector3.new(-64, 0, 16),
		CellsX = 32,
		CellsY = 5,
		CellsZ = 32,
		SnowMinDepth = 2.5,
		SnowMaxDepth = 6,
		EdgeCells = 3,
		Mounds = { { X = 22, Z = 20, Radius = 4, Height = 4.2 } },
		Hp = 2740,
		IceHpShare = 0.4,
		Shards = 1180,
		Blocks = 400,
	},
} :: { [number]: Field }

MeltConfig.Brushes = {
	Lighter = { Radius = 7, Power = 1 },
	Blowtorch = { Radius = 6, Power = 1 },
	SolarLens = { Radius = 6, Power = 1 },
	Flamethrower = { Radius = 10, Power = 3.5 },
	PlasmaDrill = { Radius = 8, Power = 2.5 },
	LavaCannon = { Radius = 16, Power = 8 },
} :: { [string]: Brush }
MeltConfig.PetBrush = { Radius = 5, Power = 1 } :: Brush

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
