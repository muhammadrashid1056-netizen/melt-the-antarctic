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

-- A leg that is bent out to the side: from the body to the elbow, on to the foot.
type Arm = { Id: string, Parent: number, One: number, A: Vector3, B: Vector3, Foot: Vector3, Side: number, Front: boolean }

type Aura = { Middle: Attachment, Rings: { { A: Attachment, B: Attachment, Tilt: CFrame, Trail: Trail } }, Was: Vector3, Reach: Vector3, At: Vector3, Angle: number }

export type Rig = {
	Arms: { Arm },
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
	-- A pet that flies
	Fly: number, -- 0 on the ground, 1 in the air
	WingL: { Vector3 }, -- where its feathers start, from the body
	WingR: { Vector3 },
	Soft: { [string]: { number } }, -- values that follow their goal softly, and how fast they change
	Aura: Aura?, -- the light round a golden one
	Threads: { { Beam: Beam, Side: number } },
	Trails: { Trail },
	Move: string, -- how a penguin strikes this time
	Spray: ParticleEmitter?, -- snow that flies when it slides
}

-- What the controller tells the pose.
export type State = {
	Speed: number, -- studs per second
	Resting: number, -- seconds since it last moved
	Turning: number, -- radians per second
	Aim: Vector3?, -- the ice it strikes at
	Watch: Vector3?, -- what it looks at for a moment
	Left: number?, -- studs to the spot where it will stay
	Room: number?, -- studs from the ground to what is over it
	Slide: boolean?, -- it goes on its belly, however fast it is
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

-- The light round a golden pet: a soft shine, fine ribbons that run round it on tilted rings, small motes that rise.
local function buildAura(info: PetLookConfig.Species, root: BasePart, scale: number, low: boolean): Aura
	local look = PetLookConfig.Aura
	local middle = Instance.new("Attachment")
	middle.Name = "Aura"
	middle.Parent = root
	local reach = info.Aura * scale
	local rings = {}
	local shine = Instance.new("ParticleEmitter")
	shine.Texture = "rbxasset://textures/particles/smoke_main.dds"
	shine.Color = ColorSequence.new(look.Color)
	shine.LightEmission = 0.3
	shine.LightInfluence = 0
	shine.LockedToPart = true
	shine.Rate = 3
	shine.Lifetime = NumberRange.new(2.2, 2.8)
	shine.Speed = NumberRange.new(0)
	shine.Rotation = NumberRange.new(0, 360)
	shine.RotSpeed = NumberRange.new(-14, 14)
	shine.ZOffset = 2 * scale -- before the pet, or the ground cuts it off in a hard line
	local wide = (reach.Y + math.max(reach.X, reach.Z)) * 1.05
	shine.Size = NumberSequence.new(wide * 0.9, wide * 1.12)
	shine.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, look.Glow), NumberSequenceKeypoint.new(0.6, look.Glow), NumberSequenceKeypoint.new(1, 1) })
	shine.Parent = middle
	if not low then
		for i = 1, look.Ribbons do
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Parent = root
			b.Parent = root
			local trail = Instance.new("Trail")
			trail.Attachment0 = a
			trail.Attachment1 = b
			trail.Color = ColorSequence.new(look.Pale, look.Color)
			trail.LightEmission = 0.15
			trail.LightInfluence = 0
			trail.Lifetime = look.Tail
			trail.MinLength = 0.03
			trail.FaceCamera = true
			trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.2, 1), NumberSequenceKeypoint.new(1, 0) })
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) })
			trail.Parent = root
			table.insert(rings, { A = a, B = b, Trail = trail, Tilt = CFrame.Angles(0.3 * (if i % 2 == 0 then -1 else 1), 0, 0.42 * (if i % 2 == 0 then -1 else 1)) })
		end
		local motes = Instance.new("ParticleEmitter")
		motes.Texture = "rbxasset://textures/particles/fire_main.dds"
		motes.Color = ColorSequence.new(look.Pale, look.Color)
		motes.LightEmission = 0.8
		motes.LightInfluence = 0
		motes.Rate = look.Motes
		motes.Lifetime = NumberRange.new(1.2, 2.2)
		motes.Speed = NumberRange.new(0.5, 1.3)
		motes.SpreadAngle = Vector2.new(75, 75)
		motes.Acceleration = Vector3.new(0, 0.7, 0)
		motes.Drag = 0.8
		motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05 * scale), NumberSequenceKeypoint.new(0.3, 0.13 * scale), NumberSequenceKeypoint.new(1, 0) })
		motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(1, 1) })
		motes.Parent = middle
	end
	return { Middle = middle, Rings = rings, Was = root.Position, Reach = reach, At = Vector3.new(0, reach.Y * 0.8, 0), Angle = math.random() * TAU }
end

-- Follows the body, so that it flies, sits and slides along.
local function moveAura(rig: Rig, dt: number)
	local aura = rig.Aura :: Aura
	local root = rig.Model.PrimaryPart
	if not root then
		return
	end
	for _, bone in rig.Skin do
		if bone.Bone.Name == "Body" then
			local at = root.CFrame:PointToObjectSpace((bone.Bone :: any).TransformedWorldCFrame.Position)
			if at.Magnitude < 20 * rig.Scale then
				aura.At = aura.At:Lerp(at, 1 - math.exp(-14 * dt))
			end
			break
		end
	end
	aura.Middle.Position = aura.At
	-- Moved at once, not on its feet: no streak across the map.
	if (root.Position - aura.Was).Magnitude > 8 then
		for _, ring in aura.Rings do
			ring.Trail:Clear()
		end
	end
	aura.Was = root.Position
	aura.Angle += PetLookConfig.Aura.Turn * dt
	for i, ring in aura.Rings do
		local a = aura.Angle * (if i % 2 == 0 then -1.12 else 1) + i / #aura.Rings * TAU
		local place = aura.At + ring.Tilt * Vector3.new(math.cos(a) * aura.Reach.X, math.sin(a * 0.5 + i) * 0.12 * aura.Reach.Y, math.sin(a) * aura.Reach.Z)
		-- Not into the ground.
		place = Vector3.new(place.X, math.max(place.Y, 0.2), place.Z)
		local half = Vector3.new(0, PetLookConfig.Aura.Width * rig.Scale / 2, 0)
		ring.A.Position = place + half
		ring.B.Position = place - half
	end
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
	if golden then
		rarity = #info.Looks -- there is one golden form: the highest shape
	end
	local look = info.Looks[math.clamp(rarity, 1, #info.Looks)]
	local coat = if golden then info.Golden else look.Coat
	local model = source:Clone()
	local scale = info.Size * PetLookConfig.GetScale(rarity, golden)
	model:ScaleTo(model:GetScale() * scale)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return nil
	end

	local bones: { Bone } = {}
	local index: { [string]: number } = {}
	local pivots: { [string]: Vector3 } = {}
	-- Joints without an attribute are where the skin's bones are (a model can't hold as many attributes as an owl has feathers).
	local rests: { [string]: Vector3 } = {}
	local sourceRoot = source.PrimaryPart
	for _, part in source:GetChildren() do
		if part:IsA("MeshPart") and part:GetAttribute("Skin") and sourceRoot then
			for _, bone in part:GetChildren() do
				if bone:IsA("Bone") then
					rests[bone.Name] = (sourceRoot.CFrame:ToObjectSpace(part.CFrame) * bone.CFrame).Position
				end
			end
			break
		end
	end
	for i, pair in info.Bones do
		local name, parent = pair[1], pair[2]
		local at = source:GetAttribute(`Pivot_{pair[3] or name}`) or rests[name] or source:GetAttribute("Pivot_Chest")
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
				if part:GetAttribute("Glows") and (look.MarksGlow or golden) then
					part.Material = Enum.Material.Neon
					if golden then
						part.Color = PetLookConfig.Aura.Neon
					end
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
			if golden and info.GoldenSmooth and (from or part:GetAttribute("Paint") == "Ice") then
				part:Destroy()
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
			if paint == "Mark" and (look.MarksGlow or golden) then
				part.Material = Enum.Material.Neon
				if golden then
					part.Color = PetLookConfig.Aura.Neon
				end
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
		local colors = if golden then { coat.Tail, coat.TailMid or coat.Tail, coat.Tip } else tails.Colors or { coat.Tail, coat.Coat, coat.Tip }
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
			beam.Color = ColorSequence.new(if golden then PetLookConfig.Aura.Pale else look.Wisps, if golden then PetLookConfig.Aura.Color else look.Wisps:Lerp(Color3.fromRGB(20, 110, 200), 0.6))
			beam.FaceCamera = true
			beam.LightEmission = if golden then 0.15 else 0.6
			beam.LightInfluence = 0
			beam.Segments = if low then 10 else 18
			local wide = line.Width * scale * (if golden then 0.55 else 1)
			beam.Width0 = wide
			beam.Width1 = wide * 0.2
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

	local wingL: { Vector3 }, wingR: { Vector3 } = {}, {}
	for i = 1, 9 do
		if pivots[`WL{i}`] and pivots[`WR{i}`] then
			table.insert(wingL, pivots[`WL{i}`] - pivots.Body)
			table.insert(wingR, pivots[`WR{i}`] - pivots.Body)
		end
	end

	-- Threads of light along the wings, trails behind their ends.
	local threads: { { Beam: Beam, Side: number } } = {}
	local trails: { Trail } = {}
	if look.Threads and not low then
		local color = if golden then coat.Light else look.Threads
		local at: { [string]: Attachment } = {}
		for _, bone in skin do
			at[bone.Bone.Name] = bone.Bone
		end
		for side = -1, 1, 2 do
			local name = if side < 0 then "L" else "R"
			for _, line in { { "W1", "W5", 0.07 }, { "W3", "V7", 0.05 }, { "V2", "V6", 0.05 }, { "W6", "V9", 0.06 } } do
				local a, b = at[line[1]:sub(1, 1) .. name .. line[1]:sub(2)], at[line[2]:sub(1, 1) .. name .. line[2]:sub(2)]
				if a and b then
					local beam = Instance.new("Beam")
					beam.Attachment0 = a
					beam.Attachment1 = b
					beam.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
					beam.FaceCamera = true
					beam.LightEmission = 0.7
					beam.LightInfluence = 0
					beam.Segments = 14
					beam.Width0 = line[3] * scale
					beam.Width1 = line[3] * 0.4 * scale
					beam.ZOffset = 0.15
					beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.15), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) })
					beam.Parent = root
					table.insert(threads, { Beam = beam, Side = side })
				end
			end
			for _, ends in { { `V{name}8`, `V{name}9` }, { `V{name}5`, `V{name}6` } } do
				if at[ends[1]] and at[ends[2]] then
					local trail = Instance.new("Trail")
					trail.Attachment0 = at[ends[1]]
					trail.Attachment1 = at[ends[2]]
					trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
					trail.LightEmission = 0.6
					trail.LightInfluence = 0
					trail.Lifetime = 0.55
					trail.MinLength = 0.05
					trail.FaceCamera = true
					trail.WidthScale = NumberSequence.new(0.18, 0)
					trail.Transparency = NumberSequence.new(0.65, 1)
					trail.Enabled = false
					trail.Parent = root
					table.insert(trails, trail)
				end
			end
		end
	end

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

	local arms: { Arm } = {}
	if info.Crawls then
		for _, id in { "FL", "FR", "BL", "BR" } do
			local a, b, c = pivots[`{id}1`], pivots[`{id}2`], pivots[`{id}3`]
			table.insert(arms, { Id = id, Parent = bones[index[`{id}1`]].Parent, One = index[`{id}1`], A = b - a, B = c - b, Foot = c, Side = if id:sub(2) == "L" then -1 else 1, Front = id:sub(1, 1) == "F" })
		end
	end

	if (look.Light or golden) and not low then
		local light = Instance.new("PointLight")
		light.Color = if golden then PetLookConfig.Aura.LightColor else look.Glow or Color3.fromRGB(130, 205, 255)
		light.Brightness = if golden then PetLookConfig.Aura.Light else 0.7
		light.Range = if golden then PetLookConfig.Aura.Range else 8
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

	local spray: ParticleEmitter? = nil
	if info.Slides and not low then
		local front = Instance.new("Attachment")
		front.Position = Vector3.new(0, 0.2, -0.5) * scale
		front.Parent = root
		local snow = Instance.new("ParticleEmitter")
		snow.Texture = "rbxasset://textures/particles/smoke_main.dds"
		snow.Color = ColorSequence.new(Color3.fromRGB(226, 236, 242))
		snow.LightInfluence = 1
		snow.Rate = 16
		snow.Lifetime = NumberRange.new(0.35, 0.7)
		snow.Speed = NumberRange.new(1.5, 3.5)
		snow.EmissionDirection = Enum.NormalId.Top
		snow.SpreadAngle = Vector2.new(70, 70)
		snow.Acceleration = Vector3.new(0, -7, 0)
		snow.Rotation = NumberRange.new(0, 360)
		snow.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25 * scale), NumberSequenceKeypoint.new(1, 0.8 * scale) })
		snow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
		snow.Enabled = false
		snow.Parent = front
		spray = snow
	end
	if look.Embers and not low then
		local back = Instance.new("Attachment")
		back.Position = Vector3.new(0, 2.7, -0.2) * scale
		back.Parent = root
		local embers = Instance.new("ParticleEmitter")
		embers.Texture = "rbxasset://textures/particles/fire_main.dds"
		embers.Color = ColorSequence.new(if golden then Color3.fromRGB(255, 214, 130) else look.Embers)
		embers.LightEmission = 0.8
		embers.LightInfluence = 0
		embers.Rate = 7
		embers.Lifetime = NumberRange.new(0.9, 1.7)
		embers.Speed = NumberRange.new(0.8, 1.8)
		embers.SpreadAngle = Vector2.new(40, 40)
		embers.Drag = 0.6
		embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.04) })
		embers.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(1, 1) })
		embers.Parent = back
	end

	return {
		Arms = arms,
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
		Fly = 0,
		WingL = wingL,
		WingR = wingR,
		Soft = {},
		Aura = if golden then buildAura(info, root, scale, low) else nil,
		Threads = threads,
		Trails = trails,
		Move = "",
		Spray = spray,
	}
end

-- How long a species' strike takes.
local function strikeSeconds(species: string): number
	local info = PetLookConfig.Species[species]
	return if info.Flies then PetLookConfig.Strike.FlySeconds elseif info.Pounce then PetLookConfig.Strike.PounceSeconds else PetLookConfig.Strike.Seconds
end

-- Another way to go at the ice than the last time.
local function pickMove(last: string): string
	local sum = 0
	for name, move in PetLookConfig.Moves do
		sum += if name == last then 0 else move.Share
	end
	local at = math.random() * sum
	for name, move in PetLookConfig.Moves do
		if name ~= last then
			at -= move.Share
			if at <= 0 then
				return name
			end
		end
	end
	return "Slap"
end

-- Rears up and slams both front paws down, or pounces, or whatever its kind does. Returns the seconds until each hit on the ice.
function PetRigs.Strike(rig: Rig, species: string): { number }
	local now = os.clock()
	if PetLookConfig.Species[species].Slides then
		local running = PetLookConfig.Moves[rig.Move]
		if running and now - rig.StrikeAt < running.Seconds - 0.12 then
			return {} -- still at the last one, which has its own hits
		end
		rig.Move = pickMove(rig.Move)
		rig.StrikeAt = now
		rig.StrikeLeg = -rig.StrikeLeg
		return PetLookConfig.Moves[rig.Move].Hits
	end
	if now - rig.StrikeAt >= strikeSeconds(species) then
		rig.StrikeAt = now
		rig.StrikeLeg = -rig.StrikeLeg
	end
	local strike = PetLookConfig.Strike
	local info = PetLookConfig.Species[species]
	return { if info.Flies then strike.FlySeconds * strike.FlyLands elseif info.Pounce then strike.PounceSeconds * strike.PounceLands else strike.Seconds * strike.Lands }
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

local IDLE_SECONDS: { [string]: number } = { Howl = 3.6, Shake = 1.9, Sniff = 2.8, Stretch = 2.6, Swivel = 4.4, Lick = 2.4, PushUp = 2.6, Tail = 3, Flap = 1.9, Preen = 3.4, Call = 2.8 }

-- Joints from the body outward, tails, ribbons, sparks, and then everything goes to its place at once.
local function place(rig: Rig, ground: CFrame, info: PetLookConfig.Species, now: number, dt: number, go: number, run: number, sit: number, air: number)
	local turns = rig.Turns
	local s = rig.Scale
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


-- Follows a goal without a jerk: it speeds up and slows down softly (a critically damped spring).
local function follow(rig: Rig, name: string, goal: number, quick: number, dt: number): (number, number)
	local at = rig.Soft[name]
	if not at then
		at = { goal, 0 }
		rig.Soft[name] = at
	end
	local off = at[1] - goal
	local carry = (at[2] + quick * off) * dt
	local fade = math.exp(-quick * dt)
	at[2] = (at[2] - quick * carry) * fade
	at[1] = goal + (off + carry) * fade
	return at[1], at[2]
end

-- How a wing is held at the moment.
type Beat = {
	Fold: number, -- 0 spread, 1 folded on its side
	Phase: number,
	Strong: number, -- radians it goes up and down
	Held: number, -- where it is held between beats
	Lift: number, -- how much higher its end is held
	Flex: number, -- drawn in at the wrist
}

-- The feathers of a wing, from the body out. The beat runs along it as a wave, so that its end comes after its root; on the way up it is
-- drawn in at the wrist, and the feathers bend with the air.
local function wing(rig: Rig, side: number, beat: Beat)
	local shape = PetLookConfig.Wing
	local s = rig.Scale
	local turns = rig.Turns
	local name = if side < 0 then "L" else "R"
	local rests = if side < 0 then rig.WingL else rig.WingR
	local fold, spread = beat.Fold, 1 - beat.Fold
	local at = rests[1] + Vector3.new(side * 0.03, 0.03, 0.02) * fold * s
	local rising = math.max(math.cos(beat.Phase - 0.5), 0)
	local flex = (beat.Flex + rising * rising * beat.Strong * 0.75) * spread
	for i, rest in rests do
		local out = (i - 1) / 8
		local late = beat.Phase - shape.Lag * out
		local up = (math.sin(late) * beat.Strong * (0.8 + 0.5 * out) + beat.Held + beat.Lift * out * out - flex * 0.35 * out) * spread - 1.32 * fold
		local swing = CFrame.Angles(0, -side * up, 0)
		local lean = math.rad(shape.Feather[i])
		-- Folded, all of them lie down along its side, the ends a little to the back, close to it.
		local down = lean + (math.rad(99 + 12 * out) - lean) * fold + flex * 0.5 * out
		-- The back edge gives way to the air: up while the wing goes down, down while it goes up.
		local give = math.cos(late - 0.25) * beat.Strong * spread
		turns[`W{name}{i}`] = CFrame.new(at - rest) * swing * CFrame.Angles(0.13 * fold + give * (0.12 + 0.2 * out), 0, -side * (down - lean))
		turns[`V{name}{i}`] = CFrame.Angles(math.cos(late - 0.8) * beat.Strong * spread * (0.28 + 0.4 * out) - beat.Lift * 0.5 * out * spread, 0, 0)
		local nextRest = rests[i + 1]
		if nextRest then
			local step = nextRest - rest
			local slope = math.atan2(-step.Y, step.X * side)
			slope += (math.rad(62) - slope) * fold + flex * (if out < 0.45 then -0.35 else 0.75)
			at += swing * Vector3.new(side * math.cos(slope), -math.sin(slope), 0) * step.Magnitude * (1 - 0.72 * fold)
		end
	end
end

-- A pet that flies. It gathers speed and height together, beats hard to climb and to hover, glides in between, leans into its turns, comes
-- down on the way to its spot, flares and lands. At the ice it draws back and goes at it with its claws.
local function poseBird(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	local shape = PetLookConfig.Wing
	local strikes = PetLookConfig.Strike
	local now = os.clock()
	local s = rig.Scale
	local turns = rig.Turns

	local striking = (now - rig.StrikeAt) / strikes.FlySeconds
	local strike = if striking >= 0 and striking < 1 then striking else -1
	local run = follow(rig, "Run", smooth((state.Speed - 2) / 9), 3.2, dt)
	local bank = follow(rig, "Bank", math.clamp(state.Turning, -2.6, 2.6), 3.4, dt)
	local push = follow(rig, "Push", math.clamp((state.Speed - rig.LastSpeed) / math.max(dt, 1 / 240) / 12, -1, 1), 4, dt)
	rig.LastSpeed = state.Speed

	-- Height: 1 is as high as it flies. Coming to its spot it is already on the way down.
	local up = state.Speed > 0.9 or state.Aim ~= nil or strike >= 0
	local goal = if up then 0.8 + 0.4 * run else 0
	if up and state.Left and state.Aim == nil and strike < 0 then
		goal *= smooth((state.Left - 0.6) / (5 * s))
	end
	local top = info.Flies or 2
	if state.Room then
		goal = math.min(goal, math.max((state.Room / s - 3.1) / top, 0.12))
	end
	local lift, climbing = follow(rig, "Lift", goal, 2.5, dt)
	lift = math.max(lift, 0)
	rig.Fly = lift
	local fly = smooth(lift / 0.45)
	local flare = math.clamp(-climbing * 1.5, 0, 1) * (1 - smooth((lift - 0.35) / 0.5)) * fly
	local open = follow(rig, "Open", if up or lift > 0.1 then 1 else 0, if up then 9 else 5, dt)

	local calm = not up and lift < 0.03
	if not calm then
		rig.NextIdle = math.max(rig.NextIdle, now + 2.5)
		rig.IdleAt = math.min(rig.IdleAt, now - 10)
	elseif now > rig.NextIdle then
		rig.Idle = info.Idles[math.random(#info.Idles)]
		rig.IdleAt = now
		rig.NextIdle = now + PetLookConfig.Gait.IdleEvery.Min + math.random() * (PetLookConfig.Gait.IdleEvery.Max - PetLookConfig.Gait.IdleEvery.Min)
	end
	local idle = (now - rig.IdleAt) / (IDLE_SECONDS[rig.Idle] or 1)
	local idling = if idle < 1 then smooth(idle * 4) * smooth((1 - idle) * 3) else 0
	local stretch = if rig.Idle == "Stretch" then idling else 0
	local swivel = if rig.Idle == "Swivel" and idle < 1 then idle else 0
	local shaking = if rig.Idle == "Shake" and idle < 1 then now - rig.IdleAt else -1
	local function shaken(delay: number): number
		local t = shaking - delay
		return if shaking < 0 or t <= 0 or t >= 1.3 then 0 else math.sin(t * 25) * smooth(t * 4) * (1 - smooth((t - 0.45) / 0.85))
	end

	-- The strike: back and up with high wings, then forward, claws first, and away again.
	local pull, dive = 0, 0
	if strike >= 0 then
		local lands = strikes.FlyLands
		pull = smooth(strike / (lands * 0.55)) * (1 - smooth((strike - lands * 0.5) / (lands * 0.5)))
		dive = if strike < lands then smooth((strike - lands * 0.5) / (lands * 0.5)) else 1 - smooth((strike - lands) / (1 - lands))
	end

	-- How hard it works: a few beats, then a glide.
	local rhythm = smooth(math.sin(now * 0.75 + rig.Seed) * 1.7 + (shape.Glide - 0.5) * 3 + 0.5) * smooth((run - 0.4) * 2.5)
	local work = (0.72 - 0.22 * run) * (1 - rhythm * 0.95) + math.max(climbing, 0) * 0.5 + flare * 0.3 + math.max(push, 0) * 0.15
	local strong = follow(rig, "Strong", math.clamp(work, 0.03, 0.95), 4.5, dt)
	local gliding = 1 - smooth(strong / 0.4)
	-- The way down is quicker than the way up.
	rig.Phase = (rig.Phase + shape.Beat * (1 + 0.3 * (1 - run) + flare * 0.2) * (1 - 0.22 * math.cos(rig.Phase)) * (1 - gliding * 0.45) * dt) % TAU
	local phase = rig.Phase
	local held = 0.1 + gliding * 0.1 + math.sin(now * 1.7 + rig.Seed) * 0.03 * gliding + (pull * 0.7 + dive * 0.45)
	local beats = strong * (1 - 0.65 * math.max(pull, dive))
	local breath = math.sin(now * 2 + rig.Seed)
	for side = -1, 1, 2 do
		local ruffle = math.abs(shaken(0.15)) * 0.16
		-- In a turn the outer wing is held higher, the inner one drawn in a little.
		local outer = -bank * side * 0.09 * fly
		wing(rig, side, {
			Fold = math.clamp((1 - open) * (1 - stretch * 0.95) - ruffle, 0, 1),
			Phase = phase,
			Strong = beats * open,
			Held = held * open + stretch * (0.4 + math.sin(now * 3.2) * 0.03) + outer,
			Lift = 0.14 + gliding * 0.3 + pull * 0.35 + stretch * 0.25,
			Flex = math.max(bank * side, 0) * 0.08 * fly + dive * 0.3 + run * gliding * 0.12,
		})
	end

	-- The body: every beat down lifts it a little. Upright on the ground and in front of the ice, long when it is fast.
	local heave = math.cos(phase + 0.25) * strong * 0.13 * fly
	local drift = (math.sin(now * 0.8 + rig.Seed) * 0.1 - gliding * 0.12 * run) * fly
	local pitch = follow(rig, "Pitch", -0.1 * (1 - fly) - (0.4 + 0.88 * run) * fly - push * 0.22 * fly + flare * 0.75 - climbing * -0.12 * run, 4.5, dt)
	pitch += pull * 0.35 + dive * 0.7 + math.sin(phase + 0.6) * strong * 0.07 * fly
	local sway = math.sin(now * 0.63 + rig.Seed * 2) * 0.12 * fly * (1 - run)
	local lean = bank * 0.3 * fly + sway * 0.5
	turns.Body = CFrame.new(sway * s, (top * lift + heave + drift * math.min(lift, 1) + pull * 0.35 - dive * 0.7 + breath * 0.008 * (1 - fly)) * s, (pull * 0.55 - dive * 1.1) * s)
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.Angles(0, -lean + shaken(0.1) * 0.1, lean * 0.35 * (1 - run))

	-- Its head stays level whatever the body does, turns far round and tips to the side when something is of interest.
	local yaw, look = 0, 0
	if state.Aim or state.Watch then
		local to = ground:PointToObjectSpace((state.Aim or state.Watch) :: Vector3) - Vector3.new(0, (1.9 + top * lift) * s, 0)
		yaw = math.clamp(math.atan2(-to.X, -to.Z), -1.4, 1.4)
		look = math.clamp(math.atan2(to.Y, math.max(Vector3.new(to.X, 0, to.Z).Magnitude, 0.1)), -0.7, 0.6)
	elseif fly < 0.3 then
		if now > rig.NextGlance then
			rig.NextGlance = now + 1.2 + math.random() * 3.2
			local away = math.random() < 0.7
			rig.GlanceYaw = if away then (math.random() - 0.5) * 2.7 else 0
			rig.GlancePitch = if away then (math.random() - 0.4) * 0.5 else 0
		end
		yaw, look = rig.GlanceYaw * (1 - idling), rig.GlancePitch * (1 - idling)
	else
		yaw = bank * 0.2
	end
	if swivel > 0 then
		-- Slowly all the way round one side, a pause, then the other.
		yaw = (smooth(swivel * 4) - 2 * smooth((swivel - 0.42) * 4) + smooth((swivel - 0.78) * 4.5)) * 2.2
	end
	rig.LookYaw = follow(rig, "Yaw", yaw, 9, dt)
	rig.LookPitch = follow(rig, "Look", look, 7, dt)
	local tip = follow(rig, "Tip", rig.GlancePitch * (1 - fly) * 0.9, 6, dt)
	turns.Head = CFrame.identity:Lerp(turns.Body.Rotation:Inverse(), 0.93) * CFrame.Angles(0, rig.LookYaw + shaken(0) * 0.35, 0) * CFrame.Angles(rig.LookPitch * 0.8, 0, tip + lean * 0.12)

	-- Legs: stand level, trail behind in flight and reach out for the ground and the ice.
	local grab = math.max(dive, pull * 0.5, flare)
	local dangle = math.sin(phase - 0.8) * strong * 0.12 * fly
	for side = -1, 1, 2 do
		local name = if side < 0 then "L" else "R"
		local tucked = fly * (1 - grab)
		turns[`Leg{name}1`] = CFrame.new(0, 0.08 * tucked * s, 0) * CFrame.Angles(-pitch * (1 - fly) - 0.45 * tucked + 1.1 * grab * fly + dangle, 0, side * 0.12 * grab)
		turns[`Leg{name}2`] = tilt(0.35 * grab * fly - 0.7 * tucked + dangle)
	end

	-- The tail: closed on the ground, spread to brake and to turn, twisted against the turn. The plumes follow in a slow wave.
	local fan = 0.35 + fly * 0.45 + math.max(flare, pull) * 0.6 + stretch * 0.4 + math.abs(bank) * 0.08 * fly
	local flick = math.sin(phase - 1.1) * strong * 0.16 * fly
	for i = 1, 5 do
		turns[`T{i}`] = CFrame.Angles(0.42 * (1 - fly) + flare * 0.5 + flick + shaken(0.3) * 0.1, bank * 0.12 * fly, math.rad((i - 3) * shape.TailFan) * (fan - 1))
	end
	rig.Flow = (rig.Flow + (1.6 + 2.2 * run) * dt) % (TAU * 100)
	for n = 1, 3 do
		for k = 1, 5 do
			local wavy = rig.Flow - k * 0.75 + n * 1.3
			-- Standing: back over the ground, not into it. Hanging down when it hovers, streaming out when it is fast.
			local lies = if k == 1 then 0.56 elseif k == 2 then 0.48 elseif k == 3 then 0.34 else 0.06
			turns[`Q{n}{k}`] = CFrame.Angles(
				-lies * (1 - fly) + math.sin(wavy) * (0.05 + 0.04 * k) * (0.2 + 0.8 * fly) + flick * 0.3 - pitch * 0.12 * fly * (1 - run) + math.max(climbing, 0) * 0.08 * fly,
				0,
				math.sin(wavy * 0.6 + n) * 0.07 * fly + bank * 0.09 * fly + (if k == 1 then (n - 2) * 0.12 * fly else 0)
			)
		end
	end

	-- Threads of light on its wings, and what they leave in the air.
	for n, thread in rig.Threads do
		thread.Beam.Enabled = open > 0.5
		local bow = math.sin(rig.Flow * 1.7 + n * 2.1) * 0.35 + math.sin(rig.Flow * 2.9 + n) * 0.15
		thread.Beam.CurveSize0 = (0.35 + bow) * thread.Side * s
		thread.Beam.CurveSize1 = (0.35 - bow) * thread.Side * s
	end
	for _, trail in rig.Trails do
		trail.Enabled = fly > 0.6 and state.Speed > 2.5
	end
	place(rig, ground, info, now, dt, math.clamp(state.Speed / 3, 0, 1), run, 1 - fly, 0)
end

-- The turn that brings one direction to another the shortest way.
local function toward(from: Vector3, to: Vector3): CFrame
	local axis = from:Cross(to)
	local size = axis.Magnitude
	return if size < 1e-5 then CFrame.identity else CFrame.fromAxisAngle(axis / size, math.atan2(size, from:Dot(to)))
end

-- A pet that crawls: its feet hold on to the ground, or the wall, while the spine winds from side to side over them; the wave runs on
-- through the tail. It holds its head still and turns it quickly. Lies flat to rest, does push-ups, licks its eye, waves its tail.
local function poseGecko(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	local walk = PetLookConfig.Walk
	local strikes = PetLookConfig.Strike
	local now = os.clock()
	local s = rig.Scale
	local turns = rig.Turns

	local go = follow(rig, "Go", if state.Speed > 0.5 then 1 elseif math.abs(state.Turning) > 0.8 then 0.5 else 0, 11, dt)
	local run = follow(rig, "Run", smooth((state.Speed - 4) / 9), 6, dt)
	local bank = follow(rig, "Bank", math.clamp(state.Turning, -3, 3), 6, dt)
	local striking = (now - rig.StrikeAt) / strikeSeconds(species)
	local strike = if striking >= 0 and striking < 1 then striking else -1
	-- Coils back, rears up, slaps the ice with both hands; the tail whips after it.
	local coil, rear, forward, impact = 0, 0, 0, 0
	if strike >= 0 then
		local lands = strikes.Lands
		local top = lands - 0.13
		coil = bump(strike, 0, 0.36)
		rear = if strike < top then smooth((strike - 0.08) / (top - 0.08)) else math.max(0, 1 - ((strike - top) / 0.13) ^ 2)
		forward = smooth((strike - 0.24) / (lands - 0.24)) * (1 - smooth((strike - lands - 0.08) / (0.92 - lands)))
		impact = if strike > lands then (1 - smooth((strike - lands) / (1 - lands))) * math.min((strike - lands) / 0.05, 1) else 0
	end

	local calm = state.Speed < 0.3 and state.Aim == nil and strike < 0
	if not calm then
		rig.NextIdle = math.max(rig.NextIdle, now + 2.5)
		if state.Speed > 1 or strike >= 0 then
			rig.IdleAt = math.min(rig.IdleAt, now - 10)
		end
	elseif now > rig.NextIdle then
		rig.Idle = info.Idles[math.random(#info.Idles)]
		if rig.Sit > 0.3 and rig.Idle == "PushUp" then
			rig.Idle = "Lick"
		end
		rig.IdleAt = now
		rig.NextIdle = now + PetLookConfig.Gait.IdleEvery.Min + math.random() * (PetLookConfig.Gait.IdleEvery.Max - PetLookConfig.Gait.IdleEvery.Min)
	end
	local idle = (now - rig.IdleAt) / (IDLE_SECONDS[rig.Idle] or 1)
	local idling = if idle < 1 then smooth(idle * 5) * smooth((1 - idle) * 4) else 0
	local lick = if rig.Idle == "Lick" and idle < 1 then idle else 0
	local pushing = if rig.Idle == "PushUp" then idling else 0
	local waving = if rig.Idle == "Tail" then idling else 0
	rig.Sit = follow(rig, "Sit", if state.Resting > walk.SitAfter and strike < 0 and pushing == 0 then 1 else 0, if state.Speed > 0.5 then 10 else 2.6, dt)
	local sit = rig.Sit

	local stride = (info.WalkStride + (info.RunStride - info.WalkStride) * run) * s
	rig.Phase = (rig.Phase + math.max(state.Speed, math.min(math.abs(state.Turning), 3) * 0.6) / stride * dt) % 1
	local phase = rig.Phase
	local wave = phase * TAU

	-- Where it looks: short, quick turns of the head, then still.
	local yaw, pitch, tip = 0, 0, 0
	local aim = state.Aim or state.Watch
	if aim then
		local to = ground:PointToObjectSpace(aim) - Vector3.new(0, 0.9, -1.1) * s
		yaw = math.clamp(math.atan2(-to.X, -to.Z), -0.9, 0.9)
		pitch = math.clamp(math.atan2(to.Y, math.max(Vector3.new(to.X, 0, to.Z).Magnitude, 0.1)), -0.4, 0.6)
	elseif go < 0.4 then
		if now > rig.NextGlance then
			rig.NextGlance = now + 0.8 + math.random() * 2.8
			local away = math.random() < 0.7
			rig.GlanceYaw = if away then (math.random() - 0.5) * 1.5 else 0
			rig.GlancePitch = if away then (math.random() - 0.3) * 0.5 else 0
		end
		yaw, pitch = rig.GlanceYaw * (1 - idling), rig.GlancePitch * (1 - idling)
		tip = rig.GlancePitch * 0.5
	else
		yaw = bank * 0.2
	end
	rig.LookYaw = follow(rig, "Yaw", yaw, 15, dt)
	rig.LookPitch = follow(rig, "Look", pitch, 13, dt)
	local tipped = follow(rig, "Tip", tip * (1 - sit), 10, dt)

	-- The spine: the shoulder goes ahead on the side whose hand reaches out, the hip on the other side.
	rig.Breath = (rig.Breath + (2.1 + run * 3) * dt) % TAU
	local breath = math.sin(rig.Breath)
	local wind = go * (0.24 + 0.1 * run)
	local curve = bank * 0.09
	local chest, hips = -math.cos(wave) * wind + curve, math.cos(wave) * wind * 1.1 - curve
	local push = pushing * (0.5 + 0.5 * math.sin((now - rig.IdleAt) * 9 - 1.5))
	local height = -info.SitDrop * sit - 0.03 * go + 0.06 * run + math.sin(wave * 2) * 0.014 * go + breath * 0.006 - coil * 0.12 + rear * 0.1 - impact * 0.12 + push * 0.17 - pushing * 0.1
	local bodyPitch = push * 0.12 + rear * 0.3 - impact * 0.06
	turns.Body = CFrame.new(-math.sin(wave) * 0.045 * go * s, height * s, (coil * 0.2 - forward * 0.5) * s) * CFrame.Angles(bodyPitch, 0, math.sin(wave) * 0.05 * go - bank * 0.03 * run)
	turns.Chest = CFrame.Angles(rear * 0.34 - impact * 0.1 + breath * 0.008, chest, 0)
	turns.Rear = CFrame.Angles(-rear * 0.22 - push * 0.08, hips, 0)
	local level = -(bodyPitch + rear * 0.34) * 0.75
	turns.Neck = CFrame.Angles(level * 0.5 + rig.LookPitch * 0.4 - sit * 0.1 + run * 0.05, -chest * 0.55 + rig.LookYaw * 0.45, 0)
	-- Licking: the head tips, the tongue comes out and wipes up over the eye.
	local side = if math.floor(rig.IdleAt * 7) % 2 == 0 then 1 else -1
	local out = if lick > 0 then smooth((lick - 0.12) * 6) * (1 - smooth((lick - 0.74) * 7)) else 0
	local wipe = if lick > 0 then smooth((lick - 0.26) * 5) * (1 - 0.45 * bump(lick, 0.42, 0.66)) * (1 - smooth((lick - 0.7) * 7)) else 0
	turns.Head = CFrame.Angles(level * 0.4 + rig.LookPitch * 0.6 + math.sin(wave * 2 + 0.6) * 0.02 * go, -chest * 0.4 + rig.LookYaw * 0.55, tipped + out * side * -0.16 + math.sin(wave) * -0.04 * go)
	turns.Jaw = tilt(-0.3 * rear - 0.16 * out - 0.012 * (1 + math.sin(rig.Breath * 3)))
	turns.Tongue1 = CFrame.new(side * wipe * 0.1 * s, wipe * 0.05 * s, (-0.6 * out) * s) * CFrame.Angles(0.55 * wipe - 0.25 * (out - wipe), -side * 0.75 * wipe, 0)
	turns.Tongue2 = CFrame.Angles(1.15 * wipe - 0.3 * (out - wipe), -side * 0.95 * wipe, 0)
	local flare = math.max(rear, waving * 0.7, impact) - 0.35 * run - 0.25 * sit + math.sin(now * 1.4 + rig.Seed) * 0.06
	for hand = -1, 1, 2 do
		turns[if hand < 0 then "FrillL" else "FrillR"] = CFrame.Angles(0, hand * (0.42 * flare - 0.1), 0)
	end

	-- The tail: the wave of the spine runs on through it, later at each piece. Curls round it at rest, lifts to wave, whips at a strike.
	rig.Flow = (rig.Flow + (1.1 + 1.5 * waving) * dt) % (TAU * 100)
	local lash = if strike > 0.3 then math.sin((strike - 0.3) * 11) * (1 - smooth((strike - 0.45) / 0.55)) else 0
	local bent = follow(rig, "Bent", bank, 3, dt)
	local curl = if rig.Seed % 2 < 1 then 1 else -1
	for i = 1, 7 do
		local t = i / 7
		turns[`Tail{i}`] = CFrame.Angles(
			-- Not into the ground: what the body sinks or tips, the root of the tail makes good.
			(if i == 1 then -bodyPitch * 0.9 + rear * 0.22 - sit * 0.1 - go * 0.02 elseif i < 4 then sit * 0.05 else 0)
				- waving * (if i < 3 then 0.3 elseif i < 5 then 0.12 else -0.12) - rear * (if i < 4 then 0.13 else -0.04)
				- run * (if i < 3 then 0.06 elseif i > 5 then -0.05 else 0),
			(if i == 1 then -hips * 0.6 else 0)
				+ math.cos(wave - i * 0.72) * wind * (0.55 + 0.75 * t)
				+ math.sin(rig.Flow - i * 0.62 + rig.Seed) * (0.045 + 0.05 * t) * (1 - go * 0.7)
				+ curl * sit * (0.16 + 0.22 * t)
				- bent * 0.05 * (0.5 + t)
				+ lash * (0.12 + 0.2 * t) * rig.StrikeLeg
				+ waving * math.sin(now * 6.5 - i * 0.8) * 0.3 * t * t,
			0
		)
	end

	-- Legs: a foot stays where it is while the body winds past it, then lifts and reaches ahead.
	local duty = 0.6 - 0.24 * run
	local reach = duty * stride / 2 * math.min(go * 1.2, 1)
	local lift = (0.15 + 0.12 * run) * go * s
	local body = rig.Bones[1].Step * turns.Body
	for _, arm in rig.Arms do
		-- Crossed pairs, the hind foot a little before the hand.
		local start = if arm.Id == "FL" then 0 elseif arm.Id == "BR" then 0.07 elseif arm.Id == "FR" then 0.5 else 0.57
		local at = (phase + start) % 1
		local along, up, paw = 0, 0, 0
		if at < duty then
			local through = at / duty
			along = reach * (1 - 2 * through)
			paw = -0.5 * smooth((through - 0.75) / 0.25) * go
		else
			local through = (at - duty) / (1 - duty)
			along = reach * (2 * smooth(through) - 1)
			up = math.sin(through * math.pi) * lift
			paw = (-0.5 * (1 - smooth(through * 2)) + 0.35 * bump(through, 0.4, 1.1)) * go
		end
		local target = arm.Foot + Vector3.new(arm.Side * (sit * 0.1 - run * 0.08) * s, up, -along)
		if arm.Front then
			local lead = if arm.Side == rig.StrikeLeg then 1 else 0.75
			target += Vector3.new(-arm.Side * rear * 0.12, rear * 0.95 * lead, -(rear * 0.35 * lead + math.max(forward, 0) * 0.5)) * s
			paw += rear * 0.7
		end
		local parent = body * rig.Bones[arm.Parent].Step * turns[rig.Bones[arm.Parent].Name]
		local v = parent:PointToObjectSpace(target) - rig.Bones[arm.One].Step.Position
		local la, lb = arm.A.Magnitude, arm.B.Magnitude
		local far = math.clamp(v.Magnitude, math.abs(la - lb) + 0.02, (la + lb) * 0.995)
		local way = v.Unit
		-- The elbow stays out and up, as in the model.
		local pole = parent:VectorToObjectSpace(Vector3.new(arm.Side * 0.55, 1, if arm.Front then 0.25 else -0.25))
		pole = (pole - way * pole:Dot(way)).Unit
		local open = math.acos(math.clamp((la * la + far * far - lb * lb) / (2 * la * far), -1, 1))
		local elbow = (way * math.cos(open) + pole * math.sin(open)) * la
		local one = toward(arm.A, elbow)
		local two = toward(arm.B, one:VectorToObjectSpace(way * far - elbow))
		turns[`{arm.Id}1`] = one
		turns[`{arm.Id}2`] = two
		turns[`{arm.Id}3`] = (parent.Rotation * one * two):Inverse() * CFrame.Angles(paw, 0, 0)
	end
	place(rig, ground, info, now, dt, go, run, sit, 0)
end

-- A penguin: waddles upright, its head level; in a hurry it drops on its belly and slides. At the ice it slaps, pecks, whirls round, or takes
-- a run-up and slides into it. Lies on its belly to rest.
local function posePenguin(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	local walk = PetLookConfig.Walk
	local now = os.clock()
	local s = rig.Scale
	local turns = rig.Turns

	local move = PetLookConfig.Moves[rig.Move]
	local since = now - rig.StrikeAt
	local striking = move ~= nil and since >= 0 and since < move.Seconds
	local kind = if striking then rig.Move else ""

	local calm = state.Speed < 0.3 and state.Aim == nil and not striking
	if not calm then
		rig.NextIdle = math.max(rig.NextIdle, now + 2.5)
		if state.Speed > 1 or striking then
			rig.IdleAt = math.min(rig.IdleAt, now - 10)
		end
	elseif now > rig.NextIdle then
		rig.Idle = if rig.Sit > 0.3 then "" else info.Idles[math.random(#info.Idles)]
		rig.IdleAt = now
		rig.NextIdle = now + PetLookConfig.Gait.IdleEvery.Min + math.random() * (PetLookConfig.Gait.IdleEvery.Max - PetLookConfig.Gait.IdleEvery.Min)
	end
	local idle = (now - rig.IdleAt) / (IDLE_SECONDS[rig.Idle] or 1)
	local idling = if idle < 1 then smooth(idle * 5) * smooth((1 - idle) * 4) else 0
	local flap = if rig.Idle == "Flap" then idling else 0
	local preen = if rig.Idle == "Preen" then idling else 0
	local call = if rig.Idle == "Call" then idling else 0
	local shaking = if rig.Idle == "Shake" and idle < 1 then now - rig.IdleAt else -1
	local function shaken(delay: number): number
		local t = shaking - delay
		return if shaking < 0 or t <= 0 or t >= 1.3 then 0 else math.sin(t * 25) * smooth(t * 4) * (1 - smooth((t - 0.45) / 0.85))
	end

	-- On its feet (0) or on its belly (1).
	local fast = state.Slide == true or state.Speed > (if (rig.Soft.Belly and rig.Soft.Belly[1] or 0) > 0.5 then PetLookConfig.Slide.To else PetLookConfig.Slide.From)
	rig.Sit = follow(rig, "Sit", if state.Resting > walk.SitAfter and not striking and idle >= 1 then 1 else 0, 3, dt)
	local belly = follow(rig, "Belly", if fast then 1 else 0, if fast then 9 else 6.5, dt)
	local go = follow(rig, "Go", if state.Speed > 0.5 and not fast then 1 elseif math.abs(state.Turning) > 0.8 and not fast then 0.6 else 0, 10, dt)
	local bank = follow(rig, "Bank", math.clamp(state.Turning, -3, 3), 6, dt)
	local rush = belly

	-- How far the ice is.
	local far = 2 * s
	if state.Aim then
		local to = ground:PointToObjectSpace(state.Aim)
		far = Vector3.new(to.X, 0, to.Z).Magnitude
	end
	-- What the strike does: ahead (studs), up, the turn of the body, and the flippers one by one.
	local ahead, hop, twist, lean, jolt, peck = 0, 0, 0, 0, 0, 0
	local raise, sweep = { 0, 0 }, { 0, 0 } -- left, right
	if kind == "Slap" then
		local near = math.clamp(far - 1.35 * s, 0, PetLookConfig.Slide.Step * s)
		ahead = near * smooth(since / 0.3) * (1 - smooth((since - 0.76) / 0.24))
		for i, hit in move.Hits do
			local side = if i == 1 then rig.StrikeLeg else -rig.StrikeLeg
			local hand = if side < 0 then 1 else 2
			local up = smooth((since - hit + 0.32) / 0.2) * (1 - smooth((since - hit - 0.07) / 0.2))
			local through = smooth((since - hit + 0.13) / 0.14)
			raise[hand] = math.max(raise[hand], up)
			sweep[hand] = if up > 0 then -0.85 + 2.2 * through else sweep[hand]
			twist += up * side * (-0.45 + 1.05 * through)
			jolt = math.max(jolt, if since > hit then math.max(1 - (since - hit) / 0.16, 0) else 0)
		end
		hop = 0.07 * near / s * bump(since, 0, 0.3)
		lean = -0.14 * smooth(since / 0.25) * (1 - smooth((since - 0.8) / 0.2))
	elseif kind == "Peck" then
		local near = math.clamp(far - 1.25 * s, 0, PetLookConfig.Slide.Step * s)
		ahead = near * smooth(since / 0.24) * (1 - smooth((since - 0.76) / 0.24))
		for _, hit in move.Hits do
			local t = since - hit
			-- Back slowly, forward at once.
			peck += if t < -0.14 or t > 0.12 then 0 elseif t < -0.05 then -0.45 * math.sin((t + 0.14) / 0.09 * math.pi / 2) elseif t < 0 then -0.45 + 1.45 * smooth((t + 0.05) / 0.05) else 1 - smooth(t / 0.12)
		end
		lean = (-0.1 - 0.26 * peck) * smooth(since / 0.2) * (1 - smooth((since - 0.8) / 0.2))
		raise[1], raise[2] = 0.35 * smooth(since / 0.2) * (1 - smooth((since - 0.75) / 0.2)), 0.35 * smooth(since / 0.2) * (1 - smooth((since - 0.75) / 0.2))
		sweep[1], sweep[2] = -0.7, -0.7
	elseif kind == "Spin" then
		local near = math.clamp(far - 1.35 * s, 0, PetLookConfig.Slide.Step * s)
		ahead = near * smooth((since - 0.1) / 0.28) * (1 - smooth((since - 0.72) / 0.3))
		local coil = bump(since, 0, 0.34)
		twist = rig.StrikeLeg * (-0.5 * coil + TAU * smooth((since - 0.2) / 0.62))
		hop = 0.4 * bump(since, 0.2, 0.74) - 0.1 * coil
		local open = smooth((since - 0.05) / 0.18) * (1 - smooth((since - 0.74) / 0.26))
		raise[1], raise[2] = open, open
	end
	local lying = math.max(belly, rig.Sit)
	local stand = 1 - lying

	-- Small steps from side to side; the body rolls over the foot that stands.
	local stride = info.WalkStride * s
	rig.Phase = (rig.Phase + math.max(state.Speed * (1 - belly), math.min(math.abs(state.Turning), 3) * 0.5) / stride * dt) % 1
	local wave = rig.Phase * TAU
	rig.Flow = (rig.Flow + (2 + 5 * belly) * dt) % (TAU * 100)
	rig.Breath = (rig.Breath + 1.9 * dt) % TAU
	local breath = math.sin(rig.Breath)

	local yaw, pitch = 0, 0
	local aim = state.Aim or state.Watch
	if aim then
		local to = ground:PointToObjectSpace(aim) - Vector3.new(0, 1.9 * s, 0)
		yaw = math.clamp(math.atan2(-to.X, -to.Z), -1, 1)
		pitch = math.clamp(math.atan2(to.Y, math.max(Vector3.new(to.X, 0, to.Z).Magnitude, 0.1)), -0.45, 0.45)
	elseif go < 0.4 and belly < 0.4 then
		if now > rig.NextGlance then
			rig.NextGlance = now + 1.1 + math.random() * 3
			local turnsAway = math.random() < 0.7
			rig.GlanceYaw = if turnsAway then (math.random() - 0.5) * 1.9 else 0
			rig.GlancePitch = if turnsAway then (math.random() - 0.4) * 0.5 else 0
		end
		yaw, pitch = rig.GlanceYaw * (1 - idling), rig.GlancePitch * (1 - idling)
	else
		yaw = bank * 0.15
	end
	rig.LookYaw = follow(rig, "Yaw", yaw, 9, dt)
	rig.LookPitch = follow(rig, "Look", pitch, 9, dt)

	local roll = math.sin(wave) * 0.17 * go * stand - bank * 0.13 * belly + shaken(0.1) * 0.08
	local weave = math.sin(rig.Flow * 0.6) * 0.05 * rush
	local glide = math.sin(rig.Flow) * 0.02 * rush
	local down = -1.42 * lying
	local tall = breath * 0.006 + (math.abs(math.cos(wave)) - 0.5) * 0.035 * go * stand + call * 0.03 + flap * 0.02
	-- It holds itself by the feet: rolling, the body moves over the one that stands.
	turns.Body = CFrame.new((-math.sin(wave) * 0.07 * go * stand) * s, (-0.03 * lying + tall + hop + glide + 0.16 * bump(lying, 0, 1) * (1 - rig.Sit)) * s, 0.72 * lying * s - ahead)
		* CFrame.Angles(0, math.cos(wave) * 0.13 * go * stand + twist + weave, 0)
		* CFrame.Angles(down * (1 - 0.1 * jolt) + lean + call * 0.07 + flap * 0.05 + preen * -0.05 + glide, 0, 0)
		-- Upright it rolls over its feet, on its belly along its own length.
		* CFrame.Angles(0, roll * -lying, roll * stand)
	turns.Chest = CFrame.Angles(0.12 * lying - jolt * 0.16 + breath * 0.01 + lean * 0.4 + call * 0.08, twist * (if kind == "Slap" then 0.3 else 0) + preen * 0.25, -roll * 0.3)
	-- The head stays level and looks ahead, also on its belly.
	local level = -(down + 0.12 * lying) - lean * 1.2
	local resting = rig.Sit * (1 - belly)
	turns.Neck = CFrame.Angles(level * 0.46 + rig.LookPitch * 0.35 - peck * 0.42 + call * 0.32 - preen * 0.5 - resting * 0.12, (rig.LookYaw * 0.45 + preen * 0.85) - weave, -roll * 0.4)
	turns.Head = CFrame.Angles(
		level * 0.5 + rig.LookPitch * 0.55 + peck * 0.2 + call * 0.42 - preen * (0.75 + math.sin(now * 11) * 0.06) - resting * 0.12,
		rig.LookYaw * 0.55 + preen * 0.9 + shaken(0) * 0.4,
		-roll * 0.45 + shaken(0.05) * 0.2
	)
	turns.Jaw = tilt(-call * (0.3 + 0.12 * math.sin(now * 16)) - math.max(-peck, 0) * 0.5 - preen * math.abs(math.sin(now * 11)) * 0.12)
	turns.Tail = CFrame.Angles(0.25 * lying + math.sin(wave * 2) * 0.05 * go, math.sin(wave) * 0.22 * go * stand + math.sin(rig.Breath * 5) * 0.2 * math.max(flap, 0) + shaken(0.35) * 0.5, 0)

	-- Flippers: hang down, held out to balance, flap, paddle on its belly, slap.
	for hand = 1, 2 do
		local side = if hand == 1 then -1 else 1
		local s2 = if hand == 1 then "L" else "R"
		local up = raise[hand]
		local paddle = math.sin(rig.Flow * 0.8 + (if state.Speed > 0 then 0 else side)) * rush
		local beat = math.sin(now * 21) * flap
		local hang = 1.3 - 0.34 * go * stand - math.sin(wave) * side * 0.12 * go * stand - 0.36 * rush + paddle * 0.2 - 0.62 * flap + beat * 0.5 - 0.5 * call - 0.16 * resting - bank * side * 0.14 * rush + breath * 0.015
		hang += (0.12 - hang) * up
		turns[`Fl{s2}1`] = CFrame.Angles(0, side * sweep[hand] * up, 0)
			* CFrame.Angles((-0.1 - call * 0.35 + math.cos(wave) * side * 0.1 * go) * (1 - up), 0, 0)
			* CFrame.Angles(0, 0, -side * hang)
			* CFrame.Angles((-0.25 * rush + paddle * 0.2) * (1 - up) - up * 1.1 * (if kind == "Slap" then 1 else 0.3), 0, 0)
		local bendy = follow(rig, `Bend{hand}`, hang, 16, dt)
		-- The end comes after: it bends against the way it goes.
		local lag = math.clamp((bendy - hang) * 0.55, -0.4, 0.4)
		turns[`Fl{s2}2`] = CFrame.Angles(0, -side * math.clamp(up * (0.35 - jolt * 0.5), -0.3, 0.4), -side * (0.03 + lag))
		turns[`Fl{s2}3`] = CFrame.Angles(0, -side * math.clamp(up * (0.35 - jolt * 0.6), -0.4, 0.4), -side * (0.05 + lag))
	end

	-- Plumes and mantle come after what the body does.
	local nodding = level + peck * 0.6 + lean
	local lagged = follow(rig, "Plume", nodding, 7, dt)
	local loose = math.clamp(nodding - lagged, -0.5, 0.5)
	local swung = follow(rig, "Swung", twist + bank * 0.3, 7, dt)
	local drag = math.clamp(twist + bank * 0.3 - swung, -0.9, 0.9)
	for side = -1, 1, 2 do
		local s2 = if side < 0 then "L" else "R"
		for i = 1, 3 do
			turns[`Crest{s2}{i}`] = CFrame.Angles(math.sin(now * 1.7 + rig.Seed - i * 0.7 + side) * 0.03 * i - loose * 0.25 * i + rush * -0.05, side * (math.sin(now * 1.3 - i * 0.6) * 0.03 * i - rush * 0.1) - drag * 0.12 * i, 0)
		end
	end
	for c = 1, 3 do
		for r = 1, 4 do
			local flutter = math.sin(rig.Flow * (0.7 + 0.8 * rush) - r * 0.8 + c * 0.9 + rig.Seed) * (0.012 + 0.03 * go + 0.035 * rush) * r * 0.6
			local out = 0.02 + 0.05 * go * stand + math.abs(drag) * 0.16 + hop * 0.2 + flap * 0.06 - (if r == 1 then lying * 0.03 else 0)
			turns[`K{c}{r}`] = CFrame.Angles(-math.max(out + flutter, -0.02), 0, math.sin(wave - r * 0.5) * 0.05 * go * stand - drag * 0.14 + (c - 2) * (0.03 * go + math.abs(drag) * 0.06))
		end
	end

	-- The feet stand on the ground by themselves; on its belly they trail behind and push.
	local body = rig.Bones[1].Step * turns.Body
	local step = info.WalkStride * s * 0.3 * go * stand
	for _, bone in rig.Bones do
		if bone.Name == "FootL" or bone.Name == "FootR" then
			local side = if bone.Name == "FootL" then -1 else 1
			local rest = bone.Step.Position
			local at = (rig.Phase + (if side < 0 then 0.5 else 0)) % 1
			local along = if at < 0.6 then 1 - 2 * at / 0.6 else 2 * smooth((at - 0.6) / 0.4) - 1
			local lifted = if at < 0.6 then 0 else math.sin((at - 0.6) / 0.4 * math.pi) * go * stand
			-- Where the body goes when it strikes the feet go too, with a small hop.
			local under = CFrame.new(0, (hop + lifted * 0.13) * s, -ahead) * CFrame.Angles(0, twist * (if kind == "Spin" then 1 else 0.3), 0) * CFrame.new(rest + Vector3.new(0, 0, -along * step)) * CFrame.Angles(lifted * 0.3, -side * 0.06, 0)
			local kick = math.sin(rig.Flow * 1.3 + side * 1.5) * 0.3 * rush
			local behind = body * CFrame.new(rest - rig.Bones[1].Step.Position + Vector3.new(0, 0.02, -0.05) * s) * CFrame.Angles(-1.15 + kick, 0, 0)
			turns[bone.Name] = bone.Step:Inverse() * under:Lerp(behind, smooth(lying))
		end
	end
	if rig.Spray then
		rig.Spray.Enabled = belly > 0.75 and state.Speed > 4
	end
	place(rig, ground, info, now, dt, go, belly, rig.Sit, 0)
end

function PetRigs.Pose(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	if rig.Aura then
		moveAura(rig, dt)
	end
	if info.Slides then
		posePenguin(rig, ground, species, state, dt)
		return
	end
	if info.Crawls then
		poseGecko(rig, ground, species, state, dt)
		return
	end
	if info.Flies then
		poseBird(rig, ground, species, state, dt)
		return
	end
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
	local go, run, sit = rig.Go, rig.Run * (info.Gallop or 1), rig.Sit
	local nod = info.Nod or 1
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
		-bodyPitch * 0.55 - 0.24 * run - 0.08 * go + rig.LookPitch * 0.35 + math.sin(wave * 2 + 0.8) * 0.05 * go * (1 - run) - math.cos(wave + 0.5) * 0.08 * run + breath * 0.014 + (howl * 0.5 - sniff * 0.75) * nod + crouch * 0.1 - impact * 0.3,
		rig.LookYaw * 0.4 + shakeHead * 0.08,
		shakeHead * 0.2 - shakeChest * 0.1
	)
	turns.Head = CFrame.Angles(
		-bodyPitch * 0.45 + 0.2 * run + 0.05 * go + rig.LookPitch * 0.6 - math.sin(wave * 2 + 0.4) * 0.04 * go * (1 - run) + (howl * 0.62 - sniff * (0.35 + math.sin(now * 13) * 0.05)) * nod + rear * 0.12 - impact * 0.12,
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

	-- A trunk swings from piece to piece, curls when it runs, feels over the ground, and goes up high when it trumpets or rears up.
	local raised = math.max(howl, rear)
	for i = 1, 6 do
		local later = rig.Breath * 0.5 + rig.Seed - i * 0.5
		local tip = i / 6
		turns[`Trunk{i}`] = CFrame.Angles(
			raised * (0.5 - 0.12 * tip) + run * (0.12 + 0.3 * tip) + 0.09 * tip * go + math.sin(later) * 0.07 * (1 - raised * 0.6) - math.sin(wave * 2 - i * 0.5) * 0.05 * go
				- sniff * (if i < 4 then 0.1 else -0.22 - math.sin(now * 7 - i) * 0.08) - impact * 0.12 - sitTilt * (if i == 1 then 0.3 else 0),
			0,
			math.sin(later * 0.8 + 1) * 0.07 * (1 - run) - math.sin(wave - i * 0.6) * 0.06 * go + sniff * math.sin(now * 2.2 - i * 0.3) * 0.1 + shaken(0.05 + i * 0.05) * 0.16
		)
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

	place(rig, ground, info, now, dt, go, run, sit, air)
end

return PetRigs
