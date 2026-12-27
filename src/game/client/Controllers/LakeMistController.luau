--!strict
-- LakeMistController: slow, thin banks of mist that drift low over the frozen lake (Zone 3), around the camera. The haze in the
-- distance is part of the zone's look (ZoneLookConfig). Low Performance: far fewer. Effects only, on this client.
-- Numbers: EffectsConfig.LakeMist.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)

local LakeMistController = {}

local config = EffectsConfig.LakeMist
local player = Players.LocalPlayer

function LakeMistController.Start()
	local box = Instance.new("Part")
	box.Name = "LakeMist"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.CastShadow = false
	box.Transparency = 1
	box.Size = config.Box

	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Enabled = false
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(config.Color)
	mist.LightEmission = 0
	mist.LightInfluence = 0.3
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.Lifetime = NumberRange.new(config.Seconds * 0.7, config.Seconds)
	mist.Speed = NumberRange.new(0.2, 0.8)
	mist.SpreadAngle = Vector2.new(180, 12)
	mist.Acceleration = config.Wind
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-4, 4)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, config.Size * 0.7, config.Size * 0.15), NumberSequenceKeypoint.new(1, config.Size, config.Size * 0.2) })
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, config.Clear),
		NumberSequenceKeypoint.new(0.7, config.Clear),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Parent = box
	box.Parent = workspace

	task.spawn(function()
		while true do
			local camera = workspace.CurrentCamera.CFrame
			local here = player:GetAttribute("LookZone") == config.Zone and EffectsConfig.IsOverLake(camera.Position)
			mist.Enabled = here
			if here then
				mist.Rate = config.Rate * (if player:GetAttribute("LowPerformance") == true then config.LowShare else 1)
				-- Around you and a little ahead, but always over the lake.
				local ahead = camera.Position + camera.LookVector * Vector3.new(1, 0, 1) * config.Ahead
				local off = Vector3.new(ahead.X - config.Middle.X, 0, ahead.Z - config.Middle.Z)
				if off.Magnitude > config.Reach then
					off = off.Unit * config.Reach
				end
				box.Position = config.Middle + off
			end
			task.wait(0.4)
		end
	end)
end

return LakeMistController
