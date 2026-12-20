--!strict
-- Game place: server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Services = script.Parent.Services
local DataService = require(Services.DataService)
local ZoneService = require(Services.ZoneService)

ZoneService.Start() -- first: building the map doesn't yield, DataService's Studio check does
DataService.Start()

print(`[{GameInfo.Name}] Game server started (v{GameInfo.Version}).`)
