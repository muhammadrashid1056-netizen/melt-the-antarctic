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
FinaleConfig.HintDarkBelow = -66 -- studs high: in the dark of the cavern the glow is much fainter
FinaleConfig.HintMinDistance = 10 -- studs: not right under the player's feet

-- The ice wall across the way to the next zone, by the zone it closes. Low corner and size in studs, multiples of 4.
-- NoSign: another structure stands right in front of it (the castle), so a sign would not be seen.
-- Rise: studs higher at both ends, where it meets the cliffs.
-- Tunnel: it fills a tunnel, so the barrier is only as big as the wall.
-- Sealed: no way through on foot, whatever is thawed. The map's own cliffs fill the gap, so no ice is drawn.
-- Geyser: with Sealed, the way on is the geyser (GeyserConfig), so thawing the zone before still unlocks this one.
export type Wall = { Corner: Vector3, Size: Vector3, Height: number, OpenSeconds: number, Sealed: boolean?, Geyser: boolean?, Tunnel: boolean?, Rise: number?, NoSign: boolean? }
FinaleConfig.Walls = {
	[2] = { Corner = Vector3.new(-48, 0, 228), Size = Vector3.new(96, 40, 12), Height = 15, Rise = 20, OpenSeconds = 0.4 }, -- smashed by a giant (BeastConfig)
	[3] = { Corner = Vector3.new(196, 0, 480), Size = Vector3.new(56, 60, 20), Height = 46, OpenSeconds = 4, NoSign = true }, -- the gap in the lake's ice wall, behind the castle
	-- In the tunnel from the right corner of the lake's floor down to the cavern.
	[4] = { Corner = Vector3.new(-16, -64, 836), Size = Vector3.new(64, 40, 12), Height = 60, OpenSeconds = 5, Tunnel = true },
	-- Over the cavern's roof: the cliffs behind the lake. The glacier is reached by the geyser.
	[5] = { Corner = Vector3.new(-72, 0, 900), Size = Vector3.new(144, 72, 16), Height = 54, OpenSeconds = 6, Sealed = true, Geyser = true },
} :: { [number]: Wall }

-- Penguins frozen in the zone (positions on the ground). The single one, in the lump of ice between the two giants, wakes when
-- the ice around it is gone. The colony came to watch the fight: each stands in its own block of ice and wakes in the
-- finale. Then they all waddle to the sea. Drawn by each client.
FinaleConfig.Penguins = {
	[1] = {
		{ X = 0, Z = 136, Turn = 0.2, Colony = false },
		{ X = -6, Z = 110, Turn = 2.9, Colony = true },
		{ X = 1, Z = 107, Turn = 3.3, Colony = true },
		{ X = 7, Z = 111, Turn = 3.6, Colony = true },
		{ X = -2, Z = 102, Turn = 3, Colony = true },
		{ X = 5, Z = 101, Turn = 3.4, Colony = true },
		{ X = -8, Z = 100, Turn = 2.6, Colony = true },
	},
} :: { [number]: { Penguin } }
FinaleConfig.PenguinWakeShare = 0.34 -- the single penguin is free when this share of the ice around it is left


-- Moments (FinaleMomentsController): what players see and feel on the way to the end. Effects only.
export type Moment = { Percent: number, Text: string }
FinaleConfig.Moments = {
	[1] = {
		{ Percent = 25, Text = "The ice creaks. Something moved in there..." },
		{ Percent = 50, Text = "Halfway! It is starting to stir." },
		{ Percent = 75, Text = "Almost there. It is fighting to get out!" },
	},
	[2] = {
		{ Percent = 25, Text = "The castle trembles..." },
		{ Percent = 50, Text = "Halfway! The towers are coming down." },
		{ Percent = 75, Text = "Almost there. The castle is falling!" },
	},
	[3] = {
		{ Percent = 25, Text = "The lake cracks from shore to shore..." },
		{ Percent = 50, Text = "Halfway! You can hear water under the ice." },
		{ Percent = 75, Text = "Almost there. The last ice is giving way!" },
	},
	[4] = {
		{ Percent = 25, Text = "Something drips behind the ice..." },
		{ Percent = 50, Text = "Halfway! The pillars are coming down." },
		{ Percent = 75, Text = "Almost there. The cavern is waking up!" },
	},
	[5] = {
		{ Percent = 25, Text = "The mountain groans..." },
		{ Percent = 50, Text = "Halfway! The peaks are coming down." },
		{ Percent = 75, Text = "Almost there. The mountain is falling!" },
	},
} :: { [number]: { Moment } }
FinaleConfig.MomentShards = 9 -- places along the crest where crystals rain down

FinaleConfig.CardWait = 5 -- seconds after the thaw
FinaleConfig.CardSeconds = 9 -- the result card at the end
FinaleConfig.BannerWait = 3 -- seconds after the thaw before the banners, so they don't cover the end of it

FinaleConfig.PenguinSpeed = 9 -- studs per second
FinaleConfig.BeachPoint = Vector3.new(-6, 0, 78) -- they pass here, then spread out along the water
FinaleConfig.SeaZ = 18 -- where they reach the water
FinaleConfig.SwimToZ = -126 -- where they are gone
FinaleConfig.WaterLevel = -4

-- The water and lights of the cavern (CavernFallsController).
-- LowLightRange: in Low Performance mode only lights that reach further than this stay on.
FinaleConfig.CavernFalls = { Zone = 4, LowLightRange = 45 }

return FinaleConfig
