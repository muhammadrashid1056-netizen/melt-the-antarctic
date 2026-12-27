--!strict
-- The ice palace of Zone 2, put together from free models (docs/CREDITS.md) kept in ServerStorage.CastleKit:
--   Base, Spire (and ...Small: the same in fewer pieces), Belfry   towers, cut into slices from the foot up (named 1, 2, ...)
--   Bay    a stretch of wall: a pointed window between two pillars with pinnacles
--   Arch   the frame of the gate and the door
-- CastleLayout (server) turns the numbers below into pieces, IceShapes gives them their ice, CastleShell breaks them.
-- All places are in studs on the castle's own plan, 200 wide and 128 deep: X along its front, Z away from the player who
-- stands before the gate. Place puts that plan, turned, into the castle's field (MeltConfig.Fields[2]). X is mirrored around Middle: a "Side" is the studs left and right of it.

export type Stage = { Kit: string, Slices: number, Height: number, Radii: { number } } -- of the kit's model; Radii per slice
export type Tower = { Side: number, Z: number, Foot: number, Scale: number, Kind: string }
-- A row of wall bays. Front: along X (From and To are Sides, mirrored), facing the shore. Back: the same, facing away.
-- Side: along Z, on both sides, facing outwards. Plane is where the wall's face is.
export type Row = { Facing: "Front" | "Back" | "Side", From: number, To: number, Count: number, Plane: number, Foot: number, Height: number }
export type Arch = { Z: number, Foot: number, Width: number, Height: number }
export type Box = { Side0: number, Side1: number, Z0: number, Z1: number, Top: number }

local CastleConfig = {}

CastleConfig.ZoneId = 2
CastleConfig.Middle = 100

-- From the plan to studs from the field's low corner. The castle stands on its hill (16 studs up) on the left side of the
-- zone, turned a quarter: its gate and bridge face the village (VillageConfig). Its middle is at (224, 376) in the world; the
-- hill, trench and bridge are terrain, saved with the place.
CastleConfig.Place = CFrame.new(368, 16, 136) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(-CastleConfig.Middle, 0, -64)

-- The plan below is drawn for a castle 168 studs wide. Grow makes it wider (X: sides) and taller (Y: heights); the depth stays.
CastleConfig.Grow = Vector2.new(1.19, 1.2)

local BASE = { Height = 26.8, Radius = 4.2 }
CastleConfig.SpireFrom = 18 -- the spire starts this high on its base, behind the base's gables (times the tower's Scale)
CastleConfig.Stages = {
	Spire = {
		{ Kit = "Base", Slices = 4, Height = BASE.Height, Radii = { BASE.Radius, BASE.Radius, BASE.Radius, 3 } },
		{ Kit = "Spire", Slices = 8, Height = 54.8, Radii = { 3, 3, 2.5, 2, 1.7, 1.5, 1.3, 1 } },
	},
	SpireSmall = {
		{ Kit = "BaseSmall", Slices = 2, Height = BASE.Height, Radii = { BASE.Radius, BASE.Radius } },
		{ Kit = "SpireSmall", Slices = 4, Height = 54.8, Radii = { 3, 2.4, 1.7, 1.2 } },
	},
	Belfry = {
		{ Kit = "Belfry", Slices = 8, Height = 80, Radii = { 7, 7, 7, 7, 7, 5, 3.4, 1.9 } },
	},
} :: { [string]: { Stage } }

CastleConfig.Towers = {
	{ Side = 0, Z = 64, Foot = 58, Scale = 1.75, Kind = "Spire" },
	{ Side = 24, Z = 42, Foot = 3, Scale = 1.7, Kind = "Spire" },
	{ Side = 24, Z = 86, Foot = 3, Scale = 1.9, Kind = "Spire" },
	{ Side = 32, Z = 64, Foot = 3, Scale = 1.35, Kind = "SpireSmall" },
	{ Side = 15, Z = 50, Foot = 56, Scale = 1.05, Kind = "SpireSmall" },
	{ Side = 15, Z = 78, Foot = 56, Scale = 1.2, Kind = "SpireSmall" },
	{ Side = 18, Z = 20, Foot = 3, Scale = 1.15, Kind = "SpireSmall" }, -- beside the gate
	{ Side = 62, Z = 64, Foot = 3, Scale = 1.05, Kind = "SpireSmall" },
	{ Side = 62, Z = 24, Foot = 3, Scale = 1.15, Kind = "Belfry" },
	{ Side = 62, Z = 106, Foot = 3, Scale = 1.25, Kind = "Belfry" },
} :: { Tower }

CastleConfig.Rows = {
	{ Facing = "Front", From = 22, To = 53, Count = 2, Plane = 17.2, Foot = 3, Height = 34 },
	{ Facing = "Side", From = 33, To = 97, Count = 4, Plane = 66.8, Foot = 3, Height = 34 },
	{ Facing = "Back", From = 0, To = 53, Count = 3, Plane = 110.8, Foot = 3, Height = 34 },
	{ Facing = "Front", From = 9, To = 17, Count = 1, Plane = 37.2, Foot = 3, Height = 50 }, -- the hall
	{ Facing = "Side", From = 50, To = 78, Count = 2, Plane = 30.8, Foot = 3, Height = 50 },
	{ Facing = "Back", From = 0, To = 17, Count = 1, Plane = 90.8, Foot = 3, Height = 50 },
	{ Facing = "Front", From = 0, To = 20, Count = 1, Plane = 41.2, Foot = 34, Height = 46 }, -- above the hall
	{ Facing = "Side", From = 44, To = 84, Count = 2, Plane = 22.8, Foot = 34, Height = 46 },
	{ Facing = "Back", From = 0, To = 20, Count = 1, Plane = 86.8, Foot = 34, Height = 46 },
} :: { Row }
CastleConfig.BayDepth = 3.2

CastleConfig.Arches = {
	{ Z = 18, Foot = 3, Width = 27, Height = 46 },
	{ Z = 38, Foot = 3, Width = 22, Height = 36 },
} :: { Arch }
CastleConfig.ArchDepth = 6

-- The solid ice behind the walls (terrain), and what is left open in it.
CastleConfig.Boxes = {
	{ Side0 = 9, Side1 = 62, Z0 = 20, Z1 = 28, Top = 24 }, -- outer wall
	{ Side0 = 0, Side1 = 62, Z0 = 100, Z1 = 108, Top = 24 },
	{ Side0 = 56, Side1 = 64, Z0 = 20, Z1 = 108, Top = 24 },
	{ Side0 = 0, Side1 = 28, Z0 = 40, Z1 = 88, Top = 34 }, -- hall
	{ Side0 = 0, Side1 = 20, Z0 = 44, Z1 = 84, Top = 63 },
} :: { Box }
CastleConfig.ArchRise = 1.3
CastleConfig.Hall = { Half = 16, Front = 48, Back = 80, Height = 22 }
CastleConfig.Door = { Half = 7, Height = 16 } -- pointed: its top is Half * ArchRise above Height
CastleConfig.Heart = Vector3.new(CastleConfig.Middle, 4, 64) -- the glowing crystal in the hall

-- The whole castle stands on one slab of ice, with a ramp up to the gate.
CastleConfig.Terrace = { Side = 80, Front = 8, Back = 124, Height = 4, CutCorner = 24, RampHalf = 14, RampLength = 12 }

-- Ice this low is tougher, so nobody topples the castle by nibbling at its feet: up to Height studs, times Factor.
-- Floor: the slab where nothing stands on it, which would be dull to clear.
CastleConfig.Tough = { { Height = 28, Factor = 3.5 }, { Height = 48, Factor = 1.8 } }
CastleConfig.FloorFactor = 0.4
CastleConfig.TowerFoot = { Height = 24, Factor = 1.8 } -- on top of Tough: a tower comes down whole once its foot is cut

-- Tools bore holes through the walls and towers (ShellCutter); what is around them stands. The crumbs that are left of a piece
-- break once this share of its ice is gone. Windows are too fine to cut: they break sooner, or when a hole gets to them.
CastleConfig.TowerBreak = 0.9
CastleConfig.WindowBreak = 0.3
CastleConfig.WallBreak = 0.92
CastleConfig.HoleSize = { Wall = 9, Tower = 6.5 } -- studs: the hole that one cell of ice leaves in the model around it
CastleConfig.WallCarries = 0.4 -- a bored wall carries what is above it while this share of it stands
-- The spot a tool hits opens at once and grows: Stages say after how much HP, and how big compared with the full hole. A
-- full one is Share of the tool's width, in studs from Least to Most. Deep: how
-- long it is along the way the tool points, compared with its width, so it goes through all layers of a wall.
CastleConfig.Strike = { Stages = { { Hp = 0.6, Size = 0.4 }, { Hp = 3, Size = 0.6 }, { Hp = 7, Size = 0.8 }, { Hp = 12, Size = 1 } }, Least = 7.5, Most = 24, Share = 0.8, Deep = 1.7 }

-- Looks. Colours from the foot to the top; a piece cracks while it is worn down.
CastleConfig.Material = Enum.Material.Glacier
CastleConfig.Variant = "PalaceIce" -- a MaterialVariant saved with the place: big frosted blocks of ice; on parts it never stretches
CastleConfig.Cracks = { { From = 0.12, Variant = "PalaceIceCracked1" }, { From = 0.5, Variant = "PalaceIceCracked2" } } -- From: share of the wear that breaks a piece
CastleConfig.Colors = { Color3.fromRGB(196, 220, 242), Color3.fromRGB(226, 239, 251), Color3.fromRGB(250, 253, 255) } -- pale: the blue is in the texture
CastleConfig.Worn = Color3.fromRGB(190, 222, 246)
CastleConfig.Glow = Color3.fromRGB(120, 214, 255)
CastleConfig.Reflectance = 0.06
CastleConfig.LanternColor = Color3.fromRGB(104, 196, 236) -- darker than Glow: neon shines by itself
CastleConfig.Lantern = { From = 30, To = 50, Width = 3.4 } -- the light in a belfry, in the kit's studs

CastleConfig.ShowRange = 520 -- studs from the camera

-- Grow, worked into the plan. Feet up to the slab's height stay in it.
do
	local wide, tall = CastleConfig.Grow.X, CastleConfig.Grow.Y
	local function lift(foot: number): number
		return if foot < CastleConfig.Terrace.Height then foot else foot * tall
	end
	for _, tower in CastleConfig.Towers do
		tower.Side *= wide
		tower.Foot = lift(tower.Foot)
		tower.Scale *= tall
	end
	for _, row in CastleConfig.Rows do
		if row.Facing == "Side" then
			row.Plane *= wide
		else
			row.From *= wide
			row.To *= wide
		end
		row.Foot = lift(row.Foot)
		row.Height *= tall
	end
	for _, arch in CastleConfig.Arches do
		arch.Width *= wide
		arch.Height *= tall
	end
	for _, box in CastleConfig.Boxes do
		box.Side0 *= wide
		box.Side1 *= wide
		box.Top *= tall
	end
	CastleConfig.Hall.Half *= wide
	CastleConfig.Hall.Height *= tall
	CastleConfig.Door.Half *= wide
	CastleConfig.Door.Height *= tall
	CastleConfig.Terrace.Side *= wide
	for _, step in CastleConfig.Tough do
		step.Height *= tall
	end
	CastleConfig.TowerFoot.Height *= tall
end

return CastleConfig
