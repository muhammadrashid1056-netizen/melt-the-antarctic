--!strict
-- Lobby place: client entry point. Starts every controller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Controllers = script.Parent.Controllers
local PartyController = require(Controllers.PartyController)
local InfoController = require(Controllers.InfoController)
local VipChat = require(ReplicatedStorage.Shared.Util.VipChat)

PartyController.Start()
VipChat.Start()
InfoController.Start()

print(`[{GameInfo.Name}] Lobby client started.`)
