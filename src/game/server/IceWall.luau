--!strict
-- IceWall: a wall of terrain ice across the way to a zone, with an invisible barrier as wide as the map so nobody walks
-- around it through the trees. ZoneAccessService decides when it opens. The ice uses the same look as MeltField.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local ZoneService = require(script.Parent.Services.ZoneService)

local IceWall = {}

local CELL = MeltConfig.Cell
local LOOK = MeltConfig.Fields[1].Look
local DRAWS_PER_SECOND = 20
local barriers: { [number]: Part } = {}
local grounds: { [number]: any } = {} -- the map's own terrain where a wall stands: it stays when the wall goes
local versions: { [number]: number } = {} -- a new open or close stops an older melt

-- Draws the wall; `melted` 0 is whole, 1 gone. It goes from the middle outwards.
local function draw(zoneId: number, melted: number)
	local wall = FinaleConfig.Walls[zoneId]
	local countX, countY, countZ = wall.Size.X // CELL, wall.Size.Y // CELL, wall.Size.Z // CELL
	local region = Region3.new(wall.Corner, wall.Corner + wall.Size)
	local ground = grounds[zoneId]
	if not ground then
		ground = workspace.Terrain:ReadVoxelChannels(region, CELL, { "SolidMaterialIndex", "SolidOccupancy" })
		grounds[zoneId] = ground
	end
	local materials, fills = {}, {}
	for x = 1, countX do
		local side = math.abs((x - 0.5) / countX * 2 - 1)
		local left = 1 - math.clamp(melted * 2 - side, 0, 1)
		materials[x], fills[x] = {}, {}
		for y = 1, countY do
			materials[x][y], fills[x][y] = {}, {}
			for z = 1, countZ do
				local whole = wall.Height + math.noise(x / 2.7, z / 2.1, zoneId + 0.4) * 9 + side ^ 3 * (wall.Rise or 0)
				local height = whole * left
				local fill = math.clamp(height / CELL - (y - 1), 0, 1)
				if fill < 0.1 then
					fill = 0
				end
				local own = ground.SolidOccupancy[x][y][z]
				if own > 0 and own >= fill then
					fills[x][y][z] = own
					materials[x][y][z] = ground.SolidMaterialIndex[x][y][z]
					continue
				end
				fills[x][y][z] = fill
				-- Deep blue at the foot, paler higher up in uneven layers, and frost along the crest.
				local up = (y - 0.5) * CELL / whole
				local band = if not wall.Tunnel and height / CELL - y < 0.6
					then #LOOK.Bands
					elseif wall.Pale
					then 7 + math.floor(up * 0.8 + math.noise(x / 3.3, y / 2.3, z / 3.3 + zoneId) + 0.5)
					else 1 + math.floor(up * (#LOOK.Bands - 2) + math.noise(x / 3.3, y / 2.3, z / 3.3 + zoneId) * 2.4 + 0.5)
				materials[x][y][z] = if fill > 0 then MeltConfig.GetSlot(LOOK, math.clamp(band, 1, #LOOK.Bands), math.floor((1 - left) * (MeltConfig.CrackSteps - 0.01))) else 0
			end
		end
	end
	workspace.Terrain:WriteVoxelChannels(region, CELL, { SolidMaterialIndex = materials, SolidOccupancy = fills } :: any)
end

function IceWall.IsClosed(zoneId: number): boolean
	return barriers[zoneId] ~= nil
end

function IceWall.Close(zoneId: number)
	local wall = FinaleConfig.Walls[zoneId]
	if barriers[zoneId] then
		return
	end
	versions[zoneId] = (versions[zoneId] or 0) + 1
	if not wall.Sealed then
		draw(zoneId, 0)
	end

	local barrier = Instance.new("Part")
	barrier.Name = "IceWall"
	barrier.Anchored = true
	barrier.Transparency = 1
	barrier.CanQuery = false
	barrier.CanTouch = false
	barrier.Size = if wall.Tunnel then Vector3.new(wall.Size.X, wall.Size.Y, 4) else Vector3.new(700, 80, 4)
	barrier.Position = wall.Corner + Vector3.new(wall.Size.X / 2, barrier.Size.Y / 2, wall.Size.Z / 2)

	barrier.Parent = ZoneService.GetZoneFolder(zoneId) or workspace
	barriers[zoneId] = barrier
	if wall.Sealed or wall.NoSign then
		return -- the cliffs are the wall, or the castle hides it: no sign
	end

	local anchor = Instance.new("Attachment")
	anchor.Name = "SignPoint"
	anchor.Position = if wall.Tunnel then Vector3.new(-3, 3, -14) else Vector3.new(0, -18, -wall.Size.Z / 2 - 7)
	anchor.Parent = barrier
	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Adornee = anchor
	sign.Size = UDim2.fromScale(20, 4.4)
	sign.MaxDistance = 170
	sign.Parent = barrier
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(28, 34, 64)
	label.BackgroundTransparency = 0.15
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Text = `{ZoneConfig.Get(zoneId).Name}\nThaw {ZoneConfig.Get(zoneId - 1).Name} to open the way`
	label.Parent = sign
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.05, 0)
	padding.PaddingRight = UDim.new(0.05, 0)
	padding.PaddingTop = UDim.new(0.08, 0)
	padding.PaddingBottom = UDim.new(0.08, 0)
	padding.Parent = label
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = label
end

-- Melts the wall away (at once if `instant`), then lets everyone through.
function IceWall.Open(zoneId: number, instant: boolean)
	local barrier = barriers[zoneId]
	if not barrier or FinaleConfig.Walls[zoneId].Sealed then
		return
	end
	barriers[zoneId] = nil
	versions[zoneId] = (versions[zoneId] or 0) + 1
	local version = versions[zoneId]
	if instant then
		draw(zoneId, 1)
		barrier:Destroy()
		return
	end
	local folder = ZoneService.GetZoneFolder(zoneId)
	if folder then
		folder:SetAttribute("WayOpenAt", workspace:GetServerTimeNow()) -- clients add steam
	end
	local sign = barrier:FindFirstChild("Sign")
	if sign then
		sign:Destroy()
	end
	task.spawn(function()
		local seconds = FinaleConfig.Walls[zoneId].OpenSeconds
		local steps = math.ceil(seconds * DRAWS_PER_SECOND)
		for step = 1, steps do
			if versions[zoneId] ~= version then
				break -- closed again
			end
			draw(zoneId, step / steps)
			task.wait(seconds / steps)
		end
		barrier:Destroy()
	end)
end

return IceWall
