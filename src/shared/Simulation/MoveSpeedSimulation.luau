--!strict
-- Move Speed under Server Authority. Runs on BOTH the server and the client (each calls Start()),
-- so the client predicts the same speed the server uses.
--
-- The server (MovementService) puts the player's speed in the attribute "MoveSpeed" on their
-- HumanoidRootPart. Every simulation step copies it to the Character Controller Library's
-- ControllerManager.BaseMoveSpeed. State lives on the root part (not the Player) so it rolls back.
-- Inside the simulation: no yielding, no random, no cosmetics.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MoveSpeedSimulation = {}

MoveSpeedSimulation.Attribute = "MoveSpeed"
local DEFAULT_SPEED = 16 -- studs per second, used until the server has set the attribute

local function step(_dt: number)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			continue
		end
		-- On the client only predicted instances are simulated; the server is always Authoritative.
		if RunService:GetPredictionStatus(root) == Enum.PredictionStatus.None then
			continue
		end
		local manager = character and character:FindFirstChildOfClass("ControllerManager")
		if not manager then
			continue
		end
		local speed = root:GetAttribute(MoveSpeedSimulation.Attribute)
		if type(speed) ~= "number" then
			speed = DEFAULT_SPEED
		end
		if manager.BaseMoveSpeed ~= speed then
			manager.BaseMoveSpeed = speed
		end
	end
end

function MoveSpeedSimulation.Start()
	RunService:BindToSimulation(step)
end

return MoveSpeedSimulation
