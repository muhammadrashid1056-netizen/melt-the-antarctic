--!strict
-- MovementService: puts each player's Move Speed upgrade value on their HumanoidRootPart as the
-- "MoveSpeed" attribute. MoveSpeedSimulation (shared, runs on server and client) applies it to the
-- Character Controller Library, so the client predicts it and the server stays the authority.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoveSpeedSimulation = require(ReplicatedStorage.Shared.Simulation.MoveSpeedSimulation)
local UpgradeService = require(script.Parent.UpgradeService)
local DataService = require(script.Parent.DataService)

local MovementService = {}

local vehicleMultiplier: { [Player]: number } = {} -- set by VehicleService while a player rides

local function apply(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		root:SetAttribute(MoveSpeedSimulation.Attribute, UpgradeService.GetValue(player, "MoveSpeed") * (vehicleMultiplier[player] or 1))
	end
end

-- Multiplies the player's speed (1 = no vehicle). Reapplied on respawn, cleared when the player leaves.
function MovementService.SetVehicleMultiplier(player: Player, multiplier: number)
	vehicleMultiplier[player] = if multiplier == 1 then nil else multiplier
	apply(player)
end

function MovementService.Start()
	MoveSpeedSimulation.Start()

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		vehicleMultiplier[player] = nil
	end)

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
