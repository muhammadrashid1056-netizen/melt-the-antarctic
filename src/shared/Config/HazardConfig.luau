--!strict
-- Zone hazards (design doc): Zone 2 falling icicles, Zone 3 thin ice, Zone 5 crevasses. They are setbacks, not
-- danger: a hit slows you down for a few seconds ("Chilled"), nothing is lost and nobody dies. Start values.

export type Patch = {
	Kind: string, -- "ThinIce" or "Crevasse"
	Count: number, -- how many patches around the zone's field
	Radius: number, -- studs
	DwellSeconds: number, -- standing on it this long triggers it
	ChillSeconds: number,
	ChillSpeed: number, -- speed multiplier while chilled (0.3 = 30% speed)
	Message: string,
}

export type Icicles = {
	Interval: number, -- seconds between icicles per player in the zone
	NearRange: number, -- studs: an icicle is aimed within this distance of the player
	WarnSeconds: number, -- warning ring time before it falls
	Radius: number, -- studs hit by the icicle
	ChillSeconds: number,
	ChillSpeed: number,
	Message: string,
}

local HazardConfig = {}

HazardConfig.Tick = 0.2 -- seconds between server checks
HazardConfig.FieldMargin = 12 -- studs around a zone's field where its hazards act (and where patches sit)

HazardConfig.IciclesByZone = {
	[2] = {
		Interval = 7,
		NearRange = 14,
		WarnSeconds = 1.6,
		Radius = 4.5,
		ChillSeconds = 3,
		ChillSpeed = 0.35,
		Message = "An icicle hit you! You're chilled for a moment.",
	},
} :: { [number]: Icicles }

HazardConfig.PatchesByZone = {
	[3] = {
		Kind = "ThinIce",
		Count = 6,
		Radius = 7,
		DwellSeconds = 0.5,
		ChillSeconds = 4,
		ChillSpeed = 0.3,
		Message = "Thin ice! You broke through and need a moment to climb out.",
	},
	[5] = {
		Kind = "Crevasse",
		Count = 6,
		Radius = 6,
		DwellSeconds = 0.3,
		ChillSeconds = 6,
		ChillSpeed = 0.25,
		Message = "You slipped into a crevasse! Climbing out takes a while.",
	},
} :: { [number]: Patch }

return HazardConfig
