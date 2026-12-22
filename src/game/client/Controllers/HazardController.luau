--!strict
-- HazardController: draws the Zone 2 icicle warning (a red ring on the ground) and the icicle falling into it.
-- Client-only effect; the server decides who is hit (HazardService). Skipped in Low Performance mode.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HazardController = {}

local player = Players.LocalPlayer

local function makePart(shape: Enum.PartType, size: Vector3, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Transparency = transparency
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function showIcicle(position: Vector3, warnSeconds: number, radius: number)
	if player:GetAttribute("LowPerformance") then
		return
	end
	local ring = makePart(Enum.PartType.Cylinder, Vector3.new(0.2, radius * 2, radius * 2), Color3.fromRGB(255, 70, 70), 0.55)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = workspace.Terrain

	local spike = makePart(Enum.PartType.Block, Vector3.new(1.2, 6, 1.2), Color3.fromRGB(190, 230, 255), 0.1)
	spike.Material = Enum.Material.Ice
	local high = position + Vector3.new(0, 45, 0)
	spike.CFrame = CFrame.new(high) * CFrame.Angles(math.pi, 0, 0)
	spike.Parent = workspace.Terrain
	local fall = TweenService:Create(spike, TweenInfo.new(warnSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = CFrame.new(position + Vector3.new(0, 3, 0)) * CFrame.Angles(math.pi, 0, 0),
	})
	fall:Play()
	task.delay(warnSeconds + 0.15, function()
		ring:Destroy()
		spike:Destroy()
	end)
end

function HazardController.Start()
	local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("IcicleWarning") :: RemoteEvent
	event.OnClientEvent:Connect(function(position: unknown, warnSeconds: unknown, radius: unknown)
		if typeof(position) == "Vector3" and type(warnSeconds) == "number" and type(radius) == "number" then
			showIcicle(position, math.clamp(warnSeconds, 0.2, 5), math.clamp(radius, 1, 20))
		end
	end)
end

return HazardController
