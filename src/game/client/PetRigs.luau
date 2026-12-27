--!strict
-- PetRigs: builds a pet's model in the look of its rarity and poses it: walk, run, breathe, look around, sit, strike. Nothing is
-- played back: every pose is worked out from how fast the pet moves, so the paws fit the ground at any speed. The parts are
-- anchored and moved together (BulkMoveTo). Only effects, only on this client. Looks and sizes are in PetLookConfig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetLookConfig = require(ReplicatedStorage.Shared.Config.PetLookConfig)

local PetRigs = {}

type Bone = { Name: string, Parent: number, Step: CFrame } -- Step: from the parent's joint to this one

export type Rig = {
	Model: Model,
	Scale: number,
	Bones: { Bone },
	Parts: { BasePart },
	PartBone: { number },
	Offsets: { CFrame },
	Places: { CFrame },
	Turns: { [string]: CFrame },
	Mist: ParticleEmitter?,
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
}

-- What the controller tells the pose.
export type State = {
	Speed: number, -- studs per second
	Resting: number, -- seconds since it last moved
	Turning: number, -- radians per second
	Aim: Vector3?, -- what it looks at
}

local TAU = math.pi * 2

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
	local scale = info.Size * look.Scale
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
		local at = source:GetAttribute(`Pivot_{name}`) or source:GetAttribute("Pivot_Chest")
		local pivot = (if typeof(at) == "Vector3" then at else Vector3.zero) * scale
		pivots[name] = pivot
		index[name] = i
		bones[i] = { Name = name, Parent = index[parent] or 0, Step = CFrame.new(pivot - (pivots[parent] or Vector3.zero)) }
	end

	local parts: { BasePart } = {}
	local partBone: { number } = {}
	local offsets: { CFrame } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part ~= root then
			local from, to = part:GetAttribute("From"), part:GetAttribute("To")
			if type(from) == "number" and type(to) == "number" and (rarity < from or rarity > to) then
				part:Destroy()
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
			if paint == "Eye" and look.EyesGlow then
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

	-- The root goes along, so that the mist and the light do.
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	table.insert(parts, root)
	table.insert(partBone, 0)
	table.insert(offsets, CFrame.identity)

	local mist: ParticleEmitter? = nil
	if look.Mist and not low then
		local light = Instance.new("PointLight")
		light.Color = if golden then Color3.fromRGB(255, 200, 120) else Color3.fromRGB(130, 205, 255)
		light.Brightness = 0.7
		light.Range = 8
		light.Shadows = false
		local lamp = Instance.new("Attachment")
		lamp.Position = Vector3.new(0, 2.6, -0.4) * scale
		lamp.Parent = root
		light.Parent = lamp
		local feet = Instance.new("Attachment")
		feet.Position = Vector3.new(0, 0.25, 0)
		feet.Parent = root
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(if golden then Color3.fromRGB(240, 214, 160) else Color3.fromRGB(186, 220, 244))
		emitter.LightInfluence = 0.8
		emitter.Rate = 7
		emitter.Lifetime = NumberRange.new(1.1, 1.8)
		emitter.Speed = NumberRange.new(0.4, 1)
		emitter.SpreadAngle = Vector2.new(85, 85)
		emitter.Drag = 1.5
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-25, 25)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.7) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.84), NumberSequenceKeypoint.new(1, 1) })
		emitter.Parent = feet
		mist = emitter
	end

	return {
		Model = model,
		Scale = scale,
		Bones = bones,
		Parts = parts,
		PartBone = partBone,
		Offsets = offsets,
		Places = table.create(#parts, CFrame.identity),
		Turns = {},
		Mist = mist,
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
	}
end

-- How long a species' strike takes.
local function strikeSeconds(species: string): number
	return if PetLookConfig.Species[species].Pounce then PetLookConfig.Strike.PounceSeconds else PetLookConfig.Strike.Seconds
end

-- One swipe with a front paw, left and right in turn, or a pounce. Returns the seconds until it hits the ice.
function PetRigs.Strike(rig: Rig, species: string): number
	local now = os.clock()
	if now - rig.StrikeAt >= strikeSeconds(species) then
		rig.StrikeAt = now
		rig.StrikeLeg = -rig.StrikeLeg
	end
	return if PetLookConfig.Species[species].Pounce then PetLookConfig.Strike.PounceSeconds * PetLookConfig.Strike.PounceLands else 0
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

-- When each leg's step starts: at a walk one after the other, at a run the hind legs and then the front legs.
local LEGS = {
	{ Id = "BL", Walk = 0, Run = 0, Front = false, Side = -1 },
	{ Id = "FL", Walk = 0.25, Run = 0.5, Front = true, Side = -1 },
	{ Id = "BR", Walk = 0.5, Run = 0.14, Front = false, Side = 1 },
	{ Id = "FR", Walk = 0.75, Run = 0.64, Front = true, Side = 1 },
}

function PetRigs.Pose(rig: Rig, ground: CFrame, species: string, state: State, dt: number)
	local info = PetLookConfig.Species[species]
	local walk = PetLookConfig.Walk
	local now = os.clock()
	local s = rig.Scale
	local turns = rig.Turns

	-- How it moves now
	rig.Go = ease(rig.Go, if state.Speed > 0.6 then 1 elseif math.abs(state.Turning) > 0.8 then 0.55 else 0, 9, dt)
	rig.Run = ease(rig.Run, smooth((state.Speed - walk.RunFrom) / (walk.RunFull - walk.RunFrom)), 6, dt)
	local striking = (now - rig.StrikeAt) / strikeSeconds(species)
	local strike = if striking >= 0 and striking < 1 then striking else -1
	-- The pounce: crouch, leap with the nose up, come down front paws and nose first, stand up again.
	local pounce = info.Pounce
	local leapUp, leapPitch, tuck, crouch = 0, 0, 0, 0
	if pounce and strike >= 0 then
		local lands = PetLookConfig.Strike.PounceLands
		local air = math.clamp((strike - 0.12) / (lands - 0.12), 0, 1)
		leapUp = math.sin(air * math.pi) * pounce
		crouch = if strike < 0.12 then smooth(strike / 0.12) elseif air < 1 then 1 - smooth(air * 4) else math.sin((strike - lands) / (1 - lands) * math.pi)
		-- Nose up at first, down before it lands, level at the end.
		leapPitch = if air < 1 then math.sin(air * math.pi * 1.5) * (if air < 2 / 3 then 0.4 else 0.75) else -0.75 * (1 - smooth((strike - lands) / (1 - lands)))
		tuck = math.sin(air * math.pi)
		strike = -1 -- no swipe
	end
	rig.Sit = ease(rig.Sit, if state.Resting > walk.SitAfter and now - rig.StrikeAt > 2 then 1 else 0, if state.Speed > 0.6 then 12 else 3.5, dt)
	rig.Pant = if rig.Run > 0.6 then math.min(rig.Pant + dt, 5) else math.max(rig.Pant - dt, 0)
	local go, run, sit = rig.Go, rig.Run, rig.Sit
	local stride = (info.WalkStride + (info.RunStride - info.WalkStride) * run) * s
	rig.Phase = (rig.Phase + math.max(state.Speed, math.min(math.abs(state.Turning), 3) * 0.7) / stride * dt) % 1
	local phase = rig.Phase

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
	else
		yaw = math.clamp(state.Turning * 0.16, -0.5, 0.5)
	end
	rig.LookYaw = ease(rig.LookYaw, yaw, 5, dt)
	rig.LookPitch = ease(rig.LookPitch, pitch, 5, dt)

	-- Body
	local wave = phase * TAU
	local breath = math.sin(now * (2 + rig.Pant * 0.9) + rig.Seed)
	local walkBob = math.sin(wave * 2) * 0.035 * go * (1 - run)
	local leap = math.sin(wave + 0.6)
	local reach = if strike >= 0 then math.sin(strike * math.pi) else 0
	local sitTilt = info.SitTilt * sit
	local height = walkBob + leap * 0.17 * run - 0.05 * go * (1 - run) - 0.07 * run + breath * 0.012 - info.SitDrop * sit + leapUp - crouch * 0.16
	local bodyPitch = math.cos(wave + 0.6) * 0.13 * run + sitTilt + reach * 0.1 * (1 - sit) + leapPitch
	local roll = math.sin(wave) * 0.03 * go * (1 - run) - math.clamp(state.Turning, -4, 4) * 0.035 * run
	turns.Body = CFrame.new(0, height * s, -reach * 0.35 * s) * CFrame.Angles(bodyPitch, 0, roll)
	turns.Chest = CFrame.Angles(math.cos(wave + 0.3) * 0.06 * run, math.sin(wave) * 0.05 * go * (1 - run), 0)
	turns.Rear = CFrame.Angles(-math.cos(wave + 0.3) * 0.16 * run, -math.sin(wave) * 0.06 * go * (1 - run) - math.clamp(state.Turning, -4, 4) * 0.05 * go, 0)

	-- Neck, head, jaw, ears
	turns.Neck = CFrame.Angles(-bodyPitch * 0.55 - 0.2 * run + rig.LookPitch * 0.35 + math.sin(wave * 2 + 0.8) * 0.04 * go + breath * 0.012, rig.LookYaw * 0.4, 0)
	turns.Head = CFrame.Angles(-bodyPitch * 0.45 + 0.17 * run + rig.LookPitch * 0.6 - math.sin(wave * 2 + 0.4) * 0.03 * go, rig.LookYaw * 0.55, rig.LookYaw * -0.12)
	local pant = smooth(rig.Pant / 2) * (1 - run * 0.5)
	turns.Jaw = tilt(-0.24 * pant - math.abs(math.sin(now * 9)) * 0.1 * pant - reach * 0.4)
	if now > rig.NextFlick then
		rig.NextFlick = now + 1.8 + math.random() * 4
		rig.FlickEar = if math.random() < 0.5 then "EarL" else "EarR"
	end
	local flick = math.max(0, 1 - math.abs((rig.NextFlick - now) - 0.12) / 0.12)
	for side = -1, 1, 2 do
		local ear = if side < 0 then "EarL" else "EarR"
		local mine = if rig.FlickEar == ear then flick else 0
		turns[ear] = CFrame.Angles(0.42 * run + reach * 0.3 + mine * 0.35, mine * side * -0.3, 0)
	end

	-- Tail: hangs and sways, streams out at a run, wags when it sits.
	local wag = math.sin(now * (2.2 + 5 * sit) + rig.Seed) * (0.16 + 0.2 * sit) * (1 - run * 0.6)
	local lash = math.sin(wave + 2.2)
	local give = info.TailSwing
	turns.Tail1 = CFrame.Angles(-0.12 - info.TailUp + (-0.62 * run - 1.05 * sit + lash * 0.12 * run) * give - tuck * 0.3, wag * give - math.clamp(state.Turning, -4, 4) * 0.06, 0)
	turns.Tail2 = CFrame.Angles(-0.18 * run - 0.12 * sit + math.sin(wave + 1.4) * 0.14 * run, wag * 0.8, 0)
	turns.Tail3 = CFrame.Angles(0.1 * go + math.sin(wave + 0.7) * 0.16 * run, wag * 0.8, 0)

	-- Legs: on the ground the paw goes back evenly, in the air the leg folds and swings forward.
	local swing = (0.4 + 0.28 * run) * go
	local fold = (0.75 + 0.55 * run) * go
	for _, leg in LEGS do
		local at = (phase + leg.Walk + (leg.Run - leg.Walk) * run) % 1
		local angle = math.cos(at * TAU) * swing
		local lift = math.max(0, -math.sin(at * TAU)) * fold
		local one, two, three, four
		if leg.Front then
			one = angle + lift * 0.4 - sitTilt - leapPitch * 0.6 + tuck * 0.7 + crouch * 0.35
			two = -lift * 1.1 - tuck * 0.9 - crouch * 0.75
			three = -lift * 0.7 + crouch * 0.4
			four = -angle * 0.35 + lift * 0.2
			if strike >= 0 and leg.Side == rig.StrikeLeg then
				-- Up and forward, then down hard.
				local up = if strike < 0.45 then smooth(strike / 0.45) else 1 - smooth((strike - 0.45) / 0.55)
				one += 1.5 * up
				two -= 0.7 * up * (1 - strike)
				three -= 0.3 * up
			end
		else
			one = angle + lift * 0.3 + (1.05 - info.SitTilt) * sit - leapPitch * 0.5 - tuck * 0.5 + crouch * 0.4
			two = -lift * 0.75 - 1.36 * sit - tuck * 0.3 - crouch * 0.8
			three = lift * 0.6 + 1.38 * sit + crouch * 0.6
			four = -angle * 0.35 - lift * 0.4 - 1.07 * sit
		end
		turns[`{leg.Id}1`] = tilt(one)
		turns[`{leg.Id}2`] = tilt(two)
		turns[`{leg.Id}3`] = tilt(three)
		turns[`{leg.Id}4`] = tilt(four)
	end

	-- Joints from the body outward, then the parts on them.
	local world: { CFrame } = table.create(#rig.Bones)
	for i, bone in rig.Bones do
		local parent = if bone.Parent == 0 then ground else world[bone.Parent]
		world[i] = parent * bone.Step * (turns[bone.Name] or CFrame.identity)
	end
	for i, b in rig.PartBone do
		rig.Places[i] = (if b == 0 then ground else world[b]) * rig.Offsets[i]
	end
	workspace:BulkMoveTo(rig.Parts, rig.Places, Enum.BulkMoveMode.FireCFrameChanged)
end

return PetRigs
