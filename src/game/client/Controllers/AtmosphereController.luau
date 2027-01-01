--!strict
-- AtmosphereController: blends the sky and lighting to the look of the zone the player is in
-- (ZoneLookConfig), and keeps the game smooth on weak phones.
--
-- The look is the zone's look (ZoneLookConfig.Looks) with the running event's look laid over it (EventLooks), when
-- the event is in the zone the player is in. EventEffectsController adds the particles and aurora for those events.
-- The place's Lighting is set to the Realistic style and PrioritizeLightingQuality in Studio (scripts cannot set
-- LightingStyle), which gives the soft shadows and the sky reflections on the ice.
--
-- Low Performance mode (player attribute LowPerformance): bloom, sun rays and depth of field off, thinner haze,
-- fewer clouds, and the small scenery (Workspace.Scenery.Detail) is removed on this client. It is switched on automatically when the first
-- seconds of play average under LowFpsThreshold frames per second, and can be set by any future settings menu.
-- Client only: lighting is local, nothing here touches the server or the game rules.

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local ZoneLookConfig = require(ReplicatedStorage.Shared.Config.ZoneLookConfig)
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local EventEffectsController = require(script.Parent:WaitForChild("EventEffectsController"))

local AtmosphereController = {}

local player = Players.LocalPlayer

local WARMUP_SECONDS = 6 -- let the character and the map load before measuring
local MEASURE_SECONDS = 8
local LOW_FPS_THRESHOLD = 28

local currentZone = 0
local currentEvent: string? = nil -- an event whose look is laid over the zone's
local eventState: Folder? = nil
local storyLook: { [string]: any }? = nil -- a scene of the story has the sky: laid over everything

local function isThawed(zoneId: number): boolean
	local zones = workspace:FindFirstChild("Zones")
	local folder = zones and zones:FindFirstChild(`Zone{zoneId}`)
	return folder ~= nil and folder:GetAttribute("Thawed") == true
end

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function findOrCreate(className: string, name: string): Instance
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created
end

local FACES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }
local clearSky: { [string]: any }? = nil -- the place's own sky
local wantedSky = ""

local function setSky(sky: Sky, name: string)
	local face = sky :: any
	if not clearSky then
		local own: { [string]: any } = { Bodies = sky.CelestialBodiesShown }
		for _, side in FACES do
			own[side] = face["Skybox" .. side]
		end
		clearSky = own
	end
	local own = clearSky :: { [string]: any }
	local pictures = ZoneLookConfig.Skies[name] :: any
	for _, side in FACES do
		face["Skybox" .. side] = (pictures or own)[side]
	end
	sky.CelestialBodiesShown = if pictures then false else own.Bodies
	sky.SkyboxOrientation = Vector3.new(0, if pictures then pictures.Turn or 0 else 0, 0)
end

-- A sky picture cannot blend, so it changes halfway through the blend of everything else.
local function changeSky(sky: Sky, name: string, seconds: number)
	if name == wantedSky then
		return
	end
	wantedSky = name
	if seconds <= 0 then
		setSky(sky, name)
		return
	end
	task.delay(seconds / 2, function()
		if wantedSky == name then
			setSky(sky, name)
		end
	end)
end

-- Loads the pictures the zones use early, so a change never shows an empty sky.
local function preloadSkies()
	local pictures = {}
	for _, sky in ZoneLookConfig.Skies :: any do
		for _, side in FACES do
			table.insert(pictures, sky[side])
		end
	end
	if #pictures > 0 then
		ContentProvider:PreloadAsync(pictures)
	end
end

local function applyLook(zoneId: number, instant: boolean, blend: number?)
	player:SetAttribute("LookZone", zoneId) -- for SnowController; only on this client
	local look = ZoneLookConfig.Resolve(zoneId, currentEvent, isThawed(zoneId))
	if storyLook then
		look = table.clone(look)
		for key, value in storyLook do
			(look :: any)[key] = value
		end
	end
	local atmosphere = findOrCreate("Atmosphere", "Atmosphere") :: Atmosphere
	local bloom = findOrCreate("BloomEffect", "Bloom") :: BloomEffect
	local correction = findOrCreate("ColorCorrectionEffect", "ColorCorrection") :: ColorCorrectionEffect
	local rays = findOrCreate("SunRaysEffect", "SunRays") :: SunRaysEffect
	local dof = findOrCreate("DepthOfFieldEffect", "DepthOfField") :: DepthOfFieldEffect
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds", workspace.Terrain)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local water = look.Water or ZoneLookConfig.Water
	local low = lowPerformance()
	local seconds = if instant then 0 else (if currentEvent then ZoneLookConfig.EventBlendSeconds else blend or ZoneLookConfig.BlendSeconds)
	local tweenInfo = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

	TweenService:Create(Lighting, tweenInfo, {
		ClockTime = look.ClockTime,
		GeographicLatitude = look.Latitude or 0,
		Brightness = look.Brightness,
		ExposureCompensation = look.Exposure,
		Ambient = look.Ambient,
		OutdoorAmbient = look.OutdoorAmbient,
		ColorShift_Top = look.ColorShiftTop,
		ColorShift_Bottom = look.ColorShiftBottom,
		ShadowSoftness = look.ShadowSoftness,
	}):Play()
	local thin = low and storyLook == nil -- a scene keeps its fog
	TweenService:Create(atmosphere, tweenInfo, {
		Color = look.AtmosphereColor,
		Decay = look.AtmosphereDecay,
		Density = if thin then look.AtmosphereDensity * 0.6 else look.AtmosphereDensity,
		Haze = if thin then look.AtmosphereHaze * 0.5 else look.AtmosphereHaze,
		Glare = look.AtmosphereGlare,
		Offset = look.AtmosphereOffset,
	}):Play()
	TweenService:Create(bloom, tweenInfo, { Intensity = look.BloomIntensity, Threshold = look.BloomThreshold }):Play()
	TweenService:Create(correction, tweenInfo, { TintColor = look.Tint, Saturation = look.Saturation, Contrast = look.Contrast }):Play()
	TweenService:Create(rays, tweenInfo, { Intensity = look.SunRaysIntensity }):Play()
	TweenService:Create(dof, tweenInfo, { FarIntensity = look.DofFar }):Play()
	TweenService:Create(clouds, tweenInfo, {
		Cover = if low then look.CloudCover * 0.6 else look.CloudCover,
		Density = look.CloudDensity,
		Color = look.CloudColor,
	}):Play()
	TweenService:Create(workspace.Terrain, tweenInfo, {
		WaterColor = look.WaterColor or ZoneLookConfig.WaterColor,
		WaterTransparency = water.Transparency,
		WaterReflectance = water.Reflectance,
		WaterWaveSize = water.WaveSize,
		WaterWaveSpeed = water.WaveSpeed,
	}):Play()
	if sky then
		sky.StarCount = look.StarCount
		changeSky(sky, look.Sky, seconds)
	end
end

-- The sky of a story scene, laid over the look of Zone 1 (ZoneLookConfig.Look, or some of it). nil gives it back to the zone.
function AtmosphereController.SetStory(look: { [string]: any }?, seconds: number)
	storyLook = look
	applyLook(if look then 1 else math.max(currentZone, 1), seconds <= 0, seconds)
end

local function applyPerformanceMode()
	local low = lowPerformance()
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Enabled = not low
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Enabled = not low
	end
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = not low
	end
	if low then
		local scenery = workspace:FindFirstChild("Scenery")
		local detail = scenery and scenery:FindFirstChild("Detail")
		if detail then
			detail:Destroy() -- only on this client; the server never has it removed
		end
	end
	if currentZone ~= 0 then
		applyLook(currentZone, true)
	end
end

local function zoneHere(): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return if currentZone == 0 then 1 else currentZone
	end
	local here = 1
	for zoneId, start in ZoneLookConfig.StartsAt do
		if root.Position.Z >= start then
			here = zoneId
		end
	end
	if here >= 4 then
		-- The cavern lies under the last zone.
		here = if root.Position.Y < 0 then 4 elseif root.Position.Z >= ZoneLookConfig.OverCavern then 5 else 3
	end
	return here
end

-- Averages the frame rate for a few seconds after the game loads and turns Low Performance on if it is poor.
-- The player's Low Performance setting: "Auto" (measure and decide), "On" or "Off" (Player.SettingsData.Performance).
local function performanceSetting(): string
	local folder = player:FindFirstChild("SettingsData")
	local value = if folder then folder:GetAttribute("Performance") else nil
	return if type(value) == "string" then value else "Auto"
end

local function measureFrameRate(warmup: boolean)
	if warmup then
		task.wait(WARMUP_SECONDS)
	end
	if lowPerformance() or performanceSetting() ~= "Auto" then
		return
	end
	local frames, elapsed = 0, 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		frames += 1
		elapsed += dt
	end)
	task.wait(MEASURE_SECONDS)
	connection:Disconnect()
	local fps = if elapsed > 0 then frames / elapsed else 60
	player:SetAttribute("MeasuredFps", math.floor(fps))
	if fps < LOW_FPS_THRESHOLD and performanceSetting() == "Auto" then
		player:SetAttribute("LowPerformance", true)
	end
end

-- The particles and ribbons for the running event, or the zone's own aurora.
local function showEffects()
	local own = ZoneLookConfig.Auroras[currentZone] == true
	EventEffectsController.SetActive(currentEvent or (if own then "AuroraNight" else nil), own)
end

-- The event whose look applies here: running, in the zone the player is in, and it has a look.
local function eventForHere(): string?
	local state = eventState
	if not state or state:GetAttribute("Active") ~= true then
		return nil
	end
	local eventId = state:GetAttribute("EventId")
	if type(eventId) ~= "string" or not ZoneLookConfig.EventLooks[eventId] then
		return nil
	end
	if eventId == "AuroraNight" and ZoneLookConfig.Auroras[currentZone] then
		return nil -- it already looks like that
	end
	return if state:GetAttribute("ZoneId") == currentZone then eventId else nil
end

local function refreshEvent()
	local eventId = eventForHere()
	if eventId ~= currentEvent then
		currentEvent = eventId
		showEffects()
		applyLook(currentZone, false)
	end
end

-- The sky waits for the giant of Zone 1: until this player's cutscene is over, or until it would be for the others.
local function waitForGiant(folder: Instance)
	local finaleAt = folder:GetAttribute("FinaleAt")
	if type(finaleAt) ~= "number" or folder:GetAttribute("WallStood") ~= true then
		return
	end
	local talk = folder:GetAttribute("Talk")
	local over = finaleAt + BeastConfig.CutsceneUntil + (if type(talk) == "number" then talk else 0)
	local watching = CameraController.IsCutscene()
	while folder:GetAttribute("Thawed") and workspace:GetServerTimeNow() < over do
		if watching and not CameraController.IsCutscene() then
			return
		end
		task.wait(0.2)
	end
end

function AtmosphereController.Start()
	findOrCreate("Atmosphere", "Atmosphere")
	currentZone = 1
	applyLook(1, true)
	task.spawn(preloadSkies)
	applyPerformanceMode()
	EventEffectsController.Start()

	eventState = ReplicatedStorage:WaitForChild("EventState") :: Folder
	for _, name in { "Active", "EventId", "ZoneId" } do
		(eventState :: Folder):GetAttributeChangedSignal(name):Connect(refreshEvent)
	end
	refreshEvent()

	player:GetAttributeChangedSignal("LowPerformance"):Connect(applyPerformanceMode)
	for zoneId in ZoneLookConfig.ThawedLooks do
		task.spawn(function()
			local folder = workspace:WaitForChild("Zones"):WaitForChild(`Zone{zoneId}`)
			folder:GetAttributeChangedSignal("Thawed"):Connect(function()
				if zoneId == BeastConfig.Zone and isThawed(zoneId) then
					waitForGiant(folder)
				end
				if currentZone == zoneId then
					applyLook(zoneId, false, ZoneLookConfig.ThawBlendSeconds)
				end
			end)
			if currentZone == zoneId and isThawed(zoneId) then
				applyLook(zoneId, true) -- joined after the finale
			end
		end)
	end

	task.spawn(function()
		while true do
			local zoneId = zoneHere()
			if zoneId ~= currentZone then
				local surfacing = math.min(zoneId, currentZone) == 4 and math.max(zoneId, currentZone) == 5
				currentZone = zoneId
				currentEvent = eventForHere()
				showEffects()
				applyLook(zoneId, false, if surfacing then ZoneLookConfig.SurfaceBlendSeconds else nil)
			end
			task.wait(ZoneLookConfig.CheckInterval)
		end
	end)
	-- Settings: "On" and "Off" decide by hand; "Auto" measures the frame rate (once at the start, and again when chosen).
	task.spawn(function()
		local folder = player:WaitForChild("SettingsData")
		local function apply()
			local setting = performanceSetting()
			if setting == "On" then
				player:SetAttribute("LowPerformance", true)
			elseif setting == "Off" then
				player:SetAttribute("LowPerformance", false)
			end
		end
		apply()
		folder:GetAttributeChangedSignal("Performance"):Connect(function()
			apply()
			if performanceSetting() == "Auto" then
				player:SetAttribute("LowPerformance", false)
				task.spawn(measureFrameRate, false)
			end
		end)
		measureFrameRate(true)
	end)
end

return AtmosphereController
