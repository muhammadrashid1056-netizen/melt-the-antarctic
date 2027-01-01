--!strict
-- DebugService: Studio-only test tools behind the on-screen Debug panel (client DebugController). It never runs in a
-- live game: Start() does nothing unless RunService:IsStudio(). One RemoteFunction, DebugCommand(action, arg), returns
-- a short message for the panel. These change the Studio test save only (zones, Meltwater, backpack), and Reset undoes it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local EventService = require(script.Parent.EventService)
local InventoryService = require(script.Parent.InventoryService)
local MonetizationService = require(script.Parent.MonetizationService)
local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local DailyRewardService = require(script.Parent.DailyRewardService)
local CodesService = require(script.Parent.CodesService)
local TutorialService = require(script.Parent.TutorialService)
local StoryService = require(script.Parent.StoryService)
local QuestService = require(script.Parent.QuestService)
local EggService = require(script.Parent.EggService)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local PetService = require(script.Parent.PetService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneEventService = require(script.Parent.ZoneEventService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EmberConfig = require(ReplicatedStorage.Shared.Config.EmberConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local GrenadeConfig = require(ReplicatedStorage.Shared.Config.GrenadeConfig)
local StormRingConfig = require(ReplicatedStorage.Shared.Config.StormRingConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local GrenadeService = require(script.Parent.GrenadeService)
local ShotService = require(script.Parent.ShotService)
local ToolService = require(script.Parent.ToolService)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local UpgradeService = require(script.Parent.UpgradeService)

local DebugService = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The zone whose field centre is closest (flat) to the player.
local function nearestZone(player: Player): number
	local root = rootOf(player)
	return if root then ZoneConfig.Nearest(root.Position) else 1
end

local function teleportTo(player: Player, position: Vector3)
	local character = player.Character
	if character then
		character:PivotTo(CFrame.new(position))
	end
end

local handlers: { [string]: (Player, unknown) -> string } = {}

-- Unlocks every zone up to N and stands the player on top of that zone's ice.
handlers.Zone = function(player, arg)
	local zoneId = if type(arg) == "number" then math.floor(arg) else 0
	if not ZoneConfig.Zones[zoneId] then
		return "No such zone"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return "Save not loaded yet"
	end
	if (data.HighestZone or 1) < zoneId then
		data.HighestZone = zoneId
		player:SetAttribute("HighestZone", zoneId)
		ZoneAccessService.RefreshWalls(true)
	end
	local zone = ZoneConfig.Get(zoneId)
	teleportTo(player, if zone.Underground then EconomyConfig.BaseDeposits[zoneId] + Vector3.new(0, 5, 0) else Vector3.new(zone.Origin.X, zone.Origin.Y + 7.5, zone.Origin.Z))
	return `In {zone.Name} (zones up to {zoneId} unlocked)`
end

handlers.Event = function(player, arg)
	if type(arg) ~= "string" then
		return "Bad event"
	end
	local zoneId = nearestZone(player)
	local ok, why = EventService.StartEvent(arg, zoneId)
	if ok then
		return `Started {arg} in zone {zoneId}`
	end
	return `Could not start {arg} in zone {zoneId}: {why or "unknown"}`
end

handlers.Cancel = function(_player, _arg)
	EventService.Cancel()
	return "Event cancelled"
end

-- Leaves one block in the zone the player is in, so the next melt finishes the zone (and starts its zone event).
handlers.AlmostMelt = function(player, _arg)
	local zoneId = nearestZone(player)
	local field = ZoneService.GetField(zoneId)
	if field then
		-- An ice structure keeps a slice at one end, a little more than the finale starts at.
		local rise = field.Config.Rise
		if rise then
			-- The castle goes last: first the village, then from its near side.
			local upTo = rise.FromX
			while upTo < field.High.X and field:GetMelted() < FinaleConfig.StartAt - 0.04 do
				field:RemoveShare(Vector3.new(upTo, field.Low.Y, (field.Low.Z + field.High.Z) / 2), 460, function(spot: Vector3): boolean
					return spot.X < upTo
				end)
				upTo += 4
			end
			ZoneService.PublishField(zoneId)
			teleportTo(player, (ZoneConfig.Get(zoneId).OpenAt or ZoneConfig.Get(zoneId).Origin) + Vector3.new(0, 6, 0))
			return `{math.floor(field:GetMelted() * 100)}% destroyed: the finale starts at {math.floor(FinaleConfig.StartAt * 100)}%`
		end
		local keep = field.High.X
		local target = FinaleConfig.StartAt - 0.04
		while keep > field.Low.X and field:GetMelted() < target do
			keep -= 4
			field:RemoveShare(Vector3.new(keep + 2, field.Low.Y, (field.Low.Z + field.High.Z) / 2), 460, function(spot: Vector3): boolean
				return spot.X > keep
			end)
		end
		ZoneService.PublishField(zoneId)
		teleportTo(player, if field.Config.Basin then EconomyConfig.BaseDeposits[zoneId] + Vector3.new(0, 5, 0) else Vector3.new(field.Low.X + 16, field.Low.Y + 6, field.Low.Z - 6))
		return `{math.floor(field:GetMelted() * 100)}% destroyed: the finale starts at {math.floor(FinaleConfig.StartAt * 100)}%`
	end
	local ice = ZoneService.GetIceFolder(zoneId)
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	if not ice or not zoneFolder then
		return "Zone not ready"
	end
	local keep: BasePart? = nil
	for _, block in ice:GetChildren() do
		if block:IsA("BasePart") and (not keep or block.Position.Z < keep.Position.Z) then
			keep = block
		end
	end
	if not keep then
		return "Zone is already melted"
	end
	for _, block in ice:GetChildren() do
		if block ~= keep then
			block:Destroy()
		end
	end
	zoneFolder:SetAttribute("BlocksLeft", 1)
	teleportTo(player, keep.Position + Vector3.new(0, 6, -8))
	return "One block left: melt it to finish the zone"
end

-- Takes the lowest 20 studs out from under an ice structure, to see it come down. "Stumps": leaves a few standing, "Front": only the front half.
handlers.CutBase = function(player, arg)
	local field = ZoneService.GetField(nearestZone(player))
	if not field then
		return "No ice structure here"
	end
	local low, high = field.Low, field.High
	field:RemoveShare(Vector3.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2), 460, function(spot: Vector3): boolean
		if spot.Y > MeltConfig.GetFloor(field.Config, spot) + 20 or (arg == "Front" and spot.Z > (low.Z + high.Z) / 2) then
			return false
		end
		return arg ~= "Stumps" or spot.X % 60 > 12 or spot.Z % 60 > 12
	end)
	return "The foot is gone"
end

handlers.Refreeze = function(player, _arg)
	local zoneId = nearestZone(player)
	ZoneEventService.Refreeze(zoneId)
	ZoneAccessService.RefreshWalls()
	return `Zone {zoneId} refrozen`
end

-- Zone 1 frozen again and the way to the forest closed, to replay the finale. Meltwater, tools and pets stay.
handlers.ReplayShore = function(player, _arg)
	ZoneEventService.Refreeze(1)
	ZoneAccessService.Reset(player)
	teleportTo(player, Vector3.new(0, 6, 64))
	return "Shore refrozen, forest locked again"
end

handlers.Power = function(player, _arg)
	BoostService.Add(player, "MeltPower", 10, 900, "Debug", "Debug power")
	return "Melt power x10 for 15 minutes"
end

-- Every tool and Thermite, to try them. Pressing it again gives back exactly what the player had. While they are lent out,
-- saves keep the player's own tools (DataService.SetSaveView).
local toolsBefore: { [Player]: { Levels: { [string]: number }, Equipped: string, Thermite: boolean?, Upgrades: { [string]: number } } } = {}
handlers.AllTools = function(player, _arg)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return "Save not loaded yet"
	end
	local before = toolsBefore[player]
	if before then
		toolsBefore[player] = nil
		data.Tools.Levels, data.Tools.Equipped = before.Levels, before.Equipped
		data.Gadgets[GrenadeConfig.Id] = before.Thermite :: any
		data.Upgrades.StormReach, data.Upgrades.StormChain = before.Upgrades.StormReach, before.Upgrades.StormChain
		UpgradeService.Publish(player)
	else
		toolsBefore[player] = { Levels = table.clone(data.Tools.Levels), Equipped = data.Tools.Equipped, Thermite = data.Gadgets[GrenadeConfig.Id], Upgrades = table.clone(data.Upgrades) }
		for toolId in ToolConfig.Tools do
			data.Tools.Levels[toolId] = data.Tools.Levels[toolId] or 1
		end
		data.Gadgets[GrenadeConfig.Id] = true
	end
	ToolService.Publish(player)
	GrenadeService.Publish(player)
	return if before then "Your own tools are back" else "All tools and Thermite lent out. Your save keeps your own; press again to give them back"
end

-- The level of every tool while they are lent out, to see the stronger forms. Your own tools never change.
handlers.ToolLevel = function(player, arg)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return "Save not loaded yet"
	end
	if not toolsBefore[player] then
		return "Press All tools first"
	end
	local level = if type(arg) == "number" then math.clamp(math.floor(arg), 1, ToolConfig.MaxLevel) else 1
	for toolId in ToolConfig.Tools do
		data.Tools.Levels[toolId] = level
	end
	ToolService.Publish(player)
	return `All lent tools are level {level} now`
end

-- The Storm Ring's two upgrades at their highest level while tools are lent out; again: none.
handlers.RingUpgrades = function(player, _arg)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data or not toolsBefore[player] then
		return "Press All tools first"
	end
	local most = (data.Upgrades.StormChain or 0) == 0
	for _, id in { "StormReach", "StormChain" } do
		data.Upgrades[id] = if most then UpgradeConfig.Get(id).MaxLevel else 0
	end
	UpgradeService.Publish(player)
	return if most then "Storm Reach and Storm Chain at their highest" else "Storm Reach and Storm Chain at 0"
end

-- Weapons don't wait or overheat (Util/ToolWait); again: they do.
handlers.NoCooldown = function(player, _arg)
	local on = player:GetAttribute("NoCooldown") ~= true
	player:SetAttribute("NoCooldown", if on then true else nil)
	return if on then "No cooldown: weapons don't wait or overheat" else "Weapons have their cooldowns again"
end

-- A lent pet in its next look, which works like your own. Your save doesn't change.
handlers.PetLook = function(player, arg)
	return PetService.DebugLend(player, if type(arg) == "string" and PetConfig.Species[arg] then arg else "DireWolfPup")
end

-- A second star follows each of your stars and joins it, as a friend's would.
handlers.StarPartner = function(player, _arg)
	return if ShotService.TogglePartner(player) then "A second star joins each of yours now" else "Your stars fall alone again"
end

-- Takes the lent Storm Ring away and stands you near the place where it is found. Your own save doesn't change.
handlers.LoseRing = function(player, _arg)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local folder = ZoneService.GetZoneFolder(StormRingConfig.Zone)
	if not data or not folder then
		return "Not loaded yet"
	end
	if not toolsBefore[player] then
		return "Press All tools first"
	end
	data.Tools.Levels[StormRingConfig.Id] = nil
	ToolService.Publish(player)
	folder:SetAttribute("RingShown", true)
	teleportTo(player, StormRingConfig.Place + Vector3.new(-34, 4, -4))
	return "The Storm Ring is in the cavern again: walk up to it"
end

handlers.FillBackpack = function(player, _arg)
	local zoneId = nearestZone(player)
	local added = InventoryService.Add(player, ZoneConfig.Get(zoneId).DropShard, InventoryService.GetSpace(player))
	return `Backpack filled (+{added} shards)`
end

handlers.GrantPasses = function(player, _arg)
	for id in MonetizationConfig.Passes do
		MonetizationService.SetTestPass(player, id, true)
	end
	return "All passes granted for this play session (test)"
end

handlers.ClearPasses = function(player, _arg)
	for id in MonetizationConfig.Passes do
		MonetizationService.SetTestPass(player, id, false)
	end
	return "Test passes removed"
end

-- Runs made-up Robux receipts through the real ProcessReceipt and reports what happened (nothing is kept).
handlers.TestReceipts = function(player, _arg)
	if MonetizationService.HasProduct("BoostMelt") then
		return "BoostMelt already has a real handler; this test only runs while it has none"
	end
	local product = MonetizationConfig.Products.BoostMelt
	local data = DataService.GetData(player)
	if not data then
		return "Save not loaded"
	end
	local oldId = product.ProductId
	local savedReceipts = data.Receipts
	data.Receipts = {}
	product.ProductId = 111
	local calls, fail = 0, false
	MonetizationService.RegisterProduct("BoostMelt", function(_p: Player)
		calls += 1
		return not fail
	end)
	local function receipt(purchaseId: string, productId: number, userId: number?): string
		local decision = MonetizationService.ProcessReceipt({ PlayerId = userId or player.UserId, PurchaseId = purchaseId, ProductId = productId, CurrencySpent = 49 })
		return `{decision.Name} (handler calls {calls})`
	end
	local lines = {}
	table.insert(lines, "first: " .. receipt("A1", 111))
	table.insert(lines, "same id again: " .. receipt("A1", 111))
	table.insert(lines, "new id: " .. receipt("A2", 111))
	table.insert(lines, "unknown product: " .. receipt("A3", 999))
	fail = true
	table.insert(lines, "handler says no: " .. receipt("A4", 111))
	fail = false
	table.insert(lines, "retry after no: " .. receipt("A4", 111))
	table.insert(lines, "player gone: " .. receipt("A5", 111, 12345))
	table.insert(lines, "saved ids: " .. table.concat(data.Receipts, ","))
	data.Receipts = savedReceipts
	product.ProductId = oldId
	MonetizationService.UnregisterProduct("BoostMelt")
	return table.concat(lines, "\n")
end

handlers.PaidEggs = function(player, arg)
	EggService.DebugSetPaidRestricted(player, arg == "restricted")
	return `Paid eggs now {if arg == "restricted" then "restricted" else "allowed"} for you (until you rejoin)`
end

-- The story: "Info", "Skip", "Next" (each press the next scene) or a scene id. A scene played here changes no save.
local nextScene = 1
-- C4 begins with the giant's own finale: the shore freezes again, and this giant comes free in the next moment.
local function watchFreed(player: Player, giant: StoryConfig.Giant): string
	local field = ZoneService.GetField(BeastConfig.Zone)
	if not field then
		return "No ice here"
	elseif StoryService.IsBusy() then
		return "Another scene is playing"
	end
	ZoneEventService.Refreeze(BeastConfig.Zone)
	ZoneAccessService.Reset(player)
	teleportTo(player, Vector3.new(0, 6, 92))
	StoryService.DebugArm()
	local part = if giant == "Borrin" then 1 else 2
	local middle = (field.Low + field.High) / 2
	local z = field.Low.Z
	while z < field.High.Z and field:GetPartMelted(part) < FinaleConfig.StartAt + 0.02 do
		field:RemoveShare(Vector3.new(middle.X, field.Low.Y, z), 460, function(spot: Vector3): boolean
			return spot.Z < z and (if part == 1 then spot.X < BeastConfig.SplitX else spot.X > BeastConfig.SplitX)
		end)
		z += 4
	end
	ZoneService.PublishField(BeastConfig.Zone)
	return `The shore froze again, {giant} breaks free now (forest locked)`
end

handlers.Story = function(player, arg)
	local id, giant = string.match(if type(arg) == "string" then arg else "", "^(%w+):(%w+)$")
	if id == EmberConfig.Id and giant then
		return watchFreed(player, giant :: StoryConfig.Giant)
	end
	if arg == "Skip" then
		return StoryService.DebugSkip(player)
	elseif arg == "Next" then
		local sceneId = StoryConfig.Order[nextScene]
		nextScene = nextScene % #StoryConfig.Order + 1
		return if sceneId == EmberConfig.Id then watchFreed(player, StoryService.GetGiant()) else StoryService.DebugPlay(sceneId)
	elseif type(arg) == "string" and arg ~= "Info" then
		return StoryService.DebugPlay(arg)
	end
	return StoryService.DebugInfo(player)
end

-- Adds work to the stats the quests count (blocks +100, shards sold +150, events +1, eggs +1, earned = minutes of income).
handlers.QuestProgress = function(player, _arg)
	local data = DataService.GetData(player)
	if not data then
		return "Save not loaded"
	end
	data.Stats.BlocksMelted += 100
	data.Stats.ShardsSold += 150
	data.Stats.EventsJoined += 1
	data.Stats.EggsHatched += 1
	data.Stats.MeltwaterEarned += math.floor(60 * 40 * 1 * EventConfig.RewardUnit(math.max(data.HighestZone, 1)))
	return "Quest stats raised: +100 blocks, +150 shards sold, +1 event, +1 egg, +60 minutes of income"
end

handlers.DailyShift = function(_player, arg)
	local days = if type(arg) == "number" then arg else 1
	DailyRewardService.DebugShiftDays(days)
	QuestService.Refresh()
	return `Clock moved {days} day(s) forward (until RESET SAVE or the server stops)`
end

handlers.PlaytimeSkip = function(player, arg)
	local minutes = if type(arg) == "number" then arg else 5
	DailyRewardService.DebugAddPlaytime(player, minutes)
	return `{minutes} minutes added to this visit`
end

handlers.Reset = function(player, _arg)
	ZoneAccessService.Reset(player)
	CurrencyService.Spend(player, CurrencyService.Get(player))
	InventoryService.TakeAll(player)
	BoostService.RemoveSource("Debug")
	for _, product in MonetizationConfig.Products do
		if product.Boost then
			BoostService.RemoveSource(MonetizationConfig.PaidBoostSourcePrefix .. product.Boost.Kind)
		end
	end
	local resetData = DataService.GetData(player)
	if resetData then
		resetData.PaidBoosts = {}
		for stat in resetData.Stats do
			(resetData.Stats :: any)[stat] = 0
		end
		DailyRewardService.DebugReset(player)
		QuestService.DebugReset(player)
		CodesService.DebugReset(player)
		TutorialService.DebugReset(player)
		StoryService.DebugReset(player)
		PetService.DebugClear(player)
		EggService.DebugClearEggs(player)
	end
	for id in MonetizationConfig.Passes do
		MonetizationService.SetTestPass(player, id, false)
	end
	EventService.Cancel()
	teleportTo(player, Vector3.new(0, 6, 64))
	return "Save reset: Zone 1, 0 Meltwater, empty backpack"
end

function DebugService.Start()
	if not RunService:IsStudio() then
		return
	end
	DataService.SetSaveView(function(player, data)
		local before = toolsBefore[player]
		if not before then
			return data
		end
		local own = table.clone(data)
		own.Tools = { Levels = before.Levels, Equipped = before.Equipped }
		own.Upgrades = table.clone(data.Upgrades)
		own.Upgrades.StormReach, own.Upgrades.StormChain = before.Upgrades.StormReach, before.Upgrades.StormChain
		own.Gadgets = table.clone(data.Gadgets)
		own.Gadgets[GrenadeConfig.Id] = before.Thermite :: any
		return own
	end)
	Remotes.Function("DebugCommand").OnServerInvoke = function(player: Player, action: unknown, arg: unknown): string
		if type(action) ~= "string" then
			return "Bad command"
		end
		local handler = handlers[action]
		if not handler then
			return "Unknown command"
		end
		local ok, result = pcall(handler, player, arg)
		return if ok then result else `Error: {result}`
	end
end

return DebugService
