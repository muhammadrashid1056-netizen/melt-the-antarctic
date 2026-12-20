--!strict
-- Game place: client entry point. Starts every controller once the player's data has loaded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Controllers = script.Parent:WaitForChild("Controllers")
local MeltEffectsController = require(Controllers:WaitForChild("MeltEffectsController"))
local ShardController = require(Controllers:WaitForChild("ShardController"))
local ToolController = require(Controllers:WaitForChild("ToolController"))

-- Effects show everyone's melting and drops, so they start straight away.
MeltEffectsController.Start()
ShardController.Start()

-- The tool needs the player's data (equipped and owned tools).
local player = Players.LocalPlayer
if not player:GetAttribute("DataLoaded") then
	player:GetAttributeChangedSignal("DataLoaded"):Wait()
end
ToolController.Start()

print(`[{GameInfo.Name}] Game client started.`)
