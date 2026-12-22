--!strict
-- The "recent top melters" board. The Game writes each player's total melted blocks to a MemoryStore sorted map (shared by
-- both places and all servers); the Lobby reads the top few and shows them on a board. An entry lives a week after the
-- player's last write, so it is a board of recent players. The global all-time board (OrderedDataStore, Friends and Global
-- tabs) needs a published game and waits for milestone 9.

local LeaderboardConfig = {}

LeaderboardConfig.MapName = "TopMelters_v1"
LeaderboardConfig.Entries = 10 -- rows shown
LeaderboardConfig.WriteSeconds = 60 -- the Game writes a player's score at most this often (and when they leave)
LeaderboardConfig.ReadSeconds = 30 -- the Lobby refreshes the board this often
LeaderboardConfig.ExpireSeconds = 7 * 86400
LeaderboardConfig.LeaderstatsSeconds = 2 -- how often the Game refreshes the leaderstats numbers

-- Where the board stands in the Lobby (code-built, placeholder looks).
LeaderboardConfig.BoardPosition = Vector3.new(45, 9, -30)
LeaderboardConfig.BoardSize = Vector3.new(22, 16, 1)

return LeaderboardConfig
