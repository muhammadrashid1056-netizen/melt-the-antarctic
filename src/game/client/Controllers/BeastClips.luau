--!strict
-- BeastClips: moves the bear of Zone 1 with ready-made movements (BearClips) instead of the worked-out poses of BeastRig. A
-- stance is one clip at a moment, or a mix of two stances. Only sets Bone.Transform, on this client.
--
-- Space: the animal stands at the origin on y = 0 and looks along -Z, in studs. Angles are radians.

local EncodingService = game:GetService("EncodingService")

local BearClips = require(script.Parent.Parent.BearClips)

local BeastClips = {}

-- Time: seconds, or rounds of the legs when Loop is set (the way it covers is then left out: the path does that). Pin: stays
-- where the clip began, but may go up and down. Moved: studs of the way in the clip
-- that the path has done already. Up: studs it is lifted. Place: the clip played from another spot than the animal's own.
export type Leaf = { Clip: string, Time: number, Loop: boolean?, Pin: boolean?, Place: CFrame?, Moved: number?, Up: number? }
export type Stance = Leaf | { From: any, To: any, Way: number }
-- Shake: how hard it shakes its head and neck, 0 to 1.
-- BodyYaw: for the back, which follows the head a little later. Without it: Yaw.
export type Extra = { Yaw: number, Pitch: number, Jaw: number, BodyYaw: number?, Shake: number?, Weight: Weight? }
-- Drop: studs the body sinks between its legs. Nod: radians its front goes down. Float: 0 on the ground, 1 afloat.
-- Shift: studs it leans to the right.
export type Weight = { Drop: number, Nod: number, Float: number, Shift: number }
-- The height of the ground at a spot in the world.
export type Ground = (Vector3) -> number

-- How far the neck is behind the body by its own weight (pitch, yaw, roll), and how fast that changes.
type Trail = { Angle: Vector3, Speed: Vector3, Spot: Vector3?, Going: Vector3 }
-- Where a paw was last, and how high it is lifted because it is on its way over the ground.
type Step = { Spot: Vector3?, Lift: number }
type Clip = { Seconds: number, Frames: { { CFrame } }, Travel: number }
export type Rig = {
	Part: MeshPart,
	Bones: { Bone },
	Bind: CFrame, -- the first bone (the pelvis) at rest, in the body
	Offset: CFrame, -- the mesh in the body
	Rests: { CFrame }, -- of the chain from pelvis to head, in the bone before it
	Bones0: { CFrame }, -- every bone at rest, in the one before it ...
	Parents: { number }, -- ... and which one that is
	Clips: { [string]: Clip },
	Follow: { CFrame }?, -- the bones on their way from clip to clip ...
	Shown: { CFrame }?, -- ... and as they were set last ...
	Trail: Trail,
	Steps: { Step },
	ShownAt: number, -- ... and when
}

-- From the pelvis to the head, with the share of a look aside each takes.
local CHAIN = { "RigPelvis", "RigSpine1", "RigSpine2", "RigChest", "RigNeck1", "RigNeck2", "RigHead" }
local SHARES = { 0, 0.08, 0.12, 0.16, 0.22, 0.22, 0.2 }
local SHAKES = { 0, 0.02, 0.03, 0.05, 0.13, 0.16, 0.2 } -- radians each rolls at Shake = 1
local SHAKE_SPEED = 11
-- Upper leg, lower leg, paw, toes; and how high the middle of the paw is above its sole.
local LEGS = {
	{ Upper = "RigLFLeg1", Lower = "RigLFLeg2", Paw = "RigLFLegAnkle", Toes = "RigLFLegDigit11", Sole = 2.2 },
	{ Upper = "RigRFLeg1", Lower = "RigRFLeg2", Paw = "RigRFLegAnkle", Toes = "RigRFLegDigit11", Sole = 2.2 },
	{ Upper = "RigLBLeg1", Lower = "RigLBLeg2", Paw = "RigLBLegAnkle", Toes = "RigLBLegDigit11", Sole = 2.9 },
	{ Upper = "RigRBLeg1", Lower = "RigRBLeg2", Paw = "RigRBLegAnkle", Toes = "RigRBLegDigit11", Sole = 2.9 },
}
local TOES = -0.05 -- the same for the toes
local SETTLE = 0.035 -- seconds a bone takes to follow, twice over: so it speeds up and slows down softly
local LATER = { RigNeck1 = 0.045, RigNeck2 = 0.055, RigHead = 0.065, RigTail1 = 0.08, RigTail2 = 0.11, RigRigLEar1 = 0.07, RigRigREar1 = 0.07 } :: { [string]: number }
local SLIDE = 0.09 -- studs a paw is lifted for every stud a second it moves over the ground
local SLIDE_MOST = 1.6
local JAW_OPEN = 0.42 -- radians at Jaw = 1: its lips are one skin, so not too wide
local JAW_SHARE = 0.5 -- of what the clip itself opens it
local STUDS = 1 / 125
local TURNS = 1 / 32767

local places: { [string]: number } = {}
for place, name in BearClips.Bones do
	places[name] = place
end

local function decode(bind: CFrame): { [string]: Clip }
	local clips: { [string]: Clip } = {}
	local count = #BearClips.Bones
	for name, raw in BearClips.Clips :: any do
		local data = EncodingService:Base64Decode(buffer.fromstring(raw.Data))
		local frames = table.create(raw.Frames)
		local at = 0
		local function read(scale: number): (number, number, number)
			local x, y, z = buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)
			at += 6
			return x * scale, y * scale, z * scale
		end
		for _ = 1, raw.Frames do
			local frame = table.create(count)
			local spot = Vector3.new(read(STUDS))
			for place = 1, count do
				local x, y, z = read(TURNS)
				frame[place] = CFrame.new(0, 0, 0, x, y, z, math.sqrt(math.max(1 - x * x - y * y - z * z, 0)))
			end
			frame[1] = CFrame.new(spot) * bind.Rotation * frame[1]
			table.insert(frames, frame)
		end
		clips[name] = { Seconds = raw.Seconds, Frames = frames, Travel = raw.Travel }
	end
	return clips
end

function BeastClips.new(part: MeshPart): Rig
	local bones = {}
	for _, name in BearClips.Bones do
		table.insert(bones, part:FindFirstChild(name, true) :: Bone)
	end
	local rests = {}
	for _, name in CHAIN do
		table.insert(rests, (part:FindFirstChild(name, true) :: Bone).CFrame)
	end
	local rest, parents = {}, {}
	for place, bone in bones do
		rest[place] = bone.CFrame
		parents[place] = if place == 1 then 0 else places[(bone.Parent :: Instance).Name]
	end
	local offset = CFrame.new(part:GetAttribute("Middle") :: Vector3)
	local bind = offset * bones[1].CFrame
	return { Part = part, Bones = bones, Bind = bind, Offset = offset, Rests = rests, Bones0 = rest, Parents = parents, Clips = decode(bind), Follow = nil, Shown = nil, Trail = { Angle = Vector3.zero, Speed = Vector3.zero, Spot = nil, Going = Vector3.zero }, Steps = { { Lift = 0 }, { Lift = 0 }, { Lift = 0 }, { Lift = 0 } }, ShownAt = 0 }
end

function BeastClips.Mix(from: Stance, to: Stance, way: number): Stance
	if way <= 0 then
		return from
	elseif way >= 1 then
		return to
	end
	return { From = from, To = to, Way = way }
end

-- How far a clip goes from the moment `from` to its end, in studs.
function BeastClips.Travel(rig: Rig, name: string, from: number): number
	local clip = rig.Clips[name]
	local last = #clip.Frames
	local spot = from / clip.Seconds * (last - 1)
	local index = math.floor(spot)
	return clip.Frames[index + 1][1]:Lerp(clip.Frames[index + 2][1], spot - index).Position.Z - clip.Frames[last][1].Position.Z
end

-- The moment in a clip, from `from` on, when it has gone `studs`; and how many are left over when it has ended.
function BeastClips.TimeAt(rig: Rig, name: string, from: number, studs: number): (number, number)
	local clip = rig.Clips[name]
	local whole = BeastClips.Travel(rig, name, from)
	if studs >= whole then
		return clip.Seconds, studs - whole
	end
	local low, high = from, clip.Seconds
	for _ = 1, 12 do
		local middle = (low + high) / 2
		if whole - BeastClips.Travel(rig, name, math.min(middle, clip.Seconds - 1e-3)) < studs then
			low = middle
		else
			high = middle
		end
	end
	return low, 0
end

local function read(rig: Rig, stance: any): { CFrame }
	if stance.From then
		local from, to = read(rig, stance.From), read(rig, stance.To)
		for place, turn in from do
			from[place] = turn:Lerp(to[place], stance.Way)
		end
		return from
	end
	local clip = rig.Clips[stance.Clip]
	local last = #clip.Frames - 1
	local way = if stance.Loop then stance.Time % 1 else math.clamp(stance.Time / clip.Seconds, 0, 1)
	local spot = math.min(way * last, last - 1e-4)
	local index = math.floor(spot)
	local a, b, between = clip.Frames[index + 1], clip.Frames[index + 2], spot - index
	local frame = table.create(#a)
	for place, turn in a do
		frame[place] = turn:Lerp(b[place], between)
	end
	if stance.Loop then
		frame[1] += Vector3.new(0, 0, clip.Travel * way)
	elseif stance.Pin then
		frame[1] += Vector3.new(0, 0, clip.Frames[1][1].Z - frame[1].Z)
	end
	if stance.Moved then
		frame[1] += Vector3.new(0, 0, stance.Moved)
	end
	if stance.Up then
		frame[1] += Vector3.new(0, stance.Up, 0)
	end
	if stance.Place then
		frame[1] = stance.Place * frame[1]
	end
	return frame
end

-- Every bone in the space of the animal.
local function spread(rig: Rig, frame: { CFrame }): { CFrame }
	local all = table.create(#frame)
	for place, turn in frame do
		all[place] = if place == 1 then turn else all[rig.Parents[place]] * rig.Bones0[place] * turn
	end
	return all
end

-- The turn from one direction to another.
local function between(from: Vector3, to: Vector3): CFrame
	local axis = from:Cross(to)
	if axis.Magnitude < 1e-6 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, from:Dot(to)))
end

-- Bends one leg so its paw comes to `paw`, as far as it reaches. The knee stays on the side where it is.
local function reach(rig: Rig, frame: { CFrame }, all: { CFrame }, leg: any, paw: CFrame)
	local upper, lower, ankle = places[leg.Upper], places[leg.Lower], places[leg.Paw]
	local hip, knee, foot = all[upper].Position, all[lower].Position, all[ankle].Position
	local long1, long2 = (knee - hip).Magnitude, (foot - knee).Magnitude
	local to = paw.Position - hip
	local far = math.clamp(to.Magnitude, math.abs(long1 - long2) + 0.2, (long1 + long2) * 0.998)
	local now, thigh = (foot - hip).Unit, (knee - hip).Unit
	local axis = now:Cross(thigh)
	axis = if axis.Magnitude < 1e-3 then all[upper].RightVector else axis.Unit
	local open = math.acos(math.clamp(now:Dot(thigh), -1, 1))
	local wanted = math.acos(math.clamp((long1 * long1 + far * far - long2 * long2) / (2 * long1 * far), -1, 1))
	local turn = between(now, to.Unit) * CFrame.fromAxisAngle(axis, wanted - open)
	local newKnee, newFoot = hip + turn * (knee - hip), hip + to.Unit * far
	local shin = between((turn * (foot - knee)).Unit, (newFoot - newKnee).Unit) * turn
	local first = CFrame.new(hip) * turn * all[upper].Rotation
	local second = CFrame.new(newKnee) * shin * all[lower].Rotation
	frame[upper] = (all[rig.Parents[upper]] * rig.Bones0[upper]):Inverse() * first
	frame[lower] = (first * rig.Bones0[lower]):Inverse() * second
	frame[ankle] = (second * rig.Bones0[ankle]):Inverse() * (CFrame.new(newFoot) * paw.Rotation)
end

-- Head and neck stay behind when the chest speeds up, and swing on when it stops.
local function swing(trail: Trail, at: CFrame, chest: Vector3, dt: number)
	local spot = at * chest
	local before = trail.Spot
	trail.Spot = spot
	if not before or dt <= 0 or (spot - before).Magnitude > 12 then
		trail.Angle, trail.Speed, trail.Going = Vector3.zero, Vector3.zero, Vector3.zero
		return
	end
	local going = (spot - before) / dt
	local push = at:VectorToObjectSpace(going - trail.Going) / dt
	trail.Going = going
	if push.Magnitude > 220 then
		push = push.Unit * 220
	end
	local wanted = Vector3.new(-push.Y * 0.0022 + push.Z * 0.0008, push.X * 0.002, -push.X * 0.0012)
	for _ = 1, 3 do
		trail.Speed += ((wanted - trail.Angle) * 60 - trail.Speed * 10) * dt / 3
		trail.Angle += trail.Speed * dt / 3
	end
	if trail.Angle.Magnitude > 0.3 then
		trail.Angle = trail.Angle.Unit * 0.3
	end
end

-- Puts the animal at a spot on the ground. `extra`: looks aside and up on top of the stance, and opens its mouth. The paws
-- stay where the stance has them, however the back turns or sinks, and never go through the ground.
function BeastClips.Apply(rig: Rig, at: CFrame, stance: Stance, extra: Extra, ground: Ground)
	local frame = read(rig, stance)
	-- Evens out what is left of a jolt between two clips.
	local clock = os.clock()
	local dt = clock - rig.ShownAt
	if rig.Shown and dt < 0.2 then
		-- The end of the neck and the tail follow a little later than the body.
		local follow = rig.Follow or rig.Shown
		local middle = table.create(#frame)
		for place, shown in rig.Shown do
			local way = 1 - math.exp(-dt / (LATER[BearClips.Bones[place]] or SETTLE))
			middle[place] = follow[place]:Lerp(frame[place], way)
			frame[place] = shown:Lerp(middle[place], way)
		end
		rig.Follow = middle
	else
		rig.Follow = nil
		dt = 0
	end
	rig.Shown, rig.ShownAt = table.clone(frame), clock

	local weight = extra.Weight
	local float = if weight then weight.Float else 0
	local before = spread(rig, frame)
	local paws = {}
	for index, leg in LEGS do
		local paw, toes = before[places[leg.Paw]], before[places[leg.Toes]].Position
		local under = at * Vector3.new(paw.X, 0, paw.Z)
		local level = ground(under)
		local lift = (level - under.Y) * (1 - float)
		lift += math.max(level + leg.Sole - (at * paw.Position).Y - lift, level + TOES - (at * toes).Y - lift, 0)
		-- From one stance to the next it takes a small step instead of sliding.
		local step, spot = rig.Steps[index], at * paw.Position
		local wanted = 0
		if step.Spot and dt > 0 then
			local moved = Vector2.new(spot.X - step.Spot.X, spot.Z - step.Spot.Z).Magnitude
			local high = spot.Y + lift - level - leg.Sole
			wanted = if moved < 4 then math.clamp((moved / dt - 2) * SLIDE, 0, SLIDE_MOST) * math.clamp(1 - high / 3, 0, 1) * (1 - float) else 0
		end
		step.Spot = spot
		step.Lift += (wanted - step.Lift) * (1 - math.exp(-dt / 0.07))
		lift += step.Lift
		paws[index] = paw + at:VectorToObjectSpace(Vector3.new(0, lift, 0))
	end
	if weight then
		frame[1] = CFrame.new(frame[1].Position + Vector3.new(weight.Shift, -weight.Drop - math.abs(weight.Shift) * 0.2, 0)) * CFrame.Angles(-weight.Nod, 0, -weight.Shift * 0.022) * frame[1].Rotation
	end
	local trail = rig.Trail

	local bodyYaw = extra.BodyYaw or extra.Yaw
	local shake, now = extra.Shake or 0, workspace:GetServerTimeNow() % 1000 * SHAKE_SPEED
	do
		local last = frame[1]
		for index = 2, #CHAIN do
			local place = places[CHAIN[index]]
			local start = last * rig.Rests[index]
			local own = start * frame[place]
			local share = SHARES[index]
			local turned = CFrame.new(own.Position) * CFrame.fromEulerAnglesYXZ((extra.Pitch + trail.Angle.X) * share, ((if index <= 4 then bodyYaw else extra.Yaw) + trail.Angle.Y) * share, math.sin(now - index * 0.5) * SHAKES[index] * shake + trail.Angle.Z * share) * own.Rotation
			frame[place] = start:Inverse() * turned
			last = turned
		end
	end
	local jaw = places.RigJaw
	frame[jaw] = CFrame.identity:Lerp(frame[jaw], JAW_SHARE) * CFrame.Angles(0, 0, extra.Jaw * JAW_OPEN)
	local after = spread(rig, frame)
	swing(trail, at, after[places.RigChest].Position, dt)
	for index, leg in LEGS do
		reach(rig, frame, after, leg, paws[index])
	end
	frame[1] = rig.Bind:Inverse() * frame[1]
	for place, bone in rig.Bones do
		bone.Transform = frame[place]
	end
	rig.Part.CFrame = at * rig.Offset
end

-- Where a bone is in the world, after Apply.
function BeastClips.GetBone(rig: Rig, name: string): Vector3
	return rig.Bones[places[name]].TransformedWorldCFrame.Position
end

return BeastClips
