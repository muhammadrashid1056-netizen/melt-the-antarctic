--!strict
-- The sky and lighting mood of each zone. AtmosphereController (client) blends to the look of the zone the
-- player is nearest to. Start values: tune by eye.

export type Look = {
	ClockTime: number, -- hours: sun and sky colour
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	AtmosphereColor: Color3, -- the haze colour near the camera
	AtmosphereDecay: Color3, -- the haze colour towards the horizon
	AtmosphereDensity: number,
	AtmosphereHaze: number,
	AtmosphereGlare: number,
	BloomIntensity: number,
}

local ZoneLookConfig = {}

ZoneLookConfig.BlendSeconds = 4 -- how long the sky takes to change when you cross into another zone
ZoneLookConfig.CheckInterval = 0.5 -- seconds between nearest-zone checks

ZoneLookConfig.Looks = {
	-- Frozen Shore: bright, clear morning
	[1] = {
		ClockTime = 13.5,
		Brightness = 3,
		Ambient = Color3.fromRGB(105, 125, 150),
		OutdoorAmbient = Color3.fromRGB(125, 150, 180),
		AtmosphereColor = Color3.fromRGB(205, 228, 248),
		AtmosphereDecay = Color3.fromRGB(110, 150, 195),
		AtmosphereDensity = 0.26,
		AtmosphereHaze = 0.8,
		AtmosphereGlare = 0.25,
		BloomIntensity = 0.5,
	},
	-- Frozen Forest: low golden afternoon light through the pines
	[2] = {
		ClockTime = 16.3,
		Brightness = 2.6,
		Ambient = Color3.fromRGB(115, 120, 140),
		OutdoorAmbient = Color3.fromRGB(140, 140, 160),
		AtmosphereColor = Color3.fromRGB(232, 216, 200),
		AtmosphereDecay = Color3.fromRGB(190, 125, 100),
		AtmosphereDensity = 0.34,
		AtmosphereHaze = 1.2,
		AtmosphereGlare = 0.5,
		BloomIntensity = 0.7,
	},
	-- Ice Lakes: high noon, glittering and cyan
	[3] = {
		ClockTime = 12,
		Brightness = 3.3,
		Ambient = Color3.fromRGB(100, 135, 170),
		OutdoorAmbient = Color3.fromRGB(120, 160, 195),
		AtmosphereColor = Color3.fromRGB(175, 225, 248),
		AtmosphereDecay = Color3.fromRGB(70, 150, 205),
		AtmosphereDensity = 0.24,
		AtmosphereHaze = 0.5,
		AtmosphereGlare = 0.15,
		BloomIntensity = 0.9,
	},
	-- Glacier Fields: cold blue early twilight
	[4] = {
		ClockTime = 17,
		Brightness = 2.8,
		Ambient = Color3.fromRGB(125, 145, 195),
		OutdoorAmbient = Color3.fromRGB(145, 165, 210),
		AtmosphereColor = Color3.fromRGB(175, 195, 238),
		AtmosphereDecay = Color3.fromRGB(115, 100, 175),
		AtmosphereDensity = 0.33,
		AtmosphereHaze = 1.8,
		AtmosphereGlare = 0.1,
		BloomIntensity = 1,
	},
} :: { [number]: Look }

return ZoneLookConfig
