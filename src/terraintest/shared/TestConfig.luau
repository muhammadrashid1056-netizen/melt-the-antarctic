--!strict
-- Task A1 (docs/PLAN_OVERHAUL.md): numbers for the live terrain test. A throwaway prototype, not part of the game.

export type Tool = {
	Name: string,
	Radius: number, -- studs around the aim point
	SnowPower: number, -- studs of snow depth removed per hit at the centre
	IcePower: number, -- share of an ice cell (0 to 1) removed per hit at the centre
}

local TestConfig = {}

TestConfig.Cell = 4 -- studs: Roblox's fixed terrain cell size

-- Snow: a sheet of columns, each with its own depth. X and Z are cells; Corner is the low corner in studs.
TestConfig.Snow = {
	Corner = Vector3.new(-80, 0, 24),
	CellsX = 40,
	CellsY = 3,
	CellsZ = 30,
	MinDepth = 3,
	MaxDepth = 10,
}

-- Ice: a carvable mound with a rock spine that can't be melted.
TestConfig.Ice = {
	Corner = Vector3.new(-40, 0, 160),
	CellsX = 20,
	CellsY = 10,
	CellsZ = 16,
	SpineRadius = 0.3, -- share of the mound's radius
}

TestConfig.Tools = {
	Sweep = { Name = "Sweep", Radius = 8, SnowPower = 0.9, IcePower = 0.04 },
	Carve = { Name = "Carve", Radius = 6, SnowPower = 0.4, IcePower = 0.22 },
} :: { [string]: Tool }

TestConfig.HitsPerSecond = 8 -- per player
TestConfig.Range = 26 -- studs from the character
TestConfig.RangeLeeway = 6

-- Terrain edits: hits are collected, then written this often, with a cap on chunks per write.
TestConfig.FlushPerSecond = 10
TestConfig.ChunkCells = 8
TestConfig.MaxChunksPerFlush = 24

-- Fake players: some sweep snow, some carve ice.
TestConfig.MaxBots = 8
TestConfig.IceBots = 3
TestConfig.BotSnow = { Name = "BotSnow", Radius = 7, SnowPower = 0.45, IcePower = 0 } :: Tool
TestConfig.BotIce = { Name = "BotIce", Radius = 7, SnowPower = 0, IcePower = 0.1 } :: Tool
TestConfig.RefillAt = 0.85 -- share melted at which the load refills everything, so it never runs out

-- The automatic test. Seconds are measured after SettleSeconds.
TestConfig.SettleSeconds = 4
TestConfig.ProbeEvery = 1
TestConfig.ProbeTimeout = 3
TestConfig.Phases = {
	{ Name = "Nothing melting", Bots = 0, Seconds = 15 },
	{ Name = "1 player", Bots = 1, Seconds = 30 },
	{ Name = "8 players", Bots = 8, Seconds = 60 },
	{ Name = "8 players, long", Bots = 8, Seconds = 180 },
}

-- Pass marks from STOP 1 in the plan. MemoryGrowth is our reading of "no growing memory use".
TestConfig.PassFps = 30
TestConfig.PassDelay = 0.25 -- seconds, median
TestConfig.PassMemoryGrowth = 50 -- MB, last 30 seconds against first 30 seconds of the long phase

-- The delay probe: one cell that nobody melts, switched on and off through the normal write queue.
TestConfig.ProbeCorner = Vector3.new(-20, 0, 8)

return TestConfig
