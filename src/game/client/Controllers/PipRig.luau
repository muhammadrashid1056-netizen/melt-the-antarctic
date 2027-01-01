--!strict
-- PipRig: Pip, the small penguin, alive. He is one mesh with a skeleton (49 bones, tools/pip/rig_pip.py); everything he does is worked out
-- here every frame from what he is up to (an Act): he waddles foot by foot, looks at things with his eyes first and his head after them,
-- breathes, cheeps with his beak and tongue, pecks, pushes, flaps, shakes himself; his tuft and tail swing after him. His eyes are
-- drawn on his face, as in a cartoon: one picture at a time for every expression (PipConfig.Faces), and another one to blink.
-- A helper module for scenes (AshoreStage), on the client only; it is not started by Main.client. Values: PipConfig.
-- A model without bones is only moved about as a whole.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PipConfig = require(ReplicatedStorage.Shared.Config.PipConfig)

local PipRig = {}
PipRig.__index = PipRig

-- What he is up to. Parts are 0 (not at all) to 1.
export type Act = {
	Feet: CFrame, -- where he stands, looking along his feet
	Look: Vector3?, -- what he looks at, in the world
	Walk: number?,
	Peck: number?, -- -1 drawn back, 1 the blow
	Lean: number?, -- degrees forward
	Push: number?,
	Flap: number?,
	Jump: number?, -- studs off the ground
	Crouch: number?,
	Face: string?, -- of PipConfig.Faces; left out: by what he does
	Glad: number?, -- his eyes laugh
	Wide: number?, -- startled: brows up, eyes wide
	Open: number?, -- his beak
	Cock: number?, -- degrees his head is cocked; he does so by himself as well
	Chirp: number?, -- seconds since he began to cheep
	Shake: number?, -- seconds since he began to shake himself
	Still: number?, -- 1: no glances and no cocking of his own
	Sit: number?, -- his feet out before him
}

type Joint = { Bone: Bone, Parent: string?, Rest: CFrame, Turn: CFrame, Made: CFrame, World: CFrame } -- Rest: in the body; Turn: its rotation; World: now, in the body

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

-- A number from -1 to 1 that stays the same for the same index.
local function dice(index: number, kind: number): number
	return ((math.sin(index * 12.9898 + kind * 78.233) * 43758.5453) % 1) * 2 - 1
end

-- A new value every so often, reached quickly and then held: how small animals look about.
local function darting(clock: number, every: number, kind: number, quick: number): number
	local index = math.floor(clock / every)
	return dice(index - 1, kind) + (dice(index, kind) - dice(index - 1, kind)) * ease((clock - index * every) / quick)
end

-- Degrees: nod (down is +), turn (to his left is +), roll (to his right is +).
local function bend(nod: number, turn: number?, roll: number?): CFrame
	return CFrame.Angles(0, math.rad(turn or 0), 0) * CFrame.Angles(0, 0, math.rad(-(roll or 0))) * CFrame.Angles(math.rad(-nod), 0, 0)
end

local function build(model: Model)
	local joints: { [string]: Joint } = {}
	local order: { string } = {}
	local skin: MeshPart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part:FindFirstChildWhichIsA("Bone", true) then
			skin = part
		end
	end
	local pivot = model:GetPivot()
	if skin then
		local function add(from: Instance, parent: string?)
			for _, bone in from:GetChildren() do
				if bone:IsA("Bone") then
					bone.Transform = CFrame.identity
					local rest = pivot:ToObjectSpace(bone.WorldCFrame)
					joints[bone.Name] = { Bone = bone, Parent = parent, Rest = rest, Turn = rest.Rotation, Made = CFrame.identity, World = rest }
					table.insert(order, bone.Name)
					add(bone, bone.Name)
				end
			end
		end
		add(skin, nil)
	end
	local scarf = model:FindFirstChild("Scarf")
	local chest = joints.Chest
	return setmetatable({
		Model = model,
		_skin = skin,
		_toSkin = if skin then pivot:ToObjectSpace(skin.CFrame) else CFrame.identity,
		_joints = joints,
		_order = order,
		_size = model:GetScale() / PipConfig.Scale, -- 1: as big as in the story
		_scarf = if scarf and scarf:IsA("BasePart") and chest then scarf else nil,
		_onChest = if scarf and scarf:IsA("BasePart") and chest then chest.Rest:ToObjectSpace(pivot:ToObjectSpace(scarf.CFrame)) else CFrame.identity,
		_at = nil :: Vector3?, -- where he stood a frame ago
		_pace = 0, -- steps with both feet a second
		_step = 0,
		_head = Vector2.zero, -- where his head has got to: turn, nod
		_eyes = Vector2.zero,
		_open = 0, -- his beak
		_was = nil :: CFrame?, -- his head a frame ago
		_sway = Vector3.zero, -- how far his tuft and tail hang behind: nod, turn, roll in degrees
		_swing = Vector3.zero,
	}, PipRig)
end

export type PipRig = typeof(build(nil :: any))

function PipRig.new(model: Model): PipRig
	return build(model)
end

function PipRig.Update(self: PipRig, clock: number, dt: number, act: Act)
	local walk, push, flap = act.Walk or 0, act.Push or 0, act.Flap or 0
	local gait = PipConfig.Walk
	-- His feet go as fast as he gets along.
	local last = self._at
	self._at = act.Feet.Position
	local speed = if last and dt > 0 then (act.Feet.Position - last).Magnitude / dt else 0
	self._pace += (math.clamp(speed / gait.Length, gait.Slow, gait.Fast) - self._pace) * (1 - math.exp(-8 * dt))
	self._step += dt * self._pace * math.pi * 2
	local step = self._step
	local free = 1 - (act.Still or 0)

	if not self._skin then
		self.Model:PivotTo(act.Feet * CFrame.new(0, math.abs(math.cos(step)) * gait.Bob * walk + (act.Jump or 0), 0) * bend((act.Lean or 0) + math.max(act.Peck or 0, 0) * 24 + push * 20, 0, gait.Roll * math.sin(step) * walk))
		return
	end

	local made: { [string]: CFrame } = {}
	local peck = act.Peck or 0
	local blow = if peck < 0 then peck * PipConfig.Peck.Back else peck

	-- His body: weight, breath, the waddle.
	local breath = math.sin(clock * math.pi * 2 / PipConfig.Breath.Every)
	local shift = darting(clock, PipConfig.Shift.Every, 1, 0.7) * PipConfig.Shift.Hips * (1 - walk) * free
	local roll = math.sin(step) * gait.Roll * walk + shift
	local turn = math.cos(step) * gait.Turn * walk
	local crouch = (act.Crouch or 0) * 0.1
	local lean = (act.Lean or 0) + gait.Lean * walk + PipConfig.Push.Lean * push
	made.Root = CFrame.new(0, act.Jump or 0, 0)
	made.Hips = CFrame.new(0, math.abs(math.cos(step)) * gait.Bob * walk - crouch, 0) * bend(lean * 0.45 + blow * PipConfig.Peck.Hips, turn, roll)
	made.Spine = bend(lean * 0.35 + blow * PipConfig.Peck.Spine, -turn * 0.7, -roll * 0.45)
	made.Chest = CFrame.new(0, -crouch * 0.5, 0) * bend(lean * 0.2 + blow * PipConfig.Peck.Chest - breath * PipConfig.Breath.Chest, -turn * 0.5, -roll * 0.3)

	-- His feet, one after the other. They scrabble while he pushes.
	for side, way in { L = 1, R = -1 } do
		local own = step + (if way > 0 then 0 else math.pi)
		local slip = clock * PipConfig.Push.Scrabble * math.pi * 2 + (if way > 0 then 0 else math.pi)
		local up = math.max(math.cos(own), 0) * walk
		made["Foot" .. side] = CFrame.new(0, up * gait.Lift + math.max(math.cos(slip), 0) * 0.05 * push, -math.sin(own) * gait.Stride * walk - math.sin(slip) * 0.09 * push + 0.08 * push)
			* CFrame.new(0, 0.06 * (act.Sit or 0), -0.16 * (act.Sit or 0)) * bend(-70 * (act.Sit or 0)) * bend(-math.sin(own) * gait.Toes * walk * (if math.cos(own) > 0 then 1 else 0.3) + (if (act.Jump or 0) > 0.02 then 24 else 0), way * 7)
	end

	-- Cheeping: short cheeps one after the other, his beak wide open, his head up.
	local chirp, cheep = act.Chirp or 99, 0
	local song = PipConfig.Chirp
	if chirp >= 0 and chirp < song.Lasts then
		cheep = math.abs(math.sin(chirp / song.Lasts * math.pi * song.Cheeps)) ^ 0.7 * (1 - 0.35 * chirp / song.Lasts)
	end
	local calls = ease(chirp / 0.08) * (1 - ease((chirp - song.Lasts) / 0.3))

	-- Shaking himself.
	local shaken, shake = act.Shake or 99, 0
	if shaken >= 0 and shaken < PipConfig.Shake.Lasts then
		shake = math.sin(shaken / PipConfig.Shake.Lasts * math.pi)
	end
	local shaking = math.sin(shaken * PipConfig.Shake.Beats * math.pi * 2) * shake

	-- Where he looks: his eyes are there at once, his head comes after them and brings them back to the middle.
	local wish = Vector2.zero
	if act.Look then
		local head = act.Feet * self._joints.Head.Rest.Position
		local to = act.Feet:VectorToObjectSpace(act.Look - head - Vector3.new(0, 0.25, 0))
		wish = Vector2.new(math.deg(math.atan2(-to.X, -to.Z)), -math.deg(math.atan2(to.Y, Vector2.new(to.X, to.Z).Magnitude)))
	end
	wish += Vector2.new(darting(clock, PipConfig.Glance.Every, 2, 0.09) * PipConfig.Glance.Turn, darting(clock, PipConfig.Glance.Every, 3, 0.09) * PipConfig.Glance.Nod) * free
	local most = PipConfig.Head
	wish = Vector2.new(math.clamp(wish.X, -most.Turn, most.Turn), math.clamp(wish.Y, -most.Nod, most.Nod))
	self._head = self._head:Lerp(wish, 1 - math.exp(-most.Quick * dt))
	local ahead = wish - self._head
	self._eyes = self._eyes:Lerp(Vector2.new(math.clamp(ahead.X, -PipConfig.Eyes.Turn, PipConfig.Eyes.Turn), math.clamp(ahead.Y, -PipConfig.Eyes.Nod, PipConfig.Eyes.Nod)), 1 - math.exp(-35 * dt))
	local cock = (act.Cock or 0) + darting(clock, PipConfig.Tilt.Every, 4, 0.28) * PipConfig.Tilt.Most * free * (1 - walk * 0.7)
	-- The chest turns along a little. What the body does, the head makes good, so that his look stays steady.
	made.Chest *= bend(0, self._head.X * 0.2)
	made.Head = bend(
		self._head.Y - lean * 0.8 + blow * PipConfig.Peck.Head - calls * song.Nod + push * PipConfig.Push.Head + breath * 1.2,
		self._head.X * 0.8 + shaking * PipConfig.Shake.Turn + turn * 0.2,
		cock - roll * gait.Head * 0.5 + shaking * PipConfig.Shake.Roll
	) * CFrame.new(0, -crouch * 0.3, 0)
	made.Spine *= bend(0, shaking * -6)

	-- His face: what he is told, or what goes with what he does. He squeezes his eyes shut as a blow lands and while he shakes himself.
	local glad, wide = act.Glad or 0, act.Wide or 0
	local face = PipConfig.Faces[act.Face or if wide > 0.4 then "Surprised" elseif glad > 0.4 then "Happy" elseif push > 0.3 then "Effort" else "Normal"] or PipConfig.Faces.Normal
	local every = PipConfig.Blink.Every
	local turnOf = math.floor(clock / every)
	local since = clock - (turnOf + 0.35 + 0.3 * dice(turnOf, 5)) * every
	local lasts = PipConfig.Blink.Lasts
	local blink = since > 0 and since < lasts or dice(turnOf, 6) > 1 - 2 * PipConfig.Blink.Twice and since > lasts * 2 and since < lasts * 3
	local squeezed = peck > 0.45 or shake > 0.25
	for side, way in { L = 1, R = -1 } do
		local shown = if side == "R" and face.Other then face.Other else face.Eyes
		if squeezed then
			shown = "Squeeze"
		elseif blink and (shown == "Open" or shown == "Puppy" or shown == "Half") then
			shown = "Line"
		elseif shown == "Open" and math.abs(self._eyes.X) > PipConfig.Eyes.Aside then
			shown = if self._eyes.X > 0 then "Left" else "Right"
		end
		local hidden = CFrame.new(PipConfig.Hide * Vector3.new(way, 1, 1))
		for _, frame in PipConfig.Frames do
			made["Eye" .. frame .. side] = if frame == shown then CFrame.identity else hidden
		end
		made["Blush" .. side] = if face.Blush then CFrame.identity else hidden
		-- A tear runs down and the next one comes.
		made["Tear" .. side] = if face.Tear then CFrame.new(0, -0.05 * ((clock * 0.8 + way * 0.2) % 1), 0) else hidden
		local brow = face.Brow or Vector2.zero
		made["Brow" .. side] = CFrame.new(0, brow.Y + 0.018 * calls + (if squeezed then -0.012 elseif blink then -0.006 else 0), 0) * bend(0, 0, way * brow.X)
	end
	made.Sweat = if face.Sweat and not squeezed then CFrame.new(0, 0.012 * math.sin(clock * 9), 0) else CFrame.new(PipConfig.Hide)
	local throb = math.sin(clock * 12)
	made.Anger = if face.Anger then bend(0, 0, throb * 5) else CFrame.new(PipConfig.Hide * Vector3.new(-1, 1, 1))

	-- Beak and tongue. Shut, unless he cheeps or is told to open it, or his face has it open.
	local open = math.max(act.Open or 0, cheep, if squeezed then 0 else face.Open or 0)
	self._open += (open - self._open) * (1 - math.exp(-30 * dt))
	open = self._open
	local beak = PipConfig.Beak
	local jaw = open * (beak.Shut + beak.Wide) - beak.Shut -- 0 is as the model has it
	local shut = math.clamp(-jaw / beak.Shut, 0, 1)
	made.Jaw = bend(jaw)
	made.BeakUp = bend(shut * beak.Upper - math.max(jaw, 0) * 0.35)
	made.Tongue = CFrame.new(0, 0.008 * shut, beak.Tongue * shut) * bend(14 * shut - cheep * 12)

	-- Flippers: a little out from his sides as he breathes, out for balance as he walks, forward to push, and flapping.
	local beat = math.sin(clock * PipConfig.Flap.Beats * math.pi * 2)
	local late = math.sin(clock * PipConfig.Flap.Beats * math.pi * 2 - 0.9)
	for side, way in { L = 1, R = -1 } do
		local out = breath * PipConfig.Breath.Flippers - 16 + gait.Flippers * walk + 40 * flap + beat * PipConfig.Flap.Up * 0.6 * flap + cheep * 12 + math.abs(shaking) * 25 + wide * 25 + math.max(blow, 0) * 14
		local swing = math.sin(step) * gait.Swing * walk * way + math.max(blow, 0) * -22 + PipConfig.Push.Flippers * push
		made["Flipper" .. side] = bend(0, -way * swing, way * out) -- raised on his own side, and forward
		made["FlipperTip" .. side] = bend(0, -way * swing * 0.3, way * (late * PipConfig.Flap.Tip * flap + 8 * walk + 6 * breath * (1 - walk)))
	end

	-- Everything together, from the bones' own frames.
	self.Model:PivotTo(act.Feet)
	for _, name in self._order do
		local joint = self._joints[name]
		local move = made[name]
		if move then
			joint.Made = joint.Turn:Inverse() * (move.Rotation + move.Position * self._size) * joint.Turn
		end
		local parent = if joint.Parent then self._joints[joint.Parent] else nil
		joint.World = (if parent then parent.World * parent.Rest:ToObjectSpace(joint.Rest) else joint.Rest) * joint.Made
	end

	-- What hangs on him swings after his head.
	local head = act.Feet * self._joints.Head.World
	local loose = PipConfig.Loose
	local was = self._was
	self._was = head
	local time = math.min(dt, 1 / 20)
	if was and time > 0 and (was.Position - head.Position).Magnitude < 1 then
		local moved = act.Feet:VectorToObjectSpace(head.Position - was.Position) / time
		local x, y, z = was:ToObjectSpace(head):ToEulerAnglesXYZ()
		local push3 = Vector3.new(moved.Z * 9 + math.deg(x) / time * 0.09 - moved.Y * 8, math.deg(y) / time * -0.07, moved.X * 9 - math.deg(z) / time * 0.09) * loose.Much
		-- In small steps, so that it stays calm at a low frame rate.
		for _ = 1, 3 do
			self._swing += (-self._sway * loose.Stiff - self._swing * loose.Damp + push3 * loose.Stiff * 0.6) * (time / 3)
			self._sway += self._swing * (time / 3)
		end
		if self._sway.Magnitude > loose.Most then
			self._sway = self._sway.Unit * loose.Most
		end
	end
	local sway = self._sway
	local wag = math.sin(clock * 9) * (glad * 16 + calls * 12) + math.sin(step) * 14 * walk + math.sin(clock * 2.1) * 3
	local hang = { Tuft = bend(sway.X * 0.6, 0, sway.Z * 0.6), TuftTip = bend(sway.X, 0, sway.Z), Tail = bend(sway.X * 0.3, wag) }
	for name, move in hang do
		local joint = self._joints[name]
		if joint then
			joint.Made = joint.Turn:Inverse() * move * joint.Turn
		end
	end
	for _, name in self._order do
		self._joints[name].Bone.Transform = self._joints[name].Made
	end
	local scarf = self._scarf
	if scarf then
		scarf.CFrame = act.Feet * self._joints.Chest.World * self._onChest * bend(sway.X * 0.12, 0, sway.Z * 0.2)
	end
end

-- How many steps he has taken, for their sound.
function PipRig.GetSteps(self: PipRig): number
	return math.floor(self._step / math.pi)
end

return PipRig
