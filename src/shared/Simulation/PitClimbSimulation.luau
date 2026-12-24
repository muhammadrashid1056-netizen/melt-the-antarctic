--!strict
-- Climbing out of a mined pit under Server Authority. Runs on BOTH the server and the client, like MoveSpeedSimulation.
--
-- The lake is mined far deeper than anyone can jump, so walking against a steep wall of the hollow lifts you up it, until
-- you stand on the top. Only inside a field with a Basin, and only up to the ground around it.
-- Inside the simulation: no yielding, no random, no cosmetics.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MeltConfig = require(script.Parent.Parent.Config.MeltConfig)

local PitClimbSimulation = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { Workspace.Terrain }

local function inPit(position: Vector3): boolean
	for _, field in MeltConfig.Fields do
		if field.Basin then
			local at = position - field.Corner
			if at.X > 0 and at.Z > 0 and at.X < field.CellsX * MeltConfig.Cell and at.Z < field.CellsZ * MeltConfig.Cell and at.Y > 0 and at.Y < field.Basin.ClimbTo then
				return true
			end
		end
	end
	return false
end

local function steepAhead(from: Vector3, way: Vector3): boolean
	local hit = Workspace:Raycast(from, way * MeltConfig.PitClimb.Reach, rayParams)
	return hit ~= nil and hit.Normal.Y < MeltConfig.PitClimb.SteepNormal
end

local function step(_dt: number)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not root or not root:IsA("BasePart") or RunService:GetPredictionStatus(root) == Enum.PredictionStatus.None then
			continue
		end
		local position = root.Position
		if not inPit(position) then
			continue
		end
		local manager = character:FindFirstChildOfClass("ControllerManager")
		local way = if manager then manager.MovingDirection * Vector3.new(1, 0, 1) else Vector3.zero
		if way.Magnitude < 0.1 then
			continue
		end
		way = way.Unit
		-- From the feet too, so the lift carries on until they are over the edge.
		if steepAhead(position, way) or steepAhead(position - Vector3.new(0, 2.2, 0), way) then
			local speed = root.AssemblyLinearVelocity
			if speed.Y < MeltConfig.PitClimb.Speed then
				root.AssemblyLinearVelocity = Vector3.new(speed.X, MeltConfig.PitClimb.Speed, speed.Z)
			end
		end
	end
end

function PitClimbSimulation.Start()
	RunService:BindToSimulation(step)
end

return PitClimbSimulation
