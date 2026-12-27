--!strict
-- WeaponLookConfig: how each weapon looks in its four forms (from levels 1, 4, 7 and 10, ToolConfig.FormLevels). Only looks.
-- Weapons without an entry use their ToolConfig.FlameColor in every form.

export type Form = {
	Color: Color3, -- outer flame, trail and light
	Core: Color3, -- the hot middle
	Tail: Color3, -- where a flame ends
	Size: number, -- of the flame or jet, 1 = normal
	Light: number, -- brightness of the light where it works
	Embers: number, -- sparks a second where it works
	Fire: boolean?, -- real fire: drawn with the painted flames (ViewConfig.Fire), which have colours of their own
	Paint: string?, -- fire in other colours than the usual: a name in ViewConfig.Fire.Paints
	Edge: Color3?, -- the ribbons round the drill, if they are not Core
	Plasma: boolean?, -- glows by itself and leaves no soot
	Jet: Color3?, -- the hard jet at the nozzle of the Flamethrower, if it is not Core
}

local WeaponLookConfig = {}

local function form(color: Color3, core: Color3, size: number, light: number, embers: number, tail: Color3?): Form
	return { Color = color, Core = core, Tail = tail or color, Size = size, Light = light, Embers = embers }
end

local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(238, 62, 16)
local ORANGE = Color3.fromRGB(255, 138, 30)

WeaponLookConfig.Forms = {
	Lighter = {
		form(Color3.fromRGB(255, 112, 16), Color3.fromRGB(255, 226, 150), 1, 0.5, 5, RED),
		form(Color3.fromRGB(255, 168, 44), Color3.fromRGB(255, 234, 170), 1.3, 0.6, 10, Color3.fromRGB(240, 122, 36)),
		form(Color3.fromRGB(255, 190, 40), Color3.fromRGB(255, 246, 190), 1.5, 0.9, 18, ORANGE),
		form(Color3.fromRGB(255, 214, 130), WHITE, 1.65, 0.9, 26, Color3.fromRGB(255, 176, 50)),
	},
	Blowtorch = {
		form(Color3.fromRGB(28, 104, 255), Color3.fromRGB(150, 216, 255), 1, 0.7, 10, ORANGE),
		form(Color3.fromRGB(14, 78, 255), Color3.fromRGB(170, 232, 255), 1.2, 0.9, 16, ORANGE),
		form(Color3.fromRGB(84, 50, 156), Color3.fromRGB(150, 124, 200), 1.35, 0.3, 14, Color3.fromRGB(104, 56, 138)),
		form(Color3.fromRGB(130, 200, 255), WHITE, 1.5, 0.8, 30, Color3.fromRGB(70, 150, 255)),
	},
	-- Amethyst, then with embers inside, then molten, then a star. The crystals of the axe take these colours too.
	EmberAxe = {
		form(Color3.fromRGB(140, 64, 240), Color3.fromRGB(222, 170, 255), 1, 0.6, 0),
		form(Color3.fromRGB(168, 40, 196), Color3.fromRGB(255, 190, 120), 1.2, 0.9, 0),
		form(Color3.fromRGB(255, 84, 20), Color3.fromRGB(255, 220, 110), 1.4, 1.2, 0),
		form(Color3.fromRGB(70, 190, 255), Color3.fromRGB(236, 250, 255), 1.6, 1.6, 0),
	},
	-- The Star Heart: Color is the light edge of its ribbons, Core its heart, Tail the dark of the ribbons. Lilac, then blue,
	-- charged with lightning, and black and gold.
	SolarLens = {
		form(Color3.fromRGB(124, 122, 206), Color3.fromRGB(204, 214, 248), 1, 0.6, 0, Color3.fromRGB(44, 38, 86)),
		form(Color3.fromRGB(92, 130, 212), Color3.fromRGB(196, 214, 248), 1.15, 0.65, 0, Color3.fromRGB(34, 36, 88)),
		form(Color3.fromRGB(74, 156, 200), Color3.fromRGB(196, 230, 244), 1.3, 0.65, 0, Color3.fromRGB(28, 42, 82)),
		form(Color3.fromRGB(84, 132, 236), Color3.fromRGB(204, 226, 255), 1.4, 0.7, 0, Color3.fromRGB(16, 18, 46)),
	},
	-- From plain fire to blue, step by step: orange, orange with a blue heart, blue with an orange edge, all blue. From the second
	-- on they have painted flames of their own (Paint):
	-- a dark edge and a white heart, or they would vanish in front of blue ice.
	Flamethrower = {
		form(Color3.fromRGB(244, 126, 40), Color3.fromRGB(248, 194, 104), 1, 0.7, 8, Color3.fromRGB(232, 104, 40)),
		form(Color3.fromRGB(246, 146, 60), Color3.fromRGB(250, 214, 160), 1.12, 0.8, 24, Color3.fromRGB(236, 112, 40)),
		form(Color3.fromRGB(110, 160, 246), Color3.fromRGB(220, 236, 255), 1.24, 0.9, 30, Color3.fromRGB(240, 126, 52)),
		form(Color3.fromRGB(44, 128, 255), Color3.fromRGB(222, 244, 255), 1.36, 0.9, 40, Color3.fromRGB(20, 54, 190)),
	},
	-- Coral with plum shadows, amber, jade, and white gold with turquoise ribbons.
	-- Blue or violet is only a grey cloud in front of blue ice.
	PlasmaDrill = {
		form(Color3.fromRGB(226, 88, 104), Color3.fromRGB(255, 212, 184), 1, 0.6, 0, Color3.fromRGB(94, 28, 78)),
		form(Color3.fromRGB(248, 146, 52), Color3.fromRGB(255, 230, 170), 1.1, 0.7, 0, Color3.fromRGB(140, 36, 60)),
		form(Color3.fromRGB(64, 196, 118), Color3.fromRGB(228, 255, 206), 1.2, 0.8, 0, Color3.fromRGB(12, 74, 58)),
		form(Color3.fromRGB(252, 184, 84), Color3.fromRGB(255, 246, 222), 1.3, 0.9, 0, Color3.fromRGB(170, 40, 74)),
	},
	StormCoil = {
		form(Color3.fromRGB(62, 138, 226), Color3.fromRGB(190, 224, 250), 1, 0.7, 0, Color3.fromRGB(24, 66, 160)),
		form(Color3.fromRGB(38, 168, 226), Color3.fromRGB(190, 240, 252), 1.1, 0.8, 0, Color3.fromRGB(12, 88, 160)),
		form(Color3.fromRGB(44, 108, 250), Color3.fromRGB(180, 214, 255), 1.2, 0.8, 0, Color3.fromRGB(16, 70, 196)),
		form(Color3.fromRGB(56, 150, 255), Color3.fromRGB(216, 240, 255), 1.3, 0.8, 0, Color3.fromRGB(10, 88, 214)),
	},
	LavaCannon = {
		form(Color3.fromRGB(236, 150, 66), Color3.fromRGB(250, 206, 128), 1, 0.8, 0, Color3.fromRGB(204, 122, 58)),
		form(Color3.fromRGB(240, 158, 70), Color3.fromRGB(252, 214, 138), 1.1, 0.8, 0, Color3.fromRGB(210, 128, 60)),
		form(Color3.fromRGB(243, 168, 78), Color3.fromRGB(253, 222, 152), 1.2, 0.9, 0, Color3.fromRGB(216, 136, 64)),
		form(Color3.fromRGB(247, 186, 96), Color3.fromRGB(254, 236, 188), 1.3, 0.9, 0, Color3.fromRGB(222, 148, 72)),
	},
	SunfallStaff = {
		form(Color3.fromRGB(226, 172, 108), Color3.fromRGB(246, 226, 188), 1, 0.8, 0, Color3.fromRGB(206, 122, 66)),
		form(Color3.fromRGB(230, 182, 118), Color3.fromRGB(248, 230, 196), 1.1, 0.9, 0, Color3.fromRGB(212, 130, 70)),
		form(Color3.fromRGB(234, 192, 130), Color3.fromRGB(250, 235, 205), 1.2, 0.9, 0, Color3.fromRGB(218, 142, 78)),
		form(Color3.fromRGB(238, 206, 150), Color3.fromRGB(252, 242, 220), 1.3, 1, 0, Color3.fromRGB(222, 156, 92)),
	},
} :: { [string]: { Form } }

-- Plain fire: the rocket's flame, Thermite.
WeaponLookConfig.Forms.Flamethrower[2].Jet = Color3.fromRGB(90, 140, 255)
WeaponLookConfig.Forms.Flamethrower[2].Paint = "BlueHeart"
WeaponLookConfig.Forms.Flamethrower[3].Jet = Color3.fromRGB(70, 150, 255)
WeaponLookConfig.Forms.Flamethrower[3].Paint = "HalfBlue"
WeaponLookConfig.Forms.Flamethrower[4].Jet = Color3.fromRGB(56, 140, 255)
WeaponLookConfig.Forms.Flamethrower[4].Paint = "Blue"
WeaponLookConfig.Forms.PlasmaDrill[1].Edge = Color3.fromRGB(255, 176, 150)
WeaponLookConfig.Forms.PlasmaDrill[2].Edge = Color3.fromRGB(255, 226, 120)
WeaponLookConfig.Forms.PlasmaDrill[3].Edge = Color3.fromRGB(214, 255, 150)
WeaponLookConfig.Forms.PlasmaDrill[4].Edge = Color3.fromRGB(96, 232, 214)

WeaponLookConfig.Fire = form(Color3.fromRGB(244, 146, 62), Color3.fromRGB(253, 218, 146), 1, 0.7, 0, Color3.fromRGB(208, 104, 52))
WeaponLookConfig.Fire.Fire = true
for _, toolId in { "Flamethrower", "LavaCannon" } do
	for _, look in WeaponLookConfig.Forms[toolId] do
		look.Fire = true
	end
end

for _, look in WeaponLookConfig.Forms.PlasmaDrill do
	look.Plasma = true
end

-- The colors of the firework's sparks, by form.
local CORAL = form(Color3.fromRGB(234, 136, 104), Color3.fromRGB(250, 206, 184), 1, 0.7, 0, Color3.fromRGB(196, 104, 84))
local GOLD = form(Color3.fromRGB(236, 180, 74), Color3.fromRGB(255, 232, 176), 1, 0.7, 0, Color3.fromRGB(180, 104, 40))
local TEAL = form(Color3.fromRGB(62, 178, 176), Color3.fromRGB(190, 238, 232), 1, 0.7, 0, Color3.fromRGB(32, 100, 126))
local BLUE = form(Color3.fromRGB(80, 136, 222), Color3.fromRGB(196, 220, 250), 1, 0.7, 0, Color3.fromRGB(44, 66, 156))
local GREEN = form(Color3.fromRGB(104, 184, 98), Color3.fromRGB(210, 240, 196), 1, 0.7, 0, Color3.fromRGB(50, 112, 70))
local VIOLET = form(Color3.fromRGB(138, 104, 204), Color3.fromRGB(216, 202, 246), 1, 0.7, 0, Color3.fromRGB(76, 54, 142))
local AMBER = form(Color3.fromRGB(236, 136, 60), Color3.fromRGB(255, 212, 164), 1, 0.7, 0, Color3.fromRGB(170, 74, 36))
WeaponLookConfig.Gold = GOLD -- what a rocket trails
WeaponLookConfig.Sparks = { { CORAL, GOLD, TEAL }, { GOLD, TEAL, CORAL, GREEN }, { TEAL, GOLD, CORAL, BLUE, GREEN }, { CORAL, AMBER, GOLD, GREEN, TEAL, BLUE, VIOLET } } :: { { Form } }

-- The paper of a rocket, by form: its cone and fins, its tube, and its three kinds of stripes.
local function paper(cone: Color3, tube: Color3, a: Color3, b: Color3, c: Color3): { Color3 }
	return { cone, tube, a, b, c }
end
local CONE, PAPER = Color3.fromRGB(214, 30, 32), Color3.fromRGB(250, 196, 72)
WeaponLookConfig.Rockets = {
	paper(CONE, PAPER, CONE, CONE, CONE),
	paper(Color3.fromRGB(22, 122, 132), Color3.fromRGB(246, 232, 206), CONE, Color3.fromRGB(22, 122, 132), CONE),
	paper(Color3.fromRGB(236, 176, 62), Color3.fromRGB(34, 44, 112), Color3.fromRGB(236, 176, 62), Color3.fromRGB(62, 178, 176), Color3.fromRGB(236, 176, 62)),
	paper(CONE, Color3.fromRGB(250, 244, 230), Color3.fromRGB(240, 134, 44), Color3.fromRGB(76, 172, 92), Color3.fromRGB(70, 104, 214)),
} :: { { Color3 } }

-- What each form is made of: the colour of its parts, by their name. Parts that a form adds carry the attributes From and Upto
-- in the model (ToolModels). What isn't listed keeps the colour it has in the model.
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
-- Pale: the light of the later zones turns yellow brass into copper.
local BRASS, SILVER, IVORY = rgb(222, 208, 170), rgb(196, 208, 226), rgb(226, 220, 206)
WeaponLookConfig.Parts = {
	Blowtorch = {
		{},
		{ Tank = rgb(24, 70, 168), Trim = BRASS },
		{ Tank = rgb(70, 50, 128), Trim = SILVER, Nozzle = BRASS, Steel = rgb(70, 70, 92) },
		{ Tank = rgb(228, 234, 244), Trim = BRASS, Nozzle = BRASS, Steel = rgb(60, 92, 150) },
	},
	Flamethrower = {
		{},
		{ Tank = rgb(196, 92, 26), Body = rgb(62, 58, 62), Bronze = BRASS, Trim = BRASS, Shroud = rgb(74, 66, 66) },
		{ Tank = rgb(58, 74, 112), Body = rgb(40, 48, 74), Bronze = SILVER, Copper = SILVER, Brass = SILVER, Trim = SILVER, Plate = rgb(52, 80, 138), Shroud = rgb(50, 56, 76) },
		{ Tank = rgb(26, 78, 180), Body = rgb(218, 220, 228), Bronze = BRASS, Copper = BRASS, Brass = BRASS, Trim = BRASS, Plate = rgb(36, 96, 196), Shroud = rgb(34, 46, 84) },
	},
	FireworkLauncher = {
		{},
		{ Barrel = rgb(156, 30, 36), Handle = rgb(134, 24, 32), Trim = BRASS, Copper = BRASS },
		{ Barrel = rgb(34, 50, 122), Handle = rgb(28, 42, 104), Trim = BRASS, Copper = BRASS, Steel = BRASS },
		{ Barrel = rgb(228, 218, 200), Handle = rgb(214, 204, 186), Trim = rgb(236, 218, 172), Copper = rgb(196, 42, 40), Steel = rgb(236, 218, 172) },
	},
	PlasmaDrill = {
		{},
		{ Shell = rgb(118, 62, 30), Trim = BRASS, Grey = rgb(120, 116, 124) },
		{ Shell = rgb(30, 74, 60), Body = rgb(52, 66, 64), Plate = rgb(40, 96, 76), Trim = SILVER, Copper = SILVER, Grey = rgb(96, 116, 112) },
		{ Shell = rgb(224, 218, 206), Body = rgb(74, 40, 58), Plate = rgb(150, 44, 66), Trim = rgb(236, 218, 172), Copper = rgb(236, 218, 172), Grey = rgb(216, 204, 170) },
	},
	StormCoil = { -- the Storm Ring
		{ Stone = rgb(56, 116, 186) },
		{ Body = rgb(30, 74, 84), Stone = rgb(44, 150, 176), Trim = SILVER },
		{ Body = rgb(26, 42, 96), Plate = rgb(70, 100, 176), Stone = rgb(48, 104, 226), Trim = SILVER },
		{ Body = rgb(222, 218, 208), Trim = BRASS, Gold = BRASS, Plate = BRASS, Stone = rgb(70, 148, 224) },
	},
	LavaCannon = {
		{},
		{ Body = rgb(96, 92, 104), Trim = BRASS },
		{ Body = rgb(56, 48, 62), Trim = rgb(150, 144, 156), Copper = rgb(150, 144, 156), Obsidian = rgb(38, 32, 44) },
		{ Body = rgb(34, 32, 42), Trim = rgb(236, 218, 172), Copper = rgb(236, 218, 172), Obsidian = rgb(28, 30, 48), Steel = rgb(236, 218, 172) },
	},
	SunfallStaff = {
		{ Body = rgb(74, 80, 94), Trim = rgb(160, 170, 186), Spike = rgb(170, 130, 80) },
		{ Body = rgb(56, 74, 112), Trim = rgb(188, 198, 214), Spike = rgb(174, 136, 86) },
		{ Body = rgb(66, 72, 94), Trim = rgb(214, 204, 182), Spike = rgb(178, 142, 94), Crystal = rgb(44, 54, 80) },
		{ Body = rgb(222, 216, 202), Trim = rgb(206, 192, 160), Spike = rgb(182, 150, 104), Crystal = rgb(38, 46, 72), Ray = rgb(214, 202, 172) },
	},
} :: { [string]: { { [string]: Color3 } } }

function WeaponLookConfig.Get(toolId: string, index: number, fallback: Color3): Form
	local forms = WeaponLookConfig.Forms[toolId]
	return if forms then forms[math.clamp(index, 1, #forms)] else form(fallback, fallback:Lerp(WHITE, 0.45), 1, 0.5, 0)
end

return WeaponLookConfig
