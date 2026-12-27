--!strict
-- How phones and controllers shake in your hand (HapticController). Keys: { milliseconds, strength 0 to 1 }, and it glides from one
-- to the next.

local HapticConfig = {}

-- One shake when a weapon is used.
HapticConfig.Shots = {
	EmberAxe = { { 0, 0.75 }, { 60, 0.6 }, { 150, 0 } }, -- one dull knock
	SolarLens = { { 0, 0.1 }, { 120, 0.35 }, { 180, 0 } }, -- a flick
	FireworkLauncher = { { 0, 1 }, { 70, 0.7 }, { 130, 0.25 }, { 420, 0.12 }, { 600, 0 } }, -- a thump, and it hisses away
	PlasmaDrill = { { 0, 1 }, { 110, 1 }, { 160, 0.3 }, { 220, 0.7 }, { 280, 0.2 }, { 340, 0.45 }, { 450, 0 } }, -- a kick that shudders on
	StormCoil = { { 0, 0.3 }, { 25, 0 }, { 60, 0.25 }, { 85, 0 }, { 120, 0.15 }, { 150, 0 } }, -- the Storm Ring crackles softly, for it does so often
	LavaCannon = { { 0, 0.35 }, { 90, 1 }, { 240, 0.8 }, { 520, 0 } }, -- a slow, heavy heave
	SunfallStaff = { { 0, 0.15 }, { 580, 0.25 }, { 620, 1 }, { 740, 0.55 }, { 980, 0 } }, -- raised, and it strikes the ground
	Ready = { { 0, 0.6 }, { 40, 0 }, { 90, 0.6 }, { 140, 0 } }, -- fully charged: two taps
	Load = { { 0, 0.45 }, { 55, 0 } }, -- a rocket or a bottle clicks in
} :: { [string]: { { number } } }

-- Goes on for as long as the weapon does. From, To: how strong, by its heat or charge. Beat: milliseconds of one shiver.
HapticConfig.Loops = {
	Lighter = { From = 0.05, To = 0.05, Beat = 160 },
	Blowtorch = { From = 0.12, To = 0.12, Beat = 90 },
	Flamethrower = { From = 0.22, To = 0.45, Beat = 120 },
	PlasmaDrill = { From = 0.08, To = 0.5, Beat = 60 },
} :: { [string]: { From: number, To: number, Beat: number } }
HapticConfig.LoopSteps = 5 -- how finely the strength of a loop follows

-- Your own blasts: strength for each stud that they shake the view.
HapticConfig.Blast = 1.7

return HapticConfig
