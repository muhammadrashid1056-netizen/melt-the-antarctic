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
	Threads: Color3?, -- fine light along its wings, which leave some of it behind in the air
	Glow: Color3?, -- colour of its light and mist, if not icy blue
	Embers: Color3?, -- small embers that rise from its back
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
	Flies: number?, -- flies this high (studs at Size 1) when it moves or works, and lands to rest
	Slides: boolean?, -- waddles, and when it is in a hurry slides on its belly; has several ways to go at the ice (PetLookConfig.Moves)
	Crawls: boolean?, -- low on four bent legs, its spine winding from side to side; climbs up the ice it melts
	Gallop: number?, -- 1: gallops at full speed; less for a heavy animal, which only trots faster
	Nod: number?, -- how far the head goes up and down when it howls or sniffs (1: a wolf). A trunk does the rest
	Idles: { string }, -- what it does now and then when it has nothing to do: Howl, Shake, Sniff; an owl Stretch, Swivel; a gecko Lick, PushUp, Tail; a penguin Flap, Preen, Call
	WalkStride: number, -- studs per step cycle at Size 1
	RunStride: number,
	Looks: { Look }, -- by rarity index
	Golden: Coat, -- the one golden form: the shape of the highest look
	GoldenSmooth: boolean?, -- in gold it wears neither the ice nor the hard tufts of its high looks
	Aura: Vector3, -- how far its golden light goes round it: sideways, up and along it, studs at Size 1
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

-- The mammoth's trunk hangs on its head, piece by piece.
local WITH_TRUNK = table.clone(FOUR_LEGS)
for i = 1, 6 do
	table.insert(WITH_TRUNK, { `Trunk{i}`, if i == 1 then "Head" else `Trunk{i - 1}` })
end

-- An owl: every flight feather (W, from the body out, and V, its soft outer half), tail feather (T) and piece of the long plumes (Q) turns by itself.
local OWL = { { "Body", "" }, { "Head", "Body" }, { "LegL1", "Body" }, { "LegL2", "LegL1" }, { "LegR1", "Body" }, { "LegR2", "LegR1" } }
for i = 1, 9 do
	table.insert(OWL, { `WL{i}`, "Body" })
	table.insert(OWL, { `WR{i}`, "Body" })
	table.insert(OWL, { `VL{i}`, `WL{i}` })
	table.insert(OWL, { `VR{i}`, `WR{i}` })
end
for i = 1, 5 do
	table.insert(OWL, { `T{i}`, "Body" })
end
for n = 1, 3 do
	for k = 1, 5 do
		table.insert(OWL, { `Q{n}{k}`, if k == 1 then "Body" else `Q{n}{k - 1}` })
	end
end

-- A gecko: a winding spine, a tail in seven, legs in three, a tongue, and a frill that only the highest one wears.
local GECKO = { { "Body", "" }, { "Chest", "Body" }, { "Rear", "Body" }, { "Neck", "Chest" }, { "Head", "Neck" }, { "Jaw", "Head" }, { "Tongue1", "Head" }, { "Tongue2", "Tongue1" }, { "FrillL", "Head" }, { "FrillR", "Head" } }
for i = 1, 7 do
	table.insert(GECKO, { `Tail{i}`, if i == 1 then "Rear" else `Tail{i - 1}` })
end
for _, id in { "FL", "FR", "BL", "BR" } do
	table.insert(GECKO, { `{id}1`, if id:sub(1, 1) == "F" then "Chest" else "Rear" })
	table.insert(GECKO, { `{id}2`, `{id}1` })
	table.insert(GECKO, { `{id}3`, `{id}2` })
end

-- A penguin: flippers in three (Fl), feet that stand by themselves, plumes over the eyes, and a mantle of three columns (K) for the highest.
local PENGUIN = { { "Body", "" }, { "Chest", "Body" }, { "Neck", "Chest" }, { "Head", "Neck" }, { "Jaw", "Head" }, { "Tail", "Body" }, { "FootL", "" }, { "FootR", "" } }
for _, s in { "L", "R" } do
	for i = 1, 3 do
		table.insert(PENGUIN, { `Fl{s}{i}`, if i == 1 then "Chest" else `Fl{s}{i - 1}` })
		table.insert(PENGUIN, { `Crest{s}{i}`, if i == 1 then "Head" else `Crest{s}{i - 1}` })
	end
end
for c = 1, 3 do
	for r = 1, 4 do
		table.insert(PENGUIN, { `K{c}{r}`, if r == 1 then "Chest" else `K{c}{r - 1}` })
	end
end

-- The spread wing in the model, from the body out (PetOwl sculpts it, PetRigs folds it). Lean and Feather: degrees below straight out,
-- of the wing's edge and of the feather on it.
PetLookConfig.Wing = {
	Step = { 0.2, 0.25, 0.27, 0.27, 0.25, 0.23, 0.21, 0.19, 0.1 },
	Lean = { -14, -18, -16, -8, 4, 14, 22, 30, 36 },
	Feather = { 92, 92, 90, 87, 80, 68, 55, 41, 28 },
	TailFan = 13, -- degrees between two tail feathers
	Beat = 8, -- radians per second
	Lag = 1.15, -- radians of the beat that the end of the wing comes after its root
	Glide = 0.55, -- share of a fast flight without beating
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

-- A mammoth. Lock and LockTip: its long fur, from the skin to the ends; Dark: under the belly, in folds.
local function shaggy(coat: Color3, dark: Color3, lock: Color3, tip: Color3, face: Color3, eye: Color3, tusk: Color3, extra: Coat?): Coat
	local all: Coat = {
		Coat = coat, Dark = dark, Lock = lock, LockTip = tip, Face = face, Trunk = coat:Lerp(face, 0.5), Ear = coat:Lerp(dark, 0.3), Leg = coat:Lerp(dark, 0.25), Nail = tusk:Lerp(dark, 0.25), Eye = eye, Lid = coat:Lerp(dark, 0.2),
		Tusk = tusk, TuskRoot = tusk:Lerp(dark, 0.45), TuskTip = tusk:Lerp(Color3.new(1, 1, 1), 0.35),
	}
	for name, color in extra or {} do
		all[name] = color
	end
	return all
end

-- An owl. Flight, FlightMid, FlightTip: along its wing feathers; Bar and Fleck: across them and on its chest; Rim and Face: round its eyes.
local function owl(coat: Color3, back: Color3, light: Color3, flight: { Color3 }, bar: Color3, face: Color3, eye: Color3, beak: Color3, extra: Coat?): Coat
	local all: Coat = {
		Coat = coat, Back = back, Light = light, Wing = back, Covert = coat, Flight = flight[1], FlightMid = flight[2], FlightTip = flight[3], Bar = bar, Fleck = light:Lerp(bar, 0.6),
		Face = face, Rim = coat:Lerp(bar, 0.6), Brow = light, TuftTip = bar, Lid = coat:Lerp(bar, 0.25), Eye = eye, Beak = beak, Toe = beak:Lerp(light, 0.4), Claw = rgb(38, 36, 38), Plume = flight[2], PlumeTip = flight[3],
	}
	for name, color in extra or {} do
		all[name] = color
	end
	return all
end

-- A gecko. Back, Coat, Light: from above to below; Band: its bands, rings or stripes; Spot: its marks; Pad: the ends of its toes.
local function gecko(back: Color3, coat: Color3, light: Color3, band: Color3, spot: Color3, tail: Color3, eye: Color3, extra: Coat?): Coat
	local all: Coat = {
		Back = back, Coat = coat, Light = light, Band = band, Spot = spot, Tail = tail, Eye = eye, Head = coat, Leg = back:Lerp(coat, 0.5), Toe = coat, Pad = coat:Lerp(light, 0.7),
		Lid = back, Mouth = back:Lerp(rgb(20, 20, 20), 0.65), Tongue = rgb(226, 128, 136), Crest = back, CrestTip = light, Mark = light,
	}
	for name, color in extra or {} do
		all[name] = color
	end
	return all
end

-- A penguin. Sheen: the ends of its back feathers; Chest: the upper part of its white front; Line: between back and front; Rim: round its eyes.
local function penguin(back: Color3, sheen: Color3, light: Color3, head: Color3, beak: Color3, foot: Color3, eye: Color3, extra: Coat?): Coat
	local all: Coat = {
		Back = back, Sheen = sheen, Light = light, Chest = light, Head = head, Ear = light, Line = back, FlipperTip = back, Beak = beak, BeakTip = beak:Lerp(rgb(20, 20, 22), 0.6), BeakStripe = beak, Foot = foot, Web = foot:Lerp(back, 0.25), Claw = rgb(44, 42, 44),
		Eye = eye, Rim = rgb(20, 20, 22), Lid = head, Crest = light, CrestTip = light, Mantle = back, MantleTip = sheen, Mark = light,
	}
	for name, color in extra or {} do
		all[name] = color
	end
	return all
end

local EYE = rgb(90, 205, 245)
local AMBER = rgb(214, 158, 88)

-- Hangs down behind and curls up at the end.
local LEOPARD_TAIL = { 0, -0.16, -0.16, -0.1, 0, 0.1, 0.17, 0.22, 0.26, 0.28, 0.28, 0.26 }

-- A bushy tail that hangs behind, its end a little up.
local BRUSH_TAIL = { 0, -0.04, -0.02, 0, 0.04, 0.08, 0.1, 0.12, 0.12, 0.1 }

-- How big a pet is by rarity, for every species: each step is clearly bigger than the last (on the species' Size).
PetLookConfig.RarityScale = { 0.86, 0.95, 1.05, 1.17, 1.32 }
PetLookConfig.GoldenScale = 1.42 -- the last step, over Mythic

function PetLookConfig.GetScale(rarity: number, golden: boolean): number
	return if golden then PetLookConfig.GoldenScale else PetLookConfig.RarityScale[math.clamp(rarity, 1, #PetLookConfig.RarityScale)]
end

-- The light round every golden pet. Fine lines, no big flashes; the ribbons and motes are gone in Low Performance.
PetLookConfig.Aura = {
	Color = rgb(255, 176, 54),
	Pale = rgb(255, 212, 116),
	LightColor = rgb(255, 222, 160),
	Neon = rgb(190, 140, 84), -- its glowing markings are toned down by this, or they turn plain yellow
	Light = 0.6, -- brightness and studs of its light on the ground
	Range = 9,
	Ribbons = 2, -- run round it on tilted rings
	Turn = 1.5, -- radians per second
	Width = 0.07, -- studs at Size 1
	Tail = 0.95, -- seconds a ribbon is long
	Motes = 8, -- a second
	Glow = 0.85, -- transparency of the soft shine round it
}

-- LOCKED by the owner on 2026-12-31: every animal has these five levels and a golden look, in these sizes (RarityScale).
--   Common     plain, pale coat, nothing on it
--   Rare       a marked, stronger coat and the first few crystals
--   Epic       the animal at its boldest natural colours, with a mane, ruff or crest of ice
--   Legendary  a special form: its own coat, glowing eyes, a little cold mist
--   Mythic     the showpiece: a shape of its own seen from far off (nine tails), mist and a soft light
--   Golden     the one last rarity, over Mythic (owner, 2027-01-01): the Mythic shape in gold, its markings alight, an aura round it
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
		-- Smooth, with a pale chest and legs under a deep golden back; suns and flames of light on its shoulders and hips.
		GoldenSmooth = true,
		Aura = Vector3.new(1.35, 1.5, 1.9),
		Golden = {
			Coat = rgb(242, 182, 90),
			Light = rgb(255, 250, 236),
			Leg = rgb(255, 228, 176),
			Ear = rgb(176, 124, 44),
			Eye = rgb(255, 214, 130),
			Back = rgb(208, 138, 46),
			Tail = rgb(230, 162, 68),
			Tip = rgb(255, 250, 236),
			Mark = rgb(255, 236, 184),
			Ice = rgb(255, 236, 184),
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
		-- White gold, its nine tails turning to deep gold.
		Aura = Vector3.new(1.1, 1.2, 1.6),
		Golden = {
			Coat = rgb(252, 234, 190),
			Light = rgb(255, 252, 242),
			Leg = rgb(198, 144, 54),
			Ear = rgb(206, 152, 60),
			Back = rgb(238, 204, 130),
			Tail = rgb(255, 244, 214),
			TailMid = rgb(246, 212, 134),
			Tip = rgb(204, 144, 44),
			Mark = rgb(255, 214, 120),
			Eye = rgb(255, 214, 130),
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
		Aura = Vector3.new(1.25, 1.2, 1.8),
		Golden = {
			Skull = rgb(252, 210, 118),
			Head = rgb(234, 180, 93),
			Face = rgb(252, 210, 118),
			Ear = rgb(214, 164, 74),
			Coat = rgb(230, 186, 100),
			Waist = rgb(226, 180, 92),
			Back = rgb(196, 142, 54),
			Rear = rgb(220, 172, 82),
			Light = rgb(255, 250, 236),
			Leg = rgb(248, 228, 176),
			Spot = rgb(150, 102, 34),
			Mark = rgb(255, 236, 184),
			Bolt = rgb(255, 236, 184),
			Tail = rgb(222, 174, 86),
			Band = rgb(150, 102, 34),
			Tip = rgb(255, 250, 236),
			Eye = rgb(255, 214, 130),
		},
	},
	-- Warm and dark, nothing icy: what grows with the rarity is its fur and its tusks. The Legendary is the old one of the forest, with moss on
	-- its back; the Mythic carries a fire along its spine and has four tusks. The colours are baked into its skins (docs/tools/README.md).
	BabyMammoth = {
		Size = 1.07,
		Bones = WITH_TRUNK,
		SitTilt = 0.42,
		SitDrop = 0.3,
		TailUp = 0,
		TailSwing = 0.35,
		Gallop = 0.5,
		Nod = 0.35,
		WalkStride = 2.3,
		RunStride = 6,
		Idles = { "Howl", "Shake", "Sniff" },
		Looks = {
			-- A dusty calf, its tusks just coming.
			{ Coat = shaggy(rgb(158, 136, 114), rgb(104, 88, 74), rgb(146, 122, 98), rgb(184, 162, 136), rgb(176, 156, 134), AMBER, rgb(236, 224, 200)) },
			-- Cocoa.
			{ Coat = shaggy(rgb(114, 91, 71), rgb(66, 52, 42), rgb(98, 77, 58), rgb(160, 131, 98), rgb(144, 119, 96), AMBER, rgb(238, 226, 200)) },
			-- Nearly black brown, the ends of its long fur like dry grass.
			{ Coat = shaggy(rgb(66, 55, 46), rgb(35, 29, 25), rgb(55, 45, 37), rgb(180, 150, 104), rgb(102, 86, 71), rgb(255, 190, 90), rgb(242, 230, 204)) },
			-- The old one: bark brown under moss, rings of amber light in its tusks.
			{
				Coat = shaggy(rgb(86, 76, 58), rgb(42, 40, 30), rgb(70, 66, 44), rgb(126, 128, 72), rgb(128, 114, 88), rgb(236, 158, 74), rgb(222, 208, 174), { Moss = rgb(66, 88, 40), MossTip = rgb(148, 174, 80), Mark = rgb(226, 172, 112) }),
				EyesGlow = true,
				MarksGlow = true,
				Mist = 0.35,
				Glow = rgb(214, 216, 150),
			},
			-- The hearth: coal black, fire along its spine and in the ends of its fur and tusks.
			{
				Coat = shaggy(rgb(52, 51, 54), rgb(26, 25, 28), rgb(42, 41, 44), rgb(84, 74, 68), rgb(78, 74, 74), rgb(240, 150, 66), rgb(206, 186, 160), { TuskTip = rgb(84, 48, 34), Smoulder = rgb(168, 88, 48), Ember = rgb(176, 84, 50), Flame = rgb(255, 188, 124), Mark = rgb(255, 160, 60) }),
				EyesGlow = true,
				MarksGlow = true,
				Mist = 0.6,
				Light = true,
				Glow = rgb(255, 168, 92),
				Embers = rgb(255, 160, 70),
			},
		},
		Aura = Vector3.new(1.7, 1.7, 2),
		Golden = shaggy(rgb(234, 168, 76), rgb(164, 106, 38), rgb(216, 146, 52), rgb(255, 234, 178), rgb(255, 220, 156), rgb(255, 214, 130), rgb(255, 250, 238), {
			Moss = rgb(214, 168, 74), MossTip = rgb(255, 236, 176), Smoulder = rgb(255, 232, 170), Ember = rgb(236, 178, 84), Flame = rgb(255, 240, 200), Mark = rgb(255, 226, 150),
		}),
	},
	-- The one that flies. From a pale owl of the shore to the real snowy owl, a petrol blue one with ear tufts, and two of the sky: dawn, its
	-- feathers from white to rose, and the spirit of the snow (after the owner's pictures): pure white with fine dark flecks, its wings turning to blue light.
	SnowOwl = {
		Size = 1.12,
		Bones = OWL,
		SitTilt = 0,
		SitDrop = 0,
		TailUp = 0,
		TailSwing = 1,
		Flies = 2.2,
		WalkStride = 1,
		RunStride = 1,
		Idles = { "Shake", "Swivel", "Stretch" },
		Looks = {
			-- Oat and sand.
			{ Coat = owl(rgb(214, 204, 188), rgb(196, 184, 166), rgb(232, 226, 214), { rgb(206, 194, 176), rgb(214, 204, 188), rgb(226, 218, 204) }, rgb(158, 142, 122), rgb(238, 232, 222), AMBER, rgb(120, 108, 96)) },
			-- Snow white, barred with black.
			{ Coat = owl(rgb(240, 241, 240), rgb(232, 234, 234), rgb(248, 248, 246), { rgb(238, 240, 240), rgb(242, 243, 242), rgb(248, 248, 246) }, rgb(52, 50, 52), rgb(250, 250, 248), rgb(255, 206, 60), rgb(48, 46, 48), { Rim = rgb(206, 208, 208), Lid = rgb(214, 216, 216) }) },
			-- Petrol, its chest pale and barred, with ear tufts.
			{ Coat = owl(rgb(38, 96, 100), rgb(26, 74, 80), rgb(216, 228, 220), { rgb(24, 70, 76), rgb(44, 108, 110), rgb(150, 192, 182) }, rgb(14, 40, 46), rgb(196, 214, 204), rgb(255, 176, 60), rgb(46, 50, 52), { Fleck = rgb(48, 104, 106), TuftTip = rgb(150, 192, 182) }) },
			-- Dawn.
			{
				Coat = owl(rgb(246, 226, 220), rgb(240, 206, 200), rgb(254, 246, 240), { rgb(250, 232, 224), rgb(244, 178, 168), rgb(222, 104, 112) }, rgb(222, 128, 124), rgb(255, 250, 246), rgb(255, 160, 120), rgb(150, 84, 78), {
					TuftTip = rgb(222, 104, 112), Fleck = rgb(246, 200, 190), Covert = rgb(248, 206, 194), Plume = rgb(248, 206, 194), PlumeTip = rgb(222, 104, 112),
				}),
				EyesGlow = true,
				Mist = 0.4,
				Glow = rgb(255, 196, 176),
			},
			-- The spirit of the snow.
			{
				Coat = owl(rgb(246, 248, 252), rgb(240, 244, 250), rgb(252, 253, 255), { rgb(246, 249, 253), rgb(184, 216, 242), rgb(58, 142, 220) }, rgb(84, 94, 114), rgb(255, 255, 255), rgb(52, 150, 216), rgb(44, 46, 54), {
					Wing = rgb(248, 250, 253), Covert = rgb(222, 236, 249), Fleck = rgb(104, 114, 134), Brow = rgb(236, 242, 250), TuftTip = rgb(150, 178, 210), Rim = rgb(214, 222, 234), Lid = rgb(232, 238, 246), Toe = rgb(196, 204, 216),
					Plume = rgb(244, 248, 253), PlumeTip = rgb(64, 150, 226), Shaft = rgb(110, 196, 255),
				}),
				MarksGlow = true,
				Mist = 0.8,
				Light = true,
				Glow = rgb(150, 212, 255),
				Threads = rgb(84, 184, 255),
			},
		},
		-- White gold, its wings turning to deep gold with lines of light in them.
		Aura = Vector3.new(1, 1.2, 1),
		Golden = owl(rgb(250, 228, 176), rgb(226, 182, 96), rgb(255, 251, 240), { rgb(252, 234, 188), rgb(228, 180, 86), rgb(190, 132, 40) }, rgb(150, 102, 34), rgb(255, 252, 242), rgb(255, 190, 70), rgb(120, 84, 34), {
			Wing = rgb(248, 226, 172), Covert = rgb(238, 200, 118), Fleck = rgb(190, 136, 50), Brow = rgb(255, 250, 236), TuftTip = rgb(198, 142, 50), Rim = rgb(236, 200, 124), Lid = rgb(244, 216, 154), Plume = rgb(252, 234, 188), PlumeTip = rgb(200, 142, 46), Shaft = rgb(255, 232, 170),
		}),
	},
	-- The gecko (its id is still the one of the seal pup it was, for saves): green, yellow and turquoise, as no other. From a sage one of the
	-- stones to the leopard gecko, the day gecko and the electric blue one, all real; the Mythic is a jewel of pearl and emerald with a sail,
	-- a frill and a tail like a leaf.
	SealPup = {
		Size = 1.12,
		Bones = GECKO,
		SitTilt = 0,
		SitDrop = 0.24,
		TailUp = 0,
		TailSwing = 1,
		Crawls = true,
		WalkStride = 1.35,
		RunStride = 2.7,
		Idles = { "Lick", "PushUp", "Tail" },
		Looks = {
			-- Sage and stone.
			{ Coat = gecko(rgb(146, 164, 112), rgb(172, 186, 136), rgb(226, 226, 200), rgb(92, 108, 74), rgb(212, 218, 180), rgb(150, 164, 118), rgb(222, 180, 92)) },
			-- Lemon with dark spots and a ringed, fat tail.
			{ Coat = gecko(rgb(236, 196, 72), rgb(242, 212, 108), rgb(250, 244, 224), rgb(74, 62, 52), rgb(60, 50, 44), rgb(244, 236, 214), rgb(196, 206, 190), { Leg = rgb(240, 214, 130), Toe = rgb(246, 230, 180), Lid = rgb(236, 204, 96) }) },
			-- Leaf green with red marks, its tail turning blue.
			{ Coat = gecko(rgb(66, 152, 88), rgb(102, 180, 108), rgb(230, 240, 204), rgb(30, 84, 56), rgb(204, 62, 50), rgb(52, 146, 156), rgb(255, 196, 74), { Leg = rgb(74, 154, 96), Toe = rgb(60, 136, 100) }) },
			-- Electric blue over sunset orange, black stripes, lights down its sides and a small crest.
			{
				Coat = gecko(rgb(24, 176, 200), rgb(38, 190, 208), rgb(244, 148, 62), rgb(16, 34, 46), rgb(16, 34, 46), rgb(24, 160, 190), rgb(255, 176, 70), {
					Leg = rgb(26, 168, 190), Toe = rgb(20, 116, 140), Pad = rgb(244, 160, 80), Mark = rgb(150, 236, 226), Crest = rgb(20, 120, 146), CrestTip = rgb(250, 166, 82),
				}),
				MarksGlow = true,
				Mist = 0.3,
				Glow = rgb(130, 232, 222),
			},
			-- The jewel: pearl that turns to emerald, its sails lit from within.
			{
				Coat = gecko(rgb(172, 226, 196), rgb(222, 242, 228), rgb(250, 252, 246), rgb(40, 140, 96), rgb(40, 140, 96), rgb(26, 138, 92), rgb(255, 204, 84), {
					Head = rgb(236, 248, 240), Leg = rgb(150, 214, 180), Toe = rgb(30, 142, 96), Pad = rgb(190, 236, 206), Lid = rgb(208, 238, 220), Mouth = rgb(42, 84, 66),
					Crest = rgb(24, 134, 90), CrestTip = rgb(164, 234, 170), Mark = rgb(150, 236, 130),
				}),
				MarksGlow = true,
				Mist = 0.7,
				Light = true,
				Glow = rgb(160, 244, 176),
			},
		},
		Aura = Vector3.new(1.1, 0.9, 1.7),
		Golden = gecko(rgb(204, 150, 58), rgb(236, 196, 112), rgb(255, 251, 238), rgb(158, 108, 36), rgb(150, 102, 34), rgb(210, 156, 62), rgb(255, 206, 110), {
			Head = rgb(250, 226, 166), Leg = rgb(230, 186, 98), Toe = rgb(196, 142, 50), Pad = rgb(255, 244, 214), Lid = rgb(236, 198, 118), Mouth = rgb(130, 88, 32), Crest = rgb(196, 138, 44), CrestTip = rgb(255, 244, 206), Mark = rgb(255, 232, 170),
		}),
	},
	-- The one that slides. All real penguins but the last: the little blue one, a gentoo, a rockhopper with its yellow crest, and the emperor
	-- with his golden ears and a short silver mantle; the Mythic is the emperor of them all, in a ruby mantle with its hem alight.
	Penguin = {
		Size = 1.2,
		Bones = PENGUIN,
		SitTilt = 0,
		SitDrop = 0,
		TailUp = 0,
		TailSwing = 1,
		Slides = true,
		WalkStride = 1.15,
		RunStride = 1.9,
		Idles = { "Flap", "Preen", "Call", "Shake" },
		Looks = {
			-- The little blue one.
			{ Coat = penguin(rgb(104, 134, 152), rgb(150, 178, 192), rgb(242, 243, 240), rgb(104, 134, 152), rgb(70, 76, 82), rgb(222, 178, 168), rgb(118, 142, 150)) },
			-- A gentoo: black and white, a white band over its head, orange beak and feet.
			{ Coat = penguin(rgb(74, 78, 83), rgb(122, 129, 136), rgb(250, 249, 245), rgb(64, 67, 71), rgb(232, 120, 52), rgb(236, 142, 74), rgb(150, 108, 74), { Rim = rgb(240, 238, 232) }) },
			-- A rockhopper: its yellow crest wild, its eyes red.
			{ Coat = penguin(rgb(78, 84, 88), rgb(130, 138, 144), rgb(250, 248, 242), rgb(62, 65, 69), rgb(206, 84, 48), rgb(226, 150, 138), rgb(220, 64, 44), { Crest = rgb(246, 196, 58), CrestTip = rgb(255, 230, 130) }) },
			-- The emperor.
			{
				Coat = penguin(rgb(104, 116, 124), rgb(164, 176, 182), rgb(253, 249, 240), rgb(60, 64, 69), rgb(40, 40, 44), rgb(58, 58, 62), rgb(226, 170, 84), {
					Chest = rgb(255, 226, 160), Ear = rgb(255, 168, 58), Line = rgb(36, 38, 42), FlipperTip = rgb(74, 84, 92), BeakStripe = rgb(240, 144, 74), Mantle = rgb(122, 134, 142), MantleTip = rgb(216, 222, 224),
				}),
				Mist = 0.35,
				Glow = rgb(255, 214, 150),
			},
			-- The emperor of them all.
			{
				Coat = penguin(rgb(134, 52, 58), rgb(184, 72, 70), rgb(254, 251, 245), rgb(66, 58, 61), rgb(44, 38, 42), rgb(66, 48, 52), rgb(255, 196, 90), {
					Chest = rgb(255, 230, 172), Ear = rgb(255, 178, 66), Line = rgb(46, 28, 34), FlipperTip = rgb(204, 92, 78), BeakStripe = rgb(244, 156, 84), Mantle = rgb(142, 52, 58), MantleTip = rgb(228, 134, 108),
					Crest = rgb(236, 170, 66), CrestTip = rgb(255, 226, 150), Mark = rgb(206, 118, 88),
				}),
				MarksGlow = true,
				Mist = 0.7,
				Light = true,
				Glow = rgb(255, 196, 140),
			},
		},
		Aura = Vector3.new(0.95, 1.25, 0.95),
		Golden = penguin(rgb(212, 162, 74), rgb(250, 222, 156), rgb(255, 252, 242), rgb(204, 150, 58), rgb(120, 84, 34), rgb(190, 142, 58), rgb(255, 214, 130), {
			Chest = rgb(255, 238, 190), Ear = rgb(255, 214, 120), Line = rgb(150, 102, 34), FlipperTip = rgb(250, 222, 156), Crest = rgb(250, 212, 118), CrestTip = rgb(255, 248, 218), Mantle = rgb(190, 136, 48), MantleTip = rgb(255, 236, 184), Mark = rgb(255, 232, 170),
		}),
	},
} :: { [string]: Species }

-- How a penguin goes at the ice: seconds, and after how many of them it hits. Share: how often it picks each; Mark: how large the strokes on
-- the ice are. It also slides right through the ice, which the server decides (PetConfig.Slide).
PetLookConfig.Moves = {
	Slap = { Seconds = 1, Hits = { 0.38, 0.7 }, Share = 3, Mark = 0.9 }, -- one flipper, then the other
	Peck = { Seconds = 1, Hits = { 0.28, 0.48, 0.68 }, Share = 3, Mark = 0.4 }, -- three quick ones
	Spin = { Seconds = 1.05, Hits = { 0.42, 0.62 }, Share = 1.5, Mark = 1 }, -- a whirl with both flippers out
} :: { [string]: { Seconds: number, Hits: { number }, Share: number, Mark: number } }
PetLookConfig.Slide = {
	From = 6.8, -- studs per second from which it goes on its belly
	To = 3.5, -- and slower than this it stands up
	Reach = 0.85, -- of the distance from which others strike: its flippers are short
	Follow = 10, -- studs ahead in which it looks for what is left of the ice, and goes after it
	Step = 2.4, -- most that it steps in to a blow, times its scale
	Brake = 6, -- how quickly it stops with ice right ahead: it glides up to it
	-- When you have gone too far it comes on its belly, faster than the others run.
	Leash = NumberRange.new(22, 30), -- studs from you
	Notice = NumberRange.new(0.2, 0.7), -- seconds until it sees that
	Top = 19, -- studs per second at least ...
	TopFactor = 1.15, -- ... and this many times your speed
	Snow = 14, -- puffs that fly up where it goes into the ice
	Mark = 1.3, -- how large the strokes are there
	Chase = 1.7, -- glides to a stop: studs per second for each stud that is left
}

-- Climbing up the ice, for one that crawls.
PetLookConfig.Climb = {
	Height = 3, -- studs (at Size 1) from the ground to the middle of its body on the wall
	Uneven = 0.55, -- studs that the wall may come and go, at Size 1
	Look = 7, -- studs that it looks for a wall
	Seconds = 0.9, -- from the ground onto the wall
	Follow = 5, -- how quickly it follows a wall that melts away
	Lose = 0.5, -- seconds without a good wall until it comes down
}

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
	-- One that flies goes in wide curves, gathers speed and brakes slowly.
	FlyTurn = 2.6,
	FlyTurnTop = 2.8, -- radians per second
	FlySwing = 8, -- how quickly it swings into a turn
	FlyAccelerate = 1.8,
	FlyBrake = 5,
	FlyMomentum = 9, -- higher: it follows its speed sooner
	FlyChase = 1.2,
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
	FlyPace = NumberRange.new(8, 13), -- studs per second, for one that flies
	FlyNear = 10, -- it goes for farther spots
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
	FlySeconds = 1.05, -- draw back, forward with the claws, away again
	FlyLands = 0.55,
	PounceLands = 0.62, -- share of the leap after which it hits the ice
	Color = rgb(255, 196, 128),
	Length = 1.5,
	Width = 0.05,
	Fade = 0.3,
	Range = 90, -- studs from the camera; farther strokes are not drawn
}

PetLookConfig.NearDistance = 70 -- beyond it pets are posed every third frame

return PetLookConfig
