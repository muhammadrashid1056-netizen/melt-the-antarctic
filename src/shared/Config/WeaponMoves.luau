--!strict
-- WeaponMoves: how the arms move with each weapon in first person: thrown back by a shot, when a stream of fire starts and
-- stops, when the next shot is loaded, when a weapon is drawn, and tricks at rest. ViewmodelController plays them on top of its
-- springs; never the same one twice in a row. The orb has its own (OrbMoves), and so have the axe's swings (ViewConfig.Swings).

local WeaponMoves = {}

-- Where things are at a moment, and it glides from one to the next. What is left out is at rest. In studs and degrees.
-- Move, Turn: the hand and the weapon, seen from the camera (X right, Y up, Z back; Turn X: the muzzle goes up, Z: rolls to the left).
-- Left: the left hand on the weapon, away from its place. Elbow: how both elbows fly out. Lift, Roll: the weapon alone, out of
-- the hand, seen from the hand. Snap: it gets there with a jerk.
export type Key = { At: number, Move: Vector3?, Turn: Vector3?, Left: Vector3?, Elbow: Vector3?, Lift: Vector3?, Roll: Vector3?, Snap: boolean? }
-- From, Upto: only with these looks of the weapon (1 to 4).
-- Carry: from when to when (seconds) the left hand carries what is put into the weapon (its parts with the attribute Carry).
-- Sounds: when which one plays (SoundConfig.Sfx).
export type Clip = { Keys: { Key }, From: number?, Upto: number?, Carry: { { number } }?, Sounds: { { At: number, Name: string } }? }
export type Moves = { Reload: { Clip }?, Fire: { Clip }?, Start: { Clip }?, Stop: { Clip }?, Ready: { Clip }?, Hot: { Clip }?, Grow: { Clip }?, Draw: { Clip }?, Idle: { Clip }? }

local v = Vector3.new

-- Reloading by hand (Moves.Reload). After: seconds after the shot that it starts. Seat: where the left hand is, from the grip, when what
-- it carries sits in its place. The clips push it in as the wait of the weapon ends (ToolController calls SetLoaded then).
WeaponMoves.Reloads = {
	FireworkLauncher = { After = 0.9, Seat = v(-0.12, 0.46, -2.65) },
	PlasmaDrill = { After = 0.6, Seat = v(0.1, 1, -1.08) },
} :: { [string]: { After: number, Seat: Vector3 } }

-- Once round in the hand: thrown up `high` studs and turned by `turn` degrees on the way.
local function toss(seconds: number, high: number, turn: Vector3, from: number?, upto: number?): Clip
	return {
		From = from,
		Upto = upto,
		Keys = {
			{ At = seconds * 0.16, Move = v(0, -0.18, 0), Turn = v(-6, 0, 0) },
			{ At = seconds * 0.5, Move = v(0, 0.12, 0), Turn = v(5, 0, 0), Lift = v(0, high, 0), Roll = turn * 0.5 },
			{ At = seconds * 0.84, Move = v(0, -0.2, 0), Turn = v(-7, 0, 0), Roll = turn },
			{ At = seconds, Roll = turn },
		},
	}
end

WeaponMoves.Moves = {
	Lighter = {
		Start = {
			{ Keys = { { At = 0.07, Move = v(0, -0.1, 0.12), Turn = v(9, 0, -8), Snap = true }, { At = 0.26 } } },
			{ Keys = { { At = 0.08, Move = v(0.06, 0.08, 0), Turn = v(-8, 10, 10), Snap = true }, { At = 0.3 } } },
		},
		Stop = { { Keys = { { At = 0.09, Move = v(0, 0.1, 0.05), Turn = v(12, 0, 5), Snap = true }, { At = 0.32 } } } },
		Draw = {
			{ Keys = { { At = 0.1, Turn = v(0, 0, -20), Roll = v(0, 0, -120) }, { At = 0.42, Roll = v(0, 0, -360) } } },
			toss(0.55, 0.7, v(360, 0, 0), 3),
		},
		Idle = {
			toss(0.8, 0.95, v(360, 0, 0)),
			{ From = 2, Keys = { { At = 0.25, Move = v(-0.12, 0.12, 0), Turn = v(0, 14, 12) }, { At = 0.8, Move = v(-0.12, 0.12, 0), Turn = v(0, 14, 12), Roll = v(0, 360, 0) }, { At = 1.1, Roll = v(0, 360, 0) } } },
			toss(1.05, 1.35, v(720, 0, 0), 3),
			toss(1.15, 1.5, v(0, 0, 1080), 4),
		},
	},
	Blowtorch = {
		Start = {
			{ Keys = { { At = 0.06, Move = v(0, 0.12, 0.42), Turn = v(9, 0, 5), Snap = true }, { At = 0.18, Move = v(0, -0.05, -0.12), Turn = v(-4, 0, -3) }, { At = 0.36 } } },
			{ Keys = { { At = 0.06, Move = v(0.12, 0.05, 0.36), Turn = v(5, -9, -10), Snap = true }, { At = 0.34 } } },
			{ From = 3, Keys = { { At = 0.06, Move = v(0, 0.22, 0.6), Turn = v(17, 0, 7), Snap = true }, { At = 0.22, Move = v(0, -0.08, -0.15), Turn = v(-6, 0, -3) }, { At = 0.45 } } },
		},
		Stop = {
			{ Keys = { { At = 0.12, Move = v(0, 0.12, 0.1), Turn = v(15, 0, 0) }, { At = 0.4 } } },
			{ From = 2, Keys = { { At = 0.1, Move = v(0, 0.2, 0.1), Turn = v(24, 0, 0) }, { At = 0.5, Move = v(0, 0.1, 0), Roll = v(360, 0, 0) }, { At = 0.62, Roll = v(360, 0, 0) } } },
		},
		Draw = { { Keys = { { At = 0.1, Roll = v(-90, 0, 0) }, { At = 0.5, Roll = v(-360, 0, 0) } } }, { Keys = { { At = 0.12, Move = v(0, 0.3, 0), Turn = v(18, 0, -16) }, { At = 0.45 } } } },
		Idle = {
			{ Keys = { { At = 0.2, Move = v(0, 0.12, 0), Turn = v(10, 0, 0) }, { At = 0.7, Move = v(0, 0.12, 0), Turn = v(6, 0, 0), Roll = v(360, 0, 0) }, { At = 0.95, Roll = v(360, 0, 0) } } }, -- once round the finger
			{ Keys = { { At = 0.2, Move = v(-0.1, 0.2, 0), Turn = v(8, 0, 22) }, { At = 0.34, Move = v(-0.1, 0.05, 0), Turn = v(2, 0, 28) }, { At = 0.48, Move = v(-0.1, 0.24, 0), Turn = v(8, 0, 20) }, { At = 0.62, Move = v(-0.1, 0.05, 0), Turn = v(2, 0, 28) }, { At = 1 } } }, -- shakes the bottle
			toss(0.95, 1.1, v(-360, 0, 0), 2),
			{ From = 4, Keys = { { At = 0.2, Move = v(0, 0.15, 0) }, { At = 1, Move = v(0, 0.15, 0), Roll = v(1080, 0, 0) }, { At = 1.25, Roll = v(1080, 0, 0) } } },
		},
	},
	EmberAxe = {
		Draw = { { Keys = { { At = 0.12, Move = v(0, 0.4, 0.2), Turn = v(20, 0, 0) }, { At = 0.55, Roll = v(-360, 0, 0) } } }, { Keys = { { At = 0.15, Move = v(0.2, 0.3, 0), Turn = v(0, 0, -30) }, { At = 0.6 } } } },
		Idle = {
			toss(1, 1.2, v(-360, 0, 0)),
			{ Keys = { { At = 0.2, Move = v(0, 0.15, 0) }, { At = 0.9, Move = v(0, 0.15, 0), Roll = v(0, 360, 0) }, { At = 1.15, Roll = v(0, 360, 0) } } }, -- spins the shaft in the palm
			{ From = 3, Keys = { { At = 0.2, Move = v(-0.2, 0.25, 0), Turn = v(0, 0, 14) }, { At = 1, Move = v(-0.2, 0.25, 0), Turn = v(0, 0, 14), Roll = v(-720, 0, 0) }, { At = 1.3, Roll = v(-720, 0, 0) } } },
			toss(1.25, 1.9, v(-720, 0, 0), 4),
		},
	},
	Flamethrower = {
		-- It rears up in the arms and is forced down again.
		Start = {
			{ Keys = { { At = 0.07, Move = v(0, 0.28, 0.75), Turn = v(16, 0, 4), Left = v(-0.05, 0.05, 0.3), Elbow = v(0.8, 0.8, 0), Snap = true }, { At = 0.3, Move = v(0, -0.1, -0.1), Turn = v(-5, 0, -2) }, { At = 0.55 } } },
			{ Keys = { { At = 0.07, Move = v(0.22, 0.15, 0.7), Turn = v(9, -11, -9), Elbow = v(1.1, 0.4, 0), Snap = true }, { At = 0.34, Move = v(-0.08, -0.06, 0), Turn = v(-3, 5, 4) }, { At = 0.6 } } },
			{ From = 3, Keys = { { At = 0.08, Move = v(0, 0.4, 1.05), Turn = v(24, 5, 8), Left = v(-0.5, 0.5, 0.4), Elbow = v(1.3, 1, 0), Snap = true }, { At = 0.24, Move = v(0, 0.2, 0.5), Turn = v(10, 0, 3), Left = v(-0.15, 0.15, 0.1) }, { At = 0.46, Move = v(0, -0.12, -0.1), Turn = v(-6, 0, -2) }, { At = 0.72 } } },
		},
		Stop = {
			{ Keys = { { At = 0.14, Move = v(0, -0.12, -0.35), Turn = v(-8, 0, 0) }, { At = 0.4, Move = v(0, 0.12, 0.1), Turn = v(7, 0, 3) }, { At = 0.75 } } },
			{ Keys = { { At = 0.16, Move = v(0, 0.2, 0.15), Turn = v(20, 0, 5) }, { At = 0.5, Move = v(0, 0.14, 0.1), Turn = v(15, 0, 4) }, { At = 0.9 } } }, -- lets the muzzle smoke
		},
		Hot = {
			{ Keys = { { At = 0.08, Move = v(0.1, 0.3, 0.8), Turn = v(16, 0, -14), Left = v(-0.7, 0.7, 0.4), Snap = true }, { At = 0.3, Move = v(0, 0.1, 0.2), Turn = v(6, 0, -6), Left = v(-0.6, 0.5, 0.3) }, { At = 0.42, Left = v(-0.75, 0.75, 0.3) }, { At = 0.54, Left = v(-0.6, 0.5, 0.3) }, { At = 0.66, Left = v(-0.75, 0.75, 0.3) }, { At = 1.1 } } }, -- burnt fingers
		},
		Draw = { { Keys = { { At = 0.2, Move = v(0, 0.3, 0.1), Turn = v(16, 0, -10) }, { At = 0.45, Move = v(0, -0.12, 0), Turn = v(-6, 0, 3) }, { At = 0.7 } } } },
		Idle = {
			{ Keys = { { At = 0.3, Turn = v(4, 0, 14), Left = v(-0.55, -0.1, 0.45) }, { At = 0.4, Turn = v(4, 0, 12), Left = v(-0.1, -0.2, 0.45), Snap = true }, { At = 0.55, Turn = v(4, 0, 14), Left = v(-0.55, -0.1, 0.45) }, { At = 0.65, Turn = v(4, 0, 12), Left = v(-0.1, -0.2, 0.45), Snap = true }, { At = 1.15 } } }, -- knocks on the tank
			{ Keys = { { At = 0.5, Move = v(-0.1, 0.25, 0.15), Turn = v(14, 26, 10) }, { At = 1.3, Move = v(-0.1, 0.25, 0.15), Turn = v(12, 22, 8) }, { At = 1.8 } } },
			{ From = 4, Keys = { { At = 0.3, Move = v(0, 0.3, 0.2), Turn = v(26, 0, 0) }, { At = 0.45, Move = v(0, 0.35, 0.4), Turn = v(34, 0, 5), Snap = true }, { At = 0.6, Move = v(0, 0.3, 0.2), Turn = v(26, 0, -5) }, { At = 0.75, Move = v(0, 0.35, 0.4), Turn = v(34, 0, 5), Snap = true }, { At = 1.3 } } }, -- the dragon roars
		},
	},
	FireworkLauncher = {
		-- The left hand fetches the next rocket, holds it in front of the tube and shoves it in.
		Reload = {
			{
				Carry = { { 0.44, 1.35 } },
				Sounds = { { At = 0.46, Name = "RocketGrab" }, { At = 1.27, Name = "RocketLoad" } },
				Keys = {
					{ At = 0.3, Move = v(-0.1, 0.12, 0.7), Turn = v(12, 6, -8), Left = v(-1.1, -2.6, 0.5) },
					{ At = 0.5, Move = v(-0.15, 0.1, 1), Turn = v(14, 8, -10), Left = v(-1.1, -2.6, -0.9) },
					{ At = 0.88, Move = v(-0.2, 0.05, 1.15), Turn = v(10, 10, -8), Left = v(-0.3, 0.05, -2.75) },
					{ At = 1.12, Move = v(-0.2, 0.05, 1.05), Turn = v(9, 10, -6), Left = v(0, -0.04, -2.55) },
					{ At = 1.35, Move = v(-0.15, 0.08, 1.35), Turn = v(13, 8, -4), Left = v(0, -0.04, -1.5), Snap = true },
					{ At = 1.9 },
				},
			},
			{
				Carry = { { 0.44, 1.35 } },
				Sounds = { { At = 0.46, Name = "RocketGrab" }, { At = 1.27, Name = "RocketLoad" } },
				Keys = {
					{ At = 0.26, Move = v(0, 0.05, 0.6), Turn = v(6, 10, 14), Left = v(-1, -2.4, 0.7) },
					{ At = 0.5, Move = v(-0.1, 0.12, 1), Turn = v(16, 12, 16), Left = v(-1.2, -2.5, -0.8) },
					{ At = 0.84, Move = v(-0.2, 0.1, 1.2), Turn = v(14, 14, 10), Left = v(-0.7, 0.35, -2.7) },
					{ At = 1.14, Move = v(-0.2, 0.05, 1.1), Turn = v(8, 12, 4), Left = v(0, 0, -2.5) },
					{ At = 1.35, Move = v(-0.1, 0, 1.4), Turn = v(6, 8, 0), Left = v(0, -0.04, -1.5), Snap = true },
					{ At = 1.9 },
				},
			},
		},
		Fire = {
			{ Keys = { { At = 0.05, Move = v(0, 0.35, 0.85), Turn = v(24, 0, 5), Left = v(-0.35, 0.3, 0.3), Elbow = v(1.2, 1.1, 0), Snap = true }, { At = 0.3, Move = v(0, 0.16, 0.3), Turn = v(11, 0, 2) }, { At = 0.55, Move = v(0, -0.14, -0.05), Turn = v(-6, 0, -1) }, { At = 0.85 } } },
			{ Keys = { { At = 0.05, Move = v(0.4, 0.22, 0.8), Turn = v(14, -18, -16), Left = v(-0.5, 0.4, 0.2), Elbow = v(1.6, 0.6, 0), Snap = true }, { At = 0.34, Move = v(0.14, 0.05, 0.25), Turn = v(6, -7, -5) }, { At = 0.62, Move = v(-0.08, -0.1, 0), Turn = v(-3, 4, 3) }, { At = 0.9 } } },
			{ Keys = { { At = 0.05, Move = v(-0.12, 0.5, 0.6), Turn = v(33, 8, 12), Left = v(-0.9, 0.7, 0.2), Elbow = v(1, 1.4, 0), Snap = true }, { At = 0.28, Move = v(0, 0.35, 0.3), Turn = v(20, 3, 5), Left = v(-0.7, 0.4, 0.1) }, { At = 0.6, Move = v(0, -0.18, 0), Turn = v(-8, 0, -2) }, { At = 0.95 } } }, -- the left hand is thrown off
			{ From = 2, Upto = 2, Keys = { { At = 0.05, Move = v(-0.3, 0.2, 0.8), Turn = v(16, 14, 20), Elbow = v(1.3, 0.8, 0), Snap = true }, { At = 0.2, Move = v(0.25, 0.2, 0.7), Turn = v(16, -12, -18), Snap = true }, { At = 0.55, Turn = v(-5, 0, 0) }, { At = 0.85 } } }, -- left barrel, right barrel
			{ From = 3, Upto = 3, Keys = { { At = 0.05, Move = v(0, 0.3, 0.9), Turn = v(20, 0, 10), Elbow = v(1.3, 1, 0), Snap = true }, { At = 0.18, Move = v(0, 0.25, 0.7), Turn = v(16, 0, -14) }, { At = 0.32, Move = v(0, 0.18, 0.5), Turn = v(11, 0, 11) }, { At = 0.5, Move = v(0, 0.05, 0.2), Turn = v(3, 0, -5) }, { At = 0.9 } } },
			{ From = 4, Keys = { { At = 0.05, Move = v(0, 0.55, 1.05), Turn = v(38, 0, 6), Left = v(-1, 0.9, 0.3), Elbow = v(1.6, 1.6, 0), Snap = true }, { At = 0.35, Move = v(0, 0.45, 0.6), Turn = v(28, 0, -6), Left = v(-0.8, 0.5, 0.2) }, { At = 0.66, Move = v(0, -0.25, -0.05), Turn = v(-11, 0, 0) }, { At = 0.85, Move = v(0, 0.05, 0), Turn = v(3, 0, 0) }, { At = 1.05 } } },
		},
		Ready = {
			{ Keys = { { At = 0.08, Move = v(-0.1, 0.06, 1), Turn = v(7, 4, 0), Left = v(0, 0, -1.45), Snap = true }, { At = 0.5 } } }, -- shoved home
			{ Keys = { { At = 0.08, Move = v(-0.1, -0.04, 0.85), Turn = v(-3, 4, -6), Left = v(-0.05, -0.05, -1.4), Snap = true }, { At = 0.55 } } },
		},
		Draw = { { Keys = { { At = 0.22, Move = v(0.1, 0.4, 0.2), Turn = v(26, 0, -14) }, { At = 0.48, Move = v(0, -0.18, 0), Turn = v(-8, 0, 4) }, { At = 0.75 } } } },
		Idle = {
			{ Keys = { { At = 0.35, Turn = v(8, 8, 6), Left = v(-0.35, 0.75, -0.4) }, { At = 0.45, Turn = v(5, 8, 6), Left = v(-0.2, 0.55, -0.4), Snap = true }, { At = 0.6, Turn = v(8, 8, 6), Left = v(-0.35, 0.75, -0.4) }, { At = 0.7, Turn = v(5, 8, 6), Left = v(-0.2, 0.55, -0.4), Snap = true }, { At = 1.25 } } }, -- pats the rocket
			{ Keys = { { At = 0.4, Move = v(0, 0.3, 0.2), Turn = v(30, 0, 0) }, { At = 1.1, Move = v(0, 0.28, 0.2), Turn = v(28, 14, 0) }, { At = 1.6 } } }, -- looks for a place in the sky
			{ From = 3, Keys = { { At = 0.25, Move = v(0, 0.1, 0), Turn = v(0, 0, 24) }, { At = 0.55, Move = v(0, 0.1, 0), Turn = v(0, 0, -20) }, { At = 1 } } },
		},
	},
	PlasmaDrill = {
		-- The left hand pulls the empty bottle out, throws it away and sets a full one in.
		Reload = {
			{
				Carry = { { 0.18, 0.52 }, { 0.72, 1.3 } },
				Sounds = { { At = 0.2, Name = "CellOut" }, { At = 1.24, Name = "CellIn" } },
				Keys = {
					{ At = 0.18, Move = v(0.2, -0.3, 0.3), Turn = v(6, 0, 12), Left = v(0.96, 0.94, 0.52) },
					{ At = 0.32, Move = v(0.3, -0.6, 0.2), Turn = v(4, 0, 16), Left = v(0.4, 1.3, 0.6), Snap = true },
					{ At = 0.52, Move = v(0.3, -0.5, 0.2), Turn = v(4, 0, 12), Left = v(-1.6, -2.4, 1.1) },
					{ At = 0.74, Move = v(0.3, -0.55, 0.25), Turn = v(6, 0, 10), Left = v(-1.6, -2.4, 0.9) },
					{ At = 1.06, Move = v(0.3, -0.6, 0.25), Turn = v(6, 0, 14), Left = v(0.6, 1.3, 0.6) },
					{ At = 1.3, Move = v(0.2, -0.45, 0.3), Turn = v(-2, 0, 8), Left = v(0.96, 0.94, 0.52), Snap = true },
					{ At = 1.75 },
				},
			},
		},
		Fire = {
			{ Keys = { { At = 0.05, Move = v(0, 0.3, 1), Turn = v(20, 0, 8), Left = v(-0.3, 0.2, 0.3), Elbow = v(1.4, 1, 0), Snap = true }, { At = 0.32, Move = v(0, 0.18, 0.45), Turn = v(10, 0, 3) }, { At = 0.62, Move = v(0, -0.18, -0.08), Turn = v(-7, 0, -2) }, { At = 1 } } },
			{ Keys = { { At = 0.05, Move = v(0.25, 0.2, 0.85), Turn = v(9, -7, -42), Left = v(0.1, 0.5, 0.2), Elbow = v(1.8, 0.5, 0), Snap = true }, { At = 0.3, Move = v(0.12, 0.1, 0.4), Turn = v(5, -3, -20) }, { At = 0.6, Move = v(-0.06, -0.1, 0), Turn = v(-3, 2, 9) }, { At = 1 } } }, -- it twists in the hands
			{ Keys = { { At = 0.05, Move = v(-0.1, 0.5, 0.75), Turn = v(33, 7, 14), Left = v(-0.8, 0.7, 0.4), Elbow = v(1.2, 1.5, 0), Snap = true }, { At = 0.35, Move = v(0, 0.4, 0.4), Turn = v(22, 3, 6), Left = v(-0.7, 0.5, 0.3) }, { At = 0.7, Move = v(0, -0.22, 0), Turn = v(-9, 0, -3) }, { At = 1.1 } } },
			{ From = 2, Upto = 2, Keys = { { At = 0.05, Move = v(0, 0.1, 1.1), Turn = v(8, 0, 22), Elbow = v(1.7, 0.4, 0), Snap = true }, { At = 0.2, Move = v(0, 0.15, 0.8), Turn = v(10, 0, -16) }, { At = 0.36, Move = v(0, 0.1, 0.5), Turn = v(7, 0, 11) }, { At = 0.56, Move = v(0, 0, 0.2), Turn = v(2, 0, -6) }, { At = 0.95 } } },
			{ From = 3, Keys = { { At = 0.05, Move = v(0.1, 0.35, 1.15), Turn = v(22, -6, -28), Left = v(-0.4, 0.4, 0.2), Elbow = v(1.8, 1.2, 0), Snap = true }, { At = 0.3, Move = v(0, 0.3, 0.7), Turn = v(16, 0, 14) }, { At = 0.7, Move = v(0, -0.25, 0), Turn = v(-10, 0, 0) }, { At = 1.1 } } },
			{ From = 4, Keys = { { At = 0.05, Move = v(0, 0.55, 1.2), Turn = v(40, 0, 10), Left = v(-1, 1, 0.5), Elbow = v(1.8, 1.8, 0), Snap = true }, { At = 0.4, Move = v(0, 0.5, 0.75), Turn = v(30, 0, -8), Left = v(-0.9, 0.7, 0.4) }, { At = 0.78, Move = v(0, -0.32, 0), Turn = v(-13, 0, 0) }, { At = 1, Move = v(0, 0.06, 0), Turn = v(3, 0, 0) }, { At = 1.3 } } },
		},
		-- The click that makes it grow: the arms throw it on.
		Grow = {
			{ Keys = { { At = 0.05, Move = v(0, 0.2, -0.7), Turn = v(-9, 0, 0), Left = v(-0.5, 0.6, -0.8), Snap = true }, { At = 0.24, Move = v(0, 0.35, 0.7), Turn = v(20, 0, 8), Left = v(-0.6, 0.7, -0.4), Elbow = v(1.4, 1, 0) }, { At = 0.55, Move = v(0, -0.12, 0), Turn = v(-5, 0, -2) }, { At = 0.9 } } },
			{ Keys = { { At = 0.05, Move = v(0.1, 0.1, -0.5), Turn = v(-5, 0, 34), Left = v(-0.3, 0.5, -0.6), Snap = true }, { At = 0.26, Move = v(0.1, 0.25, 0.8), Turn = v(14, 0, -26), Elbow = v(1.6, 0.7, 0) }, { At = 0.6, Turn = v(-4, 0, 6) }, { At = 0.95 } } },
			{ From = 3, Keys = { { At = 0.05, Move = v(0, 0.4, -0.4), Turn = v(14, 0, 0), Left = v(-0.9, 1.1, -0.9), Snap = true }, { At = 0.3, Move = v(0, 0.5, 0.9), Turn = v(28, 0, 0), Left = v(-0.9, 1, -0.4), Elbow = v(1.6, 1.4, 0) }, { At = 0.7, Move = v(0, -0.2, 0), Turn = v(-8, 0, 0) }, { At = 1.05 } } },
		},
		Ready = { { Keys = { { At = 0.08, Move = v(0, 0.05, 0.28), Turn = v(6, 0, 12), Left = v(0.96, 0.9, 0.5), Snap = true }, { At = 0.5 } } }, { Keys = { { At = 0.08, Move = v(0, -0.08, 0.2), Turn = v(-5, 0, -8), Left = v(0.9, 0.95, 0.5), Snap = true }, { At = 0.5 } } } },
		Draw = { { Keys = { { At = 0.24, Move = v(0, 0.3, 0.2), Turn = v(20, 0, -18) }, { At = 0.52, Move = v(0, -0.2, 0), Turn = v(-9, 0, 5) }, { At = 0.85 } } } },
		Idle = {
			{ Keys = { { At = 0.35, Move = v(0, 0.12, 0.1), Turn = v(6, 0, 20) }, { At = 0.75, Move = v(0, 0.12, 0.1), Turn = v(6, 0, -18) }, { At = 1.2 } } },
			{ Keys = { { At = 0.4, Turn = v(10, 14, 6), Left = v(-0.3, 0.75, 0.3) }, { At = 0.5, Turn = v(8, 14, 6), Left = v(-0.05, 0.6, 0.3), Snap = true }, { At = 0.7, Turn = v(10, 14, 6), Left = v(-0.3, 0.75, 0.3) }, { At = 1.3 } } }, -- knocks on the glass
			{ From = 4, Keys = { { At = 0.45, Move = v(0, 0.35, 0.25), Turn = v(32, 0, 0) }, { At = 1, Move = v(0, 0.35, 0.25), Turn = v(32, 0, 16) }, { At = 1.6 } } },
		},
	},
	StormCoil = {
		Fire = {
			{ Keys = { { At = 0.04, Move = v(0, 0.2, 0.6), Turn = v(22, 0, 4), Elbow = v(1, 0.8, 0), Snap = true }, { At = 0.3, Move = v(0, -0.06, 0), Turn = v(-5, 0, 0) }, { At = 0.5 } } },
			{ Keys = { { At = 0.04, Move = v(0.2, 0.1, 0.5), Turn = v(8, -16, -20), Elbow = v(1.3, 0.3, 0), Snap = true }, { At = 0.16, Move = v(-0.1, 0.08, 0.3), Turn = v(6, 8, 12) }, { At = 0.28, Move = v(0.05, 0.04, 0.12), Turn = v(3, -5, -7) }, { At = 0.55 } } }, -- the current shakes the arm
			{ Keys = { { At = 0.04, Move = v(-0.1, 0.35, 0.45), Turn = v(34, 6, 10), Elbow = v(0.8, 1.2, 0), Snap = true }, { At = 0.36, Move = v(0, -0.1, -0.05), Turn = v(-8, 0, -3) }, { At = 0.62 } } },
			{ From = 3, Upto = 3, Keys = { { At = 0.04, Move = v(0, 0.3, 0.7), Turn = v(28, 0, 0), Snap = true }, { At = 0.2, Move = v(0, 0.3, 0.3), Turn = v(16, 0, 0) }, { At = 0.62, Move = v(0, 0.1, 0), Roll = v(-360, 0, 0) }, { At = 0.72, Roll = v(-360, 0, 0) } } }, -- spun back into aim
			{ From = 4, Keys = { { At = 0.04, Move = v(0, 0.4, 0.85), Turn = v(38, 0, 12), Elbow = v(1.4, 1.4, 0), Snap = true }, { At = 0.14, Move = v(0.1, 0.3, 0.6), Turn = v(26, -8, -12) }, { At = 0.24, Move = v(-0.06, 0.2, 0.4), Turn = v(18, 6, 9) }, { At = 0.46, Move = v(0, -0.12, 0), Turn = v(-7, 0, 0) }, { At = 0.75 } } },
		},
		Draw = { { Keys = { { At = 0.1, Roll = v(-120, 0, 0) }, { At = 0.5, Roll = v(-360, 0, 0) } } }, { Keys = { { At = 0.14, Move = v(0, 0.3, 0), Turn = v(24, 0, -10) }, { At = 0.5 } } } },
		Idle = {
			{ Keys = { { At = 0.2, Move = v(0, 0.15, 0), Turn = v(8, 0, 0) }, { At = 0.75, Move = v(0, 0.15, 0), Roll = v(-360, 0, 0) }, { At = 1, Roll = v(-360, 0, 0) } } },
			{ Keys = { { At = 0.3, Move = v(-0.1, 0.2, 0.1), Turn = v(20, 30, 0) }, { At = 1, Move = v(-0.1, 0.2, 0.1), Turn = v(16, 26, 12) }, { At = 1.4 } } },
			toss(1.05, 1.2, v(-720, 0, 0), 3),
		},
	},
	LavaCannon = {
		-- Heavy: it is thrown back past the hip and swings forward again.
		Fire = {
			{ Keys = { { At = 0.05, Move = v(0, 0.25, 1), Turn = v(15, 0, 4), Left = v(-0.2, 0.15, 0.3), Elbow = v(1.4, 0.8, 0), Snap = true }, { At = 0.28, Move = v(0, 0.1, 0.5), Turn = v(7, 0, 1) }, { At = 0.55, Move = v(0, -0.15, -0.15), Turn = v(-6, 0, -1) }, { At = 0.85 } } },
			{ Keys = { { At = 0.05, Move = v(0.4, 0.15, 0.85), Turn = v(9, -15, -12), Left = v(-0.3, 0.3, 0.2), Elbow = v(1.8, 0.4, 0), Snap = true }, { At = 0.32, Move = v(0.16, 0.03, 0.35), Turn = v(4, -6, -4) }, { At = 0.6, Move = v(-0.1, -0.1, -0.05), Turn = v(-4, 5, 3) }, { At = 0.88 } } },
			{ Keys = { { At = 0.05, Move = v(-0.1, 0.42, 0.8), Turn = v(24, 6, 10), Left = v(-0.8, 0.8, 0.3), Elbow = v(1.2, 1.4, 0), Snap = true }, { At = 0.3, Move = v(0, 0.28, 0.4), Turn = v(14, 2, 4), Left = v(-0.6, 0.5, 0.2) }, { At = 0.6, Move = v(0, -0.2, -0.08), Turn = v(-8, 0, -2) }, { At = 0.9 } } },
			{ From = 2, Upto = 2, Keys = { { At = 0.05, Move = v(0, 0.08, 1.2), Turn = v(6, 0, 14), Elbow = v(1.6, 0.6, 0), Snap = true }, { At = 0.3, Move = v(0, 0.02, 0.6), Turn = v(3, 0, -8) }, { At = 0.56, Move = v(0, -0.08, -0.25), Turn = v(-4, 0, 3) }, { At = 0.85 } } },
			{ From = 3, Upto = 3, Keys = { { At = 0.05, Move = v(0.2, 0.35, 1.05), Turn = v(20, -8, -20), Left = v(-0.5, 0.5, 0.3), Elbow = v(1.8, 1.2, 0), Snap = true }, { At = 0.3, Move = v(0, 0.2, 0.5), Turn = v(11, 0, 9) }, { At = 0.6, Move = v(0, -0.22, -0.1), Turn = v(-9, 0, 0) }, { At = 0.9 } } },
			{ From = 4, Keys = { { At = 0.05, Move = v(0, 0.5, 1.2), Turn = v(30, 0, 8), Left = v(-1, 1, 0.4), Elbow = v(1.8, 1.6, 0), Snap = true }, { At = 0.32, Move = v(0, 0.4, 0.7), Turn = v(20, 0, -6), Left = v(-0.8, 0.6, 0.3) }, { At = 0.62, Move = v(0, -0.3, -0.1), Turn = v(-12, 0, 0) }, { At = 0.92 } } },
		},
		Draw = { { Keys = { { At = 0.28, Move = v(0, 0.35, 0.2), Turn = v(14, 0, -8) }, { At = 0.58, Move = v(0, -0.26, 0), Turn = v(-8, 0, 4) }, { At = 0.95 } } } },
		Idle = {
			{ Keys = { { At = 0.4, Move = v(0, 0.15, 0), Turn = v(3, 0, 10), Left = v(-0.55, 0.35, 0.2) }, { At = 0.5, Turn = v(2, 0, 8), Left = v(-0.05, 0.25, 0.2), Snap = true }, { At = 0.7, Turn = v(3, 0, 10), Left = v(-0.5, 0.35, 0.2) }, { At = 0.8, Turn = v(2, 0, 8), Left = v(-0.05, 0.25, 0.2), Snap = true }, { At = 1.4 } } }, -- knocks the crust off
			{ Keys = { { At = 0.5, Move = v(0, 0.3, 0.1), Turn = v(-8, 0, 0) }, { At = 0.7, Move = v(0, -0.12, 0.1), Turn = v(5, 0, 0) }, { At = 1.2 } } }, -- a better grip
			{ From = 4, Keys = { { At = 0.5, Move = v(0, 0.35, 0.2), Turn = v(22, 0, 8) }, { At = 1.1, Move = v(0, 0.35, 0.2), Turn = v(20, 0, -8) }, { At = 1.7 } } },
		},
	},
	SunfallStaff = {
		Fire = {
			{ Keys = { { At = 0.2, Move = v(0, 0.9, -0.2), Turn = v(14, 0, 0), Snap = true }, { At = 0.7, Move = v(0, 1, -0.2), Turn = v(10, 0, 0) }, { At = 1.15, Move = v(0, -0.4, -0.5), Turn = v(-26, 0, 0), Snap = true }, { At = 1.8 } } }, -- raised, then thrown down
			{ Keys = { { At = 0.25, Move = v(-0.4, 0.7, 0), Turn = v(6, 0, 26), Snap = true }, { At = 0.75, Move = v(0.3, 0.9, 0), Turn = v(8, 0, -22) }, { At = 1.2, Move = v(0, -0.35, -0.5), Turn = v(-24, 0, 6), Snap = true }, { At = 1.8 } } }, -- a half circle over the sky
			{ From = 2, Keys = { { At = 0.2, Move = v(-0.2, 0.5, -0.2) }, { At = 1, Move = v(-0.2, 0.8, -0.2), Roll = v(0, 0, 360) }, { At = 1.25, Move = v(0, -0.4, -0.5), Turn = v(-24, 0, 0), Roll = v(0, 0, 360), Snap = true }, { At = 1.9, Roll = v(0, 0, 360) } } },
			{ From = 4, Keys = { { At = 0.2, Move = v(-0.3, 0.6, -0.3) }, { At = 1.05, Move = v(-0.3, 1.1, -0.3), Roll = v(0, 0, 1080) }, { At = 1.25, Move = v(0, -0.6, -0.6), Turn = v(-34, 0, 0), Roll = v(0, 0, 1080), Snap = true }, { At = 2.1, Roll = v(0, 0, 1080) } } },
		},
		Draw = { { Keys = { { At = 0.1, Move = v(-0.2, 0.3, -0.2), Roll = v(0, 0, -90) }, { At = 0.6, Roll = v(0, 0, -360) } } } },
		Idle = {
			{ Keys = { { At = 0.2, Move = v(-0.2, 0.2, -0.2) }, { At = 1, Move = v(-0.2, 0.2, -0.2), Roll = v(0, 0, 360) }, { At = 1.3, Roll = v(0, 0, 360) } } },
			{ Keys = { { At = 0.35, Move = v(0, 0.4, 0) }, { At = 0.5, Move = v(0, -0.2, 0), Turn = v(-3, 0, 0), Snap = true }, { At = 1 } } }, -- sets it down hard
			{ From = 3, Keys = { { At = 0.3, Move = v(-0.2, 0.3, -0.2) }, { At = 1.3, Move = v(-0.2, 0.3, -0.2), Roll = v(0, 720, 0) }, { At = 1.6, Roll = v(0, 720, 0) } } },
		},
	},
} :: { [string]: Moves }

return WeaponMoves
