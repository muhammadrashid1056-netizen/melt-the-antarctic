--!strict
-- MeltEffectsController: client-only effects for every player's melting.
-- Watches each ice block's Hp attribute: the block fades and cracks as it melts, each hit puffs steam, and a
-- break bursts into chunks. The server sets Hp to 0 just before removing a broken block, so a block
-- that streams out of view never plays the break effect.
-- With the LowPerformance player attribute set, particles are skipped and only the fade remains.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)

local MeltEffectsController = {}

local player = Players.LocalPlayer

local MAX_FADE = 0.55 -- transparency of a block at 1 HP
local MELTED_TINT = Color3.fromRGB(70, 140, 200) -- a block turns towards this as it melts
local MAX_TINT = 0.6
local FADE = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DROPS_PER_HIT = 3
local CRUMBS_PER_HIT = 3
local CHUNKS_PER_BREAK = 12

local steamPoints: { Attachment } = {} -- in random order, each with its own look
local lastSteam = 0
local SOLID = "rbxasset://textures/particles/SquareParticle.png"
local random = Random.new()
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

-- About `plume` puffs and `mist` low clouds, never quite the same: the next point has another kind of steam, and the
-- amounts, the spot and the lean differ every time.
local function steamAt(position: Vector3, plume: number, mist: number)
	if lowPerformance() then
		return
	end
	-- One of the next few, so the kinds never come in a fixed order.
	lastSteam = (lastSteam + random:NextInteger(1, 3) - 1) % #steamPoints + 1
	local point = steamPoints[lastSteam]
	local lean = math.rad(EffectsConfig.SteamLean)
	-- A little towards the viewer, or puffs would start inside the ice and stay hidden.
	local back = workspace.CurrentCamera.CFrame.Position - position
	local start = position + (if back.Magnitude > 1 then back.Unit * math.min(EffectsConfig.SteamForward, back.Magnitude / 3) else Vector3.zero)
	point.WorldCFrame = CFrame.new(start + Vector3.new(random:NextNumber(-1, 1), random:NextNumber(0, 0.6), random:NextNumber(-1, 1)))
		* CFrame.Angles(random:NextNumber(-lean, lean), 0, random:NextNumber(-lean, lean))
	local function some(count: number): number
		return math.floor(count * random:NextNumber(0.35, 1.65) + random:NextNumber())
	end
	(point:FindFirstChild("Plume") :: ParticleEmitter):Emit(some(plume));
	(point:FindFirstChild("Mist") :: ParticleEmitter):Emit(some(mist))
end

-- Any share within SteamVary of 1.
local function vary(): number
	return 1 + random:NextNumber(-EffectsConfig.SteamVary, EffectsConfig.SteamVary)
end

local function scaled(range: NumberRange, by: number): NumberRange
	return NumberRange.new(range.Min * by, range.Max * by)
end

local function buildEmitters()
	emitAttachment = Instance.new("Attachment")
	emitAttachment.Name = "MeltEffects"
	emitAttachment.Parent = workspace.Terrain

	-- Steam: a few points in turn, because an emitter's new particles all start where its point is at the end of the frame.
	local kinds: { EffectsConfig.SteamKind } = {}
	for _, kind in EffectsConfig.SteamKinds do
		for _ = 1, kind.Weight do
			table.insert(kinds, kind)
		end
	end
	for number = 1, EffectsConfig.SteamPoints do
		local kind = kinds[(number - 1) % #kinds + 1]
		local size, clear = kind.Size * vary(), kind.Clear
		local shade = random:NextNumber(0, 1)
		local point = Instance.new("Attachment")
		point.Name = "MeltSteam"

		-- The plume: curling puffs that rise, widen and drift with the wind.
		local plume = Instance.new("ParticleEmitter")
		plume.Name = "Plume"
		plume.Enabled = false
		plume.Texture = "rbxassetid://10034873151"
		plume.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		plume.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		plume.Color = ColorSequence.new(Color3.fromRGB(188, 212, 236):Lerp(Color3.fromRGB(216, 230, 244), shade), Color3.fromRGB(226, 236, 248))
		plume.LightInfluence = 0 -- lit from behind it would look like smoke from a fire
		plume.LightEmission = 0.05
		plume.Brightness = 2.3 -- a little darker than the snow, or white steam would not show on it
		plume.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, clear),
			NumberSequenceKeypoint.new(0.55, clear + 0.22),
			NumberSequenceKeypoint.new(1, 1),
		})
		plume.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.18), NumberSequenceKeypoint.new(0.4, size * 0.56, size * 0.16), NumberSequenceKeypoint.new(1, size, size * 0.2) })
		plume.Lifetime = scaled(kind.Lifetime, vary())
		plume.Rotation = NumberRange.new(-70, 70)
		plume.RotSpeed = NumberRange.new(-32, 32)
		plume.Drag = kind.Drag
		plume.Acceleration = MeltConfig.Wind * random:NextNumber(0.4, 1.5) + Vector3.new(0, kind.Rise, 0)
		plume.Speed = scaled(kind.Speed, vary())
		plume.SpreadAngle = Vector2.new(kind.Spread, kind.Spread)
		plume.EmissionDirection = Enum.NormalId.Top
		plume.ZOffset = 2 -- in front of the edges of the hole
		plume.Parent = point

		-- The mist: a soft low cloud that spreads over the snow around the spot.
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "Mist"
		mist.Enabled = false
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.Color = ColorSequence.new(Color3.fromRGB(214, 230, 246))
		mist.LightInfluence = 0
		mist.Brightness = 2
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.74),
			NumberSequenceKeypoint.new(1, 1),
		})
		mist.Size = NumberSequence.new(1, 3 * vary())
		mist.Lifetime = NumberRange.new(1, 1.7)
		mist.Rotation = NumberRange.new(0, 360)
		mist.RotSpeed = NumberRange.new(-25, 25)
		mist.Drag = 2.2
		mist.Speed = NumberRange.new(1.5, 3.5)
		mist.SpreadAngle = Vector2.new(85, 85)
		mist.EmissionDirection = Enum.NormalId.Top
		mist.ZOffset = 2 -- in front of the edges of the hole
		mist.Parent = point

		point.Parent = workspace.Terrain
		table.insert(steamPoints, point)
	end

	chunkEmitter = Instance.new("ParticleEmitter")
	chunkEmitter.Name = "Chunks"
	chunkEmitter.Enabled = false
	chunkEmitter.Texture = SOLID -- not the sparkle picture: its white stars seem to come out of the tool
	chunkEmitter.Color = ColorSequence.new(Color3.fromRGB(150, 206, 240))
	chunkEmitter.Transparency = NumberSequence.new(0, 1)
	chunkEmitter.Size = NumberSequence.new(0.2, 0.05)
	chunkEmitter.Squash = NumberSequence.new(1.6) -- thin splinters that point where they fly
	chunkEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	chunkEmitter.Lifetime = NumberRange.new(0.5, 0.9)
	chunkEmitter.Speed = NumberRange.new(10, 18)
	chunkEmitter.SpreadAngle = Vector2.new(180, 180)
	chunkEmitter.Acceleration = Vector3.new(0, -40, 0)
	chunkEmitter.Parent = emitAttachment

	dropEmitter = Instance.new("ParticleEmitter")
	dropEmitter.Name = "Drops"
	dropEmitter.Enabled = false
	dropEmitter.Texture = SOLID
	dropEmitter.Color = ColorSequence.new(Color3.fromRGB(120, 200, 245))
	dropEmitter.Transparency = NumberSequence.new(0.15, 0.7)
	dropEmitter.Size = NumberSequence.new(0.08, 0.04)
	dropEmitter.Lifetime = NumberRange.new(0.35, 0.6)
	dropEmitter.Speed = NumberRange.new(5, 10)
	dropEmitter.Squash = NumberSequence.new(1)
	dropEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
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
	local color = block.Color
	local fade: Tween? = nil
	block:GetAttributeChangedSignal("Hp"):Connect(function()
		local hp = block:GetAttribute("Hp")
		local maxHp = block:GetAttribute("MaxHp")
		if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then
			return
		end
		if hp <= 0 then
			if fade then
				fade:Cancel()
			end
			block.Transparency = 1
			emitAt(chunkEmitter, block.Position, CHUNKS_PER_BREAK)
		else
			local melted = 1 - hp / maxHp
			local new = TweenService:Create(block, FADE, { Transparency = melted * MAX_FADE, Color = color:Lerp(MELTED_TINT, melted * MAX_TINT) })
			new:Play()
			if block.Material == Enum.Material.Ice then
				local variant = ""
				for _, crack in EffectsConfig.BlockCracks do
					if melted >= crack.From then
						variant = crack.Variant
					end
				end
				block.MaterialVariant = variant
			end
			fade = new
			if type(lastHp) == "number" and hp < lastHp then
				steamAt(block.Position + Vector3.new(0, block.Size.Y / 2, 0), 1, 1)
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
	steamAt(position, 5, 4)
	emitAt(chunkEmitter, position, 8)
end

-- A piece of a structure breaks out: a puff of frost and glitter.
function MeltEffectsController.Crack(position: Vector3)
	steamAt(position, 1, 3)
	emitAt(chunkEmitter, position, 9)
end

-- A hot weapon lets off steam: a small puff.
function MeltEffectsController.Vent(position: Vector3)
	steamAt(position, 3, 1)
end

-- Something glowing eats into the ice: steam that hisses out, and meltwater. `much`: 1 is normal.
function MeltEffectsController.Quench(position: Vector3, much: number)
	steamAt(position, 3.5 * much, 1.5 * much)
	emitAt(dropEmitter, position, 4)
end

-- Something drops into the water.
function MeltEffectsController.Splash(position: Vector3)
	emitAt(dropEmitter, position, 16)
end

-- One hit on snow or ice terrain: steam and meltwater, with flying snow, or sparks of ice.
-- `steam`: how much, 1 is normal.
function MeltEffectsController.Melt(position: Vector3, ice: boolean, steam: number?)
	local amount = steam or 1
	if random:NextNumber() < EffectsConfig.HissChance then
		steamAt(position, 9 * amount, 2)
	else
		steamAt(position, 4 * amount, 2.5 * amount)
	end
	emitAt(dropEmitter, position, DROPS_PER_HIT)
	if ice then
		emitAt(chunkEmitter, position, 1)
	else
		emitAt(crumbEmitter, position, CRUMBS_PER_HIT)
	end
end

-- A deep hole or tunnel: like Melt, with crumbs that fly back out towards the player's `eye`.
function MeltEffectsController.Bore(position: Vector3, eye: Vector3, ice: boolean, steam: number?)
	local back = eye - position
	MeltEffectsController.Melt(position, ice, steam)
	emitAt(if ice then chunkEmitter else crumbEmitter, position + (if back.Magnitude > 1 then back.Unit else Vector3.yAxis), 3)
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
