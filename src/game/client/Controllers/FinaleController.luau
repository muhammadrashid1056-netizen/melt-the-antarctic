--!strict
-- FinaleController: what players see of a zone's end (server: FinaleService). Effects only, on this client:
--   the frozen penguins, who wake up and waddle to the sea (run from the zone folder's FinaleAt, so all screens match)
--   steam where the zone melts by itself (SelfMelt) and where the ice wall opens (WayOpenAt)
--   the soft glow on the nearest large patch (remote MeltHint)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local NotificationController = require(script.Parent.NotificationController)
local PenguinModel = require(script.Parent.PenguinModel)

local FinaleController = {}

local meltHint: Vector3? = nil
local GHOST_RANGE = 75 -- studs: how far you see shapes inside the ice
local DRAW_RANGE = 260 -- studs: further penguins are not moved
local LATE = 60 -- seconds after a finale at which a new player no longer sees the march

type Walker = {
	Spec: FinaleConfig.Penguin,
	Index: number,
	Model: PenguinModel.PenguinModel,
	Ice: Part?, -- the frozen shell; nil once it is awake
	Ghost: Highlight, -- its dark shape, seen through the ice in front of it
	NextGhost: number,
	AwakeAt: number, -- os.clock
	Position: Vector3,
	Facing: number,
	NextLook: number,
	Ground: number,
	Swimming: boolean,
	Goals: { Vector3 },
	Goal: number,
}

local walkers: { [number]: { Walker } } = {}
local folder: Folder
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.IgnoreWater = true

local function groundAt(position: Vector3): number?
	local result = workspace:Raycast(Vector3.new(position.X, 6, position.Z), Vector3.new(0, -46, 0), groundParams)
	return if result then result.Position.Y else nil
end

local function clearZone(zoneId: number)
	for _, walker in walkers[zoneId] or {} do
		walker.Model:Destroy()
		if walker.Ice then
			walker.Ice:Destroy()
		end
	end
	walkers[zoneId] = {}
end

local function buildZone(zoneId: number)
	clearZone(zoneId)
	for index, spec in FinaleConfig.Penguins[zoneId] do
		local rng = Random.new(index * 71)
		local size = if spec.Colony then rng:NextNumber(0.95, 1.3) else 1.15
		local position = Vector3.new(spec.X, 0, spec.Z)
		local model = PenguinModel.new(size)
		model:Place(CFrame.new(position) * CFrame.Angles(0, spec.Turn, 0), { Waddle = 0, Flap = 0, Lean = 0 })
		model.Model.Parent = folder

		local ice = Instance.new("Part")
		ice.Name = "FrozenShell"
		ice.Size = Vector3.new(2.9, 4.1, 2.9) * size
		ice.CFrame = CFrame.new(position + Vector3.new(0, 1.9 * size, 0)) * CFrame.Angles(rng:NextNumber(-0.08, 0.08), spec.Turn + 0.3, rng:NextNumber(-0.08, 0.08))
		ice.Color = Color3.fromRGB(150, 220, 250)
		ice.Material = Enum.Material.Ice
		ice.Transparency = 0.45
		ice.Anchored = true
		ice.CanCollide = false
		ice.CanQuery = false
		ice.CanTouch = false
		ice.CastShadow = false
		ice.Parent = folder

		local ghost = Instance.new("Highlight")
		ghost.Name = "SeenThroughIce"
		ghost.FillColor = Color3.fromRGB(16, 62, 104)
		ghost.FillTransparency = 0.5
		ghost.OutlineTransparency = 1
		ghost.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		ghost.Enabled = false
		ghost.Parent = model.Model

		table.insert(walkers[zoneId], {
			Ghost = ghost,
			NextGhost = 0,
			Spec = spec,
			Index = index,
			Model = model,
			Ice = ice,
			AwakeAt = 0,
			Position = position,
			Facing = spec.Turn,
			NextLook = 0,
			Ground = 0,
			Swimming = false,
			Goals = {
				FinaleConfig.BeachPoint + Vector3.new(rng:NextNumber(-9, 9), 0, rng:NextNumber(-4, 4)),
				Vector3.new(FinaleConfig.BeachPoint.X + (index - 4) * 6, 0, FinaleConfig.SeaZ),
				Vector3.new(FinaleConfig.BeachPoint.X + (index - 4) * 16, 0, FinaleConfig.SwimToZ),
			},
			Goal = 1,
		})
	end
end

-- A frozen penguin shows as a dark shape while there is ice between it and the camera.
local function updateGhost(walker: Walker, eye: Vector3)
	local now = os.clock()
	if now < walker.NextGhost then
		return
	end
	walker.NextGhost = now + 0.35
	local way = walker.Position + Vector3.new(0, 2, 0) - eye
	local shown = false
	if way.Magnitude < GHOST_RANGE and Players.LocalPlayer:GetAttribute("LowPerformance") ~= true then
		shown = workspace:Raycast(eye, way, groundParams) ~= nil
	end
	walker.Ghost.Enabled = shown
end

local function wake(walker: Walker)
	walker.Ghost.Enabled = false
	if walker.Ice then
		local centre = walker.Ice.Position
		walker.Ice:Destroy()
		walker.Ice = nil
		walker.AwakeAt = os.clock()
		MeltEffectsController.Burst(centre)
	end
end

-- Moves one awake penguin. Returns false when it has swum away.
local function move(walker: Walker, dt: number, marching: boolean): boolean
	local now = os.clock()
	local awake = now - walker.AwakeAt
	local pose = { Waddle = 0, Flap = 0, Lean = 0 }
	local walking = false
	local goal: Vector3? = nil
	if awake < 1.4 then
		pose.Flap = 0.9 + math.sin(now * 26) * 0.5 -- a happy flap right after waking
	elseif marching then
		goal = walker.Goals[walker.Goal]
	else
		-- Free but waiting for the others: strolls around the place it was found.
		local angle = now * 0.35 + walker.Index
		goal = Vector3.new(walker.Spec.X + math.cos(angle) * 5, 0, walker.Spec.Z + math.sin(angle) * 5)
	end
	if goal then
		local offset = Vector3.new(goal.X - walker.Position.X, 0, goal.Z - walker.Position.Z)
		local speed = if marching then FinaleConfig.PenguinSpeed * (0.9 + walker.Index % 3 * 0.1) else 2.2
		if walker.Swimming then
			speed *= 1.6
		end
		if offset.Magnitude > 0.3 then
			walking = true
			walker.Position += offset.Unit * math.min(speed * dt, offset.Magnitude)
			local wanted = math.atan2(-offset.X, -offset.Z)
			local turn = (wanted - walker.Facing + math.pi) % (math.pi * 2) - math.pi
			walker.Facing += turn * math.min(dt * 6, 1)
		end
		if marching and offset.Magnitude < 2 then
			walker.Goal += 1
			if walker.Goal > #walker.Goals then
				return false
			end
		end
	end

	if now >= walker.NextLook then
		walker.NextLook = now + 0.12
		walker.Ground = groundAt(walker.Position) or walker.Ground
	end
	local floor = walker.Ground
	local inWater = floor < FinaleConfig.WaterLevel - 0.8
	if inWater and not walker.Swimming then
		MeltEffectsController.Splash(Vector3.new(walker.Position.X, FinaleConfig.WaterLevel, walker.Position.Z))
	end
	walker.Swimming = inWater
	local height
	if inWater then
		height = FinaleConfig.WaterLevel - 0.4 + math.sin(now * 3 + walker.Index) * 0.25
		pose.Lean = 1.25
		pose.Flap = 0.6 + math.sin(now * 9) * 0.5
	else
		height = floor
		if awake < 1.4 then
			height += math.abs(math.sin(awake * 9)) * 0.9 -- hops
		elseif walking then
			pose.Waddle = math.sin(now * 11 + walker.Index) * 0.2
			pose.Flap = 0.35 + math.sin(now * 11) * 0.12
			height += math.abs(math.sin(now * 11 + walker.Index)) * 0.15
		end
	end
	-- Smooth over the steps between ground checks.
	local y = walker.Position.Y + (height - walker.Position.Y) * math.min(dt * 12, 1)
	walker.Position = Vector3.new(walker.Position.X, y, walker.Position.Z)
	walker.Model:Place(CFrame.new(walker.Position) * CFrame.Angles(0, walker.Facing, 0), pose)
	return true
end

local function updatePenguins(dt: number)
	local eye = workspace.CurrentCamera.CFrame.Position
	for zoneId, list in walkers do
		local zoneFolder = workspace.Zones:FindFirstChild(`Zone{zoneId}`)
		local finaleAt = zoneFolder and zoneFolder:GetAttribute("FinaleAt")
		local since = if type(finaleAt) == "number" then workspace:GetServerTimeNow() - finaleAt else nil
		for index = #list, 1, -1 do
			local walker = list[index]
			if walker.Ice then
				updateGhost(walker, eye)
				if since then
					if since > 1.2 + walker.Index * 0.45 then
						wake(walker)
					end
				elseif not walker.Spec.Colony and zoneFolder and zoneFolder:GetAttribute("PenguinFree") then
					wake(walker)
				end
			else
				local marching = since ~= nil and since > FinaleConfig.Seconds - 1 + walker.Index * 0.25
				if marching or (walker.Position - eye).Magnitude < DRAW_RANGE then
					if not move(walker, dt, marching) then
						walker.Model:Destroy()
						table.remove(list, index)
					end
				end
			end
		end
	end
end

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
	groundParams.FilterDescendantsInstances = { workspace.Terrain }
	folder = Instance.new("Folder")
	folder.Name = "FinaleEffects"
	folder.Parent = workspace

	local zones = workspace:WaitForChild("Zones")
	for zoneId in FinaleConfig.Penguins do
		task.spawn(function()
			local zoneFolder = zones:WaitForChild(`Zone{zoneId}`)
			walkers[zoneId] = {}
			local function refresh()
				local finaleAt = zoneFolder:GetAttribute("FinaleAt")
				if finaleAt == nil then
					buildZone(zoneId) -- frozen (again)
				elseif #walkers[zoneId] == 0 and type(finaleAt) == "number" and workspace:GetServerTimeNow() - finaleAt < LATE then
					buildZone(zoneId)
				end
			end
			zoneFolder:GetAttributeChangedSignal("FinaleAt"):Connect(refresh)
			zoneFolder:GetAttributeChangedSignal("PenguinFree"):Connect(function()
				if zoneFolder:GetAttribute("PenguinFree") == nil then
					refresh()
				elseif zoneFolder:GetAttribute("FinaleAt") == nil then
					NotificationController.Show("You found a penguin! Its colony must be close.", 5, Color3.fromRGB(60, 140, 220))
				end
			end)
			refresh()
		end)
	end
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
		updatePenguins(dt)
		updateHint(dt)
	end)
end

return FinaleController
