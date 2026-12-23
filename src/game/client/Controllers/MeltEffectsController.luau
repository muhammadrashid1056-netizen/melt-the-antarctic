--!strict
-- MeltEffectsController: client-only effects for every player's melting.
-- Watches each ice block's Hp attribute: the block fades as it melts, each hit puffs steam, and a
-- break bursts into chunks. The server sets Hp to 0 just before removing a broken block, so a block
-- that streams out of view never plays the break effect.
-- With the LowPerformance player attribute set, particles are skipped and only the fade remains.

local Players = game:GetService("Players")

local MeltEffectsController = {}

local player = Players.LocalPlayer

local MAX_FADE = 0.55 -- transparency of a block at 1 HP
local STEAM_PER_HIT = 2
local DROPS_PER_HIT = 3
local CRUMBS_PER_HIT = 3
local CHUNKS_PER_BREAK = 12

local steamEmitter: ParticleEmitter
local chunkEmitter: ParticleEmitter
local dropEmitter: ParticleEmitter -- meltwater
local crumbEmitter: ParticleEmitter -- bits of snow or ice
local emitAttachment: Attachment

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function emitAt(emitter: ParticleEmitter, position: Vector3, count: number)
	if lowPerformance() then
		return
	end
	emitAttachment.WorldPosition = position
	emitter:Emit(count)
end

local function buildEmitters()
	emitAttachment = Instance.new("Attachment")
	emitAttachment.Name = "MeltEffects"
	emitAttachment.Parent = workspace.Terrain

	steamEmitter = Instance.new("ParticleEmitter")
	steamEmitter.Name = "Steam"
	steamEmitter.Enabled = false
	steamEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steamEmitter.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
	steamEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.15, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	steamEmitter.Size = NumberSequence.new(0.8, 3.4)
	steamEmitter.Lifetime = NumberRange.new(0.8, 1.5)
	steamEmitter.Rotation = NumberRange.new(0, 360)
	steamEmitter.RotSpeed = NumberRange.new(-40, 40)
	steamEmitter.Drag = 1.5
	steamEmitter.LightInfluence = 0.6
	steamEmitter.Speed = NumberRange.new(3, 6)
	steamEmitter.SpreadAngle = Vector2.new(25, 25)
	steamEmitter.EmissionDirection = Enum.NormalId.Top
	steamEmitter.Parent = emitAttachment

	chunkEmitter = Instance.new("ParticleEmitter")
	chunkEmitter.Name = "Chunks"
	chunkEmitter.Enabled = false
	chunkEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chunkEmitter.Color = ColorSequence.new(Color3.fromRGB(190, 230, 255))
	chunkEmitter.Transparency = NumberSequence.new(0, 1)
	chunkEmitter.Size = NumberSequence.new(1.2, 0.2)
	chunkEmitter.Lifetime = NumberRange.new(0.5, 0.9)
	chunkEmitter.Speed = NumberRange.new(10, 18)
	chunkEmitter.SpreadAngle = Vector2.new(180, 180)
	chunkEmitter.Acceleration = Vector3.new(0, -40, 0)
	chunkEmitter.Parent = emitAttachment

	dropEmitter = Instance.new("ParticleEmitter")
	dropEmitter.Name = "Drops"
	dropEmitter.Enabled = false
	dropEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dropEmitter.Color = ColorSequence.new(Color3.fromRGB(120, 200, 245))
	dropEmitter.Transparency = NumberSequence.new(0.15, 0.7)
	dropEmitter.Size = NumberSequence.new(0.22, 0.12)
	dropEmitter.Lifetime = NumberRange.new(0.35, 0.6)
	dropEmitter.Speed = NumberRange.new(5, 10)
	dropEmitter.SpreadAngle = Vector2.new(55, 55)
	dropEmitter.Acceleration = Vector3.new(0, -38, 0)
	dropEmitter.EmissionDirection = Enum.NormalId.Top
	dropEmitter.Parent = emitAttachment

	crumbEmitter = Instance.new("ParticleEmitter")
	crumbEmitter.Name = "Crumbs"
	crumbEmitter.Enabled = false
	crumbEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	crumbEmitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	crumbEmitter.Transparency = NumberSequence.new(0, 0.5)
	crumbEmitter.Size = NumberSequence.new(0.42, 0.2)
	crumbEmitter.Lifetime = NumberRange.new(0.4, 0.7)
	crumbEmitter.Speed = NumberRange.new(6, 12)
	crumbEmitter.SpreadAngle = Vector2.new(60, 60)
	crumbEmitter.Acceleration = Vector3.new(0, -45, 0)
	crumbEmitter.EmissionDirection = Enum.NormalId.Top
	crumbEmitter.Parent = emitAttachment
end

local function watchBlock(block: BasePart)
	local lastHp = block:GetAttribute("Hp")
	block:GetAttributeChangedSignal("Hp"):Connect(function()
		local hp = block:GetAttribute("Hp")
		local maxHp = block:GetAttribute("MaxHp")
		if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then
			return
		end
		if hp <= 0 then
			block.Transparency = 1
			emitAt(chunkEmitter, block.Position, CHUNKS_PER_BREAK)
		else
			block.Transparency = (1 - hp / maxHp) * MAX_FADE
			if type(lastHp) == "number" and hp < lastHp then
				emitAt(steamEmitter, block.Position + Vector3.new(0, block.Size.Y / 2, 0), STEAM_PER_HIT)
			end
		end
		lastHp = hp
	end)
end

local function onDescendantAdded(instance: Instance)
	if instance:IsA("BasePart") and instance:GetAttribute("Hp") ~= nil then
		watchBlock(instance)
	end
end

-- Ice that bursts open: a puff of steam and flying chunks.
function MeltEffectsController.Burst(position: Vector3)
	emitAt(steamEmitter, position, 5)
	emitAt(chunkEmitter, position, 8)
end

-- Something drops into the water.
function MeltEffectsController.Splash(position: Vector3)
	emitAt(dropEmitter, position, 16)
end

-- One hit on snow or ice terrain: steam and meltwater, with flying snow, or sparks of ice.
function MeltEffectsController.Melt(position: Vector3, ice: boolean)
	emitAt(steamEmitter, position, STEAM_PER_HIT)
	emitAt(dropEmitter, position, DROPS_PER_HIT)
	if ice then
		emitAt(chunkEmitter, position, 1)
	else
		emitAt(crumbEmitter, position, CRUMBS_PER_HIT)
	end
end

function MeltEffectsController.Start()
	buildEmitters()
	local zones = workspace:WaitForChild("Zones")
	zones.DescendantAdded:Connect(onDescendantAdded)
	for _, instance in zones:GetDescendants() do
		onDescendantAdded(instance)
	end
end

return MeltEffectsController
