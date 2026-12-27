--!strict
-- The camera, aiming help and the tool in your hand. First person is the main view; Settings (or V) offers third person.

local ViewConfig = {}

ViewConfig.FieldOfView = 78
ViewConfig.ThirdMinZoom = 8 -- studs; also stops an accidental zoom into first person
ViewConfig.ThirdMaxZoom = 40
ViewConfig.RideMinZoom = 14 -- riding always uses third person, so you can see the vehicle

-- First person: physics runs on its own clock, so the character moves unevenly from frame to frame, most of all while
-- you run and jump. A correction from the server also moves it in one frame. The camera glides at the character's speed
-- and catches up softly instead.
ViewConfig.StepSmoothing = 7 -- higher catches up faster
ViewConfig.StepMax = 8 -- studs: a bigger step is a teleport, which the camera follows at once. While you jump, a server correction can
-- throw the character back 3 to 4 studs for a single frame, so this must stay well above that

-- Holding Melt on a phone: dragging that same thumb turns the camera.
ViewConfig.TouchLookSpeed = 0.35 -- degrees per pixel

ViewConfig.AimSmoothing = 22 -- higher follows the crosshair more tightly

-- The hand, in studs from the camera (X right, Y up, Z back), and its angles in degrees.
ViewConfig.RestOffset = Vector3.new(1.35, -1.4, -2.7)
ViewConfig.UseOffset = Vector3.new(0.95, -1.1, -3.5) -- the arm reaches forward
ViewConfig.CallOffset = Vector3.new(0.75, -0.75, -3.3) -- the open hand that a thrown weapon comes back to
ViewConfig.AxeOffset = Vector3.new(-0.2, -0.3, -0.75) -- the axe is held a little lower and further out
ViewConfig.AxeTurn = 34 -- degrees: shows the side of the blade
ViewConfig.HiddenOffset = Vector3.new(1.3, -3, -1.8) -- where a tool comes from when you swap
ViewConfig.StrokeSize = 0.075 -- studs: the small strokes the hand makes while melting
ViewConfig.StrokeSpeed = 7
ViewConfig.KickSize = 0.8 -- studs per second back on each hit of a flame
ViewConfig.BobSize = 0.07
ViewConfig.SwaySize = 0.045

-- The arm (HandRig). Where the hand sits on a tool, from its grip: a small thing is held from below.
ViewConfig.HandHold = {
	Lighter = CFrame.new(-0.02, -0.42, 0.04),
	FireworkLauncher = CFrame.new(0, 0.38, 0),
} :: { [string]: CFrame }
-- Big weapons are held lower and further out (studs), or you would only see their back.
ViewConfig.Hold = {
	Flamethrower = Vector3.new(0.05, -0.2, -0.3),
	FireworkLauncher = Vector3.new(0.45, -0.45, -1.1),
	PlasmaDrill = Vector3.new(0.05, -0.35, -0.5),
	StormCoil = Vector3.new(0.05, -0.25, -0.5),
	LavaCannon = Vector3.new(0.5, -0.55, -1.3),
	SunfallStaff = Vector3.new(0.1, -0.25, -0.5),
} :: { [string]: Vector3 }
ViewConfig.Shoulder = Vector3.new(1.75, -2.9, 0.9) -- studs from the camera: where the forearm comes from

-- How a tool feels in the hand. Stiff: how fast its springs pull it back (less = heavier). Damp: below 1 it swings past.
-- Loose: how strongly it lags and is pushed about. Step: speed of its bob while you walk. Raise: how fast it comes up and
-- reaches out. Stroke: size of the small strokes in use.
export type Handling = { Stiff: number, Damp: number, Loose: number, Sway: number, Step: number, Raise: number, Stroke: number }
ViewConfig.Handling = {
	Lighter = { Stiff = 420, Damp = 1, Loose = 0.25, Sway = 0.04, Step = 0.85, Raise = 13, Stroke = 0.45 },
	Blowtorch = { Stiff = 150, Damp = 0.55, Loose = 1, Sway = 1, Step = 1, Raise = 10, Stroke = 0.6 },
	EmberAxe = { Stiff = 78, Damp = 0.46, Loose = 1.45, Sway = 1.45, Step = 0.85, Raise = 7, Stroke = 0.3 },
	SolarLens = { Stiff = 170, Damp = 0.6, Loose = 0.8, Sway = 0.4, Step = 0.95, Raise = 9, Stroke = 0.5 },
	Flamethrower = { Stiff = 74, Damp = 0.52, Loose = 1.35, Sway = 1.4, Step = 0.84, Raise = 6.5, Stroke = 0.45 },
	FireworkLauncher = { Stiff = 68, Damp = 0.5, Loose = 1.4, Sway = 1.4, Step = 0.84, Raise = 6.5, Stroke = 0.2 },
	PlasmaDrill = { Stiff = 58, Damp = 0.48, Loose = 1.5, Sway = 1.5, Step = 0.8, Raise = 5.8, Stroke = 0.2 },
	StormCoil = { Stiff = 100, Damp = 0.55, Loose = 1.1, Sway = 1.15, Step = 0.92, Raise = 8, Stroke = 0.2 },
	LavaCannon = { Stiff = 52, Damp = 0.48, Loose = 1.6, Sway = 1.6, Step = 0.78, Raise = 5.2, Stroke = 0.15 },
	SunfallStaff = { Stiff = 82, Damp = 0.52, Loose = 1.2, Sway = 1.25, Step = 0.86, Raise = 7, Stroke = 0.2 },
	Other = { Stiff = 110, Damp = 0.55, Loose = 1.15, Sway = 1.15, Step = 0.95, Raise = 9, Stroke = 0.6 },
} :: { [string]: Handling }

-- How a shot pushes the hand: studs and radians per second.
ViewConfig.Recoil = {
	FireworkLauncher = { Push = Vector3.new(0, 3.2, 17), Turn = Vector3.new(9.5, 0, 0), Kick = 4.2, Settle = 0.16 },
	PlasmaDrill = { Push = Vector3.new(0, 1.8, 19), Turn = Vector3.new(6, 0, 3.2), Kick = 3.8, Settle = 0.13 },
	StormCoil = { Push = Vector3.new(0, 0.5, 3), Turn = Vector3.new(1.6, 0, 0) },
	LavaCannon = { Push = Vector3.new(0, 2.4, 17), Turn = Vector3.new(7, 0, 0), Kick = 4.8, Settle = 0.3 },
	SunfallStaff = { Push = Vector3.new(0, 3.4, -1), Turn = Vector3.new(2.4, 0, 0) }, -- raised to the sky
} :: { [string]: { Push: Vector3, Turn: Vector3, Kick: number?, Settle: number? } } -- Kick: degrees the view jumps up. Settle: seconds until its weight drops back into the hands
-- While it burns, the Flamethrower pushes back and trembles: studs.
ViewConfig.Heave = {
	Flamethrower = { Push = Vector3.new(0, 0.05, 0.32), Tremble = 0.075, Shake = 0.045 },
} :: { [string]: { Push: Vector3, Tremble: number, Shake: number } }

-- The left hand under a heavy weapon, from its grip. Move: where it goes after a shot, between From and To of the wait (0 to
-- 1): it fetches the next rocket, gives the bit a turn, or pulls the slide back.
export type OffHand = { Place: Vector3, Fingers: Vector3, Move: Vector3?, From: number?, To: number? }
ViewConfig.OffHand = {
	Flamethrower = { Place = Vector3.new(-0.08, 0.02, -1.5), Fingers = Vector3.new(0.75, 0.1, -0.7) },
	FireworkLauncher = { Place = Vector3.new(-0.12, 0.04, -1.15), Fingers = Vector3.new(0.75, 0.1, -0.7), Move = Vector3.new(-0.9, -2.2, 0.9), From = 0.18, To = 0.94 },
	PlasmaDrill = { Place = Vector3.new(-0.06, -0.1, -1.1), Fingers = Vector3.new(0.75, 0.1, -0.7), Move = Vector3.new(-0.35, 0.1, -0.35), From = 0.55, To = 0.95 },
	LavaCannon = { Place = Vector3.new(-0.12, -0.08, -1.15), Fingers = Vector3.new(0.75, 0.1, -0.7), Move = Vector3.new(-0.05, -0.05, 0.75), From = 0.35, To = 0.85 },
} :: { [string]: OffHand }

-- Fire that looks real (FireEffects). The pictures are free ones from the Creator Store (docs/CREDITS.md): white, so that they
-- take any colour.
ViewConfig.Fire = {
	Flame = "rbxassetid://15433989948",
	Puff = "rbxassetid://11841348746",
	Wisp = "rbxassetid://13486412595",
	Smoke = "rbxassetid://10034873151",
	Spark = "rbxasset://textures/particles/SquareParticle.png",
	PlasmaGlow = 0.4,
	Glow = 0.32, -- 1 = only light: it would turn white and blue in front of the ice
	Brightness = 1.15,
	-- The Flamethrower. Wide: studs across at Range. Rate: flames a second of each kind.
	Stream = { Speed = 52, Range = 18, Wide = 7.5, Spread = 5, Rate = 46 },
}

-- The Lava Cannon's fluid (LavaEffects). Its way and width are in ToolConfig.Flow.
ViewConfig.Lava = {
	Blobs = 15, -- that a gush is made of
	Seconds = 0.42, -- it pours out of the barrel
	Wobble = 0.35, -- how far they stray, as a share of its width
	Gobs = 16, -- strings of it that fly off where it hits
	GobGlow = 1.3,
	Fall = 70, -- studs per second squared
	RunDown = 9, -- studs per second a gob starts to run down the ice
	Stay = 2.4, -- seconds until it is gone
	Most = 150, -- pieces at once
}

-- The Star Heart in the hand (OrbHand); its moves are in Config/OrbMoves.
ViewConfig.Orb = {
	Size = 0.66, -- studs across, without its tendrils
	Float = 1.02, -- studs from the middle of the hand to the middle of the orb: it hovers
	Bob = 0.05, -- studs it floats up and down
	FullTurn = 2.2, -- radians a second of aiming round that lean the arm as far as it goes
	KickPush = Vector3.new(0.3, 0.6, 3.5), -- what a burst right in front of you does to the arm, on top of the move
	KickTurn = Vector3.new(1.6, -0.6, -0.8),
}
-- While you steer it, your view stays near where you threw it: the crosshair moves over the picture instead.
ViewConfig.Steering = {
	Share = 0.16, -- of your turning that still turns the view
	MostYaw = 30, -- degrees the crosshair may leave the middle; beyond that the view follows
	MostPitch = 19,
	Return = 7, -- how fast the crosshair comes back to the middle afterwards
}

-- Swings of an axe; they take turns. Turns in degrees around X (back is plus) and Z (to the left is plus), moves in studs.
-- Lead: where the edge points at the hit. Recover: seconds back to rest.
export type Swing = { Lift: Vector3, LiftMove: Vector3, Strike: Vector3, StrikeMove: Vector3, Lead: number, Recover: number }
ViewConfig.Swings = {
	-- Straight down.
	{ Lift = Vector3.new(60, 0, -10), LiftMove = Vector3.new(0.05, 0.6, 0.55), Strike = Vector3.new(-84, 0, 8), StrikeMove = Vector3.new(-0.45, 0.1, -1.05), Lead = -8, Recover = 0.42 },
	-- From the right shoulder down to the left.
	{ Lift = Vector3.new(46, 0, -44), LiftMove = Vector3.new(0.35, 0.5, 0.5), Strike = Vector3.new(-76, 0, 40), StrikeMove = Vector3.new(-0.95, 0, -0.95), Lead = 24, Recover = 0.46 },
	-- Backhand, from the left down to the right.
	{ Lift = Vector3.new(40, 0, 42), LiftMove = Vector3.new(-0.85, 0.5, 0.35), Strike = Vector3.new(-74, 0, -30), StrikeMove = Vector3.new(0.05, 0, -1), Lead = -34, Recover = 0.46 },
	-- A short chop from high up.
	{ Lift = Vector3.new(38, 0, -24), LiftMove = Vector3.new(-0.1, 0.85, 0.3), Strike = Vector3.new(-90, 0, 20), StrikeMove = Vector3.new(-0.6, 0.25, -1.15), Lead = 8, Recover = 0.4 },
} :: { Swing }
ViewConfig.SwingHold = 0.1 -- seconds the blade is stuck
ViewConfig.ThrowSwing = { Lift = Vector3.new(74, 0, -20), LiftMove = Vector3.new(0.35, 0.6, 0.8), Strike = Vector3.new(-62, 0, 12), StrikeMove = Vector3.new(-0.5, 0.35, -1.5), Lead = 0, Recover = 0.4 } :: Swing
ViewConfig.ThrowWindup = 0.3 -- seconds of the whole movement; the axe leaves the hand at ThrowRelease of it
ViewConfig.ThrowRelease = 0.86
-- How a caught weapon pulls the arm along: studs and radians per second.
ViewConfig.Catches = {
	{ Push = Vector3.new(0.6, -1.4, 5.5), Turn = Vector3.new(4.6, 1.2, -1.5) },
	{ Push = Vector3.new(2.2, 0.4, 4.4), Turn = Vector3.new(3, -3.2, -3.4) },
	{ Push = Vector3.new(-0.8, 1.8, 4.6), Turn = Vector3.new(5.6, 0.6, 2.2) },
}

-- Small movements at rest, every 6 to 13 seconds. Turn in degrees, Waves: how often it goes to and fro (0 = once there and back).
export type Fidget = { Seconds: number, Turn: Vector3, Move: Vector3, Waves: number }
ViewConfig.Fidgets = {
	Lighter = {
		{ Seconds = 1.5, Turn = Vector3.new(3, 16, 4), Move = Vector3.new(-0.05, 0.05, 0.04), Waves = 0 }, -- looks at its side
		{ Seconds = 1.1, Turn = Vector3.new(0, 0, 7), Move = Vector3.new(0.02, 0.02, 0), Waves = 1 },
	},
	Blowtorch = {
		{ Seconds = 1.2, Turn = Vector3.new(4, 4, 14), Move = Vector3.new(0, 0.06, 0), Waves = 3 }, -- shakes the bottle
		{ Seconds = 1.7, Turn = Vector3.new(16, 26, 4), Move = Vector3.new(-0.1, 0.15, 0.15), Waves = 0 },
	},
	EmberAxe = {
		{ Seconds = 1.9, Turn = Vector3.new(26, 0, -10), Move = Vector3.new(0.12, 0.1, 0.35), Waves = 0 }, -- leans it back on the shoulder
		{ Seconds = 1.4, Turn = Vector3.new(-9, 0, 0), Move = Vector3.new(0, 0.2, 0), Waves = 1 }, -- weighs it
		{ Seconds = 1.8, Turn = Vector3.new(0, 46, 6), Move = Vector3.new(-0.1, 0.05, 0.1), Waves = 0 }, -- turns the blade
	},
	Flamethrower = {
		{ Seconds = 1.3, Turn = Vector3.new(3, 3, 9), Move = Vector3.new(0, 0.05, 0), Waves = 2 },
		{ Seconds = 1.8, Turn = Vector3.new(12, 18, 6), Move = Vector3.new(-0.08, 0.1, 0.12), Waves = 0 },
	},
	FireworkLauncher = {
		{ Seconds = 1.7, Turn = Vector3.new(16, 18, 6), Move = Vector3.new(-0.08, 0.12, 0.2), Waves = 0 },
		{ Seconds = 1.3, Turn = Vector3.new(-7, 0, 0), Move = Vector3.new(0, 0.12, 0), Waves = 1 },
	},
	PlasmaDrill = {
		{ Seconds = 1.8, Turn = Vector3.new(10, 20, 10), Move = Vector3.new(-0.1, 0.1, 0.12), Waves = 0 },
		{ Seconds = 1.3, Turn = Vector3.new(-6, 0, 3), Move = Vector3.new(0, 0.12, 0), Waves = 1 },
	},
	StormCoil = {
		{ Seconds = 1.6, Turn = Vector3.new(8, 24, 6), Move = Vector3.new(-0.08, 0.1, 0.1), Waves = 0 },
		{ Seconds = 1.1, Turn = Vector3.new(0, 0, 6), Move = Vector3.new(0, 0.05, 0), Waves = 2 },
	},
	LavaCannon = {
		{ Seconds = 2, Turn = Vector3.new(-9, 0, 3), Move = Vector3.new(0, 0.2, 0.05), Waves = 1 }, -- weighs it
		{ Seconds = 2.2, Turn = Vector3.new(12, 14, 8), Move = Vector3.new(-0.05, 0.15, 0.2), Waves = 0 },
	},
	SunfallStaff = {
		{ Seconds = 2, Turn = Vector3.new(10, 14, -8), Move = Vector3.new(0.05, 0.14, 0.2), Waves = 0 },
		{ Seconds = 1.5, Turn = Vector3.new(-5, 0, 0), Move = Vector3.new(0, 0.16, 0), Waves = 1 },
	},
} :: { [string]: { Fidget } }

-- Other players' arms and flames are only animated this close to you.
ViewConfig.PoseRange = 120 -- studs
ViewConfig.PoseHold = 0.6 -- seconds an arm stays out after the last hit seen
ViewConfig.ShowMeltEvery = 0.18 -- seconds between the updates the server sends about one player's melting

return ViewConfig
