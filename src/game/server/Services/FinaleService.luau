--!strict
-- FinaleService: finishes a terrain zone (ZoneService.GetField) for the players. Tuning: FinaleConfig.
--   Leftovers  small patches cut off from the rest melt by themselves; the last player who melted there is paid.
--   Glow hint  a player who melts nothing for a while is shown the nearest large patch (remote MeltHint).
--   Finale     from FinaleConfig.StartAt on, the rest melts in a wave. Everyone in the zone shares the payout, which lands
--              beside them. Then the zone is thawed for good (until a Refreeze), each player in the
--              zone may get a penguin as a pet (once per save), and ZoneAccessService opens the next zone.
--   Giants     in a zone of two pieces (Field.SplitX) one piece is enough. Its animal breaks free, and the zone counts as
--              thawed when it smashes the wall (BeastConfig times). The other piece can still be melted.
--
-- Zone folder attributes: FinaleAt (server time the finale began), Thawed.
--   Giants: Champion (the animal that came free), WallStood (there was a wall to smash), Talk (seconds it talks to
--           the players first, in the story: scene C4; nil without it), Smashed (in the story: it has run
--           right through the second one, which is gone), OtherFreeAt (server time the second came free).
-- Remotes, server -> client:
--   SelfMelt(points, ice)  unreliable: steam where the zone melts by itself
--   ZoneResult(zoneId, seconds, share, players)  the result card: time taken, and the player's share of the broken ice (0 to 1)
--   MeltHint(position?)    where to glow, nil for nowhere (not an attribute: the player is near the attribute size limit)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local EventService = require(script.Parent.EventService)
local IceService = require(script.Parent.IceService)
local InventoryService = require(script.Parent.InventoryService)
local PetService = require(script.Parent.PetService)
local StoryService = require(script.Parent.StoryService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local EventHelpers = require(script.Parent.Events.EventHelpers)
local BeastBodies = require(script.Parent.Parent.BeastBodies)
local IceWall = require(script.Parent.Parent.IceWall)
local MeltField = require(script.Parent.Parent.MeltField)
local Remotes = require(script.Parent.Parent.Remotes)

local FinaleService = {}

type State = {
	LastHp: number, -- at the last scan
	Patches: { { number } },
	Small: { [number]: number }, -- columns of things that were small from the start: how many their patch had
	Draining: { [number]: number }, -- leftover columns and how much of each has gone (0 to 1)
	LastPlayer: Player?,
	LastPosition: Vector3?,
	StartedAt: number?, -- os.clock of the first hit on the whole structure
	Broken: { [Player]: number }, -- share of the structure each player broke
}

local states: { [number]: State } = {}
local readySince: { [Player]: number } = {}
local hints: { [Player]: Vector3 } = {}
local selfMelt: UnreliableRemoteEvent
local hintRemote: RemoteEvent
local announceRemote: RemoteEvent
local noticeRemote: RemoteEvent
local resultRemote: RemoteEvent
local random = Random.new()

local function newState(): State
	return { LastHp = -1, Patches = {}, Small = {}, Draining = {}, Broken = {} }
end

local function showSteam(points: { Vector3 })
	if #points > 0 then
		selfMelt:FireAllClients(points, true)
	end
end

-- Wears `share` (of the starting ice) off each column. Returns the HP that went and some of the places.
local function drain(field: MeltField.MeltField, columns: { [number]: number }): (number, { Vector3 })
	local hp = 0
	local points: { Vector3 } = {}
	local seen = 0
	for index, share in columns do
		local surface = field:GetSurface(index)
		if surface then
			hp += field:DrainColumn(index, share)
			-- A fair pick of the spots, without keeping them all.
			seen += 1
			if #points < FinaleConfig.SteamPerTick then
				table.insert(points, surface)
			elseif random:NextNumber() < FinaleConfig.SteamPerTick / seen then
				points[random:NextInteger(1, #points)] = surface
			end
		end
	end
	return hp, points
end

local function meltLeftovers(zoneId: number, field: MeltField.MeltField, state: State)
	if next(state.Draining) == nil then
		return
	end
	local share = FinaleConfig.Tick / FinaleConfig.LeftoverSeconds
	local now: { [number]: number } = {}
	for index, gone in state.Draining do
		now[index] = share
		state.Draining[index] = if gone + share >= 0.999 then nil else gone + share
	end
	local hp, points = drain(field, now)
	if hp <= 0 then
		return
	end
	showSteam(points)
	local payee = state.LastPlayer
	if payee and payee.Parent == Players then
		IceService.PayField(payee, zoneId, { Hp = hp, Position = points[1] or field.Low })
	else
		ZoneService.PublishField(zoneId)
	end
end

local function scan(field: MeltField.MeltField, state: State)
	if field.HpLeft == state.LastHp then
		return
	end
	state.LastHp = field.HpLeft
	state.Patches = field:GetPatches()
	if field.Config.OnLand and field.HpLeft >= field.HpTotal then
		-- Lanterns, stalls and the windmill are small from the start: that alone does not make them leftovers.
		table.clear(state.Small)
		for _, patch in state.Patches do
			if #patch < FinaleConfig.LeftoverColumns * 2 then
				for _, index in patch do
					state.Small[index] = #patch
				end
			end
		end
	end
	if field.HpLeft >= field.HpTotal then
		table.clear(state.Draining)
		table.clear(state.Broken)
		state.StartedAt = nil
		return
	end
	for _, patch in state.Patches do
		local first = state.Small[patch[1]]
		if #patch <= (if first then first / 2 else FinaleConfig.LeftoverColumns) then
			for _, index in patch do
				state.Draining[index] = state.Draining[index] or 0
			end
		end
	end
end

-- The nearest spot of a large patch, a few steps away.
local function findHint(field: MeltField.MeltField, state: State, position: Vector3): Vector3?
	local best: Vector3? = nil
	local bestDistance = math.huge
	for _, patch in state.Patches do
		if #patch > FinaleConfig.LeftoverColumns then
			for _, index in patch do
				local surface = field:GetSurface(index)
				if surface then
					local distance = Vector3.new(surface.X - position.X, 0, surface.Z - position.Z).Magnitude
					if distance >= FinaleConfig.HintMinDistance and distance < bestDistance then
						best, bestDistance = surface, distance
					end
				end
			end
		end
	end
	return best
end

local function setHint(player: Player, hint: Vector3?)
	if hints[player] ~= hint then
		hints[player] = hint :: any
		hintRemote:FireClient(player, hint)
	end
end

local function updateHints(zoneId: number, field: MeltField.MeltField, state: State)
	local reach = FinaleConfig.HintReach
	for _, player in Players:GetPlayers() do
		local root = EventHelpers.RootOf(player)
		local since = readySince[player]
		local hint: Vector3? = nil
		if root and since and os.clock() - math.max(IceService.GetLastHitAt(player), since) >= FinaleConfig.HintAfter then
			local p = root.Position
			local near = p.X > field.Low.X - reach and p.X < field.High.X + reach and p.Z > field.Low.Z - reach and p.Z < field.High.Z + reach
			-- With a full backpack the next step is selling, not melting.
			if near and ZoneAccessService.IsUnlocked(player, zoneId) and InventoryService.GetSpace(player) > 0 then
				hint = hints[player]
				-- Stays put until its ice is gone, so it doesn't hop around while you walk to it.
				if not hint or not field:HasIce(hint) then
					hint = findHint(field, state, p)
				end
			end
		end
		setHint(player, hint)
	end
end

local function clearHints()
	for _, player in Players:GetPlayers() do
		setHint(player, nil)
	end
end

local function payParty(zoneId: number, field: MeltField.MeltField, state: State, hp: number)
	if hp <= 0 then
		return
	end
	local players = EventHelpers.PlayersInZone(zoneId)
	if #players == 0 and state.LastPlayer and state.LastPlayer.Parent == Players then
		players = { state.LastPlayer }
	end
	if #players == 0 then
		ZoneService.PublishField(zoneId)
		return
	end
	for _, player in players do
		local root = EventHelpers.RootOf(player)
		local position = if root then root.Position else (field.Low + field.High) / 2
		IceService.PayField(player, zoneId, { Hp = hp / #players, Position = position })
	end
end

-- Every column of a piece of the ice (all of it without one) that still holds something.
local function getColumns(field: MeltField.MeltField, part: number?): { number }
	local columns = {}
	for _, patch in field:GetPatches() do
		for _, index in patch do
			if not part or field:GetPart(index) == part then
				table.insert(columns, index)
			end
		end
	end
	return columns
end

-- Melts what is left of a piece (or everything), spreading out from `centre`.
local function meltRest(zoneId: number, field: MeltField.MeltField, state: State, centre: Vector3, seconds: number, part: number?)
	-- When the melting reaches each column.
	local delays: { [number]: number } = {}
	local furthest = 1
	for _, index in getColumns(field, part) do
		local surface = field:GetSurface(index)
		if surface then
			local distance = Vector3.new(surface.X - centre.X, 0, surface.Z - centre.Z).Magnitude
			delays[index] = distance
			furthest = math.max(furthest, distance)
		end
	end
	local spread = seconds - FinaleConfig.DrainSeconds
	local share = FinaleConfig.Tick / FinaleConfig.DrainSeconds
	local started = os.clock()
	while os.clock() - started < seconds do
		local elapsed = os.clock() - started
		local now: { [number]: number } = {}
		for index, distance in delays do
			if elapsed >= distance / furthest * spread then
				now[index] = share
			end
		end
		local hp, points = drain(field, now)
		showSteam(points)
		payParty(zoneId, field, state, hp)
		task.wait(FinaleConfig.Tick)
	end
	-- Whatever is left.
	local rest: { [number]: number } = {}
	for _, index in getColumns(field, part) do
		rest[index] = 1
	end
	local hp, points = drain(field, rest)
	showSteam(points)
	payParty(zoneId, field, state, hp)
end

-- Until so many seconds of the animal's finale are over. In the story it talks first (attribute Talk); when nobody listens any more,
-- because all have skipped the scene, it goes on at once.
local function waitFor(folder: Instance, finaleAt: number, seconds: number)
	while folder:GetAttribute("FinaleAt") == finaleAt do
		local now = workspace:GetServerTimeNow() - finaleAt
		local talk = folder:GetAttribute("Talk")
		local long = if type(talk) == "number" then talk else 0
		if long > 0 and now < BeastConfig.TalkAt + long and not StoryService.IsBusy() then
			long = math.max(now - BeastConfig.TalkAt, 0)
			folder:SetAttribute("Talk", long)
		end
		if now >= seconds + long then
			return
		end
		task.wait(math.clamp(seconds + long - now, 0, 0.1))
	end
end

-- In the story the first one runs through the second one: nothing is left of it and its ice. It pays nothing.
local function smashOther(folder: Instance, field: MeltField.MeltField, part: number)
	local other = BeastConfig.Beasts[part]
	folder:SetAttribute("Smashed", true)
	BeastBodies.Release(other)
	local middle = (field.Low + field.High) / 2
	field:RemoveShare(middle, (field.High - field.Low).Magnitude, function(spot: Vector3): boolean
		return if other.Side < 0 then spot.X < BeastConfig.SplitX else spot.X > BeastConfig.SplitX
	end)
	ZoneService.PublishField(BeastConfig.Zone)
end

local function runFinale(zoneId: number, field: MeltField.MeltField, state: State)
	local zone = ZoneConfig.Get(zoneId)
	local folder = ZoneService.GetZoneFolder(zoneId)
	if not folder then
		return
	end
	-- Before the finale's own melting is shared out.
	local took = os.clock() - (state.StartedAt or os.clock())
	local shares = table.clone(state.Broken)
	local part: number? = nil
	local beast: BeastConfig.Beast? = nil
	local wallStood = false
	local told = false -- the story has its scene now: the animal talks before it goes on
	if field.Config.SplitX then
		local chosen = if field:GetPartMelted(1) >= field:GetPartMelted(2) then 1 else 2
		local champion = BeastConfig.Beasts[chosen]
		part, beast = chosen, champion
		wallStood = IceWall.IsClosed(zoneId + 1)
		folder:SetAttribute("Champion", champion.Name)
		folder:SetAttribute("WallStood", wallStood)
		local talk = StoryService.Free(champion.Name)
		told = talk ~= nil
		folder:SetAttribute("Talk", talk)
		BeastBodies.Release(champion)
	end
	local finaleAt = workspace:GetServerTimeNow()
	folder:SetAttribute("FinaleAt", finaleAt)
	if told and part then
		local other = 3 - part
		task.delay(BeastConfig.Told.SmashAt, function()
			if folder:GetAttribute("FinaleAt") == finaleAt then
				smashOther(folder, field, other)
			end
		end)
	end
	if beast then
		task.spawn(function()
			waitFor(folder, finaleAt, BeastConfig.RestAt + BeastConfig.TurnSeconds + 5)
			if folder:GetAttribute("FinaleAt") == finaleAt then
				BeastBodies.Rest(beast :: BeastConfig.Beast, folder)
			end
		end)
	end
	if EventService.IsBusy() then
		EventService.Cancel() -- a random event gives way
	end
	clearHints()
	announceRemote:FireAllClients(if beast then `The {string.lower(beast.Name)} is breaking free!` else `{zone.Name} is thawing!`, 4, "Celebrate")

	meltRest(zoneId, field, state, state.LastPosition or (field.Low + field.High) / 2, if beast then BeastConfig.FreeSeconds else FinaleConfig.Seconds, part)
	if beast and (wallStood or told) then
		waitFor(folder, finaleAt, BeastConfig.ImpactAt)
	end
	if folder:GetAttribute("FinaleAt") ~= finaleAt then
		return -- frozen again meanwhile
	end

	ZoneService.SetThawed(zoneId)
	ZoneAccessService.OnZoneThawed(zoneId)
	local basin = field.Config.Basin
	if basin then
		-- The melt water gathers on the floor. A Refreeze in the meantime wins.
		task.spawn(function()
			local steps = math.ceil(basin.FillSeconds / FinaleConfig.Tick)
			for step = 1, steps do
				if not ZoneService.IsThawed(zoneId) then
					return
				end
				field:SetWater(basin.WaterDepth * step / steps)
				task.wait(FinaleConfig.Tick)
			end
		end)
	end
	local total, helpers = 0, 0
	for player, share in shares do
		total += share
		helpers += if player.Parent == Players then 1 else 0
	end
	for player, share in shares do
		if player.Parent == Players then
			resultRemote:FireClient(player, zoneId, took, share / math.max(total, 0.0001), helpers)
		end
	end
	local wall = FinaleConfig.Walls[zoneId + 1]
	local nextZone = if wall and wall.Sealed then nil else ZoneConfig.Zones[zoneId + 1]
	task.wait(FinaleConfig.BannerWait) -- the surge runs over the beach: keep the view free
	announceRemote:FireAllClients(if nextZone then `{zone.Name} is thawed! The way to {nextZone.Name} is open.` else `{zone.Name} is thawed!`, 5, "Celebrate")
	local creatures = EventConfig.CreatureZones[zoneId]
	if creatures then
		for _, player in EventHelpers.PlayersInZone(zoneId) do
			local text = PetService.Tame(player, creatures.Species)
			if text then
				noticeRemote:FireClient(player, text)
			end
		end
	end
end

-- After the thaw: the second giant's ice can still be melted. At the same share it comes free too, and strolls down to the sea.
local function freeOther(zoneId: number, field: MeltField.MeltField, state: State)
	local folder = ZoneService.GetZoneFolder(zoneId)
	if not folder or folder:GetAttribute("OtherFreeAt") or folder:GetAttribute("Smashed") then
		return
	end
	local part = if folder:GetAttribute("Champion") == BeastConfig.Beasts[1].Name then 2 else 1
	if field:GetPartMelted(part) < FinaleConfig.StartAt then
		return
	end
	local beast = BeastConfig.Beasts[part]
	BeastBodies.Release(beast)
	folder:SetAttribute("OtherFreeAt", workspace:GetServerTimeNow())
	announceRemote:FireAllClients(`The {string.lower(beast.Name)} is free too! It is off for a swim.`, 5, "Celebrate")
	meltRest(zoneId, field, state, state.LastPosition or beast.Frozen.Position, BeastConfig.FreeSeconds, part)
end

local function runZone(zoneId: number, field: MeltField.MeltField)
	local state = newState()
	states[zoneId] = state
	local nextScan = 0
	while true do
		task.wait(FinaleConfig.Tick)
		if ZoneService.IsThawed(zoneId) then
			if field.Config.SplitX then
				meltLeftovers(zoneId, field, state)
				if os.clock() >= nextScan then
					nextScan = os.clock() + FinaleConfig.ScanEvery
					scan(field, state)
				end
				freeOther(zoneId, field, state)
			end
			continue
		end
		if field:GetMelted() >= FinaleConfig.StartAt then
			if field.Config.SplitX and StoryService.IsBusy() then
				continue -- one scene at a time
			end
			runFinale(zoneId, field, state)
			state = newState()
			states[zoneId] = state
			continue
		end
		meltLeftovers(zoneId, field, state)
		if os.clock() >= nextScan then
			nextScan = os.clock() + FinaleConfig.ScanEvery
			scan(field, state)
			updateHints(zoneId, field, state)
		end
	end
end

function FinaleService.Start()
	selfMelt = Remotes.Unreliable("SelfMelt")
	hintRemote = Remotes.Event("MeltHint")
	announceRemote = Remotes.Event("Announce")
	noticeRemote = Remotes.Event("Notice")
	resultRemote = Remotes.Event("ZoneResult")

	IceService.OnFieldMelted(function(player, melt)
		local state = states[melt.ZoneId]
		if state then
			state.LastPlayer, state.LastPosition = player, melt.Position
			state.StartedAt = state.StartedAt or os.clock()
			state.Broken[player] = (state.Broken[player] or 0) + melt.Share
		end
	end)
	local DataService = require(script.Parent.DataService)
	DataService.OnPlayerReady(function(player)
		readySince[player] = os.clock()
	end)
	Players.PlayerRemoving:Connect(function(player)
		readySince[player] = nil
		hints[player] = nil
	end)
	local shore = ZoneService.GetZoneFolder(BeastConfig.Zone)
	if shore then
		BeastBodies.Freeze(shore)
		shore:GetAttributeChangedSignal("FinaleAt"):Connect(function()
			if shore:GetAttribute("FinaleAt") == nil then
				BeastBodies.Freeze(shore) -- a Refreeze
			end
		end)
	end
	for zoneId in MeltConfig.Fields do
		local field = ZoneService.GetField(zoneId)
		if field then
			task.spawn(runZone, zoneId, field)
		end
	end
end

return FinaleService
