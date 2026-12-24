--!strict
-- How a terrain zone ends (docs/PLAN_OVERHAUL.md, "Comfort rules"): leftovers melt by themselves, a glow shows where
-- to go, and the last part of the zone melts in a finale that opens the way to the next one. Start values.

-- A ship stuck in the ice. It falls when less than FallShare of the ice between HeldLow and HeldHigh is left.
export type Ship = { Frozen: CFrame, Landed: CFrame, HeldLow: Vector3, HeldHigh: Vector3, FallShare: number, FallSeconds: number }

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
FinaleConfig.HintDarkBelow = -60 -- studs high: in the dark of the cavern the glow is much fainter
FinaleConfig.HintMinDistance = 10 -- studs: not right under the player's feet

-- The ice wall across the way to the next zone, by the zone it closes. Low corner and size in studs, multiples of 4.
-- Tunnel: it fills a tunnel, so the barrier is only as big as the wall.
-- Sealed: no way through on foot, whatever is thawed. The map's own cliffs fill the gap, so no ice is drawn.
-- Geyser: with Sealed, the way on is the geyser (GeyserConfig), so thawing the zone before still unlocks this one.
export type Wall = { Corner: Vector3, Size: Vector3, Height: number, OpenSeconds: number, Sealed: boolean?, Geyser: boolean?, Tunnel: boolean? }
FinaleConfig.Walls = {
	[2] = { Corner = Vector3.new(-48, 0, 164), Size = Vector3.new(96, 24, 12), Height = 15, OpenSeconds = 4 },
	[3] = { Corner = Vector3.new(-48, 0, 500), Size = Vector3.new(96, 24, 12), Height = 15, OpenSeconds = 4 },
	-- In the tunnel from the far end of the lake's floor down to the cavern.
	[4] = { Corner = Vector3.new(-24, -44, 868), Size = Vector3.new(64, 40, 12), Height = 60, OpenSeconds = 5, Tunnel = true },
	-- Over the cavern's roof: the cliffs behind the lake. The glacier is reached by the geyser.
	[5] = { Corner = Vector3.new(-72, 0, 900), Size = Vector3.new(144, 72, 16), Height = 54, OpenSeconds = 6, Sealed = true, Geyser = true },
} :: { [number]: Wall }

-- Penguins frozen in the zone (positions on the ground). The single one at the foot of the wave wakes when the ice around it is
-- gone; the colony stands deep inside and wakes in the finale. Then they all waddle to the sea. Drawn by each client.
FinaleConfig.Penguins = {
	[1] = {
		{ X = 10, Z = 77, Turn = 0.2, Colony = false },
		{ X = 24, Z = 96, Turn = 0, Colony = true },
		{ X = 18, Z = 93, Turn = 0.7, Colony = true },
		{ X = 30, Z = 92, Turn = -0.6, Colony = true },
		{ X = 21, Z = 88, Turn = 0.2, Colony = true },
		{ X = 28, Z = 101, Turn = -0.9, Colony = true },
		{ X = 19, Z = 101, Turn = 1.1, Colony = true },
	},
} :: { [number]: { Penguin } }
FinaleConfig.PenguinWakeShare = 0.34 -- the single penguin is free when this share of the ice around it is left

FinaleConfig.Ships = {
	[1] = {
		Frozen = CFrame.new(-20, 35, 64) * CFrame.Angles(0, math.rad(-14), 0) * CFrame.Angles(math.rad(-17), 0, math.rad(9)),
		Landed = CFrame.new(-22, -0.6, 42) * CFrame.Angles(0, math.rad(-32), 0) * CFrame.Angles(math.rad(-3), 0, math.rad(11)),
		HeldLow = Vector3.new(-32, 16, 50),
		HeldHigh = Vector3.new(-8, 36, 84),
		FallShare = 0.45,
		FallSeconds = 1.7,
	},
} :: { [number]: Ship }
-- Moments (FinaleMomentsController): what players see and feel on the way to the end. Effects only.
export type Moment = { Percent: number, Text: string }
FinaleConfig.Moments = {
	[1] = {
		{ Percent = 25, Text = "The wave is groaning..." },
		{ Percent = 50, Text = "Halfway! The wave is breaking apart." },
		{ Percent = 75, Text = "Almost there. The wave can barely stand!" },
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

-- The surge: the melted wave finally crashes, over the beach and into the sea.
export type Surge = { FromX: number, ToX: number, FromZ: number, ToZ: number, Starts: number, Seconds: number, Height: number }
FinaleConfig.Surges = {
	[1] = { FromX = -88, ToX = 88, FromZ = 72, ToZ = -52, Starts = 5.6, Seconds = 4.5, Height = 9 }, -- Starts: seconds into the finale
} :: { [number]: Surge }
FinaleConfig.CardSeconds = 9 -- the result card at the end
FinaleConfig.BannerWait = 3 -- seconds after the thaw before the banners, so they don't cover the surge

FinaleConfig.PenguinSpeed = 9 -- studs per second
FinaleConfig.BeachPoint = Vector3.new(-6, 0, 14) -- they pass here, then spread out along the water
FinaleConfig.SeaZ = -46 -- where they reach the water
FinaleConfig.SwimToZ = -190 -- where they are gone
FinaleConfig.WaterLevel = -4

-- The water and lights of the cavern (CavernFallsController).
-- LowLightRange: in Low Performance mode only lights that reach further than this stay on.
FinaleConfig.CavernFalls = { Zone = 4, LowLightRange = 45 }

return FinaleConfig
