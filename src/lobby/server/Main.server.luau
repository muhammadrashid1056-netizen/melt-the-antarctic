--!strict
-- Lobby place: server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Services = script.Parent.Services
local PartyService = require(Services.PartyService)
local PartyTeleportService = require(Services.PartyTeleportService)
local RejoinService = require(Services.RejoinService)
local VipService = require(Services.VipService)
local BoardService = require(Services.BoardService)

PartyService.Start()
PartyTeleportService.Start()
RejoinService.Start()
VipService.Start()
BoardService.Start()

print(`[{GameInfo.Name}] Lobby server started (v{GameInfo.Version}).`)
