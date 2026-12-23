--!strict
-- ZoneEventService: what happens when a zone made of blocks reaches 100% melted. Terrain zones end in FinaleService.
--
-- At 100% it runs the zone's event (EventConfig.ZoneEventOrder: a Yeti abduction or a creature thaw, alternating
-- per zone; one that is not built or cannot start is skipped), cancelling any random event that is running. When the
-- event ends (or none can run) it waits the zone's ResetDelay, clears leftover drops, refreezes the field from its
-- template, and lifts anyone standing inside the field on top of the new ice so nobody is stuck in a block.
-- It also counts the blocks each player melts this round, so the Yeti can take the top melter.
--
-- Remote: Announce(text, duration, kind) server -> clients, a banner for everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local EventService = require(script.Parent.EventService)
local IceService = require(script.Parent.IceService)
local ShardService = require(script.Parent.ShardService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local ZoneEventService = {}

local resetting: { [number]: boolean } = {}
local roundMelted: { [number]: { [Player]: number } } = {} -- blocks broken this round, per zone and player
local nextEventIndex: { [number]: number } = {}
local announceRemote: RemoteEvent

local function announce(text: string, duration: number, kind: string)
	announceRemote:FireAllClients(text, duration, kind)
end

-- Anyone whose feet are inside the field's box is moved on top of the snow or ice under them.
local function liftPlayersOutOfField(zoneId: number)
	local min, max = ZoneService.GetFieldBounds(zoneId)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local p = root.Position
			local inside = p.X >= min.X and p.X <= max.X and p.Z >= min.Z and p.Z <= max.Z and p.Y < max.Y + 2
			if inside then
				local top = ZoneService.GetSurfaceHeight(zoneId, p)
				character:PivotTo(CFrame.new(p.X, top + 4, p.Z) * root.CFrame.Rotation)
			end
		end
	end
end

-- The next zone event for this zone that is built and can start, in the configured order.
local function pickZoneEvent(zoneId: number): string?
	local order = EventConfig.ZoneEventOrder
	local start = nextEventIndex[zoneId] or 1
	for offset = 0, #order - 1 do
		local index = (start - 1 + offset) % #order + 1
		local eventId = order[index]
		if EventService.CanRun(eventId, zoneId) then
			nextEventIndex[zoneId] = index % #order + 1
			return eventId
		end
	end
	return nil
end

local function onZoneMelted(zoneId: number)
	if resetting[zoneId] or ZoneService.GetField(zoneId) then
		return
	end
	resetting[zoneId] = true
	local zone = ZoneConfig.Get(zoneId)

	local eventId = pickZoneEvent(zoneId)
	if eventId then
		if EventService.IsBusy() then
			EventService.Cancel() -- a random event gives way to the zone event
		end
		local def = EventConfig.Get(eventId)
		announce(`{zone.Name} is fully melted! {def.Goal}`, 6, "Celebrate")
		local ok = EventService.StartEvent(eventId, zoneId)
		if ok then
			-- Wait for it to end (its own timer ends it), with a safety margin.
			local waited = 0
			local limit = ZoneConfig.GetEventSeconds(def.BaseSeconds, ZoneService.GetPartySize()) + 30
			while EventService.GetCurrentId() == eventId and waited < limit do
				task.wait(0.5)
				waited += 0.5
			end
		end
		announce(`{zone.Name} refreezes in {zone.ResetDelay} seconds.`, zone.ResetDelay, "Info")
	else
		announce(`{zone.Name} is fully melted! It refreezes in {zone.ResetDelay} seconds.`, zone.ResetDelay, "Celebrate")
	end
	task.wait(zone.ResetDelay)

	ShardService.ClearZone(zoneId)
	ZoneService.Reset(zoneId)
	roundMelted[zoneId] = nil
	liftPlayersOutOfField(zoneId)
	announce(`{zone.Name} has refrozen!`, 3, "Info")

	resetting[zoneId] = nil
end

-- Public API ----------------------------------------------------------------

function ZoneEventService.IsResetting(zoneId: number): boolean
	return resetting[zoneId] == true or ZoneService.IsFinishing(zoneId)
end

-- Freezes a zone again now (a player's Refreeze, the Debug panel).
function ZoneEventService.Refreeze(zoneId: number)
	ShardService.ClearZone(zoneId)
	ZoneService.Reset(zoneId)
	roundMelted[zoneId] = nil
	liftPlayersOutOfField(zoneId)
end

-- The player who broke the most blocks in this zone since it last refroze (nil if nobody did).
function ZoneEventService.GetTopMelter(zoneId: number): Player?
	local best: Player? = nil
	local bestCount = 0
	for player, count in roundMelted[zoneId] or {} do
		if player.Parent == Players and count > bestCount then
			best, bestCount = player, count
		end
	end
	return best
end

function ZoneEventService.Start()
	announceRemote = Remotes.Event("Announce")
	IceService.OnBlockBroken(function(player: Player, broken: IceService.BrokenBlock)
		local counts = roundMelted[broken.ZoneId]
		if not counts then
			counts = {}
			roundMelted[broken.ZoneId] = counts
		end
		counts[player] = (counts[player] or 0) + 1
	end)
	IceService.OnZoneMelted(onZoneMelted)
end

return ZoneEventService
