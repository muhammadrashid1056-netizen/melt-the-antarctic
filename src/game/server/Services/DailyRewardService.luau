--!strict
-- DailyRewardService: the daily login streak and the playtime gifts (DailyRewardConfig).
--   data.Daily = { LastClaimDay, Streak } is saved. Playtime is counted in memory from when the player's data is ready.
-- Replicated on the Folder Player.RewardData (attributes, the Player's own attribute budget is full):
--   DailyReady (bool), DailyDay (1 to 7: the day of the gift on offer), Streak (the streak the claim would reach),
--   PlayStart (server time the visit started), PlaytimeClaimed (bitmask of claimed playtime gifts).
-- Remote functions (the server decides everything): ClaimDaily() and ClaimPlaytime(index) -> (ok, message).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local Remotes = require(script.Parent.Parent.Remotes)

local DailyRewardService = {}

local SECONDS_PER_DAY = 86400

local playStart: { [Player]: number } = {} -- workspace:GetServerTimeNow() when the visit started
local claimedMask: { [Player]: number } = {}
local lastClaimAt: { [Player]: number } = {}
local dayOffset = 0 -- Studio only: pretend it is this many days later (DebugService)

local function today(): number
	return (os.time() + dayOffset * SECONDS_PER_DAY) // SECONDS_PER_DAY
end

local function folderOf(player: Player): Folder
	local existing = player:FindFirstChild("RewardData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "RewardData"
	folder.Parent = player
	return folder
end

-- The streak a claim today would reach: one more than yesterday's, or 1 after a gap.
local function nextStreak(data: any): number
	local daily = data.Daily
	if daily.LastClaimDay == today() - 1 then
		return daily.Streak + 1
	end
	return 1
end

local function publish(player: Player)
	local data = DataService.GetData(player)
	if not data then
		return
	end
	local folder = folderOf(player)
	local streak = nextStreak(data)
	folder:SetAttribute("DailyReady", data.Daily.LastClaimDay < today())
	folder:SetAttribute("Streak", if data.Daily.LastClaimDay == today() then data.Daily.Streak else streak)
	folder:SetAttribute("DailyDay", DailyRewardConfig.DayOfStreak(if data.Daily.LastClaimDay == today() then data.Daily.Streak else streak))
	folder:SetAttribute("PlayStart", playStart[player] or 0)
	folder:SetAttribute("PlaytimeClaimed", claimedMask[player] or 0)
end

-- A player's highest zone decides how much a reward unit is worth.
local function unitValue(data: any): number
	return EventConfig.RewardUnit(math.max(data.HighestZone or 1, 1))
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if lastClaimAt[player] and now - lastClaimAt[player] < DailyRewardConfig.ClaimCooldown then
		return true
	end
	lastClaimAt[player] = now
	return false
end

local function onClaimDaily(player: Player): (boolean, string?)
	if throttled(player) then
		return false, "Too fast"
	end
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if not data then
		return false, "Still loading"
	end
	if data.Daily.LastClaimDay >= today() then
		return false, "Already claimed today. Come back tomorrow!"
	end
	local streak = nextStreak(data)
	local gift = DailyRewardConfig.Days[DailyRewardConfig.DayOfStreak(streak)]
	local meltwater = gift.Units * unitValue(data)
	local vip = MonetizationService.OwnsPass(player, "VIP")
	if vip then
		meltwater *= DailyRewardConfig.VipMultiplier
	end
	data.Daily.LastClaimDay = today()
	data.Daily.Streak = streak
	CurrencyService.Add(player, meltwater)
	if gift.BoostKind and gift.BoostMultiplier and gift.BoostSeconds then
		BoostService.Add(player, gift.BoostKind, gift.BoostMultiplier, gift.BoostSeconds, "DailyGift", "Daily gift")
	end
	task.spawn(DataService.SaveNow, player)
	publish(player)
	return true, `Day {streak} gift: {math.floor(meltwater)} Meltwater{if vip then " (VIP x2)" else ""}{if gift.BoostSeconds then " and a boost" else ""}!`
end

local function onClaimPlaytime(player: Player, index: unknown): (boolean, string?)
	if type(index) ~= "number" or index ~= math.floor(index) or index < 1 or index > #DailyRewardConfig.Playtime then
		return false, "Unknown gift"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	local start = playStart[player]
	if not data or not start then
		return false, "Still loading"
	end
	local gift = DailyRewardConfig.Playtime[index]
	local bit = 2 ^ (index - 1)
	local mask = claimedMask[player] or 0
	if (mask // bit) % 2 == 1 then
		return false, "Already claimed"
	end
	if workspace:GetServerTimeNow() - start < gift.Minutes * 60 then
		return false, "Not yet. Keep playing!"
	end
	claimedMask[player] = mask + bit
	local meltwater = gift.Units * unitValue(data)
	CurrencyService.Add(player, meltwater)
	publish(player)
	return true, `Playtime gift: {math.floor(meltwater)} Meltwater!`
end

-- The current UTC day number (moved by the Studio clock shift). Other services use it so one debug shift moves everything.
function DailyRewardService.Today(): number
	return today()
end

-- Studio only (DebugService): move the clock or the visit time to try the rewards.
function DailyRewardService.DebugShiftDays(days: number)
	dayOffset += days
	for _, player in Players:GetPlayers() do
		publish(player)
	end
end

function DailyRewardService.DebugAddPlaytime(player: Player, minutes: number)
	if playStart[player] then
		playStart[player] -= minutes * 60
		publish(player)
	end
end

function DailyRewardService.DebugReset(player: Player)
	dayOffset = 0
	claimedMask[player] = 0
	local data = DataService.GetData(player)
	if data then
		data.Daily = { LastClaimDay = 0, Streak = 0 }
	end
	playStart[player] = workspace:GetServerTimeNow()
	publish(player)
end

function DailyRewardService.Start()
	Remotes.Function("ClaimDaily").OnServerInvoke = onClaimDaily
	Remotes.Function("ClaimPlaytime").OnServerInvoke = onClaimPlaytime
	DataService.OnPlayerReady(function(player: Player)
		playStart[player] = workspace:GetServerTimeNow()
		claimedMask[player] = 0
		publish(player)
	end)
	MonetizationService.OnPassChanged(function(player: Player, passId: string)
		if passId == "VIP" then
			publish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		playStart[player] = nil
		claimedMask[player] = nil
		lastClaimAt[player] = nil
	end)
	-- The day can roll over while someone is playing: refresh now and then.
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in Players:GetPlayers() do
				if playStart[player] then
					publish(player)
				end
			end
		end
	end)
end

return DailyRewardService
