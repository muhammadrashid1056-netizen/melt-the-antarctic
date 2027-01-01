--!strict
-- ZoneService: builds each zone's ice field from ZoneConfig and resets it from a template.
--
-- Layout in the Game place (made at runtime):
--   Workspace.Zones.Zone1            Folder. Attributes: ZoneId, BlocksTotal, BlocksLeft, MeltPercent
--   Workspace.Zones.Zone1.Ice        Folder of anchored ice blocks. Attributes: Hp, MaxHp, ZoneId
--   ServerStorage.ZoneTemplates.Zone1  The untouched field, cloned on every reset
--
-- The grid is generated from config so it stays in Git and is easy to retune. Scenery around the
-- field is built in Studio. IceService applies damage and updates BlocksLeft/MeltPercent.
--
-- A zone with Open set has open ground where its events happen (GetEventBounds), away from its ice.
--
-- A zone in MeltConfig.Fields has no blocks: it is a MeltField (one ice structure of terrain, see GetField) with the same
-- folder attributes, where BlocksTotal and BlocksLeft are the structure's size in block equivalents.
--   IceBroke(buffer)  server -> client: which cells just broke or fell (MeltField.TakeBreaks), for effects

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CastleShell = require(script.Parent.Parent.CastleShell)
local ClearIce = require(script.Parent.Parent.ClearIce)
local MeltField = require(script.Parent.Parent.MeltField)
local MountainShell = require(script.Parent.Parent.MountainShell)
local Remotes = require(script.Parent.Parent.Remotes)

local ZoneService = {}

local wornRemote: RemoteEvent?, brokeRemote: RemoteEvent? = nil, nil

local partySize = 1 -- set from the party's size once the lobby sends parties (milestone 4)
local zonesFolder: Folder
local templatesFolder: Folder
local fields: { [number]: MeltField.MeltField } = {}
type Shell = { Restore: (any) -> (), TakeLoose: (any) -> { MeltField.Removed } }
local shells: { [number]: Shell } = {} -- models around a field's ice

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local GROUND_SEARCH = 60 -- studs down
local groundOnly = RaycastParams.new()
groundOnly.FilterType = Enum.RaycastFilterType.Include
groundOnly.FilterDescendantsInstances = { workspace.Terrain }
groundOnly.IgnoreWater = true

local FIRST_DRAW_SLICE = 0.003 -- seconds per frame
local undrawn: { [number]: boolean } = {} -- far structures, not drawn before someone can see them (MeltConfig.Borrows)

local function zoneName(zoneId: number): string
	return `Zone{zoneId}`
end

-- Builds the untouched ice field for a zone, outside the DataModel.
local function buildTemplate(zone: ZoneConfig.Zone): Folder
	local ice = Instance.new("Folder")
	ice.Name = "Ice"

	if zone.Open then
		return ice
	end
	local step = zone.BlockSize + zone.BlockGap
	local countX, countZ = zone.GridSize.X, zone.GridSize.Y
	-- Offset so the grid is centred on Origin.
	local startX = zone.Origin.X - (countX - 1) * step / 2
	local startZ = zone.Origin.Z - (countZ - 1) * step / 2
	local y = zone.Origin.Y + zone.BlockSize / 2

	for ix = 1, countX do
		for iz = 1, countZ do
			local block = Instance.new("Part")
			block.Name = `Ice_{ix}_{iz}`
			block.Size = Vector3.one * zone.BlockSize
			block.Position = Vector3.new(startX + (ix - 1) * step, y, startZ + (iz - 1) * step)
			block.Anchored = true
			block.CanTouch = false
			block.CastShadow = false
			block.Material = Enum.Material.Ice
			block.Color = zone.IceColor
			block.Reflectance = zone.IceReflectance
			block.TopSurface = Enum.SurfaceType.Smooth
			block.BottomSurface = Enum.SurfaceType.Smooth
			block:SetAttribute("ZoneId", zone.Id)
			-- Which blocks are snow is fixed by a hash of the block's grid cell, so every refreeze gives the same field.
			local hash = bit32.bxor(ix * 73856093, iz * 19349663, zone.Id * 83492791) % 1000
			if hash / 1000 < (zone.SnowFraction or 0) then
				block:SetAttribute("Snow", true)
				block.Material = Enum.Material.Snow
				block.Color = Color3.fromRGB(245, 249, 255)
				block.Reflectance = 0
			end
			block.Parent = ice
		end
	end
	return ice
end

-- Copies a terrain field's true amounts to the zone folder's attributes (the shared melt bar).
local function publishField(zoneId: number, field: MeltField.MeltField)
	local zoneFolder = getOrCreateFolder(zonesFolder, zoneName(zoneId))
	local melted = field:GetMelted()
	local total = field.Config.Blocks
	zoneFolder:SetAttribute("BlocksTotal", total)
	zoneFolder:SetAttribute("BlocksLeft", if melted >= 1 then 0 else math.max(math.ceil(total * (1 - melted)), 1))
	zoneFolder:SetAttribute("MeltPercent", math.floor(melted * 1000 + 0.5) / 10) -- one decimal place
	for index in field.Parts do
		zoneFolder:SetAttribute(`MeltPercent{index}`, math.floor(field:GetPartMelted(index) * 100)) -- BeastController
	end
end

-- Puts a fresh copy of the template into the zone, with HP for the current party size.
local function spawnField(zoneId: number)
	local zone = ZoneConfig.Get(zoneId)
	local name = zoneName(zoneId)
	local zoneFolder = getOrCreateFolder(zonesFolder, name)

	local field = fields[zoneId]
	if field then
		field:Refill(1 + ZoneConfig.PartyHpScale * (partySize - 1))
		local shell = shells[zoneId]
		if shell then
			shell:Restore()
		end
		zoneFolder:SetAttribute("ZoneId", zone.Id)
		publishField(zoneId, field)
		return
	end

	local old = zoneFolder:FindFirstChild("Ice")
	if old then
		old:Destroy()
	end

	local template = templatesFolder:FindFirstChild(name)
	assert(template, `ZoneService: no template for {name}`)

	local ice = template:Clone()
	ice.Name = "Ice" -- the template itself is named after the zone
	local iceHp = ZoneConfig.GetBlockHp(zoneId, partySize)
	local snowHp = ZoneConfig.GetBlockHp(zoneId, partySize, true)
	local count = 0
	for _, block in ice:GetChildren() do
		local hp = if block:GetAttribute("Snow") then snowHp else iceHp
		block:SetAttribute("MaxHp", hp)
		block:SetAttribute("Hp", hp)
		count += 1
	end
	ice.Parent = zoneFolder

	zoneFolder:SetAttribute("ZoneId", zone.Id)
	zoneFolder:SetAttribute("BlocksTotal", count)
	zoneFolder:SetAttribute("BlocksLeft", count)
	zoneFolder:SetAttribute("MeltPercent", 0)
end

-- Public API ----------------------------------------------------------------

function ZoneService.GetZoneFolder(zoneId: number): Folder?
	local folder = zonesFolder:FindFirstChild(zoneName(zoneId))
	return if folder and folder:IsA("Folder") then folder else nil
end

-- The zone's terrain field, or nil for a zone made of blocks.
function ZoneService.GetField(zoneId: number): MeltField.MeltField?
	return fields[zoneId]
end

-- The models around the zone's field, if it has any (Zone 2's palace, Zone 5's peaks).
function ZoneService.GetShell(zoneId: number): Shell?
	return shells[zoneId]
end

-- Call after changing a field, so the melt bar follows.
function ZoneService.PublishField(zoneId: number)
	local field = fields[zoneId]
	if field then
		publishField(zoneId, field)
	end
end

-- The folder of ice blocks. Nil for a zone that is a terrain field.
function ZoneService.GetIceFolder(zoneId: number): Folder?
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	local ice = zoneFolder and zoneFolder:FindFirstChild("Ice")
	return if ice and ice:IsA("Folder") then ice else nil
end

-- The field's box: min and max corners, from the ground to the top of the blocks.
function ZoneService.GetFieldBounds(zoneId: number): (Vector3, Vector3)
	local field = fields[zoneId]
	if field then
		return field.Low, field.High
	end
	local zone = ZoneConfig.Get(zoneId)
	local step = zone.BlockSize + zone.BlockGap
	local halfX = ((zone.GridSize.X - 1) * step + zone.BlockSize) / 2
	local halfZ = ((zone.GridSize.Y - 1) * step + zone.BlockSize) / 2
	local min = Vector3.new(zone.Origin.X - halfX, zone.Origin.Y, zone.Origin.Z - halfZ)
	local max = Vector3.new(zone.Origin.X + halfX, zone.Origin.Y + zone.BlockSize, zone.Origin.Z + halfZ)
	return min, max
end

-- Where the zone's events happen: around the ice, or on the open ground of a zone that has some.
function ZoneService.GetEventBounds(zoneId: number): (Vector3, Vector3)
	local zone = ZoneConfig.Get(zoneId)
	if zone.Open then
		local half = Vector3.new(zone.Open.X / 2 - ZoneConfig.OpenMargin, 0, zone.Open.Y / 2 - ZoneConfig.OpenMargin)
		local middle = zone.OpenAt or zone.Origin
		return middle - half, middle + half
	end
	return ZoneService.GetFieldBounds(zoneId)
end

function ZoneService.GetPartySize(): number
	return partySize
end

-- World Y a character's feet need at this spot to stand on the zone's ice.
function ZoneService.GetSurfaceHeight(zoneId: number, position: Vector3): number
	local field = fields[zoneId]
	if field then
		return field:GetHeight(position)
	end
	local _, max = ZoneService.GetFieldBounds(zoneId)
	return max.Y
end

-- A spot next to a field, moved towards the middle if the walls around a basin or a canyon would be in the way.
function ZoneService.KeepOpen(zoneId: number, position: Vector3): Vector3
	local zone = ZoneConfig.Get(zoneId)
	if zone.Open then
		local middle = zone.OpenAt or zone.Origin
		local x = math.clamp(position.X, middle.X - zone.Open.X / 2, middle.X + zone.Open.X / 2)
		local z = math.clamp(position.Z, middle.Z - zone.Open.Y / 2, middle.Z + zone.Open.Y / 2)
		return Vector3.new(x, middle.Y + position.Y, z) -- events count their height from the ground
	end
	local field = fields[zoneId]
	local basin = field and field.Config.Basin
	if not field or not basin then
		return position
	end
	local middle = (field.Low + field.High) / 2
	local x, z = (position.X - middle.X) / basin.OpenHalf.X, (position.Z - middle.Z) / basin.OpenHalf.Y
	local out = (math.abs(x) ^ 2.6 + math.abs(z) ^ 2.6) ^ (1 / 2.6)
	if out <= 1 then
		return position
	end
	return Vector3.new(middle.X + x / out * basin.OpenHalf.X, position.Y, middle.Z + z / out * basin.OpenHalf.Y)
end

-- World Y of the ground at a spot. In a basin, the ice or the floor there; under a structure, the foot of it; next to one,
-- the snow there (the castle stands on a hill with a trench around it, the village before it on low ground).
function ZoneService.GetGroundHeight(zoneId: number, position: Vector3): number
	local field = fields[zoneId]
	local base = ZoneConfig.Get(zoneId).Origin.Y
	if not field then
		return base
	elseif field.Config.Basin then
		return field:GetHeight(position)
	elseif field.Config.OnLand then
		local ground = field:GetGround(position)
		if ground then
			return ground
		end
	elseif position.X > field.Low.X and position.X < field.High.X and position.Z > field.Low.Z and position.Z < field.High.Z then
		return field.Low.Y
	end
	local from = Vector3.new(position.X, math.max(base, field.Low.Y) + 5, position.Z)
	local hit = workspace:Raycast(from, Vector3.new(0, -GROUND_SEARCH, 0), groundOnly)
	return if hit then hit.Position.Y else base
end

-- A terrain zone that was finished (FinaleService) stays thawed until Reset. Replicated as the attribute Thawed.
function ZoneService.SetThawed(zoneId: number)
	local folder = ZoneService.GetZoneFolder(zoneId)
	if folder then
		folder:SetAttribute("Thawed", true)
	end
end

function ZoneService.IsThawed(zoneId: number): boolean
	local folder = ZoneService.GetZoneFolder(zoneId)
	return folder ~= nil and folder:GetAttribute("Thawed") == true
end

-- True from the start of a terrain zone's finale until it is thawed.
function ZoneService.IsFinishing(zoneId: number): boolean
	local folder = ZoneService.GetZoneFolder(zoneId)
	return folder ~= nil and folder:GetAttribute("FinaleAt") ~= nil and not ZoneService.IsThawed(zoneId)
end

-- Used by the lobby hand-off later. Takes effect at the next reset.
function ZoneService.SetPartySize(size: number)
	partySize = math.clamp(math.floor(size), 1, 8)
end

-- Puts back some of the zone's melted blocks (Blizzard). Up to `count` missing blocks, chosen at random, at full HP,
-- skipping any cell a player is standing in so nobody is shoved. Returns how many came back (none in an ice structure).
function ZoneService.RefreezeBlocks(zoneId: number, count: number): number
	local field = fields[zoneId]
	if field then
		return 0 -- a structure stays broken
	end
	local ice = ZoneService.GetIceFolder(zoneId)
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	local template = templatesFolder:FindFirstChild(zoneName(zoneId))
	if not ice or not zoneFolder or not template then
		return 0
	end
	local zone = ZoneConfig.Get(zoneId)
	local iceHp = ZoneConfig.GetBlockHp(zoneId, partySize)
	local snowHp = ZoneConfig.GetBlockHp(zoneId, partySize, true)
	local present: { [string]: boolean } = {}
	for _, block in ice:GetChildren() do
		present[block.Name] = true
	end
	local missing: { BasePart } = {}
	for _, block in template:GetChildren() do
		if block:IsA("BasePart") and not present[block.Name] then
			table.insert(missing, block)
		end
	end
	local standing: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(standing, root.Position)
		end
	end
	local rng = Random.new()
	local restored = 0
	while restored < count and #missing > 0 do
		local index = rng:NextInteger(1, #missing)
		local source = table.remove(missing, index) :: BasePart
		local blocked = false
		for _, position in standing do
			local offset = position - source.Position
			if math.abs(offset.X) < zone.BlockSize / 2 + 4 and math.abs(offset.Z) < zone.BlockSize / 2 + 4 then
				blocked = true
				break
			end
		end
		if not blocked then
			local block = source:Clone()
			local hp = if block:GetAttribute("Snow") then snowHp else iceHp
			block:SetAttribute("MaxHp", hp)
			block:SetAttribute("Hp", hp)
			block.Parent = ice
			restored += 1
		end
	end
	if restored > 0 then
		local total = zoneFolder:GetAttribute("BlocksTotal")
		local left = #ice:GetChildren()
		zoneFolder:SetAttribute("BlocksLeft", left)
		if type(total) == "number" and total > 0 then
			zoneFolder:SetAttribute("MeltPercent", math.floor((total - left) / total * 1000 + 0.5) / 10)
		end
	end
	return restored
end

-- Refreezes a zone: every block comes back at full HP.
function ZoneService.Reset(zoneId: number)
	local folder = ZoneService.GetZoneFolder(zoneId)
	if folder then
		folder:SetAttribute("Thawed", nil)
		folder:SetAttribute("FinaleAt", nil)
		folder:SetAttribute("Champion", nil)
		folder:SetAttribute("WallStood", nil)
		folder:SetAttribute("Talk", nil)
		folder:SetAttribute("Smashed", nil)
		folder:SetAttribute("OtherFreeAt", nil)
	end
	spawnField(zoneId)
	print(`[ZoneService] {zoneName(zoneId)} reset`)
end

-- A structure whose look borrows another one's terrain slots (MeltConfig.Borrows) gets them while someone can see it.
local function watchLooks()
	local taken: { [number]: boolean } = {}
	while true do
		for zoneId, config in MeltConfig.Fields do
			local borrows = config.Borrows
			if not borrows then
				continue
			end
			local wanted = ZoneService.IsThawed(borrows.Thawed)
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and root.Position.Z > borrows.FromZ then
					wanted = true
				end
			end
			if wanted ~= (taken[zoneId] or false) then
				taken[zoneId] = wanted
				if wanted then
					undrawn[zoneId] = nil
				end
				MeltField.ApplyLook(if wanted then config.Look else MeltConfig.Fields[borrows.Zone].Look)
			end
		end
		task.wait(0.5)
	end
end

-- Tells the clients now what a hit just did, instead of with the next round (projectiles: it has to show as they touch it).
function ZoneService.ShowNow(zoneId: number)
	local field = fields[zoneId]
	if not field or undrawn[zoneId] or not wornRemote or not brokeRemote then
		return
	end
	for _, message in field:TakeWorn(zoneId) do
		wornRemote:FireAllClients(message)
	end
	if field.Config.Clear then
		field:Flush() -- see-through ice is drawn from the server's blocks
	end
	for _, message in field:TakeBreaks(zoneId) do
		brokeRemote:FireAllClients(message)
	end
end

function ZoneService.Start()
	zonesFolder = getOrCreateFolder(workspace, "Zones")
	templatesFolder = getOrCreateFolder(ServerStorage, "ZoneTemplates")

	for zoneId, zone in ZoneConfig.Zones do
		local fieldConfig = MeltConfig.Fields[zoneId]
		if fieldConfig then
			if not fieldConfig.Borrows then
				MeltField.ApplyLook(fieldConfig.Look)
			end
			local field = MeltField.new(fieldConfig)
			fields[zoneId] = field
			if fieldConfig.Clear then
				ClearIce.new(field, getOrCreateFolder(zonesFolder, zoneName(zoneId)))
			end
			if fieldConfig.Shape == "Castle" then
				shells[zoneId] = CastleShell.new(field, getOrCreateFolder(zonesFolder, zoneName(zoneId))) :: any
			elseif fieldConfig.Shape == "Mountain" then
				shells[zoneId] = MountainShell.new(field, getOrCreateFolder(zonesFolder, zoneName(zoneId))) :: any
			end
			spawnField(zoneId)
			-- Drawn now, a little per frame. All zones' ice in one burst can crash a client whose terrain is still loading.
			-- The glacier is most of it, and out of sight until much later: it waits.
			undrawn[zoneId] = if fieldConfig.Borrows then true else nil
			while not undrawn[zoneId] and not field:Flush(FIRST_DRAW_SLICE) do
				task.wait()
			end
			print(`[ZoneService] Built {zone.Name}: {fieldConfig.Shape}, {field.CellsLeft} cells, {field.HpTotal} HP`)
			continue
		end
		local template = buildTemplate(zone)
		template.Name = zoneName(zoneId)
		template.Parent = templatesFolder
		spawnField(zoneId)
		print(`[ZoneService] Built {zone.Name}: {#template:GetChildren()} blocks`)
	end

	task.spawn(watchLooks)
	local broke = Remotes.Event("IceBroke")
	local worn = Remotes.Event("IceWorn")
	brokeRemote, wornRemote = broke, worn
	task.spawn(function()
		local drawAt = 0
		while true do
			local draw = os.clock() >= drawAt
			if draw then
				drawAt = os.clock() + 1 / MeltConfig.DrawsPerSecond - 0.01
			end
			for zoneId, field in fields do
				if undrawn[zoneId] then
					continue
				end
				for _, message in field:TakeWorn(zoneId) do
					worn:FireAllClients(message)
				end
				if draw then
					field:Flush()
				end
				for _, message in field:TakeBreaks(zoneId) do
					broke:FireAllClients(message)
				end
			end
			task.wait(1 / MeltConfig.SendsPerSecond)
		end
	end)
end

return ZoneService
