--!strict
-- The two giants of Zone 1, a woolly mammoth and a polar bear, frozen as they were about to fight. Each is shut inside its
-- own see-through iceberg (IceShapes.Beasts, ClearIce). It stands dead still, and stirs a little more at every checkpoint of
-- its ice. The first one set free breaks out, looks at the other one and at you, charges, smashes the ice wall to Zone 2 and
-- then runs down to the sea and swims away (BeastController, FinaleService). The other stays in its ice; once thawed it goes
-- for a swim as well.
--
-- Models: ReplicatedStorage.Beasts, saved with the place: one skinned mesh each, called Body, with its bones.
-- Space of a model: it stands at the origin on y = 0 and looks along -Z, in studs. Angles are radians; positive lifts what
-- is in front (BeastRig).

export type Pose = {
	Lift: number, -- studs
	Rear: number, -- turns the body round the hips
	Roll: number,
	Back: number,
	BackTurn: number,
	Neck: number,
	NeckTurn: number,
	Head: number,
	HeadTurn: number,
	HeadRoll: number,
	Jaw: number, -- positive opens it
	Trunk: number, -- positive curls it up
	Tail: number,
	Ears: number,
	Sway: number, -- phase of the waves in trunk and tail
	-- Studs from where the foot stands at rest, and the angle of its sole.
	FrontLeft: Vector3,
	FrontRight: Vector3,
	BackLeft: Vector3,
	BackRight: Vector3,
	FrontLeftSole: number,
	FrontRightSole: number,
	BackLeftSole: number,
	BackRightSole: number,
}
export type Capsule = { From: Vector3, To: Vector3, Radius: number }
-- Knee: which way it bends, 1 to the front, -1 to the back. Bones: upper leg, lower leg, foot.
export type Leg = { Bones: { string }, Knee: number, Toe: string? }
-- A part that swings after the body by its weight. Radians for every stud/s2 the body speeds up: Front (forwards), Up, Side
-- (turns aside), Hang (swings aside). Stiff and Damp: how fast it comes back and how soon it is still. Most: radians.
export type Loose = { Bones: { string }, Front: number, Up: number, Side: number, Hang: number, Stiff: number, Damp: number, Most: number }
export type Skeleton = {
	Turn: number, -- the mesh in the model: turned round Y ...
	Shift: Vector3, -- ... and moved, so it stands on y = 0
	HeadStraight: number, -- turns the head to the front, if the model looks aside
	Spine: { string },
	Neck: { string },
	Head: { string },
	Jaw: { string },
	Trunk: { string },
	Tail: { string },
	EarLeft: { string },
	EarRight: { string },
	Legs: { [string]: Leg },
	Loose: { Loose },
}
-- Length: studs a full round of the legs covers. Duty: the share of it a foot is on the ground. Starts: when each foot sets off.
export type Gait = { Length: number, Duty: number, Step: number, Starts: { [string]: number } }
export type Beast = {
	Name: string,
	Side: number, -- -1 or 1: which side of the zone (X)
	Tall: number, -- studs to its shoulders
	Clips: boolean?, -- moved by ready-made movements (BeastClips); without it by BeastRig, which needs a Skeleton and a Pose
	Skeleton: Skeleton?,
	Feet: { [string]: string }, -- bones
	Body: { Capsule }, -- roughly the animal as it is frozen: the ice leaves room for it
	Frozen: CFrame, -- where it stands in the ice ...
	Pose: Pose?, -- ... and how
	Walk: Gait,
	Run: Gait,
	Rears: number, -- how far it goes up on its hind legs to roar
	Roar: string, -- SoundConfig.Sfx
}

local BeastConfig = {}

BeastConfig.Zone = 1
BeastConfig.SplitX = 0 -- west of this is the mammoth's ice, east of it the bear's

-- Seconds after FinaleAt.
BeastConfig.FreeSeconds = 1 -- the last ice bursts off
BeastConfig.LandedAt = 2 -- it stands on its four feet and looks at the other one
BeastConfig.YouAt = 2.9 -- it looks at you
BeastConfig.ChargeAt = 4.2 -- off to the wall
BeastConfig.ImpactAt = 5.6 -- the wall breaks
BeastConfig.ThroughAt = 6.1
BeastConfig.CheerUntil = 8.2
BeastConfig.TurnedAt = 10.1 -- it has turned round to the sea
BeastConfig.ShoreAt = 13.1 -- it reaches the water
BeastConfig.CutsceneUntil = 18.6
BeastConfig.GoneAt = 42 -- far out at sea
-- The second one: no wall to break. It looks at you, and walks down to the sea.
BeastConfig.OtherShoreAt = 11.5

-- How much an animal stirs in its ice, 0 to 1, by the percentage of that ice which is gone (as in FinaleConfig.Moments).
BeastConfig.Stirs = { { Percent = 75, Much = 1 }, { Percent = 50, Much = 0.5 }, { Percent = 25, Much = 0.2 } }
BeastConfig.JoltSeconds = 1.6 -- it strains against the ice when a checkpoint is reached
BeastConfig.You = Vector3.new(0, 6, 20) -- where it looks when it looks at you

BeastConfig.CutsceneFrom = 0.5
BeastConfig.AliveReach = 190 -- studs from the camera: closer by, an animal in the ice stirs
BeastConfig.CutsceneReach = 260 -- studs from the middle of the zone: players further away keep their own view

-- Where its feet are in the charge: the nose in the wall, and pushed on into the gap.
BeastConfig.Impact = Vector3.new(0, 0, 134)
BeastConfig.Through = Vector3.new(0, 0, 150)
BeastConfig.Shore = Vector3.new(6, 0, -14) -- its front feet are in the water here
BeastConfig.OutToSea = Vector3.new(-30, 0, -520)
BeastConfig.SwimSpeed = 16 -- studs per second
BeastConfig.WaterLevel = -3
BeastConfig.SwimFrom = -46 -- from this Z on it no longer walks on the ground ...
BeastConfig.SwimAt = -92 -- ... and here it swims
BeastConfig.SwimDepth = 0.62 -- share of Tall under water when it swims

function BeastConfig.NewPose(changes: { [string]: number | Vector3 }?): Pose
	local pose: any = {
		Lift = 0,
		Rear = 0,
		Roll = 0,
		Back = 0,
		BackTurn = 0,
		Neck = 0,
		NeckTurn = 0,
		Head = 0,
		HeadTurn = 0,
		HeadRoll = 0,
		Jaw = 0,
		Trunk = 0,
		Tail = 0,
		Ears = 0,
		Sway = 0,
		FrontLeft = Vector3.zero,
		FrontRight = Vector3.zero,
		BackLeft = Vector3.zero,
		BackRight = Vector3.zero,
		FrontLeftSole = 0,
		FrontRightSole = 0,
		BackLeftSole = 0,
		BackRightSole = 0,
	}
	for key, value in changes or {} :: any do
		pose[key] = value
	end
	return pose
end

-- At a spot on the ground, looking towards another.
local function facing(x: number, z: number, toX: number, toZ: number): CFrame
	return CFrame.lookAt(Vector3.new(x, 0, z), Vector3.new(toX, 0, toZ))
end

BeastConfig.Beasts = {
	{
		Name = "Mammoth",
		Side = -1,
		Tall = 38,
		Feet = { FrontLeft = "Bip01_L_Hand", FrontRight = "Bip01_R_Hand", BackLeft = "Bip01_L_Foot", BackRight = "Bip01_R_Foot" },
		Skeleton = {
			Turn = -math.pi / 2,
			Shift = Vector3.new(0, 21.6, 0),
			HeadStraight = 0,
			Spine = { "Bip01_Spine1", "Bip01_Spine2" },
			Neck = { "Bip01_Neck" },
			Head = { "Bip01_Head" },
			Jaw = { "BN_Mouth_01" },
			Trunk = { "BN_Nose_01", "BN_Nose_02", "BN_Nose_03", "BN_Nose_04", "BN_Nose_05", "BN_Nose_06", "BN_Nose_07" },
			Tail = { "BN_Tail_01", "BN_Tail_02", "BN_Tail_03", "BN_Tail_04" },
			EarLeft = { "BN_Ear_L_01" },
			EarRight = { "BN_Ear_R_01" },
			Legs = {
				FrontLeft = { Bones = { "Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand" }, Knee = 1 },
				FrontRight = { Bones = { "Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand" }, Knee = 1 },
				BackLeft = { Bones = { "Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot" }, Knee = 1 },
				BackRight = { Bones = { "Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Foot" }, Knee = 1 },
			},
			Loose = {
				{ Bones = { "BN_Nose_01", "BN_Nose_02", "BN_Nose_03", "BN_Nose_04", "BN_Nose_05", "BN_Nose_06", "BN_Nose_07" }, Front = 0.007, Up = -0.004, Side = 0, Hang = 0.008, Stiff = 42, Damp = 4.5, Most = 1.3 },
				{ Bones = { "BN_Tail_01", "BN_Tail_02", "BN_Tail_03", "BN_Tail_04" }, Front = 0.006, Up = 0.006, Side = 0, Hang = 0.008, Stiff = 50, Damp = 4, Most = 1.1 },
				{ Bones = { "Bip01_Neck", "Bip01_Head" }, Front = 0, Up = -0.0012, Side = 0.0012, Hang = 0.0006, Stiff = 90, Damp = 11, Most = 0.16 },
				{ Bones = { "BN_Ear_L_01" }, Front = 0, Up = 0, Side = 0.004, Hang = 0.006, Stiff = 130, Damp = 8, Most = 0.45 },
				{ Bones = { "BN_Ear_R_01" }, Front = 0, Up = 0, Side = 0.004, Hang = 0.006, Stiff = 130, Damp = 8, Most = 0.45 },
				{ Bones = { "BN_Fur_01" }, Front = 0.003, Up = 0.0025, Side = 0, Hang = 0.003, Stiff = 110, Damp = 6, Most = 0.3 },
				{ Bones = { "BN_Fur_02" }, Front = 0.003, Up = 0.0025, Side = 0, Hang = 0.003, Stiff = 95, Damp = 6, Most = 0.3 },
				{ Bones = { "BN_Fur_03" }, Front = 0.003, Up = 0.0025, Side = 0, Hang = 0.003, Stiff = 100, Damp = 6, Most = 0.3 },
			},
		},
		Body = {
			{ From = Vector3.new(0, 28, 20), To = Vector3.new(0, 30, -2), Radius = 11 },
			{ From = Vector3.new(0, 35, 0), To = Vector3.new(0, 36, -9), Radius = 9 },
			{ From = Vector3.new(0, 36, -10), To = Vector3.new(0, 34, -20), Radius = 7 },
			{ From = Vector3.new(0, 36, -20), To = Vector3.new(1, 30, -33), Radius = 3.5 },
			{ From = Vector3.new(1, 30, -33), To = Vector3.new(2, 42, -38), Radius = 3.5 },
			{ From = Vector3.new(2, 42, -38), To = Vector3.new(2, 47, -35), Radius = 3 },
			{ From = Vector3.new(0, 27, -20), To = Vector3.new(0, 25, -34), Radius = 7 },
			{ From = Vector3.new(0, 20, 15), To = Vector3.new(0, 18, 0), Radius = 8 },
			{ From = Vector3.new(-6, 28, -4), To = Vector3.new(-5, 24, -15), Radius = 5 },
			{ From = Vector3.new(-5, 24, -15), To = Vector3.new(-5, 13, -11), Radius = 4.5 },
			{ From = Vector3.new(6, 28, -4), To = Vector3.new(5, 3, -3), Radius = 5 },
			{ From = Vector3.new(-5, 25, 21), To = Vector3.new(-5, 3, 20), Radius = 5.5 },
			{ From = Vector3.new(5, 25, 21), To = Vector3.new(5, 3, 25), Radius = 5.5 },
			{ From = Vector3.new(0, 28, 26), To = Vector3.new(-2, 10, 33), Radius = 2 },
		},
		Frozen = facing(-54, 86, 20, 76),
		Pose = BeastConfig.NewPose({ Rear = 0.1, Neck = 0.12, Head = 0.1, Trunk = 3.1, Jaw = 0.35, Ears = 0.5, FrontLeft = Vector3.new(0, 11, -8), FrontLeftSole = -0.7, BackRight = Vector3.new(0, 0, 5) }),
		Walk = { Length = 27, Duty = 0.64, Step = 4, Starts = { BackLeft = 0, FrontLeft = 0.25, BackRight = 0.5, FrontRight = 0.75 } },
		-- Like an elephant it never gallops: a long, fast, rolling walk.
		Run = { Length = 56, Duty = 0.46, Step = 5.5, Starts = { BackLeft = 0, FrontLeft = 0.22, BackRight = 0.5, FrontRight = 0.72 } },
		Rears = 0.3,
		Roar = "MammothRoar",
	},
	{
		Name = "Bear",
		Side = 1,
		Tall = 34,
		Clips = true,
		Feet = { FrontLeft = "RigLFLegAnkle", FrontRight = "RigRFLegAnkle", BackLeft = "RigLBLegAnkle", BackRight = "RigRBLegAnkle" },
		-- As it stands in BeastController's FROZEN_BLOW.
		Body = {
			{ From = Vector3.new(3.3, 24.5, -2), To = Vector3.new(3.9, 39.5, -11), Radius = 10.5 },
			{ From = Vector3.new(3.9, 39.5, -11), To = Vector3.new(3.4, 47, -19), Radius = 9 },
			{ From = Vector3.new(3, 50, -21), To = Vector3.new(1.5, 51.5, -36), Radius = 6 },
			{ From = Vector3.new(-6, 45, -18), To = Vector3.new(-10.5, 35, -15), Radius = 5 },
			{ From = Vector3.new(-10.5, 35, -15), To = Vector3.new(-10.5, 39.5, -29), Radius = 4.5 },
			{ From = Vector3.new(12, 43, -20), To = Vector3.new(15.7, 35, -13), Radius = 5 },
			{ From = Vector3.new(15.7, 35, -13), To = Vector3.new(16, 35.5, -28), Radius = 4.5 },
			{ From = Vector3.new(-1.8, 24, -4), To = Vector3.new(-9.4, 14.5, -10), Radius = 6.5 },
			{ From = Vector3.new(-9.4, 14.5, -10), To = Vector3.new(-8, 3, -7), Radius = 5 },
			{ From = Vector3.new(8.2, 23, -5), To = Vector3.new(14.6, 12, -9), Radius = 6.5 },
			{ From = Vector3.new(14.6, 12, -9), To = Vector3.new(16.2, 3, -4), Radius = 5 },
		},
		Frozen = facing(60, 86, -20, 76),
		-- Starts: when each foot comes down in the clip.
		Walk = { Length = 39.8, Duty = 0.6, Step = 0, Starts = { BackLeft = 0.52, FrontLeft = 0.73, BackRight = 0, FrontRight = 0.24 } },
		Run = { Length = 78, Duty = 0.4, Step = 0, Starts = { BackLeft = 0.88, FrontLeft = 0.12, BackRight = 0, FrontRight = 0.31 } },
		Rears = 0,
		Roar = "BearRoar",
	},
} :: { Beast }

function BeastConfig.Find(name: unknown): Beast?
	for _, beast in BeastConfig.Beasts do
		if beast.Name == name then
			return beast
		end
	end
	return nil
end

-- The capsules of the frozen animal in the world.
function BeastConfig.PlaceBody(beast: Beast): { Capsule }
	local placed = {}
	for _, capsule in beast.Body do
		table.insert(placed, { From = beast.Frozen * capsule.From, To = beast.Frozen * capsule.To, Radius = capsule.Radius })
	end
	return placed
end

-- Studs from a spot to the animal in the ice: negative inside it. `body` as PlaceBody gives it.
function BeastConfig.GetDistance(body: { Capsule }, at: Vector3): number
	local nearest = math.huge
	for _, capsule in body do
		local along = capsule.To - capsule.From
		local way = math.clamp((at - capsule.From):Dot(along) / along:Dot(along), 0, 1)
		nearest = math.min(nearest, (at - capsule.From - along * way).Magnitude - capsule.Radius)
	end
	return nearest
end

return BeastConfig
