--!strict
-- Shared game-wide settings, readable by both server and client in Lobby and Game.

local GameInfo = {
	Name = "Melt The Antarctic", -- working title
	Version = "0.1.0",
	MaxPartySize = 8,
	NextUpdate = "Coming soon", -- shown in the Lobby as "Next update: ...". Write a date here, e.g. "January 15"
	-- The two places of the one experience (not secret). Teleports between them use these.
	PlaceIds = {
		Lobby = 120986511428667,
		Game = 102475549987287,
	},
}

return GameInfo
