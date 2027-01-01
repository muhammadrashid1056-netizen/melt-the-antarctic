--!strict
-- RefreezeService: the rebirth. Resets Meltwater, tools and zone unlocks (upgrades are kept) in
-- exchange for a permanent sell boost (EconomyConfig.GetSellBoost).
--
-- Remote: Refreeze(action) -> ok, message   RemoteFunction
--   "request"  checks the player may refreeze and opens a confirm window (EconomyConfig.RefreezeConfirmWindow)
--   "confirm"  inside that window, does the refreeze
-- The two steps are checked on the server, so a stray or scripted call can't refreeze by itself.
-- Player attribute (replicated): Refreezes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local StoryService = require(script.Parent.StoryService)
local ToolService = require(script.Parent.ToolService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneEventService = require(script.Parent.ZoneEventService)
local LoadAheadService = require(script.Parent.LoadAheadService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local RefreezeService = {}

local pendingUntil: { [Player]: number } = {}
local busy: { [Player]: boolean } = {}

local function sendToSpawn(player: Player)
	local character = player.Character
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation")
	if character and spawn then
		character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
		LoadAheadService.Zone(player, 1)
		LoadAheadService.Zone(player, 2)
	end
end

local function check(player: Player): (boolean, string?)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return false, "Still loading"
	end
	if ZoneAccessService.GetHighestZone(player) < EconomyConfig.RefreezeMinZone then
		local zone = ZoneConfig.Zones[EconomyConfig.RefreezeMinZone]
		return false, `Unlock {if zone then zone.Name else "the next zone"} to refreeze`
	end
	return true, nil
end

local function onRefreeze(player: Player, action: unknown): (boolean, string?)
	if action ~= "request" and action ~= "confirm" then
		return false, "Unknown action"
	end
	if busy[player] then
		return false, "Working on it"
	end
	local ok, why = check(player)
	if not ok then
		pendingUntil[player] = nil
		return false, why
	end

	local now = os.clock()
	if action == "request" then
		pendingUntil[player] = now + EconomyConfig.RefreezeConfirmWindow
		return true, nil
	end

	-- confirm
	local until_ = pendingUntil[player]
	pendingUntil[player] = nil
	if not until_ or now > until_ then
		return false, "Confirmation expired. Start again."
	end

	busy[player] = true
	local data = DataService.GetData(player)
	if data then
		data.Refreezes += 1
		CurrencyService.Spend(player, CurrencyService.Get(player)) -- back to 0 Meltwater
		ToolService.Reset(player)
		-- Thawed zones freeze again, or there would be nothing to melt on the way back.
		for zoneId in ZoneConfig.Zones do
			if ZoneService.IsThawed(zoneId) then
				ZoneEventService.Refreeze(zoneId)
			end
		end
		ZoneAccessService.Reset(player)
		StoryService.Reset(player) -- a new expedition
		player:SetAttribute("Refreezes", data.Refreezes)
		sendToSpawn(player)
		task.spawn(function()
			DataService.SaveNow(player) -- a rebirth is saved straight away
			busy[player] = nil
		end)
		return true, `Refrozen! Your sell boost is now x{EconomyConfig.GetSellBoost(data.Refreezes)}`
	end
	busy[player] = nil
	return false, "Still loading"
end

function RefreezeService.Start()
	Remotes.Function("Refreeze").OnServerInvoke = onRefreeze

	DataService.OnPlayerReady(function(player, data)
		player:SetAttribute("Refreezes", data.Refreezes)
	end)

	Players.PlayerRemoving:Connect(function(player)
		pendingUntil[player] = nil
		busy[player] = nil
	end)
end

return RefreezeService
