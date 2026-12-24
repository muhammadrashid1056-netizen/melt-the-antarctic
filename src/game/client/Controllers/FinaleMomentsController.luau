--!strict
-- FinaleMomentsController: the big moments of an ice structure (FinaleConfig), on this client. Effects only:
--   Moments  at a few percentages the structure rumbles: the view shakes and crystals rain from its crest
--   Surge    at the end of the finale the melted ice rolls over the beach into the sea as a wave (from FinaleAt, so all
--            screens match). It pushes nobody.
--   Card     the result: time taken, your share of the broken ice, party size (remote ZoneResult)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local NotificationController = require(script.Parent.NotificationController)
local SoundController = require(script.Parent.SoundController)

local FinaleMomentsController = {}

local player = Players.LocalPlayer
local random = Random.new()

local HEAR_RANGE = 220 -- studs from the structure's middle: further away nothing shakes
local SWELLS = 16 -- blobs of water across the surge, and of foam on its crest
local FOAM = 34
local FOAM_EVERY = 0.07 -- seconds
local BLUE = Color3.fromRGB(150, 214, 255)

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.IgnoreWater = true

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function isNear(zoneId: number): boolean
	local origin = ZoneConfig.Get(zoneId).Origin
	return (workspace.CurrentCamera.CFrame.Position - origin).Magnitude < HEAR_RANGE
end

-- Rumbles ---------------------------------------------------------------------

local function rumble(zoneId: number, moment: FinaleConfig.Moment)
	if not isNear(zoneId) then
		return
	end
	NotificationController.Show(moment.Text, 3.5, Color3.fromRGB(40, 110, 180))
	CameraController.Shake(0.5 + moment.Percent / 100, 1.4)
	SoundController.Play("Rumble")
	local field = MeltConfig.Fields[zoneId]
	local wide = field.CellsX * MeltConfig.Cell
	local top = field.Corner.Y + field.CellsY * MeltConfig.Cell
	for _ = 1, if isLow() then 3 else FinaleConfig.MomentShards do
		-- From wherever the ice is highest at this spot, on the side that faces the beach.
		local x = field.Corner.X + random:NextNumber(0.08, 0.92) * wide
		local z = field.Corner.Z + random:NextNumber(0.1, 0.6) * field.CellsZ * MeltConfig.Cell
		-- In a cave, start under the roof.
		local from = if field.Basin and field.Basin.Cave then field.Corner.Y + (top - field.Corner.Y) * random:NextNumber(0.3, 0.75) else top + 10
		local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, field.Corner.Y - top - 6, 0), terrainOnly)
		if hit and hit.Position.Y > field.Corner.Y + 6 then
			IceBreakController.Shatter(hit.Position + Vector3.new(0, 1, 0), 3)
			MeltEffectsController.Crack(hit.Position)
		end
		task.wait(0.09)
	end
end

local function watchMoments(zoneId: number, folder: Instance, moments: { FinaleConfig.Moment })
	local function read(): number
		local percent = folder:GetAttribute("MeltPercent")
		return if type(percent) == "number" then percent else 0
	end
	local last = read() -- someone who joins later doesn't get the earlier ones
	folder:GetAttributeChangedSignal("MeltPercent"):Connect(function()
		local now = read()
		for index = #moments, 1, -1 do
			local moment = moments[index]
			if last < moment.Percent and now >= moment.Percent then
				if folder:GetAttribute("FinaleAt") == nil then
					task.spawn(rumble, zoneId, moment)
				end
				break -- one at a time, also after a huge collapse
			end
		end
		last = now
	end)
end

-- Surge -----------------------------------------------------------------------

-- A blob of water: a stretched ball, set by its size and place each frame.
type Blob = { Part: Part, Mesh: SpecialMesh, X: number, Seed: number }

local function blob(folder: Instance, x: number, color: Color3, transparency: number): Blob
	local part = Instance.new("Part")
	part.Name = "Water"
	part.Size = Vector3.one
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0.06
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = folder
	return { Part = part, Mesh = mesh, X = x, Seed = random:NextNumber(0, 100) }
end

local function runSurge(spec: FinaleConfig.Surge, startsAt: number)
	local folder = Instance.new("Folder")
	folder.Name = "Surge"
	folder.Parent = workspace
	local low = isLow()
	local wide = spec.ToX - spec.FromX
	local middle = (spec.FromX + spec.ToX) / 2
	local swellCount = if low then 10 else SWELLS
	local foamCount = if low then 14 else FOAM
	local swells: { Blob } = {}
	for index = 1, swellCount do
		table.insert(swells, blob(folder, spec.FromX + (index - 0.5) / swellCount * wide, if index % 2 == 0 then Color3.fromRGB(72, 178, 226) else Color3.fromRGB(94, 194, 234), 0.12))
	end
	local foams: { Blob } = {}
	for index = 1, foamCount do
		table.insert(foams, blob(folder, spec.FromX + (index - 0.5) / foamCount * wide, Color3.fromRGB(243, 251, 255), 0.05))
	end
	local sheet = blob(folder, middle, Color3.fromRGB(112, 200, 234), 0.4)
	sheet.Mesh.MeshType = Enum.MeshType.Brick
	local lastFoam = 0
	local shaken = false
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function()
		local elapsed = workspace:GetServerTimeNow() - startsAt
		local way = math.max(elapsed / spec.Seconds, 0)
		if way > 1.5 then
			connection:Disconnect()
			folder:Destroy()
			return
		end
		local run = math.min(way, 1)
		local front = spec.FromZ + (spec.ToZ - spec.FromZ) * run ^ 1.2
		-- Rises out of the melting ice, is highest over the beach, and sinks into the sea.
		local height = spec.Height * math.min(run * 5, 1) * (1 - math.max(run - 0.68, 0) / 0.32)
		-- How far a place is behind the front (the middle runs ahead), and how high the water stands there.
		local function shapeAt(x: number): (number, number)
			local side = math.abs(x - middle) / (wide / 2)
			local z = front + side ^ 2 * 12 + math.noise(x / 17, startsAt % 50) * 9
			return z, math.max(height * (0.8 + math.noise(x / 13, elapsed * 0.7) * 0.75) * (1 - side ^ 4 * 0.5), 0.01)
		end
		for _, swell in swells do
			local z, tall = shapeAt(swell.X)
			swell.Mesh.Scale = Vector3.new(wide / swellCount * 2.3, tall * 2, tall * 3.4 + 4)
			swell.Part.CFrame = CFrame.new(swell.X, 0, z + tall * 1.2) * CFrame.Angles(0, math.sin(swell.Seed) * 0.35, 0)
		end
		for _, foam in foams do
			local z, tall = shapeAt(foam.X)
			local size = tall * (0.68 + math.sin(foam.Seed) * 0.2)
			local bob = math.sin(elapsed * 7 + foam.Seed) * 0.12
			foam.Mesh.Scale = Vector3.new(wide / foamCount * 1.45, size, size * 1.2)
			foam.Part.CFrame = CFrame.new(foam.X, tall * (0.72 + bob + math.cos(foam.Seed * 3) * 0.2), z - tall * (0.2 + bob)) * CFrame.Angles(0, math.sin(foam.Seed * 2) * 0.6, 0)
		end
		-- The shallow water behind it, which drains away.
		local back = spec.FromZ + 20
		local reach = math.min(math.max(front + 10, -22), back - 0.1)
		sheet.Mesh.Scale = Vector3.new(wide + 8, 0.3, back - reach)
		sheet.Part.CFrame = CFrame.new(middle, 0.75 - math.max(way - 0.7, 0) * 1.5, (back + reach) / 2)
		sheet.Part.Transparency = math.min(0.4 + math.max(way - 0.7, 0) * 0.75, 1)

		local eye = workspace.CurrentCamera.CFrame.Position
		if not shaken and math.abs(eye.Z - front) < 14 and eye.X > spec.FromX - 10 and eye.X < spec.ToX + 10 then
			shaken = true
			CameraController.Shake(1.4, 1.2)
			SoundController.Play("Wave")
		end
		if run > 0 and run < 1 and elapsed - lastFoam > FOAM_EVERY then
			lastFoam = elapsed
			for _ = 1, if low then 1 else 4 do
				local x = random:NextNumber(spec.FromX, spec.ToX)
				local z, tall = shapeAt(x)
				MeltEffectsController.Splash(Vector3.new(x, tall, z - 1))
			end
			local x = random:NextNumber(spec.FromX, spec.ToX)
			local z, tall = shapeAt(x)
			MeltEffectsController.Burst(Vector3.new(x, tall * 0.8, z - 2))
		end
	end)
end

local function watchSurge(folder: Instance, spec: FinaleConfig.Surge)
	local function check()
		local finaleAt = folder:GetAttribute("FinaleAt")
		if type(finaleAt) == "number" and workspace:GetServerTimeNow() < finaleAt + spec.Starts then
			runSurge(spec, finaleAt + spec.Starts)
		end
	end
	folder:GetAttributeChangedSignal("FinaleAt"):Connect(check)
	check()
end

-- Card ------------------------------------------------------------------------

local function text(parent: Instance, value: string, size: number, color: Color3, position: UDim2, extent: UDim2)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = UiStyleConfig.Font
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeColor3 = UiStyleConfig.Outline
	label.TextStrokeTransparency = 0.3
	label.Position = position
	label.Size = extent
	label.Parent = parent
end

local function showCard(zoneId: number, seconds: number, share: number, helpers: number)
	local gui = player:WaitForChild("PlayerGui")
	local old = gui:FindFirstChild("ZoneResult")
	if old then
		old:Destroy()
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ZoneResult"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 9
	screen.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.52)
	card.Size = UDim2.fromOffset(330, 124)
	card.BackgroundColor3 = UiStyleConfig.Navy
	card.BackgroundTransparency = 0.12
	card.Active = false
	card.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UiStyleConfig.PanelCorner)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiStyleConfig.GoldTop
	stroke.Thickness = UiStyleConfig.PanelStroke
	stroke.Parent = card

	text(card, `{ZoneConfig.Get(zoneId).Name} thawed!`, 26, UiStyleConfig.GoldTop, UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 30))
	local whole = math.floor(seconds + 0.5)
	local stats = {
		{ "Time", string.format("%d:%02d", whole // 60, whole % 60) },
		{ "Ice you broke", `{math.floor(share * 100 + 0.5)}%` },
	}
	if helpers > 1 then
		table.insert(stats, { "Party", `{helpers} players` })
	end
	for index, stat in stats do
		local width = 1 / #stats
		text(card, stat[2], 28, Color3.new(1, 1, 1), UDim2.new((index - 1) * width, 0, 0, 48), UDim2.new(width, 0, 0, 32))
		text(card, stat[1], 15, BLUE, UDim2.new((index - 1) * width, 0, 0, 84), UDim2.new(width, 0, 0, 20))
	end

	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = card
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(FinaleConfig.CardSeconds, function()
		local close = TweenService:Create(scale, TweenInfo.new(0.2), { Scale = 0 })
		close.Completed:Connect(function()
			screen:Destroy()
		end)
		close:Play()
	end)
end

function FinaleMomentsController.Start()
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local zones = workspace:WaitForChild("Zones")
	for zoneId, moments in FinaleConfig.Moments do
		task.spawn(function()
			watchMoments(zoneId, zones:WaitForChild(`Zone{zoneId}`), moments)
		end)
	end
	for zoneId, spec in FinaleConfig.Surges do
		task.spawn(function()
			watchSurge(zones:WaitForChild(`Zone{zoneId}`), spec)
		end)
	end
	local result = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ZoneResult") :: RemoteEvent
	result.OnClientEvent:Connect(function(zoneId: number, seconds: number, share: number, helpers: number)
		task.wait(5) -- after the surge has passed, and the first banner
		showCard(zoneId, seconds, share, helpers)
	end)
end

return FinaleMomentsController
