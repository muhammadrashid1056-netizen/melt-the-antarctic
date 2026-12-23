--!strict
-- How a terrain zone ends (docs/PLAN_OVERHAUL.md, "Comfort rules"): leftovers melt by themselves, a glow shows where
-- to go, and the last part of the zone melts in a finale that opens the way to the next one. Start values.

export type Penguin = { X: number, Z: number, Turn: number, Colony: boolean }

local FinaleConfig = {}

-- Finale: at this share melted, the rest goes by itself, spreading out from the last player who melted.
FinaleConfig.StartAt = 0.9
FinaleConfig.Seconds = 7
FinaleConfig.DrainSeconds = 1.6 -- for one column, once the wave reaches it
FinaleConfig.Tick = 0.2 -- seconds between steps on the server
FinaleConfig.SteamPerTick = 8 -- puffs shown for each step

-- Leftovers: a patch cut off from the rest with at most this many 4-stud columns melts by itself, and pays out.
FinaleConfig.LeftoverColumns = 8
FinaleConfig.LeftoverSeconds = 1.2
FinaleConfig.ScanEvery = 1 -- seconds

-- Glow hint: shown to a player near the zone who has melted nothing with a tool for this long.
FinaleConfig.HintAfter = 10 -- seconds
FinaleConfig.HintReach = 40 -- studs outside the field where it still shows
FinaleConfig.HintMinDistance = 10 -- studs: not right under the player's feet

-- The ice wall across the way to the next zone, by the zone it closes. Low corner and size in studs, multiples of 4.
FinaleConfig.Walls = {
	[2] = { Corner = Vector3.new(-48, 0, 164), Size = Vector3.new(96, 24, 12), Height = 15, OpenSeconds = 4 },
}

-- Penguins frozen in the zone (positions on the ground). The single one near the camp wakes when its snow is gone; the
-- colony stands inside the ice mound and wakes in the finale. Then they all waddle to the sea. Drawn by each client.
FinaleConfig.Penguins = {
	[1] = {
		{ X = -8, Z = 32, Turn = 0.4, Colony = false },
		{ X = 24, Z = 96, Turn = 0, Colony = true },
		{ X = 18, Z = 93, Turn = 0.7, Colony = true },
		{ X = 30, Z = 92, Turn = -0.6, Colony = true },
		{ X = 21, Z = 88, Turn = 0.2, Colony = true },
		{ X = 28, Z = 101, Turn = -0.9, Colony = true },
		{ X = 19, Z = 101, Turn = 1.1, Colony = true },
	},
} :: { [number]: { Penguin } }
FinaleConfig.PenguinWakeHeight = 0.7 -- studs of snow under which the single penguin is free
FinaleConfig.PenguinSpeed = 9 -- studs per second
FinaleConfig.BeachPoint = Vector3.new(-6, 0, 14) -- they pass here, then spread out along the water
FinaleConfig.SeaZ = -46 -- where they reach the water
FinaleConfig.SwimToZ = -190 -- where they are gone
FinaleConfig.WaterLevel = -4

return FinaleConfig
