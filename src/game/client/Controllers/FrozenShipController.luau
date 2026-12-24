--!strict
-- FrozenShipController: draws the ship stuck in the ice (FinaleConfig.Ships) and its crash, on this client. The server
-- decides when it falls (zone folder attribute ShipFallAt) and then places the solid ship, LandedShip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local FrozenShipController = {}

local function watch(zoneId: number, spec: FinaleConfig.Ship, zoneFolder: Instance, template: Model)
	local ship: Model? = nil

	local function remove()
		if ship then
			ship:Destroy()
			ship = nil
		end
	end

	local function show(): Model
		remove()
		local new = template:Clone()
		for _, part in new:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
				part.CanQuery = false
			end
		end
		new:PivotTo(spec.Frozen)
		new.Parent = workspace
		ship = new
		return new
	end

	local function crash()
		local middle = spec.Landed.Position
		for step = -2, 2 do
			local spot = middle + spec.Landed.LookVector * step * 7
			MeltEffectsController.Burst(Vector3.new(spot.X, 1.5, spot.Z))
			IceBreakController.Shatter(Vector3.new(spot.X, 3, spot.Z), 4)
		end
		local far = (workspace.CurrentCamera.CFrame.Position - middle).Magnitude
		CameraController.Shake(1.6 * math.clamp(1.3 - far / 140, 0, 1), 0.9)
		SoundController.Play("Crash", middle)
	end

	local function fall(startedAt: number)
		local model = ship or show()
		local connection: RBXScriptConnection
		local hit = false
		connection = RunService.PreRender:Connect(function()
			if ship ~= model then
				connection:Disconnect()
				return
			end
			local way = math.clamp((workspace:GetServerTimeNow() - startedAt) / spec.FallSeconds, 0, 1)
			-- It tips first, then drops like a stone, and shakes when it lands.
			local drop = way ^ 2.6
			local place = spec.Frozen:Lerp(spec.Landed, drop)
			model:PivotTo(place * CFrame.Angles(math.sin(way * math.pi) * -0.25, 0, math.sin(way * 40) * 0.02 * (1 - way)))
			if way >= 1 then
				if not hit then
					hit = true
					crash()
				end
				if zoneFolder:FindFirstChild("LandedShip") or workspace:GetServerTimeNow() - startedAt > spec.FallSeconds + 3 then
					connection:Disconnect()
					remove()
				end
			end
		end)
	end

	local function refresh()
		local fallAt = zoneFolder:GetAttribute("ShipFallAt")
		if type(fallAt) ~= "number" then
			show()
		elseif workspace:GetServerTimeNow() - fallAt < spec.FallSeconds then
			fall(fallAt)
		else
			remove()
		end
	end
	zoneFolder:GetAttributeChangedSignal("ShipFallAt"):Connect(refresh)
	refresh()
end

function FrozenShipController.Start()
	local zones = workspace:WaitForChild("Zones")
	for zoneId, spec in FinaleConfig.Ships do
		task.spawn(function()
			local template = ReplicatedStorage:WaitForChild("FrozenShip", 20)
			if template and template:IsA("Model") then
				watch(zoneId, spec, zones:WaitForChild(`Zone{zoneId}`), template)
			end
		end)
	end
end

return FrozenShipController
