--!strict
-- PartyTeleportService: sends a launched party to its own private copy of the Game place.
--
-- PartyService calls our handler when a pad launches. We make a fresh reserved server id (a GUID) and move
-- every member still in the server in ONE TeleportService:TeleportAsync call. The teleport data tells the
-- Game place who the party is (see the Game's ArrivalService): { PartyId, Size, HostUserId, MemberIds, Mode }.
-- PartyId is the same GUID as the ReservedServerId, so the Game server can use it as the party's key.
-- If the call fails (it always does in Studio), we retry once and then tell the players; they are already
-- back at the spawn, so nobody is stuck.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)
local PartyConfig = require(ReplicatedStorage.Shared.Config.PartyConfig)
local PartyService = require(script.Parent.PartyService)
local Remotes = require(script.Parent.Parent.Remotes)

local PartyTeleportService = {}

local noticeRemote: RemoteEvent

local function tell(players: { Player }, text: string)
	for _, player in players do
		noticeRemote:FireClient(player, text)
	end
end

local function launch(info: PartyService.LaunchInfo)
	-- Only players who are still here can be teleported (one may have left during the countdown).
	local present: { Player } = {}
	local ids: { number } = {}
	for _, member in info.Members do
		if member:IsDescendantOf(Players) then
			table.insert(present, member)
			table.insert(ids, member.UserId)
		end
	end
	if #present == 0 then
		return
	end

	local partyId = HttpService:GenerateGUID(false)
	local function makeOptions(): TeleportOptions
		local options = Instance.new("TeleportOptions")
		options.ReservedServerId = partyId
		options:SetTeleportData({
			PartyId = partyId,
			Size = #present,
			HostUserId = info.Host.UserId,
			MemberIds = ids,
			Mode = info.Mode,
		})
		return options
	end

	tell(present, "Launching your party...")
	local attempts = PartyConfig.TeleportRetries + 1
	for attempt = 1, attempts do
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(GameInfo.PlaceIds.Game, present, makeOptions())
		end)
		if ok then
			return
		end
		warn(`[PartyTeleportService] Teleport failed (try {attempt} of {attempts}): {err}`)
		if attempt < attempts then
			task.wait(PartyConfig.TeleportRetryDelay)
			-- Drop anyone who left meanwhile; an empty list makes TeleportAsync error.
			for index = #present, 1, -1 do
				if not present[index]:IsDescendantOf(Players) then
					table.remove(present, index)
					table.remove(ids, index)
				end
			end
			if #present == 0 then
				return
			end
		end
	end
	tell(present, "Could not start the game. Try again.")
end

function PartyTeleportService.Start()
	noticeRemote = Remotes.Event("Notice")
	PartyService.OnLaunch(launch)

	-- A teleport can also fail after the call returns (for example the destination is full).
	TeleportService.TeleportInitFailed:Connect(function(player, _result, message)
		warn(`[PartyTeleportService] {player.Name} could not teleport: {message}`)
		noticeRemote:FireClient(player, "Could not join the game. Try again.")
	end)
end

return PartyTeleportService
