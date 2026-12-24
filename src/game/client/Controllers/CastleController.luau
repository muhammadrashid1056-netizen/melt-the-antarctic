--!strict
-- CastleController: what makes the ice castle of Zone 2 look like one (CastleConfig), on this client only: glowing windows,
-- gold trims, crystal tips, flags and banners, and the ice heart in the hall. Every piece hangs on the ice behind it: once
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
local GOLD = Color3.fromRGB(255, 205, 120)
local WARM = Color3.fromRGB(255, 166, 74)
local AQUA = Color3.fromRGB(92, 214, 255)
local CLOTH = Color3.fromRGB(58, 66, 190)
local FLAG = Vector3.new(0.3, 8, 15)
local PALE = Color3.fromRGB(226, 244, 255)

type Probe = { From: Vector3, Way: Vector3 } -- hits ice while the piece is held
type Piece = { Parts: { BasePart }, Probes: { Probe }, Flag: { Part: BasePart, Rest: CFrame, Seed: number }? }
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
	pane.Color = WARM
	frame.Size *= scale
	frame.CFrame = turn * CFrame.new(0, 0, -0.35)
	frame.Color = PALE
	if light then
		addLight(pane, WARM, 16, 1.4)
	end
	add({ pane, frame }, { { From = at + out * 3, Way = -out * 7 } })
	return true
end

local function addRing(centre: Vector3, radius: number, height: number, light: boolean): boolean
	local probes = {}
	for step = 0, 5 do
		local out = CFrame.Angles(0, step / 6 * math.pi * 2, 0).LookVector
		table.insert(probes, { From = centre + out * (radius + 1), Way = -out * 7 })
	end
	if not isHeld({ Parts = {}, Probes = probes }) then
		return false
	end
	local ring = newPart(Enum.PartType.Cylinder, Vector3.new(height, radius * 2, radius * 2), CFrame.new(centre) * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.SmoothPlastic)
	ring.Reflectance = 0.12
	if light then
		addLight(ring, AQUA, 60, 0.9)
	end
	add({ ring }, probes)
	return true
end

-- A crystal on a tower's tip, and a flag on the biggest.
local function addTip(tower: CastleConfig.Tower, centre: Vector3): boolean
	local tip = findIce(centre + Vector3.new(0, tower.Tip + 8, 0), Vector3.new(0, -1, 0), 9)
	if not tip then
		return false
	end
	local crystal, size, turn = IceShardModel.newCluster(random:NextInteger(1, IceShardModel.ClusterKinds))
	local tall = tower.Radius * 0.7
	crystal.Size = size * tall
	crystal.CFrame = CFrame.new(tip + Vector3.new(0, tall * 0.25, 0)) * turn
	crystal.Parent = folder
	local parts = { crystal }
	local piece = add(parts, { { From = tip + Vector3.new(0, 2, 0), Way = Vector3.new(0, -7, 0) } })
	if tower.Flag then
		local pole = newPart(Enum.PartType.Cylinder, Vector3.new(20, 0.8, 0.8), CFrame.new(tip + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.SmoothPlastic)
		local cloth = Instance.new("WedgePart")
		cloth.Size = FLAG
		cloth.Color = CLOTH
		cloth.Material = Enum.Material.Fabric
		dress(cloth)
		local rest = CFrame.new(tip + Vector3.new(0, 14.8, 0)) * CFrame.Angles(0, math.rad(68), 0)
		cloth.CFrame = rest * CFrame.new(0, 0, -FLAG.Z / 2 - 0.2)
		table.insert(parts, pole)
		table.insert(parts, cloth)
		piece.Flag = { Part = cloth, Rest = rest, Seed = random:NextNumber(0, 10) }
	end
	return true
end

local function addTower(tower: CastleConfig.Tower, x: number)
	local low = isLow()
	local centre = place(x, 0, tower.Z)
	try(function()
		return addRing(centre + Vector3.new(0, tower.Top + 0.6, 0), tower.Radius + CastleConfig.Eaves + 1.7, 1, false)
	end)
	if not low then
		try(function()
			return addRing(centre + Vector3.new(0, tower.Top - CastleConfig.HeadHeight, 0), tower.Radius + 2.8, 0.9, tower.Light)
		end)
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

local function addBanner(x: number, top: number): boolean
	local front = CastleConfig.Wall.Front - CastleConfig.Wall.Half
	local at = findIce(place(x, top - 4, front - 8), Vector3.new(0, 0, 1), 8)
	if not at then
		return false
	end
	local rest = CFrame.new(at.X, corner.Y + top, at.Z - 0.6)
	local rod = newPart(Enum.PartType.Cylinder, Vector3.new(9, 0.7, 0.7), rest, GOLD, Enum.Material.SmoothPlastic)
	local cloth = newPart(Enum.PartType.Block, Vector3.new(7, 15, 0.25), rest * CFrame.new(0, -7.5, 0), CLOTH, Enum.Material.Fabric)
	local star = newPart(Enum.PartType.Block, Vector3.new(3.2, 3.2, 0.3), rest * CFrame.new(0, -6.5, -0.1) * CFrame.Angles(0, 0, math.pi / 4), GOLD, Enum.Material.SmoothPlastic)
	local hem = newPart(Enum.PartType.Block, Vector3.new(7, 0.7, 0.35), rest * CFrame.new(0, -15, 0), GOLD, Enum.Material.SmoothPlastic)
	add({ rod, cloth, star, hem }, { { From = at - Vector3.new(0, 0, 3), Way = Vector3.new(0, 0, 7) } })
	return true
end

-- A gold ledge along a wall, in pieces that fall one by one. `spot` gives a place in front of the wall.
local function addLedge(spec: { From: number, To: number }, spot: (number) -> Vector3, way: Vector3)
	local count = math.ceil((spec.To - spec.From) / CastleConfig.LedgeLength)
	local length = (spec.To - spec.From) / count
	for index = 1, count do
		try(function()
			local at = findIce(spot(spec.From + (index - 0.5) * length), way, 8)
			if not at then
				return false
			end
			local ledge = newPart(Enum.PartType.Block, Vector3.new(length + 0.1, 1.3, 1.6), CFrame.lookAt(at, at - way), GOLD, Enum.Material.SmoothPlastic)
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
		newPart(Enum.PartType.Cylinder, Vector3.new(1, spec.Across + 1.8, spec.Across + 1.8), flat, GOLD, Enum.Material.SmoothPlastic),
		newPart(Enum.PartType.Cylinder, Vector3.new(1.3, spec.Across, spec.Across), flat, AQUA, Enum.Material.Neon),
	}
	for spoke = 0, 3 do
		table.insert(parts, newPart(Enum.PartType.Block, Vector3.new(0.45, spec.Across, 1.6), CFrame.new(at) * CFrame.Angles(0, 0, spoke * math.pi / 4), PALE, Enum.Material.SmoothPlastic))
	end
	addLight(parts[2], AQUA, 26, 1.8)
	add(parts, { { From = at - Vector3.new(0, 0, 3), Way = Vector3.new(0, 0, 7) } })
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
	for _, spec in CastleConfig.Banners do
		for _, side in { -1, 1 } do
			try(function()
				return addBanner(CastleConfig.Middle + side * spec[1], spec[2])
			end)
		end
	end
	try(addRose)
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
	local now = os.clock()
	for _, piece in pieces do
		local flag = piece.Flag
		if flag then
			local sway = math.sin(now * 2.1 + flag.Seed) + math.sin(now * 3.7 + flag.Seed * 2) * 0.5
			flag.Part.CFrame = flag.Rest * CFrame.Angles(0, math.rad(CastleConfig.FlagSway) * sway * 0.7, 0) * CFrame.new(0, 0, -FLAG.Z / 2 - 0.2)
		end
	end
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
		if built and (not near or (percent == 0 and lastPercent > 0)) then
			clear()
			built = false
			task.wait(0.5) -- a new castle's ice takes a moment to arrive
		end
		if near and not built and zoneFolder:GetAttribute("Thawed") ~= true then
			-- Only once the castle's ground and ice have streamed in.
			if workspace:Raycast(place(CastleConfig.Middle, 120, 4), Vector3.new(0, -140, 0), terrainOnly) then
				build(zoneFolder)
				built = true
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
