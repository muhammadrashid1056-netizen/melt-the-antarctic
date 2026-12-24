--!strict
-- ToolFlame: the flame or beam between a tool's tip and the spot it melts. One object per player shown: your own tool
-- (ToolController) and everyone else's (ToolPoseController). A helper module; it is not started by Main.client.
-- Flame tools throw fire particles that die when they reach the target; the Flamethrower's spread out in a cone. The Solar
-- Lens uses a beam, which grows with its heat. The Plasma Drill and Lava Cannon fire shots (ToolHitEffects) instead.
-- Its sound is ToolSound. Low Performance: a plain thin beam and no particles or light.

local Players = game:GetService("Players")

local ToolConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ToolConfig)
local ToolSound = require(script.Parent.ToolSound)

local ToolFlame = {}
ToolFlame.__index = ToolFlame

local BEAM_TOOLS = { SolarLens = true, PlasmaDrill = true }
-- By tool: degrees of spread and particles a second.
local SPRAYS = { Flamethrower = { Spread = 15, Rate = 130 } } :: { [string]: { Spread: number, Rate: number } }
local FLAME_SPEED = 34 -- studs per second
local FLAME_TEXTURE = "rbxasset://textures/particles/fire_main.dds"

local function build()
	local source = Instance.new("Attachment")
	source.Name = "FlameSource"
	source.Parent = workspace.Terrain
	local target = Instance.new("Attachment")
	target.Name = "FlameTarget"
	target.Parent = workspace.Terrain

	local flame = Instance.new("ParticleEmitter")
	flame.Enabled = false
	flame.Texture = FLAME_TEXTURE
	flame.EmissionDirection = Enum.NormalId.Front
	flame.SpreadAngle = Vector2.new(3, 3)
	flame.Rotation = NumberRange.new(0, 360)
	flame.RotSpeed = NumberRange.new(-120, 120)
	flame.LightEmission = 0.9
	flame.LightInfluence = 0
	flame.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	flame.Rate = 70
	flame.Parent = source

	-- The small flame that always burns at the tip of a flame tool.
	local pilot = Instance.new("ParticleEmitter")
	pilot.Enabled = false
	pilot.Texture = FLAME_TEXTURE
	pilot.EmissionDirection = Enum.NormalId.Top
	pilot.LightEmission = 0.9
	pilot.LightInfluence = 0
	pilot.LockedToPart = true
	pilot.Speed = NumberRange.new(0.8, 1.2)
	pilot.Lifetime = NumberRange.new(0.22, 0.3)
	pilot.Size = NumberSequence.new(0.34, 0.05)
	pilot.Transparency = NumberSequence.new(0.15, 0.8)
	pilot.Rate = 26
	local upright = Instance.new("Attachment")
	upright.Name = "FlamePilot"
	upright.Parent = workspace.Terrain
	pilot.Parent = upright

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

	local light = Instance.new("PointLight")
	light.Enabled = false
	light.Range = 9
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = target

	return setmetatable({ _source = source, _target = target, _upright = upright, _flame = flame, _pilot = pilot, _beam = beam, _light = light, _sound = ToolSound.new(source), _toolId = "" }, ToolFlame)
end

export type ToolFlame = typeof(build())

function ToolFlame.new(): ToolFlame
	return build()
end

local function setTool(self: ToolFlame, toolId: string)
	if self._toolId == toolId then
		return
	end
	self._toolId = toolId
	local tool = ToolConfig.Tools[toolId] or ToolConfig.Tools.Lighter
	local width = tool.BeamWidth
	self._flame.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(tool.FlameColor, 0.55), tool.FlameColor)
	self._flame.Size = NumberSequence.new(0.2 + width * 0.35, 0.8 + width * 2.2)
	local spray = SPRAYS[toolId]
	local spread = if spray then spray.Spread else 3
	self._flame.SpreadAngle = Vector2.new(spread, spread * (if spray then 0.35 else 1))
	self._flame.Rate = if spray then spray.Rate else 70
	self._pilot.Color = ColorSequence.new(tool.FlameColor)
	self._beam.Color = ColorSequence.new(tool.FlameColor, Color3.new(1, 1, 1))
	self._light.Color = tool.FlameColor
	self._light.Brightness = 0.5
end

-- Every frame while the tool is shown. `from` is the tip, `to` where the flame ends. `heat`: 0 to 1, see Util/ToolHeat.
function ToolFlame.Update(self: ToolFlame, toolId: string, from: Vector3, to: Vector3, active: boolean, pilot: boolean, heat: number?)
	setTool(self, toolId)
	local simple = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local beamTool = BEAM_TOOLS[toolId] == true
	local firing = active
	local config = ToolConfig.Tools[toolId]
	if config and (config.Lob or config.Shot) then
		active = false -- the shot itself is the effect
	end
	local offset = to - from
	local distance = math.max(offset.Magnitude, 0.1)
	self._source.WorldCFrame = if distance > 0.2 then CFrame.lookAt(from, to) else CFrame.new(from)
	self._target.WorldPosition = to - offset.Unit * math.min(0.4, distance / 2)
	self._upright.WorldPosition = from
	self._sound:Update(toolId, firing, heat)
	if active and not beamTool then
		self._flame.Speed = NumberRange.new(FLAME_SPEED * 0.9, FLAME_SPEED * 1.1)
		self._flame.Lifetime = NumberRange.new(distance / FLAME_SPEED * 0.85, distance / FLAME_SPEED)
	end
	self._flame.Enabled = active and not beamTool and not simple
	self._pilot.Enabled = pilot and not beamTool and not simple
	self._beam.Enabled = active and (beamTool or simple)
	self._light.Enabled = active and not simple
	if self._beam.Enabled then
		local tool = ToolConfig.Tools[toolId] or ToolConfig.Tools.Lighter
		local width = tool.BeamWidth * (0.85 + 0.15 * math.sin(os.clock() * 30))
		if tool.Heat then
			local hot = heat or 0.5
			width *= 0.5 + 0.9 * hot
			self._beam.Color = ColorSequence.new(tool.FlameColor:Lerp(Color3.new(1, 1, 1), hot * 0.7), Color3.new(1, 1, 1))
			self._light.Brightness = 0.3 + 1.2 * hot
		end
		self._beam.Width0 = width * 0.4
		self._beam.Width1 = width * 1.4
	end
end

function ToolFlame.Hide(self: ToolFlame)
	self._sound:Stop()
	self._flame.Enabled = false
	self._pilot.Enabled = false
	self._beam.Enabled = false
	self._light.Enabled = false
end

function ToolFlame.Destroy(self: ToolFlame)
	self._source:Destroy()
	self._target:Destroy()
	self._upright:Destroy()
end

return ToolFlame
