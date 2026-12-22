--!strict
-- CodesService: the redeem box. Remote function RedeemCode(text) -> (ok, message). The server normalises the text
-- (letters and digits only, upper case), looks it up in CodesConfig (server-only), checks it was not used by this player
-- (data.Codes) or expired, marks it used BEFORE paying out, then gives the reward and saves. Attempts are throttled and
-- too many wrong ones lock the box for a minute, so codes cannot be guessed by hand-feeding the remote.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local CodesConfig = require(script.Parent.Parent.CodesConfig)
local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local EggService = require(script.Parent.EggService)
local Remotes = require(script.Parent.Parent.Remotes)

local CodesService = {}

local lastAttemptAt: { [Player]: number } = {}
local wrongTimes: { [Player]: { number } } = {}
local lockedUntil: { [Player]: number } = {}

local function normalise(text: string): string
	return (string.upper(string.gsub(text, "[^%w]", "")))
end

local function recordWrong(player: Player)
	local now = os.clock()
	local list = wrongTimes[player] or {}
	wrongTimes[player] = list
	table.insert(list, now)
	while #list > 0 and now - list[1] > CodesConfig.WrongWindow do
		table.remove(list, 1)
	end
	if #list >= CodesConfig.MaxWrongPerWindow then
		lockedUntil[player] = now + CodesConfig.LockSeconds
		wrongTimes[player] = {}
	end
end

local function onRedeem(player: Player, text: unknown): (boolean, string)
	if type(text) ~= "string" or #text == 0 or #text > 64 then
		return false, "Type a code first"
	end
	local now = os.clock()
	if lockedUntil[player] and now < lockedUntil[player] then
		return false, `Too many wrong codes. Try again in {math.ceil(lockedUntil[player] - now)} seconds`
	end
	if lastAttemptAt[player] and now - lastAttemptAt[player] < CodesConfig.AttemptCooldown then
		return false, "Slow down a little"
	end
	lastAttemptAt[player] = now
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if not data then
		return false, "Still loading"
	end

	local code = normalise(text)
	local entry = if #code > 0 and #code <= CodesConfig.MaxLength then CodesConfig.Codes[code] else nil
	if not entry or (entry.ExpiresAt and os.time() > entry.ExpiresAt) then
		recordWrong(player)
		return false, if entry then "That code has expired" else "That code does not work"
	end
	if data.Codes[code] then
		return false, "You already used this code"
	end

	data.Codes[code] = true -- used first, so a repeat in the same moment cannot pay twice
	local zone = math.max(data.HighestZone or 1, 1)
	local parts = {}
	if entry.Units then
		local amount = math.floor(entry.Units * EventConfig.RewardUnit(zone))
		CurrencyService.Add(player, amount)
		table.insert(parts, `{amount} Meltwater`)
	end
	if entry.Boost then
		BoostService.Add(player, entry.Boost.Kind, entry.Boost.Multiplier, entry.Boost.Seconds, "Code_" .. code, "Code boost")
		table.insert(parts, `a {entry.Boost.Multiplier}x boost for {entry.Boost.Seconds // 60} minutes`)
	end
	if entry.Eggs then
		local eggId = EggOdds.EggOfZone[zone]
		local given = if eggId then EggService.GiveEgg(player, eggId, entry.Eggs) else 0
		if given > 0 then
			table.insert(parts, `{given} found egg{if given == 1 then "" else "s"}`)
		end
	end
	task.spawn(DataService.SaveNow, player)
	return true, "Code accepted! You got " .. (if #parts > 0 then table.concat(parts, " and ") else "a surprise") .. "."
end

-- Studio only (DebugService): let this player use every code again.
function CodesService.DebugReset(player: Player)
	local data = DataService.GetData(player)
	if data then
		data.Codes = {}
	end
	lockedUntil[player] = nil
	wrongTimes[player] = nil
	lastAttemptAt[player] = nil
end

function CodesService.Start()
	Remotes.Function("RedeemCode").OnServerInvoke = onRedeem
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAttemptAt[player] = nil
		wrongTimes[player] = nil
		lockedUntil[player] = nil
	end)
end

return CodesService
