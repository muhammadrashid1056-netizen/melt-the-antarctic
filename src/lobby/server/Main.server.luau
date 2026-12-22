--!strict
-- Lobby place: server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Services = script.Parent.Services
local PartyService = require(Services.PartyService)
local PartyTeleportService = require(Services.PartyTeleportService)

PartyService.Start()
PartyTeleportService.Start()

print(`[{GameInfo.Name}] Lobby server started (v{GameInfo.Version}).`)
