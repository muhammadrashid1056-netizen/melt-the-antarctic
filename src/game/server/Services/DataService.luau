--!strict
-- DataService: loads, autosaves and saves each player's data.
--
-- * One key per player: "User_" .. UserId, with {UserId} passed as the userIds of every write,
--   so Roblox's right-to-be-forgotten deletion can find it.
-- * Session lock: a save records which server (JobId) holds it, so two servers (for example the
--   Lobby and the Game during a teleport) never overwrite each other. A server waits for another
--   server's lock to be released, and treats a lock older than SessionLockTimeout as abandoned.
-- * Loading starts on PlayerAdded so it overlaps the loading screen (and any pre-roll ad), but other
--   services only get the player through OnPlayerReady, once the data is loaded AND
--   player.Presence is Connected.
-- * In Studio without "Enable Studio Access to API Services", players get a fresh, unsaved profile.
--   The same happens in Studio when Workspace has the attribute TestNewPlayer = true: a new player's test, real saves untouched.
--
-- Other services change the table returned by GetData directly; it is saved as it is.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)

type PlayerData = DataConfig.PlayerData

type Record = {
	SchemaVersion: number,
	Data: PlayerData,
	Session: { JobId: string, Time: number }?,
}

type Profile = {
	Data: PlayerData,
	Key: string,
	Saved: boolean, -- false = Studio fallback; nothing is written
	Saving: boolean,
	Released: boolean,
	Ready: boolean,
}

local DataService = {}

local JOB_ID = if game.JobId ~= "" then game.JobId else "Studio"
local IS_STUDIO = RunService:IsStudio()

local store: DataStore? = nil
local profiles: { [Player]: Profile } = {}
local readyCallbacks: { (Player, PlayerData) -> () } = {}
local loadingWaiters: { [Player]: { thread } } = {}
local closing = false

local function log(message: string)
	print(`[DataService] {message}`)
end

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = deepCopy(v)
	end
	return (copy :: any) :: T
end

-- Fills in any field the template has and the save lacks. Never removes fields.
local function reconcile(data: any, template: any)
	for key, default in template do
		if data[key] == nil then
			data[key] = deepCopy(default)
		elseif type(default) == "table" and type(data[key]) == "table" then
			reconcile(data[key], default)
		end
	end
end

local function retryDelay(attempt: number): number
	return math.min(DataConfig.RetryDelay * 2 ^ (attempt - 1), 8)
end

local function keyFor(player: Player): string
	return DataConfig.KeyPrefix .. player.UserId
end

local function wakeWaiters(player: Player)
	local waiters = loadingWaiters[player]
	loadingWaiters[player] = nil
	if waiters then
		for _, thread in waiters do
			task.spawn(thread)
		end
	end
end

local function fireReady(player: Player, profile: Profile)
	if profile.Ready or player.Parent == nil then
		return
	end
	profile.Ready = true
	player:SetAttribute("DataLoaded", true)
	for _, callback in readyCallbacks do
		task.spawn(callback, player, profile.Data)
	end
end

-- Calls fireReady now if the player is Connected, or as soon as they become Connected.
local function fireReadyWhenConnected(player: Player, profile: Profile)
	if player.Presence == Enum.PlayerPresence.Connected then
		fireReady(player, profile)
		return
	end
	local connection: RBXScriptConnection
	connection = player:GetPropertyChangedSignal("Presence"):Connect(function()
		if player.Presence == Enum.PlayerPresence.Connected then
			connection:Disconnect()
			fireReady(player, profile)
		end
	end)
end

-- Returns the data, or nil and a reason. Takes the session lock on success.
local function loadRecord(player: Player): (PlayerData?, string?)
	local dataStore = store :: DataStore
	local key = keyFor(player)
	local userIds = { player.UserId }

	for attempt = 1, DataConfig.LoadAttempts do
		local lockedBy: string? = nil
		local loaded: PlayerData? = nil

		local ok, err = pcall(function()
			dataStore:UpdateAsync(key, function(old: Record?)
				local now = os.time()
				lockedBy = nil
				if old and old.Session and old.Session.JobId ~= JOB_ID then
					if now - old.Session.Time < DataConfig.SessionLockTimeout then
						lockedBy = old.Session.JobId
						return nil -- cancel the write; another server still holds it
					end
				end
				local record: Record = old
					or {
						SchemaVersion = DataConfig.SchemaVersion,
						Data = deepCopy(DataConfig.Template),
						Session = nil,
					}
				record.Session = { JobId = JOB_ID, Time = now }
				loaded = record.Data
				return record, userIds
			end)
		end)

		if ok and loaded then
			return loaded, nil
		end
		if player.Parent == nil then
			return nil, "left"
		end
		if ok and lockedBy then
			log(`{key} is locked by another server, waiting (try {attempt})`)
		else
			warn(`[DataService] Load failed for {key} (try {attempt}): {err}`)
		end
		task.wait(retryDelay(attempt))
	end
	return nil, "failed"
end

-- Writes the profile. With release = true, also gives up the session lock.
-- Returns true if the save was written (or there was nothing to write).
local saveView: ((Player, PlayerData) -> PlayerData)? = nil

local function saveProfile(player: Player, profile: Profile, release: boolean): boolean
	if not profile.Saved or profile.Released then
		return true
	end
	-- Wait for an autosave in progress, so the final save always goes last.
	while profile.Saving do
		task.wait()
	end
	if profile.Released then
		return true
	end
	profile.Saving = true

	local dataStore = store :: DataStore
	local userIds = { player.UserId }
	local data = if saveView then saveView(player, profile.Data) else profile.Data
	local saved = false

	for attempt = 1, DataConfig.SaveAttempts do
		local lostLock = false
		local ok, err = pcall(function()
			dataStore:UpdateAsync(profile.Key, function(old: Record?)
				lostLock = false
				if old and old.Session and old.Session.JobId ~= JOB_ID then
					lostLock = true
					return nil -- another server took over; never overwrite its data
				end
				local record: Record = {
					SchemaVersion = DataConfig.SchemaVersion,
					Data = data,
					Session = if release then nil else { JobId = JOB_ID, Time = os.time() },
				}
				return record, userIds
			end)
		end)
		if ok then
			if lostLock then
				warn(`[DataService] {profile.Key}: another server holds the lock, save skipped`)
			end
			saved = not lostLock
			break
		end
		warn(`[DataService] Save failed for {profile.Key} (try {attempt}): {err}`)
		if attempt < DataConfig.SaveAttempts then
			task.wait(retryDelay(attempt))
		end
	end

	if release then
		profile.Released = true
	end
	profile.Saving = false
	return saved
end

local function onPlayerAdded(player: Player)
	local key = keyFor(player)
	local data: PlayerData?
	local saved = true

	if store then
		local reason: string?
		data, reason = loadRecord(player)
		if not data then
			if reason ~= "left" then
				warn(`[DataService] Could not load {key}; kicking so no progress is lost`)
				player:Kick("Your save couldn't be loaded. Please rejoin in a minute.")
			end
			wakeWaiters(player)
			return
		end
	else
		data = deepCopy(DataConfig.Template)
		saved = false
	end

	local playerData = data :: PlayerData
	reconcile(playerData, DataConfig.Template)

	local profile: Profile = {
		Data = playerData,
		Key = key,
		Saved = saved,
		Saving = false,
		Released = false,
		Ready = false,
	}

	-- The player left while loading: give the lock back and stop.
	if player.Parent == nil then
		saveProfile(player, profile, true)
		wakeWaiters(player)
		return
	end

	profiles[player] = profile
	log(`Loaded {key}{if saved then "" else " (Studio, not saved)"}`)
	wakeWaiters(player)
	fireReadyWhenConnected(player, profile)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	local ok = saveProfile(player, profile, true)
	if profile.Saved then
		log(`Saved {profile.Key} on leave{if ok then "" else " (FAILED)"}`)
	end
	profiles[player] = nil
end

local function autosaveLoop()
	while true do
		task.wait(DataConfig.AutosaveInterval)
		if closing then
			return
		end
		for player, profile in profiles do
			task.spawn(saveProfile, player, profile, false)
		end
	end
end

local function onClose()
	closing = true
	local pending = 0
	for player, profile in profiles do
		pending += 1
		task.spawn(function()
			saveProfile(player, profile, true)
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < DataConfig.CloseTimeout do
		task.wait()
	end
	if pending > 0 then
		warn(`[DataService] {pending} save(s) did not finish before shutdown`)
	elseif next(profiles) then
		log("Saved all players on shutdown")
	end
end

-- Public API ----------------------------------------------------------------

-- The player's live data table, or nil if it hasn't loaded (or they've left).
function DataService.GetData(player: Player): PlayerData?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- Yields until the player's data has loaded. Returns nil if loading failed or they left.
function DataService.WaitForData(player: Player): PlayerData?
	local profile = profiles[player]
	if profile then
		return profile.Data
	end
	if player.Parent == nil then
		return nil
	end
	local waiters = loadingWaiters[player]
	if not waiters then
		waiters = {}
		loadingWaiters[player] = waiters
	end
	table.insert(waiters, coroutine.running())
	coroutine.yield()
	return DataService.GetData(player)
end

-- True once the player's data is loaded and they are Connected.
function DataService.IsReady(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and profile.Ready
end

-- Runs callback(player, data) for every player once their data is loaded and they are Connected,
-- including players who are already ready. This is where gameplay for a player should start.
function DataService.OnPlayerReady(callback: (Player, PlayerData) -> ())
	table.insert(readyCallbacks, callback)
	for player, profile in profiles do
		if profile.Ready then
			task.spawn(callback, player, profile.Data)
		end
	end
end

-- Saves now without releasing the lock, for example after a big purchase. Yields.
-- `view` returns what to write instead of a player's data. Only for DebugService, which lends out things for a test.
function DataService.SetSaveView(view: (Player, PlayerData) -> PlayerData)
	saveView = view
end

function DataService.SaveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	return saveProfile(player, profile, false)
end

function DataService.Start()
	local ok, result = pcall(function()
		local dataStore = DataStoreService:GetDataStore(DataConfig.StoreName)
		if IS_STUDIO then
			-- With Studio API access off, opening the store works but every request fails.
			dataStore:GetAsync("StudioAccessCheck")
		end
		return dataStore
	end)
	if IS_STUDIO and workspace:GetAttribute("TestNewPlayer") == true then
		log("TestNewPlayer is on: everyone starts as a new player and nothing is loaded or saved")
	elseif ok then
		store = result
	elseif IS_STUDIO then
		warn(
			"[DataService] DataStores unavailable in Studio, using unsaved profiles. "
				.. "Turn on Game Settings > Security > Enable Studio Access to API Services to test saving."
		)
	else
		error(`[DataService] Could not open the data store: {result}`)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	game:BindToClose(onClose)
	task.spawn(autosaveLoop)
	log(`Started (store "{DataConfig.StoreName}", autosave every {DataConfig.AutosaveInterval}s)`)
end

return DataService
