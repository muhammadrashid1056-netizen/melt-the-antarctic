--!strict
-- BeastController: draws the two giants of Zone 1 (BeastConfig) on this client and plays their way out of the ice.
-- Everything follows from the server's times on the zone folder, so all screens match, also for someone who joins later:
--   MeltPercent1 and 2    how far each one's ice is gone: they stand dead still, and stir more at every checkpoint
--   FinaleAt + Champion   that animal breaks out of its ice, looks at the other one and at you, charges right through the ice
--                         wall and settles in the forest of Zone 2 (WallStood false: the way was open already)
--   OtherFreeAt           the second one shakes the ice off, strolls down to the sea and swims away
-- Players in the zone see the first one as a cutscene with a Skip button. The animals block nobody here: BeastBodies does
-- that on the server, while they are frozen. The mammoth is moved by BeastRig (worked-out poses), the bear by BeastClips
-- (ready-made movements).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EmberConfig = require(ReplicatedStorage.Shared.Config.EmberConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BeastClips = require(script.Parent.BeastClips)
local BeastRig = require(script.Parent.BeastRig)
local CameraController = require(script.Parent.CameraController)
local ClearIceController = require(script.Parent.ClearIceController)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local BeastController = {}

type Pose = BeastConfig.Pose
type Path = { Length: number, Spots: { Vector3 } } -- evenly spaced
type Giant = {
	Beast: BeastConfig.Beast,
	Model: Model,
	Part: MeshPart,
	Rig: BeastRig.Rig?, -- one of the two
	Clips: BeastClips.Rig?,
	Charge: Path, -- from the ice into the wall
	Into: Path, -- on through it, to where it rests
	ToSea: Path, -- from the ice to the water
	Began: number?,
	Last: number,
	Steps: { [string]: number }, -- how often each foot has come down
	StepGait: BeastConfig.Gait?,
	Phases: { number }, -- rounds of the legs on the way into the forest
	Splashed: boolean?, -- it is in the water up to its chest
	Idle: number, -- how much it stands, 0 to 1
	Curl: number, -- radians its trunk is curled up more, to stay out of the ground
	Drop: number, -- studs its body sinks between its legs now
	Shown: Pose?, -- the mammoth as it was drawn last
	At: CFrame,
	Much: number, -- how much it stirs in the ice now
	Wanted: number, -- ... and by its checkpoint
	JoltAt: number, -- os.clock() of the last checkpoint
	Rest: any, -- its last State in the ice: it breaks out from there
	Live: number, -- seconds since it began, also while it waits and talks
	Hold: number, -- how much it does that, 0 to 1
	Talk: number, -- how much it is saying something, 0 to 1
	Told: Told?, -- what it does in the story
	Bows: number, -- how much it bows to you: less while it walks
	Turned: number, -- rounds of the legs its run through the wall goes on from, in the story
	LastLive: number,
	Gone: boolean?, -- in the story: the other one ran through it
	Frost: Frost?,
}
-- In the story: its way through the other one and back to you, worked out 60 times a second from Told.RunAt on, and then the way
-- to the wall, by the share of the time it takes.
type Told = {
	Path: Path, Studs: { number }, Speed: { number }, Phase: { number },
	Arrives: number, -- seconds: it stands before you
	Leave: { From: CFrame, Path: Path, Power: number, Phase: { number } }?,
}
-- The coat of frost that grows over the other one.
type Frost = { Skin: MeshPart, Crystals: { { Part: BasePart, Size: Vector3, At: CFrame, Order: number } } }
type Look = BeastClips.Extra
-- Where it is and how: Phase counts rounds of the legs, Gait is nil when it stands. It has a Pose, or a Stance with a Look.
type State = { At: CFrame, Pose: Pose?, Stance: BeastClips.Stance?, Look: Look?, Phase: number, Gait: BeastConfig.Gait?, Float: number? }

local player = Players.LocalPlayer
local random = Random.new()
local giants: { Giant } = {}
local zoneFolder: Instance
local wall = FinaleConfig.Walls[BeastConfig.Zone + 1]
local endCutscene: (() -> ())? = nil
local speaking = false -- in the story, the one that came free
local snowPuff: ParticleEmitter
local splash: ParticleEmitter
local foam: ParticleEmitter

local FEET = { "FrontLeft", "FrontRight", "BackLeft", "BackRight" }
local PATH_STEPS = 60
local FINE, LEAVE_STEPS = 60, 120 -- how finely its ways in the story are worked out
-- Where the mammoth has its feet.
local STANDS = { FrontLeft = Vector3.new(-5, 0, -8), FrontRight = Vector3.new(5, 0, -8), BackLeft = Vector3.new(-5, 0, 21), BackRight = Vector3.new(5, 0, 21) }
local NEUTRAL = BeastConfig.NewPose()
local NO_LOOK: Look = { Yaw = 0, Pitch = 0, Jaw = 0 }
local STRAIN = 0.03 -- seconds of the clip it leans back when it strains
local TRUNK_ABOVE = 2 -- studs its tip stays above the ground
local SIT_LIFT = 1.8 -- studs: in the clip it sits that deep in the ground
local SIT_SPEED = 0.62 -- share of the clip's speed when it sits down
local CROUCHED = 0.4 -- seconds into StartRun: gathered, and off
local FROZEN_BLOW = 0.6 -- the bear is frozen this far into its Swipe, up on its hind legs
local onGround = RaycastParams.new()
onGround.FilterType = Enum.RaycastFilterType.Include
onGround.FilterDescendantsInstances = { workspace.Terrain }
onGround.IgnoreWater = true

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function smooth(way: number): number
	way = math.clamp(way, 0, 1)
	return way * way * (3 - 2 * way)
end

-- Up at `from`, down again before `to`; `ramp` seconds each.
local function swell(t: number, from: number, to: number, ramp: number): number
	return math.min(smooth((t - from) / ramp), smooth((to - t) / ramp))
end

-- The same with a softer start and end, for heads and cameras.
local function ease(way: number): number
	way = math.clamp(way, 0, 1)
	return way * way * way * (way * (way * 6 - 15) + 10)
end

local function blend(from: Pose, to: Pose, way: number): Pose
	if way <= 0 then
		return from
	elseif way >= 1 then
		return to
	end
	local new: any = {}
	for key, value in from :: any do
		new[key] = value + ((to :: any)[key] - value) * way
	end
	return new
end

-- Paths -------------------------------------------------------------------------

-- Spots at even distances on a line of many.
local function evenPath(fine: { Vector3 }): Path
	local length = 0
	local along = { 0 }
	for step = 2, #fine do
		length += (fine[step] - fine[step - 1]).Magnitude
		table.insert(along, length)
	end
	local spots = {}
	local at = 1
	for step = 0, PATH_STEPS do
		local wanted = length * step / PATH_STEPS
		while at < #along - 1 and along[at + 1] < wanted do
			at += 1
		end
		table.insert(spots, fine[at]:Lerp(fine[at + 1], math.clamp((wanted - along[at]) / math.max(along[at + 1] - along[at], 1e-3), 0, 1)))
	end
	return { Length = length, Spots = spots }
end

-- A bow from one spot to another.
local function newPath(from: Vector3, over: Vector3, to: Vector3): Path
	local fine = {}
	for step = 0, PATH_STEPS * 4 do
		local way = step / (PATH_STEPS * 4)
		table.insert(fine, from:Lerp(over, way):Lerp(over:Lerp(to, way), way))
	end
	return evenPath(fine)
end

-- Smoothly through all the spots. It begins along `first` and ends along `last` (both studs long).
local function newWay(spots: { Vector3 }, first: Vector3, last: Vector3): Path
	local all = { spots[1] - first }
	table.move(spots, 1, #spots, 2, all)
	table.insert(all, spots[#spots] + last)
	local fine = { spots[1] }
	for index = 2, #all - 2 do
		local a, b, c, d = all[index - 1], all[index], all[index + 1], all[index + 2]
		for step = 1, 30 do
			local t = step / 30
			table.insert(fine, (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t * t * t) / 2)
		end
	end
	return evenPath(fine)
end

local function spotOn(path: Path, studs: number): Vector3
	local place = math.clamp(studs / path.Length, 0, 1) * PATH_STEPS
	local at = math.min(math.floor(place), PATH_STEPS - 1)
	return path.Spots[at + 1]:Lerp(path.Spots[at + 2], place - at)
end

-- Its hind feet follow its front feet round the bow.
local function follow(path: Path, studs: number): CFrame
	local here = spotOn(path, studs)
	local ahead, behind = spotOn(path, math.min(studs + 12, path.Length)), spotOn(path, math.max(studs - 12, 0))
	return CFrame.lookAlong(here, (ahead - behind).Unit)
end

-- Poses -------------------------------------------------------------------------

local function gaitPose(gait: BeastConfig.Gait, phase: number, running: boolean): Pose
	local pose: any = BeastConfig.NewPose()
	local stride = gait.Length * gait.Duty
	for _, key in FEET do
		local at = (phase - gait.Starts[key]) % 1
		if at < gait.Duty then
			-- On the ground: carried back under the body, rolling over the toes at the end.
			local way = at / gait.Duty
			pose[key] = Vector3.new(0, 0, (way - 0.5) * stride)
			pose[key .. "Sole"] = -0.35 * smooth((way - 0.75) * 4)
		else
			local way = (at - gait.Duty) / (1 - gait.Duty)
			pose[key] = Vector3.new(0, math.sin(way * math.pi) * gait.Step, (0.5 - smooth(way)) * stride)
			pose[key .. "Sole"] = -0.35 * (1 - way) - 0.75 * math.sin(way * math.pi) * (1 - way) + 0.2 * math.sin(way * math.pi) * way
		end
	end
	local turn = phase * math.pi * 2
	if running then
		-- Gathers and stretches: the back works, the head stays level.
		pose.Rear = math.sin(turn + 0.9) * 0.085
		pose.Lift = math.sin(turn * 2 + 0.4) * 1.1 - 0.6
		pose.Roll = math.sin(turn + 0.5) * 0.045
		pose.Back = math.sin(turn - 0.6) * 0.21
		pose.BackTurn = math.sin(turn + 0.5) * 0.06
		pose.NeckTurn = -math.sin(turn + 0.5) * 0.05
		pose.HeadRoll = -math.sin(turn + 0.5) * 0.03
		pose.Jaw = 0.14 + math.sin(turn) * 0.07
		pose.Neck = -0.1 - math.sin(turn + 0.5) * 0.14
		pose.Head = 0.06 - math.sin(turn + 0.1) * 0.08
		pose.Ears = 0.25
		pose.Trunk = 0.9 + math.sin(turn + 1) * 0.5
		pose.Tail = 1.3
	else
		pose.Lift = math.sin(turn * 2) * 0.7 - 0.5
		pose.Roll = math.sin(turn) * 0.05
		pose.BackTurn = math.sin(turn) * 0.1
		pose.HeadRoll = -math.sin(turn) * 0.035
		pose.Neck = -0.04 + math.sin(turn * 2 + 0.8) * 0.045
		pose.Head = math.sin(turn * 2 + 0.2) * 0.03
		pose.HeadTurn = -math.sin(turn) * 0.06
		pose.Trunk = 0.25 + math.sin(turn) * 0.2
		pose.Ears = 0.15 + math.sin(turn) * 0.12
	end
	pose.Sway = turn
	return pose
end

-- Up on its hind legs, mouth open, head swinging.
local function roarPose(beast: BeastConfig.Beast, now: number, rear: number): Pose
	local up = math.sin(rear)
	return BeastConfig.NewPose({
		Rear = rear,
		Roll = math.sin(now * 2.6) * 0.03,
		Back = 0.12,
		Neck = 0.18 - rear * 0.4,
		NeckTurn = math.sin(now * 3.1) * 0.16,
		Head = 0.22 - rear * 0.3,
		HeadTurn = math.sin(now * 3.1 + 0.5) * 0.12,
		Jaw = 0.62,
		Trunk = 3.3 + math.sin(now * 5) * 0.25,
		Ears = 0.7 + math.sin(now * 9) * 0.12,
		Tail = 1,
		Sway = now * 7,
		FrontLeft = Vector3.new(-2, 50 * up, -18 * up + math.sin(now * 5) * 3 * up),
		FrontRight = Vector3.new(2, 42 * up, -14 * up - math.sin(now * 5) * 3 * up),
		FrontLeftSole = 0.8 * up,
		FrontRightSole = 0.5 * up,
	})
end

-- Pushes against the ice from inside, just before it bursts. `strength` 0 to 1.
local function strainPose(beast: BeastConfig.Beast, t: number, strength: number): Pose
	local pose = table.clone(beast.Pose :: Pose)
	pose.Rear += strength * 0.05
	pose.Neck += strength * 0.14
	pose.HeadTurn += math.sin(t * 5) * 0.08 * strength
	pose.BackTurn += math.sin(t * 4) * 0.05 * strength
	pose.FrontLeft += Vector3.new(0, strength * 3, -strength * 4)
	pose.FrontRight += Vector3.new(0, 0, strength * 2)
	return pose
end

local function strainStance(t: number, strength: number): (BeastClips.Stance, Look)
	return { Clip = "Swipe", Time = FROZEN_BLOW - strength * STRAIN },
		{ Yaw = math.sin(t * 5) * 0.1 * strength, Pitch = strength * 0.1, Jaw = strength * 0.5 }
end

-- In the ice, `much` 0 to 1: only its head drifts, slowly, and now and then an ear or the trunk. `lean` 0 to 1: it leans
-- into the ice with all its weight, and gives up again.
local function stirring(giant: Giant, now: number, much: number, lean: number): State
	local beast = giant.Beast
	-- Not all the time: it stirs, and is quiet again.
	local stirs = much * ease(math.noise(now * 0.11, 40) + 0.55)
	local yaw = math.noise(now * 0.2, 9) * 0.85 * stirs + lean * 0.09
	local pitch = math.noise(now * 0.17, 3) * 0.4 * stirs + lean * 0.07
	if giant.Clips then
		local look: Look = { Yaw = yaw, Pitch = pitch, Jaw = lean * 0.22, BodyYaw = lean * 0.12 }
		return { At = beast.Frozen, Stance = { Clip = "Swipe", Time = FROZEN_BLOW + lean * 0.016 }, Look = look, Phase = 0 }
	end
	local pose = table.clone(beast.Pose :: Pose)
	pose.HeadTurn += yaw * 0.6
	pose.NeckTurn += yaw * 0.4
	pose.HeadRoll += math.noise(now * 0.1, 15) * 0.07 * stirs
	pose.Neck += pitch
	pose.Rear += lean * 0.02
	pose.BackTurn += lean * 0.03
	pose.FrontLeft += Vector3.new(0, lean * 0.8, -lean * 1.2)
	pose.Trunk += math.noise(now * 0.2, 27) * 0.7 * stirs + lean * 0.12
	pose.Ears += math.noise(now * 0.2, 21) * 0.25 * stirs
	return { At = beast.Frozen, Pose = pose, Phase = 0 }
end

-- Head down, one front foot scraping the ground.
local function pawPose(t: number): Pose
	local way = t * 1.9 % 1
	local foot = if way < 0.55 then Vector3.new(0, 0, -7 + way / 0.55 * 13) else Vector3.new(0, math.sin((way - 0.55) / 0.45 * math.pi) * 6, 6 - (way - 0.55) / 0.45 * 13)
	return BeastConfig.NewPose({
		Lift = -1.6,
		Rear = -0.06,
		Neck = -0.3,
		Head = -0.12 + math.sin(t * 6) * 0.04,
		HeadTurn = math.sin(t * 3) * 0.08,
		Trunk = 1.1,
		Ears = 0.5,
		Tail = 0.7,
		Sway = t * 6,
		FrontRight = foot,
		FrontRightSole = if way < 0.55 then -0.2 else -0.8,
	})
end

-- Paddles, with its head (and the trunk) out of the water.
local function swimPose(t: number): Pose
	local turn = t * 4.2
	local pose: any = BeastConfig.NewPose({
		Rear = 0.16 + math.sin(t * 1.7) * 0.025,
		Roll = math.sin(t * 2.1) * 0.035,
		Lift = math.sin(t * 1.7 + 0.6) * 0.9,
		BackTurn = math.sin(t * 2.1) * 0.06,
		Neck = 0.22 + math.sin(t * 2.1) * 0.03,
		Head = -0.06,
		HeadTurn = math.sin(t * 0.8) * 0.12,
		Trunk = 3.4,
		Ears = 0.2 + math.sin(t * 2) * 0.15,
		Sway = turn,
	})
	for at, key in { "FrontLeft", "BackRight", "FrontRight", "BackLeft" } do
		local mine = turn + (if at > 2 then math.pi else 0) + (if at % 2 == 0 then 0.6 else 0)
		pose[key] = Vector3.new(0, 4 + math.sin(mine) * 4, math.cos(mine) * 8)
		pose[key .. "Sole"] = -0.5 + math.sin(mine) * 0.4
	end
	return pose
end

-- It breathes, shifts its weight, looks about and flicks an ear, whatever else it does.
local function alive(pose: Pose, t: number, much: number): Pose
	local new = table.clone(pose)
	local breath = math.sin(t * 1.3)
	new.Lift += breath * 0.35 * much
	new.Back += breath * 0.018 * much
	new.Neck += math.sin(t * 1.3 - 0.8) * 0.03 * much
	new.Head += math.sin(t * 1.3 - 1.4) * 0.018 * much
	new.Roll += math.sin(t * 0.5) * 0.012 * much
	new.NeckTurn += math.noise(t * 0.22, 3) * 0.22 * much
	new.HeadTurn += math.noise(t * 0.3, 9) * 0.22 * much
	new.HeadRoll += math.noise(t * 0.2, 15) * 0.12 * much
	new.Ears += math.max(math.noise(t * 1, 21) - 0.15, 0) * 0.9 * much
	new.Trunk += math.sin(t * 0.6) * 0.16 * much
	new.Jaw += math.max(breath, 0) * 0.04 * much
	return new
end

-- After a landing its legs give way under its weight, and push it up again.
local function land(pose: Pose, late: number): Pose
	if late < 0 or late > 1.1 then
		return pose
	end
	local give = math.exp(-late * 4.5) * math.sin(math.min(late * 9, math.pi * 2))
	local new = table.clone(pose)
	new.Lift -= give * 6
	new.Rear -= give * 0.05
	new.Neck -= give * 0.22
	new.Back -= give * 0.08
	return new
end

-- The height of the ground at a spot, under water too.
local function groundAt(spot: Vector3): number
	local C = BeastConfig
	local function cast(z: number): number
		local hit = workspace:Raycast(Vector3.new(spot.X, 20, z), Vector3.new(0, -80, 0), onGround)
		return if hit then hit.Position.Y elseif z > 214 then C.ForestLevel elseif z > 64 then 0 else C.SeaBed
	end
	local from, to = wall.Corner.Z - 4, wall.Corner.Z + wall.Size.Z + 4
	if spot.Z > from and spot.Z < to then
		-- The ice wall may still stand there: from the one side of it to the other.
		local way = (spot.Z - from) / (to - from)
		return cast(from) * (1 - way) + cast(to) * way
	end
	return cast(spot.Z)
end

-- Down to the feet: stands on the ground, also on the sea bed, until the water is deep enough to carry it. Also gives how
-- much it floats: 0 to 1.
local function settle(beast: BeastConfig.Beast, at: CFrame): (CFrame, number)
	local C = BeastConfig
	-- Evened out, so it does not bob over every bump.
	local function levelAt(spot: Vector3): number
		local along = at.LookVector * 7
		return (groundAt(spot - along) + groundAt(spot) + groundAt(spot + along)) / 3
	end
	local front, back = at.Position + at.LookVector * 12, at.Position - at.LookVector * 16
	local low = C.WaterLevel - beast.Tall * C.SwimDepth
	local frontY, backY = levelAt(front), levelAt(back)
	local float = smooth((low - (frontY + backY) / 2) / 6)
	-- The water takes over softly.
	local function carried(level: number): number
		local way = math.max(5 - math.abs(level - low), 0) / 5
		return math.max(level, low) + way * way * 1.25
	end
	return CFrame.lookAt(Vector3.new(back.X, carried(backY), back.Z), Vector3.new(front.X, carried(frontY), front.Z)) * CFrame.new(0, 0, -16), float
end

-- Seconds it waits and talks (TalkAt), or nil without the story.
local function getTalk(): number?
	local talk = zoneFolder:GetAttribute("Talk")
	return if type(talk) == "number" then talk else nil
end

-- Where the players are for it.
local function getYou(): Vector3
	return if getTalk() then BeastConfig.TalkTo else BeastConfig.You
end

-- Where something is as seen by an animal that stands as it did in the ice: how far aside, and how far up.
local function toward(beast: BeastConfig.Beast, spot: Vector3): (number, number)
	local to = beast.Frozen:PointToObjectSpace(spot) - Vector3.new(0, beast.Tall, -20)
	return math.clamp(math.atan2(-to.X, -to.Z), -1.1, 1.1), math.atan2(to.Y, Vector2.new(to.X, to.Z).Magnitude)
end

-- Where the first one's head turns: at the other animal, then slowly at you. The back follows later than the head.
local function lookAtYou(beast: BeastConfig.Beast, t: number): Look
	local C = BeastConfig
	local function atYou(when: number): number
		return math.min(ease((when - C.YouAt - 0.2) / 1.7), ease((C.ChargeAt + 0.3 - when) / 0.9))
	end
	local you, body = atYou(t), atYou(t - 0.35)
	local yaw, pitch = toward(beast, getYou())
	local other = math.min(ease((t - C.OtherAt + 0.2) / 1.3), ease((C.YouAt + 0.9 - t) / 1.4))
	-- The head dips on its way round, and is never quite still.
	local dip = math.sin(math.min(you, 1) * math.pi) * 0.1
	local still = math.max(you, other)
	return {
		Yaw = yaw * you + math.noise(t * 0.3, 9) * 0.12 * still,
		BodyYaw = yaw * body,
		Pitch = pitch * 0.7 * you - 0.12 * other - dip + math.noise(t * 0.27, 3) * 0.06 * still,
		Jaw = 0.3 * ease((t - C.OtherAt - 0.7) / 0.7) * other + 0.1 * you,
	}
end

-- The second one: shakes the ice off, looks at the hole the other left in the wall, then at you, and at the water last.
local function lookRound(beast: BeastConfig.Beast, t: number): Look
	local O = BeastConfig.Other
	local gapYaw, gapPitch = toward(beast, O.Gap)
	local youYaw, youPitch = toward(beast, BeastConfig.You)
	local function at(when: number): (number, number)
		local gap = math.min(ease((when - O.GapAt) / 1.8), ease((O.YouAt + 1.6 - when) / 2.2))
		local you = math.min(ease((when - O.YouAt) / 2.2), ease((O.LeaveAt + 1.4 - when) / 1.8))
		return gapYaw * gap + youYaw * you, (gapPitch * gap + youPitch * you) * 0.6
	end
	local yaw, pitch = at(t)
	local bodyYaw = at(t - 0.45)
	-- At the water: down to it, up again, and a last look back.
	local down = swell(t, O.ShoreAt - 0.4, O.ShoreAt + 2, 0.9)
	local back = math.min(ease((t - O.ShoreAt - 1.5) / 1.3), ease((O.SwimAt + 0.8 - t) / 1.2))
	return {
		Yaw = yaw + back * beast.Side * 0.9 + math.noise(t * 0.25, 9) * 0.16,
		BodyYaw = bodyYaw + back * beast.Side * 0.5,
		Pitch = pitch - down * 0.75 + math.noise(t * 0.22, 3) * 0.08,
		Jaw = 0.06 * down,
		Shake = swell(t, O.ShakeAt, O.GapAt, 0.45),
	}
end

local function withLook(pose: Pose, look: Look): Pose
	local new = table.clone(pose)
	new.BackTurn += (look.BodyYaw or look.Yaw) * 0.25
	new.NeckTurn += look.Yaw * 0.4
	new.HeadTurn += look.Yaw * 0.35
	new.Head += look.Pitch * 0.6
	new.Neck += look.Pitch * 0.4
	new.Jaw += look.Jaw
	new.Ears += (math.abs(look.Yaw) + look.Jaw) * 0.5
	return new
end

-- Seconds since the hit on the wall as the animal lives them: for a blink it hangs in the ice, then it is through.
local function sinceImpact(t: number): number
	local late = t - BeastConfig.ImpactAt
	local hang = BeastConfig.HangSeconds
	return if late < 0 then late else late - hang * (1 - math.exp(-late / hang))
end

-- Where it is and how its legs go: Studs from where it set off, Speed in studs a second.
type Way = { At: CFrame, Studs: number, Speed: number, Phase: number, Late: number, Swims: boolean?, Float: number? }

-- How much of a run there is in it at this speed, and how much of a step at all.
local function pace(speed: number): (number, number)
	return ease((speed - 18) / 22), ease(speed / 9)
end

-- After the hit, `left` of its time to go (1 to 0): studs into the forest, and studs a second.
local function slowing(giant: Giant, left: number): (number, number)
	local C = BeastConfig
	local far = giant.Into.Length
	return far * (1 - left ^ C.Slows), far * C.Slows / (C.RestAt - C.ImpactAt) * left ^ (C.Slows - 1)
end

-- Rounds of the legs before the hit. The bear's first leap is a clip of its own.
local function phaseAt(giant: Giant, studs: number): number
	return (studs - (if giant.Clips then BeastClips.Travel(giant.Clips, "StartRun", CROUCHED) else 0)) / giant.Beast.Run.Length
end

-- ... and after it, step by step from the run to the walk, so the legs never lose their time.
local PHASES = 160
local function buildPhases(giant: Giant)
	local beast = giant.Beast
	local phase = phaseAt(giant, giant.Charge.Length)
	local before = 0
	for step = 0, PHASES do
		local studs, speed = slowing(giant, 1 - step / PHASES)
		phase += (studs - before) / (beast.Walk.Length + (beast.Run.Length - beast.Walk.Length) * pace(speed))
		before = studs
		giant.Phases[step + 1] = phase
	end
end

-- Faster and faster into the wall, right through it, and ever slower through the forest to where it rests.
local function charge(giant: Giant, t: number): Way
	local C = BeastConfig
	local hit = giant.Charge.Length
	local late = t - C.ChargeAt
	if t < C.ImpactAt then
		local long = C.ImpactAt - C.ChargeAt
		local studs = hit * (late / long) ^ 1.8
		return { At = giant.Beast.Frozen:Lerp(settle(giant.Beast, follow(giant.Charge, studs)), ease(late / 0.9)), Studs = studs, Speed = 1.8 * hit / long * (late / long) ^ 0.8, Phase = phaseAt(giant, studs), Late = late }
	end
	local gone = math.clamp(sinceImpact(t) / (C.RestAt - C.ImpactAt - C.HangSeconds), 0, 1)
	local studs, speed = slowing(giant, 1 - gone)
	local at = follow(giant.Into, studs)
	-- Out of the one bow, into the next.
	at = at:Lerp(CFrame.lookAlong(at.Position, Vector3.zAxis), 1 - smooth(studs / 30))
	local place = gone * PHASES
	local index = math.min(math.floor(place), PHASES - 1)
	local from, to = giant.Phases[index + 1], giant.Phases[index + 2]
	return { At = (settle(giant.Beast, at)), Studs = hit + studs, Speed = speed, Phase = from + (to - from) * (place - index) + giant.Turned, Late = late }
end

-- The second one: down to the water at its ease, a stop there, and off.
local function stroll(giant: Giant, t: number): Way
	local C, O = BeastConfig, BeastConfig.Other
	local path = giant.ToSea
	local late, long, slow = t - O.LeaveAt, O.ShoreAt - O.LeaveAt, 1.6
	local speed = path.Length / (long - slow)
	if t < O.SwimAt then
		local studs, now
		if late < slow then
			studs, now = speed * late * late / slow / 2, speed * late / slow
		elseif late < long - slow then
			studs, now = speed * (late - slow / 2), speed
		else
			local rest = math.max(long - late, 0)
			studs, now = path.Length - speed * rest * rest / slow / 2, speed * rest / slow
		end
		-- From the way it stands, gently into the way it goes.
		return { At = giant.Beast.Frozen:Lerp(settle(giant.Beast, follow(path, studs)), ease(late / 3)), Studs = studs, Speed = now, Phase = 0, Late = late }
	end
	local out, fade = t - O.SwimAt, 5 -- wades in slowly: the water holds it back
	local studs = C.SwimSpeed * (out - fade * (1 - math.exp(-out / fade)))
	local wanted = C.OutToSea - C.Shore
	local look = follow(path, path.Length).LookVector:Lerp(wanted.Unit, smooth(out / 3))
	local at, float = settle(giant.Beast, CFrame.lookAlong(C.Shore + wanted.Unit * studs, look))
	return { At = at * CFrame.new(0, math.sin(out * 1.4) * 0.8 * float, 0), Float = float, Studs = path.Length + studs, Speed = C.SwimSpeed * (1 - math.exp(-out / fade)), Phase = 0, Late = out, Swims = true }
end

-- Round on the spot, to the left: every foot on the ground stays where it is. `angle`: radians for a round of the legs.
local function turnPose(beast: BeastConfig.Beast, phase: number, angle: number): Pose
	local gait = beast.Walk
	local pose: any = gaitPose(gait, phase, false)
	for key, foot in STANDS do
		local way = pose[key].Z / (gait.Length * gait.Duty)
		local turned = CFrame.Angles(0, -way * angle * gait.Duty, 0) * foot - foot
		pose[key] = Vector3.new(turned.X, pose[key].Y, turned.Z)
	end
	pose.NeckTurn += 0.25
	pose.HeadTurn += 0.2
	return pose
end

-- The mammoth `t` seconds after it began to come free. `first`: it goes for the wall.
local function getPosed(giant: Giant, t: number, first: boolean): State
	local C, O = BeastConfig, BeastConfig.Other
	local beast = giant.Beast
	if t < C.FreeSeconds then
		local pose = strainPose(beast, t, ease(t / C.FreeSeconds))
		return { At = beast.Frozen, Pose = blend(giant.Rest.Pose, pose, ease(t / 0.7)), Phase = 0 }
	elseif not first then
		-- No roar: it sets its foot down, shakes its head till the ears fly, and looks round.
		local look = lookRound(beast, t)
		local shake = look.Shake or 0
		local pose = blend(strainPose(beast, t, 1), NEUTRAL, ease((t - C.FreeSeconds) / (beast.OtherLandsAt - C.FreeSeconds)))
		local way = stroll(giant, math.max(t, O.LeaveAt))
		local _, steps = pace(way.Speed)
		if way.Late > 0 then
			pose = blend(pose, gaitPose(beast.Walk, way.Studs / beast.Walk.Length, false), if way.Swims then ease(way.Late / 0.9) else steps)
		end
		if way.Swims then
			pose = blend(pose, swimPose(way.Late), way.Float or 0)
			look = { Yaw = look.Yaw * (1 - smooth(way.Late)), Pitch = 0, Jaw = 0 }
		end
		pose = withLook(pose, look)
		pose.HeadRoll += math.sin(t * 9.5) * 0.3 * shake
		pose.NeckTurn += math.sin(t * 9.5 - 0.5) * 0.16 * shake
		pose.BackTurn += math.sin(t * 9.5 - 1.2) * 0.05 * shake
		pose.Ears += (0.5 + math.sin(t * 9.5 - 0.8) * 0.5) * shake
		-- Dips its trunk into the water and blows it high up.
		pose.Trunk += swell(t, O.ShoreAt + 1.2, O.SwimAt + 0.6, 0.6) * 3
		return { At = if way.Late > 0 then way.At else beast.Frozen, Pose = pose, Phase = way.Studs / beast.Walk.Length, Gait = if way.Speed > 3 and (way.Float or 0) < 0.5 then beast.Walk else nil, Float = way.Float }
	elseif t < C.ChargeAt then
		-- Up and down with all its weight; then it looks round, and scrapes the ground.
		-- Up by its own strength, down by its weight: faster and faster.
		local rear = beast.Rears * smooth((t - C.FreeSeconds) / 0.8) * (1 - math.clamp((t - beast.LandsAt + 0.6) / 0.6, 0, 1) ^ 2)
		local up = blend(NEUTRAL, roarPose(beast, t, rear), swell(t, C.FreeSeconds - 0.75, beast.LandsAt + 0.5, 0.75))
		local pose = blend(strainPose(beast, t, 1), up, ease((t - C.FreeSeconds) / 0.8))
		pose = blend(pose, pawPose((t - C.ChargeAt) * 0.8), ease((t - C.ChargeAt + 1.5) / 0.9) * 0.5)
		return { At = beast.Frozen, Pose = withLook(pose, lookAtYou(beast, t)), Phase = 0 }
	end
	local way = charge(giant, t)
	local runs, steps = pace(way.Speed)
	local pose, phase, gait
	if t < C.ImpactAt then
		phase, gait = way.Phase, beast.Run
		local before = blend(NEUTRAL, pawPose((t - C.ChargeAt) * 0.8), 0.5)
		pose = withLook(blend(before, gaitPose(gait, phase, true), ease(way.Late / 0.7)), lookAtYou(beast, t))
	else
		-- Its legs never stop. From a run to a walk, and to a stand.
		gait = if runs > 0.5 then beast.Run else beast.Walk
		phase = way.Phase
		pose = blend(gaitPose(beast.Walk, phase, false), gaitPose(beast.Run, phase, true), runs)
		pose = blend(NEUTRAL, pose, steps)
	end
	local turned = (t - C.RestAt) / C.TurnSeconds
	if turned > 0 then
		local round = smooth(turned)
		phase = round * C.TurnBy / 0.75
		pose = blend(NEUTRAL, turnPose(beast, phase, 0.75), swell(turned, 0, 1, 0.16))
		way.At *= CFrame.Angles(0, C.TurnBy * round, 0)
		way.Speed = if turned < 0.95 then 8 else 0
	end
	-- Tusks low into the ice, then it tosses it all aside.
	local e = sinceImpact(t)
	local ram = if e < 0 then ease((e + 0.8) / 0.75) else 1 - ease(e / 0.6)
	local toss = swell(e, 0.1, 2.4, 0.7)
	pose = table.clone(pose)
	pose.Neck += toss * 0.34 - ram * 0.36
	pose.Head += toss * 0.24 - ram * 0.26
	pose.HeadTurn += math.sin(e * 5) * 0.2 * toss
	pose.Lift -= ram * 2
	pose.Trunk += ram * 1.2 + toss * 2.2
	pose.Jaw += toss * 0.4
	pose.Ears += toss * 0.5
	return { At = way.At, Pose = pose, Phase = phase, Gait = if way.Speed > 3 then gait else nil }
end

-- Paddles: trots in the water, nose up.
local function swimStance(late: number): (BeastClips.Stance, Look, CFrame)
	local tilt = CFrame.Angles(0.16 + math.sin(late * 1.7) * 0.025, 0, math.sin(late * 2.1) * 0.035)
	return BeastClips.Mix({ Clip = "Walk", Time = late * 0.6, Loop = true }, { Clip = "Trot", Time = late * 0.6, Loop = true }, 0.25), { Yaw = math.sin(late * 0.8) * 0.2, Pitch = 0.35, Jaw = 0.05 }, tilt
end

local function mixLook(from: Look, to: Look, way: number): Look
	local function mid(a: number?, b: number?): number
		return (a or 0) + ((b or 0) - (a or 0)) * way
	end
	return { Yaw = mid(from.Yaw, to.Yaw), Pitch = mid(from.Pitch, to.Pitch), Jaw = mid(from.Jaw, to.Jaw), BodyYaw = mid(from.BodyYaw or from.Yaw, to.BodyYaw or to.Yaw), Shake = mid(from.Shake, to.Shake) }
end

-- How far into its Swipe the bear is, `late` seconds after it came free (BeastConfig.Lunge).
local function lungeAt(late: number): number
	local keys = BeastConfig.Lunge
	local count = #keys
	if late >= keys[count].X then
		return keys[count].Y
	end
	local index = 1
	while index < count - 1 and late >= keys[index + 1].X do
		index += 1
	end
	local from, to = keys[index], keys[index + 1]
	local function slope(place: number): number
		local a, b = keys[math.max(place - 1, 1)], keys[math.min(place + 1, count)]
		return if place == 1 then 0 else (b.Y - a.Y) / (b.X - a.X)
	end
	local long = to.X - from.X
	local way = math.max(late - from.X, 0) / long
	local way2, way3 = way * way, way * way * way
	return (2 * way3 - 3 * way2 + 1) * from.Y + (way3 - 2 * way2 + way) * long * slope(index) + (3 * way2 - 2 * way3) * to.Y + (way3 - way2) * long * slope(index + 1)
end

-- How far its mouth is open by what it says.
local function speech(giant: Giant): number
	local now = giant.Live
	return giant.Talk * math.clamp(0.16 + math.noise(now * 5.2, 31) * 0.34 + math.sin(now * 9) * 0.05, 0.02, 0.4)
end

-- The bear. Its clips are cut so that each begins as the one before it ends: only from and to a loop they are blended.
local function getClipped(giant: Giant, t: number, first: boolean): State
	local C, O = BeastConfig, BeastConfig.Other
	local beast, rig = giant.Beast, giant.Clips :: BeastClips.Rig
	local mix = BeastClips.Mix
	local late = t - C.FreeSeconds
	local function stand(from: number): BeastClips.Stance
		return { Clip = "Stand", Time = math.max(t - from, 0) / 3.33, Loop = true }
	end
	if t < C.FreeSeconds then
		local stance, look = strainStance(t, ease(t / C.FreeSeconds))
		local now = ease(t / 0.7)
		return { At = beast.Frozen, Stance = mix(giant.Rest.Stance, stance, now), Look = mixLook(giant.Rest.Look, look, now), Phase = 0 }
	end
	-- Out of the ice it ends the lunge it was frozen in, and comes down on its four paws.
	local lunge, lunged = lungeAt(late), C.FreeSeconds + C.Lunge[#C.Lunge].X -- when it has ended
	local calmAt = if first then C.ChargeAt - C.CrouchSeconds - 1.5 else lunged + 0.6
	local windAt = calmAt + 1.5
	local stance: BeastClips.Stance = mix({ Clip = "Swipe", Time = lunge }, { Clip = "Angry", Time = math.max(t - lunged, 0) / 4, Loop = true }, ease((t - lunged + 0.9) / 1.2))
	stance = mix(stance, { Clip = "Calm", Time = math.max(t - calmAt, 0) * 0.9 }, ease((t - calmAt + 0.2) / 1.1))
	local _, strained = strainStance(C.FreeSeconds, 1)
	if not first then
		stance = mix(stance, stand(windAt), ease((t - windAt + 0.2) / 0.9))
		local look = mixLook(strained, lookRound(beast, t), ease(late / 1.2))
		if t < O.LeaveAt then
			return { At = beast.Frozen, Stance = stance, Look = look, Phase = 0 }
		end
		local way = stroll(giant, t)
		local gait = beast.Amble or beast.Walk
		-- The first step by the way it has gone, so no paw slides; then the loop.
		local function ambling(studs: number): BeastClips.Stance
			local time, over = BeastClips.TimeAt(rig, "StartAmble", 0.05, studs)
			return mix({ Clip = "StartAmble", Time = time, Moved = studs - over }, { Clip = "Amble", Time = over / gait.Length, Loop = true }, smooth(over / 5))
		end
		local at = way.At
		if way.Swims then
			stance = mix(stand(O.ShoreAt - 1), ambling(way.Studs - giant.ToSea.Length), ease(way.Late / 0.8))
			local swims, swimLook, tilt = swimStance(way.Late)
			local wet = way.Float or 0
			stance, look, at = mix(stance, swims, wet), mixLook(look, swimLook, wet), at * CFrame.identity:Lerp(tilt, wet)
		else
			stance = mix(stance, ambling(way.Studs), ease(way.Late / 0.8))
			stance = mix(stance, stand(O.ShoreAt - 1), ease((t - O.ShoreAt + 1.1) / 1.3))
		end
		return { At = at, Stance = stance, Look = look, Phase = way.Studs / gait.Length, Gait = if way.Speed > 3 and (way.Float or 0) < 0.5 then gait else nil, Float = way.Float }
	end
	-- Gathers itself, and off: also by the way it has gone.
	local wind = math.clamp((t - windAt) / C.CrouchSeconds, 0, 1)
	stance = mix(stance, { Clip = "Stand", Time = giant.Live / 3.33, Loop = true }, giant.Hold) -- it waits, and breathes
	stance = mix(stance, { Clip = "StartRun", Time = ease(wind) * 0.6 * CROUCHED + wind * 0.4 * CROUCHED }, ease((t - windAt) / 0.6))
	local seen = mixLook(strained, lookAtYou(beast, t), ease(late / 1.2))
	seen.Pitch -= BeastConfig.Bows * giant.Hold
	seen.Jaw += speech(giant)
	if t < C.ChargeAt then
		return { At = beast.Frozen, Stance = stance, Look = seen, Phase = 0 }
	end
	local way = charge(giant, t)
	local runs, steps = pace(way.Speed)
	local e = sinceImpact(t)
	local place = way.At
	if t < C.ImpactAt then
		runs, steps = 1, 1
		local time, over = BeastClips.TimeAt(rig, "StartRun", CROUCHED, way.Studs)
		stance = mix({ Clip = "StartRun", Time = time, Moved = way.Studs - over }, { Clip = "Run", Time = way.Phase, Loop = true }, smooth(over / 12))
	else
		stance = mix({ Clip = "Walk", Time = way.Phase, Loop = true }, { Clip = "Run", Time = way.Phase, Loop = true }, runs)
		stance = mix(stand(C.RestAt - 1), stance, steps)
		-- There it turns round, a quarter at a time, and sits down.
		local half = C.TurnSeconds / 2
		local turned = t - C.RestAt
		if turned > 0 then
			local quarter = CFrame.Angles(0, math.pi / 2, 0)
			local sit = turned - C.TurnSeconds
			local now: BeastClips.Stance = if turned < half
				then { Clip = "TurnLeft", Time = turned / half * 2.6667 }
				elseif sit < 0 then { Clip = "TurnLeft", Time = (turned - half) / half * 2.6667, Place = quarter }
				else mix({ Clip = "SitDown", Time = sit * SIT_SPEED, Up = SIT_LIFT * smooth((sit * SIT_SPEED - 1.4) / 0.6), Place = quarter * quarter }, { Clip = "Sitting", Time = math.max(sit - 4 / SIT_SPEED, 0) / 5, Loop = true, Up = SIT_LIFT, Place = quarter * quarter }, ease((sit - 4 / SIT_SPEED + 0.8) / 1.2))
			stance = mix(stance, now, ease(turned / 0.7))
		end
	end
	-- Head down, one shoulder first; out on the other side it shakes the ice out of its fur as it runs.
	local ram = if e < 0 then ease((e + 0.75) / 0.7) else 1 - ease((e - 0.05) / 1)
	local lean = CFrame.Angles(-0.09 * ram, 0, 0.1 * ram * beast.Side)
	local look: Look = {
		Yaw = -0.35 * ram * beast.Side,
		Pitch = -0.5 * ram - 0.12 * runs,
		Jaw = 0.7 * swell(e, 0.1, 1.9, 0.5),
		Shake = swell(e, 1, 3.4, 0.8) * 0.7,
	}
	return {
		At = place * lean,
		Stance = stance,
		Look = mixLook(seen, look, ease(way.Late / 0.9)),
		Phase = way.Phase,
		Gait = if way.Speed > 3 then (if runs > 0.5 then beast.Run else beast.Walk) else nil,
	}
end

-- The story (scene C4) ------------------------------------------------------------

-- Seconds after FinaleAt it stamps its foot and the ice falls off the axe.
local function stompAt(giant: Giant): number?
	local who = StoryConfig.GiantOf(giant.Beast.Name)
	return if who then StoryConfig.GetStart(EmberConfig.Id, who, "Axe") + EmberConfig.Lump.Stamps else nil
end

local function strideOf(beast: BeastConfig.Beast, speed: number): number
	return beast.Walk.Length + (beast.Run.Length - beast.Walk.Length) * pace(speed)
end

-- All it does until its talk is over, worked out beforehand: the same for every player, at any frame rate.
local function buildTold(giant: Giant, talk: number): Told
	local C, T = BeastConfig, BeastConfig.Told
	local beast = giant.Beast
	local spots = { beast.Frozen.Position }
	for _, spot in T.Way do
		table.insert(spots, Vector3.new(spot.X * -beast.Side, 0, spot.Z))
	end
	local path = newWay(spots, beast.Frozen.LookVector * 30, (spots[#spots] - spots[#spots - 1]))
	local told: Told = { Path = path, Studs = {}, Speed = {}, Phase = {}, Arrives = math.huge, Leave = nil }
	local first, strollAt = path.Length - T.Strolls, C.TalkAt + talk * T.StrollAt
	local long = T.SmashAt - T.RunAt
	local top = T.HitAfter * 2.2 / long -- so it has gone that far when it hits
	local studs, speed, phase = 0, 0, 0
	for step = 0, math.ceil((C.TalkAt + talk - T.RunAt) * FINE) + 1 do
		local live = T.RunAt + step / FINE
		if live < T.SmashAt then
			speed = top * ((live - T.RunAt) / long) ^ 1.2
		else
			local last = if live < strollAt then first else path.Length
			speed += ((if live < strollAt then T.Walk else T.Stroll) - speed) * (1 - math.exp(-1 / FINE / T.Calms))
			speed = math.min(speed, math.sqrt(2 * T.Brakes * math.max(last - studs, 0)))
			if speed < 0.5 and told.Arrives == math.huge then
				told.Arrives = live
			end
		end
		studs += speed / FINE
		phase += speed / FINE / strideOf(beast, speed)
		table.insert(told.Studs, studs)
		table.insert(told.Speed, speed)
		table.insert(told.Phase, phase)
	end
	return told
end

local function readTold(told: Told, live: number): (number, number, number)
	local count = #told.Studs
	local place = math.clamp((live - BeastConfig.Told.RunAt) * FINE, 0, count - 1.001)
	local index = math.floor(place)
	local way = place - index
	local function at(list: { number }): number
		return list[index + 1] + (list[index + 2] - list[index + 1]) * way
	end
	return at(told.Studs), at(told.Speed), at(told.Phase)
end

-- Round past the players and to the wall, from wherever it is when its talk is over.
local function buildLeave(giant: Giant, told: Told, live: number)
	local C, T = BeastConfig, BeastConfig.Told
	local studs, _, phase = readTold(told, live)
	local from = follow(told.Path, studs)
	local spots = { from.Position }
	if told.Path.Length - studs < 8 then
		for _, spot in T.Leave do
			table.insert(spots, Vector3.new(spot.X * -giant.Beast.Side, 0, spot.Z))
		end
		table.insert(spots, C.Impact)
	else
		-- It was not done yet (everybody has skipped the scene): a plain bow.
		local far = (C.Impact - from.Position).Magnitude
		local a, b = from.LookVector * far, Vector3.zAxis * far
		for step = 1, 6 do
			local t = step / 6
			table.insert(spots, from.Position * (2 * t ^ 3 - 3 * t ^ 2 + 1) + a * (t ^ 3 - 2 * t ^ 2 + t) + C.Impact * (3 * t ^ 2 - 2 * t ^ 3) + b * (t ^ 3 - t ^ 2))
		end
	end
	local path = newWay(spots, from.LookVector * 20, Vector3.new(0, 0, 20))
	-- As fast at the wall as it goes on behind it.
	local long = C.ImpactAt - C.TalkAt
	local _, speed = slowing(giant, 1)
	local power = math.clamp(speed * long / path.Length, 1.35, 2.6)
	local phases = { phase }
	for step = 1, LEAVE_STEPS do
		local way = (step - 0.5) / LEAVE_STEPS
		local now = path.Length * power * way ^ (power - 1) / long
		phase += now * long / LEAVE_STEPS / strideOf(giant.Beast, now)
		table.insert(phases, phase)
	end
	told.Leave = { From = CFrame.identity, Path = path, Power = power, Phase = phases }
	giant.Turned = phase - giant.Phases[1]
end

type Going = { At: CFrame, Speed: number, Phase: number, Bend: number, Leaves: number? }

-- Where it is, `live` seconds after it began. `t`: the same without its talk.
local function goTold(giant: Giant, told: Told, live: number, t: number): Going
	local C, T = BeastConfig, BeastConfig.Told
	local beast = giant.Beast
	local function bend(path: Path, studs: number): number
		local now, soon = follow(path, studs).LookVector, follow(path, math.min(studs + 16, path.Length)).LookVector
		return math.atan2(now.Z * soon.X - now.X * soon.Z, now:Dot(soon))
	end
	if live >= C.TalkAt + (getTalk() or 0) then
		if not told.Leave then
			buildLeave(giant, told, live)
			told.Leave.From = giant.At
		end
		local leave = told.Leave :: any
		local way = math.clamp((t - C.TalkAt) / (C.ImpactAt - C.TalkAt), 0, 1)
		local studs = leave.Path.Length * way ^ leave.Power
		local place = math.min(way * LEAVE_STEPS, LEAVE_STEPS - 0.001)
		local index = math.floor(place)
		local phase = leave.Phase[index + 1] + (leave.Phase[index + 2] - leave.Phase[index + 1]) * (place - index)
		local on = follow(leave.Path, studs)
		-- Straight into the wall: behind it, it goes on from there.
		local at = settle(beast, on:Lerp(CFrame.lookAlong(on.Position, Vector3.zAxis), smooth(1 - (leave.Path.Length - studs) / 40)))
		return { At = leave.From:Lerp(at, ease((t - C.TalkAt) / 0.8)), Speed = leave.Path.Length * leave.Power * way ^ (leave.Power - 1) / (C.ImpactAt - C.TalkAt), Phase = phase, Bend = bend(leave.Path, studs), Leaves = t - C.TalkAt }
	end
	local studs, speed, phase = readTold(told, live)
	local at = settle(beast, follow(told.Path, studs))
	return { At = beast.Frozen:Lerp(at, ease((live - T.RunAt) / 1)), Speed = speed, Phase = phase, Bend = bend(told.Path, studs), Leaves = nil }
end

-- How it holds its head: at you as soon as it has you in front of it, and on its way where that leads.
local function lookTold(giant: Giant, going: Going, live: number): Look
	local T = BeastConfig.Told
	local to = going.At:PointToObjectSpace(getYou()) - Vector3.new(0, giant.Beast.Tall, -20)
	local yaw = math.atan2(-to.X, -to.Z)
	local you = ease((live - T.SmashAt - 1) / 1.6) * smooth((2.3 - math.abs(yaw)) / 0.9) * (1 - ease((going.Leaves or 0) / 0.9))
	local pitch = math.atan2(to.Y, Vector2.new(to.X, to.Z).Magnitude)
	local bend = math.clamp(going.Bend, -0.9, 0.9) * T.Bends
	yaw = math.clamp(yaw, -1.1, 1.1)
	-- Now and then it looks away: at its own legs, at the sky.
	local stands = 1 - ease(going.Speed / 6)
	return {
		Yaw = yaw * you + bend * (1 - you) + math.noise(live * 0.33, 9) * 0.34 * stands,
		BodyYaw = yaw * you * 0.5 + bend,
		Pitch = pitch * 0.7 * you + math.noise(live * 0.29, 3) * 0.2 * stands,
		Jaw = 0.08 * you,
	}
end

-- How much it lifts a front foot to try it: first the one, then the other, again and again.
local function stampOf(told: Told, live: number, side: number): number
	local S = BeastConfig.Told.Stamps
	local at = live - told.Arrives - S.After
	if at < 0 or at > S.Long then
		return 0
	end
	local beat = at / (S.Long / 4)
	return if math.floor(beat) % 2 == side then math.sin((beat % 1) ^ 1.4 * math.pi) else 0
end

-- Up slowly, down hard at the moment `stomp`.
local function stompOf(live: number, stomp: number): number
	local late = live - stomp
	return if late > 0 or late < -1.1 then 0 else smooth((late + 1.1) / 0.75) * (1 - math.clamp((late + 0.22) / 0.22, 0, 1) ^ 2)
end

local function getTold(giant: Giant, live: number, t: number, before: State): State
	local C, T = BeastConfig, BeastConfig.Told
	local told = giant.Told :: Told
	local beast = giant.Beast
	local going = goTold(giant, told, live, t)
	local runs, steps = pace(going.Speed)
	local look = lookTold(giant, going, live)
	local hit = live - T.SmashAt
	local out = t - C.ImpactAt
	-- Head down into the other one, and into the wall.
	local ram = math.max(if hit < 0 then ease((hit + 0.9) / 0.8) else 1 - ease(hit / 0.55), if out > -0.9 then ease((out + 0.85) / 0.8) else 0)
	local toss = swell(hit, 0.1, 1.7, 0.6)
	local shake = swell(live, told.Arrives - 0.3, told.Arrives - 0.3 + T.Shakes, 0.4)
	local stomp = stompOf(live, stompAt(giant) or math.huge)
	local joined = ease((live - T.RunAt + 0.15) / 0.6)
	local gait = if runs > 0.5 then beast.Run else beast.Walk
	local state: State = { At = going.At, Phase = going.Phase, Gait = if going.Speed > 3 then gait else nil }
	if giant.Clips then
		local mix = BeastClips.Mix
		local stance: BeastClips.Stance = mix({ Clip = "Walk", Time = going.Phase, Loop = true }, { Clip = "Run", Time = going.Phase, Loop = true }, runs)
		stance = mix({ Clip = "Stand", Time = live / 3.33, Loop = true }, stance, steps)
		-- Up on its hind legs and down with both paws: for joy, and on the ice.
		local function pounce(from: number, soft: number)
			local late = live - from
			if late > 0 and late < 2.5 then
				-- (Only the beginning of the clip, and the same way back: the blow itself goes aside.)
				local time = FROZEN_BLOW * (if late < 1.05 then smooth(late / 1.05) else 1 - math.clamp((late - 1.14) / 0.48, 0, 1) ^ 1.8)
				stance = mix(stance, { Clip = "Swipe", Time = time }, math.min(ease(late / 0.45), ease((2.5 - late) / 0.8)) * soft)
			end
		end
		pounce(told.Arrives + T.Stamps.After, 0.55)
		pounce((stompAt(giant) or math.huge) - 1.62, 1)
		state.Stance = mix(before.Stance :: any, stance, joined)
		look.Yaw += -0.35 * ram * beast.Side
		look.Pitch += -0.5 * ram - 0.1 * runs - C.Bows * giant.Hold * (1 - steps)
		look.Jaw += 0.7 * toss + speech(giant)
		look.Shake = math.max(shake, toss * 0.5)
		state.Look = mixLook(before.Look :: Look, look, joined)
		state.At *= CFrame.identity:Lerp(CFrame.Angles(-0.09 * ram, 0, 0.1 * ram * beast.Side), joined) * CFrame.Angles(0, 0, math.clamp(going.Bend, -0.8, 0.8) * 0.12 * steps)
		return state
	end
	local pose = blend(gaitPose(beast.Walk, going.Phase, false), gaitPose(beast.Run, going.Phase, true), runs)
	pose = withLook(blend(NEUTRAL, pose, steps), look)
	pose.BackTurn += (look.BodyYaw or 0) * 0.15 * steps
	pose.Roll += math.clamp(going.Bend, -0.8, 0.8) * 0.1 * steps -- into the bow
	-- Tusks low and through it, then up with them.
	pose.Neck += toss * 0.3 - ram * 0.36
	pose.Head += toss * 0.22 - ram * 0.26
	pose.Lift -= ram * 2
	pose.Trunk += ram * 1.2 + toss * 2.4
	pose.Jaw += toss * 0.4
	-- It shakes off the frost till its ears fly.
	pose.HeadRoll += math.sin(live * 9.5) * 0.3 * shake
	pose.NeckTurn += math.sin(live * 9.5 - 0.5) * 0.16 * shake
	pose.BackTurn += math.sin(live * 9.5 - 1.2) * 0.06 * shake
	pose.Roll += math.sin(live * 9.5 - 1.6) * 0.03 * shake
	pose.Ears += (0.5 + math.sin(live * 9.5 - 0.8) * 0.5) * shake + toss * 0.5
	-- It tries its legs, trunk up.
	local left, right = stampOf(told, live, 0), stampOf(told, live, 1)
	local joy = swell(live, told.Arrives + T.Stamps.After - 0.3, told.Arrives + T.Stamps.After + T.Stamps.Long + 0.5, 0.6)
	local high = T.Stamps.High
	pose.FrontLeft += Vector3.new(0, left * high, -left * 2.5)
	pose.FrontRight += Vector3.new(0, right * high + stomp * 12, -right * 2.5 - stomp * 6)
	pose.FrontLeftSole -= left * 0.5
	pose.FrontRightSole -= right * 0.5 + stomp * 0.6
	pose.Rear += (left + right) * 0.02 + stomp * 0.13
	pose.Roll += (left - right) * 0.03 - stomp * 0.04
	pose.Trunk += joy * 2.3
	pose.Neck += joy * 0.1 + stomp * 0.14
	pose.HeadRoll += math.sin(live * 5.2) * 0.09 * joy
	pose.Ears += (0.3 + math.sin(live * 7) * 0.3) * joy
	pose.Tail += joy * 0.8
	pose = land(pose, live - (stompAt(giant) or math.huge))
	state.Pose = blend(before.Pose :: Pose, pose, joined)
	return state
end

local function getState(giant: Giant, t: number, first: boolean): State
	local told = first and giant.Told ~= nil and giant.Live >= BeastConfig.Told.RunAt - 0.15 and t < BeastConfig.ImpactAt
	if giant.Clips then
		local state = getClipped(giant, if told then math.min(t, BeastConfig.TalkAt) else t, first)
		return if told then getTold(giant, giant.Live, t, state) else state
	end
	local state = getPosed(giant, if told then math.min(t, BeastConfig.TalkAt) else t, first)
	if told then
		state = getTold(giant, giant.Live, t, state)
	end
	if giant.Hold > 0.001 or giant.Talk > 0.001 then
		local stands = if state.Gait then 0.25 else 1
		-- It lowers its great head to you, and talks.
		local pose = table.clone(state.Pose :: Pose)
		giant.Bows += (stands - giant.Bows) * 0.06
		local bows = giant.Hold * giant.Bows
		pose.Neck -= BeastConfig.Bows * 0.6 * bows
		pose.Head -= BeastConfig.Bows * 0.5 * bows
		pose.Lift -= 1.6 * bows
		pose.Jaw += speech(giant)
		pose.Trunk += 0.3 * giant.Hold
		state.Pose = pose
	end
	local lands = if first then giant.Beast.LandsAt else giant.Beast.OtherLandsAt
	state.Pose = alive(land(state.Pose :: Pose, t - (lands - 0.12)), if first then giant.Live else t, ease(t / 2) * (if state.Gait then 0.5 else 1))
	return state
end

-- How far its body sinks between its legs: under every step, and deep when it lands.
local function weigh(giant: Giant, t: number, first: boolean, state: State): number
	local beast, gait = giant.Beast, state.Gait
	local drop = 0
	if gait then
		local much = if gait == beast.Run then BeastConfig.RunDrop else BeastConfig.WalkDrop
		for _, key in FEET do
			local at = (state.Phase - gait.Starts[key]) % 1
			drop += much * math.exp(-at * 9) * math.sin(math.min(at * 14, math.pi))
		end
	end
	if giant.Clips then
		local lands = if first then beast.LandsAt else beast.OtherLandsAt
		for index = 0, 1 do
			-- One front paw, then the other.
			local late = t - lands - index * BeastConfig.SecondPaw
			if late > 0 and late < 1.5 then
				drop += BeastConfig.LandDrop * (1 - index * 0.4) * math.exp(-late * 4) * math.sin(math.min(late * 8, math.pi * 2))
			end
		end
	end
	return drop
end

-- Effects -----------------------------------------------------------------------

local function newPuff(name: string, changes: { [string]: any }): ParticleEmitter
	local spot = Instance.new("Attachment")
	spot.Name = name
	spot.Parent = workspace.Terrain
	local puff = Instance.new("ParticleEmitter")
	puff.Enabled = false
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Rotation = NumberRange.new(0, 360)
	puff.EmissionDirection = Enum.NormalId.Top
	for key, value in changes do
		(puff :: any)[key] = value
	end
	puff.Parent = spot
	return puff
end

local function buildEffects()
	snowPuff = newPuff("GiantSnow", {
		Color = ColorSequence.new(Color3.fromRGB(240, 247, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 9) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.3),
		Speed = NumberRange.new(6, 15),
		SpreadAngle = Vector2.new(78, 78),
		Drag = 3,
		LightInfluence = 1,
	})
	splash = newPuff("GiantSplash", {
		Color = ColorSequence.new(Color3.fromRGB(232, 247, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(0.4, 4.5), NumberSequenceKeypoint.new(1, 6.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.6, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.5),
		Speed = NumberRange.new(16, 44),
		SpreadAngle = Vector2.new(42, 42),
		Acceleration = Vector3.new(0, -58, 0),
		LightInfluence = 0.8,
	})
	foam = newPuff("GiantFoam", {
		Color = ColorSequence.new(Color3.fromRGB(236, 249, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 15) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(2, 3),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(89, 89),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		LightInfluence = 0.9,
	})
end

local function puffAt(puff: ParticleEmitter, spot: Vector3, count: number)
	(puff.Parent :: Attachment).WorldPosition = spot
	puff:Emit(if isLow() then math.ceil(count / 4) else count)
end

local function shakeFrom(position: Vector3, studs: number, seconds: number)
	local far = (workspace.CurrentCamera.CFrame.Position - position).Magnitude
	CameraController.Shake(studs * math.clamp(1.35 - far / 170, 0, 1), seconds)
end

local function shedIce(giant: Giant)
	local placed = BeastConfig.PlaceBody(giant.Beast)
	local capsule = placed[random:NextInteger(1, #placed)]
	local out = random:NextUnitVector() * (capsule.Radius + 3)
	local spot = capsule.From:Lerp(capsule.To, random:NextNumber()) + Vector3.new(out.X, math.abs(out.Y), out.Z)
	IceBreakController.Shatter(spot, if isLow() then 1 else 4)
	MeltEffectsController.Crack(spot)
	SoundController.Play("Snap", spot)
end

local function smashWall()
	local middle = wall.Corner + wall.Size / 2
	SoundController.Play("Crash", middle)
	SoundController.Play("Shatter", middle)
	SoundController.Play("Rumble")
	shakeFrom(middle, 3.4, 1.2)
	-- The big pieces first: there is only room for so many. They fly into the forest, past the camera.
	IceBreakController.Blast(Vector3.new(0, 9, middle.Z), Vector3.new(17, 8, 4), Vector3.new(0, 26, 62), 46)
	for step = 0, if isLow() then 6 else 16 do
		local x = wall.Corner.X + wall.Size.X * (step + 0.5) / (if isLow() then 7 else 17)
		for height = 4, 14, if isLow() then 10 else 5 do
			local spot = Vector3.new(x, height, middle.Z + random:NextNumber(-4, 4))
			IceBreakController.Shatter(spot, if isLow() then 1 else 4)
			MeltEffectsController.Burst(spot)
		end
	end
end

local function passed(giant: Giant, t: number, moment: number): boolean
	return giant.Last < moment and t >= moment
end

-- A foot comes down: snow flies up, or water.
local function playSteps(giant: Giant, state: State)
	local gait = state.Gait
	if not gait then
		return
	end
	local beast = giant.Beast
	local running = gait == beast.Run
	if giant.StepGait ~= gait then
		-- From one gait to the next: its feet are counted anew.
		giant.StepGait = gait
		for _, key in FEET do
			giant.Steps[key] = math.floor(state.Phase - gait.Starts[key])
		end
	end
	for _, key in FEET do
		local count = math.floor(state.Phase - gait.Starts[key])
		if giant.Steps[key] ~= count then
			giant.Steps[key] = count
			local spot = (giant.Part:FindFirstChild(beast.Feet[key], true) :: Bone).TransformedWorldCFrame.Position
			local ground = spot + state.At.LookVector * 3
			ground = Vector3.new(ground.X, groundAt(ground), ground.Z)
			if ground.Y < BeastConfig.WaterLevel - 0.3 then
				puffAt(splash, Vector3.new(ground.X, BeastConfig.WaterLevel, ground.Z), 22)
			else
				puffAt(snowPuff, ground + Vector3.yAxis, if running then 12 else 6)
			end
			SoundController.Play("GiantStep", ground)
			shakeFrom(ground, if running then 0.55 else 0.22, 0.3)
		end
	end
end

local function playEffects(giant: Giant, t: number, first: boolean, state: State)
	local C, O = BeastConfig, BeastConfig.Other
	local beast = giant.Beast
	local middle = state.At.Position + Vector3.new(0, 26, 0)
	local function every(seconds: number): boolean
		return math.floor(giant.Last / seconds) ~= math.floor(t / seconds)
	end
	if t < C.FreeSeconds and every(0.12) then
		shedIce(giant)
		shakeFrom(middle, 0.15 + t / C.FreeSeconds * 0.5, 0.4)
	end
	if passed(giant, t, C.FreeSeconds) then
		for _ = 1, if isLow() then 4 else 16 do
			shedIce(giant)
		end
		SoundController.Play("Shatter", middle)
		SoundController.Play("Crash", middle)
	end
	-- Down on its front feet.
	if passed(giant, t, (if first then beast.LandsAt else beast.OtherLandsAt) ) then
		local spot = state.At * (if giant.Clips then Vector3.new(30, 1, -32) else Vector3.new(0, 1, -14))
		puffAt(snowPuff, spot, if first then 40 else 24)
		SoundController.Play("Crash", spot)
		shakeFrom(spot, if first then 1.4 else 0.8, 0.6)
	end
	if giant.Clips and passed(giant, t, (if first then beast.LandsAt else beast.OtherLandsAt) + C.SecondPaw) then
		local spot = state.At * Vector3.new(-6, 1, -34)
		puffAt(snowPuff, spot, 16)
		SoundController.Play("GiantStep", spot)
		shakeFrom(spot, 0.5, 0.4)
	end
	-- What it shakes off.
	local shakes = if first then giant.Clips ~= nil and t > C.ImpactAt + 1.2 and t < C.ImpactAt + 2.8 else t > O.ShakeAt + 0.3 and t < O.GapAt - 0.4
	if shakes and every(0.1) then
		local spot = middle + state.At.LookVector * random:NextNumber(-10, 20) + Vector3.new(random:NextNumber(-6, 6), random:NextNumber(-4, 10), 0)
		puffAt(snowPuff, spot, 5)
		IceBreakController.Shatter(spot, if isLow() then 1 else 3)
	end
	if first then
		if passed(giant, t, C.FreeSeconds + 0.1) or passed(giant, t, C.ImpactAt + 0.45) then
			SoundController.Play(beast.Roar)
			shakeFrom(middle, 0.7, 1.6)
		end
		if not giant.Clips and not giant.Told and t > C.ChargeAt - 1.4 and t < C.ChargeAt and every(0.16) then
			puffAt(snowPuff, state.At * Vector3.new(6, 1, -8), 5)
		end
		if passed(giant, t, C.ImpactAt) and zoneFolder:GetAttribute("WallStood") == true then
			smashWall()
			puffAt(snowPuff, Vector3.new(0, 6, wall.Corner.Z), 90)
			SoundController.Play("Blast", Vector3.new(0, 10, wall.Corner.Z))
		end
		if giant.Clips and passed(giant, t, C.RestAt + C.TurnSeconds + 2 / SIT_SPEED) then
			puffAt(snowPuff, middle - Vector3.new(0, 24, 0) - state.At.LookVector * 8, 26) -- it sits down
		end
	else
		if passed(giant, t, O.ShakeAt) then
			SoundController.Play("Snap", middle)
		end
		-- The mammoth blows water high over itself.
		if not giant.Clips and t > O.ShoreAt + 2 and t < O.SwimAt and every(0.08) then
			local tip = (giant.Part:FindFirstChild("BN_Nose_07", true) :: Bone).TransformedWorldCFrame.Position
			puffAt(splash, tip, 5)
		end
		-- Its chest pushes into the water, and the water closes round it.
		local at = state.At.Position
		local deep = C.WaterLevel - groundAt(at + state.At.LookVector * 14)
		if t > O.SwimAt and deep > 7 and not giant.Splashed then
			giant.Splashed = true
			local spot = Vector3.new(at.X, C.WaterLevel, at.Z - 18)
			puffAt(splash, spot, 45)
			SoundController.Play("Wave", spot)
			shakeFrom(spot, 0.3, 0.8)
		end
		if t > O.SwimAt and deep > 1.5 and every(0.22) then
			puffAt(foam, Vector3.new(at.X + random:NextNumber(-7, 7), C.WaterLevel + 0.5, at.Z + random:NextNumber(-16, if deep > 7 then 18 else -6)), 2)
			if deep > 5 and (state.Float or 0) < 0.9 then
				puffAt(splash, Vector3.new(at.X + random:NextNumber(-10, 10), C.WaterLevel, at.Z - 18), 6)
			end
		end
	end
	playSteps(giant, state)
end

-- Cutscene ----------------------------------------------------------------------

local function buildScreen(skip: () -> ()): (ScreenGui, { Frame })
	local screen = Instance.new("ScreenGui")
	screen.Name = "Cutscene"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 50
	local bars = {}
	for index = 0, 1 do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, 1 - index)
		bar.Position = UDim2.fromScale(0, index)
		bar.Size = UDim2.fromScale(1, 0.1)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Parent = screen
		TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { AnchorPoint = Vector2.new(0, index) }):Play()
		table.insert(bars, bar)
	end
	local button = Instance.new("TextButton")
	button.Name = "Skip"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -24, 0.9, -14)
	button.Size = UDim2.fromOffset(104, 46)
	button.BackgroundColor3 = UiStyleConfig.Navy
	button.BackgroundTransparency = 0.2
	button.Font = UiStyleConfig.Font
	button.Text = "Skip"
	button.TextSize = 22
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = button
	button.Activated:Connect(skip)
	return screen, bars
end

-- The shots, one after the other, and how wide the lens is (degrees). `s` is the animal's side of the zone.
local function getShot(giant: Giant, t: number): (CFrame, number)
	local C = BeastConfig
	local s = giant.Beast.Side
	local frozen = giant.Beast.Frozen
	local at = giant.At
	if t < C.OtherAt then
		-- Low in the snow, creeping closer while the ice cracks; then in one move round to its front, looking up.
		local way = smooth(t / C.FreeSeconds)
		local low = Vector3.new(s * 4, 5, 30):Lerp(Vector3.new(s * 8, 7, 38), way)
		local lowAim = frozen.Position + Vector3.new(s * -8, 25 + way * 4, 0)
		local rise = (t - C.FreeSeconds) / (C.OtherAt - C.FreeSeconds)
		local front = frozen * CFrame.Angles(0, -s * (0.75 - rise * 0.15), 0) * Vector3.new(0, 7, (if giant.Clips then -96 else -78) + rise * 5) -- the bear comes down towards it
		local frontAim = frozen * Vector3.new(0, 34 - ease(rise) * 12, -16)
		local round = ease((t - C.FreeSeconds + 0.4) / 1.3)
		return CFrame.lookAt(low:Lerp(front, round), lowAim:Lerp(frontAim, round)), 70
	elseif t < C.YouAt then
		-- Over its shoulder: the other one, still in the ice. A long, slow glide.
		local way = (t - C.OtherAt) / (C.YouAt - C.OtherAt)
		return CFrame.lookAt(frozen * Vector3.new(s * (35 - way * 9), 35 + way * 5, 42 - way * 9), frozen * Vector3.new(0, 30, -52)), 54 - way * 10
	elseif t < C.ChargeAt then
		-- From where you stand: its head comes round, and it looks you in the eye while the lens closes in.
		local way = (t - C.YouAt) / (C.ChargeAt - C.YouAt)
		local close = ease(way)
		local lower = if giant.Clips then 0 else ease((t - C.ChargeAt + 1.5) / 0.9) * 8 -- the mammoth lowers its head
		return CFrame.lookAt(C.You:Lerp(frozen.Position + Vector3.new(0, 6, 0), 0.18 + way * 0.14), frozen.Position + frozen.LookVector * 14 + Vector3.new(0, giant.Beast.Tall - 11 + close * 4 - lower, 0)), 54 - close * 16
	elseif t < C.ImpactAt - 0.35 then
		-- Runs along beside it, low over the snow.
		local way = (t - C.ChargeAt) / (C.ImpactAt - 0.35 - C.ChargeAt)
		local spot = Vector3.new(s * -26, 8, 122):Lerp(Vector3.new(s * -34, 6, 168), way)
		return CFrame.lookAt(spot, at.Position + at.LookVector * 12 + Vector3.new(0, 21, 0)), 64 + way * 12
	end
	local late = math.max(t - C.ImpactAt, 0)
	local into = math.sign(giant.Beast.Rest.X) -- the side it turns to in the forest
	if late < C.PassAt then
		-- From the forest: the wall bursts, and there it is. The blow throws the camera back.
		local back = 1 - math.exp(-late * 4.5)
		local kick = if late > 0 and not GuiService.ReducedMotionEnabled then math.exp(-late * 4) * 18 else 0
		return CFrame.lookAt(Vector3.new(into * -3, 7, 261):Lerp(Vector3.new(into * -5, 6, 275), back), Vector3.new(at.Position.X * 0.6, 15 + smooth(late / 1.5) * 8, 224)), 66 + kick
	end
	-- Low beside the path it thunders past; the camera swings in behind it, then on along the bridge, and there stands the castle.
	local way = (late - C.PassAt) / (C.CutsceneUntil - C.ImpactAt - C.PassAt)
	local behind = ease((late - C.PassAt - 0.9) / 3.2)
	local spot = Vector3.new(into * -31, 6 + way * 3, 266):Lerp(Vector3.new(into * (-8 - way * 12), 9 + way * 6, 263 - way * 3), behind)
	local castle = ease((late - C.PassAt - C.CastleAt) / C.CastleSeconds)
	spot = spot:Lerp(C.CastleFrom, castle)
	local toGiant = (at.Position + at.LookVector * 10 * (1 - behind) + Vector3.new(0, 20, 0) - spot).Unit
	return CFrame.lookAlong(spot, toGiant:Lerp((C.CastleAim - spot).Unit, castle)), 70 - castle * 6
end

-- The camera is held by hand: it is never quite still.
local function byHand(t: number): CFrame
	return CFrame.Angles(math.noise(t * 0.4, 1) * 0.018, math.noise(t * 0.35, 5) * 0.02, math.noise(t * 0.3, 9) * 0.01)
end

local function startCutscene(giant: Giant, began: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if endCutscene or not root or not root:IsA("BasePart") then
		return
	end
	if root.Position.Z > wall.Corner.Z or (root.Position - ZoneConfig.Get(BeastConfig.Zone).Origin).Magnitude > BeastConfig.CutsceneReach then
		return
	end
	local gui = player:WaitForChild("PlayerGui")
	local hidden: { ScreenGui } = {}
	for _, other in gui:GetChildren() do
		if other:IsA("ScreenGui") and other.Enabled then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	local function stop()
		if endCutscene then
			endCutscene()
		end
	end
	local screen, bars = buildScreen(stop)
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(236, 248, 255)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 0
	flash.Parent = screen
	local dark = flash:Clone()
	dark.Name = "Dark"
	dark.BackgroundColor3 = Color3.new(0, 0, 0)
	dark.ZIndex = 5
	dark.Parent = screen
	screen.Parent = gui
	local before, beforeLens = workspace.CurrentCamera.CFrame, workspace.CurrentCamera.FieldOfView
	local from = workspace:GetServerTimeNow() - began
	CameraController.SetCutscene(true)
	RunService:BindToRenderStep("BeastCutscene", Enum.RenderPriority.Camera.Value + 1, function()
		local t = workspace:GetServerTimeNow() - began
		if t >= BeastConfig.CutsceneUntil or giant.Began ~= began then
			stop()
			return
		end
		local shot, lens = getShot(giant, t)
		-- Out of the player's own eyes in one glide, and dark for a moment before going back.
		local glide = ease((t - from) / 1.1)
		workspace.CurrentCamera.CFrame = before:Lerp(shot * byHand(t), glide)
		workspace.CurrentCamera.FieldOfView = beforeLens + (lens - beforeLens) * glide
		dark.BackgroundTransparency = 1 - smooth((t - BeastConfig.CutsceneUntil + 0.5) / 0.4)
		-- One soft flash as the wall breaks.
		local late = t - BeastConfig.ImpactAt
		flash.BackgroundTransparency = if late > 0 and late < 0.6 and not GuiService.ReducedMotionEnabled then 1 - 0.5 * math.exp(-late * 9) else 1
	end)
	endCutscene = function()
		endCutscene = nil
		RunService:UnbindFromRenderStep("BeastCutscene")
		dark.BackgroundTransparency = 0
		TweenService:Create(dark, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
		-- Back in the player's own eyes, turned to where it happened.
		local now = player.Character and player.Character:FindFirstChild("Head")
		if now and now:IsA("BasePart") then
			workspace.CurrentCamera.CFrame = CFrame.lookAt(now.Position, Vector3.new(0, now.Position.Y + 8, wall.Corner.Z))
		end
		CameraController.SetCutscene(false)
		for _, other in hidden do
			other.Enabled = true
		end
		for index, bar in bars do
			TweenService:Create(bar, TweenInfo.new(0.4), { AnchorPoint = Vector2.new(0, 2 - index) }):Play()
		end
		local button = screen:FindFirstChild("Skip")
		if button then
			button:Destroy()
		end
		task.delay(0.6, function()
			screen:Destroy()
		end)
	end
end

-- Life --------------------------------------------------------------------------

local function place(giant: Giant, state: State, drop: number, dt: number?)
	giant.At = state.At
	giant.Drop += (drop - giant.Drop) * (if dt then 1 - math.exp(-dt / 0.04) else 1)
	local float = state.Float or 0
	if giant.Clips then
		local look = table.clone(state.Look or NO_LOOK)
		-- While it stands it shifts its weight from one side to the other, and its head is never quite still.
		local shift = 0
		if giant.Began then
			local now = workspace:GetServerTimeNow() - giant.Began
			local stands = if state.Gait == nil and float < 0.1 and now > BeastConfig.FreeSeconds + 2.6 then 1 else 0
			if (state.Stance :: any).Clip == "Sitting" or (state.Stance :: any).Clip == "SitDown" then
				stands = 0.3 -- it sits
			end
			giant.Idle += (stands - giant.Idle) * (1 - math.exp(-(dt or 0) / 0.6))
			shift = (math.sin(now * 0.8) * 0.7 + math.noise(now * 0.4, 77) * 0.8) * BeastConfig.Shift * giant.Idle
			look.Yaw += math.noise(now * 0.35, 81) * 0.16 * giant.Idle - shift * 0.03
			look.Pitch += math.noise(now * 0.3, 85) * 0.1 * giant.Idle
		else
			giant.Idle = 0
		end
		look.Weight = { Drop = giant.Drop, Nod = giant.Drop * BeastConfig.Nod, Float = float, Shift = shift }
		BeastClips.Apply(giant.Clips, state.At, state.Stance :: BeastClips.Stance, look, groundAt)
	else
		-- Evens out what is left of a jolt between two poses.
		local pose = state.Pose :: Pose
		if giant.Shown and dt and dt < 0.2 then
			pose = blend(giant.Shown, pose, 1 - math.exp(-dt / 0.05))
		end
		giant.Shown = pose
		-- Every foot on the ground under it.
		local stands: any = table.clone(pose)
		stands.Lift -= giant.Drop
		stands.Trunk += giant.Curl
		-- The trunk is never still: it swings a little, feels about with its tip, and a wave runs down it.
		if giant.Began then
			local now = workspace:GetServerTimeNow() - giant.Began
			local much = ease(now / 4) * (1 - float * 0.5)
			stands.Sway += now * 1.5
			stands.TrunkTurn += (math.sin(now * 0.75) * 0.6 + math.noise(now * 0.35, 51) * 0.9) * BeastConfig.TrunkSwing * much
			stands.TrunkTip += (math.sin(now * 1.1 + 1) * 0.5 + math.noise(now * 0.5, 63) * 1.1) * BeastConfig.TrunkCurl * much
		end
		for key, home in STANDS do
			local foot = home + stands[key]
			local under = state.At * Vector3.new(foot.X, 0, foot.Z)
			local level = groundAt(under)
			local lift = (level - under.Y) * (1 - float)
			lift += math.max(level - (state.At * foot).Y - lift, 0)
			stands[key] += Vector3.new(0, lift, 0)
		end
		BeastRig.Apply(giant.Rig :: BeastRig.Rig, state.At, stands, dt)
		if dt then
			local tip = BeastRig.GetBone(giant.Rig :: BeastRig.Rig, "BN_Nose_07")
			local short = math.clamp(groundAt(tip) + TRUNK_ABOVE - tip.Y, -4, 8)
			giant.Curl = math.clamp(giant.Curl + short * math.min(dt, 0.05) * 2, 0, 2.4)
		end
	end
end

local function placeFrozen(giant: Giant, now: number, much: number, lean: number)
	giant.Rest = stirring(giant, now, much, lean)
	place(giant, giant.Rest, 0)
end

local function freeze(giant: Giant)
	giant.Began = nil
	giant.Model.Parent = workspace
	giant.Much = 0
	placeFrozen(giant, 0, 0, 0)
end

local function thaw(giant: Giant)
	local frost = giant.Frost
	giant.Frost = nil
	giant.Part.Transparency = 0
	if frost then
		frost.Skin:Destroy()
		for _, crystal in frost.Crystals do
			crystal.Part:Destroy()
		end
	end
end

local function refresh()
	local finaleAt, otherAt = zoneFolder:GetAttribute("FinaleAt"), zoneFolder:GetAttribute("OtherFreeAt")
	local champion = zoneFolder:GetAttribute("Champion")
	for _, giant in giants do
		local mine = champion == giant.Beast.Name
		if champion == nil and (giant.Gone or giant.Frost) then
			-- The shore froze again.
			thaw(giant)
			giant.Gone = nil
			ClearIceController.SetHidden(false)
			giant.Began = nil
			freeze(giant)
		end
		local began: unknown = if champion == nil then nil elseif mine then finaleAt else otherAt
		if began == giant.Began then
			continue
		end
		if type(began) == "number" then
			giant.Began = began
			giant.Last = workspace:GetServerTimeNow() - began
			table.clear(giant.Steps)
			giant.Splashed = nil
			giant.Model.Parent = workspace
			giant.Hold, giant.Talk, giant.Bows, giant.Turned, giant.LastLive = 0, 0, 0, 0, giant.Last
			local talk = getTalk()
			giant.Told = if mine and talk then buildTold(giant, talk) else nil
			-- With the story, scene C4 shows it through your own eyes (EmberStage).
			if mine and getTalk() == nil and zoneFolder:GetAttribute("WallStood") == true and giant.Last < 1.5 then
				task.delay(BeastConfig.CutsceneFrom, startCutscene, giant, began)
			end
		else
			freeze(giant)
		end
	end
end

-- The checkpoints of its own ice.
local function watchIce(giant: Giant, index: number)
	local name = `MeltPercent{index}`
	local function read(quiet: boolean?)
		local percent = zoneFolder:GetAttribute(name)
		local wanted = 0
		for _, stir in BeastConfig.Stirs do
			if type(percent) == "number" and percent >= stir.Percent then
				wanted = math.max(wanted, stir.Much)
			end
		end
		if wanted > giant.Wanted and not quiet then
			giant.JoltAt = os.clock()
		end
		giant.Wanted = wanted
	end
	zoneFolder:GetAttributeChangedSignal(name):Connect(function()
		read()
	end)
	read(true)
end

-- The other one, in the story ----------------------------------------------------

local function getTeller(): Giant?
	for _, giant in giants do
		if giant.Began and giant.Told then
			return giant
		end
	end
	return nil
end

-- Frost creeps up over it, from its feet to its head: crystals first, and a white skin under them.
local function buildFrost(giant: Giant): Frost
	local T = BeastConfig.Told.Frost
	local skin = giant.Part:Clone()
	skin.Name = "Frost"
	for _, thing in skin:GetDescendants() do
		if thing:IsA("SurfaceAppearance") then
			thing:Destroy()
		end
	end
	skin.TextureID = ""
	skin.Material, skin.Color, skin.Transparency, skin.CastShadow = Enum.Material.Ice, T.Color, 1, false
	skin.CanCollide, skin.CanQuery, skin.CanTouch, skin.Anchored = false, false, false, true
	skin.Parent = giant.Model
	for _, bone in giant.Part:GetDescendants() do
		if bone:IsA("Bone") then
			local same = skin:FindFirstChild(bone.Name, true)
			if same and same:IsA("Bone") then
				same.Transform = bone.Transform
			end
		end
	end
	local placed = BeastConfig.PlaceBody(giant.Beast)
	local rng = Random.new(5)
	local low, high = math.huge, -math.huge
	for _, capsule in placed do
		low, high = math.min(low, capsule.From.Y, capsule.To.Y), math.max(high, capsule.From.Y, capsule.To.Y)
	end
	local crystals = {}
	for count = 1, if isLow() then T.CrystalsLow else T.Crystals do
		local capsule = placed[(count - 1) % #placed + 1]
		local along = (capsule.To - capsule.From).Unit
		local out = rng:NextUnitVector()
		out = Vector3.new(out.X, math.abs(out.Y) * 0.7, if out.Z > 0 and rng:NextNumber() < 0.7 then -out.Z else out.Z) -- most on the side of the beach
		out = (out - along * out:Dot(along)).Unit
		local spot = capsule.From:Lerp(capsule.To, rng:NextNumber()) + out * capsule.Radius * 0.5
		local part, size, upright = IceShardModel.newCluster(rng:NextInteger(1, IceShardModel.ClusterKinds))
		part.Transparency = 0.1
		part.Name = "FrostCrystal"
		local tall = rng:NextNumber(T.Height.Min, T.Height.Max) * math.clamp(capsule.Radius / 7, 0.45, 1.1)
		local side = if math.abs(out.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
		local turn = CFrame.fromMatrix(Vector3.zero, out:Cross(side).Unit, out) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
		table.insert(crystals, { Part = part, Size = size * tall, At = CFrame.new(spot) * turn * CFrame.new(0, tall * 0.36, 0) * upright, Order = (spot.Y - low) / math.max(high - low, 1) })
	end
	return { Skin = skin, Crystals = crystals }
end

-- It bursts into ice, and the first one comes out of it.
local function burst(giant: Giant, by: Giant)
	local way = by.At.LookVector
	local placed = BeastConfig.PlaceBody(giant.Beast)
	local middle = (giant.Beast.Frozen * CFrame.new(giant.Beast.Heart)).Position + Vector3.new(0, 24, 0)
	SoundController.Play("Crash", middle)
	SoundController.Play("Shatter", middle)
	SoundController.Play("Blast", middle)
	SoundController.Play("Rumble")
	shakeFrom(middle, 3, 1)
	IceBreakController.Blast(middle, Vector3.new(13, 17, 13), way * 46 + Vector3.new(0, 24, -14), 70)
	for index, capsule in placed do
		local spot = (capsule.From + capsule.To) / 2
		if not isLow() or index % 3 == 1 then
			IceBreakController.Shatter(spot, 3)
			MeltEffectsController.Burst(spot)
		end
	end
	puffAt(snowPuff, middle - Vector3.new(0, 20, 0), 80)
end

local function stepOther(giant: Giant, by: Giant, live: number)
	local T = BeastConfig.Told
	if live >= T.SmashAt then
		if giant.Model.Parent and live < T.SmashAt + 1 then
			burst(giant, by)
		end
		thaw(giant)
		giant.Gone = true
		giant.Model.Parent = nil
		ClearIceController.SetHidden(true)
		return
	elseif live < T.Frost.From then
		return
	end
	local frost = giant.Frost
	if not frost then
		frost = buildFrost(giant)
		giant.Frost = frost
		SoundController.Play("Crack", giant.At.Position + Vector3.new(0, 20, 0))
	end
	local now = frost :: Frost
	local way = (live - T.Frost.From) / (T.Frost.To - T.Frost.From)
	now.Skin.Transparency = 1 - ease((way - 0.1) / 0.9)
	giant.Part.Transparency = if way >= 1 then 1 else 0
	for _, crystal in now.Crystals do
		local grown = ease((way * 1.25 - crystal.Order) / 0.28)
		if grown > 0 then
			crystal.Part.Size = crystal.Size * math.max(grown, 0.05)
			crystal.Part.CFrame = crystal.At
			crystal.Part.Parent = giant.Model
		end
	end
	local beat = math.floor(live / 0.16)
	if beat ~= math.floor(giant.LastLive / 0.16) then
		local high = math.clamp(way, 0, 1) * 44
		for _ = 1, if isLow() then 1 else 3 do
			MeltEffectsController.Vent(giant.At * Vector3.new(random:NextNumber(-14, 14), high + random:NextNumber(-4, 4), random:NextNumber(-18, 10)))
		end
		if beat % 3 == 0 then
			SoundController.Play("Snap", giant.At * Vector3.new(0, high, 0))
		end
	end
	giant.LastLive = live
end

-- What goes with its movements in the story.
local function playTold(giant: Giant, live: number, state: State)
	local told, T = giant.Told :: Told, BeastConfig.Told
	local last = giant.LastLive
	giant.LastLive = live
	local function now(moment: number): boolean
		return last < moment and live >= moment
	end
	local middle = state.At * Vector3.new(0, 26, -8)
	if now(T.RunAt + 0.2) or now(T.SmashAt + 0.5) then
		SoundController.Play(giant.Beast.Roar)
	end
	local shaken = live - told.Arrives + 0.1
	if shaken > 0 and shaken < T.Shakes - 0.5 and math.floor(live / 0.1) ~= math.floor(last / 0.1) then
		local spot = middle + Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-6, 10), random:NextNumber(-9, 9))
		puffAt(snowPuff, spot, 4)
		IceBreakController.Shatter(spot, if isLow() then 1 else 2)
	end
	local function thud(foot: string, much: number)
		local spot = (giant.Part:FindFirstChild(giant.Beast.Feet[foot], true) :: Bone).TransformedWorldCFrame.Position
		local ground = Vector3.new(spot.X, groundAt(spot), spot.Z)
		puffAt(snowPuff, ground + Vector3.yAxis, math.floor(10 + much * 30))
		SoundController.Play("GiantStep", ground)
		shakeFrom(ground, 0.25 + much, 0.4)
	end
	if giant.Clips then
		if now(told.Arrives + T.Stamps.After + 1.62) then
			thud("FrontLeft", 0.4)
		end
	else
		for beat = 1, 4 do
			if now(told.Arrives + T.Stamps.After + T.Stamps.Long / 4 * beat) then
				thud(if beat % 2 == 1 then "FrontLeft" else "FrontRight", 0.1)
			end
		end
	end
	local stomp = stompAt(giant)
	if stomp and now(stomp) then
		thud("FrontRight", 0.9)
		SoundController.Play("Crash", middle)
	end
end

local frames = 0
local function step(dt: number)
	frames += 1
	local told = getTeller()
	for index, giant in giants do
		local began = giant.Began
		if told and giant ~= told and not began and not giant.Gone then
			stepOther(giant, told, told.Live)
			if giant.Frost or giant.Gone then
				continue
			end
		end
		if giant.Model.Parent == nil then
			continue
		elseif not began then
			-- Still in the ice: nothing to do until it stirs. One of the two each frame.
			local late = os.clock() - giant.JoltAt
			-- Slowly in, and more slowly out again.
			local long = BeastConfig.JoltSeconds
			local lean = if late < long then (0.4 + giant.Wanted * 0.6) * math.min(ease(late / (long * 0.4)), ease((long - late) / (long * 0.6))) else 0
			if giant.Much == 0 and giant.Wanted == 0 then
				continue
			end
			local far = (workspace.CurrentCamera.CFrame.Position - giant.At.Position).Magnitude
			if frames % (if isLow() then 4 else 2) == index % 2 and far < BeastConfig.AliveReach then
				giant.Much = if math.abs(giant.Wanted - giant.Much) < 0.01 then giant.Wanted else giant.Much + (giant.Wanted - giant.Much) * 0.015
				placeFrozen(giant, workspace:GetServerTimeNow() % 10000 + index * 37, giant.Much, lean)
			end
			continue
		end
		local t = workspace:GetServerTimeNow() - began
		local first = zoneFolder:GetAttribute("Champion") == giant.Beast.Name
		if first then
			local frozen = if RunService:IsStudio() then workspace:GetAttribute("StoryTime") else nil
			if type(frozen) == "number" and CameraController.IsCutscene() then
				t = frozen -- a scene that is held still in Studio (CutscenePlayer)
			end
			local talk = getTalk() or 0
			local waits = t > BeastConfig.TalkAt and t < BeastConfig.TalkAt + talk - 0.5
			local soft = 1 - math.exp(-dt / 0.35)
			giant.Live = t
			giant.Hold += ((if waits then 1 else 0) - giant.Hold) * soft
			giant.Talk += ((if speaking then 1 else 0) - giant.Talk) * (1 - math.exp(-dt / 0.1))
			t = if t < BeastConfig.TalkAt then t else math.max(t - talk, BeastConfig.TalkAt)
		end
		if not first and t > BeastConfig.Other.GoneAt then
			giant.Model.Parent = nil -- out of sight
			continue
		elseif first and giant.Last > BeastConfig.RestAt + BeastConfig.TurnSeconds + 8 then
			-- At rest in the forest: it only breathes. Nothing to do for who is far away.
			local far = (workspace.CurrentCamera.CFrame.Position - giant.At.Position).Magnitude
			if far > BeastConfig.AliveReach or frames % (if isLow() then 4 else 2) ~= index % 2 then
				continue
			end
		end
		local state = getState(giant, t, first)
		place(giant, state, weigh(giant, t, first, state), dt)
		playEffects(giant, t, first, state)
		if first and giant.Told then
			playTold(giant, giant.Live, state)
		end
		giant.Last = t
	end
end

-- For the story (EmberStage) -------------------------------------------------------

local function getFirst(): Giant?
	for _, giant in giants do
		if giant.Began and zoneFolder:GetAttribute("Champion") == giant.Beast.Name then
			return giant
		end
	end
	return nil
end

-- Seconds since the first one began to break free, or nil if none did.
function BeastController.GetSince(): number?
	local giant = getFirst()
	return if giant then workspace:GetServerTimeNow() - (giant.Began :: number) else nil
end

-- The middle of its head.
function BeastController.GetHead(): Vector3?
	local giant = getFirst()
	if not giant then
		return nil
	elseif giant.Clips then
		return BeastClips.GetBone(giant.Clips, "RigHead")
	end
	return BeastRig.GetBone(giant.Rig :: BeastRig.Rig, "Bip01_Head")
end

-- Seconds after that at which it breaks the ice round the axe (at the latest when it leaves: its talk is cut short when
-- nobody listens); nil without the story.
function BeastController.GetStomp(): number?
	local giant = getFirst()
	local stomp = if giant and giant.Told then stompAt(giant) else nil
	return if stomp then math.min(stomp, BeastConfig.TalkAt + (getTalk() or 0) + 1) else nil
end

-- It is saying something now.
function BeastController.SetSpeaking(on: boolean)
	speaking = on
end

local function setShadows()
	for _, giant in giants do
		giant.Part.CastShadow = not isLow()
	end
end

function BeastController.Start()
	buildEffects()
	task.spawn(function()
		zoneFolder = workspace:WaitForChild("Zones"):WaitForChild(`Zone{BeastConfig.Zone}`)
		local templates = ReplicatedStorage:WaitForChild("Beasts")
		for index, beast in BeastConfig.Beasts do
			local model = templates:WaitForChild(beast.Name):Clone() :: Model
			local part = model:WaitForChild("Body") :: MeshPart
			local from = beast.Frozen.Position
			local giant: Giant = {
				Beast = beast,
				Model = model,
				Part = part,
				Rig = if beast.Clips then nil else BeastRig.new(part, beast),
				Clips = if beast.Clips then BeastClips.new(part) else nil,
				Charge = newPath(from, Vector3.new(0, 0, 156), BeastConfig.Impact),
				Into = newPath(BeastConfig.Impact, BeastConfig.GetTurn(beast), beast.Rest),
				ToSea = newPath(from, Vector3.new(beast.Side * 10, 0, 136), BeastConfig.Shore),
				Began = nil,
				Last = 0,
				Steps = {},
				Phases = {},
				Drop = 0,
				Curl = 0,
				Idle = 0,
				At = beast.Frozen,
				Much = 0,
				Wanted = 0,
				JoltAt = 0,
				Rest = nil,
				Live = 0,
				Hold = 0,
				Talk = 0,
				Told = nil,
				Bows = 0,
				Turned = 0,
				LastLive = 0,
				Gone = nil,
				Frost = nil,
			}
			buildPhases(giant)
			freeze(giant)
			watchIce(giant, index)
			table.insert(giants, giant)
		end
		setShadows()
		player:GetAttributeChangedSignal("LowPerformance"):Connect(setShadows)
		for _, name in { "FinaleAt", "OtherFreeAt", "Champion" } do
			zoneFolder:GetAttributeChangedSignal(name):Connect(refresh)
		end
		refresh()
		RunService.PreRender:Connect(step)
	end)
end

return BeastController
