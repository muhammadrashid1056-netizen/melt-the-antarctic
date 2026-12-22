--!strict
-- Party pads in the Lobby: how many, where, and the timings. Start values: tune in playtests.

local PartyConfig = {}

PartyConfig.MinPadSize = 1
PartyConfig.MaxPadSize = 8 -- one pad for each size from MinPadSize to MaxPadSize
PartyConfig.FullCountdown = 10 -- seconds from a pad filling up to the launch
PartyConfig.PadRadius = 7 -- studs from the pad's centre (flat distance) that count as standing on it
PartyConfig.PadHeight = 8 -- studs above the pad that still count
PartyConfig.PadTick = 0.25 -- seconds between the server's pad checks
PartyConfig.ActionCooldown = 0.3 -- seconds between a player's host actions (server-checked)
PartyConfig.NoticeCooldown = 2 -- seconds between refusal banners for one player

PartyConfig.TeleportRetries = 1 -- extra tries after a failed TeleportAsync call
PartyConfig.TeleportRetryDelay = 2 -- seconds before a retry

-- Reconnect: a Game server keeps a short-lived record per party member in a MemoryStore hash map. It refreshes
-- the records every ReconnectHeartbeat seconds, so they expire ReconnectTtl seconds after the server is gone.
PartyConfig.ReconnectMap = "PartyReconnect"
PartyConfig.ReconnectTtl = 90 -- seconds a record lives without a refresh
PartyConfig.ReconnectHeartbeat = 30 -- seconds between refreshes
PartyConfig.RejoinCooldown = 5 -- seconds between a player's Rejoin requests (server-checked)

PartyConfig.Modes = { "Open", "Friends" } -- Friends = only Roblox friends of the host may join
PartyConfig.DefaultMode = "Open"

-- The pads sit in a row in front of the spawn. PadOrigin is the centre of the pad for MinPadSize.
PartyConfig.PadOrigin = Vector3.new(-84, 0.5, 45)
PartyConfig.PadSpacing = 24 -- studs between pad centres, along X

function PartyConfig.GetPadPosition(size: number): Vector3
	return PartyConfig.PadOrigin + Vector3.new((size - PartyConfig.MinPadSize) * PartyConfig.PadSpacing, 0, 0)
end

return PartyConfig
