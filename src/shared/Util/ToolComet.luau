--!strict
-- ToolComet: how the Star Heart flies (ToolConfig.Comet): it turns after the spot you aim at, slows down when it is
-- there, and never goes further from you than its reach. The server breaks ice along this way and the clients draw it, so
-- both use the same sums.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)

local ToolComet = {}

export type State = { Place: Vector3, Velocity: Vector3 }

local EASE = 5 -- per second: how it slows down near the spot
local START_SPEED = 26 -- studs per second

function ToolComet.new(from: Vector3, target: Vector3): State
	local way = target - from
	return { Place = from, Velocity = (if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis) * START_SPEED }
end

function ToolComet.Limit(config: ToolConfig.Comet, eye: Vector3, target: Vector3): Vector3
	local way = target - eye
	return if way.Magnitude > config.Reach then eye + way.Unit * config.Reach else target
end

function ToolComet.Step(config: ToolConfig.Comet, state: State, target: Vector3, dt: number)
	-- Small steps, so that slow and fast frames give the same way.
	local left = math.min(dt, 0.5)
	while left > 0 do
		local piece = math.min(left, 1 / 60)
		left -= piece
		local way = target - state.Place
		local far = way.Magnitude
		local wanted = if far > 0.05 then way.Unit * math.min(config.Speed, far * EASE) else Vector3.zero
		state.Velocity = state.Velocity:Lerp(wanted, 1 - math.exp(-config.Turn * piece))
		state.Place += state.Velocity * piece
	end
end

-- Can it be charged before it is thrown?
function ToolComet.CanCharge(config: ToolConfig.Comet, form: number): boolean
	return form >= config.ChargeForm
end

-- Studs: a stronger orb bursts wider, and a charged one wider still.
function ToolComet.GetBurstRadius(config: ToolConfig.Comet, form: number, charged: boolean): number
	return config.BurstRadius * config.BurstByForm[math.clamp(form, 1, #config.BurstByForm)] * (if charged then 1 + config.ChargeGrow else 1)
end

-- Where the falling stars of the strongest form come down, around the burst.
function ToolComet.GetStars(config: ToolConfig.Comet, place: Vector3): { Vector3 }
	local stars = {}
	for index = 1, config.Stars do
		local turn = index / config.Stars * math.pi * 2 + place.X + place.Z
		stars[index] = place + Vector3.new(math.cos(turn) * config.StarsAway, -3, math.sin(turn) * config.StarsAway)
	end
	return stars
end

return ToolComet
