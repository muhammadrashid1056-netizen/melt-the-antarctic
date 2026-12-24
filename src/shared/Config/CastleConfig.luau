--!strict
-- The ice castle of Zone 2. IceShapes (server) builds the ice from these numbers and CastleController (client) hangs the
-- windows, trims and flags on it, so both always fit. All places are in studs from the low corner of the castle's field
-- (MeltConfig.Fields[2].Corner): X to the right, Z away from the player who comes from the shore. X is mirrored around Middle.

export type Tower = {
	Side: number, -- studs left and right of the middle (0 = one tower in the middle)
	Z: number,
	Radius: number,
	Top: number, -- where the roof starts
	Tip: number, -- the point of the roof
	Windows: { number }, -- heights
	Flag: boolean,
	Light: boolean, -- its lower trim lights the snow around it
}

local CastleConfig = {}

CastleConfig.ZoneId = 2
CastleConfig.Middle = 64
CastleConfig.Flare = 2.5 -- studs a tower's head sticks out
CastleConfig.HeadHeight = 7
CastleConfig.Eaves = 3.5 -- studs the roof sticks out

CastleConfig.Towers = {
	{ Side = 50, Z = 16, Radius = 11, Top = 40, Tip = 66, Windows = { 14, 27 }, Flag = true, Light = true },
	{ Side = 50, Z = 88, Radius = 11, Top = 46, Tip = 72, Windows = { 18, 32 }, Flag = false, Light = true },
	{ Side = 16, Z = 15, Radius = 7.5, Top = 34, Tip = 52, Windows = { 12, 23 }, Flag = false, Light = false },
	{ Side = 22, Z = 40, Radius = 6.5, Top = 56, Tip = 75, Windows = { 36, 46 }, Flag = false, Light = false },
	{ Side = 22, Z = 76, Radius = 6.5, Top = 56, Tip = 75, Windows = { 36, 46 }, Flag = false, Light = false },
	{ Side = 0, Z = 58, Radius = 9.5, Top = 78, Tip = 102, Windows = { 69 }, Flag = true, Light = false },
} :: { Tower }

CastleConfig.Wall = { Side = 50, Front = 16, Back = 88, Half = 4, Height = 22 }
CastleConfig.Gate = { Half = 8, Height = 10 } -- an arch: its round top comes on Height
CastleConfig.Keep = { Half = 22, Front = 40, Back = 76, Height = 48 }
CastleConfig.UpperKeep = { Half = 14, Front = 46, Back = 70, Height = 64 }
CastleConfig.Hall = { Half = 13, Front = 49, Back = 68, Height = 22 }
CastleConfig.Door = { Half = 6, Height = 8 }
CastleConfig.Heart = Vector3.new(64, 0, 59) -- the glowing crystal in the hall

-- Windows on flat walls, on the side towards the player: { studs from the middle, height, Z in front of the wall, scale }.
CastleConfig.FrontWindows = {
	{ 13, 29, 34, 1.25 },
	{ 6.5, 40, 34, 1 },
	{ 13, 40, 34, 1 },
	{ 6, 57, 41, 1 },
	{ 34, 12, 8, 0.9 },
}
CastleConfig.RoseWindow = { 30, 34, 9 } -- height, Z in front of the wall, studs across
CastleConfig.Banners = { { 27, 17 }, { 41, 17 } } -- studs from the middle, height of the top, on the front wall

CastleConfig.ShowRange = 420 -- studs from the camera
CastleConfig.FlagSway = 14 -- degrees

return CastleConfig
