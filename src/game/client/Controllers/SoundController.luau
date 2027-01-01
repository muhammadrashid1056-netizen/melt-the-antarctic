--!strict
-- SoundController: all game audio, through the Audio API (AudioPlayer, Wire, AudioDeviceOutput), not Sound.
--   Effects: each sound has a few AudioPlayers, made at the start so the first play is not late. Played at a place they
--   go through an AudioEmitter there (the camera hears it); without a place they go straight to the output.
--   Music: two players that cross-fade as you move between zones.
--   Volumes: SoundConfig volume x the player's setting (Player.SettingsData Music and Sfx).
--   Sounds without clips in SoundConfig are skipped. The loops of the tools are ToolSound.
-- Public: SoundController.Play(name, position?, loudness?), Bed(name, loudness, seconds, pitch?), Stop(name, seconds), SetReach(emitter, range), GetSfxVolume().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SettingsConfig = require(ReplicatedStorage.Shared.Config.SettingsConfig)
local SoundConfig = require(ReplicatedStorage.Shared.Config.SoundConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local SoundController = {}

local player = Players.LocalPlayer
local DEFAULT_VOICES = 3

type Voice = { Audio: AudioPlayer, From: number, To: number?, Flat: Wire, Place: Attachment? }

local root: Folder
local output: AudioLimiter -- on the way to the speakers
local settings: Instance?
local pools: { [string]: { Voice } } = {}
local lastVoice: { [string]: Voice } = {}
local nextAt: { [string]: number } = {}
local rng = Random.new()

local function setting(key: string): number
	local value = if settings then settings:GetAttribute(key) else nil
	return if type(value) == "number" then value else (SettingsConfig.Defaults[key] :: number)
end

function SoundController.GetSfxVolume(): number
	return setting("Sfx")
end

-- Full volume close by, then quieter up to `range` studs.
function SoundController.SetReach(emitter: AudioEmitter, range: number)
	local near = SoundConfig.NearRange
	emitter:SetDistanceAttenuation({
		[0] = 1,
		[near] = 1,
		[near + (range - near) * 0.3] = 0.5,
		[near + (range - near) * 0.65] = 0.17,
		[range] = 0,
	})
end

local function wire(from: Instance, to: Instance): Wire
	local new = Instance.new("Wire")
	new.SourceInstance = from
	new.TargetInstance = to
	new.Parent = from
	return new
end

local function newPlayer(assetId: string, looped: boolean): (AudioPlayer, Wire)
	local audio = Instance.new("AudioPlayer")
	audio.Asset = assetId
	audio.Looping = looped
	audio.Volume = 0
	audio.Parent = root
	return audio, wire(audio, output)
end

local function buildPool(name: string, info: SoundConfig.Sfx)
	local pool: { Voice } = {}
	for number = 1, if #info.Clips == 0 then 0 else math.max(#info.Clips, info.Voices or if info.Loop then 1 else DEFAULT_VOICES) do
		local clip = info.Clips[(number - 1) % #info.Clips + 1]
		local audio, flat = newPlayer(`rbxassetid://{clip.Id}`, info.Loop == true)
		local tone = info.Tone
		if tone and info.Loop then
			local shaper = Instance.new("AudioEqualizer")
			shaper.LowGain, shaper.MidGain, shaper.HighGain = tone.Low, tone.Mid, tone.High
			shaper.MidRange = NumberRange.new(tone.From, tone.To)
			shaper.Parent = root
			flat.TargetInstance = shaper
			wire(shaper, output)
		end
		if clip.From or clip.To then
			audio.PlaybackRegion = NumberRange.new(clip.From or 0, clip.To or 60)
			if info.Loop then
				audio.LoopRegion = audio.PlaybackRegion
			end
		end
		local place: Attachment? = nil
		if info.Range then
			local spot = Instance.new("Attachment")
			spot.Name = "Sound"
			spot.Parent = workspace.Terrain
			local emitter = Instance.new("AudioEmitter")
			SoundController.SetReach(emitter, info.Range)
			emitter.Parent = spot
			wire(audio, emitter)
			place = spot
		end
		table.insert(pool, { Audio = audio, From = clip.From or 0, To = clip.To, Flat = flat, Place = place })
	end
	pools[name] = pool
end

-- A voice that is free and was not the last one, or else any of them.
local function pickVoice(name: string, pool: { Voice }): Voice
	local start = rng:NextInteger(1, #pool)
	for offset = 0, #pool - 1 do
		local voice = pool[(start + offset - 1) % #pool + 1]
		if not voice.Audio.IsPlaying and voice ~= lastVoice[name] then
			return voice
		end
	end
	return pool[start]
end

-- Swells at the start and dies away before the end of the clip, so nothing stops abruptly.
local function fadeAlong(voice: Voice, times: { In: number, Out: number }, volume: number)
	local audio = voice.Audio
	task.spawn(function()
		while audio.IsPlaying do
			local done = (audio.TimePosition - voice.From) / audio.PlaybackSpeed
			local left = ((voice.To or audio.TimeLength) - audio.TimePosition) / audio.PlaybackSpeed
			audio.Volume = volume * math.clamp(done / times.In, 0, 1) * math.clamp(left / times.Out, 0, 1) ^ 1.5
			task.wait()
		end
	end)
end

-- `position`: where it is heard from, for sounds with a Range. `loudness`: 1 = as in SoundConfig.
function SoundController.Play(name: string, position: Vector3?, loudness: number?)
	local info, pool = SoundConfig.Sfx[name], pools[name]
	if not info or not pool or #pool == 0 then
		return
	end
	local now = os.clock()
	if now < (nextAt[name] or 0) then
		return
	end
	if position and info.Range and (position - workspace.CurrentCamera.CFrame.Position).Magnitude > info.Range then
		return
	end
	local jitter = SoundConfig.IntervalJitter
	nextAt[name] = now + info.MinInterval * rng:NextNumber(1 - jitter, 1 + jitter)
	local voice = pickVoice(name, pool)
	if info.Fade and voice.Audio.IsPlaying then
		return -- let it finish
	end
	lastVoice[name] = voice
	if voice.Place and position then
		voice.Place.WorldPosition = position
	end
	voice.Flat.TargetInstance = if voice.Place and position then nil else output
	local audio = voice.Audio
	audio.Volume = math.min(info.Volume * (loudness or 1) * setting("Sfx"), 3)
	audio.PlaybackSpeed = rng:NextNumber(info.PitchMin, info.PitchMax)
	audio.TimePosition = voice.From
	local volume = audio.Volume
	if info.Fade then
		audio.Volume = 0
	end
	audio:Play()
	if info.Fade then
		fadeAlong(voice, info.Fade, volume)
	end
end

-- A sound that goes on (SoundConfig Loop): starts it if it is silent, and brings it to `loudness` over `seconds`. Stop ends it.
-- `pitch`: 1 as in SoundConfig; higher sounds nearer.
function SoundController.Bed(name: string, loudness: number, seconds: number, pitch: number?)
	local info, voice = SoundConfig.Sfx[name], (pools[name] or {})[1]
	if not info or not voice then
		return
	end
	local audio = voice.Audio
	if not audio.IsPlaying then
		audio.Volume = 0
		audio.PlaybackSpeed = info.PitchMin
		audio.TimePosition = voice.From
		audio:Play()
	end
	TweenService:Create(audio, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Volume = math.min(info.Volume * loudness * setting("Sfx"), 3), PlaybackSpeed = info.PitchMin * (pitch or 1) }):Play()
end

-- Fades out what is still sounding of a long sound.
function SoundController.Stop(name: string, seconds: number)
	for _, voice in pools[name] or {} do
		local audio = voice.Audio
		if audio.IsPlaying then
			local tween = TweenService:Create(audio, TweenInfo.new(seconds), { Volume = 0 })
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed then
					audio:Stop()
				end
			end)
			tween:Play()
		end
	end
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
	return ZoneConfig.Nearest(part.Position)
end

-- Hooks ----------------------------------------------------------------------------------------------------------------

-- `placed`: the event's first value is the position of the sound.
local function listen(remotes: Instance, remoteName: string, soundName: string, placed: boolean?)
	task.spawn(function()
		local remote = remotes:WaitForChild(remoteName, 30)
		if remote and remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(function(position: unknown)
				SoundController.Play(soundName, if placed and typeof(position) == "Vector3" then position else nil)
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
			SoundController.Play("BlockBreak", position)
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
			SoundController.Play("BlockBreak", block.Position)
		elseif type(last) == "number" and hp < last then
			SoundController.Play("MeltHit", block.Position)
		end
		last = hp
	end)
end

function SoundController.Start()
	root = Instance.new("Folder")
	root.Name = "GameAudio"
	root.Parent = SoundService
	local speakers = Instance.new("AudioDeviceOutput")
	speakers.Parent = root
	-- Everything goes through it: many loud sounds at once never distort.
	output = Instance.new("AudioLimiter")
	output.MaxLevel = -1
	output.Parent = root
	wire(output, speakers)
	for name, info in SoundConfig.Sfx do
		buildPool(name, info)
	end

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
	listen(remotes, "IcicleWarning", "Warning", true)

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
