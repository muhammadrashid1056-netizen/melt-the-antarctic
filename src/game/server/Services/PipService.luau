--!strict
-- PipService: Pip, your companion since scene C2 (PipConfig.Scene). He is no pet: no slot, no stats, he melts nothing. The server only
-- knows who has him and who carries him on their shoulder, so that everyone can see it; PipController draws him.
-- Save: data.Story.EverSeen (you have him once you saw the scene) and data.Story.PipRides.
-- Player attributes: HasPip, PipRides.
-- Remote function PipRide(on) -> ok: take him on your shoulder, or put him down. He changes nothing in the game, so there is nothing to
-- gain from calling him from afar: that is allowed (the button does it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PipConfig = require(ReplicatedStorage.Shared.Config.PipConfig)
local Remotes = require(script.Parent.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local StoryService = require(script.Parent.StoryService)

local PipService = {}

local lastAt: { [Player]: number } = {}

local function setRides(player: Player, rides: boolean)
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if data then
		data.Story.PipRides = rides
		player:SetAttribute("PipRides", rides)
	end
end

local function onRide(player: Player, rides: unknown): boolean
	if type(rides) ~= "boolean" or player:GetAttribute("HasPip") ~= true then
		return false
	end
	local now = os.clock()
	if now - (lastAt[player] or 0) < PipConfig.Companion.Cooldown then
		return false
	end
	lastAt[player] = now
	setRides(player, rides)
	return true
end

function PipService.Start()
	Remotes.Function("PipRide").OnServerInvoke = onRide
	DataService.OnPlayerReady(function(player, data)
		player:SetAttribute("PipRides", data.Story.PipRides == true)
		player:SetAttribute("HasPip", data.Story.EverSeen[PipConfig.Scene] == true)
	end)
	-- The scene ends with Pip waiting before you, also when you see it again.
	StoryService.OnSceneSeen(function(player, sceneId)
		if sceneId == PipConfig.Scene then
			setRides(player, false)
			player:SetAttribute("HasPip", true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return PipService
