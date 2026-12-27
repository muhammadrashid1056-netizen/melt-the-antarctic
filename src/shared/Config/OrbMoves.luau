--!strict
-- OrbMoves: what the hands do with the Star Heart in first person (OrbHand plays it). Each list holds variants; the same one
-- never comes twice in a row.
-- Places are studs from the camera (X right, Y up, Z back). Fingers and Palm: where they point.

export type Key = {
	T: number, -- seconds from the start
	P: Vector3,
	F: Vector3,
	Palm: Vector3,
	L: Vector3?, -- the left hand, palm up; nil: out of the picture
	Lift: number?, -- the orb is this much higher than on the palm
	Give: number?, -- 0 to 1: the orb goes over to the left hand
	Round: number?, -- turns the orb has made around the hand
	Snap: boolean?, -- gets here fast and stops hard, instead of softly
}
export type Clip = { Release: number?, Keys: { Key } } -- Release: seconds until a throw lets go

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local OrbMoves = {}

OrbMoves.Rest = v(1.0, -1.8, -2.95)
OrbMoves.RestFingers = v(-0.25, 0.18, -1)
OrbMoves.RestPalm = v(0, 1, 0.18)
OrbMoves.LeftAway = v(-1.6, -3.6, -2)

OrbMoves.Throws = {
	-- Over the shoulder, the wrist snaps down after it.
	{ Release = 0.2, Keys = {
		{ T = 0.13, P = v(1.55, -0.75, -1.95), F = v(0.1, 0.8, 0.7), Palm = v(-0.1, 0.6, -0.8) },
		{ T = 0.21, P = v(0.5, -0.55, -3.85), F = v(-0.1, 0.35, -1), Palm = v(0, -1, -0.35), Snap = true },
		{ T = 0.42, P = v(0.1, -1.25, -3.6), F = v(-0.5, -0.6, -0.8), Palm = v(0.1, -0.7, 0.6) },
	} },
	-- From the side, flat like a skipping stone.
	{ Release = 0.21, Keys = {
		{ T = 0.14, P = v(2.25, -1.15, -2.2), F = v(1, 0.25, -0.2), Palm = v(-0.1, 0.75, -0.7) },
		{ T = 0.23, P = v(0.25, -0.95, -3.8), F = v(-0.45, 0.1, -1), Palm = v(-0.8, 0.3, 0.2), Snap = true },
		{ T = 0.46, P = v(-0.55, -0.85, -3.2), F = v(-1, 0.3, -0.35), Palm = v(-0.2, 0.4, 0.9) },
	} },
	-- From below: a dip, and it is tossed up off the fingertips.
	{ Release = 0.22, Keys = {
		{ T = 0.14, P = v(1.15, -2.3, -2.2), F = v(-0.1, -0.45, -1), Palm = v(0, 0.9, -0.4) },
		{ T = 0.23, P = v(0.75, -0.75, -3.75), F = v(-0.1, 0.9, -0.5), Palm = v(0, 0.5, 0.9), Snap = true },
		{ T = 0.45, P = v(0.7, -0.45, -3.2), F = v(0.1, 1, 0.1), Palm = v(-0.7, 0, -0.7) },
	} },
	-- Backhand, from the left shoulder.
	{ Release = 0.23, Keys = {
		{ T = 0.15, P = v(-0.15, -1.05, -2.2), F = v(-1, 0.3, -0.1), Palm = v(0, 0.85, 0.5) },
		{ T = 0.24, P = v(1.15, -0.8, -3.85), F = v(0.25, 0.25, -1), Palm = v(-0.3, 0.8, 0.3), Snap = true },
		{ T = 0.46, P = v(1.9, -0.75, -3.1), F = v(0.9, 0.4, -0.5), Palm = v(0, 0.7, 0.7) },
	} },
} :: { Clip }

-- How the hand is held while it steers. Lean: how far it moves along with a turn, Roll: how far it rolls over.
export type Steer = { P: Vector3, F: Vector3, Palm: Vector3, Lean: Vector2, Roll: number }
OrbMoves.Steers = {
	{ P = v(1.0, -1.0, -3.4), F = v(0, 0.85, -0.55), Palm = v(0, -0.45, -1), Lean = Vector2.new(0.6, 0.45), Roll = 0.8 }, -- pushes it
	{ P = v(0.95, -0.95, -3.35), F = v(-0.1, 0.12, -1), Palm = v(0, -1, -0.1), Lean = Vector2.new(0.75, 0.5), Roll = 1.15 }, -- hovers over it, like on strings
	{ P = v(0.85, -1.1, -3.55), F = v(-0.12, 0.4, -1), Palm = v(-1, 0.1, 0.1), Lean = Vector2.new(0.65, 0.5), Roll = 0.95 }, -- points, like a blade
	{ P = v(1.05, -1.35, -3.3), F = v(-0.1, 0.3, -1), Palm = v(0, 1, 0.3), Lean = Vector2.new(0.6, 0.5), Roll = 0.9 }, -- carries it from below
} :: { Steer }
-- Charged: the left hand comes up too, and both brace against it.
OrbMoves.LeftSteer = { P = v(-1.05, -1.1, -3.4), F = v(0, 0.85, -0.55), Palm = v(0, -0.45, -1), Lean = Vector2.new(0.6, 0.45), Roll = 0.8 } :: Steer

-- Charging it in the hand: the right hand under it, the left one beside it.
OrbMoves.ChargeRight = v(0.55, -1.75, -3.05)
OrbMoves.ChargeLeft = v(-0.65, -1.0, -3.05)

-- Letting it burst.
OrbMoves.LetGos = {
	{ Keys = { -- a fist, twisted and pulled in
		{ T = 0.1, P = v(0.8, -1.4, -2.75), F = v(-0.25, 0.25, -1), Palm = v(0, 1, 0.2), Snap = true },
	} },
	{ Keys = { -- cuts down
		{ T = 0.1, P = v(0.45, -1.75, -3.4), F = v(-0.4, -0.35, -1), Palm = v(-0.9, -0.3, 0.2), Snap = true },
	} },
	{ Keys = { -- crushes it from above
		{ T = 0.1, P = v(0.9, -1.55, -3.3), F = v(-0.15, -0.25, -1), Palm = v(0, -1, 0.1), Snap = true },
	} },
} :: { Clip }

-- The blast reaches the hand.
OrbMoves.Shocks = {
	{ Keys = { -- thrown up and back
		{ T = 0.08, P = v(1.75, -0.5, -2.1), F = v(0.25, 1, 0.45), Palm = v(-0.4, 0.3, -0.9), Snap = true },
		{ T = 0.5, P = v(1.5, -1.3, -2.5), F = v(0.1, 0.6, -0.7), Palm = v(-0.7, 0.6, -0.1) },
	} },
	{ Keys = { -- knocked aside
		{ T = 0.08, P = v(2.2, -1.05, -2.5), F = v(1, 0.5, -0.3), Palm = v(-0.2, 0.6, -0.8), Snap = true },
		{ T = 0.5, P = v(1.5, -1.6, -2.7), F = v(0.3, 0.3, -1), Palm = v(-0.3, 1, 0) },
	} },
	{ Keys = { -- shields the face, with the other hand too
		{ T = 0.09, P = v(0.7, -0.6, -2.2), F = v(-0.75, 0.75, -0.15), Palm = v(0, 0.2, -1), L = v(-0.95, -0.85, -2.3), Snap = true },
		{ T = 0.55, P = v(1.0, -1.35, -2.6), F = v(-0.4, 0.5, -0.8), Palm = v(-0.2, 0.7, 0.2) },
	} },
} :: { Clip }

local REST_F, REST_PALM, REST = OrbMoves.RestFingers, OrbMoves.RestPalm, OrbMoves.Rest

-- Tricks while it waits in the hand.
OrbMoves.Tricks = {
	{ Keys = { -- tosses it up and catches it
		{ T = 0.22, P = REST + v(0, -0.4, 0.05), F = v(-0.25, 0, -1), Palm = REST_PALM },
		{ T = 0.38, P = REST + v(0, 0.3, -0.05), F = v(-0.25, 0.4, -1), Palm = REST_PALM, Lift = 0.35 },
		{ T = 0.66, P = REST + v(0, 0.05, 0), F = REST_F, Palm = REST_PALM, Lift = 1.15 },
		{ T = 0.94, P = REST + v(0, 0.05, 0), F = REST_F, Palm = REST_PALM, Lift = 0.1 },
		{ T = 1.1, P = REST + v(0, -0.35, 0.05), F = v(-0.25, 0.05, -1), Palm = REST_PALM },
		{ T = 1.5, P = REST, F = REST_F, Palm = REST_PALM },
	} },
	{ Keys = { -- turns the hand over beneath it: it runs over the back of the hand and home again
		{ T = 0.4, P = REST + v(0.05, 0.12, 0), F = v(-0.2, 0.1, -1), Palm = v(-1, 0.05, 0) },
		{ T = 0.75, P = REST + v(0.1, 0.05, 0), F = v(-0.2, 0.05, -1), Palm = v(0, -1, 0) },
		{ T = 1.15, P = REST + v(0.1, 0, 0), F = v(-0.2, 0.05, -1), Palm = v(0, -1, 0) },
		{ T = 1.5, P = REST + v(0.05, 0.12, 0), F = v(-0.2, 0.1, -1), Palm = v(-1, 0.05, 0) },
		{ T = 1.9, P = REST, F = REST_F, Palm = REST_PALM },
	} },
	{ Keys = { -- lets it run once around the hand
		{ T = 0.2, P = REST + v(0.05, 0.55, -0.2), F = v(-0.2, 0.25, -1), Palm = REST_PALM, Round = 0 },
		{ T = 0.95, P = REST + v(-0.05, 0.75, -0.2), F = v(-0.2, 0.25, -1), Palm = v(0.3, 1, 0.1), Round = 1 },
		{ T = 1.35, P = REST, F = REST_F, Palm = REST_PALM, Round = 1 },
	} },
	{ Keys = { -- over to the left hand and back
		{ T = 0.35, P = REST + v(0.1, -0.25, 0), F = REST_F, Palm = v(-0.3, 1, 0.1), L = v(-1.1, -1.7, -2.95), Give = 0 },
		{ T = 0.8, P = REST + v(0.05, 0.1, 0), F = REST_F, Palm = v(-0.35, 1, 0.1), L = v(-1.1, -1.95, -2.95), Give = 1, Lift = 0 },
		{ T = 1.2, P = REST + v(0.1, -0.05, 0), F = REST_F, Palm = v(-0.3, 1, 0.1), L = v(-1.1, -1.75, -2.95), Give = 1 },
		{ T = 1.65, P = REST + v(0, -0.25, 0), F = REST_F, Palm = REST_PALM, L = v(-1.1, -1.6, -2.95), Give = 0 },
		{ T = 2.1, P = REST, F = REST_F, Palm = REST_PALM },
	} },
	{ Keys = { -- holds it up to the eyes and looks into it
		{ T = 0.55, P = v(0.55, -1.45, -2.6), F = v(-0.45, 0.35, -1), Palm = v(0, 1, 0.45) },
		{ T = 1.35, P = v(0.6, -1.4, -2.6), F = v(-0.1, 0.3, -1), Palm = v(-0.3, 1, 0.45) },
		{ T = 1.95, P = REST, F = REST_F, Palm = REST_PALM },
	} },
} :: { Clip }
OrbMoves.TrickEvery = NumberRange.new(4, 8) -- seconds

return OrbMoves
