--!strict
-- ArrivalService: who the party of this server is. A Lobby launch teleports a party here with teleport data
-- { PartyId, Size, HostUserId, MemberIds, Mode } (see the Lobby's PartyTeleportService). We read it from each
-- arriving player's join data, check its shape, and keep the first valid party for this server.
-- Studio and direct joins have no teleport data: the server then simply has no party (solo play).
-- Published on Workspace as attributes: PartyId (string), PartySize (the number the Lobby sent).
-- It also sets the zones' party size (ice HP scales with it, see ZoneConfig.GetBlockHp) and refreezes every
-- zone once at that size, which is safe because the first player has only just arrived.
-- ReconnectService reads the party for its records.

local Players = game:GetService("Players")

local GameInfo = require(game:GetService("ReplicatedStorage").Shared.Config.GameInfo)
local ReconnectService = require(script.Parent.ReconnectService)
local ZoneService = require(script.Parent.ZoneService)
local ZoneConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ZoneConfig)

local ArrivalService = {}

export type Party = {
	Id: string,
	Size: number,
	HostUserId: number,
	MemberIds: { [number]: boolean }, -- UserIds the Lobby sent
	Mode: string,
}

local party: Party? = nil

local function isWholeNumber(value: unknown): boolean
	return type(value) == "number" and value == math.floor(value) and value == value
end

-- Teleport data comes from outside this script, so check every field.
local function parse(raw: unknown): Party?
	if type(raw) ~= "table" then
		return nil
	end
	local data = raw :: { [any]: any }
	local id, size, host, members, mode = data.PartyId, data.Size, data.HostUserId, data.MemberIds, data.Mode
	if type(id) ~= "string" or #id == 0 or #id > 64 then
		return nil
	end
	if not isWholeNumber(size) or size < 1 or size > GameInfo.MaxPartySize then
		return nil
	end
	if not isWholeNumber(host) or type(members) ~= "table" or #members < 1 or #members > GameInfo.MaxPartySize then
		return nil
	end
	local set: { [number]: boolean } = {}
	for _, userId in members :: { any } do
		if not isWholeNumber(userId) then
			return nil
		end
		set[userId] = true
	end
	return {
		Id = id,
		Size = size,
		HostUserId = host,
		MemberIds = set,
		Mode = if mode == "Friends" then "Friends" else "Open",
	}
end

-- Makes this server the party's: publishes it, sizes the ice for it and starts the reconnect records.
local function adopt(arrived: Party)
	party = arrived
	workspace:SetAttribute("PartyId", arrived.Id)
	workspace:SetAttribute("PartySize", arrived.Size)
	local ids: { number } = {}
	for userId in arrived.MemberIds do
		table.insert(ids, userId)
	end
	ZoneService.SetPartySize(arrived.Size)
	for zoneId in ZoneConfig.Zones do
		ZoneService.Reset(zoneId)
	end
	ReconnectService.Begin({ PartyId = arrived.Id, Size = arrived.Size, HostUserId = arrived.HostUserId, MemberIds = ids, Mode = arrived.Mode })
	print(`[ArrivalService] Party {arrived.Id} of {arrived.Size} (host {arrived.HostUserId}, {arrived.Mode})`)
end

local function onPlayerAdded(player: Player)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok then
		return
	end
	local arrived = parse(joinData.TeleportData)
	if not arrived then
		return
	end
	if not arrived.MemberIds[player.UserId] then
		warn(`[ArrivalService] {player.Name} arrived with party data that does not list them; ignored`)
		return
	end
	if not party then
		adopt(arrived)
	elseif party.Id ~= arrived.Id then
		warn(`[ArrivalService] {player.Name} arrived with a different party id; ignored`)
	end
end

-- Checks raw teleport data and returns the party, or nil if it is malformed (exposed for tests).
ArrivalService.Parse = parse

-- The party this server was made for, or nil when there is none (solo, Studio).
function ArrivalService.GetParty(): Party?
	return party
end

-- True when the server has a party and the player is on its list.
function ArrivalService.IsMember(player: Player): boolean
	return party ~= nil and party.MemberIds[player.UserId] == true
end

function ArrivalService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return ArrivalService
