--!strict
-- OrbHand: how the arms handle the Star Heart in first person: throws, steering, letting go, the blast, and tricks while it
-- waits in the palm. The moves are in Config/OrbMoves; each time another variant is picked. A helper module of
-- ViewmodelController, which adds the springs, the walk and the breathing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local OrbMoves = require(ReplicatedStorage.Shared.Config.OrbMoves)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)

local OrbHand = {}

local ORB = ViewConfig.Orb
local UP = Vector3.new(0, 1, 0.08)
type Clip = OrbMoves.Clip
type Key = OrbMoves.Key

-- The hand: its fingers point along -Z and its palm along -X.
local function frame(place: Vector3, fingers: Vector3, palm: Vector3): CFrame
	local back = -fingers.Unit
	local side = -(palm - back * palm:Dot(back)).Unit
	return CFrame.fromMatrix(place, side, back:Cross(side), back)
end

OrbHand.Frame = frame

local REST = frame(OrbMoves.Rest, OrbMoves.RestFingers, OrbMoves.RestPalm)
local AWAY = frame(OrbMoves.LeftAway, Vector3.new(0.2, 0.3, -1), Vector3.yAxis)

type Mode = "Throw" | "Trick" | "LetGo" | "Shock"
local mode: Mode? = nil
local clip: Clip? = nil
local started = 0 -- os.clock
local from = REST -- where the hand was when the clip began
local pose = REST
local left = AWAY
local lastPick: { [string]: number } = {}
local steer: OrbMoves.Steer = OrbMoves.Steers[1]
local wasOut = false
local nextTrick = 0
local lean = Vector2.zero -- how hard it is turned now, about -1 to 1
local lastAim: Vector3? = nil

local function pick<T>(name: string, list: { T }): T
	local index = math.random(1, #list)
	if index == lastPick[name] then
		index = index % #list + 1
	end
	lastPick[name] = index
	return list[index]
end

local function begin(new: Mode, moves: Clip)
	mode, clip, started, from = new, moves, os.clock(), pose
end

function OrbHand.Reset()
	mode, clip = nil, nil
	wasOut = false
	lastAim = nil
	lean = Vector2.zero
	pose, left = REST, AWAY
	nextTrick = os.clock() + math.random() * 3 + 2
end

-- Starts a throw. Returns the seconds until the orb leaves the hand.
function OrbHand.Flick(): number
	local throw = pick("Throw", OrbMoves.Throws)
	begin("Throw", throw)
	return throw.Release or 0.2
end

function OrbHand.LetGo()
	if mode ~= "LetGo" then
		begin("LetGo", pick("LetGo", OrbMoves.LetGos))
	end
end

function OrbHand.Burst()
	begin("Shock", pick("Shock", OrbMoves.Shocks))
end

function OrbHand.IsThrowing(): boolean
	return mode == "Throw"
end

local function steered(style: OrbMoves.Steer, yaw: number, pitch: number, shake: Vector3): CFrame
	local place = style.P + Vector3.new(lean.X * style.Lean.X - yaw * 0.7, lean.Y * style.Lean.Y + pitch * 0.7, math.abs(lean.X) * 0.25) + shake
	local turn = CFrame.Angles(0, yaw * 0.7 - lean.X * 0.55, 0) * CFrame.Angles(pitch * 0.6 + lean.Y * 0.5, 0, 0) * CFrame.Angles(0, 0, -lean.X * style.Roll)
	return CFrame.new(place) * turn * frame(Vector3.zero, style.F, style.Palm)
end

local function get(value: number?, other: number): number
	return if value then value else other
end

export type State = {
	Out: Vector3?, -- where the orb is, seen from the camera, while it is steered
	Aim: Vector3, -- where you aim, in the world, as a direction
	Look: CFrame, -- the camera
	Charge: number,
	Charging: boolean, -- it is being charged in the hand
	Ready: number, -- 0 to 1, how far the next orb has formed
	Idle: boolean, -- it may do a trick
}

-- Everything in camera space: the right hand, the left hand, whether that shows, and the orb in the hand.
function OrbHand.Step(dt: number, state: State): (CFrame, CFrame, boolean, Vector3)
	local now = os.clock()
	local out = state.Out

	-- Turning: how fast the aim moves over the picture.
	local wanted = Vector2.zero
	local aim = state.Look:VectorToObjectSpace(state.Aim)
	if lastAim then
		local before = state.Look:VectorToObjectSpace(lastAim)
		wanted = Vector2.new(aim.X - before.X, aim.Y - before.Y) / math.max(dt, 1 / 240) / ORB.FullTurn
	end
	lastAim = state.Aim
	lean = lean:Lerp(Vector2.new(math.clamp(wanted.X, -1, 1), math.clamp(wanted.Y, -1, 1)), 1 - math.exp(-9 * dt))

	if out and not wasOut then
		steer = pick("Steer", OrbMoves.Steers)
	end
	wasOut = out ~= nil

	local lift, give, round = 0, 0, 0
	local leftGoal: Vector3? = nil
	local moves = clip
	if moves and mode == "Trick" and (not state.Idle or state.Charging) then
		mode, clip, moves = nil, nil, nil
	end
	if moves then
		local gone = now - started
		local keys = moves.Keys
		local last = keys[#keys]
		if gone >= last.T + (if mode == "LetGo" then 0.7 else 0) then
			mode, clip = nil, nil
			nextTrick = now + math.random() * (OrbMoves.TrickEvery.Max - OrbMoves.TrickEvery.Min) + OrbMoves.TrickEvery.Min
		else
			local before: Key? = nil
			local after = last
			for _, key in keys do
				if gone < key.T then
					after = key
					break
				end
				before = key
			end
			local t0 = if before then before.T else 0
			local way = math.clamp((gone - t0) / math.max(after.T - t0, 0.01), 0, 1)
			way = if after.Snap then way ^ 1.7 else way * way * (3 - 2 * way)
			local a = if before then frame(before.P, before.F, before.Palm) else from
			pose = a:Lerp(frame(after.P, after.F, after.Palm), way)
			local function mix(name: string): number
				local start = if before then get((before :: any)[name], 0) else 0
				return start + (get((after :: any)[name], 0) - start) * way
			end
			lift, give, round = mix("Lift"), mix("Give"), mix("Round")
			leftGoal = after.L or (if before and way < 0.3 then before.L else nil)
		end
	end
	if not clip then
		local goal: CFrame
		local speed = 9
		if out then
			local shake = Vector3.new(math.noise(now * 15, 2.2), math.noise(now * 14, 6.1), 0) * (0.02 + 0.06 * state.Charge)
			local yaw, pitch = math.atan2(-out.X, math.max(-out.Z, 4)), math.atan2(out.Y, math.max(-out.Z, 4))
			goal = steered(steer, yaw, pitch, shake)
			speed = 14
		elseif state.Charging then
			-- Drawn in front of you; it trembles more and more.
			local shake = Vector3.new(math.noise(now * 16, 3.2), math.noise(now * 15, 7.1), 0) * 0.09 * state.Charge
			goal = frame(OrbMoves.ChargeRight + shake + Vector3.new(0, 0.12 * state.Charge, 0), OrbMoves.RestFingers, OrbMoves.RestPalm)
			speed = 8
		else
			-- While the next orb forms, the hand stirs it together.
			local stir = 1 - state.Ready
			local turn = now * 7
			goal = REST + Vector3.new(math.cos(turn), 0.5 * math.sin(turn), 0.6 * math.sin(turn)) * 0.16 * stir
			goal *= CFrame.Angles(0.25 * stir * math.sin(turn), 0.25 * stir * math.cos(turn), 0)
			if state.Idle and state.Charge <= 0 and now >= nextTrick then
				begin("Trick", pick("Trick", OrbMoves.Tricks))
			end
		end
		pose = pose:Lerp(goal, 1 - math.exp(-speed * dt))
	end

	local leftShown = false
	local leftWanted, leftSpeed = AWAY, 7
	if leftGoal then
		leftWanted, leftSpeed = frame(leftGoal, if mode == "Shock" then Vector3.new(0.75, 0.75, -0.15) else Vector3.new(0.25, 0.18, -1), if mode == "Shock" then Vector3.new(0, 0.2, -1) else UP), if mode == "Shock" then 26 else 12
	elseif state.Charging and not out and not clip then
		-- The left hand circles beside it and winds the goo up, faster and closer.
		local turn = now * (4 + 5 * state.Charge)
		local ring = 0.24 - 0.12 * state.Charge
		local shake = Vector3.new(math.noise(now * 16, 13.2), math.noise(now * 15, 17.1), 0) * 0.1 * state.Charge
		leftWanted = frame(OrbMoves.ChargeLeft + Vector3.new(0.15 * state.Charge, math.sin(turn) * ring, math.cos(turn) * ring) + shake, Vector3.new(0.25, 0.75, -0.75), Vector3.new(1, -0.1, 0.1))
		leftSpeed = 10
	elseif out and state.Charge > 0.55 then
		local shake = Vector3.new(math.noise(now * 15, 12.2), math.noise(now * 14, 16.1), 0) * 0.09 * state.Charge
		leftWanted, leftSpeed = steered(OrbMoves.LeftSteer, 0, 0, shake), 10
	end
	left = left:Lerp(leftWanted, 1 - math.exp(-leftSpeed * dt))
	leftShown = (left.Position - AWAY.Position).Magnitude > 0.15

	-- The orb: over the hand, however that is turned; while it is thrown it sits in the palm.
	local palm = if mode == "Throw" then -pose.RightVector * ORB.Float + pose.LookVector * 0.12 else UP * ORB.Float
	if round > 0 and round < 1 then
		palm = CFrame.fromAxisAngle(pose.LookVector, round * math.pi * 2):VectorToWorldSpace(palm)
	end
	local place = pose.Position + palm + Vector3.new(0, lift + ORB.Bob * math.sin(now * 1.9), 0)
	if give > 0 then
		place = place:Lerp(left.Position + UP * ORB.Float, give) + Vector3.new(0, 0.75 * math.sin(give * math.pi), 0)
	end
	return pose, left, leftShown, place
end

return OrbHand
