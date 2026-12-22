--!strict
-- SoundController: all game audio, through the Audio API (AudioPlayer, Wire, AudioDeviceOutput), not Sound.
--   Effects: one small pool of AudioPlayers per effect (each wired to one AudioDeviceOutput), with a minimum interval and a
--   little random pitch. Music: two players that cross-fade as you move between zones.
--   Volumes: SoundConfig volume x the player's setting (Player.SettingsData Music and Sfx), updated live.
--   Sounds with no Id in SoundConfig are skipped, so the system is ready before the audio is chosen.
-- Everything here is 2D (no positions). Public: SoundController.Play(name).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SettingsConfig = require(ReplicatedStorage.Shared.Config.SettingsConfig)
local SoundConfig = require(ReplicatedStorage.Shared.Config.SoundConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local SoundController = {}

local player = Players.LocalPlayer
local POOL_SIZE = 3

local root: Folder
local output: AudioDeviceOutput
local settings: Instance?
local pools: { [string]: { players: { AudioPlayer }, next: number } } = {}
local lastPlayed: { [string]: number } = {}
local rng = Random.new()

local function setting(key: string): number
	local value = if settings then settings:GetAttribute(key) else nil
	return if type(value) == "number" then value else (SettingsConfig.Defaults[key] :: number)
end

local function newPlayer(assetId: string, looped: boolean): AudioPlayer
	local audio = Instance.new("AudioPlayer")
	audio.Asset = assetId
	audio.Looping = looped
	audio.Volume = 0
	audio.Parent = root
	local wire = Instance.new("Wire")
	wire.SourceInstance = audio
	wire.TargetInstance = output
	wire.Parent = audio
	return audio
end

function SoundController.Play(name: string)
	local info = SoundConfig.Sfx[name]
	if not info or info.Id == "" then
		return
	end
	local now = os.clock()
	if now - (lastPlayed[name] or -1e9) < info.MinInterval then
		return
	end
	lastPlayed[name] = now
	local pool = pools[name]
	if not pool then
		pool = { players = {}, next = 1 }
		for _ = 1, POOL_SIZE do
			table.insert(pool.players, newPlayer(info.Id, false))
		end
		pools[name] = pool
	end
	local audio = pool.players[pool.next]
	pool.next = pool.next % POOL_SIZE + 1
	audio.Volume = info.Volume * setting("Sfx")
	audio.PlaybackSpeed = rng:NextNumber(info.PitchMin, info.PitchMax)
	audio.TimePosition = 0
	audio:Play()
end

-- Music ----------------------------------------------------------------------------------------------------------------

local musicPlayers: { [number]: AudioPlayer } = {}
local currentTrack: number? = nil -- zone id whose track is playing

local function trackVolume(zoneId: number): number
	local track = SoundConfig.Music[zoneId]
	return if track then track.Volume * setting("Music") else 0
end

local function fade(audio: AudioPlayer, to: number, stopAfter: boolean)
	local tween = TweenService:Create(audio, TweenInfo.new(SoundConfig.MusicFadeSeconds), { Volume = to })
	tween:Play()
	if stopAfter then
		tween.Completed:Once(function()
			if audio.Volume <= 0.001 then
				audio:Stop()
			end
		end)
	end
end

local function setMusicZone(zoneId: number?)
	if zoneId == currentTrack then
		return
	end
	if currentTrack and musicPlayers[currentTrack] then
		fade(musicPlayers[currentTrack], 0, true)
	end
	currentTrack = zoneId
	local track = if zoneId then SoundConfig.Music[zoneId] else nil
	if not zoneId or not track or track.Id == "" then
		return
	end
	local audio = musicPlayers[zoneId]
	if not audio then
		audio = newPlayer(track.Id, true)
		musicPlayers[zoneId] = audio
	end
	audio.Volume = 0
	audio:Play()
	fade(audio, trackVolume(zoneId), false)
end

local function nearestZone(): number?
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local best, bestDistance = 1, math.huge
	for zoneId, zone in ZoneConfig.Zones do
		local distance = (Vector3.new(zone.Origin.X, 0, zone.Origin.Z) - Vector3.new(part.Position.X, 0, part.Position.Z)).Magnitude
		if distance < bestDistance then
			best, bestDistance = zoneId, distance
		end
	end
	return best
end

-- Hooks ----------------------------------------------------------------------------------------------------------------

local function listen(remotes: Instance, remoteName: string, soundName: string)
	task.spawn(function()
		local remote = remotes:WaitForChild(remoteName, 30)
		if remote and remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(function()
				SoundController.Play(soundName)
			end)
		end
	end)
end

local function watchButton(button: Instance)
	if button:IsA("GuiButton") then
		button.Activated:Connect(function()
			SoundController.Play("UiClick")
		end)
	end
end

-- Melting: every block's Hp attribute changes on a hit, and goes to 0 when it breaks (see MeltEffectsController).
local function watchBlock(block: Instance)
	if not block:IsA("BasePart") or block:GetAttribute("Hp") == nil then
		return
	end
	local last = block:GetAttribute("Hp")
	local broke = false
	local position = block.Position
	-- A big hit can remove the block in the same frame the Hp change would arrive, so a block removed close by also counts
	-- as a break (a block streaming out of view is far away, so it stays silent).
	block.AncestryChanged:Connect(function(_, parent)
		if parent ~= nil or broke then
			return
		end
		broke = true
		local character = player.Character
		local part = character and character:FindFirstChild("HumanoidRootPart")
		if part and part:IsA("BasePart") and (part.Position - position).Magnitude <= SoundConfig.BreakHearDistance then
			SoundController.Play("BlockBreak")
		end
	end)
	block:GetAttributeChangedSignal("Hp"):Connect(function()
		local hp = block:GetAttribute("Hp")
		local character = player.Character
		local part = character and character:FindFirstChild("HumanoidRootPart")
		if type(hp) ~= "number" or not part or not part:IsA("BasePart") then
			return
		end
		if (part.Position - block.Position).Magnitude > SoundConfig.HearDistance then
			last = hp
			return
		end
		if hp <= 0 then
			broke = true
			SoundController.Play("BlockBreak")
		elseif type(last) == "number" and hp < last then
			SoundController.Play("MeltHit")
		end
		last = hp
	end)
end

function SoundController.Start()
	root = Instance.new("Folder")
	root.Name = "GameAudio"
	root.Parent = SoundService
	output = Instance.new("AudioDeviceOutput")
	output.Parent = root

	settings = player:WaitForChild("SettingsData", 30)
	if settings then
		-- A volume change applies at once to the music that is playing.
		settings:GetAttributeChangedSignal("Music"):Connect(function()
			if currentTrack and musicPlayers[currentTrack] then
				musicPlayers[currentTrack].Volume = trackVolume(currentTrack)
			end
		end)
	end

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	listen(remotes, "ShardsCollected", "Pickup")
	listen(remotes, "Sold", "Sell")
	listen(remotes, "Notice", "Notice")
	listen(remotes, "Announce", "Notice")
	listen(remotes, "PaidEggHatched", "Hatch")
	listen(remotes, "EventStarted", "EventStart")
	listen(remotes, "IcicleWarning", "Warning")
	listen(remotes, "GrenadeBlast", "Blast")

	local gui = player:WaitForChild("PlayerGui")
	for _, descendant in gui:GetDescendants() do
		watchButton(descendant)
	end
	gui.DescendantAdded:Connect(watchButton)

	local zones = workspace:WaitForChild("Zones")
	for _, descendant in zones:GetDescendants() do
		watchBlock(descendant)
	end
	zones.DescendantAdded:Connect(watchBlock)

	task.spawn(function()
		while true do
			setMusicZone(nearestZone())
			task.wait(SoundConfig.ZoneCheckSeconds)
		end
	end)
end

return SoundController
