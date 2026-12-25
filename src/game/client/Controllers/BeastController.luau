--!strict
-- BeastController: draws the two giants of Zone 1 (BeastConfig) on this client and plays their way out of the ice.
-- Everything follows from the server's times on the zone folder, so all screens match, also for someone who joins later:
--   MeltPercent1 and 2    how far each one's ice is gone: they stand dead still, and stir more at every checkpoint
--   FinaleAt + Champion   that animal breaks out of its ice, looks at the other one and at you, smashes the ice wall, turns
--                         round, runs down to the sea and swims away (WallStood false: the way was open already, so it goes
--                         straight to the sea)
--   OtherFreeAt           the second one comes free and walks to the sea
-- Players in the zone see the first one as a cutscene with a Skip button. The animals block nobody here: BeastBodies does
-- that on the server, while they are frozen. The mammoth is moved by BeastRig (worked-out poses), the bear by BeastClips
-- (ready-made movements).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BeastClips = require(script.Parent.BeastClips)
local BeastRig = require(script.Parent.BeastRig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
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
	ToSea: Path, -- from the wall to the water
	Straight: Path, -- from the ice to the water
	Began: number?,
	Last: number,
	Steps: { [string]: number }, -- how often each foot has come down
	At: CFrame,
	Much: number, -- how much it stirs in the ice now
	Wanted: number, -- ... and by its checkpoint
	JoltAt: number, -- os.clock() of the last checkpoint
}
type Look = BeastClips.Extra
-- Where it is and how: Phase counts rounds of the legs, Gait is nil when it stands. It has a Pose, or a Stance with a Look.
type State = { At: CFrame, Pose: Pose?, Stance: BeastClips.Stance?, Look: Look?, Phase: number, Gait: BeastConfig.Gait? }

local player = Players.LocalPlayer
local random = Random.new()
local giants: { Giant } = {}
local zoneFolder: Instance
local wall = FinaleConfig.Walls[BeastConfig.Zone + 1]
local endCutscene: (() -> ())? = nil
local snowPuff: ParticleEmitter
local splash: ParticleEmitter
local foam: ParticleEmitter

local FEET = { "FrontLeft", "FrontRight", "BackLeft", "BackRight" }
local PATH_STEPS = 60
local NEUTRAL = BeastConfig.NewPose()
local NO_LOOK: Look = { Yaw = 0, Pitch = 0, Jaw = 0 }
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

-- A bow from one spot to another.
local function newPath(from: Vector3, over: Vector3, to: Vector3): Path
	local fine = {}
	local length = 0
	local along = { 0 }
	for step = 0, PATH_STEPS * 4 do
		local way = step / (PATH_STEPS * 4)
		local spot = from:Lerp(over, way):Lerp(over:Lerp(to, way), way)
		table.insert(fine, spot)
		if step > 0 then
			length += (spot - fine[step]).Magnitude
			table.insert(along, length)
		end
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
		Neck = 0.18 - rear * 0.4 + math.sin(now * 31) * 0.014,
		NeckTurn = math.sin(now * 3.1) * 0.16,
		Head = 0.22 - rear * 0.3 + math.sin(now * 27) * 0.016,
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

-- Pushes against the ice from inside. `strength` 0 to 1.
local function strainPose(beast: BeastConfig.Beast, t: number, strength: number): Pose
	local pose = table.clone(beast.Pose :: Pose)
	local push = math.max(math.sin(t * 9), 0) ^ 2 * strength
	pose.Rear += push * 0.05
	pose.Neck += push * 0.16 + math.sin(t * 38) * 0.02 * strength
	pose.HeadTurn += math.sin(t * 11) * 0.1 * strength
	pose.Roll += math.sin(t * 34) * 0.012 * strength
	pose.BackTurn += math.sin(t * 7) * 0.07 * strength
	pose.FrontLeft += Vector3.new(0, push * 3, -push * 4)
	pose.FrontRight += Vector3.new(0, 0, push * 2)
	pose.Sway = t * 6 * strength
	return pose
end

local function strainStance(t: number, strength: number): (BeastClips.Stance, Look)
	local push = math.max(math.sin(t * 9), 0) ^ 2 * strength
	return { Clip = "Swipe", Time = FROZEN_BLOW + push * 0.05 + math.sin(t * 36) * 0.004 * strength },
		{ Yaw = math.sin(t * 11) * 0.16 * strength, Pitch = push * 0.12, Jaw = push * 0.5 }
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

local function ramPose(): Pose
	return BeastConfig.NewPose({ Lift = -2, Rear = -0.05, Back = -0.08, Neck = -0.42, Head = -0.3, Trunk = 1.6, Ears = 0.1, Tail = 1.4, FrontLeft = Vector3.new(0, 3, -9), FrontRight = Vector3.new(0, 0, -5), BackLeft = Vector3.new(0, 0, 9), BackRight = Vector3.new(0, 0, 6) })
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
	local breath = math.sin(t * 1.9)
	new.Lift += breath * 0.35 * much
	new.Back += breath * 0.018 * much
	new.Neck += math.sin(t * 1.9 - 0.8) * 0.03 * much
	new.Head += math.sin(t * 1.9 - 1.4) * 0.018 * much
	new.Roll += math.sin(t * 0.83) * 0.012 * much
	new.NeckTurn += math.noise(t * 0.45, 3) * 0.22 * much
	new.HeadTurn += math.noise(t * 0.7, 9) * 0.22 * much
	new.HeadRoll += math.noise(t * 0.5, 15) * 0.12 * much
	new.Ears += math.max(math.noise(t * 1.7, 21) - 0.15, 0) * 0.9 * much
	new.Trunk += math.sin(t * 0.9) * 0.16 * much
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

-- Down to the feet: stands on the ground, or floats once it is out at sea.
local function settle(beast: BeastConfig.Beast, at: CFrame): CFrame
	local C = BeastConfig
	local function heightAt(spot: Vector3): number
		if spot.Z > C.SwimFrom + 60 then
			return 0
		end
		local hit = workspace:Raycast(Vector3.new(spot.X, 20, spot.Z), Vector3.new(0, -50, 0), onGround)
		return if hit then hit.Position.Y else -9
	end
	local front, back = at.Position + at.LookVector * 12, at.Position - at.LookVector * 16
	local floating = smooth((C.SwimFrom - at.Position.Z) / (C.SwimFrom - C.SwimAt))
	local low = C.WaterLevel - beast.Tall * C.SwimDepth
	local frontY, backY = heightAt(front), heightAt(back)
	frontY += (low - frontY) * floating
	backY += (low - backY) * floating
	return CFrame.lookAt(Vector3.new(back.X, backY, back.Z), Vector3.new(front.X, frontY, front.Z)) * CFrame.new(0, 0, -16)
end

-- Where its head turns: at the other animal, then at you.
local function lookAtYou(beast: BeastConfig.Beast, t: number): Look
	local C = BeastConfig
	local you = swell(t, C.YouAt - 0.15, C.ChargeAt + 0.25, 0.4)
	local to = beast.Frozen:PointToObjectSpace(C.You) - Vector3.new(0, beast.Tall, -20)
	local yaw = math.clamp(math.atan2(-to.X, -to.Z), -1.1, 1.1)
	local pitch = math.atan2(to.Y, Vector2.new(to.X, to.Z).Magnitude)
	local other = swell(t, C.LandedAt - 0.1, C.YouAt + 0.1, 0.35)
	return { Yaw = yaw * you, Pitch = pitch * 0.7 * you + 0.1 * other, Jaw = 0.35 * other + 0.12 * you }
end

local function withLook(pose: Pose, look: Look): Pose
	local new = table.clone(pose)
	new.BackTurn += look.Yaw * 0.25
	new.NeckTurn += look.Yaw * 0.4
	new.HeadTurn += look.Yaw * 0.35
	new.Head += look.Pitch * 0.6
	new.Neck += look.Pitch * 0.4
	new.Jaw += look.Jaw
	new.Ears += (math.abs(look.Yaw) + look.Jaw) * 0.5
	return new
end

-- The way it goes, the same for both; how it moves follows from this.
type Way = { At: CFrame, Phase: number, Gait: BeastConfig.Gait?, Late: number, Swims: boolean? }

local function goAlong(giant: Giant, path: Path, t: number, from: number, to: number, slow: number, gait: BeastConfig.Gait): Way
	local C = BeastConfig
	local speed = path.Length / (to - from - slow / 2)
	if t < to then
		local late = t - from
		local studs = speed * (if late < slow then late * late / slow / 2 else late - slow / 2)
		return { At = settle(giant.Beast, follow(path, studs)), Phase = studs / gait.Length, Gait = gait, Late = late }
	end
	-- From the water's edge on.
	local late, fade = t - to, 1.1
	local studs = C.SwimSpeed * late + (speed - C.SwimSpeed) * fade * (1 - math.exp(-late / fade))
	local wanted = C.OutToSea - C.Shore
	local look = follow(path, path.Length).LookVector:Lerp(wanted.Unit, smooth(late / 3))
	local at = CFrame.lookAlong(C.Shore + wanted.Unit * studs, look)
	return { At = settle(giant.Beast, at), Phase = (path.Length + studs) / gait.Length, Late = late, Swims = true }
end

local function charge(giant: Giant, t: number): Way
	local C = BeastConfig
	local path, gait = giant.Charge, giant.Beast.Run
	local hit = path.Length - (C.Through - C.Impact).Magnitude
	local late = t - C.ChargeAt
	local studs
	if t < C.ImpactAt then
		studs = hit * (late / (C.ImpactAt - C.ChargeAt)) ^ 1.5
	else
		studs = hit + (path.Length - hit) * (1 - (1 - (t - C.ImpactAt) / (C.ThroughAt - C.ImpactAt)) ^ 2)
	end
	return { At = giant.Beast.Frozen:Lerp(follow(path, studs), smooth(late / 0.5)), Phase = math.min(studs, hit) / gait.Length, Gait = gait, Late = late }
end

-- The mammoth `t` seconds after it began to come free. `charges`: it goes for the wall first.
local function getPosed(giant: Giant, t: number, charges: boolean): State
	local C = BeastConfig
	local beast = giant.Beast
	if t < C.FreeSeconds then
		return { At = beast.Frozen, Pose = strainPose(beast, t, smooth(t / C.FreeSeconds)), Phase = 0 }
	elseif t < C.ChargeAt then
		-- Up and down with all its weight; then it looks round, and scrapes the ground.
		local rear = beast.Rears * swell(t, C.FreeSeconds, C.LandedAt, 0.4)
		local up = blend(NEUTRAL, roarPose(beast, t, rear), swell(t, C.FreeSeconds - 0.3, C.LandedAt + 0.1, 0.4))
		local pose = blend(beast.Pose :: Pose, up, smooth((t - C.FreeSeconds) / 0.35))
		if charges then
			pose = blend(pose, pawPose(t - C.ChargeAt), smooth((t - C.ChargeAt + 0.75) / 0.3) * 0.8)
		end
		return { At = beast.Frozen, Pose = withLook(pose, lookAtYou(beast, t)), Phase = 0 }
	elseif not charges then
		local way = goAlong(giant, giant.Straight, t, C.ChargeAt, C.OtherShoreAt, 1.2, beast.Walk)
		local pose = gaitPose(beast.Walk, way.Phase, false)
		if way.Swims then
			pose = blend(pose, swimPose(way.Late), smooth((way.Late - 0.8) / 2))
		else
			pose = withLook(blend(NEUTRAL, pose, smooth(way.Late)), lookAtYou(beast, t))
		end
		return { At = way.At, Pose = pose, Phase = way.Phase, Gait = way.Gait }
	elseif t < C.ThroughAt then
		local way = charge(giant, t)
		local pose
		if t < C.ImpactAt then
			pose = blend(pawPose(t - C.ChargeAt), gaitPose(beast.Run, way.Phase, true), smooth(way.Late * 4))
			pose = blend(withLook(pose, lookAtYou(beast, t)), ramPose(), smooth((t - C.ImpactAt + 0.25) / 0.25))
		else
			pose = blend(ramPose(), NEUTRAL, smooth((t - C.ImpactAt) / (C.ThroughAt - C.ImpactAt)))
		end
		return { At = way.At, Pose = pose, Phase = way.Phase, Gait = way.Gait }
	end
	local wallEnd = CFrame.lookAlong(C.Through, Vector3.zAxis)
	if t < C.CheerUntil then
		return { At = wallEnd, Pose = blend(NEUTRAL, roarPose(beast, t, beast.Rears * 0.75 * swell(t, C.ThroughAt, C.CheerUntil, 0.5)), swell(t, C.ThroughAt - 0.05, C.CheerUntil, 0.35)), Phase = 0 }
	elseif t < C.TurnedAt then
		-- Round on the spot, step by step, its head first.
		local round = smooth((t - C.CheerUntil) / (C.TurnedAt - C.CheerUntil))
		local phase = (t - C.CheerUntil) * 1.35
		local pose = table.clone(blend(NEUTRAL, gaitPose(beast.Walk, phase, false), swell(t, C.CheerUntil, C.TurnedAt, 0.3) * 0.75))
		local lead = math.sin(round * math.pi) * -beast.Side
		pose.NeckTurn += lead * 0.4
		pose.BackTurn += lead * 0.25
		return { At = wallEnd * CFrame.Angles(0, math.pi * round * -beast.Side, 0), Pose = pose, Phase = phase, Gait = beast.Walk }
	end
	local way = goAlong(giant, giant.ToSea, t, C.TurnedAt, C.ShoreAt, 1, beast.Run)
	local pose = gaitPose(beast.Run, way.Phase, true)
	if way.Swims then
		pose = blend(blend(pose, gaitPose(beast.Walk, way.Phase, false), smooth(way.Late / 1.5)), swimPose(way.Late), smooth((way.Late - 0.8) / 2))
	else
		pose = blend(NEUTRAL, pose, smooth(way.Late / 0.6))
	end
	return { At = way.At, Pose = pose, Phase = way.Phase, Gait = way.Gait }
end

-- Paddles: trots in the water, nose up.
local function swimStance(late: number): (BeastClips.Stance, Look, CFrame)
	local tilt = CFrame.Angles(0.16 + math.sin(late * 1.7) * 0.025, 0, math.sin(late * 2.1) * 0.035)
	return { Clip = "Trot", Time = late * 0.75, Loop = true }, { Yaw = math.sin(late * 0.8) * 0.2, Pitch = 0.35, Jaw = 0.05 }, tilt
end

-- The bear.
local function getClipped(giant: Giant, t: number, charges: boolean): State
	local C = BeastConfig
	local beast = giant.Beast
	local mix = BeastClips.Mix
	local function stand(): BeastClips.Stance
		return { Clip = "Stand", Time = t % 3.33 }
	end
	local function swim(way: Way, before: BeastClips.Stance): State
		local stance, look, tilt = swimStance(way.Late)
		local wet = smooth((way.Late - 0.6) / 1.6)
		return {
			At = way.At * CFrame.identity:Lerp(tilt, wet),
			Stance = mix(before, stance, wet),
			Look = { Yaw = look.Yaw * wet, Pitch = look.Pitch * wet, Jaw = look.Jaw * wet },
			Phase = way.Phase,
		}
	end
	if t < C.FreeSeconds then
		local stance, look = strainStance(t, smooth(t / C.FreeSeconds))
		return { At = beast.Frozen, Stance = stance, Look = look, Phase = 0 }
	elseif t < C.ChargeAt then
		-- It ends the blow it was frozen in, steps back, and looks round.
		local blow: BeastClips.Stance = { Clip = "Swipe", Time = FROZEN_BLOW + (t - C.FreeSeconds) * 1.5 }
		return { At = beast.Frozen, Stance = mix(blow, stand(), smooth((t - C.LandedAt) / 0.35)), Look = lookAtYou(beast, t), Phase = 0 }
	elseif not charges then
		local way = goAlong(giant, giant.Straight, t, C.ChargeAt, C.OtherShoreAt, 1.2, beast.Walk)
		local walk: BeastClips.Stance = { Clip = "Walk", Time = way.Phase, Loop = true }
		if way.Swims then
			return swim(way, walk)
		end
		return { At = way.At, Stance = mix(stand(), walk, smooth(way.Late)), Look = lookAtYou(beast, t), Phase = way.Phase, Gait = way.Gait }
	elseif t < C.ThroughAt then
		-- Runs, and leaps at the wall with both paws.
		local way = charge(giant, t)
		local leap = t - C.ImpactAt + 0.35
		local run = mix(stand(), { Clip = "Run", Time = way.Phase, Loop = true }, smooth(way.Late / 0.3))
		local stance = mix(run, { Clip = "Lunge", Time = 0.2 + leap, Pin = true }, smooth(leap / 0.18))
		return { At = way.At, Stance = stance, Look = { Yaw = lookAtYou(beast, t).Yaw, Pitch = -0.3 * smooth(way.Late / 0.3), Jaw = 0.25 * smooth(leap / 0.3) }, Phase = way.Phase, Gait = if leap < 0 then way.Gait else nil }
	end
	local wallEnd = CFrame.lookAlong(C.Through, Vector3.zAxis)
	local half = (C.TurnedAt - C.CheerUntil) / 2
	-- Twice a quarter turn; `from` is where the animal counts as standing.
	local function turning(from: CFrame): BeastClips.Stance
		local late = t - C.CheerUntil
		local base = from:ToObjectSpace(wallEnd)
		local first: BeastClips.Stance = { Clip = "TurnRight", Time = 0.35 + late / half * 2, Place = base }
		local second: BeastClips.Stance = { Clip = "TurnRight", Time = 0.35 + (late - half) / half * 2, Place = base * CFrame.Angles(0, -math.pi / 2, 0) }
		return mix(first, second, smooth((late - half + 0.1) / 0.25))
	end
	if t < C.TurnedAt then
		local up = t - C.ThroughAt
		local cheer = mix({ Clip = "Lunge", Time = 0.55 + t - C.ImpactAt, Pin = true }, { Clip = "Rise", Time = 1.35 + up * 1.5 }, smooth(up / 0.3))
		cheer = mix(cheer, { Clip = "Sink", Time = (up - 1.25) * 1.25 }, smooth((up - 1.15) / 0.2))
		local round = smooth((t - C.CheerUntil + 0.1) / 0.35)
		return {
			At = wallEnd,
			Stance = if round > 0 then mix(cheer, turning(wallEnd), round) else cheer,
			Look = { Yaw = math.sin(t * 3.1) * 0.2 * (1 - round), Pitch = 0.1 * (1 - round), Jaw = swell(t, C.ThroughAt + 0.2, C.CheerUntil - 0.3, 0.25) },
			Phase = (t - C.CheerUntil) * 1.35,
			Gait = if t > C.CheerUntil then beast.Walk else nil,
		}
	end
	local way = goAlong(giant, giant.ToSea, t, C.TurnedAt, C.ShoreAt, 1, beast.Run)
	local run: BeastClips.Stance = { Clip = "Run", Time = way.Phase, Loop = true }
	if way.Swims then
		return swim(way, run)
	end
	return { At = way.At, Stance = if way.Late < 0.4 then mix(turning(way.At), run, smooth(way.Late / 0.4)) else run, Look = NO_LOOK, Phase = way.Phase, Gait = way.Gait }
end

local function getState(giant: Giant, t: number, charges: boolean): State
	if giant.Clips then
		return getClipped(giant, t, charges)
	end
	local C = BeastConfig
	local state = getPosed(giant, t, charges)
	local pose = alive(land(state.Pose :: Pose, t - (C.LandedAt - 0.12)), t, if state.Gait then 0.5 else 1)
	state.Pose = if charges then land(pose, t - (C.CheerUntil - 0.12)) else pose
	return state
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
	shakeFrom(middle, 2, 1.3)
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
	for _, key in FEET do
		local count = math.floor(state.Phase - gait.Starts[key])
		if giant.Steps[key] ~= count then
			giant.Steps[key] = count
			local spot = (giant.Part:FindFirstChild(beast.Feet[key], true) :: Bone).TransformedWorldCFrame.Position
			local ground = Vector3.new(spot.X, state.At.Position.Y, spot.Z) + state.At.LookVector * 6
			if ground.Y < BeastConfig.WaterLevel + 1.5 and ground.Z < BeastConfig.Shore.Z then
				puffAt(splash, Vector3.new(ground.X, BeastConfig.WaterLevel, ground.Z), 22)
			else
				puffAt(snowPuff, ground + Vector3.yAxis, if running then 12 else 6)
			end
			SoundController.Play("GiantStep", ground)
			shakeFrom(ground, if running then 0.55 else 0.22, 0.3)
		end
	end
end

local function playEffects(giant: Giant, t: number, charges: boolean, state: State)
	local C = BeastConfig
	local middle = state.At.Position + Vector3.new(0, 26, 0)
	if t < C.FreeSeconds then
		if math.floor(giant.Last / 0.12) ~= math.floor(t / 0.12) then
			shedIce(giant)
			shakeFrom(middle, 0.15 + t / C.FreeSeconds * 0.5, 0.4)
		end
	end
	if passed(giant, t, C.FreeSeconds) then
		for _ = 1, if isLow() then 4 else 16 do
			shedIce(giant)
		end
		SoundController.Play("Shatter", middle)
		SoundController.Play("Crash", middle)
	end
	if passed(giant, t, C.FreeSeconds + 0.1) or (charges and passed(giant, t, C.ThroughAt + 0.3)) then
		SoundController.Play(giant.Beast.Roar)
		shakeFrom(middle, 0.7, 1.6)
	end
	-- Down on its front feet again.
	local early = if giant.Clips then 0.45 else 0.08
	if passed(giant, t, C.LandedAt - early) or (charges and passed(giant, t, C.CheerUntil - early)) then
		local spot = state.At.Position + state.At.LookVector * 14 + Vector3.yAxis
		puffAt(snowPuff, spot, 40)
		SoundController.Play("Crash", spot)
		shakeFrom(spot, 1.1, 0.6)
	end
	if charges and not giant.Clips and t > C.ChargeAt - 0.6 and t < C.ChargeAt and math.floor(giant.Last / 0.16) ~= math.floor(t / 0.16) then
		puffAt(snowPuff, state.At * Vector3.new(6, 1, -8), 5)
	end
	if charges and passed(giant, t, C.ImpactAt) then
		smashWall()
		puffAt(snowPuff, Vector3.new(0, 6, wall.Corner.Z), 60)
	end
	local shoreAt = if charges then C.ShoreAt else C.OtherShoreAt
	if passed(giant, t, shoreAt + 0.35) then
		local spot = Vector3.new(state.At.Position.X, C.WaterLevel, state.At.Position.Z - 14)
		puffAt(splash, spot, if charges then 90 else 45)
		SoundController.Play("Wave", spot)
		shakeFrom(spot, if charges then 0.9 else 0.3, 0.8)
	end
	if t > shoreAt and math.floor(giant.Last / 0.22) ~= math.floor(t / 0.22) then
		local spot = state.At.Position
		puffAt(foam, Vector3.new(spot.X + random:NextNumber(-7, 7), C.WaterLevel + 0.5, spot.Z + random:NextNumber(-8, 18)), 2)
		if t < shoreAt + 4 then
			puffAt(splash, Vector3.new(spot.X + random:NextNumber(-10, 10), C.WaterLevel, spot.Z - 14), 9)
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

-- The shots, one after the other. `s` is the animal's side of the zone.
local function getShot(giant: Giant, t: number): CFrame
	local C = BeastConfig
	local s = giant.Beast.Side
	local frozen = giant.Beast.Frozen
	local at = giant.At
	local head = at.Position + at.LookVector * 20 + Vector3.new(0, giant.Beast.Tall, 0)
	if t < C.FreeSeconds then
		-- Low in the snow, creeping closer while the ice cracks.
		local way = smooth(t / C.FreeSeconds)
		return CFrame.lookAt(Vector3.new(s * 4, 5, 30):Lerp(Vector3.new(s * 8, 7, 38), way), frozen.Position + Vector3.new(s * -8, 25 + way * 4, 0))
	elseif t < C.LandedAt then
		-- In front of it on the side of the beach, looking up.
		local way = (t - C.FreeSeconds) / (C.LandedAt - C.FreeSeconds)
		local spot = frozen * CFrame.Angles(0, -s * (0.75 - way * 0.15), 0) * Vector3.new(0, 7, -78 + way * 5)
		return CFrame.lookAt(spot, frozen * Vector3.new(0, 34 - way * 9, -16))
	elseif t < C.YouAt then
		-- Over its shoulder: the other one, still in the ice.
		local way = (t - C.LandedAt) / (C.YouAt - C.LandedAt)
		return CFrame.lookAt(frozen * Vector3.new(s * (30 - way * 3), 40, 34 - way * 5), frozen * Vector3.new(0, 30, -52))
	elseif t < C.ChargeAt then
		-- From where you stand: it looks you in the eye.
		local way = smooth((t - C.YouAt) / (C.ChargeAt - C.YouAt))
		return CFrame.lookAt(C.You:Lerp(frozen.Position + Vector3.new(0, 6, 0), 0.22 + way * 0.1), frozen.Position + frozen.LookVector * 14 + Vector3.new(0, giant.Beast.Tall - 10, 0))
	elseif t < C.ImpactAt - 0.35 then
		-- Runs along beside it.
		local way = (t - C.ChargeAt) / (C.ImpactAt - 0.35 - C.ChargeAt)
		local spot = Vector3.new(s * -26, 10, 58):Lerp(Vector3.new(s * -34, 8, 104), way)
		return CFrame.lookAt(spot, at.Position + at.LookVector * 12 + Vector3.new(0, 21, 0))
	elseif t < C.CheerUntil then
		-- From the forest: the wall bursts, and there it is.
		local push = smooth((t - C.ImpactAt) / 2)
		return CFrame.lookAt(Vector3.new(s * 3, 8, 212):Lerp(Vector3.new(s * 4, 6, 218), push), Vector3.new(at.Position.X * 0.6, 17 + push * 14, 160))
	elseif t < C.TurnedAt + 0.5 then
		-- High up: it looks round, and the sea lies open before it.
		local way = smooth((t - C.CheerUntil) / (C.TurnedAt + 0.5 - C.CheerUntil))
		return CFrame.lookAt(Vector3.new(s * 5, 44, 218):Lerp(Vector3.new(s * 2, 50, 206), way), Vector3.new(0, 24 - way * 6, 130 - way * 60))
	elseif t < C.ShoreAt - 0.1 then
		-- From the water's edge: it comes straight for you, and past.
		local spot = Vector3.new(s * 27, 6, -34)
		return CFrame.lookAt(spot, at.Position + at.LookVector * 14 + Vector3.new(0, 22, 0))
	end
	-- After it, out to sea.
	local way = smooth((t - C.ShoreAt + 0.1) / (C.CutsceneUntil - C.ShoreAt))
	local spot = Vector3.new(s * 20, 12, 34):Lerp(Vector3.new(s * 9, 19, 2), way)
	return CFrame.lookAt(spot, at.Position + Vector3.new(0, 24 - way * 8, 0) + at.LookVector * (10 + way * 26))
end

-- The camera is held by hand: it is never quite still.
local function byHand(t: number): CFrame
	return CFrame.Angles(math.noise(t * 0.7, 1) * 0.022, math.noise(t * 0.6, 5) * 0.026, math.noise(t * 0.5, 9) * 0.014)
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
	screen.Parent = gui
	CameraController.SetCutscene(true)
	RunService:BindToRenderStep("BeastCutscene", Enum.RenderPriority.Camera.Value + 1, function()
		local t = workspace:GetServerTimeNow() - began
		if t >= BeastConfig.CutsceneUntil or giant.Began ~= began then
			stop()
			return
		end
		workspace.CurrentCamera.CFrame = getShot(giant, t) * byHand(t)
	end)
	endCutscene = function()
		endCutscene = nil
		RunService:UnbindFromRenderStep("BeastCutscene")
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
		task.delay(0.5, function()
			screen:Destroy()
		end)
	end
end

-- Life --------------------------------------------------------------------------

local function place(giant: Giant, state: State, dt: number?)
	giant.At = state.At
	if giant.Clips then
		BeastClips.Apply(giant.Clips, state.At, state.Stance :: BeastClips.Stance, state.Look or NO_LOOK)
	else
		BeastRig.Apply(giant.Rig :: BeastRig.Rig, state.At, state.Pose :: Pose, dt)
	end
end

-- In the ice. `much` 0: dead still. `jolt` 0 to 1: it throws itself against the ice.
local function placeFrozen(giant: Giant, now: number, much: number, jolt: number)
	local beast = giant.Beast
	-- It doesn't move all the time: it stirs, and is quiet again.
	local stirs = much * smooth(math.noise(now * 0.3, 40) * 1.6 + 0.35 + much * 0.35)
	if giant.Clips then
		local stance: any, look = strainStance(now, math.max(jolt, stirs * 0.25))
		look.Yaw += math.noise(now * 0.6, 9) * 0.5 * stirs
		look.Pitch += math.noise(now * 0.5, 3) * 0.25 * stirs
		place(giant, { At = beast.Frozen, Stance = stance, Look = look, Phase = 0 })
	else
		local pose = strainPose(beast, now, jolt)
		if stirs > 0 then
			pose = alive(pose, now, stirs * 0.8)
			pose.Roll += math.sin(now * 41) * 0.006 * stirs
		end
		place(giant, { At = beast.Frozen, Pose = pose, Phase = 0 })
	end
end

local function freeze(giant: Giant)
	giant.Began = nil
	giant.Model.Parent = workspace
	giant.Much = 0
	placeFrozen(giant, 0, 0, 0)
end

local function refresh()
	local finaleAt, otherAt = zoneFolder:GetAttribute("FinaleAt"), zoneFolder:GetAttribute("OtherFreeAt")
	local champion = zoneFolder:GetAttribute("Champion")
	for _, giant in giants do
		local mine = champion == giant.Beast.Name
		local began: unknown = if champion == nil then nil elseif mine then finaleAt else otherAt
		if began == giant.Began then
			continue
		end
		if type(began) == "number" then
			giant.Began = began
			giant.Last = workspace:GetServerTimeNow() - began
			table.clear(giant.Steps)
			giant.Model.Parent = workspace
			if mine and zoneFolder:GetAttribute("WallStood") == true and giant.Last < 1.5 then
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

local frames = 0
local function step(dt: number)
	frames += 1
	for index, giant in giants do
		local began = giant.Began
		if giant.Model.Parent == nil then
			continue
		elseif not began then
			-- Still in the ice: nothing to do until it stirs. One of the two each frame.
			local late = os.clock() - giant.JoltAt
			local jolt = if late < BeastConfig.JoltSeconds then giant.Wanted * swell(late, 0, BeastConfig.JoltSeconds, 0.3) else 0
			if giant.Much == 0 and giant.Wanted == 0 then
				continue
			end
			local far = (workspace.CurrentCamera.CFrame.Position - giant.At.Position).Magnitude
			if frames % (if isLow() then 4 else 2) == index % 2 and far < BeastConfig.AliveReach then
				giant.Much = if math.abs(giant.Wanted - giant.Much) < 0.01 then giant.Wanted else giant.Much + (giant.Wanted - giant.Much) * 0.04
				placeFrozen(giant, workspace:GetServerTimeNow() % 10000 + index * 37, giant.Much, jolt * 0.8 + math.min(jolt, 0.2))
			end
			continue
		end
		local t = workspace:GetServerTimeNow() - began
		if t > BeastConfig.GoneAt then
			giant.Model.Parent = nil -- out of sight
			continue
		end
		local charges = zoneFolder:GetAttribute("WallStood") == true and zoneFolder:GetAttribute("Champion") == giant.Beast.Name
		local state = getState(giant, t, charges)
		place(giant, state, dt)
		playEffects(giant, t, charges, state)
		giant.Last = t
	end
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
				Charge = newPath(from, Vector3.new(0, 0, 92), BeastConfig.Through),
				ToSea = newPath(BeastConfig.Through, Vector3.new(6, 0, 60), BeastConfig.Shore),
				Straight = newPath(from, Vector3.new(beast.Side * 10, 0, 72), BeastConfig.Shore),
				Began = nil,
				Last = 0,
				Steps = {},
				At = beast.Frozen,
				Much = 0,
				Wanted = 0,
				JoltAt = 0,
			}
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
