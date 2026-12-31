--!strict
-- PetLookConfig: how the pets look and move. The models are in ReplicatedStorage.PetModels (kept in the place): every part has
-- the attributes "Bone" (what it hangs on) and "Paint" (which colour of the coat it takes), ice and some fur also "From" and "To"
-- (the rarities that wear it), and the model has a "Pivot_<bone>" attribute for each joint. A species without a model there is still a ball.
-- Used by PetRigs (client) and PetsWorldController. Start values: tune in playtests.

export type Coat = { [string]: Color3 }

-- Long tails that flow. Fan: radians from the middle one to the outermost. Colors: at the root, half way, at the tip (or the coat's Tail, Coat and Tip). Rise: radians higher at the root. Curl: how much
-- it bends up at each piece (PetRigs has the one of the fox).
export type Tails = { Count: number, Fan: number, Length: number, Width: number, Colors: { Color3 }?, Rise: number?, Curl: { number }? }

export type Look = {
	Coat: Coat,
	EyesGlow: boolean?,
	Mist: number?, -- cold mist round the paws (1: as much as a Mythic pet has)
	Light: boolean?, -- a soft light from the ice
	Tails: Tails?, -- instead of the one tail
	MarksGlow: boolean?, -- its stripes shine
	Wisps: Color3?, -- ribbons of light round it
	Glow: Color3?, -- colour of its light and mist, if not icy blue
}

export type Species = {
	Size: number, -- scale of the model in the place
	Bones: { { string } }, -- bone, parent and, for one that turns half as far, the bone it goes with; parents first
	SitTilt: number, -- radians the body leans back when it sits, and studs (at Size 1) it goes down: the front paws stay on the ground
	SitDrop: number,
	TailUp: number, -- radians the tail is carried higher than in the model
	Tails: Tails?, -- the tail of every look that has none of its own
	TailSwing: number, -- how much running, sitting and wagging move the tail
	Pounce: number?, -- leaps this high (studs at Size 1) and lands on the ice, instead of rearing up and coming down on it with both front paws
	Idles: { string }, -- what it does now and then when it has nothing to do: Howl, Shake, Sniff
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
	-- What lies over a joint turns half as far as the joint (the third name), so that no edge opens there.
	{ "HalfNeck", "Chest", "Neck" },
	{ "HalfHead", "Neck", "Head" },
	{ "HalfFL1", "Chest", "FL1" },
	{ "HalfFR1", "Chest", "FR1" },
	{ "HalfBL1", "Rear", "BL1" },
	{ "HalfBR1", "Rear", "BR1" },
}

-- Paints not named in a coat keep the colour they have in the model (nose, pupils).
local function fur(coat: Color3, light: Color3, leg: Color3, ear: Color3, eye: Color3, back: Color3?, tail: Color3?, tip: Color3?): Coat
	local over = back or coat
	return { Coat = coat, Light = light, Leg = leg, Ear = ear, Eye = eye, Back = over, Tail = tail or over, Tip = tip or light }
end

local function marked(coat: Coat, mark: Color3): Coat
	coat.Mark = mark
	return coat
end

-- The cat's head model has a tan tint of its own. The neck takes the colour that the head really shows, so that the two go together.
local function tanned(color: Color3): Color3
	return Color3.new(color.R * 0.93, color.G * 0.855, color.B * 0.785)
end

-- A spotted cat, lighter or darker from its head to its hips. Spot: the spots, Mark: what may glow, Band and Tip: rings and end of the tail.
local function leopard(head: Color3, chest: Color3, rear: Color3, leg: Color3, light: Color3, eye: Color3, spot: Color3, mark: Color3, tail: { Color3 }): Coat
	return {
		Skull = head, Face = head, Ear = head, Head = tanned(head), Coat = chest, Waist = chest:Lerp(rear, 0.5), Rear = rear, Leg = leg, Light = light, Eye = eye, Spot = spot, Mark = mark,
		Tail = tail[1], Band = tail[2], Tip = tail[3], Bolt = mark, Back = chest:Lerp(spot, 0.14),
	}
end

local EYE = rgb(90, 205, 245)
local AMBER = rgb(214, 158, 88)

-- Hangs down behind and curls up at the end.
local LEOPARD_TAIL = { 0, -0.16, -0.16, -0.1, 0, 0.1, 0.17, 0.22, 0.26, 0.28, 0.28, 0.26 }

-- A bushy tail that hangs behind, its end a little up.
local BRUSH_TAIL = { 0, -0.04, -0.02, 0, 0.04, 0.08, 0.1, 0.12, 0.12, 0.1 }

-- How big a pet is by rarity, for every species: each step is clearly bigger than the last (on the species' Size).
PetLookConfig.RarityScale = { 0.86, 0.95, 1.05, 1.17, 1.32 }

-- LOCKED by the owner on 2026-12-31: every animal has these five levels and a golden look, in these sizes (RarityScale).
--   Common     plain, pale coat, nothing on it
--   Rare       a marked, stronger coat and the first few crystals
--   Epic       the animal at its boldest natural colours, with a mane, ruff or crest of ice
--   Legendary  a special form: its own coat, glowing eyes, a little cold mist
--   Mythic     the showpiece: a shape of its own seen from far off (nine tails), mist and a soft light
--   Golden     any level in gold; it keeps that level's shape
-- Which levels an egg gives (PetConfig ranges, EggOdds) is balancing and comes later.
PetLookConfig.Species = {
	DireWolfPup = {
		Size = 0.84,
		Bones = FOUR_LEGS,
		SitTilt = 0.6,
		SitDrop = 0.463,
		TailUp = 0.12,
		Tails = { Count = 1, Fan = 0, Length = 1, Width = 1.1, Rise = -1.25, Curl = BRUSH_TAIL },
		TailSwing = 1,
		WalkStride = 2.4,
		RunStride = 6.4,
		Idles = { "Howl", "Shake", "Sniff" },
		Looks = {
			-- Grey pup with a slightly darker back.
			{ Coat = fur(rgb(152, 157, 161), rgb(204, 208, 211), rgb(160, 165, 169), rgb(114, 118, 123), EYE, rgb(124, 129, 134)) },
			-- Dark saddle, light legs.
			{ Coat = fur(rgb(112, 120, 128), rgb(212, 220, 226), rgb(158, 168, 176), rgb(72, 78, 86), EYE, rgb(58, 64, 72)) },
			-- Charcoal with a frosted chest and legs.
			{ Coat = fur(rgb(70, 78, 86), rgb(196, 216, 226), rgb(92, 104, 114), rgb(120, 146, 160), EYE, rgb(42, 48, 55)) },
			-- Frost white under a steel saddle.
			{
				Coat = fur(rgb(186, 200, 210), rgb(226, 234, 240), rgb(158, 182, 196), rgb(104, 136, 154), rgb(110, 220, 255), rgb(84, 104, 118)),
				EyesGlow = true,
				Mist = 0.4,
			},
			-- Midnight, its paws, chest and tail tip like glacier ice.
			{
				Coat = fur(rgb(52, 67, 77), rgb(128, 184, 204), rgb(62, 92, 106), rgb(94, 150, 168), rgb(150, 236, 255), rgb(33, 43, 51)),
				EyesGlow = true,
				Mist = 1,
				Light = true,
			},
		},
		Golden = {
			Coat = rgb(176, 146, 94),
			Light = rgb(238, 224, 190),
			Leg = rgb(204, 176, 122),
			Ear = rgb(120, 94, 60),
			Eye = rgb(255, 196, 96),
			Back = rgb(118, 90, 54),
			Tail = rgb(140, 110, 68),
			Tip = rgb(238, 224, 190),
			Ice = rgb(226, 178, 100),
		},
	},
	-- Orange and white, with dark socks and ears and a tail as big as itself: nothing like the wolf. The two highest are fox spirits:
	-- white with red markings, with three and with nine tails.
	ArcticFox = {
		Size = 0.66,
		Bones = FOUR_LEGS,
		SitTilt = 0.46,
		SitDrop = 0.29,
		TailUp = 0.62,
		Tails = { Count = 1, Fan = 0, Length = 1, Width = 1.45, Rise = -0.75, Curl = BRUSH_TAIL },
		TailSwing = 0.6,
		Pounce = 1.5,
		WalkStride = 1.8,
		RunStride = 5.2,
		Idles = { "Shake", "Sniff" },
		Looks = {
			-- Pale sand.
			{ Coat = fur(rgb(212, 172, 132), rgb(238, 234, 226), rgb(128, 102, 84), rgb(120, 94, 78), AMBER, rgb(198, 156, 116)) },
			-- Apricot.
			{ Coat = fur(rgb(232, 162, 98), rgb(244, 240, 234), rgb(88, 68, 60), rgb(74, 58, 54), AMBER, rgb(218, 142, 78)) },
			-- Bright orange, nearly black socks.
			{ Coat = fur(rgb(242, 142, 64), rgb(250, 247, 242), rgb(56, 46, 48), rgb(50, 42, 44), rgb(255, 186, 80), rgb(226, 118, 44)) },
			-- Snow white with red markings, orange ears and three long tails that go from white to orange.
			{
				Coat = marked(fur(rgb(238, 236, 232), rgb(250, 248, 245), rgb(238, 232, 226), rgb(236, 140, 72), rgb(255, 186, 80)), rgb(206, 62, 46)),
				EyesGlow = true,
				Mist = 0.4,
				Tails = { Count = 3, Fan = 0.8, Length = 1.4, Width = 1.1, Colors = { rgb(240, 238, 234), rgb(246, 214, 180), rgb(232, 118, 50) } },
			},
			-- The nine-tailed fox: pearl white, deep red markings, tails that turn to the blue of deep ice.
			{
				Coat = marked(fur(rgb(232, 238, 244), rgb(250, 252, 255), rgb(214, 228, 238), rgb(188, 44, 48), rgb(130, 232, 255)), rgb(188, 34, 44)),
				EyesGlow = true,
				Mist = 1,
				Light = true,
				Tails = { Count = 9, Fan = 1.45, Length = 1.5, Width = 0.88, Colors = { rgb(238, 242, 247), rgb(190, 222, 238), rgb(26, 124, 176) } },
			},
		},
		Golden = {
			Coat = rgb(230, 194, 96),
			Light = rgb(252, 244, 214),
			Leg = rgb(150, 116, 56),
			Ear = rgb(150, 116, 56),
			Back = rgb(212, 170, 70),
			Tail = rgb(230, 194, 96),
			Tip = rgb(252, 244, 214),
			Mark = rgb(150, 104, 40),
			Eye = rgb(255, 206, 116),
			Ice = rgb(236, 198, 116),
		},
	},
	-- A snow leopard (its id is still the one of the sabertooth it was, for saves): broad, big paws, a tail as long as itself. No ice on it;
	-- what grows with the rarity is its pattern, from freckles to rings, spirals and light.
	BabySabertooth = {
		Size = 0.92,
		Bones = FOUR_LEGS,
		SitTilt = 0.5,
		SitDrop = 0.165,
		TailUp = 0.05,
		TailSwing = 0.7,
		WalkStride = 2.1,
		RunStride = 5.6,
		Idles = { "Shake", "Sniff" },
		Looks = {
			-- A dusty cub with pale freckles.
			{
				Coat = leopard(rgb(214, 204, 190), rgb(196, 176, 154), rgb(190, 170, 147), rgb(206, 190, 170), rgb(228, 216, 200), AMBER, rgb(134, 116, 100), rgb(134, 116, 100), { rgb(208, 198, 184), rgb(170, 156, 142), rgb(150, 136, 122) }),
				Tails = { Count = 1, Fan = 0, Length = 1.05, Width = 1.2, Rise = 0.1, Curl = LEOPARD_TAIL, Colors = { rgb(190, 170, 147), rgb(202, 184, 162), rgb(212, 196, 176) } },
			},
			-- Ivory with dark rosettes: the snow leopard of the mountains.
			{
				Coat = leopard(rgb(240, 236, 228), rgb(224, 207, 184), rgb(218, 199, 174), rgb(232, 218, 199), rgb(246, 239, 228), rgb(150, 190, 130), rgb(66, 56, 50), rgb(66, 56, 50), { rgb(230, 223, 210), rgb(66, 56, 50), rgb(46, 40, 38) }),
				Tails = { Count = 1, Fan = 0, Length = 1.15, Width = 1.2, Rise = 0.1, Curl = LEOPARD_TAIL, Colors = { rgb(218, 199, 174), rgb(228, 212, 190), rgb(238, 226, 208) } },
			},
			-- The storm: ice blue and black, burning blue eyes, and now and then a spark runs over its back.
			{
				Coat = leopard(rgb(196, 230, 255), rgb(180, 206, 228), rgb(166, 200, 230), rgb(214, 232, 246), rgb(238, 247, 253), rgb(60, 170, 255), rgb(20, 28, 40), rgb(120, 205, 255), { rgb(178, 210, 236), rgb(20, 28, 40), rgb(16, 22, 32) }),
				Tails = { Count = 1, Fan = 0, Length = 1.25, Width = 1.2, Rise = 0.1, Curl = LEOPARD_TAIL, Colors = { rgb(170, 204, 232), rgb(188, 216, 238), rgb(210, 230, 246) } },
				EyesGlow = true,
				Mist = 0.25,
			},
			-- The spirit: one pearl white from nose to hips, blue rings and spirals that shine, a tail that turns lilac.
			{
				Coat = leopard(rgb(214, 230, 255), rgb(200, 201, 208), rgb(210, 212, 222), rgb(190, 198, 212), rgb(226, 228, 235), rgb(225, 246, 255), rgb(24, 58, 96), rgb(28, 122, 226), { rgb(236, 243, 250), rgb(26, 36, 62), rgb(18, 24, 40) }),
				Tails = { Count = 1, Fan = 0, Length = 1.45, Width = 1.2, Rise = 0.1, Curl = LEOPARD_TAIL, Colors = { rgb(210, 212, 222), rgb(212, 202, 230), rgb(204, 174, 228) } },
				EyesGlow = true,
				MarksGlow = true,
				Mist = 0.5,
			},
			-- Deep sapphire (the dire wolf's Mythic is grey), its spots alight, ribbons of light round it.
			{
				Coat = leopard(rgb(44, 98, 172), rgb(34, 82, 154), rgb(26, 66, 134), rgb(38, 88, 160), rgb(96, 150, 208), rgb(170, 244, 255), rgb(8, 20, 48), rgb(110, 228, 255), { rgb(28, 72, 142), rgb(8, 20, 48), rgb(10, 24, 54) }),
				Tails = { Count = 1, Fan = 0, Length = 1.6, Width = 1.2, Rise = 0.1, Curl = LEOPARD_TAIL, Colors = { rgb(26, 66, 134), rgb(34, 84, 156), rgb(52, 114, 186) } },
				EyesGlow = true,
				MarksGlow = true,
				Mist = 1,
				Light = true,
				Glow = rgb(96, 214, 255),
				Wisps = rgb(120, 228, 255),
			},
		},
		Golden = {
			Skull = rgb(240, 206, 116),
			Head = rgb(224, 178, 92),
			Face = rgb(234, 198, 104),
			Ear = rgb(222, 180, 82),
			Coat = rgb(226, 186, 88),
			Waist = rgb(222, 180, 82),
			Back = rgb(204, 156, 62),
			Rear = rgb(218, 174, 76),
			Light = rgb(254, 246, 218),
			Leg = rgb(240, 214, 142),
			Spot = rgb(140, 94, 32),
			Mark = rgb(255, 238, 178),
			Bolt = rgb(255, 238, 178),
			Tail = rgb(226, 186, 88),
			Band = rgb(140, 94, 32),
			Tip = rgb(150, 104, 38),
			Eye = rgb(255, 206, 116),
		},
	},
} :: { [string]: Species }

-- Getting about, for every pet.
PetLookConfig.Walk = {
	StopDistance = 0.8,
	Chase = 3, -- studs per second for each stud of distance
	-- Coming after you they don't hurry: at a trot, a bit slower than you go, and faster only when they are far behind.
	MinTop = 8.5, -- studs per second
	TopFactor = 0.85, -- of your speed
	HurryFrom = 60, -- studs from you, and this much faster for each stud more
	Hurry = 0.25,
	Accelerate = 5,
	Turn = 7,
	RunFrom = 7, -- studs per second: from a walk ...
	RunFull = 17, -- ... to a full run
	SitAfter = 7, -- seconds of rest
	Reach = 1.7, -- studs from the ice it works on, and this much more at Size 1:
	ReachSize = 1.5,
	TooFar = 130, -- farther from you than this they appear near you
	GiveUpAfter = 3, -- seconds without coming nearer; then they go straight through
	RayEvery = 0.12, -- seconds between looks at the ground
}

-- With no ice to melt a pet does as it likes: it walks to a spot that takes its fancy, stays a while, goes on. It never keeps a place
-- beside you: only when you have gone too far does it notice, after a moment, and come running to somewhere near you.
PetLookConfig.Roam = {
	Near = 6, -- studs from you: where it picks its spots
	Far = 26,
	Step = 6, -- at least so far from where it stands
	Apart = 5, -- and from other pets' spots
	Leash = NumberRange.new(34, 46), -- each pet has its own
	Notice = NumberRange.new(0.3, 1.3), -- seconds until it sees that you have gone
	Catch = NumberRange.new(7, 16), -- studs from you where it comes to
	Ahead = 0.6, -- share of the spots on the side you look to when it picks them, so that you see something of it
	Pace = NumberRange.new(3.2, 6), -- studs per second
	Dash = 0.18, -- share of the ways it runs instead
	DashPace = 13,
	Stay = NumberRange.new(2, 8), -- seconds at a spot
	Nap = 0.2, -- share of the stays that are long
	NapStay = NumberRange.new(14, 28),
	Meet = 0.2, -- share of the spots beside another pet
	Watch = 0.35, -- share of the stays in which it looks at you for a moment
	Drop = 14, -- studs higher or lower than you at most
}

-- Legs and body. A paw stays where it is on the ground for a share of each step, then swings on.
PetLookConfig.Gait = {
	WalkDuty = 0.6,
	RunDuty = 0.27,
	TrotAt = 0.4, -- how far from walk (0) to run (1) the legs go in crossed pairs
	WalkLift = 0.3, -- studs at Size 1
	RunLift = 0.55,
	IdleEvery = NumberRange.new(7, 18), -- seconds of rest between two idles
}

-- A pet strikes at the ice it melts: three thin strokes, one more for Legendary, two for Mythic.
PetLookConfig.Strike = {
	Seconds = 0.78, -- crouch, rear up, slam down, settle
	Lands = 0.52, -- share of it after which the paws hit the ice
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
