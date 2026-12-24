--!strict
-- The ice castle of Zone 2: a tall ice sculpture of slender eight-sided towers with needle spires. IceShapes (server)
-- builds the ice from these numbers and CastleController (client) hangs the ribs, crowns and windows on it, so both always
-- fit. All places are in studs from the low corner of the castle's field (MeltConfig.Fields[2].Corner): X to the right,
-- Z away from the player who comes from the shore. X is mirrored around Middle, so most numbers are a "Side": studs left
-- and right of it. Flat walls lie on multiples of 4 (terrain cells).

export type Tower = {
	Side: number, -- 0 = one tower in the middle
	Z: number,
	Radius: number, -- to its flat sides
	Top: number, -- where the spire starts
	Tip: number, -- the point of the spire
	Windows: { number }, -- heights
	Ribs: boolean, -- glowing ribs up its corners
	Light: boolean, -- lights the snow around it
}
-- A step of the great centre tower: eight-sided, one on top of the other.
export type Tier = { Radius: number, Height: number }
-- On a wall: studs along it, height, the wall's own plane, and the size.
export type Window = { Along: number, Height: number, Plane: number, Scale: number }

local CastleConfig = {}

CastleConfig.ZoneId = 2
CastleConfig.Middle = 84
CastleConfig.Flare = 2.5 -- studs a tower's head sticks out
CastleConfig.HeadHeight = 8
CastleConfig.SpireFoot = 1 -- studs a spire is wider than its tower
CastleConfig.SpireCurve = 1.35 -- above 1: hollow sides, like a needle
CastleConfig.Skirt = { Out = 4, Height = 16 } -- towers get wider towards the ground

-- The whole castle stands on one slab of ice, with a ramp up to the gate.
CastleConfig.Terrace = { Side = 80, Front = 8, Back = 124, Height = 4, CutCorner = 24, RampHalf = 14, RampLength = 12 }

CastleConfig.Towers = {
	{ Side = 62, Z = 24, Radius = 11.5, Top = 58, Tip = 100, Windows = { 24, 40 }, Ribs = true, Light = true },
	{ Side = 62, Z = 106, Radius = 11.5, Top = 66, Tip = 108, Windows = { 24, 46 }, Ribs = true, Light = true },
	{ Side = 64, Z = 66, Radius = 8, Top = 42, Tip = 70, Windows = { 26 }, Ribs = true, Light = false },
	{ Side = 21, Z = 20, Radius = 8, Top = 46, Tip = 80, Windows = { 20, 33 }, Ribs = true, Light = false },
	{ Side = 20, Z = 40, Radius = 7, Top = 84, Tip = 124, Windows = { 58, 72 }, Ribs = true, Light = false },
	{ Side = 32, Z = 66, Radius = 7, Top = 76, Tip = 114, Windows = { 62 }, Ribs = true, Light = false },
	{ Side = 20, Z = 90, Radius = 7.5, Top = 98, Tip = 140, Windows = { 74, 86 }, Ribs = true, Light = false },
	{ Side = 0, Z = 64, Radius = 12, Top = 134, Tip = 188, Windows = { 108, 122 }, Ribs = true, Light = true },
} :: { Tower }

CastleConfig.Centre = {
	Z = 64,
	Tiers = { { Radius = 32, Height = 56 }, { Radius = 24, Height = 92 }, { Radius = 16, Height = 104 } } :: { Tier },
}

CastleConfig.Wall = { Side = 62, Front = 22, Back = 106, Half = 6, Height = 32 }
CastleConfig.Gate = { Half = 9, Height = 13 } -- pointed: its top is Half * ArchRise above Height
CastleConfig.ArchRise = 1.3
CastleConfig.Tooth = 8 -- studs: battlements
CastleConfig.Hall = { Half = 16, Front = 48, Back = 80, Height = 24 }
CastleConfig.Door = { Half = 8, Height = 12 }
CastleConfig.Heart = Vector3.new(84, 4, 64) -- the glowing crystal in the hall

-- Deep pointed niches in the outer wall: studs along it, on the front and on the two sides.
CastleConfig.Niche = { Half = 6, Height = 14, Depth = 4, Fronts = { 40 }, Sides = { 46, 84 } }

-- Slanted supports against the back wall: studs along it.
CastleConfig.Buttress = { Half = 4, Out = 7, Top = 28, Backs = { 12, 36 } }

-- Ice this low is tougher, so nobody topples the castle by nibbling at its feet: up to Height studs, times Factor.
-- Floor: the slab where nothing stands on it, which would be dull to clear.
CastleConfig.Tough = { { Height = 28, Factor = 3.5 }, { Height = 48, Factor = 1.8 } }
CastleConfig.FloorFactor = 0.4

CastleConfig.FrontWindows = {
	{ Along = 40, Height = 13, Plane = 20, Scale = 1.9 }, -- in the niches
	{ Along = 6, Height = 66, Plane = 40, Scale = 1.4 },
	{ Along = 6, Height = 80, Plane = 40, Scale = 1.4 },
} :: { Window }
-- Plane is a Side here, Along a Z.
CastleConfig.SideWindows = {
	{ Along = 46, Height = 13, Plane = 64, Scale = 1.9 }, -- in the niches
	{ Along = 84, Height = 13, Plane = 64, Scale = 1.9 },
} :: { Window }
CastleConfig.RoseWindow = { Height = 43, Plane = 32, Across = 13 }

-- Pale ledges along the walls. Front ones run from From to To studs from the middle, side ones from Z to Z.
CastleConfig.FrontLedges = {
	{ From = 30, To = 50, Height = 27, Plane = 16 },
	{ From = 0, To = 13, Height = 51, Plane = 32 },
	{ From = 0, To = 9, Height = 88, Plane = 40 },
}
CastleConfig.SideLedges = {
	{ From = 36, To = 57, Height = 27, Plane = 68 },
	{ From = 75, To = 94, Height = 27, Plane = 68 },
	{ From = 55, To = 73, Height = 88, Plane = 24 },
}
CastleConfig.LedgeLength = 14 -- studs, the longest piece

CastleConfig.ShowRange = 520 -- studs from the camera

return CastleConfig
