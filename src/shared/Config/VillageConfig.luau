--!strict
-- The frozen town before the ice palace in Zone 2: houses, stalls and lanterns from free models (docs/CREDITS.md), kept in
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
export type Place = { Kit: string, X: number, Z: number, Turn: number, Scale: number? } -- Scale: 1 if left out. Turn: degrees. 0: its front to the gate from Zone 1, 90: away from the castle

local VillageConfig = {}

VillageConfig.Ground = 2 -- world Y the models stand on
VillageConfig.Top = 100 -- studs: no ice in the town is higher
VillageConfig.ToX = 344 -- world X: from here on it is the palace
VillageConfig.Skin = 3 -- studs the ice stays off the walls (terrain bulges out of its cells) ...
VillageConfig.RoofSkin = 6.5 -- ... and below the slopes of a roof
VillageConfig.Tough = 1.1 -- HP of the ice in the houses compared with the palace's upper walls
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
	-- The town wall on the right: 54 high, its towers 72. Something broke through it (Breach).
	Rampart = { Ice = { { Low = Vector3.new(-20, 0, -7.5), High = Vector3.new(20, 52, 7.5) } } },
	Bastion = { Ice = { { Low = Vector3.new(-11, 0, -11), High = Vector3.new(11, 68, 11), Round = true } } },
	Breach = { Ice = {
		{ Low = Vector3.new(-32, 0, -7.5), High = Vector3.new(-19, 52, 7.5) },
		{ Low = Vector3.new(-24, 28, -7.5), High = Vector3.new(-12, 52, 7.5) },
		{ Low = Vector3.new(-18, 40, -7.5), High = Vector3.new(18, 48, 7.5) },
		{ Low = Vector3.new(12, 28, -7.5), High = Vector3.new(24, 52, 7.5) },
		{ Low = Vector3.new(19, 0, -7.5), High = Vector3.new(32, 52, 7.5) },
	} },
} :: { [string]: Kit }

-- The town, worked out by docs/tools/town_layout.py (change it there: it keeps things off the streets and off each other). The Main
-- Road winds from the gate at (0, 234) over the market square at (0, 374) to the bridge at (310, 376); crooked lanes leave it, and Lake
-- Street climbs to the ice wall of Zone 3. Breach Street runs the other way, to the hole in the town wall at (-135, 362). Keep the market
-- square free: events happen there (ZoneConfig.OpenAt). The freed giant walks from the gate to (-57, 319).
VillageConfig.Places = {
	{ Kit = "Bastion", X = -128, Z = 262, Turn = -90, Scale = 1 },
	{ Kit = "Rampart", X = -131, Z = 290, Turn = -96, Scale = 1 },
	{ Kit = "Bastion", X = -134, Z = 320, Turn = -90, Scale = 1 },
	{ Kit = "Breach", X = -135, Z = 362, Turn = -90, Scale = 1 },
	{ Kit = "Bastion", X = -134, Z = 404, Turn = -90, Scale = 1 },
	{ Kit = "Rampart", X = -131, Z = 431, Turn = -84, Scale = 1 },
	{ Kit = "Bastion", X = -128, Z = 456, Turn = -90, Scale = 1 },
	{ Kit = "Hall", X = -20, Z = 432, Turn = 0, Scale = 1.2 },
	{ Kit = "Hall", X = 163, Z = 374, Turn = 14, Scale = 1.05 },
	{ Kit = "Windmill", X = -94, Z = 436, Turn = 150, Scale = 1.25 },
	{ Kit = "Tall", X = 46, Z = 344, Turn = 187, Scale = 1.3 },
	{ Kit = "Stilt", X = 39.2, Z = 413.7, Turn = 0, Scale = 1.19 },
	{ Kit = "Tall", X = 257, Z = 337, Turn = 156, Scale = 1.11 },
	{ Kit = "Tall", X = 235, Z = 396.3, Turn = 114, Scale = 1.1 },
	{ Kit = "Stilt", X = 204.9, Z = 297.9, Turn = -98, Scale = 1.15 },
	{ Kit = "Cottage", X = 160.1, Z = 432.3, Turn = -8, Scale = 1.31 },
	{ Kit = "Cottage", X = 112.7, Z = 429.4, Turn = 11, Scale = 1.38 },
	{ Kit = "Cottage", X = 167.5, Z = 286.1, Turn = 164, Scale = 1.25 },
	{ Kit = "Gable", X = 85.6, Z = 339.2, Turn = 16, Scale = 1.18 },
	{ Kit = "Tall", X = 64.4, Z = 283.9, Turn = 152, Scale = 1.28 },
	{ Kit = "Cottage", X = 124.3, Z = 324.5, Turn = -158, Scale = 1.19 },
	{ Kit = "Cottage", X = 112.6, Z = 284.2, Turn = -170, Scale = 1.19 },
	{ Kit = "Tall", X = 70.7, Z = 432.6, Turn = -7, Scale = 1.01 },
	{ Kit = "Long", X = 286.8, Z = 431.8, Turn = -10, Scale = 1.07 },
	{ Kit = "Gable", X = 274.8, Z = 292.8, Turn = 120, Scale = 1.08 },
	{ Kit = "Fountain", X = 276, Z = 376, Turn = 0 },
	{ Kit = "Well", X = -26, Z = 402, Turn = 25 },
	{ Kit = "Well", X = 240, Z = 284, Turn = 60 },
	{ Kit = "Rubble", X = -118, Z = 344, Turn = 20 },
	{ Kit = "Rubble", X = -117.5, Z = 382, Turn = 130 },
	{ Kit = "Rubble", X = -151, Z = 345, Turn = 75 },
	{ Kit = "Rubble", X = -150.5, Z = 381, Turn = 0 },
	{ Kit = "Rubble", X = -103.5, Z = 356, Turn = 60 },
	{ Kit = "Boulder", X = -104.6, Z = 377.1, Turn = 10 },
	{ Kit = "Boulder", X = -96, Z = 382, Turn = 40 },
	{ Kit = "Boulder", X = -92, Z = 358, Turn = 70 },
	{ Kit = "Boulder", X = -70, Z = 386, Turn = 25 },
	{ Kit = "Boulder", X = -122, Z = 355.5, Turn = 15 },
	{ Kit = "Boulder", X = 24.6, Z = 390.6, Turn = 50 },
	{ Kit = "Boulder", X = 112, Z = 372, Turn = 5 },
	{ Kit = "Boulder", X = 192, Z = 350, Turn = 33 },
	{ Kit = "Catapult", X = -172, Z = 352, Turn = 180 },
	{ Kit = "Catapult", X = -170, Z = 376, Turn = 176 },
	{ Kit = "Ballista", X = -81, Z = 356, Turn = 90 },
	{ Kit = "Ballista", X = -80.5, Z = 390.2, Turn = 95 },
	{ Kit = "Spikes", X = -102, Z = 341, Turn = 90 },
	{ Kit = "Spikes", X = -102.6, Z = 391.4, Turn = 90 },
	{ Kit = "Spikes", X = -92, Z = 344, Turn = 80 },
	{ Kit = "Spikes", X = -161.5, Z = 340, Turn = -90 },
	{ Kit = "Spikes", X = -156.9, Z = 392.8, Turn = -90 },
	{ Kit = "Spikes", X = 302, Z = 394, Turn = 90 },
	{ Kit = "Spikes", X = -69.5, Z = 356, Turn = 95 },
	{ Kit = "StallBlue", X = 16.3, Z = 408, Turn = 0 },
	{ Kit = "StallPurple", X = 17.5, Z = 330, Turn = 0 },
	{ Kit = "StallRed", X = 287.8, Z = 401.8, Turn = 180 },
	{ Kit = "StallBlue", X = 290, Z = 350, Turn = 90 },
	{ Kit = "StallGreen", X = 214, Z = 364, Turn = 0 },
	{ Kit = "StallPurple", X = 260.2, Z = 273.8, Turn = 90 },
	{ Kit = "StallBlue", X = 84, Z = 401.5, Turn = 0 },
	{ Kit = "Snowman", X = 221.6, Z = 281.4, Turn = 200 },
	{ Kit = "Snowman", X = -34, Z = 408, Turn = 150 },
	{ Kit = "Snowman", X = 142, Z = 399.5, Turn = 180 },
	{ Kit = "Snowman", X = 256.9, Z = 417.9, Turn = 0 },
	{ Kit = "Cart", X = 240, Z = 424, Turn = 90 },
	{ Kit = "Cart", X = 139.8, Z = 291.8, Turn = 10 },
	{ Kit = "Cart", X = -66, Z = 398, Turn = 3 },
	{ Kit = "Cart", X = 222, Z = 319, Turn = 170 },
	{ Kit = "Cart", X = 298.4, Z = 413.6, Turn = 60 },
	{ Kit = "Sign", X = 15.1, Z = 306.8, Turn = 0 },
	{ Kit = "Sign", X = 30.9, Z = 368.9, Turn = 180 },
	{ Kit = "Sign", X = 201.5, Z = 326.6, Turn = 200 },
	{ Kit = "Sign", X = 234.1, Z = 370.6, Turn = 0 },
	{ Kit = "Sign", X = -30, Z = 393.5, Turn = 0 },
	{ Kit = "Sign", X = 74, Z = 402, Turn = 0 },
	{ Kit = "Sign", X = 208.5, Z = 423.5, Turn = 0 },
	{ Kit = "Bench", X = -32.5, Z = 349.2, Turn = 160 },
	{ Kit = "Bench", X = 294.4, Z = 392.4, Turn = -50 },
	{ Kit = "Bench", X = 226.7, Z = 276.8, Turn = 160 },
	{ Kit = "Bench", X = 94.5, Z = 398, Turn = 0 },
	{ Kit = "Bench", X = 5.3, Z = 408.7, Turn = 20 },
	{ Kit = "Bench", X = 191.4, Z = 384.6, Turn = 90 },
	{ Kit = "Pine", X = 208, Z = 440, Turn = 0 },
	{ Kit = "Pine", X = 240, Z = 440, Turn = 40 },
	{ Kit = "Pine", X = 15.5, Z = 344.3, Turn = 10 },
	{ Kit = "Pine", X = 300, Z = 330, Turn = 70 },
	{ Kit = "Pine", X = 136.6, Z = 446.9, Turn = 30 },
	{ Kit = "Pine", X = 34, Z = 444, Turn = 80 },
	{ Kit = "Pine", X = -108, Z = 408, Turn = 20 },
	{ Kit = "Pine", X = -112, Z = 300, Turn = 0 },
	{ Kit = "Pine", X = 300, Z = 300, Turn = 15 },
	{ Kit = "Pine", X = 280, Z = 449, Turn = 0 },
	{ Kit = "Pine", X = 299.5, Z = 289.8, Turn = 60 },
	{ Kit = "Pine", X = 183.5, Z = 442, Turn = 0 },
	{ Kit = "Pine", X = -112, Z = 330, Turn = 50 },
	{ Kit = "Lantern", X = 12, Z = 239.9, Turn = 92 },
	{ Kit = "Lantern", X = 13.2, Z = 272.4, Turn = 92 },
	{ Kit = "Lantern", X = 12.1, Z = 313.5, Turn = 85 },
	{ Kit = "Lantern", X = 31, Z = 393.4, Turn = -11 },
	{ Kit = "Lantern", X = 60.7, Z = 371.7, Turn = -164 },
	{ Kit = "Lantern", X = 99.7, Z = 380, Turn = 26 },
	{ Kit = "Lantern", X = 128.5, Z = 361.9, Turn = 30 },
	{ Kit = "Lantern", X = 153.8, Z = 350.7, Turn = 17 },
	{ Kit = "Lantern", X = 181.5, Z = 324.5, Turn = 175 },
	{ Kit = "Lantern", X = 214.4, Z = 331.4, Turn = 157 },
	{ Kit = "Lantern", X = 229.1, Z = 367.2, Turn = -34 },
	{ Kit = "Lantern", X = 293.6, Z = 362.9, Turn = -179 },
	{ Kit = "Lantern", X = -24.7, Z = 394.2, Turn = 9 },
	{ Kit = "Lantern", X = -55, Z = 369.9, Turn = 161 },
	{ Kit = "Lantern", X = 188.3, Z = 359, Turn = -98 },
	{ Kit = "Lantern", X = 198.5, Z = 406.5, Turn = -65 },
	{ Kit = "Lantern", X = 233.5, Z = 430.8, Turn = 98 },
	{ Kit = "Lantern", X = 213.6, Z = 462.3, Turn = -90 },
	{ Kit = "Lantern", X = 24.3, Z = 290.8, Turn = -177 },
	{ Kit = "Lantern", X = 51.4, Z = 317, Turn = -28 },
	{ Kit = "Lantern", X = 84.9, Z = 306.7, Turn = -169 },
	{ Kit = "Lantern", X = 119.3, Z = 308.8, Turn = 12 },
	{ Kit = "Lantern", X = 148.7, Z = 310, Turn = -12 },
	{ Kit = "Lantern", X = 69.3, Z = 395.8, Turn = 103 },
	{ Kit = "Lantern", X = 96.4, Z = 404.7, Turn = -167 },
	{ Kit = "Lantern", X = 133.6, Z = 396.4, Turn = 169 },
	{ Kit = "Lantern", X = 163.1, Z = 403.8, Turn = -170 },
	{ Kit = "Lantern", X = 120.5, Z = 380.6, Turn = -85 },
	{ Kit = "Lantern", X = 231.3, Z = 319.7, Turn = -66 },
	{ Kit = "Lantern", X = 262.4, Z = 392.8, Turn = -82 },
	{ Kit = "Lantern", X = 269.1, Z = 424.3, Turn = 64 },
	{ Kit = "Lantern", X = -55.6, Z = 393.6, Turn = -128 },
	{ Kit = "Fence", X = 11.6, Z = 421.2, Turn = 0 },
	{ Kit = "Fence", X = -51.6, Z = 421.2, Turn = 0 },
	{ Kit = "Fence", X = -60.2, Z = 421.2, Turn = 0 },
	{ Kit = "Barrel", X = -49, Z = 411.4, Turn = 27 },
	{ Kit = "Barrel", X = 183.5, Z = 350, Turn = 74 },
	{ Kit = "Barrel", X = -100.4, Z = 412, Turn = 83 },
	{ Kit = "Crate", X = -70, Z = 429.6, Turn = 23 },
	{ Kit = "Crate", X = 69.9, Z = 362.7, Turn = 30 },
	{ Kit = "Crate", X = 281.7, Z = 327.5, Turn = 74 },
	{ Kit = "Barrel", X = 247.5, Z = 312.3, Turn = 19 },
	{ Kit = "Fence", X = 212.1, Z = 318.7, Turn = -98 },
	{ Kit = "Fence", X = 217.5, Z = 279.9, Turn = -98 },
	{ Kit = "Fence", X = 218.7, Z = 271.4, Turn = -98 },
	{ Kit = "Fence", X = 185.2, Z = 427.9, Turn = -8 },
	{ Kit = "Fence", X = 193.7, Z = 429.1, Turn = -8 },
	{ Kit = "Fence", X = 137.2, Z = 421.1, Turn = -8 },
	{ Kit = "Barrel", X = 183.7, Z = 419.8, Turn = 72 },
	{ Kit = "Crate", X = 93.6, Z = 449.8, Turn = 52 },
	{ Kit = "Fence", X = 143, Z = 286.9, Turn = 164 },
	{ Kit = "Fence", X = 134.7, Z = 284.5, Turn = 164 },
	{ Kit = "Crate", X = 151.7, Z = 265.9, Turn = 62 },
	{ Kit = "Crate", X = 191.6, Z = 277.3, Turn = 3 },
	{ Kit = "Crate", X = 100.5, Z = 318.5, Turn = 0 },
	{ Kit = "Barrel", X = 90.5, Z = 273.4, Turn = 66 },
	{ Kit = "Barrel", X = 95.6, Z = 301.9, Turn = 47 },
	{ Kit = "Barrel", X = 51.5, Z = 447.6, Turn = 39 },
	{ Kit = "Crate", X = 266.8, Z = 444, Turn = 20 },
	{ Kit = "Fence", X = 275.7, Z = 313.2, Turn = 120 },
	{ Kit = "Fence", X = 280, Z = 320.7, Turn = 120 },
	{ Kit = "Barrel", X = 266.8, Z = 315.4, Turn = 47 },
} :: { Place }

return VillageConfig
