--!strict
-- CastleController: the ice palace of Zone 2 on this client. The server owns its pieces (CastleShell) and says when one
-- breaks (remote ShellBroke); here a copy of it cracks apart, or falls down whole and shatters on the ground. Also the
-- glowing heart in the hall, which stands until the finale, and the lights in the belfries.
-- Low Performance: fewer pieces and shards, no lights, no shadows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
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
local HEAVY = 14 -- studs tall: pieces from this size on break loose and land with a deep crash

type Falling = { Parts: { BasePart }, Speed: number, Axis: Vector3, Spin: number, Height: number }

local player = Players.LocalPlayer
local random = Random.new()
local field = MeltConfig.Fields[CastleConfig.ZoneId]
local corner = field.Corner
local middle = corner + Vector3.new(field.CellsX, 0, field.CellsZ) * MeltConfig.Cell / 2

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
		local spot = part.CFrame * (Vector3.new(random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4)) * part.Size)
		IceBreakController.Shatter(spot, shards)
	end
end

local function onBroke(parts: { BasePart }, fell: boolean)
	local camera = workspace.CurrentCamera.CFrame.Position
	local low = isLow()
	local copies: { BasePart } = {}
	local foot = math.huge
	for _, part in parts do
		-- A part that has not streamed in arrives as nil.
		if typeof(part) == "Instance" and (part.Position - camera).Magnitude < EFFECT_RANGE then
			table.insert(copies, part)
			foot = math.min(foot, part.Position.Y - part.ExtentsSize.Y / 2)
		end
	end
	local main = copies[1]
	if not main then
		return
	end
	MeltEffectsController.Crack(main.Position)
	-- A piece on the ground that was cut through bursts where it stands. Everything higher up comes down.
	if not fell and foot < corner.Y + 12 or #falling >= (if low then MAX_FALLING_LOW else MAX_FALLING) then
		SoundController.Play("Shatter", main.Position)
		for _, part in copies do
			shatter(part, if low then 1 else 3, if low then 1 else 4)
		end
		return
	end
	local group: Falling = { Parts = {}, Speed = 0, Axis = random:NextUnitVector(), Spin = random:NextNumber(0.15, 0.5), Height = main.Size.Y }
	for _, part in copies do
		local copy = part:Clone()
		copy:ClearAllChildren()
		copy.Transparency = 0
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CastShadow = false
		copy.Parent = folder
		table.insert(group.Parts, copy)
	end
	table.insert(falling, group)
	if group.Height >= HEAVY then
		SoundController.Play("Snap", main.Position)
	else
		SoundController.Play("BlockBreak", main.Position)
	end
end

local function step(dt: number)
	for index = #falling, 1, -1 do
		local group = falling[index]
		group.Speed += GRAVITY * dt
		local main = group.Parts[1]
		local turn = CFrame.new(main.Position) * CFrame.fromAxisAngle(group.Axis, group.Spin * dt) * CFrame.new(-main.Position)
		local places = {}
		for _, part in group.Parts do
			table.insert(places, CFrame.new(0, -group.Speed * dt, 0) * turn * part.CFrame)
		end
		workspace:BulkMoveTo(group.Parts, places, Enum.BulkMoveMode.FireCFrameChanged)
		if main.Position.Y < corner.Y + group.Height * 0.4 + 2 then
			local low = isLow()
			shatter(main, if low then 1 else 4, if low then 2 else 5)
			SoundController.Play("Shatter", main.Position)
			if group.Height >= HEAVY then
				SoundController.Play("Crash", main.Position)
			end
			MeltEffectsController.Burst(Vector3.new(main.Position.X, corner.Y + 2, main.Position.Z))
			if (workspace.CurrentCamera.CFrame.Position - main.Position).Magnitude < SHAKE_RANGE then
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
	local base = corner + CastleConfig.Heart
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
	SoundController.Play("Shatter", corner + CastleConfig.Heart)
	SoundController.Play("Crash", corner + CastleConfig.Heart)
	local base = corner + CastleConfig.Heart
	for height = 2, 11, 3 do
		IceBreakController.Shatter(base + Vector3.new(0, height, 0), if isLow() then 2 else 8)
	end
	if (workspace.CurrentCamera.CFrame.Position - base).Magnitude < 200 then
		CameraController.Shake(1.2, 1)
	end
	model:Destroy()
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
		elseif part.Name ~= "Tracery" and part.Name ~= "Frame" then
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
		local near = (workspace.CurrentCamera.CFrame.Position - middle).Magnitude < CastleConfig.ShowRange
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
	end
end

function CastleController.Start()
	folder = Instance.new("Folder")
	folder.Name = "CastleEffects"
	folder.Parent = workspace
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShellBroke") :: RemoteEvent
	remote.OnClientEvent:Connect(onBroke)
	task.spawn(function()
		watch(workspace:WaitForChild("Zones"):WaitForChild(`Zone{CastleConfig.ZoneId}`))
	end)
end

return CastleController
