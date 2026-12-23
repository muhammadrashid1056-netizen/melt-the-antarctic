--!strict
-- The sky and lighting mood of each zone, and of the events that change the sky (Blizzard, Aurora Night).
-- AtmosphereController (client) blends to the look of the zone the player is nearest to, with the look of the
-- running event laid over it. Start values: tune by eye (screenshots from a fixed camera in each zone).
--
-- Every look is a full set of values; an event look only lists what it changes (the rest comes from the zone).

export type Look = {
	Sky: string, -- the picture behind it all: a key of ZoneLookConfig.Skies, or "Clear" for the place's own sky
	-- Sun, sky and light
	ClockTime: number, -- hours: sun and sky colour. 24 = midnight (blends through dusk)
	Brightness: number,
	Exposure: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	ColorShiftTop: Color3, -- tint on surfaces facing the sun or moon
	ColorShiftBottom: Color3, -- tint bounced up from the snow onto surfaces facing away from the sun
	ShadowSoftness: number,
	StarCount: number,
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
export type SkyPictures = { Bk: string, Dn: string, Ft: string, Lf: string, Rt: string, Up: string }
ZoneLookConfig.Skies = {
	Overcast = {
		Bk = "rbxassetid://90753727109261",
		Dn = "rbxassetid://113757701846685",
		Ft = "rbxassetid://130029644539396",
		Lf = "rbxassetid://108849773518292",
		Rt = "rbxassetid://91219555959413",
		Up = "rbxassetid://72229333426832",
	},
} :: { [string]: SkyPictures }

ZoneLookConfig.BlendSeconds = 4 -- how long the sky takes to change when you cross into another zone
ZoneLookConfig.EventBlendSeconds = 5 -- ... and when an event's look fades in or out
ZoneLookConfig.CheckInterval = 0.5 -- seconds between nearest-zone checks

ZoneLookConfig.Looks = {
	-- Frozen Shore: overcast. A closed cover of grey clouds, soft cool light and soft shadows.
	[1] = {
		Sky = "Overcast",
		ClockTime = 14.5,
		Brightness = 1.8,
		Exposure = -0.12,
		Ambient = Color3.fromRGB(118, 130, 150),
		OutdoorAmbient = Color3.fromRGB(140, 154, 178),
		ColorShiftTop = Color3.fromRGB(236, 242, 250),
		ColorShiftBottom = Color3.fromRGB(150, 180, 225),
		ShadowSoftness = 0.8,
		StarCount = 0,
		AtmosphereColor = Color3.fromRGB(196, 208, 222),
		AtmosphereDecay = Color3.fromRGB(176, 188, 204),
		AtmosphereDensity = 0.27,
		AtmosphereHaze = 1.2,
		AtmosphereGlare = 0,
		AtmosphereOffset = 0.1,
		CloudCover = 0, -- the sky picture has the clouds
		CloudDensity = 0.6,
		CloudColor = Color3.fromRGB(225, 230, 238),
		Tint = Color3.fromRGB(250, 252, 255),
		Saturation = 0.1,
		Contrast = 0.15,
		BloomIntensity = 0.35,
		BloomThreshold = 1.4,
		SunRaysIntensity = 0,
		DofFar = 0.08,
	},
	-- Frozen Forest: golden hour. Low amber sun, long soft shadows, peach haze, rosy clouds.
	[2] = {
		Sky = "Clear",
		ClockTime = 17.1,
		Brightness = 2.5,
		Exposure = 0,
		Ambient = Color3.fromRGB(132, 128, 142),
		OutdoorAmbient = Color3.fromRGB(156, 146, 150),
		ColorShiftTop = Color3.fromRGB(255, 200, 140),
		ColorShiftBottom = Color3.fromRGB(140, 165, 215),
		ShadowSoftness = 0.5,
		StarCount = 3000,
		AtmosphereColor = Color3.fromRGB(222, 206, 196),
		AtmosphereDecay = Color3.fromRGB(255, 178, 112),
		AtmosphereDensity = 0.33,
		AtmosphereHaze = 2.2,
		AtmosphereGlare = 0.6,
		AtmosphereOffset = 0.25,
		CloudCover = 0.5,
		CloudDensity = 0.55,
		CloudColor = Color3.fromRGB(255, 228, 200),
		Tint = Color3.fromRGB(255, 244, 230),
		Saturation = 0.1,
		Contrast = 0.12,
		BloomIntensity = 0.6,
		BloomThreshold = 1.2,
		SunRaysIntensity = 0.1,
		DofFar = 0.1,
	},
	-- Ice Lakes: high noon, glittering and cyan. Strong sparkle, turquoise bounce light from the ice.
	[3] = {
		Sky = "Clear",
		ClockTime = 12.2,
		Brightness = 2.8,
		Exposure = -0.3,
		Ambient = Color3.fromRGB(100, 140, 175),
		OutdoorAmbient = Color3.fromRGB(120, 165, 200),
		ColorShiftTop = Color3.fromRGB(232, 250, 255),
		ColorShiftBottom = Color3.fromRGB(95, 205, 255),
		ShadowSoftness = 0.3,
		StarCount = 3000,
		AtmosphereColor = Color3.fromRGB(165, 222, 248),
		AtmosphereDecay = Color3.fromRGB(80, 170, 220),
		AtmosphereDensity = 0.24,
		AtmosphereHaze = 0.9,
		AtmosphereGlare = 0.2,
		AtmosphereOffset = 0.2,
		CloudCover = 0.3,
		CloudDensity = 0.4,
		CloudColor = Color3.fromRGB(240, 252, 255),
		Tint = Color3.fromRGB(240, 252, 255),
		Saturation = 0.15,
		Contrast = 0.2,
		BloomIntensity = 0.45,
		BloomThreshold = 1.25,
		SunRaysIntensity = 0.04,
		DofFar = 0.1,
	},
	-- Glacier Fields: violet twilight. Blue shadows, rose and lilac sky, bright snow that seems to glow.
	[4] = {
		Sky = "Clear",
		ClockTime = 17.7,
		Brightness = 2.7,
		Exposure = 0,
		Ambient = Color3.fromRGB(145, 148, 188),
		OutdoorAmbient = Color3.fromRGB(172, 170, 208),
		ColorShiftTop = Color3.fromRGB(255, 190, 210),
		ColorShiftBottom = Color3.fromRGB(150, 155, 225),
		ShadowSoftness = 0.55,
		StarCount = 4500,
		AtmosphereColor = Color3.fromRGB(190, 188, 238),
		AtmosphereDecay = Color3.fromRGB(235, 150, 190),
		AtmosphereDensity = 0.32,
		AtmosphereHaze = 2.4,
		AtmosphereGlare = 0.3,
		AtmosphereOffset = 0.3,
		CloudCover = 0.6,
		CloudDensity = 0.6,
		CloudColor = Color3.fromRGB(255, 195, 225),
		Tint = Color3.fromRGB(252, 244, 255),
		Saturation = 0.1,
		Contrast = 0.14,
		BloomIntensity = 0.9,
		BloomThreshold = 1.0,
		SunRaysIntensity = 0.06,
		DofFar = 0.1,
	},
} :: { [number]: Look }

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
		Exposure = 0.35,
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
		BloomIntensity = 1.1,
		BloomThreshold = 0.85,
		SunRaysIntensity = 0,
		DofFar = 0.06,
	},
} :: { [string]: { [string]: any } }

-- A zone look with an event look laid over it.
function ZoneLookConfig.Resolve(zoneId: number, eventId: string?): Look
	local base = ZoneLookConfig.Looks[zoneId] or ZoneLookConfig.Looks[1]
	local overlay = if eventId then ZoneLookConfig.EventLooks[eventId] else nil
	if not overlay then
		return base
	end
	local merged: { [string]: any } = {}
	for key, value in base :: any do
		merged[key] = value
	end
	for key, value in overlay do
		merged[key] = value
	end
	return merged :: any
end

return ZoneLookConfig
