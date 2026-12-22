--!strict
-- Small helpers shared by event modules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostService = require(script.Parent.Parent.BoostService)
local DataService = require(script.Parent.Parent.DataService)
local ZoneAccessService = require(script.Parent.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local EventHelpers = {}

local ZONE_REACH = 160 -- a player counts as "in the zone" within this many studs of its origin (flat)

function EventHelpers.RootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Loaded players standing in the zone who may melt there.
function EventHelpers.PlayersInZone(zoneId: number): { Player }
	local origin = ZoneConfig.Get(zoneId).Origin
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = EventHelpers.RootOf(player)
		if player.Presence == Enum.PlayerPresence.Connected and DataService.IsReady(player) and root and ZoneAccessService.IsUnlocked(player, zoneId) then
			local offset = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
			if offset.Magnitude <= ZONE_REACH then
				table.insert(list, player)
			end
		end
	end
	return list
end

-- Melt damage per second with the current tool, upgrades and boosts.
function EventHelpers.MeltPerSecond(player: Player): number
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return 0
	end
	local toolId = data.Tools.Equipped
	local level = data.Tools.Levels[toolId]
	local tool = ToolConfig.Tools[toolId]
	if not tool or not level then
		return 0
	end
	return ToolConfig.GetDamage(toolId, level)
		* tool.HitsPerSecond
		* UpgradeConfig.GetValue("MeltPower", data.Upgrades.MeltPower)
		* BoostService.GetMultiplier(player, "MeltPower")
end

-- Workspace.Zones.ZoneN.EventBlocks: where meltable event parts live.
function EventHelpers.EventFolder(zoneId: number): Folder?
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	if not zoneFolder then
		return nil
	end
	local existing = zoneFolder:FindFirstChild("EventBlocks")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "EventBlocks"
	folder.Parent = zoneFolder
	return folder
end

return EventHelpers
