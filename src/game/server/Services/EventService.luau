--!strict
-- EventService: the event framework (milestone 7). It owns the scheduler, the one-event-at-a-time rule, the start
-- and end hooks, the reward helpers and the replicated event state. The events themselves are separate modules that
-- register here (EventService.Register) as they are built; only registered events are ever rolled.
--
-- Scheduler: every EventConfig.MinGapSeconds to MaxGapSeconds, in the zone where most players are, roll one
-- weighted event (Kind "Random" or "Hazard"), never the same one twice in a row, never while another event runs,
-- while a zone is resetting, or when nobody has loaded in. Zone events (creature thaw, Yeti abduction) are started
-- by ZoneEventService through EventService.StartEvent.
--
-- An event implementation is { Start = (ctx) -> (), Stop = (ctx, result) -> () }. The context gives it the zone,
-- the party-scaled duration, the players, Finish(result, text) to end early, and the reward helpers. Stop always
-- runs once, whether the event timed out, finished early or was cancelled, and must clean up everything it made.
--
-- Replication: Folder ReplicatedStorage.EventState (attributes Active, EventId, ZoneId, StartedAt, EndsAt in
-- server time, optional Spot = Vector3; the name and goal come from EventConfig by EventId, attribute strings are limited to 50 characters)
-- for late joiners, and the Remotes EventStarted(id, name, goal, zoneId, endsAt) and
-- EventEnded(id, result, text) for the banner. Notice(text) tells one player about a reward.
-- Studio only: the ForceEvent(eventId, zoneId?) RemoteFunction starts any registered event on demand.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local EggService = require(script.Parent.EggService)
local InventoryService = require(script.Parent.InventoryService)
local ZoneService = require(script.Parent.ZoneService)
local EventTypes = require(script.Parent.Events.EventTypes)
local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local Remotes = require(script.Parent.Parent.Remotes)

local EventService = {}

export type Context = EventTypes.Context
export type Implementation = EventTypes.Implementation

type Running = {
	Id: string,
	Context: Context,
	Implementation: Implementation,
	Token: number,
	Finished: boolean,
}

local implementations: { [string]: Implementation } = {}
local current: Running? = nil
local lastEventId: string? = nil
local nextRollAt = 0
local tokenCounter = 0
local held = false -- a story scene is playing
local random = Random.new()

local stateFolder: Folder
local startedRemote: RemoteEvent
local endedRemote: RemoteEvent
local noticeRemote: RemoteEvent

local function connectedPlayers(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Presence == Enum.PlayerPresence.Connected and DataService.IsReady(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function nearestZoneTo(position: Vector3): number
	return ZoneConfig.Nearest(position)
end

-- The zone with the most players (ties go to the lower zone), or nil when nobody is in the world.
local function busiestZone(): number?
	local counts: { [number]: number } = {}
	local any = false
	for _, player in connectedPlayers() do
		local root = rootOf(player)
		if root then
			local zoneId = nearestZoneTo(root.Position)
			counts[zoneId] = (counts[zoneId] or 0) + 1
			any = true
		end
	end
	if not any then
		return nil
	end
	local best, bestCount = 1, 0
	for zoneId = 1, #ZoneConfig.Zones do
		local count = counts[zoneId] or 0
		if count > bestCount then
			best, bestCount = zoneId, count
		end
	end
	return best
end

local function anyZoneResetting(): boolean
	-- Required here, not at the top: ZoneEventService will require EventService to run the zone events.
	local ZoneEventService = require(script.Parent.ZoneEventService)
	for zoneId in ZoneConfig.Zones do
		if ZoneEventService.IsResetting(zoneId) then
			return true
		end
	end
	return false
end

local function setState(running: Running?)
	if running then
		stateFolder:SetAttribute("Active", true)
		stateFolder:SetAttribute("EventId", running.Id)
		stateFolder:SetAttribute("ZoneId", running.Context.ZoneId)
		stateFolder:SetAttribute("StartedAt", running.Context.EndsAt - running.Context.Seconds)
		stateFolder:SetAttribute("EndsAt", running.Context.EndsAt)
	else
		stateFolder:SetAttribute("Active", false)
		stateFolder:SetAttribute("EventId", "")
		stateFolder:SetAttribute("Spot", nil)
	end
end

local function finish(running: Running, result: string, text: string?)
	if running.Finished or current ~= running then
		return
	end
	running.Finished = true
	local ok, err = pcall(running.Implementation.Stop, running.Context, result)
	if not ok then
		warn(`[EventService] {running.Id} Stop failed: {err}`)
	end
	current = nil
	lastEventId = running.Id
	nextRollAt = os.clock() + EventConfig.RollGap(random)
	setState(nil)
	endedRemote:FireAllClients(running.Id, result, text or "")
end

local function makeContext(eventId: string, zoneId: number, seconds: number): Context
	local source = "event:" .. eventId
	local context: Context
	-- A player counts as having joined the event (quests) once, when they first get a reward from it.
	local joined: { [Player]: boolean } = {}
	local function markJoined(player: Player)
		if not joined[player] then
			joined[player] = true
			local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
			if data then
				data.Stats.EventsJoined += 1
			end
		end
	end
	context = {
		EventId = eventId,
		ZoneId = zoneId,
		Seconds = seconds,
		EndsAt = workspace:GetServerTimeNow() + seconds,
		PartySize = ZoneService.GetPartySize(),
		GetPlayers = connectedPlayers,
		SetSpot = function(position: Vector3?)
			if current and current.Id == eventId then
				stateFolder:SetAttribute("Spot", position)
			end
		end,
		Finish = function(result: string, text: string?)
			local running = current
			if running and running.Id == eventId then
				finish(running, result, text)
			end
		end,
		Notice = function(player: Player, text: string)
			noticeRemote:FireClient(player, text)
		end,
		GiveMeltwater = function(player: Player, blocks: number): number
			local amount = math.floor(EventConfig.RewardUnit(zoneId) * blocks)
			if amount > 0 and DataService.IsReady(player) then
				CurrencyService.Add(player, amount)
				markJoined(player)
				return amount
			end
			return 0
		end,
		GiveShards = function(player: Player, count: number): number
			local added = InventoryService.Add(player, ZoneConfig.Get(zoneId).DropShard, count)
			if added > 0 then
				markJoined(player)
			end
			return added
		end,
		GiveEgg = function(player: Player, count: number): number
			local eggId = EggOdds.EggOfZone[zoneId]
			local given = if eggId then EggService.GiveEgg(player, eggId, count) else 0
			if given > 0 then
				markJoined(player)
			end
			return given
		end,
		AddBoost = function(target: Player | string, kind: string, multiplier: number, boostSeconds: number, label: string?)
			BoostService.Add(target, kind, multiplier, boostSeconds, source, label)
		end,
		RemoveBoosts = function()
			BoostService.RemoveSource(source)
		end,
	}
	return context
end

-- Public API ----------------------------------------------------------------

-- An event module calls this once at startup. Without it the event is never rolled or started.
function EventService.Register(eventId: string, implementation: Implementation)
	assert(EventConfig.Events[eventId], `EventService: no EventConfig entry for {eventId}`)
	implementations[eventId] = implementation
end

-- True when the event is built and its CanStart check (if any) passes for this zone.
function EventService.CanRun(eventId: string, zoneId: number): boolean
	local implementation = implementations[eventId]
	if not implementation then
		return false
	end
	return implementation.CanStart == nil or implementation.CanStart(zoneId)
end

function EventService.IsBusy(): boolean
	return current ~= nil
end

function EventService.GetCurrentId(): string?
	return if current then current.Id else nil
end

-- Starts an event now. Returns true, or false and why. zoneId defaults to the zone with the most players.
function EventService.StartEvent(eventId: string, zoneId: number?): (boolean, string?)
	local implementation = implementations[eventId]
	local def = EventConfig.Events[eventId]
	if not implementation or not def then
		return false, "That event is not built yet"
	end
	if held then
		return false, "A story scene is playing"
	end
	if current then
		return false, "An event is already running"
	end
	local zone = zoneId or def.OnlyZone or busiestZone() or 1
	if not ZoneConfig.Zones[zone] then
		return false, "No such zone"
	end
	if ZoneConfig.Zones[zone].Underground then
		return false, `{def.DisplayName} cannot happen in a cave`
	end
	if def.OnlyZone and def.OnlyZone ~= zone then
		return false, `{def.DisplayName} only happens in zone {def.OnlyZone}`
	end
	if zone < def.MinZone then
		return false, `{def.DisplayName} needs zone {def.MinZone} or higher`
	end

	if implementation.CanStart and not implementation.CanStart(zone) then
		return false, `{def.DisplayName} cannot start right now`
	end

	local seconds = ZoneConfig.GetEventSeconds(def.BaseSeconds, ZoneService.GetPartySize())
	local context = makeContext(eventId, zone, seconds)
	tokenCounter += 1
	local running: Running = {
		Id = eventId,
		Context = context,
		Implementation = implementation,
		Token = tokenCounter,
		Finished = false,
	}
	current = running
	setState(running)
	startedRemote:FireAllClients(eventId, def.DisplayName, def.Goal, zone, context.EndsAt)

	local ok, err = pcall(implementation.Start, context)
	if not ok then
		warn(`[EventService] {eventId} Start failed: {err}`)
		finish(running, "Ended", "")
		return false, "The event failed to start"
	end

	local token = running.Token
	task.delay(seconds, function()
		if current and current.Token == token then
			finish(current, "Ended", nil)
		end
	end)
	return true, nil
end

-- Ends the running event now (a server shutdown or a test). Its Stop hook runs.
function EventService.Cancel()
	if current then
		finish(current, "Ended", nil)
	end
end

-- While held no event starts, and a running one gives way (StoryService).
function EventService.SetHeld(on: boolean)
	held = on
	if on then
		EventService.Cancel()
	else
		nextRollAt = math.max(nextRollAt, os.clock() + EventConfig.RetryDelaySeconds)
	end
end

local function rollRandomEvent()
	if current or anyZoneResetting() then
		nextRollAt = os.clock() + EventConfig.RetryDelaySeconds
		return
	end
	local zone = busiestZone()
	if not zone then
		nextRollAt = os.clock() + EventConfig.RetryDelaySeconds
		return
	end
	local pool: { EventConfig.Event } = {}
	local total = 0
	for id, def in EventConfig.Events do
		local fits = (def.Kind == "Random" or def.Kind == "Hazard")
			and def.Weight > 0
			and implementations[id] ~= nil
			and id ~= lastEventId
			and zone >= def.MinZone
			and (implementations[id].CanStart == nil or implementations[id].CanStart(zone))
			and (def.OnlyZone == nil or def.OnlyZone == zone)
		if fits then
			table.insert(pool, def)
			total += def.Weight
		end
	end
	if #pool == 0 then
		nextRollAt = os.clock() + EventConfig.RetryDelaySeconds
		return
	end
	local pick = random:NextNumber(0, total)
	local chosen = pool[#pool]
	for _, def in pool do
		pick -= def.Weight
		if pick <= 0 then
			chosen = def
			break
		end
	end
	local ok = EventService.StartEvent(chosen.Id, zone)
	if not ok then
		nextRollAt = os.clock() + EventConfig.RetryDelaySeconds
	end
end

-- Studio-only test implementation: a server-wide melt boost and a small payout to everyone.
local function registerDebugEvent()
	EventService.Register("DebugPing", {
		Start = function(ctx: Context)
			ctx.AddBoost("Server", "MeltPower", 2, ctx.Seconds, "Test boost")
			for _, player in ctx.GetPlayers() do
				ctx.Notice(player, "Test event started: melt power doubled.")
			end
		end,
		Stop = function(ctx: Context, result: string)
			for _, player in ctx.GetPlayers() do
				local amount = ctx.GiveMeltwater(player, EventConfig.Get(ctx.EventId).RewardBlocks)
				ctx.Notice(player, `Test event over ({result}): +{amount} Meltwater.`)
			end
		end,
	})
end

function EventService.Start()
	local existing = ReplicatedStorage:FindFirstChild("EventState")
	if existing and existing:IsA("Folder") then
		stateFolder = existing
	else
		stateFolder = Instance.new("Folder")
		stateFolder.Name = "EventState"
		stateFolder.Parent = ReplicatedStorage
	end
	setState(nil)
	startedRemote = Remotes.Event("EventStarted")
	endedRemote = Remotes.Event("EventEnded")
	noticeRemote = Remotes.Event("Notice")

	EventService.Register("GoldenGlacier", require(script.Parent.Events.GoldenGlacier))
	EventService.Register("SupplyDrop", require(script.Parent.Events.SupplyDrop))
	EventService.Register("PenguinThief", require(script.Parent.Events.PenguinThief))
	EventService.Register("FallThroughIce", require(script.Parent.Events.FallThroughIce))
	EventService.Register("CreatureThaw", require(script.Parent.Events.CreatureThaw))
	EventService.Register("YetiAbduction", require(script.Parent.Events.YetiAbduction))
	EventService.Register("Blizzard", require(script.Parent.Events.Blizzard))
	EventService.Register("AuroraNight", require(script.Parent.Events.AuroraNight))

	nextRollAt = os.clock() + EventConfig.FirstEventDelaySeconds
	task.spawn(function()
		while true do
			task.wait(EventConfig.SchedulerTick)
			if not current and not held and os.clock() >= nextRollAt then
				rollRandomEvent()
			end
		end
	end)

	if RunService:IsStudio() then
		registerDebugEvent()
		-- Studio only: DebugBoost(kind, multiplier, seconds, "Player" or "Server", source) to test BoostService.
		Remotes.Function("DebugBoost").OnServerInvoke = function(player: Player, kind: unknown, multiplier: unknown, seconds: unknown, scope: unknown, source: unknown): (boolean, string?)
			if type(kind) ~= "string" or type(multiplier) ~= "number" or type(seconds) ~= "number" or type(source) ~= "string" then
				return false, "Bad arguments"
			end
			local id = BoostService.Add(if scope == "Server" then "Server" else player, kind, multiplier, seconds, source)
			return id ~= nil, if id then nil else "Refused"
		end
		Remotes.Function("ForceEvent").OnServerInvoke = function(_player: Player, eventId: unknown, zoneId: unknown): (boolean, string?)
			if type(eventId) ~= "string" or (zoneId ~= nil and type(zoneId) ~= "number") then
				return false, "Bad arguments"
			end
			if eventId == "Cancel" then
				EventService.Cancel()
				return true, nil
			end
			return EventService.StartEvent(eventId, zoneId :: number?)
		end
	end
end

return EventService
