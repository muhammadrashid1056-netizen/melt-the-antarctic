--!strict
-- FootglowController: in the cavern (Zone 4) the moss lights up softly under every step, ice glimmers faintly and shallow
-- water answers with a glowing ring; then it fades again. The mirror lake in front of the glacier (Zone 5) rings too. You see it for every player near you. Low Performance: only under your own feet, without
-- dust and light. Effects only, on this client. Numbers: EffectsConfig.Footglow.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)

local FootglowController = {}

type Step = { Point: Attachment, Moss: ParticleEmitter, Ice: ParticleEmitter, Ring: ParticleEmitter, Dust: ParticleEmitter, Light: PointLight, Fade: Tween }
type Ground = "Moss" | "Ice" | "Water"
type Walker = { Last: Vector3, Side: number }

local config = EffectsConfig.Footglow
local player = Players.LocalPlayer
local steps: { Step } = {}
local nextStep = 0
local walkers: { [Player]: Walker } = {}

local onGround = RaycastParams.new()
onGround.FilterType = Enum.RaycastFilterType.Include
onGround.FilterDescendantsInstances = { workspace.Terrain }
onGround.IgnoreWater = false

-- The mirror lake is a part, not terrain. It streams in, so look for it until it is there.
local lake: BasePart? = nil
local function findLake()
	if lake and lake.Parent then
		return
	end
	local scenery = workspace:FindFirstChild("Scenery")
	local model = scenery and scenery:FindFirstChild("MirrorLake")
	local water = model and model:FindFirstChild("Water")
	if water and water:IsA("BasePart") then
		lake = water
		onGround.FilterDescendantsInstances = { workspace.Terrain, water }
	end
end

-- A picture that lies flat on the ground: it faces the way it moves, and it hardly moves.
local function flat(name: string, look: EffectsConfig.FootglowLook, point: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.Texture = look.Texture
	emitter.Color = ColorSequence.new(look.Color)
	emitter.LightEmission = 0.8
	emitter.LightInfluence = 0
	emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(0.02)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Lifetime = NumberRange.new(look.Seconds)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, look.FromSize),
		NumberSequenceKeypoint.new(0.3, look.FromSize + (look.ToSize - look.FromSize) * 0.7),
		NumberSequenceKeypoint.new(1, look.ToSize),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, look.Clear),
		NumberSequenceKeypoint.new(0.45, look.Clear + (1 - look.Clear) * 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.ZOffset = 0.4
	emitter.Parent = point
	return emitter
end

local function makeStep(): Step
	local point = Instance.new("Attachment")
	point.Name = "Footglow"

	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Enabled = false
	dust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dust.LightEmission = 1
	dust.LightInfluence = 0
	dust.Color = ColorSequence.new(config.DustColor)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.22), NumberSequenceKeypoint.new(1, 0) })
	dust.Speed = NumberRange.new(0.6, 1.8)
	dust.SpreadAngle = Vector2.new(50, 50)
	dust.Drag = 1
	dust.Lifetime = NumberRange.new(1, 2)
	dust.Parent = point

	local light = Instance.new("PointLight")
	light.Range = config.LightRange
	light.Brightness = 0
	light.Shadows = false
	light.Enabled = false
	light.Parent = point

	local moss, ice, ring = flat("Moss", config.Moss, point), flat("Ice", config.Ice, point), flat("Ring", config.Water, point)
	point.Parent = workspace.Terrain
	local fade = TweenService:Create(light, TweenInfo.new(config.LightSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Brightness = 0 })
	fade.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			light.Enabled = false
		end
	end)
	return { Point = point, Moss = moss, Ice = ice, Ring = ring, Dust = dust, Light = light, Fade = fade }
end

local function takeStep(at: Vector3, normal: Vector3, ground: Ground, mine: boolean)
	local low = player:GetAttribute("LowPerformance") == true
	nextStep = nextStep % config.Points + 1
	local step = steps[nextStep]
	if not step then
		step = makeStep()
		steps[nextStep] = step
	end
	local across = normal:Cross(if math.abs(normal.X) < 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
	step.Point.WorldCFrame = CFrame.fromMatrix(at + normal * config.Lift, across, normal)
	local picture = if ground == "Water" then step.Ring elseif ground == "Ice" then step.Ice else step.Moss
	picture:Emit(1)
	if low then
		return
	end
	if ground == "Moss" then
		step.Dust:Emit(config.Dust)
	end
	if mine and ground ~= "Ice" and nextStep % 2 == 0 then
		step.Fade:Cancel()
		step.Light.Color = if ground == "Water" then config.Water.Color else config.Moss.Color
		step.Light.Brightness = config.LightBrightness
		step.Light.Enabled = true
		step.Fade:Play()
	end
end

local function inCavern(at: Vector3): boolean
	return at.Y < config.BelowY and at.Z > config.FromZ and at.Z < config.ToZ
end

local function onLake(at: Vector3): boolean
	return at.Y > 0 and at.Y < config.Lake.BelowY and at.Z > config.Lake.FromZ and at.Z < config.Lake.ToZ
end

local function follow(who: Player)
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		walkers[who] = nil
		return
	end
	local here = root.Position
	local byLake = onLake(here)
	if not byLake and not inCavern(here) then
		walkers[who] = nil
		return
	end
	local walker = walkers[who]
	if not walker then
		walkers[who] = { Last = here, Side = 1 }
		return
	end
	local moved = (here - walker.Last) * Vector3.new(1, 0, 1)
	if moved.Magnitude < config.Stride then
		return
	end
	walker.Last = here
	walker.Side = -walker.Side
	if moved.Magnitude > config.Stride * 6 or (here - workspace.CurrentCamera.CFrame.Position).Magnitude > config.ShowRange then
		return -- moved by a teleport, or too far away to see
	end
	if byLake then
		findLake()
	end
	local foot = here + moved.Unit:Cross(Vector3.yAxis) * (config.FootApart * walker.Side)
	local hit = workspace:Raycast(foot + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), onGround)
	if not hit or here.Y - hit.Position.Y > config.MaxAbove then
		return -- in the air
	end
	if byLake and hit.Instance ~= lake then
		return -- on the snow round the lake
	end
	if hit.Material == Enum.Material.Water or hit.Instance == lake then
		takeStep(hit.Position, Vector3.yAxis, "Water", who == player)
	elseif hit.Material == Enum.Material.LeafyGrass then
		takeStep(hit.Position, hit.Normal, "Moss", who == player)
	elseif config.IceMaterials[hit.Material] then
		takeStep(hit.Position, hit.Normal, "Ice", who == player)
	end
end

function FootglowController.Start()
	RunService.Heartbeat:Connect(function()
		if player:GetAttribute("LowPerformance") == true then
			follow(player)
			return
		end
		for _, who in Players:GetPlayers() do
			follow(who)
		end
	end)
	Players.PlayerRemoving:Connect(function(who)
		walkers[who] = nil
	end)
end

return FootglowController
