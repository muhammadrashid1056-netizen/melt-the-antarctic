--!strict
-- ToolHitEffects: what one hit of a tool looks like on snow and ice, following the tool's shape (MeltConfig.Brushes): steam
-- along a cone or tunnel, a flying shot and a crater for the Lava Cannon. Used for your own hits (ToolController) and for
-- everyone else's (ToolPoseController). Only looks; the server does the melting.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local LobEffects = require(script.Parent.LobEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)

local ToolHitEffects = {}

local onTerrain = RaycastParams.new()
onTerrain.FilterType = Enum.RaycastFilterType.Include
onTerrain.FilterDescendantsInstances = { workspace.Terrain }
onTerrain.IgnoreWater = true

-- The snow or ice you see at a spot, or nil on bare ground.
local function surfaceAt(spot: Vector3): Vector3?
	local hit = workspace:Raycast(spot + Vector3.new(0, 8, 0), Vector3.new(0, -14, 0), onTerrain)
	if not hit then
		return nil
	end
	for _, field in MeltConfig.Fields do
		local at = hit.Position - field.Corner
		if at.X >= 0 and at.X <= field.CellsX * MeltConfig.Cell and at.Z >= 0 and at.Z <= field.CellsZ * MeltConfig.Cell then
			return if at.Y > MeltConfig.BareHeight then hit.Position else nil
		end
	end
	return nil
end

-- `eye`: where the player looks from. `tip`: the tool's tip. `terrain`: false on an ice block, which puffs by itself.
function ToolHitEffects.Show(toolId: string, eye: Vector3, tip: Vector3, point: Vector3, ice: boolean, terrain: boolean)
	local tool = ToolConfig.Tools[toolId]
	if not tool then
		return
	end
	local lob = tool.Lob
	if lob then
		LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), lob.Height, lob.Size, tool.FlameColor, function()
			LobEffects.Blast(point, MeltConfig.GetBrush(toolId).Radius * 0.8, tool.FlameColor)
			MeltEffectsController.Burst(point)
		end)
		return
	end
	if not terrain then
		return
	end
	local brush = MeltConfig.GetBrush(toolId)
	if not brush.Length then
		MeltEffectsController.Melt(point, ice)
		return
	end
	local stroke = MeltConfig.GetStroke(brush, eye, point)
	if brush.EndRadius then
		-- Two puffs somewhere in the cone, more towards its wide end.
		local way = stroke.To - stroke.From
		local aside = if way.Magnitude > 0.1 then Vector3.new(-way.Z, 0, way.X).Unit else Vector3.xAxis
		for _ = 1, 2 do
			local along = math.sqrt(math.random())
			local radius = stroke.FromRadius + (stroke.ToRadius - stroke.FromRadius) * along
			local spot = surfaceAt(stroke.From + way * along + aside * (math.random() * 2 - 1) * radius * 0.8)
			if spot then
				MeltEffectsController.Melt(spot, false)
			end
		end
		return
	end
	MeltEffectsController.Bore(point, eye, ice)
end

return ToolHitEffects
