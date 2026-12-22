--!strict
-- DebugService: Studio-only test tools behind the on-screen Debug panel (client DebugController). It never runs in a
-- live game: Start() does nothing unless RunService:IsStudio(). One RemoteFunction, DebugCommand(action, arg), returns
-- a short message for the panel. These change the Studio test save only (zones, Meltwater, backpack), and Reset undoes it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local EventService = require(script.Parent.EventService)
local InventoryService = require(script.Parent.InventoryService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local DebugService = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The zone whose field centre is closest (flat) to the player.
local function nearestZone(player: Player): number
	local root = rootOf(player)
	local best, bestDistance = 1, math.huge
	if root then
		for zoneId, zone in ZoneConfig.Zones do
			local offset = Vector3.new(root.Position.X - zone.Origin.X, 0, root.Position.Z - zone.Origin.Z)
			if offset.Magnitude < bestDistance then
				best, bestDistance = zoneId, offset.Magnitude
			end
		end
	end
	return best
end

local function teleportTo(player: Player, position: Vector3)
	local character = player.Character
	if character then
		character:PivotTo(CFrame.new(position))
	end
end

local handlers: { [string]: (Player, unknown) -> string } = {}

-- Unlocks every zone up to N and stands the player on top of that zone's ice.
handlers.Zone = function(player, arg)
	local zoneId = if type(arg) == "number" then math.floor(arg) else 0
	if not ZoneConfig.Zones[zoneId] then
		return "No such zone"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return "Save not loaded yet"
	end
	if (data.HighestZone or 1) < zoneId then
		data.HighestZone = zoneId
		player:SetAttribute("HighestZone", zoneId)
	end
	local zone = ZoneConfig.Get(zoneId)
	teleportTo(player, Vector3.new(zone.Origin.X, 10, zone.Origin.Z))
	return `In {zone.Name} (zones up to {zoneId} unlocked)`
end

handlers.Event = function(player, arg)
	if type(arg) ~= "string" then
		return "Bad event"
	end
	local zoneId = nearestZone(player)
	local ok, why = EventService.StartEvent(arg, zoneId)
	if ok then
		return `Started {arg} in zone {zoneId}`
	end
	return `Could not start {arg} in zone {zoneId}: {why or "unknown"}`
end

handlers.Cancel = function(_player, _arg)
	EventService.Cancel()
	return "Event cancelled"
end

-- Leaves one block in the zone the player is in, so the next melt finishes the zone (and starts its zone event).
handlers.AlmostMelt = function(player, _arg)
	local zoneId = nearestZone(player)
	local ice = ZoneService.GetIceFolder(zoneId)
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	if not ice or not zoneFolder then
		return "Zone not ready"
	end
	local keep: BasePart? = nil
	for _, block in ice:GetChildren() do
		if block:IsA("BasePart") and (not keep or block.Position.Z < keep.Position.Z) then
			keep = block
		end
	end
	if not keep then
		return "Zone is already melted"
	end
	for _, block in ice:GetChildren() do
		if block ~= keep then
			block:Destroy()
		end
	end
	zoneFolder:SetAttribute("BlocksLeft", 1)
	teleportTo(player, keep.Position + Vector3.new(0, 6, -8))
	return "One block left: melt it to finish the zone"
end

handlers.Refreeze = function(player, _arg)
	local zoneId = nearestZone(player)
	ZoneService.Reset(zoneId)
	return `Zone {zoneId} refrozen`
end

handlers.Power = function(player, _arg)
	BoostService.Add(player, "MeltPower", 10, 900, "Debug", "Debug power")
	return "Melt power x10 for 15 minutes"
end

handlers.FillBackpack = function(player, _arg)
	local zoneId = nearestZone(player)
	local added = InventoryService.Add(player, ZoneConfig.Get(zoneId).DropShard, InventoryService.GetSpace(player))
	return `Backpack filled (+{added} shards)`
end

handlers.Reset = function(player, _arg)
	ZoneAccessService.Reset(player)
	CurrencyService.Spend(player, CurrencyService.Get(player))
	InventoryService.TakeAll(player)
	BoostService.RemoveSource("Debug")
	EventService.Cancel()
	teleportTo(player, Vector3.new(0, 6, 0))
	return "Save reset: Zone 1, 0 Meltwater, empty backpack"
end

function DebugService.Start()
	if not RunService:IsStudio() then
		return
	end
	Remotes.Function("DebugCommand").OnServerInvoke = function(player: Player, action: unknown, arg: unknown): string
		if type(action) ~= "string" then
			return "Bad command"
		end
		local handler = handlers[action]
		if not handler then
			return "Unknown command"
		end
		local ok, result = pcall(handler, player, arg)
		return if ok then result else `Error: {result}`
	end
end

return DebugService
