--!strict
-- HeadMotion: turns the exact path of a scene's camera into the movement of a head (tuning and idea: HeadMotionConfig).
-- One for each scene. Call Step once a frame, and hold hands and things by what it returns, so they stay in the picture.
-- `calm` 1 to 0: fades all of it out, to be exactly on the path when the camera becomes the player's own.
-- With reduced motion switched on it only follows softly: no wander, lean or breath.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeadMotionConfig = require(ReplicatedStorage.Shared.Config.HeadMotionConfig)

local HeadMotion = {}
HeadMotion.__index = HeadMotion

type Data = {
	Goal: CFrame?, -- where the scene wanted it a frame ago
	Turned: CFrame,
	Spin: Vector3, -- radians a second
	Place: Vector3,
	Speed: Vector3, -- studs a second
	Clock: number,
	Breath: number,
}
export type HeadMotion = typeof(setmetatable({} :: Data, HeadMotion))

local SUBSTEP = 1 / 120

function HeadMotion.new(): HeadMotion
	return setmetatable({ Goal = nil, Turned = CFrame.identity, Spin = Vector3.zero, Place = Vector3.zero, Speed = Vector3.zero, Clock = math.random() * 50, Breath = 0 } :: Data, HeadMotion)
end

-- The camera was somewhere else in between: begin afresh.
function HeadMotion.Reset(self: HeadMotion)
	self.Goal = nil
end

function HeadMotion.Step(self: HeadMotion, goal: CFrame, dt: number, calm: number?): CFrame
	local config = HeadMotionConfig
	local before = self.Goal
	self.Goal = goal
	if not before or (goal.Position - before.Position).Magnitude > config.Cut.Studs or math.acos(math.clamp(goal.LookVector:Dot(before.LookVector), -1, 1)) > math.rad(config.Cut.Degrees) then
		self.Turned, self.Place = goal.Rotation, goal.Position
		self.Spin, self.Speed = Vector3.zero, Vector3.zero
	end
	local time = math.min(dt, 0.1)
	local steps = math.max(math.ceil(time / SUBSTEP), 1)
	local each = time / steps
	local turn, move = config.Turn, config.Move
	for _ = 1, steps do
		local axis, angle = (goal.Rotation * self.Turned:Inverse()):ToAxisAngle()
		self.Spin += (axis * angle * turn.Speed ^ 2 - self.Spin * 2 * turn.Damping * turn.Speed) * each
		local step = self.Spin * each
		if step.Magnitude > 1e-7 then
			self.Turned = CFrame.fromAxisAngle(step.Unit, step.Magnitude) * self.Turned
		end
		self.Speed += ((goal.Position - self.Place) * move.Speed ^ 2 - self.Speed * 2 * move.Damping * move.Speed) * each
		self.Place += self.Speed * each
	end
	self.Turned = self.Turned:Orthonormalize()

	local much = calm or 1
	local head = (CFrame.new(self.Place) * self.Turned):Lerp(goal, 1 - much)
	if GuiService.ReducedMotionEnabled or much <= 0 then
		return head
	end
	self.Clock += time
	local t = self.Clock
	self.Breath += time * config.Breath.Rate * (1 + config.Breath.Uneven * 2 * math.noise(t * 0.3, 71.4, 0.6))
	local spin = self.Turned:VectorToObjectSpace(self.Spin)
	local quick, walks = math.min(spin.Magnitude, 1.2), math.min(self.Speed.Magnitude, 2)
	local lean = math.clamp(spin.Y * config.Lean.Each, -config.Lean.Most, config.Lean.Most)
	local dip = math.min(math.abs(spin.Y) * config.Dip.Each, config.Dip.Most)
	-- A slow wander with a smaller, quicker one on top.
	local function wander(pace: number, seed: number): number
		-- (Between the whole numbers: on them the noise stands still for seconds.)
		return math.noise(t * pace, seed + 0.37, 0.43) + 0.35 * math.noise(t * pace * 2.7, seed + 0.61, 0.29)
	end
	local off = config.Wander.Still + config.Wander.Moving * quick
	local away = config.Sway.Still + config.Sway.Moving * walks
	local pace, slow = config.Wander.Pace, config.Sway.Pace
	local shift = Vector3.new(wander(slow, 11) * away, wander(slow, 17) * away * 0.6 + math.sin(self.Breath) * config.Breath.Rise, wander(slow, 23) * away * 0.5) * much
	return head * CFrame.new(shift) * CFrame.Angles((wander(pace, 31) * off - dip) * much, wander(pace, 37) * off * much, (wander(pace, 43) * off * 0.8 + lean) * much)
end

return HeadMotion
