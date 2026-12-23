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

-- The shape a hit melts. Without Length it is a round patch. With Length it runs on from the aim point, away from the
-- player: a deep hole or a tunnel. With EndRadius as well it is a cone that starts at the player.
export type Brush = {
	Radius: number, -- studs around the aim point (or the line)
	Length: number?, -- studs
	EndRadius: number?, -- studs, a cone's far end
	Power: number, -- HP removed = the tool's damage x this (covers the old splash and pierce)
	SnowPower: number?, -- times Power on snow, and how much faster a spot melts (1)
	IcePower: number?, -- the same on ice (1)
	MeltSeconds: number, -- the least time an untouched spot takes to melt while the tool is held on it, without tool levels
	-- and upgrades. Those shorten it, up to MaxSpeedUp times. A tool that is
	-- stronger than that melts a wider patch instead (up to Spill), so one tap never clears a spot
	Edge: number?, -- how fast the rim melts compared to the middle: near 1 a flat sweep, near 0 a pointed hole (0.5)
	Spill: number?, -- times the radius it may widen to (MeltConfig.SpillReach)
}

-- One hit's shape in the world: a line with a radius at both ends. From and To are the same for a round patch.
export type Stroke = { From: Vector3, To: Vector3, FromRadius: number, ToRadius: number }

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

-- Every tool has its own shape (docs/PLAN_OVERHAUL.md section 3). The first two are weaker on snow than their damage says:
-- docs/balance/sweep.py.
MeltConfig.MaxSpeedUp = 1.5
MeltConfig.Brushes = {
	Lighter = { Radius = 5.5, Power = 0.75, IcePower = 0.7, MeltSeconds = 2.2, Edge = 0.85 },
	Blowtorch = { Radius = 5, Length = 4, Power = 2 / 3, IcePower = 1.8, MeltSeconds = 1, Edge = 0.3 },
	SolarLens = { Radius = 7, Power = 1, MeltSeconds = 1.1 }, -- times its heat (ToolConfig)
	Flamethrower = { Radius = 2.5, EndRadius = 10, Length = 12, Power = 3.5, SnowPower = 1.2, IcePower = 0.8, MeltSeconds = 0.9, Edge = 0.6, Spill = 1.2 },
	PlasmaDrill = { Radius = 5, Length = 16, Power = 2.5, SnowPower = 0.8, IcePower = 1.3, MeltSeconds = 0.7, Edge = 0.4, Spill = 1.2 },
	LavaCannon = { Radius = 11, Power = 8, MeltSeconds = 1, Edge = 0.35, Spill = 1.1 }, -- one shot clears the middle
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

-- Where a hit melts, seen from the player's `eye`. Cones are flat, at the height of the aim point.
function MeltConfig.GetStroke(brush: Brush, eye: Vector3, point: Vector3): Stroke
	local round = { From = point, To = point, FromRadius = brush.Radius, ToRadius = brush.Radius }
	local length = brush.Length
	if not length then
		return round
	end
	local way = point - eye
	if brush.EndRadius then
		way = Vector3.new(way.X, 0, way.Z)
		if way.Magnitude < 1 then -- straight down: a patch around the feet
			round.FromRadius, round.ToRadius = brush.EndRadius / 2, brush.EndRadius / 2
			return round
		end
		local from = Vector3.new(eye.X, point.Y, eye.Z) + way.Unit * brush.Radius
		return { From = from, To = from + way.Unit * length, FromRadius = brush.Radius, ToRadius = brush.EndRadius }
	end
	if way.Magnitude < 0.1 then
		return round
	end
	return { From = point, To = point + way.Unit * length, FromRadius = brush.Radius, ToRadius = brush.Radius }
end

return MeltConfig
