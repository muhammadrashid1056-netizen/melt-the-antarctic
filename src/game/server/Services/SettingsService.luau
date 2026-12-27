--!strict
-- SettingsService: the player's saved settings (data.Settings) and the SetSetting remote.
--   Music and Sfx: volume 0 to 1 in steps of 0.1. Performance: "Auto" (the game turns Low Performance on if the frame rate is
--   poor), "On" or "Off". Camera and Vibration: see SettingsConfig. Replicated on Player.SettingsData as attributes for the client.
-- Remote function SetSetting(key, value) -> ok. The server checks the key and the value; nothing else is accepted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.Shared.Config.SettingsConfig)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)

local SettingsService = {}

local lastSetAt: { [Player]: number } = {}

local function publish(player: Player)
	local data = DataService.GetData(player)
	if not data then
		return
	end
	local folder = player:FindFirstChild("SettingsData")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "SettingsData"
		folder.Parent = player
	end
	for key, value in data.Settings do
		(folder :: Folder):SetAttribute(key, value)
	end
end

local function onSet(player: Player, key: unknown, value: unknown): boolean
	if type(key) ~= "string" then
		return false
	end
	local now = os.clock()
	if lastSetAt[player] and now - lastSetAt[player] < SettingsConfig.ChangeCooldown then
		return false
	end
	lastSetAt[player] = now
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	local clean = SettingsConfig.Clean(key, value)
	if not data or clean == nil then
		return false
	end
	data.Settings[key] = clean
	publish(player)
	return true
end

function SettingsService.Start()
	Remotes.Function("SetSetting").OnServerInvoke = onSet
	DataService.OnPlayerReady(function(player: Player, data)
		-- An edited or old save: keep only valid values.
		for key in SettingsConfig.Defaults do
			local clean = SettingsConfig.Clean(key, data.Settings[key])
			data.Settings[key] = if clean ~= nil then clean else SettingsConfig.Defaults[key]
		end
		publish(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSetAt[player] = nil
	end)
end

return SettingsService
