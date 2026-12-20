--!strict
-- ZoneEventService: what happens when a zone reaches 100% melted.
--
-- Placeholder for the zone event (milestone 7: the frozen find thaws out). For now it announces the
-- melt, waits the zone's ResetDelay, clears leftover drops, refreezes the field from its template,
-- and lifts anyone standing inside the field on top of the new ice so nobody is stuck in a block.
--
-- Remote: Announce(text, duration, kind) server -> clients, a banner for everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local IceService = require(script.Parent.IceService)
local ShardService = require(script.Parent.ShardService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local ZoneEventService = {}

local resetting: { [number]: boolean } = {}
local announceRemote: RemoteEvent

local function announce(text: string, duration: number, kind: string)
	announceRemote:FireAllClients(text, duration, kind)
end

-- Anyone whose feet are inside the field's box is moved on top of the ice.
local function liftPlayersOutOfField(zoneId: number)
	local min, max = ZoneService.GetFieldBounds(zoneId)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local p = root.Position
			local inside = p.X >= min.X and p.X <= max.X and p.Z >= min.Z and p.Z <= max.Z and p.Y < max.Y + 2
			if inside then
				character:PivotTo(CFrame.new(p.X, max.Y + 4, p.Z) * root.CFrame.Rotation)
			end
		end
	end
end

local function onZoneMelted(zoneId: number)
	if resetting[zoneId] then
		return
	end
	resetting[zoneId] = true
	local zone = ZoneConfig.Get(zoneId)

	announce(`{zone.Name} is fully melted! It refreezes in {zone.ResetDelay} seconds.`, zone.ResetDelay, "Celebrate")
	task.wait(zone.ResetDelay)

	ShardService.ClearZone(zoneId)
	ZoneService.Reset(zoneId)
	liftPlayersOutOfField(zoneId)
	announce(`{zone.Name} has refrozen!`, 3, "Info")

	resetting[zoneId] = nil
end

-- Public API ----------------------------------------------------------------

function ZoneEventService.IsResetting(zoneId: number): boolean
	return resetting[zoneId] == true
end

function ZoneEventService.Start()
	announceRemote = Remotes.Event("Announce")
	IceService.OnZoneMelted(onZoneMelted)
end

return ZoneEventService
