--!strict
-- ReconnectService (Game): lets a party member who disconnected find their way back from the Lobby.
-- When ArrivalService learns this server's party it calls Begin. We write one record per member, keyed
-- "User_<UserId>", into a MemoryStore hash map, and refresh them every PartyConfig.ReconnectHeartbeat
-- seconds. The records expire PartyConfig.ReconnectTtl seconds after the server is gone, so the Lobby only
-- offers a rejoin while the private server is alive. The record holds everything the Lobby needs to teleport
-- the player back with the same teleport data: { PartyId, Size, HostUserId, MemberIds, Mode }.
-- MemoryStore calls can fail (rate limits, Studio without API access), so every call is wrapped in pcall.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyConfig = require(ReplicatedStorage.Shared.Config.PartyConfig)

local ReconnectService = {}

export type Record = {
	PartyId: string,
	Size: number,
	HostUserId: number,
	MemberIds: { number },
	Mode: string,
}

local began = false

local function keyFor(userId: number): string
	return "User_" .. userId
end

local function writeAll(record: Record)
	local ok, map = pcall(function()
		return MemoryStoreService:GetHashMap(PartyConfig.ReconnectMap)
	end)
	if not ok then
		warn(`[ReconnectService] No MemoryStore: {map}`)
		return
	end
	for _, userId in record.MemberIds do
		local written, err = pcall(function()
			map:SetAsync(keyFor(userId), record, PartyConfig.ReconnectTtl)
		end)
		if not written then
			warn(`[ReconnectService] Could not write the record for {userId}: {err}`)
		end
	end
end

-- Starts recording and refreshing this server's party. Safe to call more than once; only the first counts.
function ReconnectService.Begin(record: Record)
	if began then
		return
	end
	began = true
	task.spawn(function()
		while true do
			writeAll(record)
			task.wait(PartyConfig.ReconnectHeartbeat)
		end
	end)
end

return ReconnectService
