--!strict
-- Player settings (saved in data.Settings). Clean() is the one place that decides what a valid value is, used by the server
-- when a setting changes or a save loads.

local SettingsConfig = {}

SettingsConfig.Defaults = {
	Music = 0.7,
	Sfx = 1,
	Performance = "Auto", -- "Auto", "On" or "Off": Low Performance mode
	Camera = "First", -- "First" or "Third" person view
	Vibration = "On", -- "On" or "Off": phones and controllers shake (HapticController)
} :: { [string]: number | string }

SettingsConfig.PerformanceChoices = { "Auto", "On", "Off" }
SettingsConfig.CameraChoices = { "First", "Third" }
SettingsConfig.VibrationChoices = { "On", "Off" }
SettingsConfig.VolumeStep = 0.1
SettingsConfig.ChangeCooldown = 0.05 -- seconds between changes (a held button repeats quickly, but not hundreds a second)

-- Returns the cleaned value, or nil if the key or value is not valid.
function SettingsConfig.Clean(key: string, value: unknown): (number | string)?
	if key == "Music" or key == "Sfx" then
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		local stepped = math.floor(math.clamp(value, 0, 1) / SettingsConfig.VolumeStep + 0.5) * SettingsConfig.VolumeStep
		return math.floor(stepped * 100 + 0.5) / 100
	elseif key == "Performance" then
		if type(value) == "string" and table.find(SettingsConfig.PerformanceChoices, value) then
			return value
		end
		return nil
	elseif key == "Vibration" then
		if type(value) == "string" and table.find(SettingsConfig.VibrationChoices, value) then
			return value
		end
		return nil
	elseif key == "Camera" then
		if type(value) == "string" and table.find(SettingsConfig.CameraChoices, value) then
			return value
		end
		return nil
	end
	return nil
end

return SettingsConfig
