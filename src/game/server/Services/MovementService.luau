--!strict
-- MovementService: puts each player's Move Speed upgrade value on their HumanoidRootPart as the
-- "MoveSpeed" attribute. MoveSpeedSimulation (shared, runs on server and client) applies it to the
-- Character Controller Library, so the client predicts it and the server stays the authority.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoveSpeedSimulation = require(ReplicatedStorage.Shared.Simulation.MoveSpeedSimulation)
local PitClimbSimulation = require(ReplicatedStorage.Shared.Simulation.PitClimbSimulation)
local UpgradeService = require(script.Parent.UpgradeService)
local DataService = require(script.Parent.DataService)

local MovementService = {}

local vehicleMultiplier: { [Player]: number } = {} -- set by VehicleService while a player rides
local slowEffects: { [Player]: { Factor: number, Until: number } } = {} -- set by HazardService (chilled)

local function apply(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		root:SetAttribute(MoveSpeedSimulation.Attribute, UpgradeService.GetValue(player, "MoveSpeed") * (vehicleMultiplier[player] or 1) * (slowEffects[player] and slowEffects[player].Factor or 1))
	end
end

-- Slows the player to factor x their speed for the given seconds (a stronger or longer slow replaces a weaker one).
function MovementService.Slow(player: Player, factor: number, seconds: number)
	local untilTime = os.clock() + seconds
	local current = slowEffects[player]
	if current and current.Until > os.clock() and current.Factor < factor and current.Until > untilTime then
		return
	end
	slowEffects[player] = { Factor = factor, Until = untilTime }
	apply(player)
	task.delay(seconds, function()
		local now = slowEffects[player]
		if now and now.Until <= os.clock() + 0.01 then
			slowEffects[player] = nil
			apply(player)
		end
	end)
end

-- Ends any slow on the player now (an event that held them still has finished).
function MovementService.ClearSlow(player: Player)
	if slowEffects[player] then
		slowEffects[player] = nil
		apply(player)
	end
end

function MovementService.IsSlowed(player: Player): boolean
	local current = slowEffects[player]
	return current ~= nil and current.Until > os.clock()
end

-- Multiplies the player's speed (1 = no vehicle). Reapplied on respawn, cleared when the player leaves.
function MovementService.SetVehicleMultiplier(player: Player, multiplier: number)
	vehicleMultiplier[player] = if multiplier == 1 then nil else multiplier
	apply(player)
end

function MovementService.Start()
	MoveSpeedSimulation.Start()
	PitClimbSimulation.Start()

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		vehicleMultiplier[player] = nil
		slowEffects[player] = nil
	end)

	DataService.OnPlayerReady(function(player)
		apply(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart")
			apply(player)
		end)
		player:GetAttributeChangedSignal("Upgrade_MoveSpeed"):Connect(function()
			apply(player)
		end)
	end)
end

return MovementService
