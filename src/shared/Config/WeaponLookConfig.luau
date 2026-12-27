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
	-- Blue fire can't be seen in front of blue ice: only the hard jet at the nozzle turns blue, then violet (Jet, below).
	Flamethrower = {
		form(Color3.fromRGB(244, 126, 40), Color3.fromRGB(248, 194, 104), 1, 0.7, 8, Color3.fromRGB(232, 104, 40)),
		form(Color3.fromRGB(246, 152, 50), Color3.fromRGB(250, 206, 120), 1.12, 0.8, 24, Color3.fromRGB(236, 118, 44)),
		form(Color3.fromRGB(250, 158, 54), Color3.fromRGB(255, 228, 172), 1.24, 0.9, 30, Color3.fromRGB(234, 96, 42)),
		form(Color3.fromRGB(250, 136, 82), Color3.fromRGB(255, 236, 214), 1.36, 0.9, 40, Color3.fromRGB(196, 62, 104)),
	},
	-- Stays violet: blue plasma is only a grey cloud in front of blue ice.
	PlasmaDrill = {
		form(Color3.fromRGB(120, 78, 190), Color3.fromRGB(196, 170, 236), 1, 0.6, 0, Color3.fromRGB(66, 40, 128)),
		form(Color3.fromRGB(134, 92, 206), Color3.fromRGB(222, 204, 250), 1.1, 0.7, 0, Color3.fromRGB(72, 44, 142)),
		form(Color3.fromRGB(156, 88, 206), Color3.fromRGB(236, 206, 250), 1.2, 0.8, 0, Color3.fromRGB(84, 40, 140)),
		form(Color3.fromRGB(190, 92, 196), Color3.fromRGB(250, 224, 246), 1.3, 0.9, 0, Color3.fromRGB(104, 40, 136)),
	},
	StormCoil = {
		form(Color3.fromRGB(84, 156, 220), Color3.fromRGB(204, 230, 250), 1, 0.7, 0),
		form(Color3.fromRGB(70, 172, 214), Color3.fromRGB(208, 240, 248), 1.1, 0.8, 0),
		form(Color3.fromRGB(114, 132, 228), Color3.fromRGB(214, 220, 252), 1.2, 0.8, 0),
		form(Color3.fromRGB(226, 190, 104), Color3.fromRGB(255, 244, 214), 1.3, 0.8, 0),
	},
	LavaCannon = {
		form(Color3.fromRGB(236, 150, 66), Color3.fromRGB(250, 206, 128), 1, 0.8, 0, Color3.fromRGB(204, 122, 58)),
		form(Color3.fromRGB(240, 158, 70), Color3.fromRGB(252, 214, 138), 1.1, 0.8, 0, Color3.fromRGB(210, 128, 60)),
		form(Color3.fromRGB(243, 168, 78), Color3.fromRGB(253, 222, 152), 1.2, 0.9, 0, Color3.fromRGB(216, 136, 64)),
		form(Color3.fromRGB(247, 186, 96), Color3.fromRGB(254, 236, 188), 1.3, 0.9, 0, Color3.fromRGB(222, 148, 72)),
	},
	SunfallStaff = {
		form(Color3.fromRGB(236, 166, 84), Color3.fromRGB(250, 220, 156), 1, 0.8, 0, Color3.fromRGB(206, 122, 66)),
		form(Color3.fromRGB(240, 180, 96), Color3.fromRGB(252, 228, 168), 1.1, 0.9, 0, Color3.fromRGB(212, 130, 70)),
		form(Color3.fromRGB(244, 194, 112), Color3.fromRGB(253, 236, 186), 1.2, 0.9, 0, Color3.fromRGB(218, 142, 78)),
		form(Color3.fromRGB(247, 210, 142), Color3.fromRGB(254, 244, 214), 1.3, 1, 0, Color3.fromRGB(222, 156, 92)),
	},
} :: { [string]: { Form } }

-- Plain fire: the rocket's flame, Thermite.
WeaponLookConfig.Forms.Flamethrower[3].Jet = Color3.fromRGB(70, 120, 255)
WeaponLookConfig.Forms.Flamethrower[4].Jet = Color3.fromRGB(150, 70, 240)

WeaponLookConfig.Fire = form(Color3.fromRGB(244, 146, 62), Color3.fromRGB(253, 218, 146), 1, 0.7, 0, Color3.fromRGB(208, 104, 52))

-- The colors of the firework's sparks, by form.
local CORAL = form(Color3.fromRGB(234, 136, 104), Color3.fromRGB(250, 206, 184), 1, 0.7, 0, Color3.fromRGB(196, 104, 84))
local GOLD = form(Color3.fromRGB(236, 180, 74), Color3.fromRGB(255, 232, 176), 1, 0.7, 0, Color3.fromRGB(180, 104, 40))
local TEAL = form(Color3.fromRGB(62, 178, 176), Color3.fromRGB(190, 238, 232), 1, 0.7, 0, Color3.fromRGB(32, 100, 126))
local BLUE = form(Color3.fromRGB(80, 136, 222), Color3.fromRGB(196, 220, 250), 1, 0.7, 0, Color3.fromRGB(44, 66, 156))
local GREEN = form(Color3.fromRGB(104, 184, 98), Color3.fromRGB(210, 240, 196), 1, 0.7, 0, Color3.fromRGB(50, 112, 70))
local VIOLET = form(Color3.fromRGB(138, 104, 204), Color3.fromRGB(216, 202, 246), 1, 0.7, 0, Color3.fromRGB(76, 54, 142))
local AMBER = form(Color3.fromRGB(236, 136, 60), Color3.fromRGB(255, 212, 164), 1, 0.7, 0, Color3.fromRGB(170, 74, 36))
WeaponLookConfig.Sparks = { { CORAL }, { CORAL, GOLD }, { TEAL, GOLD, CORAL }, { CORAL, AMBER, GOLD, GREEN, TEAL, BLUE, VIOLET } } :: { { Form } }

function WeaponLookConfig.Get(toolId: string, index: number, fallback: Color3): Form
	local forms = WeaponLookConfig.Forms[toolId]
	return if forms then forms[math.clamp(index, 1, #forms)] else form(fallback, fallback:Lerp(WHITE, 0.45), 1, 0.5, 0)
end

return WeaponLookConfig
