--!strict
-- MovementService: puts each player's Move Speed upgrade value on their HumanoidRootPart as the
-- "MoveSpeed" attribute. MoveSpeedSimulation (shared, runs on server and client) applies it to the
-- Character Controller Library, so the client predicts it and the server stays the authority.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoveSpeedSimulation = require(ReplicatedStorage.Shared.Simulation.MoveSpeedSimulation)
local UpgradeService = require(script.Parent.UpgradeService)
local DataService = require(script.Parent.DataService)

local MovementService = {}

local function apply(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		root:SetAttribute(MoveSpeedSimulation.Attribute, UpgradeService.GetValue(player, "MoveSpeed"))
	end
end

function MovementService.Start()
	MoveSpeedSimulation.Start()

	DataService.OnPlayerReady(function(player)
		apply(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart")
			apply(player)
		end)
		player:GetAttributeChangedSignal("Value_MoveSpeed"):Connect(function()
			apply(player)
		end)
	end)
end

return MovementService
