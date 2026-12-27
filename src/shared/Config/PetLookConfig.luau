--!strict
-- PetLookConfig: how the pets look and move. The models are in ReplicatedStorage.PetModels (kept in the place): every part has
-- the attributes "Bone" (what it hangs on) and "Paint" (which colour of the coat it takes), ice also "From" and "To" (the
-- rarities that wear it), and the model has a "Pivot_<bone>" attribute for each joint. A species without a model there is still a ball.
-- Used by PetRigs (client) and PetsWorldController. Start values: tune in playtests.

export type Coat = { [string]: Color3 }

export type Look = {
	Coat: Coat,
	Scale: number, -- on the species' Size
	EyesGlow: boolean?,
	Mist: boolean?, -- cold mist round the paws, and a soft light from the ice
}

export type Species = {
	Size: number, -- scale of the model in the place
	Bones: { { string } }, -- bone, parent; parents first
	SitTilt: number, -- radians the body leans back when it sits, and studs (at Size 1) it goes down: the front paws stay on the ground
	SitDrop: number,
	TailUp: number, -- radians the tail is carried higher than in the model
	TailSwing: number, -- how much running, sitting and wagging move the tail
	Pounce: number?, -- leaps this high (studs at Size 1) and lands on the ice, instead of a swipe with the paw
	WalkStride: number, -- studs per step cycle at Size 1
	RunStride: number,
	Looks: { Look }, -- by rarity index
	Golden: Coat,
}

local rgb = Color3.fromRGB
local PetLookConfig = {}

-- Four legs with four joints each, a spine in two, neck, head, jaw, ears and a tail in three.
local FOUR_LEGS = {
	{ "Body", "" },
	{ "Chest", "Body" },
	{ "Rear", "Body" },
	{ "Neck", "Chest" },
	{ "Head", "Neck" },
	{ "Jaw", "Head" },
	{ "EarL", "Head" },
	{ "EarR", "Head" },
	{ "Tail1", "Rear" },
	{ "Tail2", "Tail1" },
	{ "Tail3", "Tail2" },
	{ "FL1", "Chest" },
	{ "FL2", "FL1" },
	{ "FL3", "FL2" },
	{ "FL4", "FL3" },
	{ "FR1", "Chest" },
	{ "FR2", "FR1" },
	{ "FR3", "FR2" },
	{ "FR4", "FR3" },
	{ "BL1", "Rear" },
	{ "BL2", "BL1" },
	{ "BL3", "BL2" },
	{ "BL4", "BL3" },
	{ "BR1", "Rear" },
	{ "BR2", "BR1" },
	{ "BR3", "BR2" },
	{ "BR4", "BR3" },
}

-- Paints not named in a coat keep the colour they have in the model (nose, pupils).
local function fur(coat: Color3, light: Color3, leg: Color3, ear: Color3, eye: Color3): Coat
	return { Coat = coat, Light = light, Leg = leg, Ear = ear, Eye = eye }
end

local EYE = rgb(90, 205, 245)
local AMBER = rgb(214, 158, 88)

PetLookConfig.Species = {
	DireWolfPup = {
		Size = 0.74,
		Bones = FOUR_LEGS,
		SitTilt = 0.6,
		SitDrop = 0.463,
		TailUp = 0,
		TailSwing = 1,
		WalkStride = 2.7,
		RunStride = 6.6,
		Looks = {
			{ Scale = 0.9, Coat = fur(rgb(112, 124, 142), rgb(196, 208, 220), rgb(112, 124, 142), rgb(136, 148, 166), EYE) },
			{ Scale = 0.94, Coat = fur(rgb(98, 110, 126), rgb(198, 214, 230), rgb(98, 110, 126), rgb(124, 140, 164), EYE) },
			{ Scale = 1, Coat = fur(rgb(88, 106, 122), rgb(204, 220, 230), rgb(88, 106, 122), rgb(120, 142, 160), EYE) },
			-- Frost climbs up the legs.
			{ Scale = 1.06, Coat = fur(rgb(72, 94, 114), rgb(212, 230, 244), rgb(156, 188, 214), rgb(128, 160, 192), EYE) },
			{
				Scale = 1.12,
				Coat = fur(rgb(42, 56, 72), rgb(134, 172, 204), rgb(74, 112, 144), rgb(66, 100, 128), rgb(150, 232, 255)),
				EyesGlow = true,
				Mist = true,
			},
		},
		Golden = {
			Coat = rgb(166, 138, 90),
			Light = rgb(236, 220, 184),
			Leg = rgb(198, 170, 116),
			Ear = rgb(130, 104, 68),
			Eye = rgb(255, 196, 96),
			Ice = rgb(222, 172, 96),
		},
	},
	-- Snow white, except the plain one in its grey-blue summer coat and the Mythic one. Its ice sits on the tail.
	ArcticFox = {
		Size = 0.63,
		Bones = FOUR_LEGS,
		SitTilt = 0.46,
		SitDrop = 0.29,
		TailUp = 0.5,
		TailSwing = 0.6,
		Pounce = 1.5,
		WalkStride = 1.9,
		RunStride = 5.2,
		Looks = {
			{ Scale = 0.9, Coat = fur(rgb(150, 164, 168), rgb(216, 224, 228), rgb(116, 130, 134), rgb(116, 130, 134), AMBER) },
			-- White, with frost-blue legs and ears.
			{ Scale = 0.95, Coat = fur(rgb(192, 204, 212), rgb(222, 230, 236), rgb(178, 198, 210), rgb(158, 184, 198), AMBER) },
			{ Scale = 1, Coat = fur(rgb(196, 210, 220), rgb(226, 234, 240), rgb(150, 182, 200), rgb(128, 166, 188), AMBER) },
			{ Scale = 1.06, Coat = fur(rgb(200, 215, 226), rgb(184, 214, 230), rgb(116, 160, 184), rgb(100, 148, 174), EYE) },
			-- Night teal, with light paws, chest and tail tip.
			{
				Scale = 1.12,
				Coat = fur(rgb(44, 72, 84), rgb(166, 214, 222), rgb(28, 48, 58), rgb(96, 160, 172), rgb(164, 244, 236)),
				EyesGlow = true,
				Mist = true,
			},
		},
		Golden = {
			Coat = rgb(190, 160, 108),
			Light = rgb(244, 232, 204),
			Leg = rgb(112, 84, 54),
			Ear = rgb(112, 84, 54),
			Eye = rgb(255, 206, 116),
			Ice = rgb(230, 184, 108),
		},
	},
} :: { [string]: Species }

-- Following the owner, for pets that walk.
PetLookConfig.Walk = {
	StartDistance = 3.6, -- studs from their place before they get up and go
	StopDistance = 0.8,
	Chase = 3, -- studs per second for each stud of distance
	MinTop = 13, -- top speed at least this, and this much more than the owner's
	TopFactor = 1.35,
	Lead = 0.3, -- seconds of the owner's movement they run ahead of
	Accelerate = 7,
	Turn = 9,
	RunFrom = 7, -- studs per second: from a walk ...
	RunFull = 17, -- ... to a full run
	SitAfter = 7, -- seconds of rest
	-- Places round the owner, the best first: X to the side (0: in a row across), Y ahead, Z more to the side for each further pair.
	-- Below 0: the other side, when ice fills this one.
	Places = { Vector3.new(0, -4.6, 0), Vector3.new(4, 0, 2), Vector3.new(4, 5, 2), Vector3.new(-4, 0, -2), Vector3.new(-4, 5, -2) },
	OwnPlaces = { Vector3.new(5, 10, 2), Vector3.new(5, 5.5, 2), Vector3.new(4.5, 1.5, 2), Vector3.new(0, -4.6, 0), Vector3.new(-4.5, 1.5, -2) }, -- in first person
	KeepPlace = 1.5, -- seconds
	Spread = 3.6,
	Reach = 2.6, -- studs from the ice it works on
	TooFar = 130, -- farther from their place than this they appear there
	GiveUpAfter = 3, -- seconds without coming nearer; then they go straight through
	RayEvery = 0.12, -- seconds between looks at the ground
}

-- A pet strikes at the ice it melts: three thin strokes.
PetLookConfig.Strike = {
	Seconds = 0.4, -- of the swipe
	PounceSeconds = 0.62,
	PounceLands = 0.62, -- share of the leap after which it hits the ice
	Color = rgb(255, 196, 128),
	Length = 1.5,
	Width = 0.05,
	Fade = 0.3,
	Range = 90, -- studs from the camera; farther strokes are not drawn
}

PetLookConfig.NearDistance = 70 -- beyond it pets are posed every third frame

return PetLookConfig
