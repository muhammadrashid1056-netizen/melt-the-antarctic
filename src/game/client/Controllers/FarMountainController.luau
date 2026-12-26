--!strict
-- FarMountainController: the goal of the journey, in sight from the first step. The ice mountain of Zone 5 is too far away to be
-- loaded in Zones 1 to 3, and the cliffs in between hide most of it. So those zones show a light copy of it
-- (ReplicatedStorage.FarMountain, without collisions or shadows), a little nearer and larger. It goes while you
-- are down in the tunnel to the cavern (Zone 4); from there on you meet the real one. Gone for good once that has melted.
-- Low Performance: one layer less. Effects only, on this client. Numbers: MountainConfig.Far.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MountainConfig = require(ReplicatedStorage.Shared.Config.MountainConfig)

local FarMountainController = {}

local player = Players.LocalPlayer
local config = MountainConfig.Far

local function melted(): boolean
	local zones = workspace:FindFirstChild("Zones")
	local folder = zones and zones:FindFirstChild(`Zone{MountainConfig.ZoneId}`)
	return folder ~= nil and folder:GetAttribute("Thawed") == true
end

-- The zone whose sky you see (AtmosphereController).
local function isWanted(): boolean
	local zone = player:GetAttribute("LookZone")
	return not melted() and (type(zone) ~= "number" or zone <= config.LastZone)
end

function FarMountainController.Start()
	task.spawn(function()
		local mountain = ReplicatedStorage:WaitForChild("FarMountain"):Clone() :: Model
		mountain:ScaleTo(config.Scale)
		mountain:PivotTo(CFrame.new(config.At))
		local parts: { BasePart } = {}
		for _, part in mountain:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(parts, part)
			end
		end
		local wasLow = false
		while true do
			local low = player:GetAttribute("LowPerformance") == true
			if low ~= wasLow then
				wasLow = low
				for _, part in parts do
					part.Transparency = if low and part.Name == config.LowSkips then 1 else 0
				end
			end
			local parent = if isWanted() then workspace else nil
			if mountain.Parent ~= parent then
				mountain.Parent = parent
			end
			task.wait(0.25)
		end
	end)
end

return FarMountainController
