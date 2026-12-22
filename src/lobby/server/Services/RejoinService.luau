--!strict
-- RejoinService (Lobby): offers a player who disconnected from their party a way back.
-- When a player is Connected we look for their record (written by the Game's ReconnectService) in the
-- MemoryStore hash map. If there is one, the player gets the attributes RejoinPartyId and RejoinSize, which the
-- client turns into a "Rejoin your party" button. The button calls the RejoinParty remote; the server reads the
-- record again (never trusting the attribute) and teleports the one player back to the same reserved server.
-- Remote: RejoinParty() -> ok, message   RemoteFunction

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)
local PartyConfig = require(ReplicatedStorage.Shared.Config.PartyConfig)
local Remotes = require(script.Parent.Parent.Remotes)

local RejoinService = {}

type Record = {
	PartyId: string,
	Size: number,
	HostUserId: number,
	MemberIds: { number },
	Mode: string,
}

local lastRequest: { [Player]: number } = {}
local busy: { [Player]: boolean } = {}

-- Reads and checks a player's record; nil if there is none or it looks wrong.
local function lookup(player: Player): Record?
	local ok, result = pcall(function()
		local map = MemoryStoreService:GetHashMap(PartyConfig.ReconnectMap)
		return map:GetAsync("User_" .. player.UserId)
	end)
	if not ok or type(result) ~= "table" then
		return nil
	end
	local data = result :: { [any]: any }
	local id, size, host, members, mode = data.PartyId, data.Size, data.HostUserId, data.MemberIds, data.Mode
	if type(id) ~= "string" or #id == 0 or #id > 64 or type(size) ~= "number" or type(host) ~= "number" then
		return nil
	end
	if type(members) ~= "table" or #members < 1 or #members > GameInfo.MaxPartySize then
		return nil
	end
	local ids: { number } = {}
	for _, userId in members :: { any } do
		if type(userId) ~= "number" then
			return nil
		end
		table.insert(ids, userId)
	end
	return { PartyId = id, Size = size, HostUserId = host, MemberIds = ids, Mode = if mode == "Friends" then "Friends" else "Open" }
end

local function offer(player: Player)
	local record = lookup(player)
	if record and player:IsDescendantOf(Players) then
		player:SetAttribute("RejoinPartyId", record.PartyId)
		player:SetAttribute("RejoinSize", #record.MemberIds)
	end
end

local function onRejoin(player: Player): (boolean, string?)
	local now = os.clock()
	if busy[player] or (lastRequest[player] or 0) + PartyConfig.RejoinCooldown > now then
		return false, "Slow down"
	end
	lastRequest[player] = now
	busy[player] = true

	local record = lookup(player) -- yields
	if not record then
		busy[player] = nil
		player:SetAttribute("RejoinPartyId", nil)
		player:SetAttribute("RejoinSize", nil)
		return false, "Your party's game has ended"
	end

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = record.PartyId
	options:SetTeleportData({
		PartyId = record.PartyId,
		Size = record.Size,
		HostUserId = record.HostUserId,
		MemberIds = record.MemberIds,
		Mode = record.Mode,
	})
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(GameInfo.PlaceIds.Game, { player }, options)
	end)
	busy[player] = nil
	if not ok then
		warn(`[RejoinService] Teleport failed for {player.Name}: {err}`)
		return false, "Could not rejoin. Try again."
	end
	return true, nil
end

function RejoinService.Start()
	Remotes.Function("RejoinParty").OnServerInvoke = onRejoin

	local function watch(player: Player)
		-- Start when the player is Connected, not on PlayerAdded.
		task.spawn(function()
			while player:IsDescendantOf(Players) and player.Presence ~= Enum.PlayerPresence.Connected do
				task.wait(0.25)
			end
			if player:IsDescendantOf(Players) then
				offer(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		busy[player] = nil
	end)
end

return RejoinService
