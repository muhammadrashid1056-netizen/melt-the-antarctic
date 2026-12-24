--!strict
-- CastleController: what makes the ice castle of Zone 2 look like one (CastleConfig), on this client only: glowing windows
-- and ribs, crowns of ice needles, crystal tips, pale trims, and the ice heart in the hall. Every piece hangs on the ice behind it: once
-- that ice is gone, the piece falls and shatters. The heart stands until the finale. A whole castle gets everything back.
-- Shapes come from ReplicatedStorage.CastleParts (Pane, Frame), made in Studio. Low Performance: fewer pieces, one light.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)

local CastleController = {}

local CHECK_EVERY = 0.15 -- seconds
local RETRY_EVERY = 1.5 -- seconds between tries to hang pieces whose ice has not streamed in yet
local CHECKS = 45 -- pieces looked at each time while the castle is breaking
local GRAVITY = 70
local TRIM = Color3.fromRGB(176, 222, 246)
local LIT = Color3.fromRGB(150, 226, 255)
local RIB = Color3.fromRGB(142, 192, 220)
local AQUA = Color3.fromRGB(92, 214, 255)
local ROSE = Color3.fromRGB(52, 128, 178)
local PALE = Color3.fromRGB(226, 244, 255)

type Probe = { From: Vector3, Way: Vector3 } -- hits ice while the piece is held
type Piece = { Parts: { BasePart }, Probes: { Probe } }
type Falling = { Parts: { BasePart }, Speed: number, Turn: CFrame, Floor: number }

local player = Players.LocalPlayer
local random = Random.new()
local field = MeltConfig.Fields[CastleConfig.ZoneId]
local corner = field.Corner
local middle = corner + Vector3.new(field.CellsX, 0, field.CellsZ) * MeltConfig.Cell / 2

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local folder: Folder
local pieces: { Piece } = {}
local falling: { Falling } = {}
local heart: Model? = nil
local waiting: { () -> boolean } = {} -- pieces that found no ice yet

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function place(x: number, y: number, z: number): Vector3
	return corner + Vector3.new(x, y, z)
end

local function dress(part: BasePart): BasePart
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function newPart(shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): BasePart
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material
	return dress(part)
end

local function addLight(part: BasePart, color: Color3, range: number, brightness: number)
	if isLow() then
		return
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
end

-- Hangs a piece now, or keeps trying until its ice has streamed in. `hang` returns whether it worked.
local function try(hang: () -> boolean)
	if not hang() then
		table.insert(waiting, hang)
	end
end

local function retry()
	for index = #waiting, 1, -1 do
		if waiting[index]() then
			table.remove(waiting, index)
		end
	end
end

local function isHeld(piece: Piece): boolean
	local hits = 0
	for _, probe in piece.Probes do
		if workspace:Raycast(probe.From, probe.Way, terrainOnly) then
			hits += 1
		end
	end
	return hits * 2 >= #piece.Probes
end

local function add(parts: { BasePart }, probes: { Probe }): Piece
	local piece: Piece = { Parts = parts, Probes = probes }
	table.insert(pieces, piece)
	return piece
end

-- The ice behind `from`, within a few studs of where the plan has it. Nil if it is already broken.
local function findIce(from: Vector3, way: Vector3, expected: number): Vector3?
	local hit = workspace:Raycast(from, way.Unit * (expected + 4), terrainOnly)
	return if hit and hit.Distance > expected - 4 then hit.Position else nil
end

local function copy(name: string): BasePart?
	local shapes = ReplicatedStorage:FindFirstChild("CastleParts")
	local shape = shapes and shapes:FindFirstChild(name)
	return if shape and shape:IsA("BasePart") then dress(shape:Clone()) else nil
end

local function addWindow(from: Vector3, way: Vector3, expected: number, scale: number, light: boolean): boolean
	local at = findIce(from, way, expected)
	if not at then
		return false
	end
	local pane, frame = copy("Pane"), copy("Frame")
	if not pane or not frame then
		return true -- the shapes are missing from the place: nothing to wait for
	end
	local out = -way.Unit
	local turn = CFrame.lookAt(at, at + out)
	pane.Size *= scale
	pane.CFrame = turn * CFrame.new(0, 0, -0.25)
	pane.Color = LIT
	frame.Size *= scale
	frame.CFrame = turn * CFrame.new(0, 0, -0.35)
	frame.Color = PALE
	if light then
		addLight(pane, LIT, 16, 1.4)
	end
	add({ pane, frame }, { { From = at + out * 3, Way = -out * 7 } })
	return true
end

-- The corner of an eight-sided tower: 1 to 8. Its corners stand a little further out than its flat sides.
local function cornerWay(index: number): Vector3
	return CFrame.Angles(0, (index - 0.5) / 8 * math.pi * 2, 0).LookVector
end
local CORNER_OUT = 1.08

-- A crown of ice needles around the foot of a spire.
local function addCrown(tower: CastleConfig.Tower, centre: Vector3): boolean
	local radius = tower.Radius + CastleConfig.Flare
	local at = centre + Vector3.new(0, tower.Top - 2, 0)
	local probes = {}
	for index = 1, 8, 2 do
		local out = CFrame.Angles(0, index / 8 * math.pi * 2, 0).LookVector
		table.insert(probes, { From = at + out * (radius + 3), Way = -out * 8 })
	end
	if not isHeld({ Parts = {}, Probes = probes }) then
		return false
	end
	local parts: { BasePart } = {}
	local tall = tower.Radius * 1.25
	for index = 1, 8, if isLow() then 2 else 1 do
		local needle = IceShardModel.new((index - 1) % IceShardModel.Kinds + 1)
		needle.Size = IceShardModel.GetSize(tall, 0.2)
		local foot = at + cornerWay(index) * (radius * CORNER_OUT - 0.6)
		needle.CFrame = CFrame.lookAt(foot + Vector3.new(0, tall * 0.4, 0), foot + Vector3.new(0, tall, 0), Vector3.xAxis)
		needle.Color = TRIM
		needle.Parent = folder
		table.insert(parts, needle)
	end
	if tower.Light then
		addLight(parts[1], AQUA, 50, 0.7)
	end
	add(parts, probes)
	return true
end

-- One glowing rib up a corner of a tower.
local function addRib(tower: CastleConfig.Tower, centre: Vector3, index: number): boolean
	local low, high = CastleConfig.Skirt.Height, tower.Top - CastleConfig.HeadHeight
	if tower.Side < CastleConfig.Wall.Side and tower.Z > CastleConfig.Wall.Front then
		low = tower.Windows[1] - 8 -- its foot stands inside the great tower
	end
	local way = cornerWay(index)
	local out = tower.Radius * CORNER_OUT
	local probes: { Probe } = {}
	local surface = 0 -- where the ice really ends: the outermost of the hits
	for step = 1, 3 do
		local spot = centre + Vector3.new(0, low + (high - low) * (step - 0.5) / 3, 0) + way * (out + 5)
		table.insert(probes, { From = spot, Way = -way * 10 })
		local hit = workspace:Raycast(spot, -way * 10, terrainOnly)
		if hit then
			surface = math.max(surface, out + 5 - hit.Distance)
		end
	end
	if not isHeld({ Parts = {}, Probes = probes }) then
		return false
	end
	local spot = centre + Vector3.new(0, (low + high) / 2, 0) + way * (surface + 0.1)
	local rib = newPart(Enum.PartType.Block, Vector3.new(0.8, high - low, 0.8), CFrame.lookAt(spot, spot + way) * CFrame.Angles(0, math.pi / 4, 0), RIB, Enum.Material.Neon)
	rib.Transparency = 0.35 -- softens the glow
	add({ rib }, probes)
	return true
end

-- A needle of crystals on a spire's tip.
local function addTip(tower: CastleConfig.Tower, centre: Vector3): boolean
	local tip = findIce(centre + Vector3.new(0, tower.Tip + 8, 0), Vector3.new(0, -1, 0), 10)
	if not tip then
		return false
	end
	local cluster, size, turn = IceShardModel.newCluster(random:NextInteger(1, IceShardModel.ClusterKinds))
	local wide = tower.Radius * 0.6
	cluster.Size = size * wide
	cluster.CFrame = CFrame.new(tip + Vector3.new(0, wide * 0.1, 0)) * turn
	cluster.Color = TRIM
	cluster.Parent = folder
	local tall = tower.Radius * 1.5
	local needle = IceShardModel.new(1)
	needle.Size = IceShardModel.GetSize(tall, 0.16)
	needle.CFrame = CFrame.lookAt(tip + Vector3.new(0, tall * 0.4, 0), tip + Vector3.new(0, tall, 0), Vector3.xAxis)
	needle.Color = TRIM
	needle.Parent = folder
	add({ cluster, needle }, { { From = tip + Vector3.new(0, 2, 0), Way = Vector3.new(0, -7, 0) } })
	return true
end

local function addTower(tower: CastleConfig.Tower, x: number)
	local low = isLow()
	local centre = place(x, 0, tower.Z)
	try(function()
		return addCrown(tower, centre)
	end)
	if tower.Ribs then
		for index = 1, 8, if low then 2 else 1 do
			try(function()
				return addRib(tower, centre, index)
			end)
		end
	end
	-- Windows look outwards, away from the castle's middle, and to the front.
	local side = if x < CastleConfig.Middle then -1 elseif x > CastleConfig.Middle then 1 else 0
	for row, height in tower.Windows do
		local ways = { Vector3.new(0, 0, -1) }
		if side ~= 0 then
			table.insert(ways, Vector3.new(side, 0, 0))
		else
			table.insert(ways, Vector3.new(1, 0, 0))
			table.insert(ways, Vector3.new(-1, 0, 0))
		end
		if tower.Radius > 10 then
			table.insert(ways, Vector3.new(side, 0, -1).Unit)
			table.insert(ways, Vector3.new(0, 0, 1))
		end
		for index, way in ways do
			if low and index > 1 then
				break
			end
			try(function()
				return addWindow(centre + Vector3.new(0, height, 0) + way * (tower.Radius + 8), -way, 8, tower.Radius / 13 + 0.35, index == 1 and row == 1)
			end)
		end
	end
	try(function()
		return addTip(tower, centre)
	end)
end

-- A pale ledge along a wall, in pieces that fall one by one. `spot` gives a place in front of the wall.
local function addLedge(spec: { From: number, To: number }, spot: (number) -> Vector3, way: Vector3)
	local count = math.ceil((spec.To - spec.From) / CastleConfig.LedgeLength)
	local length = (spec.To - spec.From) / count
	for index = 1, count do
		try(function()
			local at = findIce(spot(spec.From + (index - 0.5) * length), way, 8)
			if not at then
				return false
			end
			local ledge = newPart(Enum.PartType.Block, Vector3.new(length + 0.1, 1.3, 1.6), CFrame.lookAt(at, at - way), TRIM, Enum.Material.SmoothPlastic)
			ledge.Reflectance = 0.12
			add({ ledge }, { { From = at - way * 3, Way = way * 7 } })
			return true
		end)
	end
end

local function addRose(): boolean
	local spec = CastleConfig.RoseWindow
	local at = findIce(place(CastleConfig.Middle, spec.Height, spec.Plane - 8), Vector3.new(0, 0, 1), 8)
	if not at then
		return false
	end
	local flat = CFrame.new(at) * CFrame.Angles(0, math.pi / 2, 0)
	local parts = {
		newPart(Enum.PartType.Cylinder, Vector3.new(1, spec.Across + 1.8, spec.Across + 1.8), flat, TRIM, Enum.Material.SmoothPlastic),
		newPart(Enum.PartType.Cylinder, Vector3.new(1.3, spec.Across, spec.Across), flat, ROSE, Enum.Material.Neon),
	}
	for spoke = 0, 3 do
		table.insert(parts, newPart(Enum.PartType.Block, Vector3.new(0.45, spec.Across, 1.6), CFrame.new(at) * CFrame.Angles(0, 0, spoke * math.pi / 4), PALE, Enum.Material.SmoothPlastic))
	end
	addLight(parts[2], AQUA, 26, 1)
	add(parts, { { From = at - Vector3.new(0, 0, 3), Way = Vector3.new(0, 0, 7) } })
	return true
end

-- A pointed frame around the gate.
local function addGate(): boolean
	local gate, wall = CastleConfig.Gate, CastleConfig.Wall
	local front = wall.Front - wall.Half
	local out = gate.Half + 1
	local probes = {}
	local parts: { BasePart } = {}
	local peak = place(CastleConfig.Middle, gate.Height + out * CastleConfig.ArchRise, front - 0.6)
	for _, side in { -1, 1 } do
		table.insert(probes, { From = place(CastleConfig.Middle + side * (gate.Half + 3), gate.Height, front - 6), Way = Vector3.new(0, 0, 12) })
		local foot = place(CastleConfig.Middle + side * out, 3, front - 0.6)
		local spring = place(CastleConfig.Middle + side * out, gate.Height, front - 0.6)
		for _, line in { { foot, spring }, { spring, peak } } do
			local length = (line[2] - line[1]).Magnitude
			local turn = CFrame.lookAt((line[1] + line[2]) / 2, line[2], Vector3.zAxis)
			table.insert(parts, newPart(Enum.PartType.Block, Vector3.new(2, 2.6, length + 1), turn, TRIM, Enum.Material.SmoothPlastic))
			table.insert(parts, newPart(Enum.PartType.Block, Vector3.new(0.4, 2.9, length), turn, RIB, Enum.Material.Neon))
		end
	end
	if not isHeld({ Parts = {}, Probes = probes }) then
		for _, part in parts do
			part:Destroy()
		end
		return false
	end
	add(parts, probes)
	return true
end

-- Glowing crystals in the hall, seen through the gate and the door.
local function addHeart()
	local model = Instance.new("Model")
	model.Name = "IceHeart"
	local base = corner + CastleConfig.Heart
	for index = 1, 4 do
		local crystal, size, turn = IceShardModel.newCluster((index - 1) % IceShardModel.ClusterKinds + 1)
		local tall = if index == 1 then 18 else 8
		local out = if index == 1 then Vector3.zero else CFrame.Angles(0, index * 2.1, 0).LookVector * 7
		crystal.Size = size * tall
		crystal.CFrame = CFrame.new(base + out + Vector3.new(0, tall * 0.42, 0)) * CFrame.Angles(0, index * 1.3, 0) * turn
		crystal.Color = AQUA
		crystal.Parent = model
	end
	local core = newPart(Enum.PartType.Ball, Vector3.one * 3.4, CFrame.new(base + Vector3.new(0, 5, 0)), AQUA, Enum.Material.Neon)
	core.Parent = model
	local light = Instance.new("PointLight")
	light.Color = AQUA
	light.Range = 34
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = core
	model.Parent = folder
	heart = model
end

local function clear()
	folder:ClearAllChildren()
	table.clear(pieces)
	table.clear(falling)
	table.clear(waiting)
	heart = nil
end

local function build(zoneFolder: Instance)
	clear()
	for _, tower in CastleConfig.Towers do
		addTower(tower, CastleConfig.Middle - tower.Side)
		if tower.Side > 0 then
			addTower(tower, CastleConfig.Middle + tower.Side)
		end
	end
	for _, spec in CastleConfig.FrontWindows do
		for _, side in { -1, 1 } do
			try(function()
				return addWindow(place(CastleConfig.Middle + side * spec.Along, spec.Height, spec.Plane - 8), Vector3.new(0, 0, 1), 8, spec.Scale, false)
			end)
		end
	end
	if not isLow() then
		for _, side in { -1, 1 } do
			for _, spec in CastleConfig.SideWindows do
				try(function()
					return addWindow(place(CastleConfig.Middle + side * (spec.Plane + 8), spec.Height, spec.Along), Vector3.new(-side, 0, 0), 8, spec.Scale, false)
				end)
			end
			for _, spec in CastleConfig.FrontLedges do
				addLedge(spec, function(along)
					return place(CastleConfig.Middle + side * along, spec.Height, spec.Plane - 8)
				end, Vector3.new(0, 0, 1))
			end
			for _, spec in CastleConfig.SideLedges do
				addLedge(spec, function(along)
					return place(CastleConfig.Middle + side * (spec.Plane + 8), spec.Height, along)
				end, Vector3.new(-side, 0, 0))
			end
		end
	end
	try(addRose)
	try(addGate)
	if zoneFolder:GetAttribute("FinaleAt") == nil then
		addHeart()
	end
end

local function drop(piece: Piece)
	table.insert(falling, {
		Parts = piece.Parts,
		Speed = 0,
		Turn = CFrame.Angles(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)),
		Floor = corner.Y + 0.5,
	})
end

local function step(dt: number)
	for index = #falling, 1, -1 do
		local group = falling[index]
		group.Speed += GRAVITY * dt
		local landed = false
		for _, part in group.Parts do
			local turn = CFrame.identity:Lerp(group.Turn, math.min(dt * 2, 1))
			part.CFrame = CFrame.new(part.Position - Vector3.new(0, group.Speed * dt, 0)) * turn * part.CFrame.Rotation
			landed = landed or part.Position.Y < group.Floor + 1
		end
		if landed then
			IceBreakController.Shatter(group.Parts[1].Position + Vector3.new(0, 1.5, 0), if isLow() then 1 else 4)
			for _, part in group.Parts do
				part:Destroy()
			end
			table.remove(falling, index)
		end
	end
end

local function burstHeart()
	local model = heart
	if not model then
		return
	end
	heart = nil
	local base = corner + CastleConfig.Heart
	for height = 2, 11, 3 do
		IceBreakController.Shatter(base + Vector3.new(0, height, 0), if isLow() then 2 else 8)
	end
	if (workspace.CurrentCamera.CFrame.Position - base).Magnitude < 200 then
		CameraController.Shake(1.2, 1)
	end
	model:Destroy()
end

local function watch(zoneFolder: Instance)
	local built = false
	local builtLow = false -- Low Performance may switch on later: then it is built again with fewer pieces
	local lastPercent = -1
	local quietAt = 0
	local cursor = 0
	local retryAt = 0
	RunService.PreRender:Connect(step)
	zoneFolder:GetAttributeChangedSignal("FinaleAt"):Connect(function()
		if zoneFolder:GetAttribute("FinaleAt") then
			task.delay(2.5, burstHeart)
		end
	end)
	while true do
		task.wait(CHECK_EVERY)
		local percent = zoneFolder:GetAttribute("MeltPercent")
		if type(percent) ~= "number" then
			continue
		end
		local near = (workspace.CurrentCamera.CFrame.Position - middle).Magnitude < CastleConfig.ShowRange
		if built and (not near or (percent == 0 and lastPercent > 0) or builtLow ~= isLow()) then
			clear()
			built = false
			task.wait(0.5) -- a new castle's ice takes a moment to arrive
		end
		if near and not built and zoneFolder:GetAttribute("Thawed") ~= true then
			-- Only once the castle's ground and ice have streamed in.
			if workspace:Raycast(place(CastleConfig.Middle, 120, 4), Vector3.new(0, -140, 0), terrainOnly) then
				build(zoneFolder)
				built = true
				builtLow = isLow()
				retryAt = os.clock() + RETRY_EVERY
			end
		end
		if zoneFolder:GetAttribute("FinaleAt") then
			table.clear(waiting)
		elseif #waiting > 0 and os.clock() > retryAt then
			retryAt = os.clock() + RETRY_EVERY
			retry()
		end
		if percent ~= lastPercent then
			lastPercent = percent
			quietAt = os.clock() + 3
		end
		if built and os.clock() < quietAt then
			for _ = 1, math.min(CHECKS, #pieces) do
				cursor = cursor % #pieces + 1
				local piece = pieces[cursor]
				if piece and not isHeld(piece) then
					table.remove(pieces, cursor)
					drop(piece)
					if #pieces == 0 then
						break
					end
				end
			end
		end
	end
end

function CastleController.Start()
	folder = Instance.new("Folder")
	folder.Name = "CastleDecor"
	folder.Parent = workspace
	task.spawn(function()
		watch(workspace:WaitForChild("Zones"):WaitForChild(`Zone{CastleConfig.ZoneId}`))
	end)
end

return CastleController
