--!strict
-- ToolHeat: a tool that grows hotter while it stays on one spot (ToolConfig: Heat, the Solar Lens). The server uses it for
-- the melting, the client runs the same for the look of the beam.

local ToolConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ToolConfig)

export type State = { Tool: string, At: Vector3, Value: number, Last: number }

local ToolHeat = {}

local FOLLOW = 0.1 -- share of the way the held spot follows the aim on each hit, so it may drift slowly
local REST = 0.6 -- seconds without a hit before it cools
local COOL_SECONDS = 1.5

function ToolHeat.new(): State
	return { Tool = "", At = Vector3.zero, Value = 0, Last = 0 }
end

-- A hit at `spot`. Returns the heat, 0 to 1.
function ToolHeat.Hit(state: State, toolId: string, spot: Vector3, now: number): number
	local heat = ToolConfig.Tools[toolId].Heat
	if not heat then
		return 0
	end
	local gap = now - state.Last
	state.Last = now
	if state.Tool ~= toolId then
		state.Tool, state.Value, state.At = toolId, 0, spot
		return 0
	end
	if gap > REST then
		state.Value = math.max(state.Value - gap / COOL_SECONDS, 0)
	end
	-- Flat distance: the spot sinks while it melts.
	if Vector3.new(spot.X - state.At.X, 0, spot.Z - state.At.Z).Magnitude > heat.HoldRadius then
		state.At = spot
		state.Value *= 0.5
	else
		state.At = state.At:Lerp(spot, FOLLOW)
		state.Value = math.min(state.Value + math.min(gap, 0.3) / heat.Seconds, 1)
	end
	return state.Value
end

-- How much stronger the tool is at this heat.
function ToolHeat.GetPower(toolId: string, value: number): number
	local heat = ToolConfig.Tools[toolId].Heat
	return if heat then heat.Low + (heat.High - heat.Low) * value else 1
end

return ToolHeat
