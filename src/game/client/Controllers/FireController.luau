--!strict
-- FireController: the lanterns of the village in Zone 2 (Workspace.Zones.Zone2.Village) are out. Come near and
-- they flare up by themselves, one after the other, with a violet flame; walk away and they die down again.
-- Low Performance: no embers, and the light reaches less far. Effects only, on this client. Numbers: EffectsConfig.Fires.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local FireController = {}

type Fire = {
	Look: EffectsConfig.FireLook,
	Place: Attachment,
	Flame: ParticleEmitter,
	Core: ParticleEmitter,
	Embers: ParticleEmitter,
	Light: PointLight,
	Lit: boolean,
	Power: number, -- 0: out, 1: burning; above it for a moment as it flares up
	Seed: number,
}

local config = EffectsConfig.Fires
local player = Players.LocalPlayer
local fires: { [BasePart]: Fire } = {}

local function flame(name: string, color: ColorSequence, size: number, rate: number, seconds: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.Texture = config.FlamePicture
	emitter.Color = color
	emitter.LightEmission = 0.45 -- more would vanish against the bright snow
	emitter.Brightness = 1.6
	emitter.LightInfluence = 0
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(seconds * 0.6, seconds)
	emitter.Speed = NumberRange.new(size * 1.1, size * 1.8)
	emitter.SpreadAngle = Vector2.new(9, 9)
	emitter.Rotation = NumberRange.new(-10, 10)
	emitter.RotSpeed = NumberRange.new(-14, 14)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.75), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, size * 0.15) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.15, 0.35), NumberSequenceKeypoint.new(0.6, 0.5), NumberSequenceKeypoint.new(1, 1) })
	return emitter
end

local function build(part: BasePart, look: EffectsConfig.FireLook): Fire
	local place = Instance.new("Attachment")
	place.Name = "Fire"
	place.Position = Vector3.new(0, part.Size.Y * look.Height, 0)

	local outer = flame("Flame", config.FlameColor, look.Size, look.Rate, 0.9)
	outer.Parent = place
	local core = flame("Core", config.CoreColor, look.Size * 0.55, look.Rate * 0.6, 0.6)
	core.ZOffset = 0.3
	core.Parent = place

	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Enabled = false
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(config.EmberColor)
	embers.LightEmission = 1
	embers.LightInfluence = 0
	embers.Rate = 5
	embers.Lifetime = NumberRange.new(1.2, 2.6)
	embers.Speed = NumberRange.new(2, 5)
	embers.SpreadAngle = Vector2.new(28, 28)
	embers.Drag = 0.8
	embers.Acceleration = Vector3.new(0.6, 1.2, 0)
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	embers.Parent = place

	local light = Instance.new("PointLight")
	light.Color = config.LightColor
	light.Brightness = 0
	light.Range = look.LightRange
	light.Shadows = false
	light.Enabled = false
	light.Parent = place

	place.Parent = part
	return { Look = look, Place = place, Flame = outer, Core = core, Embers = embers, Light = light, Lit = false, Power = 0, Seed = math.random() * 100 }
end

local function setLit(fire: Fire, lit: boolean)
	local low = player:GetAttribute("LowPerformance") == true
	fire.Lit = lit
	fire.Flame.Enabled = lit
	fire.Core.Enabled = lit
	fire.Embers.Enabled = lit and not low
	if lit then
		fire.Light.Enabled = true
		fire.Light.Range = fire.Look.LightRange * (if low then 0.6 else 1)
		fire.Power = config.Flare
		fire.Flame:Emit(fire.Look.Rate // 2)
		if not low then
			fire.Embers:Emit(14)
		end
		SoundController.Play("FireLight", fire.Place.WorldPosition)
	end
end

-- The village streams in, and its lanterns break and freeze again: look again for what is there.
local function look()
	local zones = workspace:FindFirstChild("Zones")
	local zone = zones and zones:FindFirstChild("Zone2")
	local village = zone and zone:FindFirstChild("Village")
	for part, fire in fires do
		if not part:IsDescendantOf(workspace) or part.Transparency >= 1 then
			fire.Place:Destroy()
			fires[part] = nil
		end
	end
	if not village then
		return
	end
	for _, part in village:GetChildren() do
		local kind = config.Kinds[part.Name]
		if kind and part:IsA("BasePart") and part.Transparency < 1 and not fires[part] then
			fires[part] = build(part, kind)
		end
	end
end

function FireController.Start()
	task.spawn(function()
		while true do
			look()
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				-- The nearest one that is still out goes first; the next follows a moment later.
				local nearest: Fire? = nil
				local best = config.LightAt
				for _, fire in fires do
					local distance = (fire.Place.WorldPosition - root.Position).Magnitude
					if fire.Lit then
						if distance > config.OutAt then
							setLit(fire, false)
						end
					elseif distance < best then
						nearest, best = fire, distance
					end
				end
				if nearest then
					setLit(nearest, true)
				end
			end
			task.wait(config.CheckSeconds)
		end
	end)

	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for _, fire in fires do
			if not fire.Light.Enabled then
				continue
			end
			fire.Power += ((if fire.Lit then 1 else 0) - fire.Power) * (1 - math.exp(-dt * config.Settle))
			if not fire.Lit and fire.Power < 0.02 then
				fire.Light.Enabled = false
				continue
			end
			local flicker = 0.86 + math.noise(now * 3.1, fire.Seed) * 0.34 -- slow and soft
			fire.Light.Brightness = config.Brightness * fire.Power * flicker
		end
	end)
end

return FireController
