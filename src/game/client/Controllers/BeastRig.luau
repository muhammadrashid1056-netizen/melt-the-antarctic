--!strict
-- BeastRig: moves the skeleton of a giant of Zone 1 (BeastConfig). A model is one skinned mesh; a pose says where its feet
-- are and how its back, neck, trunk and so on are bent. The legs are worked out from the feet (two joints and a sole), so
-- feet stay planted however the body moves. What hangs loose (trunk, tail, ears, fur, fat, and a little the neck) swings
-- after the body by its own weight. Only sets Bone.Transform, on this client.
--
-- Space: the animal stands at the origin on y = 0 and looks along -Z. Angles are radians; positive lifts what is in front.

local BeastConfig = require(game:GetService("ReplicatedStorage").Shared.Config.BeastConfig)

local BeastRig = {}

export type Pose = BeastConfig.Pose

type Joint = {
	Bone: Bone,
	Parent: Joint?,
	Local: CFrame, -- in its parent, at rest
	Rest: CFrame, -- in the body, at rest
	Now: CFrame, -- in the body
}
-- A part that swings: how far it is from its pose now (pitch, yaw, roll), and how fast that changes.
type Loose = { Root: Joint, Names: { string }, Spec: BeastConfig.Loose, Angle: Vector3, Speed: Vector3, Spot: Vector3?, Going: Vector3 }
type Leg = { Toe: Joint?, Upper: Joint, Lower: Joint, Foot: Joint, Home: Vector3, Knee: number, Key: string }
export type Rig = {
	Beast: BeastConfig.Beast,
	Part: MeshPart,
	Offset: CFrame, -- the mesh in the body
	Joints: { Joint }, -- parents first; only those that move
	ByName: { [string]: Joint },
	Legs: { Leg },
	LegOf: { [Joint]: { Leg: Leg, Place: number } },
	Hips: Vector3,
	Loose: { Loose },
}

local function angleOf(y: number, z: number): number
	return math.atan2(z, y)
end

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

function BeastRig.new(part: MeshPart, beast: BeastConfig.Beast): Rig
	local skeleton = beast.Skeleton :: BeastConfig.Skeleton
	-- Which bones move, with everything they hang on.
	local wanted: { [string]: boolean } = {}
	for _, names in { skeleton.Spine, skeleton.Neck, skeleton.Head, skeleton.Jaw, skeleton.Trunk, skeleton.Tail, skeleton.EarLeft, skeleton.EarRight } do
		for _, name in names do
			wanted[name] = true
		end
	end
	for _, spec in skeleton.Loose do
		for _, name in spec.Bones do
			wanted[name] = true
		end
	end
	for _, leg in skeleton.Legs do
		for _, name in leg.Bones do
			wanted[name] = true
		end
		if leg.Toe then
			wanted[leg.Toe] = true
		end
	end
	local offset = CFrame.Angles(0, skeleton.Turn, 0) + skeleton.Shift
	local joints: { Joint } = {}
	local byName: { [string]: Joint } = {}
	local function walk(at: Instance, parent: Joint?, rest: CFrame)
		for _, bone in at:GetChildren() do
			if bone:IsA("Bone") then
				local used = wanted[bone.Name] == true
				if not used then
					for _, other in bone:GetDescendants() do
						used = used or wanted[other.Name] == true
					end
				end
				if used then
					local joint: Joint = { Bone = bone, Parent = parent, Local = bone.CFrame, Rest = rest * bone.CFrame, Now = rest * bone.CFrame }
					table.insert(joints, joint)
					byName[bone.Name] = joint
					walk(bone, joint, joint.Rest)
				end
			end
		end
	end
	walk(part, nil, offset)

	local legs: { Leg } = {}
	local legOf = {}
	for key, spec in skeleton.Legs do
		local upper, lower, foot = byName[spec.Bones[1]], byName[spec.Bones[2]], byName[spec.Bones[3]]
		local leg: Leg = { Toe = if spec.Toe then byName[spec.Toe] else nil, Upper = upper, Lower = lower, Foot = foot, Home = foot.Rest.Position, Knee = spec.Knee, Key = key }
		table.insert(legs, leg)
		legOf[upper], legOf[lower], legOf[foot] = { Leg = leg, Place = 1 }, { Leg = leg, Place = 2 }, { Leg = leg, Place = 3 }
	end
	-- At rest both feet of a pair stand side by side, whatever the model came with.
	local function pair(a: string, b: string)
		local sum, found = Vector3.zero, {}
		for _, leg in legs do
			if leg.Key == a or leg.Key == b then
				sum += leg.Home
				table.insert(found, leg)
			end
		end
		for _, leg in found do
			leg.Home = Vector3.new(leg.Home.X, sum.Y / 2, sum.Z / 2)
		end
	end
	pair("FrontLeft", "FrontRight")
	pair("BackLeft", "BackRight")
	local hips = Vector3.zero
	for _, leg in legs do
		if leg.Key == "BackLeft" or leg.Key == "BackRight" then
			hips += leg.Upper.Rest.Position / 2
		end
	end
	local loose: { Loose } = {}
	for _, spec in skeleton.Loose do
		local root = byName[spec.Bones[1]]
		if root then
			table.insert(loose, { Root = root, Names = spec.Bones, Spec = spec, Angle = Vector3.zero, Speed = Vector3.zero, Spot = nil, Going = Vector3.zero })
		end
	end
	return { Beast = beast, Part = part, Offset = offset, Joints = joints, ByName = byName, Legs = legs, LegOf = legOf, Hips = hips, Loose = loose }
end

-- Where the body is, for an animal that stands at the origin.
local function getBody(rig: Rig, pose: Pose): CFrame
	local hips = CFrame.new(rig.Hips)
	return CFrame.new(0, pose.Lift, 0) * hips * CFrame.Angles(pose.Rear, 0, pose.Roll) * hips:Inverse()
end

-- The three angles of a leg (hip, knee, sole) and how far it stands out sideways.
local function bendLeg(leg: Leg, body: CFrame, carried: CFrame, pose: any): (number, number, number, number)
	local step: Vector3 = pose[leg.Key]
	local foot = carried:PointToObjectSpace(body:PointToObjectSpace(leg.Home + step))
	local hip, knee, ankle = leg.Upper.Rest.Position, leg.Lower.Rest.Position, leg.Foot.Rest.Position
	local way, rest = foot - hip, ankle - hip
	local aside = math.clamp(wrap(math.atan2(way.X, -way.Y) - math.atan2(rest.X, -rest.Y)), -0.5, 0.5)
	way = CFrame.Angles(0, 0, -aside):VectorToWorldSpace(way)
	local thigh, shin = knee - hip, ankle - knee
	local long1, long2 = math.sqrt(thigh.Y ^ 2 + thigh.Z ^ 2), math.sqrt(shin.Y ^ 2 + shin.Z ^ 2)
	local far = math.clamp(math.sqrt(way.Y ^ 2 + way.Z ^ 2), math.abs(long1 - long2) + 0.5, (long1 + long2) * 0.998)
	local open = math.acos(math.clamp((long1 ^ 2 + far ^ 2 - long2 ^ 2) / (2 * long1 * far), -1, 1))
	local toFoot = angleOf(way.Y, way.Z)
	local toKnee = toFoot + leg.Knee * open
	local kneeY, kneeZ = math.cos(toKnee) * long1, math.sin(toKnee) * long1
	local footY, footZ = math.cos(toFoot) * far, math.sin(toFoot) * far
	local first = wrap(toKnee - angleOf(thigh.Y, thigh.Z))
	local both = wrap(angleOf(footY - kneeY, footZ - kneeZ) - angleOf(shin.Y, shin.Z))
	local tilt = math.asin(math.clamp((body * carried).LookVector.Y, -1, 1))
	return first, both - first, pose[leg.Key .. "Sole"] - tilt - both, aside
end

-- Moves what hangs loose on by `dt` seconds: it stays behind when the body speeds up, and swings on when it stops.
local function swing(rig: Rig, dt: number)
	local whole = rig.Part.CFrame * rig.Offset:Inverse()
	for _, loose in rig.Loose do
		local spec = loose.Spec
		local spot = (whole * loose.Root.Now).Position
		local before = loose.Spot
		loose.Spot = spot
		if not before or dt > 0.15 or (spot - before).Magnitude > 12 then
			loose.Going, loose.Angle, loose.Speed = Vector3.zero, Vector3.zero, Vector3.zero -- it was put somewhere else
			continue
		end
		local going = (spot - before) / dt
		local push = whole:VectorToObjectSpace(going - loose.Going) / dt
		loose.Going = going
		push = push.Unit * math.min(push.Magnitude, 260)
		if push ~= push then
			push = Vector3.zero
		end
		local wanted = Vector3.new(push.Z * spec.Front + push.Y * spec.Up, push.X * spec.Side, -push.X * spec.Hang)
		local step = dt / 3
		for _ = 1, 3 do
			loose.Speed += ((wanted - loose.Angle) * spec.Stiff - loose.Speed * spec.Damp) * step
			loose.Angle += loose.Speed * step
		end
		if loose.Angle.Magnitude > spec.Most then
			loose.Angle = loose.Angle.Unit * spec.Most
		end
	end
end

-- Puts the animal at a spot on the ground in a pose. With `dt`, the seconds since the last time, loose parts swing.
function BeastRig.Apply(rig: Rig, at: CFrame, pose: Pose, dt: number?)
	local skeleton = rig.Beast.Skeleton :: BeastConfig.Skeleton
	local turns: { [Joint]: CFrame } = {}
	local function bend(names: { string }, pitch: number, yaw: number, roll: number)
		for _, name in names do
			local joint = rig.ByName[name]
			if joint then
				turns[joint] = CFrame.fromEulerAnglesYXZ(pitch / #names, yaw / #names, roll / #names)
			end
		end
	end
	bend(skeleton.Spine, pose.Back, pose.BackTurn, 0)
	bend(skeleton.Neck, pose.Neck, pose.NeckTurn, 0)
	bend(skeleton.Head, pose.Head, pose.HeadTurn + skeleton.HeadStraight, pose.HeadRoll)
	bend(skeleton.Jaw, -pose.Jaw, 0, 0)
	bend(skeleton.EarLeft, 0, pose.Ears, 0)
	bend(skeleton.EarRight, 0, -pose.Ears, 0)
	for place, name in skeleton.Trunk do
		-- A wave runs down the trunk.
		turns[rig.ByName[name]] = CFrame.fromEulerAnglesYXZ(pose.Trunk / #skeleton.Trunk * (0.6 + place * 0.1) + pose.TrunkTip * (place / #skeleton.Trunk) ^ 2 * 0.4, math.sin(pose.Sway - place * 0.6) * 0.06 + pose.TrunkTurn / #skeleton.Trunk * (0.5 + place * 0.125), 0)
	end
	for place, name in skeleton.Tail do
		turns[rig.ByName[name]] = CFrame.fromEulerAnglesYXZ(-pose.Tail / #skeleton.Tail, math.sin(pose.Sway * 1.3 - place * 0.7) * 0.12, 0)
	end

	for _, loose in rig.Loose do
		-- The further down, the more it swings.
		local count = #loose.Names
		for place, name in loose.Names do
			local joint = rig.ByName[name]
			if joint then
				local angle = loose.Angle * (2 * place / (count * (count + 1)))
				turns[joint] = CFrame.fromEulerAnglesYXZ(angle.X, angle.Y, angle.Z) * (turns[joint] or CFrame.identity)
			end
		end
	end
	for _, leg in rig.Legs do
		if leg.Toe then
			-- Flat on the ground while the heel comes up, hanging while the foot is in the air.
			local sole = (pose :: any)[leg.Key .. "Sole"]
			local high = math.clamp((pose :: any)[leg.Key].Y / 5, 0, 1)
			turns[leg.Toe] = CFrame.Angles(math.clamp(-sole, -0.4, 0.8) * (1 - high) - 0.45 * high, 0, 0)
		end
	end

	local body = getBody(rig, pose)
	local legs: { [Leg]: { number } } = {}
	for _, joint in rig.Joints do
		local parent = joint.Parent
		local start = (if parent then parent.Now else rig.Offset) * joint.Local
		local turn = turns[joint]
		local part = rig.LegOf[joint]
		if part then
			local leg = part.Leg
			if part.Place == 1 then
				local carried = if parent then parent.Now * parent.Rest:Inverse() else CFrame.identity
				local first, second, sole, aside = bendLeg(leg, body, carried, pose)
				legs[leg] = { first, second, sole }
				turn = CFrame.Angles(0, 0, aside) * CFrame.Angles(first, 0, 0)
			else
				turn = CFrame.Angles(legs[leg][part.Place], 0, 0)
			end
		end
		if turn then
			local rest = joint.Rest.Rotation
			local transform = rest:Inverse() * turn * rest
			joint.Bone.Transform = transform
			joint.Now = start * transform
		else
			joint.Now = start
		end
	end
	rig.Part.CFrame = at * body * rig.Offset
	if dt and dt > 0 then
		swing(rig, dt)
	end
end

-- Where a bone is in the world, after Apply.
function BeastRig.GetBone(rig: Rig, name: string): Vector3
	local joint = rig.ByName[name]
	return (rig.Part.CFrame * rig.Offset:Inverse() * joint.Now).Position
end

return BeastRig
