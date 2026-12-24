--!strict
-- MirrorLakeController: the light movement on the mirror lake in front of the glacier (Workspace.Scenery.MirrorLake, saved with
-- the place). Two faint ripple pictures drift across the water in different directions, and the reflection sways a little.
-- Only near the lake, and still in Low Performance mode. Effects only, on this client. Numbers: EffectsConfig.MirrorLake.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)

local MirrorLakeController = {}

local player = Players.LocalPlayer
local config = EffectsConfig.MirrorLake

type Sway = { Attachment: Attachment, Rest: CFrame, Turn: number }

function MirrorLakeController.Start()
	task.spawn(function()
		local lake = workspace:WaitForChild("Scenery"):WaitForChild("MirrorLake")
		local water = lake:WaitForChild("Water") :: BasePart
		local ripples: { Texture } = {}
		for index = 1, #config.Drift do
			table.insert(ripples, water:WaitForChild(`Ripples{index}`) :: Texture)
		end
		local sways: { Sway } = {}
		for _, piece in lake:GetDescendants() do
			if piece:IsA("Beam") and piece.Attachment0 and piece.Attachment1 then
				-- The two ends lean in opposite directions, which bends the picture like a wave.
				table.insert(sways, { Attachment = piece.Attachment0, Rest = piece.Attachment0.CFrame, Turn = 1 })
				table.insert(sways, { Attachment = piece.Attachment1, Rest = piece.Attachment1.CFrame, Turn = -0.6 })
			end
		end

		RunService.PreRender:Connect(function()
			if player:GetAttribute("LowPerformance") == true then
				return
			end
			if (workspace.CurrentCamera.CFrame.Position - water.Position).Magnitude > config.Range then
				return
			end
			local now = time()
			for index, ripple in ripples do
				local drift = config.Drift[index]
				ripple.OffsetStudsU = now * drift.X % ripple.StudsPerTileU
				ripple.OffsetStudsV = now * drift.Y % ripple.StudsPerTileV
			end
			local angle = math.rad(config.SwayDegrees)
			for _, sway in sways do
				local wave = math.sin(now * config.SwaySpeed) * 0.7 + math.sin(now * config.SwaySpeed * 1.7 + 1) * 0.3
				sway.Attachment.CFrame = sway.Rest * CFrame.Angles(0, 0, wave * angle * sway.Turn)
			end
		end)
	end)
end

return MirrorLakeController
