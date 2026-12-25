--!strict
-- BeastClips: moves the bear of Zone 1 with ready-made movements (BearClips) instead of the worked-out poses of BeastRig. A
-- stance is one clip at a moment, or a mix of two stances. Only sets Bone.Transform, on this client.
--
-- Space: the animal stands at the origin on y = 0 and looks along -Z, in studs. Angles are radians.

local EncodingService = game:GetService("EncodingService")

local BearClips = require(script.Parent.Parent.BearClips)

local BeastClips = {}

-- Time: seconds, or rounds of the legs when Loop is set (the way it covers is then left out: the path does that). Pin: stays
-- where the clip began, but may go up and down. Place: the clip played from another spot than the animal's own.
export type Leaf = { Clip: string, Time: number, Loop: boolean?, Pin: boolean?, Place: CFrame? }
export type Stance = Leaf | { From: any, To: any, Way: number }
export type Extra = { Yaw: number, Pitch: number, Jaw: number }

type Clip = { Seconds: number, Frames: { { CFrame } }, Travel: number }
export type Rig = {
	Part: MeshPart,
	Bones: { Bone },
	Bind: CFrame, -- the first bone (the pelvis) at rest, in the body
	Offset: CFrame, -- the mesh in the body
	Rests: { CFrame }, -- of the chain from pelvis to head, in the bone before it
	Clips: { [string]: Clip },
}

-- From the pelvis to the head, with the share of a look aside each takes.
local CHAIN = { "RigPelvis", "RigSpine1", "RigSpine2", "RigChest", "RigNeck1", "RigNeck2", "RigHead" }
local SHARES = { 0, 0.08, 0.12, 0.16, 0.22, 0.22, 0.2 }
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
	local offset = CFrame.new(part:GetAttribute("Middle") :: Vector3)
	local bind = offset * bones[1].CFrame
	return { Part = part, Bones = bones, Bind = bind, Offset = offset, Rests = rests, Clips = decode(bind) }
end

function BeastClips.Mix(from: Stance, to: Stance, way: number): Stance
	if way <= 0 then
		return from
	elseif way >= 1 then
		return to
	end
	return { From = from, To = to, Way = way }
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
	if stance.Place then
		frame[1] = stance.Place * frame[1]
	end
	return frame
end

-- Puts the animal at a spot on the ground. `extra`: looks aside and up on top of the stance, and opens its mouth.
function BeastClips.Apply(rig: Rig, at: CFrame, stance: Stance, extra: Extra)
	local frame = read(rig, stance)
	if extra.Yaw ~= 0 or extra.Pitch ~= 0 then
		local before = frame[1]
		for index = 2, #CHAIN do
			local place = places[CHAIN[index]]
			local start = before * rig.Rests[index]
			local now = start * frame[place]
			local share = SHARES[index]
			local turned = CFrame.new(now.Position) * CFrame.fromEulerAnglesYXZ(extra.Pitch * share, extra.Yaw * share, 0) * now.Rotation
			frame[place] = start:Inverse() * turned
			before = turned
		end
	end
	local jaw = places.RigJaw
	frame[jaw] = CFrame.identity:Lerp(frame[jaw], JAW_SHARE) * CFrame.Angles(0, 0, extra.Jaw * JAW_OPEN)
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
