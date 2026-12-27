--!strict
-- ToolThrow: the way a thrown weapon flies (ToolConfig.Throw): an arc through the spot you aim at, on through any ice, until the
-- ground or a wall stops it. Coming back it follows a curve that ends in the hand. The server breaks ice along this way and the
-- clients draw it, so both use the same sums.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)

local ToolThrow = {}

export type Path = { From: Vector3, Velocity: Vector3, Gravity: number, Seconds: number } -- Seconds: until it sticks

local STEP = 0.05 -- seconds between two looks ahead
local MAX_SECONDS = 2.6
local LEAST = 6 -- studs: aiming at your own feet still throws it this far
local STOP_BEFORE = 1.4 -- studs before the ground or a wall: its middle is there when the blade sticks
local FEET = 4.5 -- studs from the eye down to the feet

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.IgnoreWater = true

function ToolThrow.GetReach(throw: ToolConfig.Throw, form: number): number
	return throw.Reach + throw.ReachPerForm * (form - 1)
end

function ToolThrow.GetPlace(path: Path, seconds: number): Vector3
	return path.From + path.Velocity * seconds - Vector3.new(0, path.Gravity / 2 * seconds * seconds, 0)
end

function ToolThrow.GetVelocity(path: Path, seconds: number): Vector3
	return path.Velocity - Vector3.new(0, path.Gravity * seconds, 0)
end

-- When it stops: at the ground or a wall, or under the ground where there is no edge between ice and ground to see.
local function getSeconds(path: Path, floor: number): number
	params.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local before, seconds, inIce = path.From, 0, false
	while seconds < MAX_SECONDS do
		local place = ToolThrow.GetPlace(path, seconds + STEP)
		local way = place - before
		local from, left = before, way.Magnitude
		local entered = -1
		-- A few surfaces may lie in one step.
		for _ = 1, 4 do
			local hit = workspace:Raycast(from, way.Unit * left, params)
			if not hit then
				break
			end
			local gone = (hit.Position - before).Magnitude
			if not MeltConfig.IsIceHit(hit) then
				local speed = way.Magnitude / STEP
				return math.max(seconds + (gone - STOP_BEFORE) / speed, 0.05)
			end
			entered = gone
			from = hit.Position + way.Unit * 0.1
			left = way.Magnitude - gone - 0.1
			if left <= 0 then
				break
			end
		end
		local exit = workspace:Raycast(place, -way, params)
		local left_ = if exit then (exit.Position - before).Magnitude else -1
		if entered >= 0 or left_ >= 0 then
			inIce = entered > left_
		end
		if inIce and place.Y <= floor then
			return seconds + STEP
		end
		before = place
		seconds += STEP
	end
	return MAX_SECONDS
end

function ToolThrow.GetPath(eye: Vector3, target: Vector3, throw: ToolConfig.Throw, form: number): Path
	local way = target - eye
	if way.Magnitude < 0.1 then
		way = Vector3.zAxis
	end
	way = way.Unit * math.clamp(way.Magnitude, LEAST, ToolThrow.GetReach(throw, form))
	local seconds = way.Magnitude / throw.Speed
	local path: Path = {
		From = eye,
		-- Thrown a little upwards, so that it comes down on the spot.
		Velocity = way / seconds + Vector3.new(0, throw.Gravity * seconds / 2, 0),
		Gravity = throw.Gravity,
		Seconds = 0,
	}
	path.Seconds = getSeconds(path, math.min(target.Y - 0.5, eye.Y - FEET))
	return path
end

-- The way back: a curve from where it is to the hand, wherever that is by then. It always ends exactly in the hand, coming
-- from in front of it, so it can't fly past.
export type Back = { From: Vector3, Away: Vector3, Slow: number, Seconds: number } -- Away: where it is pulled first. Slow: its share of the speed at the start

local LONGEST_FRONT = 11 -- studs before the hand where it straightens out

-- `flying`: its velocity if it was still in the air.
function ToolThrow.GetBack(throw: ToolConfig.Throw, place: Vector3, hand: Vector3, flying: Vector3?): Back
	local far = (hand - place).Magnitude
	return {
		From = place,
		Away = if flying then flying * 0.14 + Vector3.new(0, 3, 0) else Vector3.new(0, 4 + math.min(far * 0.1, 6), 0),
		Slow = if flying then 0.6 else 0.15,
		Seconds = 0.28 + far / throw.BackSpeed,
	}
end

-- Where it is after some seconds. `front`: the side of the hand it comes in from, a unit vector (nil: the side it is on).
function ToolThrow.GetBackPlace(back: Back, hand: Vector3, seconds: number, front: Vector3?): Vector3
	local way = back.From - hand
	local side = front or (if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis)
	local share = math.clamp(seconds / back.Seconds, 0, 1)
	share *= back.Slow + (1 - back.Slow) * share
	local rest = 1 - share
	local first = back.From + back.Away
	local last = hand + side * math.min(way.Magnitude * 0.4, LONGEST_FRONT) + Vector3.new(0, math.min(way.Magnitude * 0.05, 1.5), 0)
	return back.From * rest ^ 3 + first * (3 * rest * rest * share) + last * (3 * rest * share * share) + hand * share ^ 3
end

return ToolThrow
