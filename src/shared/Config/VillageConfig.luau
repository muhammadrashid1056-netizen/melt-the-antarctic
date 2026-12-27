--!strict
-- The frozen village before the ice palace in Zone 2: houses, stalls and lanterns from free models (docs/CREDITS.md), kept in
-- ServerStorage.VillageKit. Each model there stands on (0, 0, 0) with its front to -Z, and is cut into breakable pieces, named
-- by floor and side: "1A" and "1B" are the two halves of the ground floor, "2A" stands on "1A", and so on.
-- They melt like the palace: every house is full of ice, and every small thing has a bit of hidden ice. That ice belongs to
-- the zone's field (MeltConfig.Fields[2]). VillageLayout works it out, CastleShell cracks and breaks the pieces.

-- Ice in a house, in the kit's studs. Gable: a roof shape, with its ridge along this axis. Round: a pillar instead of a box.
export type Block = { Low: Vector3, High: Vector3, Gable: ("X" | "Z")?, Round: boolean? }
export type Kit = {
	Ice: { Block }?, -- none: a small thing, all its ice is hidden
	Cells: { [string]: string }?, -- a piece without ice of its own breaks with this one's
}
export type Place = { Kit: string, X: number, Z: number, Turn: number } -- Turn: degrees. 0: its front to the gate from Zone 1, 90: away from the castle

local VillageConfig = {}

VillageConfig.Scale = 0.88 -- of the houses and their ice; the small things keep their size
VillageConfig.Ground = 2 -- world Y the models stand on
VillageConfig.ToX = 152 -- world X: from here on it is the palace
VillageConfig.Skin = 3 -- studs the ice stays off the walls (terrain bulges out of its cells) ...
VillageConfig.RoofSkin = 6.5 -- ... and below the slopes of a roof
VillageConfig.Tough = 2.1 -- HP of the ice in the houses compared with the palace's upper walls
VillageConfig.BreakAt = 0.92 -- tools bore holes through the houses (ShellCutter); the crumbs that are left of a piece break once this share of its ice is gone
VillageConfig.HoleSize = 8 -- studs: the hole that one cell of ice leaves in the walls around it
VillageConfig.PropBreakAt = 0.5
VillageConfig.Frost = Color3.fromRGB(214, 234, 250) -- cracked pieces get a little paler
VillageConfig.FrostShare = 0.35
VillageConfig.Dim = 0.74 -- how bright the houses are compared with the palace (their colours times this)
VillageConfig.DimGlow = 0.75 -- the same for their windows and crystals
VillageConfig.Glows = { Color3.fromRGB(104, 196, 236), Color3.fromRGB(150, 120, 245), Color3.fromRGB(96, 214, 206) } -- the windows, house by house in turn
VillageConfig.Details = { Window = true, Lattice = true, Icicles = true, Crystal = true, Spire = true, Lamp = true, Snow = true } -- parts that keep their look while a piece cracks, by name
VillageConfig.Crystal = { ShowRange = 60, LightRange = 13, Brightness = 0.7, Sparkles = 3 } -- the glowing crystals, on each client. Sparkles: per second. None of it in Low Performance mode

VillageConfig.Kits = { -- Ice: up to a stud inside the outer face of the walls, so a hole shows solid ice
	Cottage = { Ice = {
		{ Low = Vector3.new(-14, 0, -9), High = Vector3.new(14, 10.5, 9) },
		{ Low = Vector3.new(-14, 10.5, -9), High = Vector3.new(14, 20, 9), Gable = "X" },
	} },
	Gable = { Ice = {
		{ Low = Vector3.new(-11, 0, -8.5), High = Vector3.new(11, 7, 14) },
		{ Low = Vector3.new(-11, 7, -12), High = Vector3.new(11, 10, 14) },
		{ Low = Vector3.new(-11, 10, -14), High = Vector3.new(11, 20.5, 14) },
		{ Low = Vector3.new(-11, 20.5, -13), High = Vector3.new(11, 29, 13), Gable = "Z" },
	} },
	Long = { Ice = {
		{ Low = Vector3.new(-11, 0, -8), High = Vector3.new(11, 7, 10) },
		{ Low = Vector3.new(-13, 7, -11), High = Vector3.new(13, 19, 12) },
		{ Low = Vector3.new(-13.5, 19, -11), High = Vector3.new(13.5, 28, 12), Gable = "X" },
	} },
	Tall = { Ice = {
		{ Low = Vector3.new(-14, 0, -10), High = Vector3.new(14, 14, 14) },
		{ Low = Vector3.new(-14, 14, -14), High = Vector3.new(14, 27, 14) },
		{ Low = Vector3.new(-14, 27, -11), High = Vector3.new(14, 43, 12), Gable = "Z" },
	} },
	Low = { Ice = {
		{ Low = Vector3.new(-16, 0, -9), High = Vector3.new(16, 11, 9) },
		{ Low = Vector3.new(-16, 11, -9), High = Vector3.new(16, 20, 9), Gable = "X" },
	} },
	Stilt = { Ice = {
		{ Low = Vector3.new(-12, 0, -11), High = Vector3.new(11, 7, 14) },
		{ Low = Vector3.new(-12, 7, -13), High = Vector3.new(11, 18, 15) }, -- none in its two roofs: they go with the floor below
	} },
	Hall = { Ice = {
		{ Low = Vector3.new(-21, 0, -13), High = Vector3.new(15, 16, 14) },
		{ Low = Vector3.new(-21, 16, -14), High = Vector3.new(15, 34, 15) },
		{ Low = Vector3.new(15, 0, -7), High = Vector3.new(22, 34, 14) },
		{ Low = Vector3.new(-20, 34, -12), High = Vector3.new(21, 50, 12), Gable = "X" },
	} },
	Windmill = {
		Ice = { { Low = Vector3.new(-12, 0, -16.5), High = Vector3.new(9.2, 38, 4.8), Round = true } },
		Cells = { ["4A"] = "3A" }, -- the sails hang on the cap
	},
} :: { [string]: Kit }

-- The path comes straight from the gate at (0, 234), widens into a square at (0, 376) and turns left there, to the bridge at
-- (114, 376). Keep the square free: events happen there (ZoneConfig.OpenAt). The freed giant walks from the gate to (-57, 319).
VillageConfig.Places = {
	-- Left of the path from the gate
	{ Kit = "Stilt", X = 52, Z = 301, Turn = 90 },
	{ Kit = "Long", X = 94, Z = 302, Turn = 90 },
	{ Kit = "StallPurple", X = 20, Z = 326, Turn = 0 },
	{ Kit = "Barrel", X = 19, Z = 315, Turn = 20 },
	{ Kit = "Crate", X = 23, Z = 314, Turn = 35 },
	-- Around the square
	{ Kit = "Hall", X = -42, Z = 428, Turn = 0 },
	{ Kit = "Cottage", X = 12, Z = 421, Turn = 0 },
	{ Kit = "Gable", X = -63, Z = 376, Turn = -90 },
	{ Kit = "Cottage", X = -106, Z = 350, Turn = -90 },
	{ Kit = "Windmill", X = -108, Z = 416, Turn = 150 },
	{ Kit = "Well", X = -17, Z = 394, Turn = 25 },
	{ Kit = "StallRed", X = -35, Z = 360, Turn = 0 },
	{ Kit = "StallGreen", X = -36, Z = 398, Turn = 0 },
	{ Kit = "StallBlue", X = 17, Z = 398, Turn = 0 },
	{ Kit = "Crate", X = 6, Z = 402, Turn = 10 },
	{ Kit = "Barrel", X = -46, Z = 354, Turn = 0 },
	-- Along the path to the bridge, towards the lake
	{ Kit = "Long", X = 46, Z = 404, Turn = 0 },
	{ Kit = "Stilt", X = 79, Z = 410, Turn = 0 },
	{ Kit = "Cottage", X = 109, Z = 403, Turn = 0 },
	{ Kit = "Barrel", X = 63, Z = 392, Turn = 0 },
	{ Kit = "Crate", X = 64, Z = 397, Turn = 15 },
	-- ... and towards the gate
	{ Kit = "Tall", X = 38, Z = 344, Turn = 180 },
	{ Kit = "Low", X = 74, Z = 350, Turn = 180 },
	{ Kit = "Gable", X = 107, Z = 346, Turn = 180 },
	{ Kit = "Crate", X = 92, Z = 360, Turn = 50 },
	-- Lanterns
	{ Kit = "Lantern", X = 15, Z = 254, Turn = 0 },
	{ Kit = "Lantern", X = 15, Z = 283, Turn = 0 },
	{ Kit = "Lantern", X = 14, Z = 341, Turn = 0 },
	{ Kit = "Lantern", X = -15, Z = 346, Turn = 180 },
	{ Kit = "Lantern", X = -27, Z = 386, Turn = 180 },
	{ Kit = "Lantern", X = 27, Z = 389, Turn = 90 },
	{ Kit = "Lantern", X = 58, Z = 363, Turn = -90 },
	{ Kit = "Lantern", X = 63, Z = 387, Turn = 90 },
	{ Kit = "Lantern", X = 94, Z = 388, Turn = 90 },
	{ Kit = "Lantern", X = 112, Z = 359, Turn = -90 },
	{ Kit = "Lantern", X = 118, Z = 391, Turn = 90 },
} :: { Place }

return VillageConfig
