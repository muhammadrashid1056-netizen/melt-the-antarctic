--!strict
-- CavernFallsController: the running water, the crystals and the plants of the cavern (Zone 4), all saved with the place in
-- Workspace.Scenery.Cavern. The waterfall always runs; it runs stronger once the zone is thawed. In Low Performance mode there is
-- less water, only the big crystals light the cave, and it has no sparkles or plants. Effects only, on this client.
-- Numbers: FinaleConfig.CavernFalls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)

local CavernFallsController = {}

local player = Players.LocalPlayer
local thawed = false

local function set(piece: Instance)
	local low = player:GetAttribute("LowPerformance") == true
	if piece:IsA("PointLight") then
		piece.Enabled = piece.Range > FinaleConfig.CavernFalls.LowLightRange or not low
	elseif piece:IsA("ParticleEmitter") then
		piece.Enabled = not low
	elseif piece:IsA("BasePart") and piece:FindFirstAncestor("Ferns") then
		piece.LocalTransparencyModifier = if low then 1 else 0
	elseif piece:IsA("Beam") and piece:FindFirstAncestor("Water") then
		-- "Extra" beams only add detail; "Thawed" beams are the stronger water after the thaw.
		piece.Enabled = not low and (piece.Name ~= "Thawed" or thawed) or piece.Name == "Sheet"
	end
end

function CavernFallsController.Start()
	task.spawn(function()
		local cavern = workspace:WaitForChild("Scenery"):WaitForChild("Cavern")
		local zone = workspace:WaitForChild("Zones"):WaitForChild(`Zone{FinaleConfig.CavernFalls.Zone}`)
		local function all()
			thawed = zone:GetAttribute("Thawed") == true
			for _, piece in cavern:GetDescendants() do
				set(piece)
			end
		end
		-- The cave streams in and out.
		cavern.DescendantAdded:Connect(set)
		player:GetAttributeChangedSignal("LowPerformance"):Connect(all)
		zone:GetAttributeChangedSignal("Thawed"):Connect(all)
		all()
	end)
end

return CavernFallsController
