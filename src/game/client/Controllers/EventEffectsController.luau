--!strict
-- EventEffectsController: the sky effects of events, client only.
--   SetActive(eventId?)   called by AtmosphereController when an event with a look starts or ends in this zone.
-- Blizzard: wind-blown snow around the camera and low gusts of white along the ground.
-- Aurora Night: slow green, teal and violet ribbons of light across the northern sky, as soft glowing beams.
-- Placeholder-quality but built to be cheap: a handful of emitters and beams, fewer in Low Performance mode.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local EventEffectsController = {}

local player = Players.LocalPlayer

local active: string? = nil
local folder: Folder
local connection: RBXScriptConnection? = nil

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function clear()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, child in folder:GetChildren() do
		child:Destroy()
	end
end

local function anchoredPart(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.Parent = folder
	return part
end

-- Blizzard -------------------------------------------------------------------

local function startBlizzard()
	local low = lowPerformance()
	local camera = workspace.CurrentCamera

	-- Snow: a sheet above the camera, blown sideways.
	local sheet = anchoredPart("SnowSheet", Vector3.new(90, 1, 90))
	local snow = Instance.new("ParticleEmitter")
	snow.Name = "Snow"
	snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	snow.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	snow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.1), NumberSequenceKeypoint.new(0.85, 0.2), NumberSequenceKeypoint.new(1, 1) })
	snow.Size = NumberSequence.new(0.35, 0.5)
	snow.Lifetime = NumberRange.new(2.2, 3.2)
	snow.Rate = if low then 140 else 360
	snow.Speed = NumberRange.new(14, 22)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.SpreadAngle = Vector2.new(12, 12)
	snow.Acceleration = Vector3.new(-26, -4, 10)
	snow.LightEmission = 0.4
	snow.LightInfluence = 0.6
	snow.Rotation = NumberRange.new(0, 360)
	snow.RotSpeed = NumberRange.new(-90, 90)
	snow.Parent = sheet

	-- Gusts: big soft streaks of white along the ground, racing past.
	local ground = anchoredPart("Gusts", Vector3.new(110, 1, 110))
	local gust = Instance.new("ParticleEmitter")
	gust.Name = "Gust"
	gust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	gust.Color = ColorSequence.new(Color3.fromRGB(235, 240, 248))
	gust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.82), NumberSequenceKeypoint.new(0.8, 0.86), NumberSequenceKeypoint.new(1, 1) })
	gust.Size = NumberSequence.new(14, 22)
	gust.Lifetime = NumberRange.new(2.5, 3.5)
	gust.Rate = if low then 4 else 12
	gust.Speed = NumberRange.new(30, 42)
	gust.EmissionDirection = Enum.NormalId.Top
	gust.SpreadAngle = Vector2.new(4, 4)
	gust.Acceleration = Vector3.new(-30, 0, 8)
	gust.LightEmission = 0.2
	gust.LightInfluence = 0.8
	gust.Rotation = NumberRange.new(0, 360)
	gust.Parent = ground

	connection = RunService.RenderStepped:Connect(function()
		local position = camera.CFrame.Position
		sheet.CFrame = CFrame.new(position + Vector3.new(14, 26, -4))
		ground.CFrame = CFrame.new(position.X + 20, math.max(position.Y - 6, 3), position.Z - 6)
	end)
end

-- Aurora Night ---------------------------------------------------------------

local AURORA_COLORS = {
	{ Color3.fromRGB(60, 255, 150), Color3.fromRGB(40, 230, 220), Color3.fromRGB(150, 90, 255) },
	{ Color3.fromRGB(120, 255, 180), Color3.fromRGB(60, 200, 255), Color3.fromRGB(210, 90, 255) },
	{ Color3.fromRGB(40, 255, 120), Color3.fromRGB(90, 255, 200), Color3.fromRGB(70, 140, 255) },
}

local function startAurora(ahead: boolean?)
	local low = lowPerformance()
	local camera = workspace.CurrentCamera
	local ribbonCount = if low then 2 else 5

	type Ribbon = { A: Attachment, B: Attachment, Beam: Beam, Core: Beam, Anchor: Part, Phase: number, Direction: Vector3, Height: number, Span: number }
	local ribbons: { Ribbon } = {}

	for index = 1, ribbonCount do
		local colors = AURORA_COLORS[(index - 1) % #AURORA_COLORS + 1]
		local anchor = anchoredPart("AuroraAnchor" .. index, Vector3.new(1, 1, 1))
		local a = Instance.new("Attachment")
		a.Parent = anchor
		local b = Instance.new("Attachment")
		b.Parent = anchor

		local function makeBeam(width: number, brightness: number): Beam
			local beam = Instance.new("Beam")
			beam.Attachment0 = a
			beam.Attachment1 = b
			beam.FaceCamera = true
			beam.Segments = 48
			beam.Texture = "rbxasset://textures/particles/smoke_main.dds"
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Brightness = if ahead then 1.7 else 1
			beam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, colors[1]), ColorSequenceKeypoint.new(0.5, colors[2]), ColorSequenceKeypoint.new(1, colors[3]) })
			beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, brightness), NumberSequenceKeypoint.new(0.5, brightness - 0.12), NumberSequenceKeypoint.new(0.85, brightness), NumberSequenceKeypoint.new(1, 1) })
			beam.Width0 = width
			beam.Width1 = width * 0.8
			beam.Parent = anchor
			return beam
		end
		local beam = makeBeam(200, 0.3)
		local core = makeBeam(60, 0.12)

		-- Spread the ribbons across the northern sky (-Z), each a little further round.
		local angle = math.rad(-50 + (index - 1) * (100 / math.max(ribbonCount - 1, 1)))
		table.insert(ribbons, {
			A = a,
			B = b,
			Beam = beam,
			Core = core,
			Anchor = anchor,
			Phase = index * 1.7,
			Direction = Vector3.new(math.sin(angle), 0, if ahead then math.cos(angle) else -math.cos(angle)),
			Height = (if ahead then 360 else 230) + index * 30,
			Span = 760,
		})
	end

	local started = os.clock()
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		local fade = math.clamp(t / 6, 0, 1) -- fades in over six seconds
		local origin = camera.CFrame.Position
		for _, ribbon in ribbons do
			local centre = origin + ribbon.Direction * 800
			local across = Vector3.new(-ribbon.Direction.Z, 0, ribbon.Direction.X)
			local wave = math.sin(t * 0.22 + ribbon.Phase)
			ribbon.Anchor.CFrame = CFrame.new(centre)
			ribbon.A.WorldPosition = centre + across * (-ribbon.Span / 2 + wave * 90) + Vector3.new(0, ribbon.Height + math.sin(t * 0.31 + ribbon.Phase) * 40, 0)
			ribbon.B.WorldPosition = centre + across * (ribbon.Span / 2 + math.cos(t * 0.18 + ribbon.Phase) * 90) + Vector3.new(0, ribbon.Height + math.cos(t * 0.27 + ribbon.Phase) * 45, 0)
			local sway = math.sin(t * 0.4 + ribbon.Phase)
			ribbon.Beam.CurveSize0 = 160 + sway * 130
			ribbon.Beam.CurveSize1 = -140 - sway * 120
			ribbon.Core.CurveSize0 = ribbon.Beam.CurveSize0
			ribbon.Core.CurveSize1 = ribbon.Beam.CurveSize1
			ribbon.Beam.TextureSpeed = 0.05
			-- Slow shimmer: width breathes.
			ribbon.Beam.Width0 = (190 + math.sin(t * 0.9 + ribbon.Phase) * 40) * fade
			ribbon.Beam.Width1 = (150 + math.cos(t * 0.7 + ribbon.Phase) * 35) * fade
			ribbon.Core.Width0 = (58 + math.sin(t * 1.3 + ribbon.Phase) * 14) * fade
			ribbon.Core.Width1 = (46 + math.cos(t * 1.1 + ribbon.Phase) * 12) * fade
		end
	end)
end

-- Public API ----------------------------------------------------------------

-- `ahead`: the aurora stands over the end of the map (+Z), where the glacier is, instead of behind you.
function EventEffectsController.SetActive(eventId: string?, ahead: boolean?)
	if eventId == active then
		return
	end
	active = eventId
	clear()
	if eventId == "Blizzard" then
		startBlizzard()
	elseif eventId == "AuroraNight" then
		startAurora(ahead)
	end
end

function EventEffectsController.Start()
	folder = Instance.new("Folder")
	folder.Name = "EventEffects"
	folder.Parent = workspace
end

return EventEffectsController
