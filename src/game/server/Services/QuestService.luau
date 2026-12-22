--!strict
-- QuestService: daily and weekly quests (QuestConfig). A quest counts a saved stat from when it was handed out
-- (QuestState.Base), so most quests need no hooks: it reads data.Stats. data.Quests holds the current quests and claim flags.
-- Replicated on the Folder Player.QuestData: attributes D1..D3 and W1..W2 as "<id>|<progress>|<target>|<claimed 0/1>|<reward>",
-- and DailyEndsAt / WeeklyEndsAt (os.time() epoch). Remote function ClaimQuest(id) -> (ok, message); the server checks it all.
-- Days and weeks are UTC (DailyRewardService.Today, so the Studio clock shift moves quests too).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DailyRewardService = require(script.Parent.DailyRewardService)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData
type QuestState = DataConfig.QuestState

local QuestService = {}

local SECONDS_PER_DAY = 86400

local lastClaimAt: { [Player]: number } = {}
local lastPublished: { [Player]: { [string]: string | number } } = {}

local function folderOf(player: Player): Folder
	local existing = player:FindFirstChild("QuestData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "QuestData"
	folder.Parent = player
	return folder
end

local function statOf(data: PlayerData, stat: string): number
	local value = (data.Stats :: any)[stat]
	return if type(value) == "number" then value else 0
end

-- Picks `count` quests from the pool in an order fixed by the seed, so a period always hands out the same ones.
local function pick(pool: { QuestConfig.Quest }, count: number, seed: number): { QuestConfig.Quest }
	local random = Random.new(seed)
	local copy = table.clone(pool)
	local chosen = {}
	for _ = 1, math.min(count, #copy) do
		table.insert(chosen, table.remove(copy, random:NextInteger(1, #copy)) :: QuestConfig.Quest)
	end
	return chosen
end

local function handOut(data: PlayerData, quests: { QuestConfig.Quest }): { QuestState }
	local unit = EventConfig.RewardUnit(math.max(data.HighestZone or 1, 1))
	local list: { QuestState } = {}
	for _, quest in quests do
		table.insert(list, {
			Id = quest.Id,
			Base = statOf(data, quest.Stat),
			Target = math.max(1, math.floor(if quest.InMinutes then quest.Target * EventConfig.RewardUnitsPerMinute * unit else quest.Target)),
			Reward = math.floor(quest.Units * unit),
			Claimed = false,
		})
	end
	return list
end

-- Hands out new quests when the day or week has changed. Returns true if anything changed.
local function rollover(data: PlayerData): boolean
	local day = DailyRewardService.Today()
	local week = QuestConfig.WeekOfDay(day)
	local changed = false
	if data.Quests.Day ~= day then
		data.Quests.Day = day
		data.Quests.Daily = handOut(data, pick(QuestConfig.Daily, QuestConfig.DailyCount, day))
		changed = true
	end
	if data.Quests.Week ~= week then
		data.Quests.Week = week
		data.Quests.Weekly = handOut(data, pick(QuestConfig.Weekly, QuestConfig.WeeklyCount, week + 100000))
		changed = true
	end
	return changed
end

local function publish(player: Player, data: PlayerData)
	local folder = folderOf(player)
	local last = lastPublished[player] or {}
	lastPublished[player] = last
	local function set(name: string, value: string | number)
		if last[name] ~= value then
			last[name] = value
			folder:SetAttribute(name, value)
		end
	end
	local function slot(prefix: string, list: { QuestState })
		for index = 1, 3 do
			local state = list[index]
			if state then
				local quest = QuestConfig.Find(state.Id)
				local progress = if quest then math.min(math.max(statOf(data, quest.Stat) - state.Base, 0), state.Target) else 0
				set(`{prefix}{index}`, `{state.Id}|{math.floor(progress)}|{state.Target}|{if state.Claimed then 1 else 0}|{state.Reward}`)
			else
				set(`{prefix}{index}`, "")
			end
		end
	end
	slot("D", data.Quests.Daily)
	slot("W", data.Quests.Weekly)
	local day = data.Quests.Day
	set("DailyEndsAt", (day + 1) * SECONDS_PER_DAY)
	set("WeeklyEndsAt", (QuestConfig.WeekOfDay(day) * 7 - 3 + 7) * SECONDS_PER_DAY)
end

local function onClaim(player: Player, id: unknown): (boolean, string?)
	if type(id) ~= "string" then
		return false, "Unknown quest"
	end
	local now = os.clock()
	if lastClaimAt[player] and now - lastClaimAt[player] < QuestConfig.ClaimCooldown then
		return false, "Too fast"
	end
	lastClaimAt[player] = now
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if not data then
		return false, "Still loading"
	end
	rollover(data)
	local state: QuestState? = nil
	for _, list in { data.Quests.Daily, data.Quests.Weekly } do
		for _, candidate in list do
			if candidate.Id == id then
				state = candidate
			end
		end
	end
	local quest = QuestConfig.Find(id)
	if not state or not quest then
		return false, "Unknown quest"
	end
	if state.Claimed then
		return false, "Already claimed"
	end
	if statOf(data, quest.Stat) - state.Base < state.Target then
		return false, "Not finished yet"
	end
	state.Claimed = true
	CurrencyService.Add(player, state.Reward)
	task.spawn(DataService.SaveNow, player)
	publish(player, data)
	return true, `Quest done: {quest.Text}! +{state.Reward} Meltwater`
end

-- Studio only: hand out the quests again right now (after a clock shift).
function QuestService.Refresh()
	for _, player in Players:GetPlayers() do
		local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
		if data then
			rollover(data)
			publish(player, data)
		end
	end
end

-- Studio only (DebugService): reset this player's quests and let the stats count as done work.
function QuestService.DebugReset(player: Player)
	local data = DataService.GetData(player)
	if data then
		data.Quests = { Day = 0, Week = -1, Daily = {}, Weekly = {} }
		rollover(data)
		publish(player, data)
	end
end

function QuestService.Start()
	Remotes.Function("ClaimQuest").OnServerInvoke = onClaim
	DataService.OnPlayerReady(function(player: Player, data: PlayerData)
		rollover(data)
		publish(player, data)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastClaimAt[player] = nil
		lastPublished[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
				if data then
					rollover(data)
					publish(player, data)
				end
			end
		end
	end)
end

return QuestService
