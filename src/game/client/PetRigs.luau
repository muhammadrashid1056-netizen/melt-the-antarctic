--!strict
-- PetRigs: builds a pet's model in the look of its rarity and poses it: walk, trot, run, breathe, look around, sit, howl, strike.
-- Nothing is played back: every pose is worked out from how fast the pet moves. Each paw gets a spot on the ground and the leg is
-- bent to reach it, so paws don't slide, whatever the body does. The parts are
-- anchored and moved together (BulkMoveTo). Only effects, only on this client. Looks and sizes are in PetLookConfig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetLookConfig = require(ReplicatedStorage.Shared.Config.PetLookConfig)

local PetRigs = {}

-- One leg, flat, seen from the side (Y up, Z back): from its hip to the second joint, on to the third, on to the paw.
type Leg = { Id: string, Hip: number, Parent: number, A: Vector2, B: Vector2, C: Vector2, Paw: Vector3, Bend: number }

type Bone = { Name: string, Parent: number, Step: CFrame } -- Step: from the parent's joint to this one

-- A long tail, one of several or the only one: which parts lie on each piece of it, from the root to the tip.
type Plume = { Parts: { { number } }, Angle: number, Rise: number, Step: number, Seed: number, Curl: { number }, At: { CFrame } }

-- A bone of the skin: it follows a joint, or a piece of the tail. Inside: from the animal to the skin's own space.
type Follow = { Bone: Attachment, Joint: number, Piece: number, Inside: CFrame }

-- A ribbon of light that starts on the body and ends in the air.
type Wisp = { Bone: number, From: Vector3, To: Vector3, Out: Vector3, In: Vector3, A: Attachment, B: Attachment, Seed: number }

export type Rig = {
	Plumes: { Plume },
	Wisps: { Wisp },
	Skin: { Follow },
	Bolts: { BasePart }, -- small lightning, shown one at a time for a blink
	NextBolt: number,
	Flow: number, -- the wave that runs through them
	Tip: Vector3, -- where the last one ends
	Model: Model,
	Scale: number,
	Bones: { Bone },
	Parts: { BasePart },
	PartBone: { number },
	Offsets: { CFrame },
	Places: { CFrame },
	Turns: { [string]: CFrame },
	Legs: { Leg },
	Rarity: number,
	-- What it is doing
	Phase: number,
	Go: number, -- 0 stands, 1 moves
	Run: number, -- 0 walks, 1 runs
	Sit: number,
	Pant: number,
	LookYaw: number,
	LookPitch: number,
	NextGlance: number,
	GlanceYaw: number,
	GlancePitch: number,
	NextFlick: number,
	FlickEar: string,
	Seed: number,
	StrikeAt: number,
	StrikeLeg: number,
	LastSpeed: number,
	Push: number, -- speeding up (+) or braking (-)
	Bank: number, -- turning
	TailYaw: { number }, -- each piece follows the one before
	Idle: string,
	IdleAt: number,
	NextIdle: number,
	Breath: number, -- both run on by themselves, so that a change of pace never makes them jump
	Wag: number,
	WatchYaw: number,
}

-- What the controller tells the pose.
export type State = {
	Speed: number, -- studs per second
	Resting: number, -- seconds since it last moved
	Turning: number, -- radians per second
	Aim: Vector3?, -- the ice it strikes at
	Watch: Vector3?, -- what it looks at for a moment
}

local TAU = math.pi * 2

-- How a long tail bends at each joint, from the root: up in an arc and then over, so that the tip curls away.
local CURL = { 0, 0.22, 0.28, 0.25, 0.14, -0.06, -0.27, -0.42, -0.5, -0.5 }

-- The ribbons of light, on an animal of Size 1: from a spot on it (Bone; "" is the tip of the tail) to one in the air.
local RIBBONS = {
	{ Bone = "Neck", From = Vector3.new(-0.32, 1.55, -0.95), To = Vector3.new(-1.15, 2.35, 0.2), Out = Vector3.new(-1, 0.1, -0.9), In = Vector3.new(0.5, 1, 0.3), Bend = 1, Width = 0.34 },
	{ Bone = "Neck", From = Vector3.new(0.32, 1.45, -0.9), To = Vector3.new(1.3, 1.5, 0.5), Out = Vector3.new(1, -0.5, -0.8), In = Vector3.new(0.2, 1, 0.5), Bend = 1, Width = 0.31 },
	{ Bone = "Chest", From = Vector3.new(0.1, 1.85, -0.3), To = Vector3.new(0.7, 3, 0.7), Out = Vector3.new(-0.8, 1, 0.1), In = Vector3.new(1, 0.1, 0.4), Bend = 0.9, Width = 0.24 },
	{ Bone = "Rear", From = Vector3.new(-0.35, 1.4, 0.7), To = Vector3.new(-1.2, 1.25, 1.9), Out = Vector3.new(-1, 0.7, -0.2), In = Vector3.new(-0.2, -1, 0.8), Bend = 1.1, Width = 0.31 },
	{ Bone = "Rear", From = Vector3.new(0.3, 1.6, 0.8), To = Vector3.new(1.1, 2.5, 1.7), Out = Vector3.new(1, 0.4, -0.4), In = Vector3.new(-0.6, 1, 0.2), Bend = 1, Width = 0.22 },
	{ Bone = "Body", From = Vector3.new(-0.3, 0.3, -0.75), To = Vector3.new(-0.95, 0.55, -0.1), Out = Vector3.new(-1, -0.2, -0.6), In = Vector3.new(0.4, 1, -0.2), Bend = 0.5, Width = 0.15 },
	{ Bone = "Body", From = Vector3.new(0.3, 0.3, 0.95), To = Vector3.new(0.9, 0.6, 1.6), Out = Vector3.new(1, -0.2, -0.3), In = Vector3.new(-0.4, 1, 0.2), Bend = 0.5, Width = 0.15 },
	{ Bone = "", From = Vector3.zero, To = Vector3.new(-0.9, 0.5, 1), Out = Vector3.new(0.3, 1, 0.6), In = Vector3.new(-0.8, -0.5, 0.6), Bend = 1, Width = 0.31 },
	{ Bone = "", From = Vector3.new(0, -0.2, 0), To = Vector3.new(0.9, 0.1, 0.8), Out = Vector3.new(0.6, 0.6, 0.6), In = Vector3.new(0.6, 0.8, -0.3), Bend = 0.8, Width = 0.20 },
}

-- A turn whose X axis, which a beam follows, points this way.
local function along(way: Vector3): CFrame
	local side = way:Cross(if math.abs(way.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis).Unit
	return CFrame.fromMatrix(Vector3.zero, way, side:Cross(way).Unit)
end

function PetRigs.Has(species: string): boolean
	local models = ReplicatedStorage:FindFirstChild("PetModels")
	return PetLookConfig.Species[species] ~= nil and models ~= nil and models:FindFirstChild(species) ~= nil
end

function PetRigs.Build(species: string, rarity: number, golden: boolean, low: boolean): Rig?
	local info = PetLookConfig.Species[species]
	local models = ReplicatedStorage:FindFirstChild("PetModels")
	local source = models and models:FindFirstChild(species)
	if not info or not source or not source:IsA("Model") then
		return nil
	end
	local look = info.Looks[math.clamp(rarity, 1, #info.Looks)]
	local coat = if golden then info.Golden else look.Coat
	local model = source:Clone()
	local scale = info.Size * (PetLookConfig.RarityScale[math.clamp(rarity, 1, #PetLookConfig.RarityScale)])
	model:ScaleTo(model:GetScale() * scale)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return nil
	end

	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	local pivots: { [string]: Vector3 } = {}
	for i, pair in info.Bones do
		local name, parent = pair[1], pair[2]
		local at = source:GetAttribute(`Pivot_{pair[3] or name}`) or source:GetAttribute("Pivot_Chest")
		local pivot = (if typeof(at) == "Vector3" then at else Vector3.zero) * scale
		pivots[name] = pivot
		index[name] = i
		bones[i] = { Name = name, Parent = index[parent] or 0, Step = CFrame.new(pivot - (pivots[parent] or Vector3.zero)) }
	end

	local parts: { BasePart } = {}
	local pieces: { { BasePart } } = {}
	local skin: { Follow } = {}
	local tailBones = 0
	local bolts: { BasePart } = {}
	local partBone: { number } = {}
	local offsets: { CFrame } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part ~= root then
			local from, to = part:GetAttribute("From"), part:GetAttribute("To")
			if type(from) == "number" and type(to) == "number" and (rarity < from or rarity > to) then
				part:Destroy()
				continue
			end
			local skinOf = part:GetAttribute("Skin")
			if skinOf then
				-- The skin comes painted: one for each rarity, others for the golden ones.
				if (skinOf == "Golden") ~= golden then
					part:Destroy()
					continue
				end
				if part:GetAttribute("Glows") and look.MarksGlow and not golden then
					part.Material = Enum.Material.Neon
				end
				local inside = root.CFrame:ToObjectSpace(part.CFrame):Inverse()
				for _, bone in part:GetChildren() do
					if bone:IsA("Bone") then
						local number = tonumber(bone.Name:match("^P(%d+)$"))
						tailBones = math.max(tailBones, number or 0)
						table.insert(skin, { Bone = bone, Joint = index[bone.Name] or 0, Piece = number or 0, Inside = inside })
					end
				end
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = not low and not part:GetAttribute("Glows")
				table.insert(parts, part)
				table.insert(partBone, 0)
				table.insert(offsets, inside:Inverse())
				continue
			end
			local piece = part:GetAttribute("Plume")
			if type(piece) == "number" then
				while #pieces < piece do
					table.insert(pieces, {})
				end
				table.insert(pieces[piece], part)
				continue
			end
			local bone = part:GetAttribute("Bone")
			local paint = part:GetAttribute("Paint")
			local color = if type(paint) == "string" then coat[paint] else nil
			if color then
				part.Color = color
				if part:IsA("PartOperation") then
					part.UsePartColor = true
				end
			end
			if paint == "Eye" then
				part.Material = if look.EyesGlow then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
			if paint == "Bolt" then
				part.Transparency = 1
				part.CastShadow = false
				table.insert(bolts, part)
			end
			if paint == "Mark" and look.MarksGlow and not golden then
				part.Material = Enum.Material.Neon
			end
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			if low then
				part.CastShadow = false
			end
			local b = index[if type(bone) == "string" then bone else "Body"] or 1
			table.insert(parts, part)
			table.insert(partBone, b)
			table.insert(offsets, CFrame.new(-pivots[bones[b].Name]) * root.CFrame:ToObjectSpace(part.CFrame))
		end
	end

	-- Several long tails: every one is a copy of the same pieces, in a fan, the middle ones the longest.
	local plumes: { Plume } = {}
	local tails = look.Tails or info.Tails
	while #pieces < tailBones do
		table.insert(pieces, {})
	end
	if tails and #pieces > 0 then
		local colors = if golden then { coat.Tail, coat.Tail, coat.Tip } else tails.Colors or { coat.Tail, coat.Coat, coat.Tip }
		local step = source:GetAttribute("PlumeStep")
		local rootAt = CFrame.new(-pivots.Tail1)
		for n = 1, tails.Count do
			local side = if tails.Count > 1 then (n - 1) / (tails.Count - 1) * 2 - 1 else 0
			local long = tails.Length * (1 - 0.16 * math.abs(side) - (if n % 2 == 0 then 0.1 else 0))
			local plume: Plume = {
				Parts = {},
				At = {},
				Angle = side * tails.Fan,
				Rise = (if n % 2 == 0 then -0.16 else 0.06) + (tails.Rise or 0),
				Step = (if type(step) == "number" then step else 0.4) * scale * long,
				Seed = n * 1.9,
				Curl = tails.Curl or CURL,
			}
			table.insert(plumes, plume)
			local flat: { { Piece: BasePart, At: number } } = {}
			for i, list in pieces do
				plume.Parts[i] = {}
				for _, piece in list do
					table.insert(flat, { Piece = piece, At = i })
				end
			end
			for _, entry in flat do
				local piece, i = entry.Piece, entry.At
				local part = piece:Clone()
				local t = (i - 1) / (#pieces - 1)
				local paint = piece:GetAttribute("Paint")
				local own = if type(paint) == "string" then coat[paint] else nil
				if paint == "Mark" and look.MarksGlow and not golden then
					part.Material = Enum.Material.Neon
				end
				part.Color = if own then own elseif t < 0.5 then colors[1]:Lerp(colors[2], t * 2) else colors[2]:Lerp(colors[3], t * 2 - 1)
				if part:IsA("PartOperation") then
					part.UsePartColor = true
				end
				local offset = rootAt * root.CFrame:ToObjectSpace(piece.CFrame)
				-- Longer along the tail, wider across it, whichever way the piece itself lies.
				local grow = Vector3.new(tails.Width, tails.Width, long)
				local function grown(axis: Vector3): number
					return (offset:VectorToWorldSpace(axis) * grow).Magnitude
				end
				part.Size = piece.Size * Vector3.new(grown(Vector3.xAxis), grown(Vector3.yAxis), grown(Vector3.zAxis))
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = not low and n % 2 == 1
				part.Parent = model
				table.insert(parts, part)
				table.insert(plume.Parts[i], #parts)
				table.insert(partBone, -1)
				table.insert(offsets, CFrame.new(offset.Position * grow) * offset.Rotation)
			end
		end
	end
	for _, list in pieces do
		for _, piece in list do
			piece:Destroy()
		end
	end

	-- Ribbons of light round the body.
	local wisps: { Wisp } = {}
	if look.Wisps then
		for n, line in RIBBONS do
			if low and n % 2 == 0 then
				continue
			end
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Parent = root
			b.Parent = root
			local beam = Instance.new("Beam")
			beam.Attachment0 = a
			beam.Attachment1 = b
			beam.Color = ColorSequence.new(if golden then coat.Light else look.Wisps, if golden then coat.Tail else look.Wisps:Lerp(Color3.fromRGB(20, 110, 200), 0.6))
			beam.FaceCamera = true
			beam.LightEmission = 0.6
			beam.LightInfluence = 0
			beam.Segments = if low then 10 else 18
			beam.Width0 = line.Width * scale
			beam.Width1 = line.Width * 0.2 * scale
			beam.CurveSize0 = line.Bend * scale
			beam.CurveSize1 = line.Bend * scale
			beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(0.6, 0.25), NumberSequenceKeypoint.new(1, 1) })
			beam.Parent = root
			table.insert(wisps, { Bone = index[line.Bone] or 0, From = line.From * scale - (pivots[line.Bone] or Vector3.zero), To = line.To * scale, Out = line.Out.Unit, In = line.In.Unit, A = a, B = b, Seed = n * 2.3 })
		end
	end

	-- The root goes along, so that the mist and the light do.
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	table.insert(parts, root)
	table.insert(partBone, 0)
	table.insert(offsets, CFrame.identity)

	-- The legs as flat shapes, for bending them to the ground.
	local legs: { Leg } = {}
	for _, id in { "BL", "FL", "BR", "FR" } do
		local hip, knee, hock, paw = pivots[`{id}1`], pivots[`{id}2`], pivots[`{id}3`], pivots[`{id}4`]
		if hip and knee and hock and paw then
			local a, b, c = knee - hip, hock - knee, paw - hock
			table.insert(legs, {
				Id = id,
				Hip = index[`{id}1`],
				Parent = bones[index[`{id}1`]].Parent,
				A = Vector2.new(a.Y, a.Z),
				B = Vector2.new(b.Y, b.Z),
				C = Vector2.new(c.Y, c.Z),
				Paw = paw,
				Bend = if id:sub(1, 1) == "F" then 1 else -1, -- elbows point back, knees forward
			})
		end
	end

	if look.Light and not low then
		local light = Instance.new("PointLight")
		light.Color = if golden then Color3.fromRGB(255, 200, 120) else look.Glow or Color3.fromRGB(130, 205, 255)
		light.Brightness = 0.7
		light.Range = 8
		light.Shadows = false
		local lamp = Instance.new("Attachment")
		lamp.Position = Vector3.new(0, 2.6, -0.4) * scale
		lamp.Parent = root
		light.Parent = lamp
	end
	if look.Mist and not low then
		local feet = Instance.new("Attachment")
		feet.Position = Vector3.new(0, 0.25, 0)
		feet.Parent = root
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(if golden then Color3.fromRGB(240, 214, 160) else (look.Glow or Color3.fromRGB(150, 205, 240)):Lerp(Color3.new(1, 1, 1), 0.35))
		emitter.LightInfluence = 0.8
		emitter.Rate = 8 * look.Mist
		emitter.Lifetime = NumberRange.new(1.1, 1.8)
		emitter.Speed = NumberRange.new(0.4, 1)
		emitter.SpreadAngle = Vector2.new(85, 85)
		emitter.Drag = 1.5
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-25, 25)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.7) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.84), NumberSequenceKeypoint.new(1, 1) })
		emitter.Parent = feet
	end

	return {
		Plumes = plumes,
		Wisps = wisps,
		Skin = skin,
		Bolts = bolts,
		NextBolt = 0,
		Flow = math.random() * TAU,
		Tip = Vector3.zero,
		Model = model,
		Scale = scale,
		Bones = bones,
		Parts = parts,
		PartBone = partBone,
		Offsets = offsets,
		Places = table.create(#parts, CFrame.identity),
		Turns = {},
		Legs = legs,
		Rarity = rarity,
		Phase = math.random(),
		Go = 0,
		Run = 0,
		Sit = 0,
		Pant = 0,
		LookYaw = 0,
		LookPitch = 0,
		NextGlance = 0,
		GlanceYaw = 0,
		GlancePitch = 0,
		NextFlick = 0,
		FlickEar = "EarL",
		Seed = math.random() * 100,
		StrikeAt = -10,
		StrikeLeg = 1,
		LastSpeed = 0,
		Push = 0,
		Bank = 0,
		TailYaw = { 0, 0, 0 },
		Idle = "",
		IdleAt = -10,
		NextIdle = os.clock() + 8 + math.random() * 10,
		Breath = math.random() * TAU,
		Wag = math.random() * TAU,
		WatchYaw = 0,
	}
end

-- How long a species' strike takes.
local function strikeSeconds(species: string): number
	return if PetLookConfig.Species[species].Pounce then PetLookConfig.Strike.PounceSeconds else PetLookConfig.Strike.Seconds
end

-- Rears up and slams both front paws down, or pounces. Returns the seconds until it hits the ice.
function PetRigs.Strike(rig: Rig, species: string): number
	local now = os.clock()
	if now - rig.StrikeAt >= strikeSeconds(species) then
		rig.StrikeAt = now
		rig.StrikeLeg = -rig.StrikeLeg
	end
	local strike = PetLookConfig.Strike
	return if PetLookConfig.Species[species].Pounce then strike.PounceSeconds * strike.PounceLands else strike.Seconds * strike.Lands
end

local function ease(from: number, to: number, speed: number, dt: number): number
	return from + (to - from) * (1 - math.exp(-speed * dt))
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Turning up (+) lifts the nose, swings a leg forward and lets the tail hang.
local function tilt(x: number): CFrame
	return CFrame.Angles(x, 0, 0)
end

-- When each leg's step starts, as a share of the cycle: at a walk one after the other, at a trot in crossed pairs, at a run the
-- hind legs and then the front legs.
local STEPS = {
	BL = { 0, 0, 0 },
	FL = { 0.25, 0.5, 0.5 },
	BR = { 0.5, 0.5, 0.14 },
	FR = { 0.75, 1, 0.64 },
}

local function angleOf(v: Vector2): number
	return math.atan2(v.Y, v.X)
end

local function turned(v: Vector2, x: number): Vector2
	local c, n = math.cos(x), math.sin(x)
	return Vector2.new(v.X * c - v.Y * n, v.X * n + v.Y * c)
end

local function wrap(x: number): number
	return (x + math.pi) % TAU - math.pi
end

-- Turns the hip and the second joint so that the paw comes to "to" (from the hip, flat), with the third joint turned by "third".
local function bend(leg: Leg, to: Vector2, third: number): (number, number)
	local a, b = leg.A, leg.B + turned(leg.C, third)
	local la, lb = a.Magnitude, b.Magnitude
	local distance = math.clamp(to.Magnitude, math.abs(la - lb) + 0.02, (la + lb) * 0.998)
	local open = math.acos(math.clamp((la * la + distance * distance - lb * lb) / (2 * la * distance), -1, 1))
	local straight = angleOf(to)
	local first = straight - open * leg.Bend
	local knee = Vector2.new(math.cos(first), math.sin(first)) * la
	local rest = to.Unit * distance - knee
	local one = wrap(first - angleOf(a))
	return one, wrap(angleOf(rest) - angleOf(b) - one)
end

-- A bump from 0 up to 1 and back between two moments.
local function bump(x: number, from: number, to: number): number
	return if x <= from or x >= to then 0 else math.sin((x - from) / (to - from) * math.pi) ^ 2
end

local IDLE_SECONDS = { Howl = 3.6, Shake = 1.9, Sniff = 2.8 }

function PetRigs.Pose(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	local walk = PetLookConfig.Walk
	local gait = PetLookConfig.Gait
	local strikes = PetLookConfig.Strike
	local now = os.clock()
	local s = rig.Scale
	local turns = rig.Turns

	-- How it moves now
	rig.Go = ease(rig.Go, if state.Speed > 0.6 then 1 elseif math.abs(state.Turning) > 0.8 then 0.55 else 0, 9, dt)
	rig.Run = ease(rig.Run, smooth((state.Speed - walk.RunFrom) / (walk.RunFull - walk.RunFrom)), 6, dt)
	rig.Push = ease(rig.Push, math.clamp((state.Speed - rig.LastSpeed) / math.max(dt, 1 / 240) / 40, -1, 1), 7, dt)
	rig.LastSpeed = state.Speed
	rig.Bank = ease(rig.Bank, math.clamp(state.Turning, -4, 4), 7, dt)

	local striking = (now - rig.StrikeAt) / strikeSeconds(species)
	local strike = if striking >= 0 and striking < 1 then striking else -1
	-- The pounce: crouch, leap with the nose up, come down front paws and nose first, stand up again.
	local pounce = info.Pounce
	local leapUp, leapPitch, air, crouch = 0, 0, 0, 0
	-- The slam: crouch back, rear up, come down on the ice with both front paws.
	local rear, forward, impact = 0, 0, 0
	if strike >= 0 and pounce then
		local lands = strikes.PounceLands
		local flight = math.clamp((strike - 0.12) / (lands - 0.12), 0, 1)
		leapUp = math.sin(flight * math.pi) * pounce
		crouch = if strike < 0.12 then smooth(strike / 0.12) elseif flight < 1 then 1 - smooth(flight * 4) else math.sin((strike - lands) / (1 - lands) * math.pi)
		-- Nose up at first, down before it lands, level at the end.
		leapPitch = if flight < 1 then math.sin(flight * math.pi * 1.5) * (if flight < 2 / 3 then 0.4 else 0.75) else -0.75 * (1 - smooth((strike - lands) / (1 - lands)))
		air = math.sin(flight * math.pi)
	elseif strike >= 0 then
		local lands = strikes.Lands
		local top = lands - 0.13
		crouch = bump(strike, 0, 0.34) * 0.8
		rear = if strike < top then smooth((strike - 0.1) / (top - 0.1)) else math.max(0, 1 - ((strike - top) / 0.13) ^ 2)
		forward = smooth((strike - 0.24) / (lands - 0.24)) * (1 - smooth((strike - lands - 0.08) / (0.92 - lands))) - crouch * 0.4
		impact = if strike > lands then (1 - smooth((strike - lands) / (1 - lands))) * math.min((strike - lands) / 0.05, 1) else 0
	end

	-- Now and then, when it has nothing to do.
	local calm = state.Speed < 0.3 and state.Aim == nil and strike < 0
	if not calm then
		rig.NextIdle = math.max(rig.NextIdle, now + 3)
		if state.Speed > 1 or state.Aim or strike >= 0 then
			rig.IdleAt = math.min(rig.IdleAt, now - 10)
		end
	elseif now > rig.NextIdle then
		rig.Idle = info.Idles[math.random(#info.Idles)]
		if rig.Sit > 0.3 and rig.Idle ~= "Howl" then
			rig.Idle = if table.find(info.Idles, "Howl") then "Howl" else ""
		end
		rig.IdleAt = now
		rig.NextIdle = now + gait.IdleEvery.Min + math.random() * (gait.IdleEvery.Max - gait.IdleEvery.Min)
	end
	local idle = (now - rig.IdleAt) / (IDLE_SECONDS[rig.Idle] or 1)
	local idling = if idle < 1 then smooth(idle * 5) * smooth((1 - idle) * 4) else 0
	local howl = if rig.Idle == "Howl" then idling else 0
	-- A shake starts at the nose and runs through the body to the tail, over the paws, which stay put.
	local shaking = if rig.Idle == "Shake" and idle < 1 then now - rig.IdleAt else -1
	local function shaken(delay: number): number
		local t = shaking - delay
		return if shaking < 0 or t <= 0 or t >= 1.3 then 0 else math.sin(t * 23) * smooth(t * 4) * (1 - smooth((t - 0.45) / 0.85))
	end
	local shakeHead, shakeChest, shakeRear, shakeTail = shaken(0), shaken(0.12), shaken(0.3), shaken(0.42)
	local sniff = if rig.Idle == "Sniff" then idling else 0

	rig.Sit = ease(rig.Sit, if state.Resting > walk.SitAfter and now - rig.StrikeAt > 2 and (idle >= 1 or rig.Idle == "Howl" or rig.Idle == "") then 1 else 0, if state.Speed > 0.6 then 12 else 3.5, dt)
	rig.Pant = if rig.Run > 0.6 then math.min(rig.Pant + dt, 5) else math.max(rig.Pant - dt, 0)
	local go, run, sit = rig.Go, rig.Run, rig.Sit
	local stride = (info.WalkStride + (info.RunStride - info.WalkStride) * run) * s
	rig.Phase = (rig.Phase + math.max(state.Speed, math.min(math.abs(state.Turning), 3) * 0.7) / stride * dt) % 1
	local phase = rig.Phase
	local wave = phase * TAU

	-- Where it looks: at what it melts, ahead when it moves, or here and there.
	local yaw, pitch = 0, 0
	local aim = state.Aim
	if aim then
		local to = ground:PointToObjectSpace(aim) - Vector3.new(0, 2.6 * s, 0)
		yaw = math.clamp(math.atan2(-to.X, -to.Z), -1.1, 1.1)
		pitch = math.clamp(math.atan2(to.Y, math.max(Vector3.new(to.X, 0, to.Z).Magnitude, 0.1)), -0.6, 0.7)
	elseif go < 0.4 then
		if now > rig.NextGlance then
			rig.NextGlance = now + 1.4 + math.random() * 3.4
			local away = math.random() < 0.65
			rig.GlanceYaw = if away then (math.random() - 0.5) * 1.7 else 0
			rig.GlancePitch = if away then (math.random() - 0.35) * 0.45 else 0
		end
		yaw, pitch = rig.GlanceYaw, rig.GlancePitch
		if state.Watch then
			local to = ground:PointToObjectSpace(state.Watch) - Vector3.new(0, 2.6 * s, 0)
			yaw = math.clamp(math.atan2(-to.X, -to.Z), -1, 1)
			pitch = math.clamp(math.atan2(to.Y, math.max(Vector3.new(to.X, 0, to.Z).Magnitude, 0.1)), -0.3, 0.6)
		end
		yaw *= 1 - idling
		pitch *= 1 - idling
	else
		yaw = rig.Bank * 0.16
	end
	rig.LookYaw = ease(rig.LookYaw, yaw, 5, dt)
	rig.LookPitch = ease(rig.LookPitch, pitch, 5, dt)

	-- Body: sinks with each step, rises and falls at a run, leans into turns, dips when it brakes. Weight goes from side to side.
	rig.Breath = (rig.Breath + (2 + rig.Pant * 0.9) * dt) % TAU
	local breath = math.sin(rig.Breath)
	local still = (1 - go) * (1 - sit)
	local shift = math.sin(now * 0.55 + rig.Seed) * still
	local trot = go * bump(run, -0.4, 1)
	local stretchOut = math.cos(wave + 0.3) -- +1: the back is long, -1: gathered
	local sitTilt = info.SitTilt * sit
	local height = math.sin(wave * 2) * (0.03 * go * (1 - run) + 0.05 * trot)
		+ math.sin(wave + 0.9) * 0.2 * run
		- 0.1 * go
		+ breath * 0.012
		- info.SitDrop * sit
		+ leapUp
		- crouch * 0.26
		- impact * 0.2
		+ rear * 0.16
		- sniff * 0.14
	local bodyPitch = math.cos(wave + 0.9) * 0.12 * run + sitTilt + leapPitch + rig.Push * 0.1 + rear * 0.5 - impact * 0.14 - sniff * 0.12 + crouch * 0.06
	local roll = math.sin(wave) * 0.035 * go * (1 - run) - rig.Bank * 0.045 * run + shift * 0.025
	turns.Body = CFrame.new((shift * 0.05 + math.sin(wave) * 0.03 * go * (1 - run)) * s, height * s, -forward * 0.6 * s) * CFrame.Angles(bodyPitch, 0, roll)
	turns.Chest = CFrame.Angles(stretchOut * 0.1 * run, math.sin(wave) * 0.06 * go * (1 - run) + rig.Bank * 0.05 * go, shakeChest * 0.15)
	turns.Rear = CFrame.Angles(-stretchOut * 0.22 * run - rear * 0.18, -math.sin(wave) * 0.07 * go * (1 - run) - rig.Bank * 0.07 * go, -math.sin(wave) * 0.04 * go * (1 - run) + shakeRear * 0.17)

	-- Neck, head, jaw, ears: the head stays level while the body works.
	turns.Neck = CFrame.Angles(
		-bodyPitch * 0.55 - 0.24 * run - 0.08 * go + rig.LookPitch * 0.35 + math.sin(wave * 2 + 0.8) * 0.05 * go * (1 - run) - math.cos(wave + 0.5) * 0.08 * run + breath * 0.014 + howl * 0.5 - sniff * 0.75 + crouch * 0.1 - impact * 0.3,
		rig.LookYaw * 0.4 + shakeHead * 0.08,
		shakeHead * 0.2 - shakeChest * 0.1
	)
	turns.Head = CFrame.Angles(
		-bodyPitch * 0.45 + 0.2 * run + 0.05 * go + rig.LookPitch * 0.6 - math.sin(wave * 2 + 0.4) * 0.04 * go * (1 - run) + howl * 0.62 - sniff * (0.35 + math.sin(now * 13) * 0.05) + rear * 0.12 - impact * 0.12,
		rig.LookYaw * 0.55 + howl * math.sin(now * 1.1) * 0.1,
		rig.LookYaw * -0.12 + shakeHead * 0.4
	)
	local pant = smooth(rig.Pant / 2) * (1 - run * 0.5)
	turns.Jaw = tilt(-0.24 * pant - math.abs(math.sin(now * 9)) * 0.1 * pant - rear * 0.34 - howl * 0.3)
	if now > rig.NextFlick then
		rig.NextFlick = now + 1.8 + math.random() * 4
		rig.FlickEar = if math.random() < 0.5 then "EarL" else "EarR"
	end
	local flick = math.max(0, 1 - math.abs((rig.NextFlick - now) - 0.12) / 0.12)
	for side = -1, 1, 2 do
		local ear = if side < 0 then "EarL" else "EarR"
		local mine = if rig.FlickEar == ear then flick else 0
		turns[ear] = CFrame.Angles(0.45 * run + (rear + howl) * 0.35 + mine * 0.35 + math.sin(wave * 2 + 1.6) * 0.05 * go, mine * side * -0.3, -shaken(0.05) * 0.35)
	end

	-- A mane lags behind the neck and stirs in the wind.
	for side = -1, 1 do
		local mane = if side < 0 then "ManeL" elseif side > 0 then "ManeR" else "ManeT"
		turns[mane] = CFrame.Angles(
			math.sin(now * 1.3 + rig.Seed + side) * 0.03 + math.sin(wave * 2 + 0.5) * 0.05 * go + math.cos(wave) * 0.06 * run - impact * 0.2,
			math.sin(now * 1.1 + rig.Seed + side * 1.7) * 0.03 - rig.LookYaw * 0.12 - rig.Bank * 0.02,
			-shakeHead * 0.3
		)
	end

	-- Tail: hangs and sways, streams out at a run, wags when it sits. Each piece comes a little after the one before.
	rig.Wag = (rig.Wag + (2.2 + 3.4 * sit) * dt) % TAU
	local wag = math.sin(rig.Wag) * (0.14 + 0.2 * sit) * (1 - run * 0.7) + math.sin(wave) * 0.1 * go * (1 - run) - rig.Bank * 0.1 + shakeTail * 0.4
	for i, speed in { 14, 9, 6 } do
		rig.TailYaw[i] = ease(rig.TailYaw[i], if i == 1 then wag else rig.TailYaw[i - 1] * 1.15, speed, dt)
	end
	local give = info.TailSwing
	turns.Tail1 = CFrame.Angles(-0.12 - info.TailUp + (-0.66 * run - 0.2 * trot - 1.05 * sit + math.sin(wave + 2.2) * 0.14 * run) * give - air * 0.3 - rear * 0.35 + impact * 0.25, rig.TailYaw[1] * give, 0)
	turns.Tail2 = CFrame.Angles(-0.18 * run - 0.12 * sit + math.sin(wave + 1.4) * 0.17 * run + math.sin(wave * 2) * 0.05 * go * (1 - run) - rear * 0.2, rig.TailYaw[2] * 0.9, 0)
	turns.Tail3 = CFrame.Angles(0.1 * go + math.sin(wave + 0.6) * 0.2 * run + math.sin(wave * 2 - 0.8) * 0.06 * go * (1 - run) - rear * 0.15, rig.TailYaw[3], 0)

	-- Legs: a paw stands still on the ground while the body goes over it, then lifts and swings on. Worked out from where the hip is.
	local duty = gait.WalkDuty + (gait.RunDuty - gait.WalkDuty) * run
	local reach = duty * stride / 2 * math.min(go * 1.2, 1)
	local lift = (gait.WalkLift + (gait.RunLift - gait.WalkLift) * run) * go * s
	local half = math.clamp(run / gait.TrotAt, 0, 1)
	local rest = math.clamp((run - gait.TrotAt) / (1 - gait.TrotAt), 0, 1)
	local body = rig.Bones[1].Step * turns.Body
	for _, leg in rig.Legs do
		local front = leg.Bend > 0
		local side = if leg.Id:sub(2, 2) == "L" then -1 else 1
		local steps = STEPS[leg.Id]
		local start = steps[1] + (steps[2] - steps[1]) * half + (steps[3] - steps[2]) * rest
		local at = (phase + start) % 1
		local along, up, paw = 0, 0, 0 -- ahead, off the ground, the paw's own tilt
		if at < duty then
			local through = at / duty
			along = reach * (1 - 2 * through)
			paw = -0.55 * smooth((through - 0.72) / 0.28) * go -- rolls off over the toes
		else
			local through = (at - duty) / (1 - duty)
			along = reach * (2 * smooth(through) - 1)
			up = math.sin(through * math.pi) ^ 0.8 * lift
			paw = (-0.55 * (1 - smooth(through * 1.6)) + 0.3 * bump(through, 0.5, 1.1)) * go
		end
		local folded = if lift > 0 then up / math.max(lift, 0.01) * go else 0
		local target = leg.Paw + Vector3.new(0, up, -along)
		if front then
			-- Rearing up: both paws up and ahead, one leading.
			local lead = if side == rig.StrikeLeg then 1 else 0.72
			target += Vector3.new(0, rear * 1.05 * lead, -(rear * 0.75 * lead + math.max(forward, 0) * 0.75)) * s
			paw -= rear * 0.7
			folded = math.max(folded, rear * 0.5)
		end
		local parent = body * rig.Bones[leg.Parent].Step * turns[rig.Bones[leg.Parent].Name]
		if air > 0 then
			-- In the air the paws go along with the body: front ahead, hind behind.
			local with = parent * (rig.Bones[leg.Hip].Step.Position + leg.Paw - rig.Bones[1].Step.Position - rig.Bones[leg.Parent].Step.Position - rig.Bones[leg.Hip].Step.Position)
			target = target:Lerp(with + Vector3.new(0, 0.3, if front then -0.5 else 0.45) * s, math.min(air * 1.6, 1))
			paw -= air * 0.5
		end
		local hip = parent * rig.Bones[leg.Hip].Step.Position
		local flat = parent:VectorToObjectSpace(target - hip)
		-- The hip also turns to the side, so that the paw stays put when the body rolls or sways over it.
		local out = flat.X - (leg.Paw.X - rig.Bones[1].Step.Position.X - rig.Bones[leg.Parent].Step.Position.X - rig.Bones[leg.Hip].Step.Position.X)
		local splay = math.clamp(math.atan2(out, math.max(-flat.Y, 0.2 * s)), -0.5, 0.5) * (1 - air)
		flat = Vector3.new(0, if flat.Y < 0 then -math.sqrt(flat.Y * flat.Y + out * out) else flat.Y, flat.Z)
		local third = if front then -0.75 * folded + crouch * 0.25 else 0.55 * folded + crouch * 0.35
		local one, two = bend(leg, Vector2.new(flat.Y, flat.Z), third)
		if not front and sit > 0 then
			-- Sitting on the hind legs: folded under it.
			one += (1.05 - info.SitTilt - one) * sit
			two += (-1.36 - two) * sit
			third += (1.38 - third) * sit
			splay *= 1 - sit
		end
		local hipTurn = CFrame.Angles(0, 0, splay) * tilt(one)
		turns[`{leg.Id}1`] = hipTurn
		turns[`{leg.Id}2`] = tilt(two)
		turns[`{leg.Id}3`] = tilt(third)
		-- The paw itself lies flat on the ground, however the leg stands.
		local four = (parent.Rotation * hipTurn * tilt(two + third)):Inverse() * tilt(paw)
		turns[`{leg.Id}4`] = if not front and sit > 0 then four:Lerp(tilt(-1.07), sit) else four
	end

	for _, pair in info.Bones do
		if pair[3] then
			turns[pair[1]] = CFrame.identity:Lerp(turns[pair[3]] or CFrame.identity, 0.5)
		end
	end

	-- Joints from the body outward, then the parts on them.
	local world: { CFrame } = table.create(#rig.Bones)
	for i, bone in rig.Bones do
		local parent = if bone.Parent == 0 then ground else world[bone.Parent]
		world[i] = parent * bone.Step * (turns[bone.Name] or CFrame.identity)
	end
	-- Long tails: a fan that closes and streams out behind at a run. A wave goes through each from the root to the tip.
	if #rig.Plumes > 0 then
		rig.Flow = (rig.Flow + (1.15 + 3.2 * go + 3 * run) * dt) % (TAU * 100)
		local rootAt, hangs
		for i, bone in rig.Bones do
			if bone.Name == "Tail1" then
				rootAt = (world[bone.Parent] * bone.Step).Position
				hangs = ground.Rotation:Lerp(world[bone.Parent].Rotation, 0.4)
			end
		end
		local floor = ground.Position
		local up = ground.UpVector
		for _, plume in rig.Plumes do
			local at = CFrame.new(rootAt) * hangs * CFrame.Angles(0, 0, -plume.Angle * (1 - 0.5 * run + 0.12 * sit)) * tilt(-(0.42 - 0.26 * run) - plume.Rise)
			for i, list in plume.Parts do
				local loose = 0.025 + 0.012 * i
				local wavy = rig.Flow - i * 0.55 + plume.Seed
				at *= CFrame.Angles(
					-(plume.Curl[i] or 0) * (1 - 0.65 * run) + math.sin(wavy) * loose * (1 + run) - air * 0.08,
					math.sin(wavy * 0.7 + plume.Seed) * loose * 1.1 + rig.TailYaw[math.min(i, 3)] * 0.11,
					0
				)
				-- Not into the ground.
				local along = -at.LookVector
				local clear = (at.Position + along * plume.Step - floor):Dot(up) - 0.22 * s
				if clear < 0 and math.abs(along:Dot(up)) < 0.95 then
					at = CFrame.new(at.Position) * CFrame.fromAxisAngle(along:Cross(up).Unit, math.min(-clear / plume.Step, 0.9)) * at.Rotation
				end
				plume.At[i] = at
				for _, index in list do
					rig.Places[index] = at * rig.Offsets[index]
				end
				at *= CFrame.new(0, 0, plume.Step)
			end
			rig.Tip = ground:PointToObjectSpace(at.Position)
		end
	end
	-- The ribbons start on the body; their ends drift, and trail behind at a run.
	for n, wisp in rig.Wisps do
		local from = if wisp.Bone > 0 then ground:ToObjectSpace(world[wisp.Bone]) * wisp.From else rig.Tip + wisp.From
		local drift = rig.Flow * 0.55 + wisp.Seed
		local to = wisp.To + Vector3.new(math.sin(drift) * 0.22, math.sin(drift * 0.8 + 1) * 0.18, math.cos(drift * 0.7) * 0.2 + run * 1.3 + go * 0.25) * s
		if wisp.Bone == 0 then
			to += rig.Tip
		end
		local out = (wisp.Out + Vector3.new(math.sin(drift * 0.9) * 0.4, math.cos(drift) * 0.35, run * 0.9)).Unit
		local into = (wisp.In + Vector3.new(math.cos(drift * 0.6) * 0.5, math.sin(drift * 0.7) * 0.5, run * 0.9)).Unit
		wisp.A.CFrame = CFrame.new(from) * along(out)
		wisp.B.CFrame = CFrame.new(to) * along(into)
	end
	if #rig.Bolts > 0 then
		if now > rig.NextBolt then
			local shown = rig.Bolts[math.random(#rig.Bolts)]
			local lit = rig.Bolts[1]:GetAttribute("Lit") == true
			for _, bolt in rig.Bolts do
				bolt.Transparency = if not lit and bolt == shown then 0.1 else 1
			end
			rig.Bolts[1]:SetAttribute("Lit", not lit)
			rig.NextBolt = now + (if lit then 1.4 + math.random() * 3.5 else 0.12 + math.random() * 0.08)
		end
	end
	for i, b in rig.PartBone do
		if b < 0 then
			continue
		end
		rig.Places[i] = (if b == 0 then ground else world[b]) * rig.Offsets[i]
	end
	local away = ground:Inverse()
	local tail = rig.Plumes[1]
	for _, follow in rig.Skin do
		local to = if follow.Piece > 0 then tail and tail.At[follow.Piece] else world[follow.Joint]
		if to then
			follow.Bone.CFrame = follow.Inside * (away * to)
		end
	end
	workspace:BulkMoveTo(rig.Parts, rig.Places, Enum.BulkMoveMode.FireCFrameChanged)
end

return PetRigs
