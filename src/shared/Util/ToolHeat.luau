--!strict
-- ToolHeat: a weapon that gets hot while you hold it (ToolConfig: Overheat, the Flamethrower). Full = it vents steam and is
-- locked for a moment; letting go in time is always faster. The server counts hits, the client the time, with the same numbers.

local ToolConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ToolConfig)

export type State = { Value: number, Last: number, LockedUntil: number }

local ToolHeat = {}

local PAUSE = 0.4 -- seconds without a hit that still count as holding
local SERVER_FULL = 1.12 -- the server is this much more patient, for network lag

function ToolHeat.new(): State
	return { Value = 0, Last = 0, LockedUntil = 0 }
end

function ToolHeat.IsLocked(state: State, now: number): boolean
	return now < state.LockedUntil
end

function ToolHeat.GetCool(heat: ToolConfig.Overheat, form: number): number
	return if form > #ToolConfig.FormLevels then heat.BestCool else heat.Cool
end

-- Client, every frame. Returns true when it just got too hot.
function ToolHeat.Step(state: State, heat: ToolConfig.Overheat, form: number, firing: boolean, now: number, dt: number): boolean
	if ToolHeat.IsLocked(state, now) then
		state.Value = math.max(state.Value - dt / heat.Locked, 0)
		return false
	end
	state.Value = math.clamp(state.Value + (if firing then dt / heat.Seconds else -dt / ToolHeat.GetCool(heat, form)), 0, 1)
	if state.Value >= 1 then
		state.LockedUntil = now + heat.Locked
		return true
	end
	return false
end

-- Server, on each hit. Returns false if the hit doesn't count.
function ToolHeat.Hit(state: State, heat: ToolConfig.Overheat, form: number, now: number): boolean
	if ToolHeat.IsLocked(state, now + 0.3) then
		return false
	end
	local gap = now - state.Last
	state.Last = now
	if state.LockedUntil > 0 then
		state.Value, state.LockedUntil = 0, 0
	end
	state.Value = if gap <= PAUSE then state.Value + gap / heat.Seconds else math.max(state.Value - gap / ToolHeat.GetCool(heat, form), 0)
	if state.Value >= SERVER_FULL then
		state.LockedUntil = now + heat.Locked
		return false
	end
	return true
end

return ToolHeat
