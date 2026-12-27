--!strict
-- HapticController: your phone or controller shakes with your own weapon, each in its own way (Config/HapticConfig).
-- Nothing with mouse and keyboard, or with the setting Vibration = "Off".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HapticConfig = require(ReplicatedStorage.Shared.Config.HapticConfig)

local HapticController = {}

local player = Players.LocalPlayer
local shots: { [string]: HapticEffect } = {}
local blast: HapticEffect? = nil
local blastUntil, blastStrength = 0, 0
local loop: HapticEffect? = nil
local loopKey = ""

local function isOn(): boolean
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		return false
	end
	local settings = player:FindFirstChild("SettingsData")
	return not (settings and settings:GetAttribute("Vibration") == "Off")
end

local function make(name: string, keys: { { number } }, looped: boolean): HapticEffect
	local effect = Instance.new("HapticEffect")
	effect.Name = "Haptic" .. name
	effect.Type = Enum.HapticEffectType.Custom
	effect.Looped = looped
	local curve = {}
	for _, key in keys do
		table.insert(curve, FloatCurveKey.new(key[1], math.clamp(key[2], 0, 1), Enum.KeyInterpolationMode.Linear))
	end
	effect:SetWaveformKeys(curve)
	effect.Parent = workspace
	return effect
end

-- One of HapticConfig.Shots.
function HapticController.Play(name: string)
	local keys = HapticConfig.Shots[name]
	if not keys or not isOn() then
		return
	end
	local effect = shots[name] or make(name, keys, false)
	shots[name] = effect
	effect:Play()
end

-- One of your blasts goes off: `studs` as in CameraController.Shake. A weak one never cuts off a strong one.
function HapticController.Blast(studs: number, seconds: number)
	local strength = math.clamp(studs * HapticConfig.Blast, 0, 1)
	local now = os.clock()
	if strength < 0.04 or (now < blastUntil and strength < blastStrength) or not isOn() then
		return
	end
	blastUntil, blastStrength = now + seconds * 0.6, strength
	if blast then
		blast:Destroy()
	end
	blast = make("Blast", { { 0, strength }, { seconds * 300, strength * 0.55 }, { seconds * 1000, 0 } }, false);
	(blast :: HapticEffect):Play()
end

-- Every frame: the weapon that is at work, or nil. `share`: its heat or charge, 0 to 1.
function HapticController.Hold(toolId: string?, share: number)
	local config = if toolId and isOn() then HapticConfig.Loops[toolId] else nil
	local step = math.round(math.clamp(share, 0, 1) * HapticConfig.LoopSteps)
	local key = if config then `{toolId}{step}` else ""
	if key == loopKey then
		return
	end
	loopKey = key
	if loop then
		loop:Stop()
		loop:Destroy()
		loop = nil
	end
	if config then
		local strength = config.From + (config.To - config.From) * step / HapticConfig.LoopSteps
		local effect = make("Loop", { { 0, strength }, { config.Beat / 2, strength * 0.45 }, { config.Beat, strength } }, true)
		loop = effect
		effect:Play()
	end
end

return HapticController
