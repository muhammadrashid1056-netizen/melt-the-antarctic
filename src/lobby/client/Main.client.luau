--!strict
-- Lobby place: client entry point. Starts every controller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local Controllers = script.Parent.Controllers
local PartyController = require(Controllers.PartyController)
local InfoController = require(Controllers.InfoController)
local VipChat = require(ReplicatedStorage.Shared.Util.VipChat)
local UiSkin = require(ReplicatedStorage.Shared.Util.UiSkin)

-- The screen shown while a party teleports to the Game (the server's TeleportAsync call does the move).
do
	local LoadingGui = require(ReplicatedStorage.Shared.First.LoadingGui)
	local teleportGui = LoadingGui.Build("Teleporting...", "Heading to the ice")
	TeleportService:SetTeleportGui(teleportGui)
end

PartyController.Start()
VipChat.Start()
InfoController.Start()
UiSkin.Start()

print(`[{GameInfo.Name}] Lobby client started.`)
