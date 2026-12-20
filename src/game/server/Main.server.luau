--!strict
-- Game place: server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Services = script.Parent.Services
local DataService = require(Services.DataService)

DataService.Start()

print(`[{GameInfo.Name}] Game server started (v{GameInfo.Version}).`)
