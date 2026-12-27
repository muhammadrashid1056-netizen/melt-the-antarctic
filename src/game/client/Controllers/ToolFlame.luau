--!strict
-- ToolFlame: the flame or beam between a tool's tip and the spot it melts. One object per player shown: your own tool
-- (ToolController) and everyone else's (ToolPoseController). A helper module; it is not started by Main.client.
-- Small flames are made of sharp tongues (FlameTongue): a few that lick at the target, and a ring of thin jets around a hot core
-- for the Blowtorch. The Flamethrower burns with fire that looks real (FireEffects). All other weapons fire something
-- (ShotController, CometController) and have no flame. Where a flame meets something, small
-- licks spread out over it, so that it looks like it really touches. A few embers jump off the ice there; nothing sparkles on the
-- weapon itself.
-- Colours and sizes come from WeaponLookConfig and grow with the tool's level.
-- Its sound is ToolSound. Low Performance: a plain thin beam (the Flamethrower: a lighter stream of fire) and no tongues, sparks or light.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local ToolConfig = require(Shared.Config.ToolConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local FireEffects = require(script.Parent.FireEffects)
local FlameTongue = require(script.Parent.FlameTongue)
local ToolSound = require(script.Parent.ToolSound)

local ToolFlame = {}
ToolFlame.__index = ToolFlame

local JET_TOOLS = { Blowtorch = true } -- a ring of thin jets around a hot core
-- By tool: how many tongues, their width in studs and how far they fan out (studs aside per stud ahead).
type Style = { Tongues: number, Width: number, Fan: number, Licks: number, Spread: number, Real: boolean? } -- Spread: studs its licks run out. Real: a stream of real-looking fire instead
local STYLES = {
	Lighter = { Tongues = 3, Width = 0.3, Fan = 0.05, Licks = 3, Spread = 0.45 },
	Blowtorch = { Tongues = 6, Width = 0.24, Fan = 0.045, Licks = 5, Spread = 0.6 },
	Flamethrower = { Tongues = 0, Width = 0.62, Fan = 0.1, Licks = 0, Spread = 2.6, Real = true },
} :: { [string]: Style }
local NOZZLE = 0.1 -- studs from the middle of the Blowtorch's nozzle to its jets
local SPARK = "rbxasset://textures/particles/SquareParticle.png"

local function build()
	local source = Instance.new("Attachment")
	source.Name = "FlameSource"
	source.Parent = workspace.Terrain
	local target = Instance.new("Attachment")
	target.Name = "FlameTarget"
	target.Parent = workspace.Terrain

	local upright = Instance.new("Attachment")
	upright.Name = "FlamePilot"
	upright.Parent = workspace.Terrain

	local beam = Instance.new("Beam")
	beam.Enabled = false
	beam.Attachment0 = source
	beam.Attachment1 = target
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Transparency = NumberSequence.new(0.15, 0.55)
	beam.Parent = source

	-- Sparks that jump off the spot, and embers that rise from the weapon itself.
	local function sparkler(parent: Attachment): ParticleEmitter
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Sparks"
		sparks.Enabled = false
		sparks.Texture = SPARK
		sparks.Rotation = NumberRange.new(45)
		sparks.EmissionDirection = Enum.NormalId.Top
		sparks.LightEmission = 0
		sparks.LightInfluence = 0
		sparks.Parent = parent
		return sparks
	end
	local embers = sparkler(target)
	embers.Speed = NumberRange.new(6, 13)
	embers.SpreadAngle = Vector2.new(75, 75)
	embers.Acceleration = Vector3.new(0, -26, 0)
	embers.Lifetime = NumberRange.new(0.3, 0.6)
	local light = Instance.new("PointLight")
	light.Enabled = false
	light.Range = 9
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = target

	-- The flame shines softly on the hand and the tool.
	local near = Instance.new("PointLight")
	near.Enabled = false
	near.Range = 5
	near.Shadows = false
	near.Parent = upright

	return setmetatable({ _source = source, _target = target, _upright = upright, _pilot = FlameTongue.new(), _tongues = {} :: { FlameTongue.FlameTongue }, _style = STYLES.Lighter, _before = Vector3.zero, _drag = Vector3.zero, _beam = beam, _embers = embers, _near = near, _light = light, _licks = {} :: { FlameTongue.FlameTongue }, _stream = nil :: FireEffects.Stream?, _touch = 0, _form = 0, _look = WeaponLookConfig.Get("Lighter", 1, Color3.new(1, 1, 1)), _sound = ToolSound.new(source), _toolId = "" }, ToolFlame)
end

export type ToolFlame = typeof(build())

function ToolFlame.new(): ToolFlame
	return build()
end

local function setTool(self: ToolFlame, toolId: string, form: number)
	if self._toolId == toolId and self._form == form then
		return
	end
	self._toolId, self._form = toolId, form
	local tool = ToolConfig.Tools[toolId] or ToolConfig.Tools.Lighter
	local look = WeaponLookConfig.Get(toolId, form, tool.FlameColor)
	self._look = look
	local style = STYLES[toolId] or STYLES.Lighter
	self._style = style
	self._pilot:SetColors(look.Core, look.Color, look.Tail)
	if style.Real and not self._stream then
		self._stream = FireEffects.newStream()
	elseif not style.Real and self._stream then
		self._stream:Destroy()
		self._stream = nil
	end
	-- As many tongues as this tool needs; one that has none keeps none.
	local wanted = if STYLES[toolId] then style.Tongues else 0
	while #self._tongues > wanted do
		(table.remove(self._tongues) :: FlameTongue.FlameTongue):Destroy()
	end
	while #self._tongues < wanted do
		table.insert(self._tongues, FlameTongue.new())
	end
	while #self._licks > (if wanted > 0 then style.Licks else 0) do
		(table.remove(self._licks) :: FlameTongue.FlameTongue):Destroy()
	end
	while #self._licks < (if wanted > 0 then style.Licks else 0) do
		table.insert(self._licks, FlameTongue.new(true))
	end
	for _, lick in self._licks do
		lick:SetColors(look.Core, look.Color, look.Tail)
	end
	for index, tongue in self._tongues do
		-- The Blowtorch's jets start blue and end in the tail's colour; the first one is its core.
		local core = JET_TOOLS[toolId] and index == 1
		tongue:SetColors(look.Core, if core then look.Color:Lerp(look.Core, 0.5) else look.Color, look.Tail)
	end
	self._beam.Color = ColorSequence.new(look.Color, Color3.new(1, 1, 1))
	self._embers.Color = ColorSequence.new(look.Color, look.Tail)
	self._embers.Size = NumberSequence.new(0.07 + 0.02 * look.Size, 0)
	self._embers.Rate = look.Embers
	self._near.Color = look.Color
	self._near.Brightness = look.Light * 0.45
	self._light.Color = look.Color
	self._light.Brightness = look.Light * 0.6
	self._light.Range = 9 + 2 * form
end

-- Tongues from the tip to the target. They flicker by themselves, each at its own beat.
local function drawTongues(self: ToolFlame, from: Vector3, to: Vector3, now: number)
	local look, style = self._look, self._style
	local way = to - from
	local distance = math.max(way.Magnitude, 0.1)
	local frame = CFrame.lookAlong(from, way)
	local jet = JET_TOOLS[self._toolId] == true
	local count = #self._tongues
	for index, tongue in self._tongues do
		tongue:SetOn(true)
		local beat = now * (9 + index * 1.7) + index * 2.4
		local flicker = math.sin(beat) * 0.6 + math.sin(beat * 2.3) * 0.4
		if jet then
			-- One long hot core, and thin jets around it that lean out a little.
			local turn = (index / (count - 1)) * math.pi * 2 + now * 1.3
			local side = if index == 1 then Vector3.zero else frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)
			local long = distance * (if index == 1 then 0.92 + 0.08 * flicker else 0.66 + 0.16 * flicker)
			local ending = from + frame.LookVector * long + side * (NOZZLE + long * style.Fan)
			tongue:Set(from + side * NOZZLE, ending, style.Width * look.Size * (if index == 1 then 1.9 else 1), side * 0.05 * flicker)
			continue
		end
		-- Licks of fire: they shoot out one after the other and swing from side to side.
		local shoot = (now * (1.5 + style.Width) + index / count) % 1
		local long = distance * (0.62 + 0.4 * math.sin(shoot * math.pi))
		local fan = if count <= 1 then 0 else (index - 1) / (count - 1) * 2 - 1
		local side = frame.RightVector * (fan * style.Fan * distance) + frame.UpVector * (math.sin(index * 2.1) * style.Fan * 0.4 * distance)
		local swing = (frame.RightVector * flicker + frame.UpVector * math.cos(beat * 0.8)) * (0.12 + style.Width * 0.35)
		tongue:Set(from, from + frame.LookVector * long + side, style.Width * look.Size * (0.8 + 0.3 * math.sin(shoot * math.pi)), swing)
	end
end

-- Small licks that run out over what the flame hits, away from the middle, and are drawn in again.
local function drawLicks(self: ToolFlame, to: Vector3, normal: Vector3?, now: number)
	self._touch += ((if normal then 1 else 0) - self._touch) * 0.25
	local shown = normal ~= nil
	local style, size = self._style, self._look.Size
	local flat = CFrame.lookAlong(to, normal or Vector3.yAxis)
	for index, lick in self._licks do
		lick:SetOn(shown)
		if shown then
			local wave = (now * (1.6 + index * 0.13) + index * 0.37) % 1
			-- A new direction each time it starts over.
			local turn = index / #self._licks * math.pi * 2 + math.floor(now * (1.6 + index * 0.13) + index * 0.37) * 2.4
			local out = flat.RightVector * math.cos(turn) + flat.UpVector * math.sin(turn)
			local long = style.Spread * size * self._touch * (0.35 + 0.65 * math.sin(wave * math.pi))
			local start = to + flat.LookVector * 0.06 + out * style.Spread * 0.12
			lick:Set(start, start + out * long + flat.LookVector * long * 0.45, long * 0.4, Vector3.new(0, long * 0.25, 0))
		end
	end
end

-- Every frame while the tool is shown. `from` is the tip, `to` where the flame ends. `heat`: 0 to 1, see Util/ToolHeat.
-- `normal`: of what the flame touches, nil if it ends in the air.
function ToolFlame.Update(self: ToolFlame, toolId: string, from: Vector3, to: Vector3, active: boolean, pilot: boolean, heat: number?, form: number?, normal: Vector3?)
	setTool(self, toolId, form or 1)
	local simple = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local firing = active
	local flames = STYLES[toolId] ~= nil
	active = active and flames -- else the shot itself is the effect
	local offset = to - from
	local distance = math.max(offset.Magnitude, 0.1)
	self._source.WorldCFrame = if distance > 0.2 then CFrame.lookAt(from, to) else CFrame.new(from)
	self._target.WorldPosition = to - offset.Unit * math.min(0.4, distance / 2)
	self._upright.WorldPosition = from
	self._sound:Update(toolId, firing, heat)
	-- The small flame at the tip: it stands up, or points along the Blowtorch, and is blown back when you move.
	local now = os.clock()
	local burning = pilot and flames and not active and not simple
	self._drag = self._drag:Lerp((self._before - from).Magnitude < 4 and (self._before - from) * 1.5 or Vector3.zero, 0.2)
	self._before = from
	self._pilot:SetOn(burning)
	if burning then
		local size = self._look.Size
		local jet = JET_TOOLS[toolId] == true
		local flicker = math.sin(now * 11) * 0.6 + math.sin(now * 27) * 0.4
		local ahead = if jet then offset.Unit * 0.42 * size * (1 + 0.06 * flicker) else Vector3.new(0, 0.46 * size * (1 + 0.1 * flicker), 0)
		local blown = self._drag
		if blown.Magnitude > 0.08 then
			blown = blown.Unit * 0.08
		end
		self._pilot:Set(from, from + ahead, (if jet then 0.13 else 0.2) * size, if jet then Vector3.zero else blown + Vector3.new(math.sin(now * 5) * 0.03, 0, math.cos(now * 4.3) * 0.03))
	end
	local burn = active and not simple
	if self._stream then
		self._stream:Step(active, from, to, normal, self._look)
	end
	if burn then
		drawTongues(self, from, to, now)
		drawLicks(self, to, normal, now)
	else
		self._touch = 0
		for _, lick in self._licks do
			lick:SetOn(false)
		end
		for _, tongue in self._tongues do
			tongue:SetOn(false)
		end
	end
	self._embers.Enabled = active and normal ~= nil and not simple and self._look.Embers > 0
	self._near.Enabled = (burning or burn)
	if self._near.Enabled then
		self._near.Brightness = self._look.Light * (0.42 + 0.08 * math.noise(now * 9, 2.7))
	end
	self._beam.Enabled = active and simple and not self._stream
	self._light.Enabled = active and not simple and normal ~= nil
	if self._beam.Enabled then
		local tool = ToolConfig.Tools[toolId] or ToolConfig.Tools.Lighter
		local width = tool.BeamWidth * (0.85 + 0.15 * math.sin(os.clock() * 30))
		self._beam.Width0 = width * 0.4
		self._beam.Width1 = width * 1.4
	end
end

function ToolFlame.Hide(self: ToolFlame)
	self._sound:Stop()
	if self._stream then
		self._stream:Step(false, Vector3.zero, Vector3.zAxis, nil, self._look)
	end
	self._pilot:SetOn(false)
	for _, tongue in self._tongues do
		tongue:SetOn(false)
	end
	self._beam.Enabled = false
	self._embers.Enabled = false
	self._near.Enabled = false
	self._touch = 0
	for _, lick in self._licks do
		lick:SetOn(false)
	end
	self._light.Enabled = false
end

function ToolFlame.Destroy(self: ToolFlame)
	self._source:Destroy()
	self._target:Destroy()
	self._upright:Destroy()
	self._pilot:Destroy()
	if self._stream then
		self._stream:Destroy()
	end
	for _, lick in self._licks do
		lick:Destroy()
	end
	for _, tongue in self._tongues do
		tongue:Destroy()
	end
end

return ToolFlame
