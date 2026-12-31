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
	Rise: { FromX: number, Y: number }?, -- from this world X on, the structure stands on ground of this height (for falling pieces)
	OnLand: boolean?, -- the map's own terrain reaches into the box: it is kept, and is not ice of the field
	Basin: Basin?, -- the ice lies in a hollow in the ground (saved with the place) instead of standing on flat ground
	SupportSlack: number?, -- instead of MeltConfig.SupportSlack: higher holds longer
	CrumbleCells: number?, -- ice that lost its support comes down at least this many cells at a time, from below; all at once if left out
	CrumbleSeconds: number?, -- with CrumbleCells: the longest it takes until all of an overhang is down ...
	CollapseSeconds: number?, -- ... and until all of a part is down that nothing holds any more
	LeastBase: number?, -- share of a low layer that must stand; with less, all above it comes down
	Clear: boolean?, -- see-through: not drawn as terrain but by each client (ClearIceController), with invisible blocks to stand on (ClearIce)
	SplitX: number?, -- the ice is two pieces, west and east of this X in the world: melting 90% of one is enough
	Borrows: Borrows?, -- its Look uses another structure's slots
	Hp: number, -- of the whole structure for a solo player (parties: ZoneConfig.PartyHpScale)
	Shards: number, -- paid for the whole structure at Mining Yield 1
	Blocks: number, -- the whole structure counts as this many blocks for stats, quests, eggs and the tutorial
}

-- The look moves into the slots once zone Thawed is thawed or a player is past FromZ, where the other one is out of sight.
export type Borrows = { Zone: number, Thawed: number, FromZ: number }

-- Colours, from the foot to the top. Takes GetSlotCount of the terrain's own material slots, from Slot on (23 to 63 are
-- free; 2 to 22 are Roblox's defaults), so no two structures may overlap. Variant (whole ice) and Cracks (one
-- for each crack step, more and more cracked) are MaterialVariants in MaterialService, saved with the place; without them the plain material shows. Terrain can't be
-- see-through: ClearIce glows a little from inside instead, like ice with light behind it.
-- Slots: a list instead of Slot, for a structure that uses default materials the map has no need for.
-- TopVariant: another texture for the last band.
-- BorrowedCracks: the cracked slots belong to another structure, which sets them up (there are only 63 slots).
export type Look = { Slot: number, Slots: { number }?, BorrowedCracks: boolean?, Base: Enum.Material, Variant: string, TopVariant: string?, Cracks: { string }, Bands: { Color3 }, Cracked: Color3 }

-- Once the ice is gone, water fills the hollow up to WaterDepth (studs above the field's corner, at most one cell).
-- ClimbTo: studs above the field's corner up to which walking against a wall lifts you up it (PitClimb).
-- Cave: there is a roof over it, and its water stands there from the start (it is part of the map).
-- Players stand on its floor, and ice that hangs free of the floor falls.
-- OpenHalf: half the size of the open ground between the walls around it (an oval): events stay inside.
export type Basin = { WaterDepth: number, FillSeconds: number, OpenHalf: Vector2, ClimbTo: number, Cave: boolean? }

-- See-through icicles that hang from the ice between Low and High (IcicleController).
export type Icicles = { Count: number, Low: Vector3, High: Vector3 }

-- The shape a hit breaks out. Without Length it is a round bite. With Length it runs on from the aim point, away from the
-- player: a deep hole or a tunnel. With EndRadius as well it is a cone that starts at the player.
export type Brush = {
	Radius: number, -- studs around the aim point (or the line)
	Radii: { number }?, -- by form, instead of RadiusPerForm
	Length: number?, -- studs
	EndRadius: number?, -- studs, a cone's far end
	Power: number, -- HP removed = the tool's damage x this (covers the old splash and pierce)
}

-- One hit's shape in the world: a line with a radius at both ends. From and To are the same for a round patch.
-- Way: where the tool pointed.
export type Stroke = { From: Vector3, To: Vector3, FromRadius: number, ToRadius: number, Way: Vector3? }

local BeastConfig = require(script.Parent.BeastConfig)

local MeltConfig = {}

MeltConfig.Cell = 4 -- studs: Roblox's fixed terrain cell size

-- Getting out of a mined pit: walk against a wall steeper than SteepNormal, within Reach studs, and rise at Speed studs/s.
MeltConfig.PitClimb = { Speed = 16, Reach = 2.8, SteepNormal = 0.6 }

MeltConfig.DrawsPerSecond = 10 -- the server's own picture of melting ice, for collisions and for far away
MeltConfig.SendsPerSecond = 20 -- worn and broken cells are told to the clients, which draw every frame (MeltGlideController)
MeltConfig.MaxWornSent = 1400 -- cells per message
MeltConfig.ChunkCells = 8
MeltConfig.LeastFill = 0.25 -- share of a cell: a thinner edge of a shape is left out
MeltConfig.Swell = 0.4 -- cells: smooth ice looks this much fatter than it is, so holes are cut that much wider to look their size
MeltConfig.Ragged = 0.3 -- cells: a hole is up to this much narrower in places, so that it looks broken and not drilled
MeltConfig.CrackSteps = 3 -- a cell looks whole, cracked, then badly cracked before it breaks out
MeltConfig.SinkMost = 0.85 -- a cell sinks in by up to this share while it is worn down: that also makes the edge of a hole round ...
MeltConfig.SinkSeconds = 0.12 -- ... following the hits this softly
MeltConfig.VanishSeconds = 0.34 -- a broken cell shrinks away; seconds for a whole one
MeltConfig.CrackFill = { 1, 0.84, 0.58 } -- clear ice: how full a cell looks at each crack step
MeltConfig.BareHeight = 0.3 -- studs above the field's corner: terrain lower than this is ground, not ice

-- Collapsing. Ice may reach this many cells further out, sideways or hanging, than it did in the untouched structure.
-- A tunnel up to about 4 cells (16 studs) wide holds; a wider hole caves in.
MeltConfig.SupportSlack = 2
MeltConfig.BaseLayers = 12 -- the lowest layers of cells that LeastBase looks at
MeltConfig.SettleSeconds = 0.18 -- between the waves of a collapse
MeltConfig.MaxBreaksSent = 90 -- cells per message; only for effects

-- Life in the snow (SnowController), and the steam's drift.
MeltConfig.GlintsPerSecond = 26
MeltConfig.VeilsPerSecond = 2.2
MeltConfig.Wind = Vector3.new(1.9, 0, 0.8) -- studs per second squared

-- Clear ice: how it looks from the foot to the top. Whiter where it is cracked.
MeltConfig.ClearIce = {
	Material = Enum.Material.Sand, -- matte, so no facet flashes; ice and plastic glint, glass ignores how solid each spot is (Alpha)
	Transparency = 0.06, -- of the whole piece; at 0 nothing shows through
	Alpha = 0.64, -- how solid the ice looks: 0 is clear, 1 is solid
	FootAlpha = 0.85, -- frosted at the foot ...
	FootShades = 1.6, -- ... up to about this many sixths of its height
	CrackAlpha = 0.35, -- more solid where it is cracked
	Snow = Color3.fromRGB(238, 244, 252), -- lies on what faces up
	SnowAlpha = 0.97,
	SnowSlope = NumberRange.new(0.15, 0.8), -- how level it must be for the first frost, and for the most
	SnowMost = 0.95, -- how white the frost gets
	Clouds = 0.62, -- how white the milky patches in it are
	CloudSize = 13, -- studs
	Smooth = 0.65, -- 0: every facet flat, 1: round
	Reflectance = 0,
	Tint = Color3.fromRGB(236, 242, 248), -- over all its colours
	Warm = Color3.fromRGB(255, 196, 164), -- the evening sky on its upper edges ...
	WarmMost = 0.4, -- ... this strong at most
	WarmFrom = Vector3.new(0, 0.8, 0.6), -- ... from there
	Crystals = 6, -- groups of crystals at the foot of each piece
	CrystalHeight = NumberRange.new(7, 15), -- studs
	Glow = Color3.fromRGB(150, 205, 235), -- the light inside each piece; fades as it melts
	GlowBrightness = 1.1,
	GlowRange = 48, -- studs
	RockTransparency = 0.6, -- ClearIceRocks: the glass rocks it is made of where meshes are not allowed
	RockSize = NumberRange.new(1.9, 2.35), -- times a cell
	RockLow = Color3.fromRGB(116, 192, 230),
	RockHigh = Color3.fromRGB(214, 242, 252),
	Jitter = 1.5, -- studs: how uneven its faces are
	Low = Color3.fromRGB(48, 98, 142),
	High = Color3.fromRGB(186, 216, 232),
	Cracked = Color3.fromRGB(244, 252, 255),
}

MeltConfig.Fields = {
	-- A mammoth and a polar bear, frozen as they were about to fight, each in its own iceberg (BeastConfig). Freeing one is
	-- enough, so each holds what a whole zone should: half of the numbers below.
	[1] = {
		Corner = Vector3.new(-96, 0, 104),
		CellsX = 48,
		CellsY = 17,
		CellsZ = 21,
		Shape = "Beasts",
		Clear = true,
		SplitX = BeastConfig.SplitX,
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
		Hp = 6000,
		Shards = 3540,
		Blocks = 1200,
	},
	-- The ice palace on its hill behind a trench, its back against the ice wall of the lake: it blocks the way in (CastleConfig): the ice behind its walls. Deep blue below, pale on top.
	[2] = {
		Corner = Vector3.new(-192, 0, 240),
		CellsX = 170,
		CellsY = 62,
		CellsZ = 58,
		Shape = "Castle",
		OnLand = true,
		Rise = { FromX = 344, Y = 16 },
		Look = {
			Slot = 49, -- to 60
			Base = Enum.Material.Glacier,
			Variant = "PalaceCore",
			Cracks = { "CrackedIce1", "CrackedIce2" },
			Bands = {
				Color3.fromRGB(152, 192, 230),
				Color3.fromRGB(159, 201, 235),
				Color3.fromRGB(169, 209, 240),
				Color3.fromRGB(178, 217, 244),
				Color3.fromRGB(188, 224, 247),
				Color3.fromRGB(201, 232, 250),
			},
			Cracked = Color3.fromRGB(187, 222, 245),
		},
		SupportSlack = 16, -- like the ice mountain: bored through, the rest stands until nothing holds it
		ShellReach = 16,
		Hp = 62000, -- docs/balance/castle.py; the town and its wall have about 30% of it
		Shards = 2590,
		Blocks = 680,
	},
	-- The frozen lake: a thick sheet of ice in a hollow in the ground, mined down from the top. Dark and clear with a
	-- frosted top; fresh cuts are turquoise.
	[3] = {
		Corner = Vector3.new(-84, -64, 540),
		CellsX = 108,
		CellsY = 19,
		CellsZ = 72,
		Shape = "Lake",
		Look = {
			Slot = 0,
			Slots = { 2, 3, 4, 5, 7, 11, 12, 13, 15, 16, 17 }, -- grass, slate, brick...: the map uses none of them
			Base = Enum.Material.Glacier,
			Variant = "LakeIce", -- its colour is in the texture, so the cracks stay white: bands only shade it
			TopVariant = "LakeFrost",
			Cracks = { "LakeCracked1", "LakeCracked2" },
			Bands = {
				Color3.fromRGB(150, 196, 214),
				Color3.fromRGB(172, 214, 226),
				Color3.fromRGB(196, 232, 238),
				Color3.fromRGB(222, 246, 248),
				Color3.fromRGB(226, 244, 252),
			},
			Cracked = Color3.fromRGB(236, 252, 255),
		},
		Basin = { WaterDepth = 4, FillSeconds = 5, OpenHalf = Vector2.new(196, 130), ClimbTo = 69.5 },
		Hp = 850000, -- docs/balance/lake.py
		Shards = 2500,
		Blocks = 600,
	},
	-- The cavern: pillars and spires along the walls, frozen edges on the steps, and an ice blossom in the middle.
	-- Pale ice, darker at the foot, with white streaks: it takes its colours from the crystals around it.
	[4] = {
		Corner = Vector3.new(-100, -116, 980),
		CellsX = 50,
		CellsY = 24,
		CellsZ = 50,
		Shape = "Cavern",
		Look = {
			Slot = 0,
			Slots = { 9, 18, 8, 14, 31, 32, 35, 36 }, -- cracked: the wave's
			BorrowedCracks = true,
			Base = Enum.Material.Glacier,
			Variant = "CaveIce", -- no glow of its own: the crystals colour it
			Cracks = { "WaveCracked1", "WaveCracked2" },
			Bands = {
				Color3.fromRGB(140, 168, 222),
				Color3.fromRGB(158, 194, 232),
				Color3.fromRGB(180, 216, 238),
				Color3.fromRGB(214, 236, 246),
			},
			Cracked = Color3.fromRGB(206, 236, 248),
		},
		Basin = { WaterDepth = 4, FillSeconds = 5, OpenHalf = Vector2.new(98, 84), ClimbTo = 0, Cave = true },
		Hp = 6500000, -- docs/balance/cavern.py
		Shards = 2500,
		Blocks = 600,
	},
	-- The ice mountain, solid ice you can bore through (IceShapes.Mountain). MountainConfig has the
	-- crystals on it.
	[5] = {
		Corner = Vector3.new(-200, 64, 1456),
		CellsX = 100,
		CellsY = 102,
		CellsZ = 84,
		Shape = "Mountain",
		Look = { -- the wave's own slots, because all 63 are in use: see Borrows
			Slot = 23,
			Base = Enum.Material.Glacier,
			Variant = "ClearIce",
			Cracks = { "WaveCracked1", "WaveCracked2" },
			Bands = {
				Color3.fromRGB(14, 34, 104), -- clefts
				Color3.fromRGB(20, 68, 168),
				Color3.fromRGB(28, 114, 206),
				Color3.fromRGB(66, 166, 220),
				Color3.fromRGB(22, 178, 196), -- inside
				Color3.fromRGB(98, 210, 212),
				Color3.fromRGB(156, 204, 230),
				Color3.fromRGB(222, 232, 242), -- snow
			},
			Cracked = Color3.fromRGB(180, 216, 234),
		},
		Borrows = { Zone = 1, Thawed = 4, FromZ = 1125 },
		SupportSlack = 16, -- you can dig far into its foot before anything comes down, and a little comes down bit by bit
		CrumbleCells = 26,
		CrumbleSeconds = 14,
		CollapseSeconds = 9, -- its whole foot gone
		LeastBase = 0.12, -- a few thin stumps don't carry a mountain
		ShellReach = 34, -- a hit on a crag finds the ice that holds it
		Hp = 20000000, -- docs/balance/glacier.py
		Shards = 2500,
		Blocks = 600,
	},
} :: { [number]: Field }

-- Every tool has its own shape (docs/PLAN_OVERHAUL.md section 3).
MeltConfig.Brushes = {
	Lighter = { Radius = 3.5, Power = 0.4 },
	Blowtorch = { Radius = 3, Length = 10, Power = 0.42 },
	EmberAxe = { Radius = 9, Power = 1 },
	SolarLens = { Radius = 8, Power = 1 }, -- the comet's tunnel; its burst is in ToolConfig.Comet
	Flamethrower = { Radius = 4, EndRadius = 13, Length = 30, Power = 4 },
	FireworkLauncher = { Radius = 12, Power = 1 }, -- its middle; its stars are smaller (ToolConfig.Spread) and they share the power
	PlasmaDrill = { Radius = 6.5, Power = 1 }, -- all along the way of its shot, before it grows (ToolConfig.Shot)
	StormCoil = { Radius = 5.5, Power = 1 }, -- each spot
	LavaCannon = { Radius = 14, Power = 1 }, -- where it bursts; its way is in ToolConfig.Flow
	SunfallStaff = { Radius = 44, Radii = { 44, 52, 61, 72 }, Power = 1 }, -- wider at levels 4, 7 and 10; the others add power
} :: { [string]: Brush }
MeltConfig.RadiusPerForm = 0.08 -- a hole is this much wider with each stronger form of a weapon (ToolConfig.FormLevels)

-- Boring: whatever flies or slides through the ice opens a tunnel all along its way, there and back. Its core is Core of its full
-- width and opens even if the weapon is too weak for this ice; the rest takes the weapon's own power. So that nobody clears a late
-- zone with an axe, a player gets only so much of this for free: a whole structure's worth in Seconds, saved up for Saved seconds.
MeltConfig.Bore = { Core = 0.75, Seconds = 3600, Saved = 90, Narrow = 0.6 } -- Narrow: how wide the core still is when little is left

-- Chunks: what melting drops. Shards add up per player until they fill a chunk, so there are few and big ones.
MeltConfig.IceChunkShards = 4
MeltConfig.ChunkMaxDistance = 9 -- studs from the player where a chunk lands at most (plus its scatter)
MeltConfig.MaxChunksPerHit = 4 -- a strong hit drops bigger chunks, not more
MeltConfig.ChunkScatter = 4 -- studs from the melted spot
MeltConfig.ChunkMergeRadius = 5 -- a new chunk joins one of the same kind this close
MeltConfig.MaxChunksPerZone = 60 -- above this, new chunks always join the nearest one
MeltConfig.ChunkPickupHeight = 20 -- studs: chunks are collected by flat distance, up to this far above or below

-- True for a spot on an ice structure, false for the ground (which is terrain too, at the field's lowest height).
function MeltConfig.IsIce(position: Vector3, material: Enum.Material): boolean
	for _, field in MeltConfig.Fields do
		local at = position - field.Corner
		-- The floor of a basin is higher in places: there the material tells ice from ground.
		if at.Y > MeltConfig.BareHeight and (not (field.Basin or field.OnLand) or material == field.Look.Base) and at.X >= 0 and at.X <= field.CellsX * MeltConfig.Cell and at.Z >= 0 and at.Z <= field.CellsZ * MeltConfig.Cell then
			return true
		end
	end
	return false
end

-- The same for what a ray hit. Models that melt but do not look like ice (the houses in Zone 2) carry the attribute Melts.
function MeltConfig.IsIceHit(result: RaycastResult): boolean
	return result.Instance:GetAttribute("Melts") == true or MeltConfig.IsIce(result.Position, result.Material)
end

-- World Y of the ground under a structure, roughly: where broken pieces land.
function MeltConfig.GetFloor(field: Field, position: Vector3): number
	local rise = field.Rise
	return if rise and position.X >= rise.FromX then rise.Y elseif rise then field.Corner.Y + 2 else field.Corner.Y
end

function MeltConfig.GetBrush(toolId: string, form: number?): Brush
	local brush = MeltConfig.Brushes[toolId] or MeltConfig.Brushes.Lighter
	if not form or form <= 1 then
		return brush
	end
	local wider = if brush.Radii then brush.Radii[math.min(form, #brush.Radii)] / brush.Radius else 1 + MeltConfig.RadiusPerForm * (form - 1)
	return { Radius = brush.Radius * wider, Length = brush.Length, EndRadius = brush.EndRadius and brush.EndRadius * wider, Power = brush.Power }
end

-- The terrain slot of a colour band (1 to #Bands) at a crack step (0 = whole). Two bands share their cracked slots.
function MeltConfig.GetSlot(look: Look, band: number, crack: number): number
	local place = if crack == 0 then band else #look.Bands + (band - 1) // 2 * (MeltConfig.CrackSteps - 1) + crack
	return if look.Slots then look.Slots[place] else look.Slot + place - 1
end

function MeltConfig.GetSlotCount(look: Look): number
	return #look.Bands + (#look.Bands + 1) // 2 * (MeltConfig.CrackSteps - 1)
end

-- Where a hit lands, seen from the player's `eye`. Cones are flat, at the height of the aim point.
function MeltConfig.GetStroke(brush: Brush, eye: Vector3, point: Vector3): Stroke
	local round: Stroke = { From = point, To = point, FromRadius = brush.Radius, ToRadius = brush.Radius, Way = point - eye }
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
