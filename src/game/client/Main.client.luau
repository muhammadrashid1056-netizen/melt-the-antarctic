--!strict
-- Game place: client entry point. Starts every controller once the player's data has loaded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Controllers = script.Parent:WaitForChild("Controllers")
local BackpackController = require(Controllers:WaitForChild("BackpackController"))
local HudController = require(Controllers:WaitForChild("HudController"))
local MeltEffectsController = require(Controllers:WaitForChild("MeltEffectsController"))
local NotificationController = require(Controllers:WaitForChild("NotificationController"))
local NoticeController = require(Controllers:WaitForChild("NoticeController"))
local DepositController = require(Controllers:WaitForChild("DepositController"))
local ShardController = require(Controllers:WaitForChild("ShardController"))
local ShopController = require(Controllers:WaitForChild("ShopController"))
local PetsController = require(Controllers:WaitForChild("PetsController"))
local PetsWorldController = require(Controllers:WaitForChild("PetsWorldController"))
local EggController = require(Controllers:WaitForChild("EggController"))
local VehicleController = require(Controllers:WaitForChild("VehicleController"))
local GrenadeController = require(Controllers:WaitForChild("GrenadeController"))
local HazardController = require(Controllers:WaitForChild("HazardController"))
local AtmosphereController = require(Controllers:WaitForChild("AtmosphereController"))
local CreditsController = require(Controllers:WaitForChild("CreditsController"))
local DebugController = require(Controllers:WaitForChild("DebugController"))
local EventController = require(Controllers:WaitForChild("EventController"))
local VipChat = require(ReplicatedStorage.Shared.Util.VipChat)
local BoostHudController = require(Controllers:WaitForChild("BoostHudController"))
local RewardsController = require(Controllers:WaitForChild("RewardsController"))
local QuestsController = require(Controllers:WaitForChild("QuestsController"))
local CodesController = require(Controllers:WaitForChild("CodesController"))
local TutorialController = require(Controllers:WaitForChild("TutorialController"))
local SettingsController = require(Controllers:WaitForChild("SettingsController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local ToolController = require(Controllers:WaitForChild("ToolController"))
local MoveSpeedSimulation = require(ReplicatedStorage.Shared:WaitForChild("Simulation"):WaitForChild("MoveSpeedSimulation"))

-- Effects show everyone's melting and drops, so they start straight away.
NotificationController.Start()
NoticeController.Start()
HudController.Start() -- shows "..." until the player's values arrive
MeltEffectsController.Start()
ShardController.Start()
MoveSpeedSimulation.Start() -- predicts the Move Speed upgrade (Server Authority)

-- The tool needs the player's data (equipped and owned tools).
local player = Players.LocalPlayer
if not player:GetAttribute("DataLoaded") then
	player:GetAttributeChangedSignal("DataLoaded"):Wait()
end
ToolController.Start()
BackpackController.Start()
ShopController.Start()
PetsController.Start()
PetsWorldController.Start()
EggController.Start()
VehicleController.Start()
GrenadeController.Start()
HazardController.Start()
AtmosphereController.Start()
EventController.Start()
BoostHudController.Start()
RewardsController.Start()
QuestsController.Start()
CodesController.Start()
TutorialController.Start()
SettingsController.Start()
SoundController.Start()
VipChat.Start()
CreditsController.Start()
DebugController.Start() -- Studio only
DepositController.Start()

print(`[{GameInfo.Name}] Game client started.`)
