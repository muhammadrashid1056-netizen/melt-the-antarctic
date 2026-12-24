--!strict
-- GeyserController: everything you see and hear of the geyser in the cavern. Effects only, on this client.
--   Quake   the ground shakes and the big crystal cracks before it bursts (zone folder attribute GeyserAt)
--   Column  a jet of water that erupts every few seconds, on the game's clock so all screens match (GeyserOpen)
--   Ride    your own launch: spray, a wider view that turns towards the glacier, and a puff of snow when you land.
--           Read from the attribute GeyserPhase on your character (GeyserSimulation).
-- In Low Performance mode there are fewer jets and no spray. With "reduce motion" on the device the view does not turn or widen.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GeyserConfig = require(ReplicatedStorage.Shared.Config.GeyserConfig)
local GeyserSimulation = require(ReplicatedStorage.Shared.Simulation.GeyserSimulation)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local GeyserController = {}

local player = Players.LocalPlayer
local random = Random.new()
local PHASES = GeyserSimulation.Phases

local WATER = "rbxassetid://132045352894426" -- the pictures of the cavern's waterfall (docs/CREDITS.md)
local STREAKS = "rbxassetid://114454244189198"
local MIST = "rbxasset://textures/particles/smoke_main.dds"

type Jet = { Beam: Beam, Width: number }
type Column = { Base: Attachment, Top: Attachment, Jets: { Jet }, Spray: ParticleEmitter, Cloud: ParticleEmitter, Foam: ParticleEmitter, Light: PointLight }

local column: Column? = nil
local connection: RBXScriptConnection? = nil

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function near(range: number): boolean
	return (workspace.CurrentCamera.CFrame.Position - GeyserConfig.Vent).Magnitude < range
end

-- Column ------------------------------------------------------------------------

local function emitter(parent: Attachment, set: { [string]: any }): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Texture = MIST
	made.LightEmission = 0.1
	made.LightInfluence = 0.7
	made.Rotation = NumberRange.new(0, 360)
	made.RotSpeed = NumberRange.new(-30, 30)
	made.Rate = 0
	for key, value in set do
		(made :: any)[key] = value
	end
	made.Parent = parent
	return made
end

local function build(): Column
	local base = Instance.new("Attachment")
	base.Name = "GeyserBase"
	base.WorldPosition = GeyserConfig.Vent - Vector3.new(0, 1.5, 0)
	base.Parent = workspace.Terrain
	local top = Instance.new("Attachment")
	top.Name = "GeyserTop"
	top.WorldPosition = GeyserConfig.Vent + Vector3.new(0, 1, 0)
	top.Parent = workspace.Terrain

	local jets: { Jet } = {}
	local function jet(texture: string, width: number, color: Color3, clear: number, length: number, speed: number, order: number)
		local beam = Instance.new("Beam")
		beam.Attachment0 = base
		beam.Attachment1 = top
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Texture = texture
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = length
		beam.TextureSpeed = speed
		beam.Color = ColorSequence.new(color)
		beam.LightEmission = 0.3
		beam.LightInfluence = 0.25
		beam.ZOffset = order
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, clear), NumberSequenceKeypoint.new(0.75, clear + 0.1), NumberSequenceKeypoint.new(1, 1) })
		beam.Parent = base
		table.insert(jets, { Beam = beam, Width = width })
	end
	jet(WATER, 0.62, Color3.fromRGB(196, 240, 255), 0.12, 24, 3.6, 0)
	jet(STREAKS, 1, Color3.fromRGB(150, 226, 250), 0.35, 40, 2.8, -0.4)
	if not isLow() then
		jet(STREAKS, 0.42, Color3.new(1, 1, 1), 0.2, 30, 4.6, 0.5)
	end

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 224, 255)
	light.Range = 46
	light.Brightness = 0.7
	light.Shadows = false
	light.Parent = top

	return {
		Base = base,
		Top = top,
		Jets = jets,
		Light = light,
		Spray = emitter(top, {
			-- Dim on purpose: many white puffs in one place glow like a lamp.
			LightEmission = 0,
			Color = ColorSequence.new(Color3.fromRGB(150, 196, 232)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 12) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.8), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(1.2, 2),
			Speed = NumberRange.new(16, 34),
			SpreadAngle = Vector2.new(60, 60),
			Acceleration = Vector3.new(0, -46, 0),
		}),
		Cloud = emitter(base, {
			Color = ColorSequence.new(Color3.fromRGB(206, 238, 255)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 12) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.72), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(1.6, 2.6),
			Speed = NumberRange.new(6, 14),
			SpreadAngle = Vector2.new(80, 80),
			Drag = 1.5,
		}),
		Foam = emitter(base, {
			Color = ColorSequence.new(Color3.fromRGB(236, 251, 255)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 2.6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(9, 17),
			SpreadAngle = Vector2.new(28, 28),
			Acceleration = Vector3.new(0, -40, 0),
		}),
	}
end

local function close()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if column then
		column.Base:Destroy()
		column.Top:Destroy()
		column = nil
	end
end

local function open()
	close()
	local made = build()
	column = made
	local wasUp = true -- no sound for an eruption that is already going
	connection = RunService.PreRender:Connect(function()
		local now = time()
		local share = GeyserConfig.GetHeight(now)
		local height = GeyserConfig.IdleHeight + (GeyserConfig.ColumnHeight - GeyserConfig.IdleHeight) * share
		local bubble = 1 + math.sin(now * 9) * 0.06
		made.Top.WorldPosition = GeyserConfig.Vent + Vector3.new(math.sin(now * 3.1) * share, height * (if share > 0 then 1 else bubble), math.cos(now * 2.3) * share)
		local wide = GeyserConfig.ColumnWidth * (0.55 + 0.45 * share) * bubble
		for _, jet in made.Jets do
			jet.Beam.Width0 = jet.Width * wide
			jet.Beam.Width1 = jet.Width * wide * (1.1 + share * 0.5)
		end
		local low = isLow()
		made.Spray.Rate = if low or share < 0.1 then 0 else 26
		made.Cloud.Rate = if low then 0 else 5 + share * 22
		made.Foam.Rate = if low then 4 else 12 + share * 30
		made.Light.Brightness = 0.7 + share * 0.5
		-- The water gathers just before it erupts.
		local up = now % GeyserConfig.Every < GeyserConfig.Erupts
		if up and not wasUp then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			SoundController.Play("Geyser", GeyserConfig.Vent + Vector3.new(0, 4, 0))
			if root and near(60) then
				CameraController.Shake(0.25, 0.6)
			end
		end
		wasUp = up
	end)
end

-- Quake -------------------------------------------------------------------------

local function quake(folder: Instance, at: number)
	task.wait(math.max(at - GeyserConfig.QuakeSeconds - workspace:GetServerTimeNow(), 0))
	while folder:GetAttribute("GeyserAt") == at and workspace:GetServerTimeNow() < at do
		if near(260) then
			local way = 1 - (at - workspace:GetServerTimeNow()) / GeyserConfig.QuakeSeconds
			local spot = GeyserConfig.Vent + Vector3.new(random:NextNumber(-5, 5), 3 + random:NextNumber(0, 24) * way, random:NextNumber(-5, 5))
			CameraController.Shake(0.25 + way * 0.7, 0.6)
			SoundController.Play("Snap", spot)
			SoundController.Play("Rumble")
			IceBreakController.Shatter(spot, if isLow() then 1 else 3)
			MeltEffectsController.Crack(spot)
		end
		task.wait(0.28)
	end
	if folder:GetAttribute("GeyserAt") ~= at or not near(260) then
		return
	end
	CameraController.Shake(1.5, 1.4)
	SoundController.Play("Crash", GeyserConfig.Vent)
	SoundController.Play("Shatter", GeyserConfig.Vent)
	for height = 3, 27, 4 do
		IceBreakController.Shatter(GeyserConfig.Vent + Vector3.new(0, height, 0), if isLow() then 2 else 6)
		MeltEffectsController.Burst(GeyserConfig.Vent + Vector3.new(0, height, 0))
	end
end

-- Ride --------------------------------------------------------------------------

local function onPhase(phase: number, before: number, root: BasePart)
	local calm = GuiService.ReducedMotionEnabled
	if phase == PHASES.Rise then
		SoundController.Play("Wave")
		CameraController.Shake(0.7, 1.6)
		if not calm then
			CameraController.Widen(GeyserConfig.RideFieldOfView)
			CameraController.TurnTo(Vector3.zAxis, math.rad(GeyserConfig.ViewPitch), GeyserConfig.ViewTurnSeconds)
		end
	elseif phase == PHASES.Hang then
		MeltEffectsController.Splash(root.Position)
	elseif phase == PHASES.Glide then
		CameraController.Widen(0)
	elseif phase == PHASES.None and before ~= PHASES.None then
		CameraController.Widen(0)
		if before == PHASES.Glide then
			MeltEffectsController.Melt(root.Position - Vector3.new(0, 2.6, 0), false, 0.6)
		else
			MeltEffectsController.Splash(root.Position - Vector3.new(0, 2, 0))
		end
	end
end

local function watchRide()
	local last = PHASES.None
	RunService.PostSimulation:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local value = root:GetAttribute("GeyserPhase")
		local phase = if type(value) == "number" then value else PHASES.None
		if phase ~= last then
			local before = last
			last = phase
			onPhase(phase, before, root)
		end
	end)
end

function GeyserController.Start()
	watchRide()
	task.spawn(function()
		local folder = workspace:WaitForChild("Zones"):WaitForChild(`Zone{GeyserConfig.Zone}`)
		local function refresh()
			if folder:GetAttribute("GeyserOpen") == true then
				open()
			else
				close()
			end
		end
		local function checkQuake()
			local at = folder:GetAttribute("GeyserAt")
			if type(at) == "number" and workspace:GetServerTimeNow() < at then
				task.spawn(quake, folder, at)
			end
		end
		folder:GetAttributeChangedSignal("GeyserOpen"):Connect(refresh)
		folder:GetAttributeChangedSignal("GeyserAt"):Connect(checkQuake)
		player:GetAttributeChangedSignal("LowPerformance"):Connect(refresh)
		refresh()
		checkQuake()
	end)
end

return GeyserController
