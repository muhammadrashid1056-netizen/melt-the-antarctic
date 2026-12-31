--!strict
-- BoostService: timed multipliers, per player or for the whole server.
--
--   BoostService.Add(target, kind, multiplier, seconds, source, label?) -> boostId?
--       target is a Player or "Server" (everyone, including players who join later). The same source and kind on
--       the same target replaces itself (the stronger multiplier, the longer end), so repeats don't stack. Different
--       sources multiply, up to BoostConfig.MaxMultiplier.
--   BoostService.GetMultiplier(player, kind) -> number   1 when nothing is active. Other services call this.
--   BoostService.Extend(player, seconds)   the player's own boosts last longer.
--   BoostService.RemoveSource(source)   ends every boost from that source (an event that ended early).
--   BoostService.OnChanged(callback(player))   runs after a player's boosts changed or one expired.
--
-- Replicated on Folder Player.BoostData, for the HUD (the Player's own attributes are nearly full): for each kind
-- K, attribute K = the multiplier now, and K_EndsAt = server time (workspace:GetServerTimeNow()) when the last
-- active boost of that kind ends (0 when none). Boosts are not saved: they end when a player leaves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostConfig = require(ReplicatedStorage.Shared.Config.BoostConfig)

local BoostService = {}

type Boost = {
	Id: number,
	Kind: string,
	Multiplier: number,
	EndsAt: number, -- workspace:GetServerTimeNow()
	Source: string,
	Label: string,
}

local nextId = 1
local playerBoosts: { [Player]: { Boost } } = {}
local serverBoosts: { Boost } = {}
local callbacks: { (Player) -> () } = {}

local function folderOf(player: Player): Folder
	local existing = player:FindFirstChild("BoostData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "BoostData"
	folder.Parent = player
	return folder
end

local function activeBoosts(player: Player, now: number): { Boost }
	local list: { Boost } = {}
	for _, boost in serverBoosts do
		if boost.EndsAt > now then
			table.insert(list, boost)
		end
	end
	for _, boost in playerBoosts[player] or {} do
		if boost.EndsAt > now then
			table.insert(list, boost)
		end
	end
	return list
end

local function multiplierOf(list: { Boost }, kind: string): (number, number)
	local product, endsAt = 1, 0
	for _, boost in list do
		if boost.Kind == kind then
			product *= boost.Multiplier
			endsAt = math.max(endsAt, boost.EndsAt)
		end
	end
	return math.min(product, BoostConfig.MaxMultiplier), endsAt
end

local function publish(player: Player)
	if not player.Parent then
		return
	end
	local now = workspace:GetServerTimeNow()
	local list = activeBoosts(player, now)
	local folder = folderOf(player)
	for kind in BoostConfig.Kinds do
		local multiplier, endsAt = multiplierOf(list, kind)
		folder:SetAttribute(kind, multiplier)
		folder:SetAttribute(kind .. "_EndsAt", endsAt)
	end
	for _, callback in callbacks do
		task.spawn(callback, player)
	end
end

local function publishAll()
	for _, player in Players:GetPlayers() do
		publish(player)
	end
end

-- Drops expired boosts; returns true if anything expired.
local function prune(list: { Boost }, now: number): boolean
	local changed = false
	for index = #list, 1, -1 do
		if list[index].EndsAt <= now then
			table.remove(list, index)
			changed = true
		end
	end
	return changed
end

-- Public API ----------------------------------------------------------------

function BoostService.Add(target: Player | string, kind: string, multiplier: number, seconds: number, source: string, label: string?): number?
	if not BoostConfig.Kinds[kind] or multiplier ~= multiplier or multiplier <= 1 or seconds ~= seconds or seconds <= 0 then
		return nil
	end
	local list: { Boost }
	if typeof(target) == "Instance" then
		local player = target :: Player
		if not player.Parent then
			return nil
		end
		list = playerBoosts[player] or {}
		playerBoosts[player] = list
	elseif target == "Server" then
		list = serverBoosts
	else
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local endsAt = now + math.min(seconds, BoostConfig.MaxSeconds)
	local existing: Boost? = nil
	for _, boost in list do
		if boost.Kind == kind and boost.Source == source then
			existing = boost
			break
		end
	end
	local boost: Boost
	if existing then
		existing.Multiplier = math.max(existing.Multiplier, multiplier)
		existing.EndsAt = math.max(existing.EndsAt, endsAt)
		existing.Label = label or existing.Label
		boost = existing
	else
		boost = { Id = nextId, Kind = kind, Multiplier = multiplier, EndsAt = endsAt, Source = source, Label = label or source }
		nextId += 1
		table.insert(list, boost)
	end
	if typeof(target) == "Instance" then
		publish(target :: Player)
	else
		publishAll()
	end
	return boost.Id
end

function BoostService.GetMultiplier(player: Player, kind: string): number
	local product = multiplierOf(activeBoosts(player, workspace:GetServerTimeNow()), kind)
	return product
end

-- Gives the player's own boosts more time (a story scene they had to watch).
function BoostService.Extend(player: Player, seconds: number)
	local list = playerBoosts[player]
	if not list or #list == 0 or seconds <= 0 then
		return
	end
	for _, boost in list do
		boost.EndsAt += seconds
	end
	publish(player)
end

function BoostService.RemoveSource(source: string)
	local changed = false
	for index = #serverBoosts, 1, -1 do
		if serverBoosts[index].Source == source then
			table.remove(serverBoosts, index)
			changed = true
		end
	end
	for player, list in playerBoosts do
		local playerChanged = false
		for index = #list, 1, -1 do
			if list[index].Source == source then
				table.remove(list, index)
				playerChanged = true
			end
		end
		if playerChanged then
			publish(player)
		end
	end
	if changed then
		publishAll()
	end
end

function BoostService.OnChanged(callback: (Player) -> ())
	table.insert(callbacks, callback)
end

function BoostService.Start()
	Players.PlayerAdded:Connect(function(player)
		publish(player)
	end)
	for _, player in Players:GetPlayers() do
		publish(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		playerBoosts[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(BoostConfig.ExpiryTick)
			local now = workspace:GetServerTimeNow()
			if prune(serverBoosts, now) then
				publishAll()
			end
			for player, list in playerBoosts do
				if prune(list, now) then
					publish(player)
				end
			end
		end
	end)
end

return BoostService
