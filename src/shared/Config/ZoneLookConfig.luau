--!strict
-- The sky and lighting mood of each zone, and of the events that change the sky (Blizzard, Aurora Night).
-- AtmosphereController (client) blends to the look of the zone the player is nearest to, with the look of the
-- running event laid over it. Start values: tune by eye (screenshots from a fixed camera in each zone).
--
-- Every look is a full set of values; an event look only lists what it changes (the rest comes from the zone).

export type Water = { Transparency: number, Reflectance: number, WaveSize: number, WaveSpeed: number }

export type Look = {
	Sky: string, -- the picture behind it all: a key of ZoneLookConfig.Skies, or "Clear" for the place's own sky
	-- Sun, sky and light
	ClockTime: number, -- hours: sun and sky colour. 24 = midnight (blends through dusk)
	Latitude: number?, -- turns the sun's path: at 0 (the default) it passes behind you on the way in, above about 30 ahead of you
	Brightness: number,
	Exposure: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	ColorShiftTop: Color3, -- tint on surfaces facing the sun or moon
	ColorShiftBottom: Color3, -- tint bounced up from the snow onto surfaces facing away from the sun
	ShadowSoftness: number,
	StarCount: number,
	WaterColor: Color3?, -- of all water; without it ZoneLookConfig.WaterColor
	Water: Water?, -- without it ZoneLookConfig.Water
	-- Air (Atmosphere)
	AtmosphereColor: Color3, -- the haze colour near the camera
	AtmosphereDecay: Color3, -- the haze colour towards the horizon
	AtmosphereDensity: number,
	AtmosphereHaze: number,
	AtmosphereGlare: number,
	AtmosphereOffset: number,
	-- Clouds
	CloudCover: number,
	CloudDensity: number,
	CloudColor: Color3,
	-- Post effects
	Tint: Color3,
	Saturation: number,
	Contrast: number,
	BloomIntensity: number,
	BloomThreshold: number,
	SunRaysIntensity: number,
	DofFar: number,
}

local ZoneLookConfig = {}

-- Sky pictures (docs/CREDITS.md). "Clear" is the Sky saved in the place's Lighting, with sun, moon and stars.
export type SkyPictures = { Bk: string, Dn: string, Ft: string, Lf: string, Rt: string, Up: string, Turn: number? } -- Turn: degrees round, to put its light where the sun is
ZoneLookConfig.Skies = {
	Overcast = {
		Bk = "rbxassetid://90753727109261",
		Dn = "rbxassetid://113757701846685",
		Ft = "rbxassetid://130029644539396",
		Lf = "rbxassetid://108849773518292",
		Rt = "rbxassetid://91219555959413",
		Up = "rbxassetid://72229333426832",
	},
	-- Dark storm clouds with one glowing gap. The gap is behind the giants of Zone 1 (+Z, a little to the left).
	Storm = {
		Bk = "rbxassetid://5133008838",
		Dn = "rbxassetid://5132998156",
		Ft = "rbxassetid://5132998362",
		Lf = "rbxassetid://5132998795",
		Rt = "rbxassetid://5132998563",
		Up = "rbxassetid://5132999149",
		Turn = 120,
	},
	-- Our own painting: a dark violet night full of stars over a rose-gold horizon, brightest behind the mountain (+Z).
	Dusk = {
		Bk = "rbxassetid://105309773341764",
		Dn = "rbxassetid://81247853239155",
		Ft = "rbxassetid://93960323135084",
		Lf = "rbxassetid://131302503069352",
		Rt = "rbxassetid://121186987626424",
		Up = "rbxassetid://98469034204154",
	},
	-- Our own painting, seen through the crevice in the cavern's roof. The moon and the big star are up ahead (+Z).
	CavernNight = {
		Bk = "rbxassetid://72031086362053",
		Dn = "rbxassetid://96858801472946", -- the lower half is the upper one upside down: the lake in front of the glacier shows it
		Ft = "rbxassetid://100889482616975",
		Lf = "rbxassetid://100089480666490",
		Rt = "rbxassetid://96870816778734",
		Up = "rbxassetid://123995266504210",
	},
} :: { [string]: SkyPictures }

ZoneLookConfig.WaterColor = Color3.fromRGB(38, 122, 150)
ZoneLookConfig.Water = { Transparency = 0.45, Reflectance = 0.6, WaveSize = 0.18, WaveSpeed = 9 } :: Water
ZoneLookConfig.BlendSeconds = 4 -- how long the sky takes to change when you cross into another zone
ZoneLookConfig.ThawBlendSeconds = 8 -- ... and when a zone is thawed
ZoneLookConfig.EventBlendSeconds = 5 -- ... and when an event's look fades in or out
ZoneLookConfig.CheckInterval = 0.5 -- seconds between nearest-zone checks

ZoneLookConfig.Looks = {
	-- Frozen Shore: the storm is breaking. The sky has torn open behind the castle, and that low fire shines through the
	-- giants' ice towards you. Blue shade, long shadows, a dark sea.
	[1] = {
		Sky = "Storm",
		ClockTime = 8.2, -- the sun stands in the gap of the picture
		Latitude = 80,
		Brightness = 3,
		Exposure = -0.05,
		Ambient = Color3.fromRGB(64, 82, 120),
		OutdoorAmbient = Color3.fromRGB(110, 134, 176),
		ColorShiftTop = Color3.fromRGB(255, 160, 100),
		ColorShiftBottom = Color3.fromRGB(80, 130, 180),
		ShadowSoftness = 0.25,
		StarCount = 0,
		WaterColor = Color3.fromRGB(16, 62, 84),
		Water = { Transparency = 0.35, Reflectance = 0.9, WaveSize = 0.22, WaveSpeed = 8 },
		AtmosphereColor = Color3.fromRGB(178, 184, 204),
		AtmosphereDecay = Color3.fromRGB(150, 156, 186),
		AtmosphereDensity = 0.24,
		AtmosphereHaze = 1,
		AtmosphereGlare = 0.4,
		AtmosphereOffset = 0.1,
		CloudCover = 0, -- the clouds are in the picture
		CloudDensity = 0,
		CloudColor = Color3.fromRGB(200, 190, 200),
		Tint = Color3.fromRGB(255, 250, 246),
		Saturation = 0.1,
		Contrast = 0.16,
		BloomIntensity = 0.6,
		BloomThreshold = 1.5,
		SunRaysIntensity = 0.06,
		DofFar = 0.05,
	},
	-- Frozen Forest: the last of the dusk. Stars everywhere overhead, and a band of rose gold behind the mountain that throws
	-- its low light at you. (The stars are in the picture; the sun of the clock stands in its glow, hidden.)
	[2] = {
		Sky = "Dusk",
		ClockTime = 16.2,
		Latitude = 56,
		Brightness = 0.75, -- dark: the castle and the houses glow by themselves (Emissive of their materials), and so do lanterns and windows
		Exposure = -0.1,
		Ambient = Color3.fromRGB(38, 40, 76),
		OutdoorAmbient = Color3.fromRGB(44, 47, 88),
		ColorShiftTop = Color3.fromRGB(255, 160, 164),
		ColorShiftBottom = Color3.fromRGB(110, 110, 220),
		ShadowSoftness = 0.45,
		StarCount = 0,
		AtmosphereColor = Color3.fromRGB(62, 46, 92),
		AtmosphereDecay = Color3.fromRGB(104, 54, 86),
		AtmosphereDensity = 0.25,
		AtmosphereHaze = 0.4,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0.1,
		CloudCover = 0, -- nothing in front of the stars
		CloudDensity = 0,
		CloudColor = Color3.fromRGB(190, 130, 170),
		Tint = Color3.fromRGB(250, 248, 255),
		Saturation = 0.18,
		Contrast = 0.12,
		BloomIntensity = 0.6,
		BloomThreshold = 1.45,
		SunRaysIntensity = 0, -- it would burn a white hole in the painted sky
		DofFar = 0.06,
	},
	-- Ice Lakes: a cloudy sunset. The low sun stands ahead of you under a broken grey ceiling lit from below; gold and rose
	-- glint on the ice, blue shade lies behind the walls and spikes.
	[3] = {
		Sky = "Clear",
		ClockTime = 16.35,
		Latitude = 56,
		Brightness = 4.4,
		Exposure = 0,
		Ambient = Color3.fromRGB(72, 98, 144),
		OutdoorAmbient = Color3.fromRGB(92, 122, 172),
		ColorShiftTop = Color3.fromRGB(255, 160, 84),
		ColorShiftBottom = Color3.fromRGB(70, 165, 230),
		ShadowSoftness = 0.3,
		StarCount = 0,
		AtmosphereColor = Color3.fromRGB(214, 186, 202),
		AtmosphereDecay = Color3.fromRGB(255, 136, 78),
		AtmosphereDensity = 0.37, -- fog over the lake; LakeMistController adds the banks near you
		AtmosphereHaze = 2.1,
		AtmosphereGlare = 0.35, -- more burns the mountain white
		AtmosphereOffset = 0.1,
		CloudCover = 0.86,
		CloudDensity = 0.85,
		CloudColor = Color3.fromRGB(226, 164, 156),
		Tint = Color3.fromRGB(255, 246, 240),
		Saturation = 0.16,
		Contrast = 0.14,
		BloomIntensity = 0.6,
		BloomThreshold = 1.4,
		SunRaysIntensity = 0.16,
		DofFar = 0.06,
	},
	-- Crystal Cavern: almost dark. Blue-violet shadows, glowing turquoise water; the crystals and the ice are the light.
	[4] = {
		WaterColor = Color3.fromRGB(44, 206, 220),
		Sky = "CavernNight",
		ClockTime = 12, -- shows the night picture in its own colours; at a late hour the game darkens it
		Brightness = 0.6,
		Exposure = -0.15,
		Ambient = Color3.fromRGB(38, 46, 90),
		OutdoorAmbient = Color3.fromRGB(38, 46, 90),
		ColorShiftTop = Color3.fromRGB(0, 0, 0),
		ColorShiftBottom = Color3.fromRGB(0, 0, 0),
		ShadowSoftness = 0.5,
		StarCount = 0,
		AtmosphereColor = Color3.fromRGB(34, 36, 92),
		AtmosphereDecay = Color3.fromRGB(44, 30, 96),
		AtmosphereDensity = 0.3,
		AtmosphereHaze = 0, -- keeps the moon and the stars clear,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0,
		CloudCover = 0, -- nothing in front of the night sky
		CloudDensity = 0.6,
		CloudColor = Color3.fromRGB(120, 110, 170),
		Tint = Color3.fromRGB(246, 246, 255),
		Saturation = 0.04,
		Contrast = 0.1,
		BloomIntensity = 0.6,
		BloomThreshold = 1.4,
		SunRaysIntensity = 0,
		DofFar = 0,
	},
	-- Glacier Fields: a clear polar night under the painted sky you saw from the cavern, pale light on the snow, and the
	-- aurora over the glacier (Auroras). The clock stands in the afternoon because the sky pictures go black at night; the
	-- sun itself is hidden. It only comes back in the finale.
	[5] = {
		Sky = "CavernNight",
		ClockTime = 14.6,
		Latitude = -35,
		Brightness = 1,
		Exposure = -0.22,
		Ambient = Color3.fromRGB(44, 60, 112),
		OutdoorAmbient = Color3.fromRGB(58, 82, 146),
		ColorShiftTop = Color3.fromRGB(150, 190, 255),
		ColorShiftBottom = Color3.fromRGB(70, 226, 190),
		ShadowSoftness = 0.6,
		StarCount = 0,
		AtmosphereColor = Color3.fromRGB(70, 96, 170),
		AtmosphereDecay = Color3.fromRGB(60, 90, 160),
		AtmosphereDensity = 0.16,
		AtmosphereHaze = 0,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0,
		CloudCover = 0,
		CloudDensity = 0,
		CloudColor = Color3.fromRGB(70, 95, 160),
		Tint = Color3.fromRGB(222, 244, 246),
		Saturation = 0.2,
		Contrast = 0.16,
		BloomIntensity = 0.7,
		BloomThreshold = 1.3,
		SunRaysIntensity = 0,
		DofFar = 0.02,
	},
} :: { [number]: Look }

-- Thawed looks: only what changes once a terrain zone is thawed. Events still go over them.
ZoneLookConfig.ThawedLooks = {
	-- Frozen Shore: the same sky, a little calmer, with a breath of the forest's rose and lilac in the haze.
	[1] = {
		Brightness = 2.8,
		Exposure = 0,
		Ambient = Color3.fromRGB(73, 90, 130),
		ColorShiftTop = Color3.fromRGB(255, 168, 124),
		AtmosphereColor = Color3.fromRGB(180, 184, 212),
		AtmosphereDecay = Color3.fromRGB(180, 156, 188),
		WaterColor = Color3.fromRGB(18, 72, 94),
	},
	-- Frozen Forest: the spell is broken. The same starry dusk, with warmer light from the horizon.
	[2] = {
		Brightness = 1.25,
		Exposure = 0,
		ColorShiftTop = Color3.fromRGB(255, 186, 140),
		AtmosphereColor = Color3.fromRGB(76, 54, 92),
		AtmosphereDecay = Color3.fromRGB(122, 70, 80),
	},
	-- Ice Lakes: the clouds have opened. The same evening, clearer and warmer, over open water.
	[3] = {
		ClockTime = 16.2,
		Brightness = 3.6,
		AtmosphereDensity = 0.32,
		AtmosphereHaze = 1.8,
		CloudCover = 0.66,
		CloudDensity = 0.5,
	},
	-- Crystal Cavern: the water runs again and carries more light around.
	[4] = {
		Exposure = -0.05,
		Ambient = Color3.fromRGB(52, 68, 118),
		AtmosphereColor = Color3.fromRGB(46, 72, 128),
	},
} :: { [number]: { [string]: any } }

-- Where each zone's look begins, in studs along Z: at the wall or gate in front of it.
ZoneLookConfig.StartsAt = { 0, 172, 516, 858, 1190 }
ZoneLookConfig.OverCavern = 960 -- from here on, above ground is Zone 5 and under it the cavern
ZoneLookConfig.SurfaceBlendSeconds = 1.8 -- between the cavern and above ground: the geyser is quick

-- Zones with an aurora in the sky all the time.
ZoneLookConfig.Auroras = { [5] = true } :: { [number]: boolean }

-- Soft snowfall around the camera while a zone is still frozen (SnowController): flakes per second.
ZoneLookConfig.Snowfall = { [1] = 45, [2] = 70 } :: { [number]: number }
ZoneLookConfig.SnowfallBox = Vector3.new(90, 1, 90) -- studs, centred ahead of the camera
ZoneLookConfig.SnowfallHeight = 26 -- studs above the camera

-- Event looks: only what changes. The key is the EventConfig event id. They apply to players in the event's zone.
ZoneLookConfig.EventLooks = {
	-- Blizzard: a white-out. Thick grey-white air, flat light, heavy clouds, almost no colour.
	Blizzard = {
		Brightness = 1.7,
		Exposure = 0.1,
		Ambient = Color3.fromRGB(135, 145, 160),
		OutdoorAmbient = Color3.fromRGB(150, 160, 175),
		ColorShiftTop = Color3.fromRGB(215, 225, 240),
		ColorShiftBottom = Color3.fromRGB(165, 180, 205),
		ShadowSoftness = 1,
		AtmosphereColor = Color3.fromRGB(205, 212, 222),
		AtmosphereDecay = Color3.fromRGB(175, 185, 200),
		AtmosphereDensity = 0.62,
		AtmosphereHaze = 3.6,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0.05,
		CloudCover = 1,
		CloudDensity = 1,
		CloudColor = Color3.fromRGB(170, 176, 188),
		Tint = Color3.fromRGB(228, 236, 248),
		Saturation = -0.4,
		Contrast = -0.05,
		BloomIntensity = 0.2,
		SunRaysIntensity = 0,
		DofFar = 0,
	},
	-- Aurora Night: deep blue night, a bright moon, thousands of stars, green and violet bounce light off the snow.
	AuroraNight = {
		Sky = "Clear", -- stars and moon, also over the overcast shore
		ClockTime = 24,
		Brightness = 1.4,
		Exposure = 0.1,
		Ambient = Color3.fromRGB(62, 86, 140),
		OutdoorAmbient = Color3.fromRGB(78, 108, 165),
		ColorShiftTop = Color3.fromRGB(170, 200, 255),
		ColorShiftBottom = Color3.fromRGB(60, 255, 175),
		ShadowSoftness = 0.6,
		StarCount = 7000,
		AtmosphereColor = Color3.fromRGB(40, 62, 125),
		AtmosphereDecay = Color3.fromRGB(30, 85, 120),
		AtmosphereDensity = 0.1,
		AtmosphereHaze = 0.5,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0.1,
		CloudCover = 0.2,
		CloudDensity = 0.3,
		CloudColor = Color3.fromRGB(70, 95, 160),
		Tint = Color3.fromRGB(215, 245, 238),
		Saturation = 0.25,
		Contrast = 0.2,
		BloomIntensity = 0.7,
		BloomThreshold = 1.3,
		SunRaysIntensity = 0,
		DofFar = 0.06,
	},
} :: { [string]: { [string]: any } }

-- A zone look with its thawed look, then an event look laid over it.
function ZoneLookConfig.Resolve(zoneId: number, eventId: string?, thawed: boolean?): Look
	local base = ZoneLookConfig.Looks[zoneId] or ZoneLookConfig.Looks[1]
	local overlay = if eventId then ZoneLookConfig.EventLooks[eventId] else nil
	local after = if thawed then ZoneLookConfig.ThawedLooks[zoneId] else nil
	if not overlay and not after then
		return base
	end
	local merged: { [string]: any } = {}
	for key, value in base :: any do
		merged[key] = value
	end
	for key, value in after or {} do
		merged[key] = value
	end
	for key, value in overlay or {} do
		merged[key] = value
	end
	return merged :: any
end

return ZoneLookConfig
