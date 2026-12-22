--!strict
-- AtmosphereController: blends the sky and lighting to the look of the zone the player is nearest to
-- (ZoneLookConfig), and keeps the game smooth on weak phones.
--
-- Low Performance mode (player attribute LowPerformance): bloom and sun rays off, thinner haze, and the small
-- scenery (Workspace.Scenery.Detail) is removed on this client. It is switched on automatically when the first
-- seconds of play average under LowFpsThreshold frames per second, and can be set by any future settings menu.
-- Client only: lighting is local, nothing here touches the server or the game rules.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local ZoneLookConfig = require(ReplicatedStorage.Shared.Config.ZoneLookConfig)

local AtmosphereController = {}

local player = Players.LocalPlayer

local WARMUP_SECONDS = 6 -- let the character and the map load before measuring
local MEASURE_SECONDS = 8
local LOW_FPS_THRESHOLD = 28

local currentZone = 0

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

local function applyLook(zoneId: number, instant: boolean)
	local look = ZoneLookConfig.Looks[zoneId]
	if not look then
		return
	end
	local atmosphere = findOrCreate("Atmosphere", "Atmosphere") :: Atmosphere
	local bloom = findOrCreate("BloomEffect", "Bloom") :: BloomEffect
	local low = lowPerformance()
	local tweenInfo = TweenInfo.new(if instant then 0 else ZoneLookConfig.BlendSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

	TweenService:Create(Lighting, tweenInfo, {
		ClockTime = look.ClockTime,
		Brightness = look.Brightness,
		Ambient = look.Ambient,
		OutdoorAmbient = look.OutdoorAmbient,
	}):Play()
	TweenService:Create(atmosphere, tweenInfo, {
		Color = look.AtmosphereColor,
		Decay = look.AtmosphereDecay,
		Density = if low then look.AtmosphereDensity * 0.6 else look.AtmosphereDensity,
		Haze = if low then look.AtmosphereHaze * 0.5 else look.AtmosphereHaze,
		Glare = look.AtmosphereGlare,
	}):Play()
	TweenService:Create(bloom, tweenInfo, { Intensity = look.BloomIntensity }):Play()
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
		dof.Enabled = false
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

local function nearestZone(): number
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return if currentZone == 0 then 1 else currentZone
	end
	local best, bestDistance = 1, math.huge
	for zoneId, zone in ZoneConfig.Zones do
		local distance = (Vector3.new(zone.Origin.X, 0, zone.Origin.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
		if distance < bestDistance then
			best, bestDistance = zoneId, distance
		end
	end
	return best
end

-- Averages the frame rate for a few seconds after the game loads and turns Low Performance on if it is poor.
local function measureFrameRate()
	task.wait(WARMUP_SECONDS)
	if lowPerformance() then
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
	if fps < LOW_FPS_THRESHOLD then
		player:SetAttribute("LowPerformance", true)
	end
end

function AtmosphereController.Start()
	Lighting.ExposureCompensation = 0
	findOrCreate("Atmosphere", "Atmosphere")
	currentZone = 1
	applyLook(1, true)
	applyPerformanceMode()

	player:GetAttributeChangedSignal("LowPerformance"):Connect(applyPerformanceMode)

	task.spawn(function()
		while true do
			local zoneId = nearestZone()
			if zoneId ~= currentZone then
				currentZone = zoneId
				applyLook(zoneId, false)
			end
			task.wait(ZoneLookConfig.CheckInterval)
		end
	end)
	task.spawn(measureFrameRate)
end

return AtmosphereController
