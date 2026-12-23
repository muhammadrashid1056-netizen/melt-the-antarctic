--!strict
-- ShoreBuilder: builds the Frozen Shore landscape (Milestone 8b, task B2) in the Game place, in Studio's Edit mode.
-- It is not part of the game and Rojo does not sync it. To run it: copy this file into src/game/server for a moment,
-- then in Studio's command bar: require(game.ServerScriptService.Server.ShoreBuilder:Clone()).Build(), delete the copy
-- again and save the place. Running it twice is safe: it replaces what it built.
--
-- It needs ServerStorage.MapTemplates (cleaned Creator Store models, see docs/CREDITS.md) and MeltConfig, because the
-- ground has to be flat and at height 0 under the melt field, and the finds must be deeper than the snow is thin.
--
-- Looking inland (+Z): open sea, beach and camp (spawn at 0, 0, 0), the melt field (Z 16 to 144), the forest edge, and
-- the glacier's peak on the horizon. Snowbanks rise on both sides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MeltField = require(ServerScriptService.Server.MeltField)

local ShoreBuilder = {}

local CELL = 4
local FIELD = MeltConfig.Fields[1]
local FIELD_LOW = FIELD.Corner
local FIELD_HIGH = FIELD_LOW + Vector3.new(FIELD.CellsX, 0, FIELD.CellsZ) * CELL
local HALF_WIDTH = 1024 -- studs either side of the middle, as wide as the map
local LAND_BACK = -76 -- Z where the seabed ends and only open water follows
local LAND_FRONT = 164 -- Z where the terrain ends
local PLATE_FRONT = 158 -- the flat Forest plate begins a little earlier, to cover the terrain's rounded edge
local BOTTOM, TOP = -12, 20
local WATER_LEVEL = -4
local FLAT_HALF = 92 -- flat ground this far to the sides: events and hazards stand here
local WALL_Z = -56 -- an invisible wall in waist-deep water

local terrain = workspace.Terrain
local rng = Random.new(8)

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function noise(x: number, z: number, scale: number, seed: number): number
	return math.clamp(math.noise(x / scale, z / scale, seed) + 0.5, 0, 1)
end

function ShoreBuilder.HeightAt(x: number, z: number): number
	local shoreline = -16 + (noise(x, 0, 46, 2.3) - 0.5) * 10
	if z < shoreline then
		-- A shelf shallow enough to wade in, up to the invisible wall; deeper behind it.
		return math.max((z - shoreline) * 0.22, if z > WALL_Z - 6 then WATER_LEVEL - 2 else BOTTOM + 3)
	end
	local side = smooth((math.abs(x) - FLAT_HALF) / 60)
	local far = smooth((math.abs(x) - 200) / 200)
	local ends = smooth((z - shoreline) / 30) * smooth((LAND_FRONT - 4 - z) / 30)
	return side * ends * (1.5 + noise(x, z, 34, 5.1) * 8 + far * noise(x, z, 90, 8.7) * 22)
end

local function materialAt(x: number, z: number, height: number): Enum.Material
	if height < -0.6 then
		return Enum.Material.Sand
	end
	-- Around the melt field the ground is thawed in a ragged ring, so the snow you can sweep stands out.
	local outside = math.max(math.abs(x) - FIELD_HIGH.X, FIELD_LOW.Z - z, z - FIELD_HIGH.Z)
	local ragged = noise(x, z, 17, 3.4)
	if z < 20 and math.abs(x) < 96 + ragged * 44 then
		return Enum.Material.Sand
	end
	if outside < 3 + ragged * 13 then
		for _, mound in FIELD.Mounds do
			local dx, dz = x - (FIELD_LOW.X + mound.X * CELL), z - (FIELD_LOW.Z + mound.Z * CELL)
			if dx * dx + dz * dz < (mound.Radius * CELL + 3) ^ 2 then
				return Enum.Material.Rock
			end
		end
		if z < 44 + noise(x, z, 26, 9.2) * 44 then
			return Enum.Material.Sand
		end
		return if noise(x, z, 13, 6.6) > 0.62 then Enum.Material.Ground else Enum.Material.LeafyGrass
	end
	return Enum.Material.Snow
end

local function buildTerrain()
	-- Open sea first; the land below overwrites its edge.
	terrain:FillRegion(Region3.new(Vector3.new(-HALF_WIDTH, BOTTOM, -1024), Vector3.new(HALF_WIDTH, TOP, LAND_FRONT)), CELL, Enum.Material.Air)
	terrain:FillRegion(Region3.new(Vector3.new(-HALF_WIDTH, BOTTOM, -1024), Vector3.new(HALF_WIDTH, WATER_LEVEL, LAND_BACK)), CELL, Enum.Material.Water)

	local cellsY = (TOP - BOTTOM) // CELL
	local cellsZ = (LAND_FRONT - LAND_BACK) // CELL
	local slab = 32 -- columns of cells per write
	for x0 = -HALF_WIDTH, HALF_WIDTH - 1, slab * CELL do
		local materials, solids, liquids = {}, {}, {}
		for ix = 1, slab do
			local mx, sx, lx = {}, {}, {}
			for iy = 1, cellsY do
				mx[iy], sx[iy], lx[iy] = table.create(cellsZ), table.create(cellsZ), table.create(cellsZ)
			end
			local x = x0 + (ix - 0.5) * CELL
			for iz = 1, cellsZ do
				local z = LAND_BACK + (iz - 0.5) * CELL
				local height = ShoreBuilder.HeightAt(x, z)
				local material = materialAt(x, z, height)
				for iy = 1, cellsY do
					local low = BOTTOM + (iy - 1) * CELL
					local solid = math.clamp((height - low - CELL / 2) / CELL, 0, 1) -- see MeltField on the half cell
					mx[iy][iz] = if solid > 0 then material else Enum.Material.Air
					sx[iy][iz] = solid
					lx[iy][iz] = if solid < 1 and low < WATER_LEVEL and z < 0 then 1 else 0
				end
			end
			materials[ix], solids[ix], liquids[ix] = mx, sx, lx
		end
		terrain:WriteVoxelChannels(
			Region3.new(Vector3.new(x0, BOTTOM, LAND_BACK), Vector3.new(x0 + slab * CELL, TOP, LAND_FRONT)),
			CELL,
			{ SolidMaterial = materials, SolidOccupancy = solids, LiquidOccupancy = liquids } :: any
		)
		task.wait()
	end
	terrain.WaterColor = Color3.fromRGB(38, 122, 150)
	terrain.WaterTransparency = 0.45
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.18
	terrain.WaterWaveSpeed = 9
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(226, 205, 160))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(122, 158, 84))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(134, 118, 92))
end

-- The flat plates now start where the terrain ends.
local function trimPlates()
	local plate = workspace:FindFirstChild("Baseplate") :: Part
	plate.Size = Vector3.new(2048, 16, 1024 - PLATE_FRONT)
	plate.Position = Vector3.new(0, -8, (1024 + PLATE_FRONT) / 2)
	local band = workspace.Ground.Z1_Shore :: Part
	band.Size = Vector3.new(700, 0.1, 200 - PLATE_FRONT)
	band.Position = Vector3.new(0, 0.05, (200 + PLATE_FRONT) / 2)
end

-- Helpers for the props ---------------------------------------------------------

local shore: Folder -- always shown
local small: Folder -- removed in Low Performance mode

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, material: Enum.Material, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cframe
	p.Material = material
	p.Color = color
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function place(template: string, parent: Instance, scale: number, cframe: CFrame, collide: boolean): Model
	local source = ServerStorage.MapTemplates:FindFirstChild(template)
	assert(source, `ShoreBuilder: no template {template}`)
	local model = source:Clone() :: Model
	model:ScaleTo(scale)
	model:PivotTo(cframe)
	-- Rest the lowest point on the given height, whatever the model's pivot.
	local box, size = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + (cframe.Position - Vector3.new(box.X, box.Y - size.Y / 2, box.Z)))
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = collide
			item.CanQuery = collide
			item.CastShadow = item.Size.Magnitude > 3
		end
	end
	model.Parent = parent
	return model
end

local function driftwood(parent: Instance, at: Vector3, length: number)
	local wood = Color3.fromRGB(150, 132, 112)
	local turn = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local model = Instance.new("Model")
	model.Name = "Driftwood"
	part(model, "Trunk", Vector3.new(length, 0.9, 0.9), turn * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, 0.05), Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	part(model, "Branch", Vector3.new(length * 0.4, 0.45, 0.45), turn * CFrame.new(length * 0.2, 0.7, 0.6) * CFrame.Angles(0.3, -0.7, 0.45), Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	for _, item in model:GetChildren() do
		(item :: Part).CanCollide = false
	end
	model.Parent = parent
end

-- The camp on the beach -----------------------------------------------------------

local function buildCamp()
	local camp = Instance.new("Model")
	camp.Name = "Camp"
	local wood = Color3.fromRGB(124, 86, 58)
	local canvas = Color3.fromRGB(240, 120, 60)
	local cream = Color3.fromRGB(250, 236, 208)

	-- Tent: an A-frame, open towards the fire.
	local tent = CFrame.new(38, 0, 0) * CFrame.Angles(0, math.rad(68), 0)
	local slope = math.atan2(8, 5.4)
	local length = math.sqrt(8 ^ 2 + 5.4 ^ 2) + 0.6
	for side = -1, 1, 2 do
		part(camp, "Canvas", Vector3.new(length, 0.3, 12), tent * CFrame.new(side * 2.7, 4, 0) * CFrame.Angles(0, 0, -side * slope), Enum.Material.Fabric, canvas)
		part(camp, "Stripe", Vector3.new(length + 0.05, 0.36, 1.6), tent * CFrame.new(side * 2.7, 4, 2.6) * CFrame.Angles(0, 0, -side * slope), Enum.Material.Fabric, cream)
		local back = Instance.new("WedgePart")
		back.Name = "Back"
		back.Size = Vector3.new(0.3, 8, 5.4)
		back.CFrame = tent * CFrame.new(side * 2.7, 4, 5.6) * CFrame.Angles(0, -side * math.pi / 2, 0)
		back.Material = Enum.Material.Fabric
		back.Color = canvas
		back.Anchored = true
		back.CanTouch = false
		back.Parent = camp
	end
	part(camp, "Ridge", Vector3.new(13.6, 0.4, 0.4), tent * CFrame.new(0, 8.1, 0) * CFrame.Angles(0, math.pi / 2, 0), Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	part(camp, "Rug", Vector3.new(8, 0.2, 10), tent * CFrame.new(0, 0.1, 0), Enum.Material.Fabric, Color3.fromRGB(80, 118, 160))
	part(camp, "Bedroll", Vector3.new(2.6, 0.7, 7), tent * CFrame.new(-1.8, 0.5, 0.6), Enum.Material.Fabric, Color3.fromRGB(196, 70, 70))
	part(camp, "Pillow", Vector3.new(2.2, 0.8, 1.4), tent * CFrame.new(-1.8, 1, 3.4), Enum.Material.Fabric, cream)

	-- Campfire with a ring of stones and two log seats.
	local fire = CFrame.new(22, 0, -5)
	for index = 1, 7 do
		local angle = index / 7 * math.pi * 2
		local size = 1.1 + (index % 3) * 0.2
		part(camp, "Stone", Vector3.one * size, fire * CFrame.new(math.cos(angle) * 2.2, 0.2, math.sin(angle) * 2.2), Enum.Material.Slate, Color3.fromRGB(112, 116, 124), Enum.PartType.Ball)
	end
	for index = 1, 3 do
		local lean = CFrame.Angles(0, index / 3 * math.pi * 2, 0) * CFrame.new(0.7, 0.9, 0) * CFrame.Angles(0, 0, math.rad(125))
		part(camp, "Log", Vector3.new(2.6, 0.5, 0.5), fire * lean, Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	end
	local ember = part(camp, "Ember", Vector3.new(1.4, 0.5, 1.4), fire * CFrame.new(0, 0.3, 0), Enum.Material.Neon, Color3.fromRGB(255, 130, 40))
	ember.CanCollide = false
	local flame = Instance.new("Fire")
	flame.Heat = 6
	flame.Size = 5
	flame.Parent = ember
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 170, 90)
	glow.Range = 22
	glow.Brightness = 1.6
	glow.Parent = ember
	part(camp, "LogSeat", Vector3.new(7, 1.7, 1.7), CFrame.new(20, 0.75, -11) * CFrame.Angles(0, 0.2, 0), Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	part(camp, "LogSeat", Vector3.new(6, 1.7, 1.7), CFrame.new(15.5, 0.75, -2.5) * CFrame.Angles(0, 1.25, 0), Enum.Material.Wood, wood, Enum.PartType.Cylinder)

	-- Supplies and a flag you can see from the snow.
	for index, spot in { Vector3.new(48, 1.5, 8), Vector3.new(51.5, 1.5, 6.5), Vector3.new(49.4, 4.4, 7.4) } do
		local crate = CFrame.new(spot) * CFrame.Angles(0, index * 0.35, 0)
		part(camp, "Crate", Vector3.one * 3, crate, Enum.Material.WoodPlanks, Color3.fromRGB(164, 118, 76))
	end
	part(camp, "Barrel", Vector3.new(3.4, 2.6, 2.6), CFrame.new(46.5, 1.7, 3.4) * CFrame.Angles(0, 0, math.pi / 2), Enum.Material.WoodPlanks, Color3.fromRGB(136, 92, 60), Enum.PartType.Cylinder)
	part(camp, "Pole", Vector3.new(16, 0.4, 0.4), CFrame.new(27.5, 8, 8) * CFrame.Angles(0, 0, math.pi / 2), Enum.Material.Wood, wood, Enum.PartType.Cylinder)
	local flag = part(camp, "Flag", Vector3.new(5.4, 3.2, 0.15), CFrame.new(30.3, 14, 8), Enum.Material.Fabric, Color3.fromRGB(70, 170, 220))
	flag.CanCollide = false
	local band = part(camp, "FlagBand", Vector3.new(5.42, 0.9, 0.17), CFrame.new(30.3, 14, 8), Enum.Material.Fabric, cream)
	band.CanCollide = false
	camp.Parent = shore

	-- Dock and boat. The deck is 6 studs above the bottom of the dock model (its lamp makes it look taller).
	local dock = place("Dock", shore, 1, CFrame.new(62, -8, -44), false)
	for _, item in dock:GetDescendants() do
		if item:IsA("Part") then
			item.CanCollide = true -- the model's own invisible collision boxes
			item.Transparency = 1
		end
	end
	place("RowingBoat", shore, 1, CFrame.new(79, WATER_LEVEL - 1, -47) * CFrame.Angles(0, 0.3, 0), true)

	-- The spawn is a clear patch of sand.
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation") :: SpawnLocation
	spawn.CFrame = CFrame.new(0, -0.55, 0) * CFrame.Angles(0, math.pi, 0) -- facing inland, to the glacier
	spawn.Transparency = 1
	for _, item in spawn:GetChildren() do
		if item:IsA("Decal") then
			item.Transparency = 1
		end
	end
end

-- Things under the snow --------------------------------------------------------------

-- The least snow over a circle, so a find is never sticking out before it is swept free.
local function snowOver(field: MeltField.MeltField, x: number, z: number, radius: number): number
	local least = math.huge
	for dx = -1, 1 do
		for dz = -1, 1 do
			least = math.min(least, field:GetHeight(Vector3.new(x + dx * radius, 0, z + dz * radius)))
		end
	end
	return least
end

local function buildFinds(): { [string]: number }
	local field = MeltField.new(FIELD)
	field:Refill(1)
	local finds = Instance.new("Folder")
	finds.Name = "Finds"
	finds.Parent = shore
	local used: { Vector3 } = {}
	local counts: { [string]: number } = {}
	local mound = FIELD.Mounds[1]
	local ice = FIELD_LOW + Vector3.new(mound.X, 0, mound.Z) * CELL

	local function spot(height: number, radius: number, zLow: number, zHigh: number): Vector3?
		for _ = 1, 400 do
			local at = Vector3.new(rng:NextNumber(-56, 56), 0, rng:NextNumber(zLow, zHigh))
			local clear = (at - ice).Magnitude > mound.Radius * CELL + radius + 2 and snowOver(field, at.X, at.Z, radius) >= height
			for _, other in used do
				if (other - at).Magnitude < radius + 7 then
					clear = false
				end
			end
			if clear then
				table.insert(used, at)
				return at
			end
		end
		return nil
	end
	local function scatter(name: string, count: number, height: number, radius: number, zLow: number, zHigh: number, make: (Vector3, number) -> ())
		for index = 1, count do
			local at = spot(height, radius, zLow, zHigh)
			if at then
				make(at, index)
				counts[name] = (counts[name] or 0) + 1
			end
		end
	end

	-- The rowing boat needs the deepest snow, so it chooses first. It is half sunk in the sand.
	scatter("boat", 1, 3.2, 5, 40, 90, function(at)
		local boat = place("RowingBoat", finds, 0.9, CFrame.new(at - Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0.9, 0.12), true)
		boat.Name = "OldBoat"
		local oars = boat:FindFirstChild("Oars", true)
		if oars then
			oars:Destroy()
		end
	end)
	scatter("driftwood", 5, 2, 3, 26, 80, function(at)
		driftwood(finds, at, rng:NextNumber(6, 9))
	end)
	scatter("shell", 16, 0.9, 1, 24, 72, function(at, index)
		place(`Shell{index % 3 + 1}`, finds, rng:NextNumber(1.3, 2.1), CFrame.new(at - Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), false)
	end)
	scatter("rock", 7, 2.4, 2, 60, 136, function(at, index)
		place(`Rock{index % 2 + 1}`, finds, 0.13, CFrame.new(at - Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), true)
	end)
	-- Small flowers on the grass: one ball each, so they cost almost nothing.
	local petals = { Color3.fromRGB(255, 214, 90), Color3.fromRGB(236, 130, 170), Color3.fromRGB(250, 250, 255), Color3.fromRGB(150, 130, 230) }
	scatter("flowers", 14, 1.4, 1.5, 88, 138, function(at, index)
		for petal = 1, 4 do
			local offset = Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(0.35, 0.8), rng:NextNumber(-1.4, 1.4))
			local flower = part(finds, "Flower", Vector3.new(0.6, 0.4, 0.6), CFrame.new(at + offset), Enum.Material.SmoothPlastic, petals[(index + petal // 4) % #petals + 1])
			flower.CanCollide = false
			flower.CanQuery = false
			flower.CastShadow = false
		end
	end)
	return counts
end

-- Rocks, forest edge, icebergs and the glacier's peak -------------------------------------

local function buildSurroundings()
	for index, spot in {
		Vector3.new(-98, -9, -62), Vector3.new(-122, -9, -74), Vector3.new(126, -9, -66), Vector3.new(152, -9, -92), Vector3.new(-176, -9, -100),
	} do
		place(`Rock{index % 2 + 1}`, shore, 0.75 + (index % 3) * 0.25, CFrame.new(spot) * CFrame.Angles(0, index * 1.7, 0), true)
	end
	for index = 1, 12 do
		local side = if index % 2 == 0 then 1 else -1
		local x, z = side * rng:NextNumber(72, 118), rng:NextNumber(-24, 10)
		place(`Rock{index % 2 + 1}`, small, rng:NextNumber(0.1, 0.24), CFrame.new(x, ShoreBuilder.HeightAt(x, z) - 0.6, z) * CFrame.Angles(0, index, 0), true)
	end
	for index = 1, 3 do
		local x, z = -70 + index * 8, -20 - index * 3
		driftwood(small, Vector3.new(x, ShoreBuilder.HeightAt(x, z), z), 7)
	end

	-- A dense dark line of pines, open in the middle for the way to the forest.
	local detail = workspace.Scenery.Detail
	local pine = detail:FindFirstChild("Pine_1") :: Model
	local forest = Instance.new("Model")
	forest.Name = "ForestEdge"
	forest.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for row = 0, 2 do
		for index = 0, 13 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (30 + (index // 2) * 25 + row * 9 + rng:NextNumber(-5, 5))
			local z = 166 + row * 11 + rng:NextNumber(-3, 3)
			local tree = pine:Clone()
			tree.Name = "Pine"
			tree:ScaleTo(pine:GetScale() * rng:NextNumber(1.15, 1.9))
			local _, size = tree:GetBoundingBox()
			tree:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
			local box = tree:GetBoundingBox()
			tree:PivotTo(tree:GetPivot() + Vector3.new(0, size.Y / 2 - box.Y - 0.6, 0))
			tree.Parent = forest
		end
	end
	forest.Parent = shore

	local backdrop = workspace.Scenery.Backdrop
	local jagged = backdrop:FindFirstChild("Mtn_Jagged") :: Model
	local function rise(name: string, height: number, x: number, z: number, base: number, turn: number, color: Color3, parent: Instance): Model
		local model = jagged:Clone()
		model.Name = name
		local _, size = model:GetBoundingBox()
		model:ScaleTo(model:GetScale() * height / size.Y)
		model:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0))
		local box, scaled = model:GetBoundingBox()
		model:PivotTo(model:GetPivot() + Vector3.new(x - box.X, base + scaled.Y / 2 - box.Y, z - box.Z))
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				item.Color = color
				item.CastShadow = false
			end
		end
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		model.Parent = parent
		return model
	end
	local ice = Color3.fromRGB(140, 200, 240)
	rise("GlacierPeak", 520, 0, 985, -20, 0.4, ice, shore)
	rise("GlacierShoulder", 360, -230, 960, -20, 2.1, ice, shore)
	rise("GlacierShoulder", 330, 240, 965, -20, 4.0, ice, shore)

	for index, berg in {
		Vector3.new(-150, 34, -300), Vector3.new(190, 46, -390), Vector3.new(-380, 60, -520), Vector3.new(40, 40, -620), Vector3.new(430, 54, -560), Vector3.new(-60, 22, -210),
	} do
		rise("Iceberg", berg.Y, berg.X, berg.Z, WATER_LEVEL - berg.Y * 0.18, index * 1.3, Color3.fromRGB(205, 232, 248), shore)
	end

	local wall = part(shore, "SeaWall", Vector3.new(2048, 60, 2), CFrame.new(0, 18, WALL_Z), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1))
	wall.Transparency = 1
	wall.CanQuery = false
	wall.CastShadow = false
	local bed = part(shore, "SeaBed", Vector3.new(2048, 2, 1024 + LAND_BACK), CFrame.new(0, BOTTOM - 1, (LAND_BACK - 1024) / 2), Enum.Material.Sand, Color3.fromRGB(24, 78, 104))
	bed.CastShadow = false
end

-- The mountains that stood in the sea are kept in ServerStorage, out of the game.
local function openHorizon(): number
	local store = ServerStorage:FindFirstChild("OldBackdrop") or Instance.new("Folder")
	store.Name = "OldBackdrop"
	store.Parent = ServerStorage
	local moved = 0
	for _, model in workspace.Scenery.Backdrop:GetChildren() do
		if (model :: Model):GetBoundingBox().Z < -330 then
			model.Parent = store
			moved += 1
		end
	end
	return moved
end

-- Old props stand on the new ground.
local function settleProps(): number
	local count = 0
	for _, item in workspace.Scenery.Detail:GetChildren() do
		if item:IsA("Model") and item ~= small :: any then
			local box = item:GetBoundingBox()
			if box.Z < LAND_FRONT then
				local lifted = item:GetAttribute("ShoreLift")
				local height = ShoreBuilder.HeightAt(box.X, box.Z)
				item:PivotTo(item:GetPivot() + Vector3.new(0, height - (if type(lifted) == "number" then lifted else 0), 0))
				item:SetAttribute("ShoreLift", height)
				count += 1
			end
		end
	end
	return count
end

function ShoreBuilder.Build(): string
	local scenery = workspace.Scenery
	for _, old in { scenery:FindFirstChild("Shore"), scenery.Detail:FindFirstChild("ShoreSmall") } do
		if old then
			old:Destroy()
		end
	end
	shore = Instance.new("Folder")
	shore.Name = "Shore"
	shore.Parent = scenery
	small = Instance.new("Folder")
	small.Name = "ShoreSmall"
	small.Parent = scenery.Detail

	buildTerrain()
	trimPlates()
	local moved = openHorizon()
	local settled = settleProps()
	buildCamp()
	local counts = buildFinds()
	buildSurroundings()

	-- The scenery models look the same at the lowest mesh detail, and cost a phone far fewer triangles.
	for _, item in scenery:GetDescendants() do
		if item:IsA("MeshPart") then
			item.RenderFidelity = Enum.RenderFidelity.Performance
		end
	end

	local parts = 0
	for _, root in { shore, small } do
		for _, item in root:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
			end
		end
	end
	local list = {}
	for name, count in counts do
		table.insert(list, `{name} {count}`)
	end
	return `{parts} new parts, {moved} mountains stored, {settled} props settled, finds: {table.concat(list, ", ")}`
end

return ShoreBuilder
