--!strict
-- ToolSound: the hiss, roar or hum of a tool while it is on, heard from the tool's tip. One per ToolFlame, so your own
-- tool and everyone else's sound the same way. A helper module; it is not started by Main.client.

local SoundConfig = require(game:GetService("ReplicatedStorage").Shared.Config.SoundConfig)
local SoundController = require(script.Parent.SoundController)

local ToolSound = {}
ToolSound.__index = ToolSound

local SILENT = 0.004

local function build(source: Attachment, reach: number?)
	local audio = Instance.new("AudioPlayer")
	audio.Name = "ToolLoop"
	audio.Looping = true
	audio.Volume = 0
	audio.Parent = source
	local emitter = Instance.new("AudioEmitter")
	SoundController.SetReach(emitter, reach or SoundConfig.LoopRange)
	emitter.Parent = source
	local wire = Instance.new("Wire")
	wire.SourceInstance = audio
	wire.TargetInstance = emitter
	wire.Parent = audio
	return setmetatable({ _audio = audio, _toolId = "", _level = 0, _at = os.clock() }, ToolSound)
end

export type ToolSound = typeof(build(Instance.new("Attachment")))

-- `source`: the attachment at the tool's tip. `reach`: studs it is heard, if not as far as every tool.
function ToolSound.new(source: Attachment, reach: number?): ToolSound
	return build(source, reach)
end

-- Every frame while the tool is shown. `heat`: 0 to 1; the pitch rises with it.
function ToolSound.Update(self: ToolSound, toolId: string, active: boolean, heat: number?)
	local now = os.clock()
	local dt = math.min(now - self._at, 0.1)
	self._at = now
	local audio = self._audio
	local loop = SoundConfig.ToolLoops[toolId]
	if toolId ~= self._toolId then
		self._toolId = toolId
		self._level = 0
		audio:Stop()
		if loop then
			audio.Asset = `rbxassetid://{loop.Id}`
			audio.LoopRegion = NumberRange.new(loop.From, loop.To)
			audio.PlaybackRegion = NumberRange.new(loop.From, loop.To)
		end
	end
	if not loop or (not active and self._level == 0) then
		return
	end
	self._level += ((if active then 1 else 0) - self._level) * (1 - math.exp(-SoundConfig.LoopFade * dt))
	if not active and self._level < SILENT then
		self:Stop()
		return
	end
	audio.Volume = math.min(loop.Volume * self._level * SoundController.GetSfxVolume(), 3)
	audio.PlaybackSpeed = loop.Pitch * (if loop.Rise then 1 + loop.Rise * (heat or 0) else 0.9 + 0.35 * (heat or 0.3))
	if not audio.IsPlaying then
		audio.TimePosition = loop.From
		audio:Play()
	end
end

function ToolSound.Stop(self: ToolSound)
	if self._level > 0 then
		self._level = 0
		self._audio.Volume = 0
		self._audio:Stop()
	end
end

return ToolSound
