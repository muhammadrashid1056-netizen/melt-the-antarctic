--!strict
-- FinaleController: what players see of a zone's end (server: FinaleService). Effects only, on this client:
--   steam where the zone melts by itself (SelfMelt) and where the ice wall opens (WayOpenAt)
--   the soft glow on the nearest large patch (remote MeltHint)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltEffectsController = require(script.Parent.MeltEffectsController)

local FinaleController = {}

local meltHint: Vector3? = nil
local folder: Folder

local function buildHint()
	local color = Color3.fromRGB(255, 190, 80)
	local spot = Instance.new("Part") -- only holds the light
	spot.Name = "MeltHint"
	spot.Size = Vector3.one
	spot.Transparency = 1
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanQuery = false
	spot.CanTouch = false
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -2, 0)
	bottom.Parent = spot
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 13, 0)
	top.Parent = spot
	-- Beams inside each other: strongest in the middle, so the sides have no hard edge.
	local beams: { Beam } = {}
	for _, width in { 1.5, 3, 4.5, 6, 7.5, 9 } do
		local beam = Instance.new("Beam")
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.Width0 = width
		beam.Width1 = width * 0.7
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 0.1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(color)
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = spot
		table.insert(beams, beam)
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 24
	light.Brightness = 0
	light.Shadows = false
	light.Parent = spot
	local at: Vector3? = nil
	local strength = 0
	return function(dt: number)
		local hint = meltHint
		if hint and (strength < 0.02 or at == hint) then
			if at ~= hint then
				at = hint
				spot.Position = hint + Vector3.new(0, 1.5, 0)
				spot.Parent = folder
			end
			strength += (1 - strength) * math.min(dt * 2, 1)
		else
			strength *= math.exp(-4 * dt)
			if strength < 0.02 and spot.Parent then
				spot.Parent = nil
				at = nil
			end
		end
		if spot.Parent then
			local pulse = 0.75 + math.sin(os.clock() * 2.4) * 0.25
			local fade = NumberSequence.new(1 - (if spot.Position.Y < FinaleConfig.HintDarkBelow then 0.05 else 0.3) * strength * pulse, 1)
			for _, beam in beams do
				beam.Transparency = fade
			end
			light.Brightness = 1.6 * strength * pulse
		end
	end
end

-- Steam along the ice wall while it melts, from the middle outwards.
local function steamWall(zoneId: number)
	local wall = FinaleConfig.Walls[zoneId]
	local started = os.clock()
	while os.clock() - started < wall.OpenSeconds do
		local reach = math.min((os.clock() - started) / wall.OpenSeconds * 1.6, 1) * wall.Size.X / 2
		for _ = 1, 3 do
			local x = wall.Corner.X + wall.Size.X / 2 + (math.random() * 2 - 1) * reach
			MeltEffectsController.Burst(Vector3.new(x, 2 + math.random() * wall.Height * 0.55, wall.Corner.Z + 1))
		end
		task.wait(0.1)
	end
end

function FinaleController.Start()
	folder = Instance.new("Folder")
	folder.Name = "FinaleEffects"
	folder.Parent = workspace

	local zones = workspace:WaitForChild("Zones")
	for zoneId in FinaleConfig.Walls do
		task.spawn(function()
			local zoneFolder = zones:WaitForChild(`Zone{zoneId}`)
			zoneFolder:GetAttributeChangedSignal("WayOpenAt"):Connect(function()
				if zoneFolder:GetAttribute("WayOpenAt") then
					steamWall(zoneId)
				end
			end)
		end)
	end

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local hintRemote = remotes:WaitForChild("MeltHint") :: RemoteEvent
	hintRemote.OnClientEvent:Connect(function(position: unknown)
		meltHint = if typeof(position) == "Vector3" then position else nil
	end)
	local selfMelt = remotes:WaitForChild("SelfMelt") :: UnreliableRemoteEvent
	selfMelt.OnClientEvent:Connect(function(points: { Vector3 }, ice: boolean)
		for _, point in points do
			MeltEffectsController.Melt(point, ice)
		end
	end)

	local updateHint = buildHint()
	RunService.RenderStepped:Connect(function(dt)
		updateHint(dt)
	end)
end

return FinaleController
