--!strict
-- The ice castle of Zone 2. IceShapes (server) builds the ice from these numbers and CastleController (client) hangs the
-- windows, trims and flags on it, so both always fit. All places are in studs from the low corner of the castle's field
-- (MeltConfig.Fields[2].Corner): X to the right, Z away from the player who comes from the shore. X is mirrored around
-- Middle, so most numbers are a "Side": studs left and right of it. Flat walls lie on multiples of 4 (terrain cells).

export type Tower = {
	Side: number, -- 0 = one tower in the middle
	Z: number,
	Radius: number,
	Top: number, -- where the roof starts
	Tip: number, -- the point of the roof
	Windows: { number }, -- heights
	Flag: boolean,
	Light: boolean, -- its lower trim lights the snow around it
}
-- On a wall: studs along it, height, the wall's own plane, and the size.
export type Window = { Along: number, Height: number, Plane: number, Scale: number }

local CastleConfig = {}

CastleConfig.ZoneId = 2
CastleConfig.Middle = 88
CastleConfig.Flare = 3 -- studs a tower's head sticks out
CastleConfig.HeadHeight = 10
CastleConfig.Eaves = 4.5 -- studs the roof sticks out
CastleConfig.Skirt = { Out = 5, Height = 20 } -- towers get wider towards the ground

-- The whole castle stands on one slab of ice, with a ramp up to the gate.
CastleConfig.Terrace = { Side = 80, Front = 8, Back = 136, Height = 4, CutCorner = 20, RampHalf = 14, RampLength = 12 }

CastleConfig.Towers = {
	{ Side = 66, Z = 30, Radius = 16, Top = 64, Tip = 102, Windows = { 28, 46 }, Flag = true, Light = true },
	{ Side = 66, Z = 114, Radius = 16, Top = 72, Tip = 110, Windows = { 28, 52 }, Flag = false, Light = true },
	{ Side = 26, Z = 24, Radius = 11, Top = 52, Tip = 80, Windows = { 22, 36 }, Flag = false, Light = false },
	{ Side = 36, Z = 54, Radius = 9.5, Top = 90, Tip = 118, Windows = { 60, 74 }, Flag = false, Light = false },
	{ Side = 36, Z = 98, Radius = 9.5, Top = 90, Tip = 118, Windows = { 60, 74 }, Flag = false, Light = false },
	{ Side = 0, Z = 78, Radius = 15, Top = 126, Tip = 158, Windows = { 111 }, Flag = true, Light = false },
} :: { Tower }

CastleConfig.Wall = { Side = 66, Front = 30, Back = 114, Half = 6, Height = 36 }
CastleConfig.Gate = { Half = 11, Height = 16 } -- an arch: its round top comes on Height
CastleConfig.Keep = { Half = 36, Front = 52, Back = 100, Height = 76 }
CastleConfig.UpperKeep = { Half = 24, Front = 60, Back = 92, Height = 104 }
CastleConfig.Tooth = 8 -- studs: battlements
CastleConfig.Hall = { Half = 16, Front = 62, Back = 90, Height = 26 }
CastleConfig.Door = { Half = 8, Height = 14 }
CastleConfig.Heart = Vector3.new(88, 4, 78) -- the glowing crystal in the hall

-- Slanted supports against the outer wall: studs along it, on the two sides and at the back.
CastleConfig.Buttress = { Half = 4, Out = 7, Top = 30, Sides = { 60, 84 }, Backs = { 12, 36 } }

-- Ice this low is tougher, so nobody topples the castle by nibbling at its feet: up to Height studs, times Factor.
-- Floor: the slab where nothing stands on it, which would be dull to clear.
CastleConfig.Tough = { { Height = 28, Factor = 3.5 }, { Height = 48, Factor = 1.8 } }
CastleConfig.FloorFactor = 0.4

CastleConfig.FrontWindows = {
	{ Along = 14, Height = 52, Plane = 52, Scale = 1.4 },
	{ Along = 14, Height = 65, Plane = 52, Scale = 1.4 },
	{ Along = 7, Height = 88, Plane = 60, Scale = 1.4 },
	{ Along = 17, Height = 88, Plane = 60, Scale = 1.4 },
} :: { Window }
-- Plane is a Side here, Along a Z.
CastleConfig.SideWindows = {
	{ Along = 72, Height = 20, Plane = 72, Scale = 1.4 },
	{ Along = 70, Height = 58, Plane = 36, Scale = 1.4 },
	{ Along = 82, Height = 58, Plane = 36, Scale = 1.4 },
	{ Along = 76, Height = 88, Plane = 24, Scale = 1.4 },
} :: { Window }
CastleConfig.RoseWindow = { Height = 57, Plane = 52, Across = 14 }
CastleConfig.Banners = { { 44, 28 } } -- studs from the middle, height of the top, on the front wall

-- Gold ledges along the walls. Front ones run from From to To studs from the middle, side ones from Z to Z.
CastleConfig.FrontLedges = {
	{ From = 37, To = 50, Height = 31, Plane = 24 },
	{ From = 0, To = 27, Height = 71, Plane = 52 },
	{ From = 0, To = 23, Height = 99, Plane = 60 },
}
CastleConfig.SideLedges = {
	{ From = 47, To = 97, Height = 31, Plane = 72 },
	{ From = 64, To = 88, Height = 71, Plane = 36 },
	{ From = 61, To = 91, Height = 99, Plane = 24 },
}
CastleConfig.LedgeLength = 14 -- studs, the longest piece

CastleConfig.ShowRange = 520 -- studs from the camera
CastleConfig.FlagSway = 14 -- degrees

return CastleConfig
