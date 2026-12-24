--!strict
-- Game place: server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Services = script.Parent.Services
local DataService = require(Services.DataService)
local ZoneService = require(Services.ZoneService)
local IceService = require(Services.IceService)
local ToolService = require(Services.ToolService)
local InventoryService = require(Services.InventoryService)
local ShardService = require(Services.ShardService)
local CurrencyService = require(Services.CurrencyService)
local DepositService = require(Services.DepositService)
local ZoneEventService = require(Services.ZoneEventService)
local FinaleService = require(Services.FinaleService)
local GeyserService = require(Services.GeyserService)
local UpgradeService = require(Services.UpgradeService)
local MovementService = require(Services.MovementService)
local ZoneAccessService = require(Services.ZoneAccessService)
local RefreezeService = require(Services.RefreezeService)
local ArrivalService = require(Services.ArrivalService)
local PetService = require(Services.PetService)
local EggService = require(Services.EggService)
local VehicleService = require(Services.VehicleService)
local GrenadeService = require(Services.GrenadeService)
local HazardService = require(Services.HazardService)
local BoostService = require(Services.BoostService)
local EventService = require(Services.EventService)
local DailyRewardService = require(Services.DailyRewardService)
local QuestService = require(Services.QuestService)
local CodesService = require(Services.CodesService)
local TutorialService = require(Services.TutorialService)
local SettingsService = require(Services.SettingsService)
local LeaderboardService = require(Services.LeaderboardService)
local DebugService = require(Services.DebugService)
local MonetizationService = require(Services.MonetizationService)

MonetizationService.Start() -- before DataService, like the services that wait for data
BoostService.Start() -- before the services that read boosts
ZoneService.Start() -- first: building the map doesn't yield, DataService's Studio check does
ZoneAccessService.Start() -- builds the gates, so it follows ZoneService
IceService.Start()
ToolService.Start()
InventoryService.Start()
ShardService.Start()
CurrencyService.Start()
DepositService.Start()
ZoneEventService.Start()
UpgradeService.Start()
MovementService.Start()
RefreezeService.Start()
ArrivalService.Start()
PetService.Start()
EggService.Start()
VehicleService.Start()
GrenadeService.Start()
HazardService.Start()
EventService.Start()
FinaleService.Start() -- finishes the terrain zones; may cancel a running event
GeyserService.Start() -- the way up from the cavern, once that is thawed
DailyRewardService.Start()
QuestService.Start()
CodesService.Start()
TutorialService.Start()
SettingsService.Start()
LeaderboardService.Start()
DebugService.Start() -- Studio only
DataService.Start()

print(`[{GameInfo.Name}] Game server started (v{GameInfo.Version}).`)
