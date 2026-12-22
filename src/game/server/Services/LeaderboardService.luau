--!strict
-- LeaderboardService (Game): the leaderstats shown in Roblox's player list, and the writes for the Lobby's board.
--   leaderstats: "Blocks" (blocks melted) and "Zone" (highest zone unlocked), IntValues refreshed every few seconds.
--   Board: the player's blocks melted go into the MemoryStore sorted map (LeaderboardConfig): key "User_<id>", value = the
--   player's name, sort key = the score. Written every WriteSeconds when it changed, and when the player leaves.
-- MemoryStore calls can fail (rate limits, Studio without API access), so every call is wrapped in pcall.

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)
local DataService = require(script.Parent.DataService)

local LeaderboardService = {}

local lastWritten: { [Player]: number } = {}
local lastWriteAt: { [Player]: number } = {}

local function getMap(): MemoryStoreSortedMap?
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap(LeaderboardConfig.MapName)
	end)
	return if ok then map else nil
end

local function writeScore(player: Player, score: number)
	local map = getMap()
	if not map then
		return
	end
	local ok, err = pcall(function()
		map:SetAsync("User_" .. player.UserId, player.Name, LeaderboardConfig.ExpireSeconds, score)
	end)
	if ok then
		lastWritten[player] = score
		lastWriteAt[player] = os.clock()
	else
		warn(`[LeaderboardService] could not write the board for {player.Name}: {err}`)
	end
end

local function statValue(folder: Folder, name: string): IntValue
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("IntValue") then
		return existing
	end
	local value = Instance.new("IntValue")
	value.Name = name
	value.Parent = folder
	return value
end

local function refresh(player: Player)
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	local folder = player:FindFirstChild("leaderstats")
	if not data or not folder or not folder:IsA("Folder") then
		return
	end
	statValue(folder, "Blocks").Value = math.floor(data.Stats.BlocksMelted)
	statValue(folder, "Zone").Value = math.max(data.HighestZone or 1, 1)
	local score = math.floor(data.Stats.BlocksMelted)
	if score > 0 and score ~= lastWritten[player] and os.clock() - (lastWriteAt[player] or -1e9) >= LeaderboardConfig.WriteSeconds then
		task.spawn(writeScore, player, score)
	end
end

function LeaderboardService.Start()
	DataService.OnPlayerReady(function(player: Player)
		local folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
		refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local data = DataService.GetData(player)
		if data and data.Stats.BlocksMelted > 0 and math.floor(data.Stats.BlocksMelted) ~= lastWritten[player] then
			writeScore(player, math.floor(data.Stats.BlocksMelted))
		end
		lastWritten[player] = nil
		lastWriteAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(LeaderboardConfig.LeaderstatsSeconds)
			for _, player in Players:GetPlayers() do
				refresh(player)
			end
		end
	end)
end

return LeaderboardService
