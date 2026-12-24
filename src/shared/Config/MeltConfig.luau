--!strict
-- Ice destruction (Milestone 8b, docs/PLAN_OVERHAUL.md section 3). A zone listed in Fields has one big ice structure made of
-- Roblox terrain that tools break apart; every other zone keeps the old grid of blocks (ZoneConfig).
--
-- A structure has a fixed amount of HP, spread over its ice. Tools remove HP, exactly as with blocks, so upgrades and
-- boosts keep their meaning. Percent melted, payouts and "blocks melted" all come from the share of that HP removed.
-- Start values: tune in playtests.

export type Field = {
	Corner: Vector3, -- low corner in studs; X, Y and Z must be multiples of Cell
	CellsX: number,
	CellsY: number,
	CellsZ: number,
	Shape: string, -- in IceShapes (server)
	Look: Look,
	Icicles: Icicles?,
	ShellReach: number?, -- for ice with models around it: a hit that finds no ice goes to the nearest within this many studs
	SupportSlack: number?, -- instead of MeltConfig.SupportSlack: higher holds longer
	Hp: number, -- of the whole structure for a solo player (parties: ZoneConfig.PartyHpScale)
	Shards: number, -- paid for the whole structure at Mining Yield 1
	Blocks: number, -- the whole structure counts as this many blocks for stats, quests, eggs and the tutorial
}

-- Colours, from the foot to the top. Takes GetSlotCount of the terrain's own material slots, from Slot on (23 to 63 are
-- free; 2 to 22 are Roblox's defaults), so no two structures may overlap. Variant (whole ice) and Cracks (one
-- for each crack step, more and more cracked) are MaterialVariants in MaterialService, saved with the place; without them the plain material shows. Terrain can't be
-- see-through: ClearIce glows a little from inside instead, like ice with light behind it.
export type Look = { Slot: number, Base: Enum.Material, Variant: string, Cracks: { string }, Bands: { Color3 }, Cracked: Color3 }

-- See-through icicles that hang from the ice between Low and High (IcicleController).
export type Icicles = { Count: number, Low: Vector3, High: Vector3 }

-- The shape a hit breaks out. Without Length it is a round bite. With Length it runs on from the aim point, away from the
-- player: a deep hole or a tunnel. With EndRadius as well it is a cone that starts at the player.
export type Brush = {
	Radius: number, -- studs around the aim point (or the line)
	Length: number?, -- studs
	EndRadius: number?, -- studs, a cone's far end
	Power: number, -- HP removed = the tool's damage x this (covers the old splash and pierce)
}

-- One hit's shape in the world: a line with a radius at both ends. From and To are the same for a round patch.
export type Stroke = { From: Vector3, To: Vector3, FromRadius: number, ToRadius: number }

local MeltConfig = {}

MeltConfig.Cell = 4 -- studs: Roblox's fixed terrain cell size

MeltConfig.UpdatesPerSecond = 10 -- broken ice is drawn and sent this often
MeltConfig.ChunkCells = 8
MeltConfig.LeastFill = 0.25 -- share of a cell: a thinner edge of a shape is left out
MeltConfig.CrackSteps = 3 -- a cell looks whole, cracked, then badly cracked before it breaks out
MeltConfig.CrackFill = { 1, 0.88, 0.68 } -- how full a cell still looks at each step, so the ice sinks in where you hit it
MeltConfig.BareHeight = 0.3 -- studs above the field's corner: terrain lower than this is ground, not ice

-- Collapsing. Ice may reach this many cells further out, sideways or hanging, than it did in the untouched structure.
-- A tunnel up to about 4 cells (16 studs) wide holds; a wider hole caves in.
MeltConfig.SupportSlack = 2
MeltConfig.SettleSeconds = 0.18 -- between the waves of a collapse
MeltConfig.MaxBreaksSent = 90 -- cells per message; only for effects

-- Life in the snow (SnowController), and the steam's drift.
MeltConfig.GlintsPerSecond = 26
MeltConfig.VeilsPerSecond = 2.2
MeltConfig.Wind = Vector3.new(1.9, 0, 0.8) -- studs per second squared

MeltConfig.Fields = {
	-- A giant wave, frozen as it crashed towards the beach.
	[1] = {
		Corner = Vector3.new(-96, 0, 40),
		CellsX = 48,
		CellsY = 14,
		CellsZ = 21,
		Shape = "Wave",
		Look = {
			Slot = 23,
			Base = Enum.Material.Glacier,
			Variant = "ClearIce",
			Cracks = { "WaveCracked1", "WaveCracked2" },
			Bands = {
				Color3.fromRGB(62, 150, 196),
				Color3.fromRGB(76, 168, 208),
				Color3.fromRGB(94, 186, 218),
				Color3.fromRGB(116, 202, 226),
				Color3.fromRGB(142, 214, 234),
				Color3.fromRGB(170, 226, 240),
				Color3.fromRGB(202, 238, 248),
				Color3.fromRGB(236, 248, 255),
			},
			Cracked = Color3.fromRGB(206, 236, 248),
		},
		Icicles = { Count = 46, Low = Vector3.new(-86, 10, 34), High = Vector3.new(86, 60, 62) },
		Hp = 3000,
		Shards = 1770,
		Blocks = 600,
	},
	-- The ice palace in a clearing in the forest (CastleConfig): the ice behind its walls. Deep blue below, pale on top.
	[2] = {
		Corner = Vector3.new(-84, 0, 276),
		CellsX = 42,
		CellsY = 48,
		CellsZ = 32,
		Shape = "Castle",
		Look = {
			Slot = 49, -- to 60
			Base = Enum.Material.Glacier,
			Variant = "PalaceCore",
			Cracks = { "CrackedIce1", "CrackedIce2" },
			Bands = {
				Color3.fromRGB(96, 158, 216),
				Color3.fromRGB(108, 172, 224),
				Color3.fromRGB(122, 184, 232),
				Color3.fromRGB(136, 196, 238),
				Color3.fromRGB(152, 208, 243),
				Color3.fromRGB(172, 220, 247),
			},
			Cracked = Color3.fromRGB(150, 204, 240),
		},
		SupportSlack = 5,
		ShellReach = 16,
		Hp = 55000, -- docs/balance/castle.py
		Shards = 2300,
		Blocks = 600,
	},
} :: { [number]: Field }

-- Every tool has its own shape (docs/PLAN_OVERHAUL.md section 3).
MeltConfig.Brushes = {
	Lighter = { Radius = 5, Power = 0.4 },
	Blowtorch = { Radius = 4.5, Length = 6, Power = 0.42 },
	SolarLens = { Radius = 7, Power = 0.65 }, -- times its heat (ToolConfig)
	Flamethrower = { Radius = 4, EndRadius = 11, Length = 16, Power = 3.5 },
	PlasmaDrill = { Radius = 6, Length = 100, Power = 2.5 }, -- straight through anything
	LavaCannon = { Radius = 14, Power = 8 },
} :: { [string]: Brush }
MeltConfig.PetBrush = { Radius = 5, Power = 1 } :: Brush

-- Chunks: what melting drops. Shards add up per player until they fill a chunk, so there are few and big ones.
MeltConfig.IceChunkShards = 4
MeltConfig.ChunkMaxDistance = 9 -- studs from the player where a chunk lands at most (plus its scatter)
MeltConfig.MaxChunksPerHit = 4 -- a strong hit drops bigger chunks, not more
MeltConfig.ChunkScatter = 4 -- studs from the melted spot
MeltConfig.ChunkMergeRadius = 5 -- a new chunk joins one of the same kind this close
MeltConfig.MaxChunksPerZone = 60 -- above this, new chunks always join the nearest one
MeltConfig.ChunkPickupHeight = 20 -- studs: chunks are collected by flat distance, up to this far above or below

function MeltConfig.GetBrush(toolId: string): Brush
	return MeltConfig.Brushes[toolId] or MeltConfig.Brushes.Lighter
end

-- The terrain slot of a colour band (1 to #Bands) at a crack step (0 = whole). Two bands share their cracked slots.
function MeltConfig.GetSlot(look: Look, band: number, crack: number): number
	if crack == 0 then
		return look.Slot + band - 1
	end
	return look.Slot + #look.Bands + (band - 1) // 2 * (MeltConfig.CrackSteps - 1) + crack - 1
end

function MeltConfig.GetSlotCount(look: Look): number
	return #look.Bands + (#look.Bands + 1) // 2 * (MeltConfig.CrackSteps - 1)
end

-- Where a hit lands, seen from the player's `eye`. Cones are flat, at the height of the aim point.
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
