--!strict
-- The opening aboard the Kettle (scene C1, KettleStage): where the ship lies, its light, the ice sample, and the great wave.
-- Spots are seen from the middle of the ship (Heart): x to starboard, z to the stern; the deck at the front is at Foredeck.
-- Looks are laid over the look of Zone 1 (ZoneLookConfig.Look). Start values: tune by eye.

local KettleConfig = {}

KettleConfig.Folder = "KettleStage" -- in ReplicatedStorage: Juno, Iceberg, WaveSkin, FoamSkin
KettleConfig.Place = "KettleSea" -- in Workspace, far from the land: the ship with its walls, on open water
KettleConfig.Heart = Vector3.new(0, 23.6, -6000) -- the middle of the ship; she points to -Z
KettleConfig.Sea = -4
KettleConfig.Foredeck = -16.6 -- the deck at the front, seen from Heart. Its middle is x 8.6; the rails are at x -4.7 and 21.9 where you wake

KettleConfig.Stands = 3.82 -- studs from a player's soles to the middle of their root, so nobody drops or rises when they may walk

KettleConfig.Swell = { Roll = 0.9, RollSeconds = 7.3 } -- degrees: how far the view rolls with the sea

-- { x, z, size }, far off in the haze.
KettleConfig.Icebergs = { { -420, -330, 0.9 }, { 380, -520, 1.3 }, { 520, 180, 0.8 } }

KettleConfig.Seat = Vector3.new(20, -14, -98) -- your eyes, sitting against the right rail
KettleConfig.Walk = { -- Juno: straight across from you at the left rail, and her way up to the bow
	Vector3.new(-2.9, -16.6, -98), Vector3.new(0, -16.6, -104), Vector3.new(3, -16.6, -114), Vector3.new(5.6, -16.6, -123), Vector3.new(7.6, -16.6, -130.5),
}
KettleConfig.WalkSpeed = 4.6

KettleConfig.Funnel = Vector3.new(8.7, 19.3, -52) -- where the smoke comes out
KettleConfig.LampColor = Color3.fromRGB(255, 172, 92)
-- { place, brightness, range, shadows }: the light of the lanterns, the portholes and the lamp over them (Workspace.KettleSea.Lanterns).
KettleConfig.Lamps = {
	{ Vector3.new(-4.5, -12.2, -104.5), 1.2, 20, true },
	{ Vector3.new(22.3, -12.2, -95.5), 1.2, 20, true },
	{ Vector3.new(-2.6, -9.7, -88.9), 1.2, 22, true },
	{ Vector3.new(2.1, -12.2, -127.6), 1.2, 18, true },
	{ Vector3.new(11.3, -14, -85.4), 0.9, 14, false },
	{ Vector3.new(8.5, -8.6, -86), 1.1, 30, true },
}
KettleConfig.Lookout = Vector3.new(9.6, -11.4, -114.5) -- your eyes when the wave comes
KettleConfig.Fallen = Vector3.new(6.2, -14.9, -113.5) -- and when it has knocked you down

KettleConfig.Shield = { -- your hand, held up at the last moment (seen from your eyes)
	Before = 1.15, -- seconds before the blow it comes up
	Raise = 0.32, -- seconds
	From = Vector3.new(1.5, -2.3, -1.3),
	To = Vector3.new(0.45, 0.05, -2),
	Shoulder = Vector3.new(1.5, -3.3, -1.1), -- far enough to stretch the arm
}

-- How rough it is in each part of the scene, 0 calm to 1: the view trembles and rolls, the lanterns gutter.
KettleConfig.Storm = { Rule = 0.08, Mist = 0.4, Fog = 0.85, NotFog = 0.55, Wall = 0.8, Hit = 1, Under = 0.15 } :: { [string]: number }

-- The ice sample: a cube of the game's clear ice (ClearIceMesh), made small.
KettleConfig.Sample = {
	Place = Vector3.new(15.2, -12.75, -110), -- on top of the crate
	Edge = 3.7, -- studs
	Clear = 4.3, -- studs from its middle that the camera keeps when the scene takes you past it
	Cells = 7, -- along each edge
	Radius = 2.5, -- cells: what a hit of the Lighter warms
	CellHits = 5, -- hits until a cell in the middle of them is gone
	Rest = 0.14, -- when this share is left, the rest falls apart
	Glow = Color3.fromRGB(130, 205, 240),
}

-- Where the players of a party stand, in world space: along the right rail, the first one where you wake.
function KettleConfig.GetSpots(): { Vector3 }
	local spots = {}
	for index = 0, 7 do
		table.insert(spots, KettleConfig.Heart + Vector3.new(19 - index // 4 * 4, KettleConfig.Foredeck + KettleConfig.Stands, -98 + index % 4 * 3.4))
	end
	return spots
end

KettleConfig.Looks = {
	-- The flash-forward: a violet night.
	Violet = {
		Sky = "Dusk", ClockTime = 16.2, Latitude = 56, Brightness = 1.8, Exposure = 0.25,
		Ambient = Color3.fromRGB(52, 38, 96), OutdoorAmbient = Color3.fromRGB(70, 48, 128),
		ColorShiftTop = Color3.fromRGB(190, 120, 255), ColorShiftBottom = Color3.fromRGB(110, 60, 200),
		AtmosphereColor = Color3.fromRGB(96, 58, 150), AtmosphereDecay = Color3.fromRGB(120, 60, 170),
		AtmosphereDensity = 0.34, AtmosphereHaze = 1.2, AtmosphereGlare = 0,
		Tint = Color3.fromRGB(204, 158, 255), Saturation = 0.1, Contrast = 0.26, SunRaysIntensity = 0, BloomIntensity = 0.9, BloomThreshold = 1.2,
	},
	-- A heavy grey morning: no sun, no colour in the sky.
	Dawn = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.9, Exposure = -0.45,
		Ambient = Color3.fromRGB(58, 68, 84), OutdoorAmbient = Color3.fromRGB(92, 106, 126),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(128, 140, 154), AtmosphereDecay = Color3.fromRGB(104, 116, 132),
		AtmosphereDensity = 0.36, AtmosphereHaze = 1.6, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.9, WaveSize = 0.5, WaveSpeed = 9 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.18, Contrast = 0.2, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
	-- The far sea goes first, hardly to be noticed.
	Haze = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.7, Exposure = -0.42,
		Ambient = Color3.fromRGB(58, 70, 86), OutdoorAmbient = Color3.fromRGB(94, 108, 126),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(128, 141, 155), AtmosphereDecay = Color3.fromRGB(104, 117, 133),
		AtmosphereDensity = 0.46, AtmosphereHaze = 2.3, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.8, WaveSize = 0.55, WaveSpeed = 11 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.18, Contrast = 0.18, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
	-- Then everything.
	Fog = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.4, Exposure = -0.35,
		Ambient = Color3.fromRGB(62, 76, 92), OutdoorAmbient = Color3.fromRGB(96, 110, 126),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(126, 140, 154), AtmosphereDecay = Color3.fromRGB(104, 118, 134),
		AtmosphereDensity = 0.64, AtmosphereHaze = 3, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.7, WaveSize = 0.7, WaveSpeed = 16 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.2, Contrast = 0.14, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
	-- It thins a little: something stands in it.
	Loom = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.25, Exposure = -0.35,
		Ambient = Color3.fromRGB(56, 68, 82), OutdoorAmbient = Color3.fromRGB(92, 106, 120),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(146, 160, 174), AtmosphereDecay = Color3.fromRGB(122, 136, 152),
		AtmosphereDensity = 0.4, AtmosphereHaze = 2.3, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.7, WaveSize = 0.9, WaveSpeed = 20 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.2, Contrast = 0.2, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
	-- The wave, never clear of the fog.
	Wall = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.25, Exposure = -0.35,
		Ambient = Color3.fromRGB(58, 70, 84), OutdoorAmbient = Color3.fromRGB(92, 106, 120),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(146, 160, 174), AtmosphereDecay = Color3.fromRGB(122, 136, 152),
		AtmosphereDensity = 0.35, AtmosphereHaze = 2, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.7, WaveSize = 1, WaveSpeed = 24 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.18, Contrast = 0.3, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
	-- Under the sea, in a dark room of its own far below the ship (KettleConfig.Under).
	Under = {
		Sky = "Overcast", ClockTime = 12, Latitude = 20, Brightness = 1.1, Exposure = -0.3,
		Ambient = Color3.fromRGB(44, 88, 98), OutdoorAmbient = Color3.fromRGB(50, 98, 110),
		ColorShiftTop = Color3.fromRGB(120, 200, 210), ColorShiftBottom = Color3.fromRGB(4, 20, 30),
		AtmosphereColor = Color3.fromRGB(14, 50, 60), AtmosphereDecay = Color3.fromRGB(8, 34, 44),
		AtmosphereDensity = 0.5, AtmosphereHaze = 2, AtmosphereGlare = 0, AtmosphereOffset = 0,
		Tint = Color3.fromRGB(190, 232, 236), Saturation = -0.1, Contrast = 0.2, SunRaysIntensity = 0, BloomIntensity = 0.6, BloomThreshold = 1.4,
	},
	-- Over you: near enough to be dark.
	Over = {
		Sky = "Overcast", ClockTime = 11, Latitude = 60, Brightness = 0.15, Exposure = -0.6,
		Ambient = Color3.fromRGB(44, 54, 66), OutdoorAmbient = Color3.fromRGB(74, 86, 98),
		ColorShiftTop = Color3.fromRGB(176, 188, 204), ColorShiftBottom = Color3.fromRGB(50, 74, 100),
		AtmosphereColor = Color3.fromRGB(150, 164, 178), AtmosphereDecay = Color3.fromRGB(122, 136, 152),
		AtmosphereDensity = 0.3, AtmosphereHaze = 1.9, AtmosphereGlare = 0, AtmosphereOffset = 0,
		WaterColor = Color3.fromRGB(8, 26, 36), Water = { Transparency = 0.1, Reflectance = 0.7, WaveSize = 1, WaveSpeed = 24 },
		Tint = Color3.fromRGB(226, 236, 250), Saturation = -0.18, Contrast = 0.36, SunRaysIntensity = 0, BloomIntensity = 0.5, BloomThreshold = 1.5,
	},
} :: { [string]: { [string]: any } }

-- After the blow: black, and three short glimpses of the sea from below. Seconds are in the shot "Under" of StoryConfig (7.5 in all).
-- Roll, Pitch, Yaw: degrees, from and to; Dim: how much of the picture is dark. Things are seen from your eyes halfway through: x right, y up, z behind;
-- Spin in degrees a second. Swirl: degrees that everything is carried round you meanwhile. Names: loose things that lay on the deck (Workspace.KettleSea), and Ice.
KettleConfig.Under = {
	Place = Vector3.new(900, -380, -6000), -- not far from the ship, or it is not drawn
	Room = 150, -- studs across
	Bubble = "rbxassetid://126287358757207",
	Water = Color3.fromRGB(14, 62, 76),
	Glimpses = {
		{ From = 2.5, Until = 3.35, Roll = { 200, 20 }, Pitch = { -35, 25 }, Yaw = { -70, 40 }, Dim = { 0, 0.05 }, Rush = 1, Swirl = 150, Things = {
			{ Name = "Crate", From = Vector3.new(-9, 4, -9), To = Vector3.new(6, -3, -5), Spin = Vector3.new(300, 200, 150) },
			{ Name = "Drum", From = Vector3.new(10, -7, -14), To = Vector3.new(-3, 7, -9), Spin = Vector3.new(-240, 280, 200) },
			{ Name = "Rope", From = Vector3.new(-3, -6, -8), To = Vector3.new(-7, 5, -6), Spin = Vector3.new(220, -190, 300) },
			{ Name = "Crate", From = Vector3.new(12, 7, -20), To = Vector3.new(3, 10, -15), Spin = Vector3.new(-180, 260, 90) },
			{ Name = "Ice", From = Vector3.new(0, 9, -18), To = Vector3.new(-9, 2, -11), Spin = Vector3.new(160, 200, 0) },
			{ Name = "Rope", From = Vector3.new(7, 1, -8), To = Vector3.new(9, -5, -7), Spin = Vector3.new(-260, 180, 240) },
		} },
		{ From = 4.35, Until = 5.1, Roll = { 140, -40 }, Pitch = { -50, 15 }, Yaw = { -30, 60 }, Dim = { 0, 0.1 }, Rush = 1, Swirl = 190, Things = {
			{ Name = "Crate", From = Vector3.new(7, -4, -8), To = Vector3.new(-7, 2, -5.5), Spin = Vector3.new(-320, 210, 180) },
			{ Name = "Drum", From = Vector3.new(-7, 8, -13), To = Vector3.new(6, 1, -8), Spin = Vector3.new(260, -220, 240) },
			{ Name = "Drum", From = Vector3.new(3, -9, -15), To = Vector3.new(-9, -2, -12), Spin = Vector3.new(-200, 180, 260) },
			{ Name = "Ice", From = Vector3.new(9, 5, -14), To = Vector3.new(-2, 8, -10), Spin = Vector3.new(210, 140, 90) },
			{ Name = "Rope", From = Vector3.new(-6, -2, -7), To = Vector3.new(4, 5, -6), Spin = Vector3.new(260, 240, -180) },
		} },
		{ From = 6.05, Until = 6.95, Roll = { 50, 15 }, Pitch = { 40, 78 }, Yaw = { -30, 20 }, Dim = { 0.1, 1 }, Rush = 0.4, Swirl = 60, Hand = true, Things = {
			{ Name = "Drum", From = Vector3.new(-7, 5, -12), To = Vector3.new(0, 2, -8), Spin = Vector3.new(120, 90, -150) },
			{ Name = "Crate", From = Vector3.new(8, 6, -16), To = Vector3.new(4, 8, -18), Spin = Vector3.new(-90, 140, 60) },
			{ Name = "Rope", From = Vector3.new(-6, -3, -8), To = Vector3.new(-3, 0, -8), Spin = Vector3.new(110, -120, 90) },
			{ Name = "Ice", From = Vector3.new(1, 7, -22), To = Vector3.new(-3, 9, -24), Spin = Vector3.new(60, 90, 30) },
			{ Name = "Lantern", From = Vector3.new(5, 1, -9), To = Vector3.new(3, -4, -7), Spin = Vector3.new(90, 60, 110) },
		} },
	},
	Toss = 0.5, -- how wildly your view is thrown about ...
	Throw = 3, -- ... and how many studs you are
}

KettleConfig.Wave = {
	Width = 1900,
	Box = Vector3.new(2000, 760, 760), -- studs: more than it ever fills
	Columns = 96, -- of the net (WaveSurface); fewer in Low Performance mode
	Rows = 54,
	Climb = 34, -- studs the water rises up the face in a second
	Swells = 15, -- studs: how far broad swells stand out of the face ...
	Ribs = 4, -- ... and the ribs along which the water is drawn up
	Torn = 16, -- studs: how ragged the lip is ...
	Lumps = 7, -- ... and how lumpy
	Tile = Vector2.new(210, 260), -- studs: the picture of ripples and foam, drawn out upwards
	Bent = 0.2, -- how far that picture is bent, in pictures
	Crest = { 0.48, 0.88 }, -- the part of the curve that can have the thick foam on it, and ...
	FoamTile = Vector2.new(80, 170), -- ... the size of its picture in studs: drawn out the way it falls
	Shade = Color3.fromRGB(84, 120, 138), -- that foam in its hollows
	Shine = 0.04,
	-- How it comes, in seconds before the blow: one movement over three shots, faster and faster, so nothing in it jumps.
	Near = 308, -- studs from the middle of the ship at the blow
	Speed = 46, -- studs a second at the blow ...
	Gains = 2.46, -- ... and how much it gains every second until then
	Curls = 5.2, -- seconds its top takes to fall ...
	Falls = 1.6, -- ... and how much faster it falls at the end (1 = not)
	Lip = 2 / 3, -- where on the curve below the front of the lip is: its 9th point of 13
	-- The face from its foot on the sea, round the thick lip and down the back: forward (towards the ship) and up, for a wave 1 high.
	-- The foot stays short, or the water would run through the ship before the wave is there.
	Shapes = {
		{ { 0.6, -0.03 }, { 0.36, 0.05 }, { 0.17, 0.2 }, { 0.03, 0.44 }, { -0.03, 0.68 }, { -0.02, 0.85 }, { 0.03, 0.93 }, { 0.09, 0.95 }, { 0.14, 0.95 }, { 0.14, 1 }, { 0.05, 1.04 }, { -0.1, 1 }, { -0.3, 0.8 } }, -- rising
		{ { 0.3, -0.03 }, { 0.19, 0.09 }, { 0.07, 0.27 }, { 0.01, 0.5 }, { 0.04, 0.72 }, { 0.13, 0.86 }, { 0.24, 0.91 }, { 0.35, 0.86 }, { 0.42, 0.73 }, { 0.48, 0.82 }, { 0.42, 0.98 }, { 0.2, 1.06 }, { -0.15, 0.93 } }, -- curling over
		{ { 0.3, -0.03 }, { 0.17, 0.08 }, { 0.05, 0.25 }, { 0, 0.46 }, { 0.05, 0.66 }, { 0.2, 0.74 }, { 0.4, 0.6 }, { 0.58, 0.36 }, { 0.68, 0.1 }, { 0.78, 0.25 }, { 0.79, 0.58 }, { 0.48, 0.94 }, { 0, 0.93 } }, -- down on the ship
	} :: { { { number } } },
	Body = Color3.fromRGB(4, 22, 32), -- the dark block behind it
	-- These are laid over the picture, whose water is dark grey: so the water is a fifth as bright as they are.
	Deep = Color3.fromRGB(18, 84, 116), -- at the foot
	Middle = Color3.fromRGB(34, 118, 146),
	High = Color3.fromRGB(70, 156, 176), -- where light shines through
	Foam = Color3.fromRGB(226, 238, 246),
	SprayWide = 820, -- studs: the part of it that smokes, in front of the ship
}

return KettleConfig
