--!strict
-- SnowController: life in the snow around the camera, on this client only. Small glints twinkle where the sun catches the
-- snow, and now and then the wind lifts a thin veil of powder off the surface. Both only appear on snow (terrain with
-- the Snow material), so they disappear where it has melted. Low Performance: off.
-- Zones in ZoneLookConfig.Snowfall also get soft falling snow, until they are thawed (less of it in Low Performance).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ZoneLookConfig = require(ReplicatedStorage.Shared.Config.ZoneLookConfig)

local SnowController = {}

local POOL = 8 -- emitters move with their point, so each point of one frame needs its own

local player = Players.LocalPlayer
local onTerrain = RaycastParams.new()
onTerrain.FilterType = Enum.RaycastFilterType.Include
onTerrain.FilterDescendantsInstances = { workspace.Terrain }
onTerrain.IgnoreWater = true

local function makePool(name: string, setUp: (ParticleEmitter) -> ()): () -> (Attachment, ParticleEmitter)
	local points: { Attachment } = {}
	for _ = 1, POOL do
		local point = Instance.new("Attachment")
		point.Name = name
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		setUp(emitter)
		emitter.Parent = point
		point.Parent = workspace.Terrain
		table.insert(points, point)
	end
	local last = 0
	return function()
		last = last % POOL + 1
		return points[last], points[last]:FindFirstChildOfClass("ParticleEmitter") :: ParticleEmitter
	end
end

-- A random spot of snow in front of the camera, more often close by.
local function findSnow(near: number, far: number): Vector3?
	local camera = workspace.CurrentCamera.CFrame
	local look = camera.LookVector
	local angle = math.atan2(look.Z, look.X) + (math.random() - 0.5) * math.rad(100)
	local distance = near + (far - near) * math.random() ^ 1.6
	local from = camera.Position + Vector3.new(math.cos(angle) * distance, 12, math.sin(angle) * distance)
	local hit = workspace:Raycast(from, Vector3.new(0, -50, 0), onTerrain)
	return if hit and hit.Material == Enum.Material.Snow then hit.Position else nil
end

-- Flakes fall from a flat box that stays above the camera. None under a roof.
local function startSnowfall()
	local box = Instance.new("Part")
	box.Name = "Snowfall"
	box.Size = ZoneLookConfig.SnowfallBox
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	local flakes = Instance.new("ParticleEmitter")
	flakes.Texture = "rbxasset://textures/particles/smoke_main.dds" -- soft dots, not stars
	flakes.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
	flakes.LightEmission = 0
	flakes.LightInfluence = 0.4
	flakes.Shape = Enum.ParticleEmitterShape.Box
	flakes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	flakes.EmissionDirection = Enum.NormalId.Bottom
	flakes.Speed = NumberRange.new(4, 7)
	flakes.SpreadAngle = Vector2.new(18, 18)
	flakes.Acceleration = MeltConfig.Wind * 0.25
	flakes.Lifetime = NumberRange.new(6, 8)
	flakes.RotSpeed = NumberRange.new(-60, 60)
	flakes.Size = NumberSequence.new(0.28, 0.2)
	flakes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.15), NumberSequenceKeypoint.new(0.85, 0.25), NumberSequenceKeypoint.new(1, 1) })
	flakes.Enabled = false
	flakes.Parent = box
	box.Parent = workspace

	local zones = workspace:WaitForChild("Zones")
	while true do
		local zoneId = player:GetAttribute("LookZone")
		local rate = if type(zoneId) == "number" then ZoneLookConfig.Snowfall[zoneId] else nil
		if workspace:GetAttribute("UnderTheSea") then
			rate = nil -- the opening goes under for a moment (KettleStage)
		end
		local zone = zones:FindFirstChild(`Zone{zoneId}`)
		local wanted = rate ~= nil and not (zone and zone:GetAttribute("Thawed") == true)
		if wanted then
			local camera = workspace.CurrentCamera.CFrame
			wanted = workspace:Raycast(camera.Position, Vector3.new(0, 60, 0), onTerrain) == nil
			local ahead = Vector3.new(camera.LookVector.X, 0, camera.LookVector.Z) * 24
			box.Position = camera.Position + ahead + Vector3.new(0, ZoneLookConfig.SnowfallHeight, 0)
			flakes.Rate = (rate or 0) * (if player:GetAttribute("LowPerformance") == true then 0.35 else 1)
		end
		flakes.Enabled = wanted
		task.wait(0.2)
	end
end

function SnowController.Start()
	task.spawn(startSnowfall)
	local nextGlint = makePool("SnowGlint", function(emitter)
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 225, 255))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Brightness = 1.4
		emitter.Speed = NumberRange.new(0)
		emitter.Lifetime = NumberRange.new(0.5, 1.1)
		emitter.Rotation = NumberRange.new(0, 90)
		emitter.RotSpeed = NumberRange.new(-50, 50)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.34, 0.14), NumberSequenceKeypoint.new(1, 0) })
	end)
	local nextVeil = makePool("SnowVeil", function(emitter)
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255))
		emitter.LightInfluence = 0.8
		emitter.Lifetime = NumberRange.new(2.2, 3.4)
		emitter.Speed = NumberRange.new(0)
		emitter.Acceleration = MeltConfig.Wind * 1.4
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-12, 12)
		emitter.Size = NumberSequence.new(1.5, 7)
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.82), NumberSequenceKeypoint.new(1, 1) })
	end)

	local glints, veils = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		if player:GetAttribute("LowPerformance") == true then
			return
		end
		glints = math.min(glints + dt * MeltConfig.GlintsPerSecond, POOL)
		veils = math.min(veils + dt * MeltConfig.VeilsPerSecond, POOL)
		while glints >= 1 do
			glints -= 1
			local spot = findSnow(18, 50) -- not close by: there they look like sparkles that come out of the tool
			if spot then
				local point, emitter = nextGlint()
				point.WorldPosition = spot + Vector3.new(0, 0.12, 0)
				emitter:Emit(1)
			end
		end
		while veils >= 1 do
			veils -= 1
			local spot = findSnow(12, 60)
			if spot then
				local point, emitter = nextVeil()
				point.WorldPosition = spot + Vector3.new(0, 0.5, 0)
				emitter:Emit(1)
			end
		end
	end)
end

return SnowController
