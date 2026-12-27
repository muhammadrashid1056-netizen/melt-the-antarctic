--!strict
-- CityStarsController: little stars hang in the air of Zone 2's village and around the castle. They drift, twinkle and fade
-- again, on this client only, in a box that stays ahead of the camera. Low Performance: fewer. Numbers: EffectsConfig.CityStars.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)

local CityStarsController = {}

local config = EffectsConfig.CityStars
local player = Players.LocalPlayer

-- Swells and shrinks slowly, twice while it lives.
local function twinkle(size: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, size, size * 0.3),
		NumberSequenceKeypoint.new(0.5, size * 0.55),
		NumberSequenceKeypoint.new(0.7, size, size * 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
end

local function newStars(color: Color3, size: number, brightness: number): ParticleEmitter
	local stars = Instance.new("ParticleEmitter")
	stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	stars.Color = ColorSequence.new(color)
	stars.LightEmission = 1
	stars.LightInfluence = 0
	stars.Brightness = brightness
	stars.Shape = Enum.ParticleEmitterShape.Box
	stars.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	stars.Speed = NumberRange.new(0.2, 0.9)
	stars.SpreadAngle = Vector2.new(180, 180)
	stars.Acceleration = Vector3.new(0, 0.08, 0)
	stars.Lifetime = config.Seconds
	stars.Rotation = NumberRange.new(-12, 12)
	stars.RotSpeed = NumberRange.new(-8, 8)
	stars.Size = twinkle(size)
	stars.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, config.Clear),
		NumberSequenceKeypoint.new(0.7, config.Clear),
		NumberSequenceKeypoint.new(1, 1),
	})
	stars.Enabled = false
	return stars
end

local function run()
	local box = Instance.new("Part")
	box.Name = "CityStars"
	box.Size = config.Box
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.CastShadow = false
	local rates: { [ParticleEmitter]: number } = {}
	for _, color in config.Colors do
		rates[newStars(color, config.Size, config.Brightness)] = config.Rate
	end
	rates[newStars(Color3.new(1, 1, 1), config.BigSize, config.Brightness)] = config.BigRate
	for stars in rates do
		stars.Parent = box
	end
	box.Parent = workspace
	while true do
		local camera = workspace.CurrentCamera.CFrame
		local at = camera.Position
		local inside = at:Max(config.Low):Min(config.High) == at
		if inside then
			local ahead = Vector3.new(camera.LookVector.X, 0, camera.LookVector.Z) * config.Ahead
			box.Position = at + ahead + Vector3.new(0, config.Above, 0)
		end
		local share = if player:GetAttribute("LowPerformance") == true then config.LowShare else 1
		for stars, rate in rates do
			stars.Rate = rate * share
			stars.Enabled = inside
		end
		task.wait(0.25)
	end
end

function CityStarsController.Start()
	task.spawn(run)
end

return CityStarsController
