--!strict
-- CastleController: the ice palace of Zone 2 and the village before it on this client, and the falling peaks of Zone 5. The server owns the pieces (CastleShell, MountainShell) and says when one
-- breaks (remote ShellBroke); here a copy of it cracks apart, or falls down whole and shatters on the ground. Also the
-- glowing heart in the hall, which stands until the finale, and the lights in the belfries.
-- Low Performance: fewer pieces and shards, no lights, no shadows. In Zone 5 also no reflection of the ice mountain, no frost
-- layer on it and the cliffs around it, and no light from its stream.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MountainConfig = require(ReplicatedStorage.Shared.Config.MountainConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local VillageConfig = require(ReplicatedStorage.Shared.Config.VillageConfig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local CastleController = {}

local CHECK_EVERY = 0.3 -- seconds
local GRAVITY = 60 -- studs per second squared: a bit slow, so big ice feels heavy
local EFFECT_RANGE = 260 -- studs from the camera
local MAX_FALLING = 40 -- parts at once
local MAX_FALLING_LOW = 6
local SHAKE_RANGE = 90
local MAX_BURSTS = 5 -- parts of one piece that burst into shards: a wall of a house has many
local HEAVY = 14 -- studs tall: pieces from this size on break loose and land with a deep crash

type Falling = { Parts: { BasePart }, Speed: number, Axis: Vector3, Spin: number, Height: number, Ground: number, Push: Vector3 }

local player = Players.LocalPlayer
local random = Random.new()
local field = MeltConfig.Fields[CastleConfig.ZoneId]
local corner = field.Corner
local heartSpot = corner + CastleConfig.Place * CastleConfig.Heart

local folder: Folder
local falling: { Falling } = {}
local heart: Model? = nil

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function addLight(part: BasePart, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = CastleConfig.Glow
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
end

-- Shards all over a part's box.
local function shatter(part: BasePart, bursts: number, shards: number)
	for _ = 1, bursts do
		local spot = part.ExtentsCFrame * (Vector3.new(random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4)) * part.ExtentsSize)
		IceBreakController.Shatter(spot, shards)
	end
end

-- The peaks of the mountain send where the ground is and its middle; the palace stands at its field's corner.
local function onBroke(parts: { BasePart }, fell: boolean, groundY: number?, center: Vector3?)
	local range = if center then MountainConfig.EffectRange else EFFECT_RANGE
	local camera = workspace.CurrentCamera.CFrame.Position
	local low = isLow()
	local copies: { BasePart } = {}
	local foot = math.huge
	for _, part in parts do
		-- A part that has not streamed in arrives as nil.
		if typeof(part) == "Instance" and (part.ExtentsCFrame.Position - camera).Magnitude < range then
			table.insert(copies, part)
			foot = math.min(foot, part.ExtentsCFrame.Position.Y - part.ExtentsSize.Y / 2)
		end
	end
	local main = copies[1]
	if not main then
		return
	end
	local place = main.ExtentsCFrame.Position -- not Position: a cut piece keeps that of its whole peak
	local ground = groundY or MeltConfig.GetFloor(field, place)
	MeltEffectsController.Crack(place)
	-- A piece on the ground that was cut through bursts where it stands. Everything higher up comes down.
	if not fell and foot < ground + 12 or #falling >= (if low then MAX_FALLING_LOW else MAX_FALLING) then
		SoundController.Play("Shatter", place)
		for number, part in copies do
			if number > MAX_BURSTS then
				break
			end
			shatter(part, if low then 1 else 3, if low then 1 else 4)
		end
		return
	end
	local group: Falling = { Parts = {}, Speed = 0, Axis = random:NextUnitVector(), Spin = random:NextNumber(0.15, 0.5), Height = main.Size.Y, Ground = ground, Push = Vector3.zero }
	if center then
		local out = (place - center) * Vector3.new(1, 0, 1)
		group.Push = (if out.Magnitude > 4 then out.Unit else group.Axis * Vector3.new(1, 0, 1)) * MountainConfig.Push
		group.Spin *= 0.6
	end
	for _, part in copies do
		local copy = part:Clone()
		copy:ClearAllChildren()
		copy.Transparency = 0 -- whatever arrives first: the server hides the piece at the same moment
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CastShadow = false
		copy.Parent = folder
		table.insert(group.Parts, copy)
	end
	table.insert(falling, group)
	if group.Height >= HEAVY then
		SoundController.Play("Snap", place)
	else
		SoundController.Play("BlockBreak", place)
	end
end

-- A tool opened a hole in a wall, or made it bigger.
local function onOpened(position: Vector3, size: number)
	local eye = workspace.CurrentCamera.CFrame.Position
	if (position - eye).Magnitude > EFFECT_RANGE then
		return
	end
	IceBreakController.Open(position, size, eye, MeltConfig.GetFloor(field, position))
	MeltEffectsController.Crack(position)
	SoundController.Play("BlockBreak", position)
end

local function step(dt: number)
	for index = #falling, 1, -1 do
		local group = falling[index]
		group.Speed += GRAVITY * dt
		local main = group.Parts[1]
		local place = main.ExtentsCFrame.Position
		local turn = CFrame.new(place) * CFrame.fromAxisAngle(group.Axis, group.Spin * dt) * CFrame.new(-place)
		local places = {}
		for _, part in group.Parts do
			table.insert(places, CFrame.new(group.Push.X * dt, -group.Speed * dt, group.Push.Z * dt) * turn * part.CFrame)
		end
		workspace:BulkMoveTo(group.Parts, places, Enum.BulkMoveMode.FireCFrameChanged)
		if place.Y < group.Ground + group.Height * 0.4 + 2 then
			local low = isLow()
			shatter(main, if low then 1 elseif group.Height > 30 then 8 else 4, if low then 2 else 5)
			SoundController.Play("Shatter", place)
			if group.Height >= HEAVY then
				SoundController.Play("Crash", place)
			end
			MeltEffectsController.Burst(Vector3.new(place.X, group.Ground + 2, place.Z))
			if (workspace.CurrentCamera.CFrame.Position - place).Magnitude < SHAKE_RANGE then
				CameraController.Shake(0.35, 0.3)
			end
			for _, part in group.Parts do
				part:Destroy()
			end
			table.remove(falling, index)
		end
	end
end

-- Glowing crystals in the hall, seen through the gate and the door.
local function addHeart()
	local model = Instance.new("Model")
	model.Name = "IceHeart"
	local base = heartSpot
	for index = 1, 4 do
		local crystal, size, turn = IceShardModel.newCluster((index - 1) % IceShardModel.ClusterKinds + 1)
		local tall = if index == 1 then 18 else 8
		local out = if index == 1 then Vector3.zero else CFrame.Angles(0, index * 2.1, 0).LookVector * 7
		crystal.Size = size * tall
		crystal.CFrame = CFrame.new(base + out + Vector3.new(0, tall * 0.42, 0)) * CFrame.Angles(0, index * 1.3, 0) * turn
		crystal.Color = CastleConfig.Glow
		crystal.Parent = model
	end
	local core = Instance.new("Part")
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.one * 3.4
	core.Position = base + Vector3.new(0, 5, 0)
	core.Color = CastleConfig.Glow
	core.Material = Enum.Material.Neon
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.Parent = model
	addLight(core, 34, 0.9)
	model.Parent = folder
	heart = model
end

local function burstHeart()
	local model = heart
	if not model then
		return
	end
	heart = nil
	SoundController.Play("Shatter", heartSpot)
	SoundController.Play("Crash", heartSpot)
	local base = heartSpot
	for height = 2, 11, 3 do
		IceBreakController.Shatter(base + Vector3.new(0, height, 0), if isLow() then 2 else 8)
	end
	if (workspace.CurrentCamera.CFrame.Position - base).Magnitude < 200 then
		CameraController.Shake(1.2, 1)
	end
	model:Destroy()
end

-- The crystals of the village glow and sparkle while you are near.
local function setCrystal(part: BasePart, low: boolean)
	local look = VillageConfig.Crystal
	local wanted = not low and part.Transparency < 1 and (part.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < look.ShowRange
	local light = part:FindFirstChildOfClass("PointLight")
	if wanted == (light ~= nil) then
		return
	elseif light then
		part:ClearAllChildren()
		return
	end
	addLight(part, look.LightRange, look.Brightness)
	local glow = part:FindFirstChildOfClass("PointLight") :: PointLight
	glow.Color = part.Color
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(part.Color:Lerp(Color3.new(1, 1, 1), 0.4))
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Rate = look.Sparkles
	sparkles.Lifetime = NumberRange.new(2, 4)
	sparkles.Speed = NumberRange.new(0.6, 1.6)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Acceleration = Vector3.new(0, 0.5, 0)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.32), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Parent = part
end

-- Lights in the belfries that still stand, and shadows, unless this device needs the speed.
local function setQuality(castle: Instance, low: boolean)
	for _, part in castle:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "Lantern" then
			local light = part:FindFirstChildOfClass("PointLight")
			local wanted = not low and part.Transparency < 1
			if wanted and not light then
				addLight(part, 34, 0.6)
			elseif light and not wanted then
				light:Destroy()
			end
		elseif part.Name == "Crystal" then
			setCrystal(part, low)
		elseif part.Name ~= "Tracery" and part.Name ~= "Frame" and (part.Name == "Spire" or not VillageConfig.Details[part.Name]) then
			part.CastShadow = not low
		end
	end
end

local function watch(zoneFolder: Instance)
	RunService.PreRender:Connect(step)
	zoneFolder:GetAttributeChangedSignal("FinaleAt"):Connect(function()
		if zoneFolder:GetAttribute("FinaleAt") then
			task.delay(2.5, burstHeart)
		end
	end)
	while true do
		task.wait(CHECK_EVERY)
		local near = (workspace.CurrentCamera.CFrame.Position - heartSpot).Magnitude < CastleConfig.ShowRange
		local whole = near and zoneFolder:GetAttribute("FinaleAt") == nil and zoneFolder:GetAttribute("Thawed") ~= true
		if whole and not heart then
			addHeart()
		elseif not near and heart then
			heart:Destroy()
			heart = nil
		end
		local castle = zoneFolder:FindFirstChild("Castle")
		if near and castle then
			setQuality(castle, isLow())
		end
		local village = zoneFolder:FindFirstChild("Village")
		if near and village then
			setQuality(village, isLow())
		end
	end
end

-- The glacier in Low Performance mode. LocalTransparencyModifier and light brightness: the server decides what is still there.
local function setGlacierQuality(low: boolean)
	local zone = workspace:FindFirstChild("Zones") and workspace.Zones:FindFirstChild(`Zone{MountainConfig.ZoneId}`)
	local mountain = zone and zone:FindFirstChild("Mountain")
	for _, part in if mountain then mountain:GetChildren() else {} do
		if part:IsA("BasePart") then
			if part.Name == "Mirror" or part.Name == "Frost" then
				part.LocalTransparencyModifier = if low then 1 else 0
			end
			local light = part:FindFirstChildOfClass("PointLight")
			if light then
				light.Brightness = if low then 0 else light:GetAttribute("Bright") or 0
			end
		end
	end
	local scenery = workspace:FindFirstChild("Scenery")
	for _, name in { "GlacierCanyon", "Glacier" } do
		local cliffs = scenery and scenery:FindFirstChild(name)
		for _, part in if cliffs then cliffs:GetDescendants() else {} do
			if part:IsA("BasePart") and string.find(part.Name, "Frost$") then
				part.LocalTransparencyModifier = if low then 1 else 0
			end
		end
	end
end

local function watchGlacier()
	local shown = false -- how it was last set
	while true do
		task.wait(1)
		local near = workspace.CurrentCamera.CFrame.Position.Z > MountainConfig.Foot.Z - MountainConfig.ShowRange
		-- Set again now and then while low: the cliffs stream in piece by piece.
		if near and (isLow() or shown) then
			shown = isLow()
			setGlacierQuality(shown)
		end
	end
end

function CastleController.Start()
	folder = Instance.new("Folder")
	folder.Name = "CastleEffects"
	folder.Parent = workspace
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShellBroke") :: RemoteEvent
	remote.OnClientEvent:Connect(onBroke)
	local opened = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShellOpened") :: UnreliableRemoteEvent
	opened.OnClientEvent:Connect(onOpened)
	task.spawn(watchGlacier)
	task.spawn(function()
		watch(workspace:WaitForChild("Zones"):WaitForChild(`Zone{CastleConfig.ZoneId}`))
	end)
end

return CastleController
