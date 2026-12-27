--!strict
-- The Sunfall Staff: you stomp it on the ground, the view rises over the zone, you move the circle and call the star down. Its
-- power, cooldown and fall are in ToolConfig, its radius in MeltConfig.Brushes, its colours in WeaponLookConfig.
-- Server: SunfallService. Client: SunfallController (camera and aiming) and SunfallEffects.

local SunfallConfig = {}

SunfallConfig.Id = "SunfallStaff"

-- Seconds. Hit: from the press until the staff strikes the ground; the arm movements of WeaponMoves have to match. Rise: from
-- then until the camera leaves. Look: degrees the view is turned to while you stomp. GroundReach: studs under you.
SunfallConfig.Stomp = { Hit = 0.62, Rise = 0.46, Look = -27, GroundReach = 7, AskSeconds = 1 }

-- Seconds: the camera's way up, how long you may aim (then it falls where the circle is), how long the camera stays after the
-- landing, and its way back. Pitch: degrees down. Far: studs from the ground. Lens: field of view. Speed: studs per second with keys
-- or a stick. Fit: the circle takes at most this share of the screen's height. Sense: how far the land moves with a mouse or a finger (1: it sticks to it). Sway: how softly it glides.
-- StartAway: studs, if you aim at nothing.
SunfallConfig.Sky = {
	RiseSeconds = 1.45, -- starts and ends softly
	Even = 0.6, -- how far the height grows by shares instead of studs, for an even zoom
	PullBack = 9, -- studs it swings back on the way, so that you see yourself
	Stretch = 7, -- degrees the lens opens on the way
	AimSeconds = 15,
	Follow = 0.52, -- how far the view tilts up to the falling star, and comes down with it
	FollowLens = 14, -- degrees wider meanwhile, so that the circle stays in sight
	StaySeconds = 1.25,
	BackSeconds = 0.85,
	Pitch = 74,
	Far = 172,
	LeastFar = 40,
	Lens = 60,
	Fit = 0.86,
	Speed = 110,
	Sense = 1,
	Sway = 11,
	StartAway = 60,
	Strikeable = 0.8, -- share of the way up from which on you may strike
}

-- Where the star may fall, by zone: corners on the map (X, Z). Top: from how high the ground is looked for. Roof: the camera
-- stays below this (a cave), and between EyeLow and EyeHigh, or it would look through the walls from outside.
export type Area = { Low: Vector2, High: Vector2, Ground: number, Top: number, Roof: number?, EyeLow: Vector2?, EyeHigh: Vector2? }
SunfallConfig.Areas = {
	[1] = { Low = Vector2.new(-110, 0), High = Vector2.new(110, 215), Ground = 2, Top = 200 },
	[2] = { Low = Vector2.new(-150, 235), High = Vector2.new(300, 500), Ground = 2, Top = 420 },
	[3] = { Low = Vector2.new(-100, 525), High = Vector2.new(360, 845), Ground = 0, Top = 300 },
	[4] = { Low = Vector2.new(-105, 975), High = Vector2.new(120, 1185), Ground = -110, Top = -88, Roof = -30, EyeLow = Vector2.new(-76, 1006), EyeHigh = Vector2.new(80, 1140) },
	[5] = { Low = Vector2.new(-215, 1240), High = Vector2.new(215, 1805), Ground = 62, Top = 560 },
} :: { [number]: Area }
local CAVE, CAVE_BELOW, CAVE_FROM = 4, -72, 940

local function clampTo(area: Area, place: Vector3): Vector3
	return Vector3.new(math.clamp(place.X, area.Low.X, area.High.X), place.Y, math.clamp(place.Z, area.Low.Y, area.High.Y))
end
SunfallConfig.Clamp = clampTo

-- The area you are in, or the nearest one.
function SunfallConfig.GetArea(place: Vector3): Area
	if place.Y < CAVE_BELOW and place.Z > CAVE_FROM then
		return SunfallConfig.Areas[CAVE]
	end
	local best, least = SunfallConfig.Areas[1], math.huge
	for id, area in SunfallConfig.Areas do
		local far = (clampTo(area, place) - place).Magnitude
		if id ~= CAVE and far < least then
			best, least = area, far
		end
	end
	return best
end

-- Looks (SunfallEffects). Studs, seconds.
SunfallConfig.Circle = { Rods = 60, Marks = 24, Width = 0.75, Lift = 0.8, Turn = 0.35 }
SunfallConfig.Star = {
	Side = 38, -- degrees it comes from the side, so that you see it past the ice in front of you
	Slant = 0.62, -- how far beyond the spot it comes from, for each stud of height
	Tail = { 11, 13, 15, 18 }, -- strands behind it, per form
	Pull = 2.3, -- higher: it hangs longer and drops faster
	-- A dark, sharp star with two burning ones inside it that turn the other way. Studs across, for each stud of ToolConfig's Size.
	Shell = 1.95,
	Gold = 1.45, -- from the second form on
	Pale = 1.18,
	Dark = Color3.fromRGB(44, 55, 98),
	Needles = { 4, 4, 8, 8 }, -- long thin rays, turned to you
	Rings = { 1, 1, 1, 2 },
	Shards = { 0, 5, 8, 12 }, -- pieces that circle round it
}
-- Party stars: a star that is called down near one that still falls flies into it, and they land as one. Reach: share of the
-- first one's radius. Least: seconds the first one must still have to fall. Radius: how much wider for each star that joined,
-- up to RadiusMost. Power: what everyone's damage is multiplied with.
SunfallConfig.Party = { Reach = 0.75, Least = 0.9, Radius = 0.2, RadiusMost = 1.4, Power = 1.25, Swell = 0.3 }

function SunfallConfig.IsNear(first: Vector3, radius: number, place: Vector3): boolean
	return ((place - first) * Vector3.new(1, 0, 1)).Magnitude <= radius * SunfallConfig.Party.Reach
end
-- The stomp: a star drawn on the ground round the staff, spikes of ground that shoot up in rings, and what flies past as you rise.
SunfallConfig.Seal = { Radius = 7.5, Draw = 0.16, Seconds = 2.3, Width = 0.09, Far = 0.0035 } -- Far: least width for each stud from the camera
SunfallConfig.Spikes = { { Count = 7, Out = 2.6, High = 1.5 }, { Count = 11, Out = 5, High = 2.3 }, { Count = 15, Out = 8, High = 1.4 } }
SunfallConfig.Launch = { Strands = 6, High = 130, Out = 7, Lines = 34 }
SunfallConfig.Gather = 40 -- strokes that run in under the falling star
SunfallConfig.Burst = {
	Rays = { 46, 54, 62, 72 }, -- strokes that race out over the ground
	Pillar = { 9, 11, 13, 16 }, -- strands that wind up out of the hole
	PillarHigh = { 44, 52, 60, 76 },
	Cracks = 11,
	CrackSeconds = 2.6,
}
SunfallConfig.Dusk = Color3.fromRGB(50, 60, 84) -- the dark strands
SunfallConfig.Calm = 0.6 -- how far every colour goes towards its pale core: glowing amber turns a loud orange
SunfallConfig.Finest = 0.014 -- a stroke is at most so wide for each stud from the camera: thin close up too
SunfallConfig.Most = 640 -- strokes at once
SunfallConfig.MostLow = 110

return SunfallConfig
