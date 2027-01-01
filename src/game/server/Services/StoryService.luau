--!strict
-- StoryService: when the scenes of StoryConfig play, for the whole party, and what of the story each player's save keeps.
--
-- A scene plays once per expedition: when its trigger is met and somebody here hasn't seen it. Everyone who is in the game then
-- sees it, one scene after the other. Scenes that aren't built yet (Ready = false) never start by themselves.
-- While a scene plays, events and hazards are held (EventService, HazardService) until the last player is done or has skipped.
-- Whoever watches stands still, unless the scene is Playable, and their boosts wait for them.
-- A Refreeze starts a new expedition for that player.
--
-- Save (data.Story): FreedGiant ("" until known), Seen (this expedition), EverSeen (for replays), Relics (this expedition).
-- Folder ReplicatedStorage.StoryState, attributes: Scene ("" for none), Giant (the party's, "" until known).
-- Player attribute StorySoon: true if a scene is about to open the story for them, false if not (CutscenePlayer's curtain).
-- Remotes:
--   StoryPlay(sceneId, giant, token, first, index)  server -> each player in the scene; first: they never saw it before; index: their
--                                     place in the party (Scene.Deck, Scene.Spots)
--   StoryDone(token)                  client -> server: watched to the end, or skipped
--   StoryStep(token, step)            client -> server, in a scene with a Deck: "Board" (take me there; also with Spots), "Walk" (let me go),
--                                     "Hold" (the camera is taken: stand still at your spot)
--   StoryEnd(token)                   server -> clients: everyone is done, play goes on

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EmberConfig = require(ReplicatedStorage.Shared.Config.EmberConfig)
local KettleConfig = require(ReplicatedStorage.Shared.Config.KettleConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local Remotes = require(script.Parent.Parent.Remotes)
local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local EventService = require(script.Parent.EventService)
local HazardService = require(script.Parent.HazardService)
local LoadAheadService = require(script.Parent.LoadAheadService)
local MovementService = require(script.Parent.MovementService)
local ToolService = require(script.Parent.ToolService)
local ZoneService = require(script.Parent.ZoneService)

type Giant = StoryConfig.Giant
type Request = { Id: string, Giant: Giant?, Test: boolean }
local LOOSE_SECONDS = 5 -- the longest a player stands loose but can't walk (Shot.Loosen)

type Running = { Id: string, Token: number, Test: boolean, Waiting: { [Player]: boolean }, Still: { [Player]: BasePart }, Home: { [Player]: { Character: Model, At: CFrame } }, Spots: { [Player]: number }, Watched: boolean, Began: number }

local StoryService = {}

local done: { [string]: boolean } = {} -- scenes this server is through with in this expedition
local queue: { Request } = {}
local running: Running? = nil
local partyGiant: Giant? = nil
local expedition = 0 -- counts up, so a scene that began before a Refreeze doesn't count for the new one
local lastToken = 0
local armed = false -- Studio: the next giant that comes free plays its scene as a test
local endedAt = -math.huge -- os.clock() when the last scene was over
local endedCallbacks: { (string) -> () } = {}
local seenCallbacks: { (Player, string) -> () } = {}

local stateFolder: Folder
local playRemote: RemoteEvent
local endRemote: RemoteEvent

local function getStory(player: Player)
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	return if data then data.Story else nil
end

local function readyPlayers(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if DataService.IsReady(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function positionOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function champion(): Giant?
	local shore = ZoneService.GetZoneFolder(BeastConfig.Zone)
	return if shore then StoryConfig.GiantOf(shore:GetAttribute("Champion")) else nil
end

local function setPartyGiant(giant: Giant?)
	partyGiant = giant
	stateFolder:SetAttribute("Giant", giant or "")
end

-- The first giant freed is the party's, and goes into every save that has none yet.
local function followGiant()
	if not partyGiant then
		local freed = champion()
		if not freed then
			return
		end
		setPartyGiant(freed)
	end
	if champion() then
		for _, player in readyPlayers() do
			local story = getStory(player)
			if story and story.FreedGiant == "" then
				story.FreedGiant = partyGiant :: string
			end
		end
	end
end

-- From standing to full speed over StoryConfig.FirstSteps, so a key that is already held doesn't throw the player forward.
local function easeIn(player: Player)
	task.spawn(function()
		local began = os.clock()
		while player.Parent do
			local part = (os.clock() - began) / StoryConfig.FirstSteps
			MovementService.ClearSlow(player)
			if part >= 1 then
				return
			end
			MovementService.Slow(player, part * part * (3 - 2 * part), StoryConfig.FirstSteps)
			RunService.Heartbeat:Wait()
		end
	end)
end

local function letGo(player: Player, scene: Running)
	local root = scene.Still[player]
	if root then
		MovementService.ClearSlow(player)
	end
	scene.Still[player] = nil
	if root and root.Parent then
		root.Anchored = false
	end
	-- Back from the deck of the scene.
	local home = scene.Home[player]
	scene.Home[player] = nil
	if home and home.Character.Parent and player.Character == home.Character then
		home.Character:PivotTo(home.At)
		local body = home.Character.PrimaryPart
		if body then
			body.AssemblyLinearVelocity = Vector3.zero
		end
	end
	local sea = workspace:FindFirstChild(KettleConfig.Place)
	if sea and sea:IsA("Model") then
		sea:RemovePersistentPlayer(player)
	end
end

local function finishFor(player: Player, scene: Running)
	if not scene.Waiting[player] then
		return
	end
	scene.Waiting[player] = nil
	letGo(player, scene)
	BoostService.Extend(player, os.clock() - scene.Began)
	scene.Watched = true
	for _, callback in seenCallbacks do
		task.spawn(callback, player, scene.Id)
	end
	local story = getStory(player)
	if not story or scene.Test then
		return
	end
	story.Seen[scene.Id] = true
	story.EverSeen[scene.Id] = true
	local relic = StoryConfig.Scenes[scene.Id].Relic
	if relic then
		StoryService.GiveRelic(player, relic)
	end
end

local function holdStill(player: Player, scene: Running)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not root.Anchored then
		root.Anchored = true
		scene.Still[player] = root
	end
end

-- A scene that ends somewhere else than it began: the player stands at their spot there, as high over the ground as they were.
-- Whoever is far away stays where they are.
local function standAt(player: Player, character: Model, root: BasePart, scene: Running)
	local spots = StoryConfig.Scenes[scene.Id].Spots
	local spot = spots and spots[(scene.Spots[player] - 1) % #spots + 1]
	if not spot or (root.Position - spot).Magnitude > StoryConfig.SpotsReach then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local function groundAt(place: Vector3): number
		local hit = workspace:Raycast(Vector3.new(place.X, spot.Y + 10, place.Z), Vector3.new(0, -30, 0), params)
		return if hit then hit.Position.Y else spot.Y
	end
	local height = root.Position.Y - groundAt(root.Position)
	local at = Vector3.new(spot.X, groundAt(spot) + (if height > 1.5 and height < 8 then height else 3.9), spot.Z)
	character:PivotTo(CFrame.lookAlong(at, Vector3.zAxis) * root.CFrame:ToObjectSpace(character:GetPivot()))
end

-- A playable scene has a place of its own. The player says when they go there, walk, and stop (only how they stand depends on it).
local function stepDeck(player: Player, scene: Running, step: unknown)
	local deck = StoryConfig.Scenes[scene.Id].Deck
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not scene.Waiting[player] or not character or not root or not root:IsA("BasePart") then
		return
	end
	if not deck then
		-- A scene where they stand: it gives them back before it is over (a Free shot).
		if step == "Walk" and scene.Still[player] then
			scene.Still[player] = nil
			root.Anchored = false
			easeIn(player)
		elseif step == "Board" and scene.Still[player] then
			standAt(player, character, root, scene)
		end
		return
	end
	if step == "Loosen" then
		if scene.Home[player] and scene.Still[player] then
			MovementService.Slow(player, 0, LOOSE_SECONDS) -- on their own feet, but not walking yet
			root.Anchored = false
		end
	elseif step == "Walk" then
		if scene.Home[player] and scene.Still[player] then
			scene.Still[player] = nil
			root.Anchored = false
			easeIn(player)
		end
	elseif step == "Board" or step == "Hold" and scene.Home[player] then
		if not scene.Home[player] then
			scene.Home[player] = { Character = character, At = character:GetPivot() }
		end
		root.Anchored = true
		scene.Still[player] = root
		local spot = deck[(scene.Spots[player] - 1) % #deck + 1]
		character:PivotTo(CFrame.lookAlong(spot, -Vector3.xAxis))
	end
end

-- The camera goes where the player isn't: loads what is there in time. Player attribute StoryLoaded: the scene's token once it is there
-- (CutscenePlayer stays black until then).
local function loadPlaces(player: Player, sceneId: string, token: number)
	local places = table.clone(StoryConfig.Scenes[sceneId].Load or {})
	local from = positionOf(player)
	local markers = workspace:FindFirstChild(StoryConfig.MarkerFolder)
	if from and markers then
		local last = from
		for _, marker in markers:GetChildren() do
			if marker:IsA("BasePart") and marker.Name:find(`^{sceneId}_`) and (marker.Position - from).Magnitude > StoryConfig.StreamBeyond and (marker.Position - last).Magnitude > 100 then
				last = marker.Position
				table.insert(places, marker.Position)
			end
		end
	end
	local left = #places
	if left == 0 then
		player:SetAttribute("StoryLoaded", token)
	end
	for _, place in places do
		task.spawn(function()
			pcall(player.RequestStreamAroundAsync, player, place, StoryConfig.LoadMost)
			left -= 1
			if left == 0 then
				player:SetAttribute("StoryLoaded", token)
			end
		end)
	end
end

local function hold(on: boolean)
	EventService.SetHeld(on)
	HazardService.SetHeld(on)
end

local function play(request: Request)
	local audience = readyPlayers()
	if #audience == 0 then
		return
	end
	local scene = StoryConfig.Scenes[request.Id]
	local giant = request.Giant or StoryService.GetGiant()
	local startedIn = expedition
	lastToken += 1
	local current: Running = { Id = request.Id, Token = lastToken, Test = request.Test, Waiting = {}, Still = {}, Home = {}, Spots = {}, Watched = false, Began = os.clock() }
	running = current
	for index, player in audience do
		current.Waiting[player] = true
		current.Spots[player] = index
	end
	hold(true)
	stateFolder:SetAttribute("Scene", request.Id)
	for index, player in audience do
		LoadAheadService.Next(player) -- what comes after the scene, while they watch
		local story = getStory(player)
		if not scene.Playable or scene.Deck then
			holdStill(player, current)
		end
		local sea = if scene.Deck then workspace:FindFirstChild(KettleConfig.Place) else nil
		if sea and sea:IsA("Model") then
			sea:AddPersistentPlayer(player) -- all of it is there before they are
		end
		loadPlaces(player, request.Id, current.Token)
		playRemote:FireClient(player, request.Id, giant, current.Token, story ~= nil and not story.EverSeen[request.Id], index)
	end

	local _, seconds = StoryConfig.GetTimings(request.Id, giant)
	local deadline = os.clock() + (if scene.Playable then scene.Limit or seconds else seconds) + StoryConfig.LoadMost + StoryConfig.Grace
	-- (StoryTime: a scene that is held still in Studio, see CutscenePlayer.)
	while next(current.Waiting) and (os.clock() < deadline or RunService:IsStudio() and workspace:GetAttribute("StoryTime") ~= nil) do
		task.wait(0.1)
	end
	-- Whoever never answered has it behind them too: the scene must not come back for ever.
	for player in table.clone(current.Waiting) do
		finishFor(player, current)
	end

	running = nil
	stateFolder:SetAttribute("Scene", "")
	endRemote:FireAllClients(current.Token)
	hold(false)
	endedAt = os.clock()
	if current.Watched and not current.Test and startedIn == expedition then
		done[request.Id] = true
		for _, callback in endedCallbacks do
			task.spawn(callback, request.Id)
		end
	end
end

local function isPending(sceneId: string): boolean
	if running and running.Id == sceneId then
		return true
	end
	for _, request in queue do
		if request.Id == sceneId then
			return true
		end
	end
	return false
end

-- Lines the scene up. If everyone here knows it from this expedition, it counts as done without playing.
local function request(sceneId: string, giant: Giant?): boolean
	for _, player in readyPlayers() do
		if not StoryService.HasSeen(player, sceneId) then
			table.insert(queue, { Id = sceneId, Giant = giant, Test = false })
			return true
		end
	end
	done[sceneId] = true
	return false
end

-- True if somebody who hasn't seen the scene is at such a place.
local function anyoneNew(sceneId: string, isThere: (Vector3) -> boolean): boolean
	for _, player in readyPlayers() do
		local position = positionOf(player)
		if position and not StoryService.HasSeen(player, sceneId) and isThere(position) then
			return true
		end
	end
	return false
end

local function isMet(sceneId: string, trigger: StoryConfig.Trigger): boolean
	if trigger.Kind == "Join" then
		return true
	elseif trigger.Kind == "Freed" then
		return false -- Free: it begins together with the giant's finale
	elseif trigger.Kind == "After" then
		return done[trigger.Scene] == true
	elseif trigger.Kind == "Thawed" then
		return ZoneService.IsThawed(trigger.Zone)
	elseif trigger.Kind == "Percent" then
		local folder = ZoneService.GetZoneFolder(trigger.Zone)
		local percent = folder and folder:GetAttribute("MeltPercent")
		return ZoneService.IsThawed(trigger.Zone) or type(percent) == "number" and percent >= trigger.Percent
	elseif trigger.Kind == "Zone" then
		return anyoneNew(sceneId, function(position)
			return ZoneConfig.Nearest(position) == trigger.Zone and ZoneConfig.IsNear(trigger.Zone, position)
		end)
	elseif trigger.Kind == "Near" then
		if os.clock() - endedAt < StoryConfig.GapSeconds then
			return false -- first some time to play
		elseif trigger.Frozen and (champion() or ZoneService.IsThawed(BeastConfig.Zone)) then
			return false
		end
		local place = trigger.Place
		if trigger.Marker then
			local markers = workspace:FindFirstChild(StoryConfig.MarkerFolder)
			local marker = markers and markers:FindFirstChild(trigger.Marker)
			place = if marker and marker:IsA("BasePart") then marker.Position else nil
		end
		return place ~= nil and anyoneNew(sceneId, function(position)
			return (position - place).Magnitude <= trigger.Radius
		end)
	end
	return false
end

local function checkTriggers()
	if #readyPlayers() == 0 then
		return
	end
	followGiant()
	for _, sceneId in StoryConfig.Order do
		local scene = StoryConfig.Scenes[sceneId]
		if scene.Ready and scene.Place == nil and not done[sceneId] and not isPending(sceneId) and isMet(sceneId, scene.Trigger) then
			request(sceneId)
		end
	end
end

-- Public API ----------------------------------------------------------------

function StoryService.IsPlaying(): boolean
	return running ~= nil
end

-- True while a scene plays or is about to.
function StoryService.IsBusy(): boolean
	return running ~= nil or #queue > 0
end

-- This animal breaks free now (FinaleService): its scene begins at this moment. Returns the seconds it talks to the players before it
-- goes on to the wall, or nil if nobody here needs the scene. What just happened counts, whatever an older save says.
function StoryService.Free(beast: string): number?
	local sceneId = EmberConfig.Id
	local giant = StoryConfig.GiantOf(beast)
	local test = armed
	armed = false
	if not giant or not StoryConfig.Scenes[sceneId].Ready or #readyPlayers() == 0 then
		return nil
	elseif test then
		table.insert(queue, { Id = sceneId, Giant = giant, Test = true })
	elseif done[sceneId] or isPending(sceneId) or not request(sceneId, giant) then
		return nil
	end
	return StoryConfig.GetStart(sceneId, giant, "Charge") - EmberConfig.Leaves - BeastConfig.TalkAt
end

-- The giant of this party's story.
function StoryService.GetGiant(): Giant
	return partyGiant or StoryConfig.DefaultGiant
end

function StoryService.HasSeen(player: Player, sceneId: string): boolean
	local story = getStory(player)
	return story ~= nil and story.Seen[sceneId] == true
end

-- True once the scene is over in this server, or everyone here knew it already.
function StoryService.IsDone(sceneId: string): boolean
	return done[sceneId] == true
end

-- Starts a scene whose trigger is Manual. False if it isn't built, was on already, or everyone here has seen it.
function StoryService.Fire(sceneId: string): boolean
	local scene = StoryConfig.Scenes[sceneId]
	assert(scene, `StoryService: no scene {sceneId}`)
	if not scene.Ready or scene.Place or done[sceneId] or isPending(sceneId) or #readyPlayers() == 0 then
		return false
	end
	return request(sceneId)
end

-- Runs callback(sceneId) when a scene is over for everyone.
function StoryService.OnSceneEnded(callback: (string) -> ())
	table.insert(endedCallbacks, callback)
end

-- Runs callback(player, sceneId) when a scene is over for this player, watched or skipped (also one of the debug menu).
function StoryService.OnSceneSeen(callback: (Player, string) -> ())
	table.insert(seenCallbacks, callback)
end

-- A relic of the story: noted in the save, and the tool if the player has none.
function StoryService.GiveRelic(player: Player, toolId: string)
	assert(StoryConfig.Relics[toolId], `StoryService: {toolId} is no relic`)
	local story = getStory(player)
	if story then
		story.Relics[toolId] = true
		ToolService.Grant(player, toolId, true)
	end
end

-- A new expedition for this player: the scenes, the choice and the relics start again. What they have ever seen stays.
function StoryService.Reset(player: Player)
	local story = getStory(player)
	if not story then
		return
	end
	story.FreedGiant = ""
	story.Seen = {}
	story.Relics = {}
	expedition += 1
	done = {}
	queue = {}
	if running and running.Waiting[player] then
		running.Waiting[player] = nil
		letGo(player, running)
	end
	setPartyGiant(nil)
end

-- Studio only (DebugService): plays a scene now, built or not. Nothing is saved and no relic given.
function StoryService.DebugPlay(sceneId: string): string
	local scene = StoryConfig.Scenes[sceneId]
	if not scene then
		return "No such scene"
	end
	table.insert(queue, { Id = sceneId, Test = true })
	local _, seconds = StoryConfig.GetTimings(sceneId, StoryService.GetGiant())
	return `{sceneId} "{scene.Title}" for {StoryService.GetGiant()}, {math.floor(seconds)} s`
end

-- Studio only: the scene of the next giant that comes free is a test (nothing saved), also if everyone knows it.
function StoryService.DebugArm()
	armed = true
end

-- Studio only: ends the scene for this player, as a skip does.
function StoryService.DebugSkip(player: Player): string
	if not running then
		return "No scene is playing"
	end
	finishFor(player, running)
	return `{running.Id} skipped`
end

-- Studio only: everything back to before the story, also what was ever seen.
function StoryService.DebugReset(player: Player)
	StoryService.Reset(player)
	local story = getStory(player)
	if story then
		story.EverSeen = {}
	end
end

-- Studio only: the story in this server and in the player's save.
function StoryService.DebugInfo(player: Player): string
	local function list(set: { [string]: boolean }): string
		local names = {}
		for name in set do
			table.insert(names, name)
		end
		table.sort(names)
		return if #names > 0 then table.concat(names, " ") else "none"
	end
	local story = getStory(player)
	if not story then
		return "Save not loaded yet"
	end
	return `Now: {if running then running.Id else "no scene"}, party giant {partyGiant or "none"}, done {list(done)}. Save: giant {if story.FreedGiant == "" then "none" else story.FreedGiant}, seen {list(story.Seen)}, ever {list(story.EverSeen)}, relics {list(story.Relics)}`
end

function StoryService.Start()
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "StoryState"
	stateFolder:SetAttribute("Scene", "")
	stateFolder:SetAttribute("Giant", "")
	stateFolder.Parent = ReplicatedStorage
	playRemote = Remotes.Event("StoryPlay")
	endRemote = Remotes.Event("StoryEnd")
	Remotes.Event("StoryDone").OnServerEvent:Connect(function(player: Player, token: unknown)
		if running and token == running.Token then
			finishFor(player, running)
		end
	end)

	Remotes.Event("StoryStep").OnServerEvent:Connect(function(player: Player, token: unknown, step: unknown)
		if running and token == running.Token then
			stepDeck(player, running, step)
		end
	end)

	DataService.OnPlayerReady(function(player, data)
		local saved = StoryConfig.CleanGiant(data.Story.FreedGiant)
		data.Story.FreedGiant = saved or ""
		-- They come back to a new server: their story goes on with the giant they freed.
		if saved and not partyGiant and not champion() then
			setPartyGiant(saved)
		end
		-- Does the story open for them now? Their screen stays black until it does.
		local soon = false
		for id, scene in StoryConfig.Scenes do
			if scene.Ready and scene.Place == nil and scene.Trigger.Kind == "Join" and not done[id] and not running and not data.Story.Seen[id] then
				soon = true
			end
		end
		player:SetAttribute("StorySoon", soon)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if running then
			running.Waiting[player] = nil -- not seen: it plays again next time
		end
	end)

	task.spawn(function()
		while true do
			task.wait(StoryConfig.CheckSeconds)
			checkTriggers()
		end
	end)
	task.spawn(function()
		while true do
			local nextRequest = table.remove(queue, 1)
			if nextRequest then
				play(nextRequest)
			else
				task.wait(0.1)
			end
		end
	end)
end

return StoryService
