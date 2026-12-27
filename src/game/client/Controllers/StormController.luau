--!strict
-- StormController: far-off weather over the ice lake (Zone 3). Now and then the clouds glow from inside, sometimes a thin bolt
-- stands behind the ice walls for a moment, and the thunder rolls in seconds later. It never strikes near you and never
-- flashes hard or fast: every glow swells and fades, and with Reduced Motion the screen and the bolts stay still.
-- Low Performance: only the glow. Effects only, on this client. Numbers: EffectsConfig.Storm.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)
local ZoneLookConfig = require(ReplicatedStorage.Shared.Config.ZoneLookConfig)
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local StormController = {}

local config = EffectsConfig.Storm
local player = Players.LocalPlayer
local rng = Random.new()

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

-- The brightness of one stroke over its life, 0 to 1: a soft swell, one weaker echo, and a long fade.
local function glowAt(t: number): number
	local first = math.clamp(t / 0.14, 0, 1) * math.exp(-math.max(t - 0.14, 0) * 3.4)
	local second = math.clamp((t - 0.52) / 0.16, 0, 1) * math.exp(-math.max(t - 0.68, 0) * 2.2) * 0.6
	return math.max(first, second)
end

local function newAnchor(position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "Storm"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = position
	return part
end

local function newGlow(part: Part): ImageLabel
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(config.GlowSize.X, config.GlowSize.Y) -- studs
	board.LightInfluence = 0
	board.Brightness = config.GlowBrightness
	board.Adornee = part
	board.ResetOnSpawn = false
	local picture = Instance.new("ImageLabel")
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.Image = config.GlowPicture
	picture.ImageColor3 = config.GlowColor
	picture.ImageTransparency = 1
	picture.Rotation = rng:NextNumber(-20, 20)
	picture.Parent = board
	board.Parent = part
	return picture
end

-- A crooked line from the clouds down behind the walls, with one short branch.
local function newBolt(part: Part, right: Vector3): { Beam }
	local beams: { Beam } = {}
	local function line(from: Vector3, down: number, lean: number, steps: number, width: number)
		local last: Attachment? = nil
		local at = from
		for step = 0, steps do
			local point = Instance.new("Attachment")
			point.Position = at
			point.Parent = part
			if last then
				local beam = Instance.new("Beam")
				beam.Attachment0 = last
				beam.Attachment1 = point
				beam.FaceCamera = true
				beam.Segments = 1
				beam.Width0 = width * (1 - (step - 1) / steps * 0.7)
				beam.Width1 = width * (1 - step / steps * 0.7)
				beam.Color = ColorSequence.new(config.BoltColor)
				beam.LightEmission = 1
				beam.LightInfluence = 0
				beam.Transparency = NumberSequence.new(1)
				beam.Parent = part
				table.insert(beams, beam)
			end
			last = point
			at += Vector3.new(0, -down / steps, 0) + right * (lean + rng:NextNumber(-1, 1) * down / steps * 0.55)
			if step == 2 and width == config.BoltWidth then
				line(at, down * 0.35, rng:NextNumber(14, 24) * (if rng:NextNumber() < 0.5 then -1 else 1), 4, width * 0.5)
			end
		end
	end
	line(Vector3.zero, config.BoltLength, rng:NextNumber(-8, 8), 9, config.BoltWidth)
	return beams
end

local function strike(flash: ColorCorrectionEffect)
	local calm = GuiService.ReducedMotionEnabled
	local camera = workspace.CurrentCamera.CFrame
	-- Mostly where you look, over the walls.
	local turn = math.atan2(camera.LookVector.X, camera.LookVector.Z) + math.rad(rng:NextNumber(-config.Spread, config.Spread))
	local rise = math.rad(rng:NextNumber(config.RiseMin, config.RiseMax))
	local way = Vector3.new(math.sin(turn) * math.cos(rise), math.sin(rise), math.cos(turn) * math.cos(rise))
	local part = newAnchor(camera.Position + way * config.Distance)
	local picture = newGlow(part)
	local bolt: { Beam } = {}
	if not calm and not lowPerformance() and rng:NextNumber() < config.BoltChance then
		bolt = newBolt(part, Vector3.new(math.cos(turn), 0, -math.sin(turn)))
	end
	part.Parent = workspace

	local power = rng:NextNumber(0.6, 1)
	local began = os.clock()
	local slow = if calm then 2.5 else 1
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function()
		local t = (os.clock() - began) / slow
		local glow = glowAt(t) * power
		picture.ImageTransparency = 1 - glow * config.GlowAlpha
		for _, beam in bolt do
			beam.Transparency = NumberSequence.new(1 - math.clamp(glow * 1.25 - 0.2, 0, 1) * config.BoltAlpha)
		end
		flash.Brightness = if calm then 0 else glow * config.ScreenLift
		if t > 2.8 then
			connection:Disconnect()
			flash.Brightness = 0
			part:Destroy()
		end
	end)
	task.delay(rng:NextNumber(config.ThunderMin, config.ThunderMax), function()
		SoundController.Play("Thunder", nil, power * (if #bolt > 0 then 1 else 0.7))
	end)
end

-- In an event with its own sky (a blizzard's white-out, the aurora) there is nothing to see.
local function skyIsTaken(): boolean
	local state = ReplicatedStorage:FindFirstChild("EventState")
	local eventId = state and state:GetAttribute("EventId")
	return state ~= nil and state:GetAttribute("Active") == true and state:GetAttribute("ZoneId") == config.Zone and type(eventId) == "string" and ZoneLookConfig.EventLooks[eventId] ~= nil
end

function StormController.Start()
	local flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "StormFlash"
	flash.TintColor = Color3.new(1, 1, 1)
	flash.Parent = Lighting
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(config.WaitMin, config.WaitMax))
			if player:GetAttribute("LookZone") == config.Zone and EffectsConfig.IsOverLake(workspace.CurrentCamera.CFrame.Position) and not skyIsTaken() then
				strike(flash)
			end
		end
	end)
end

return StormController
