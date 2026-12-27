--!strict
-- GrenadeService: the Thermite grenade (GrenadeConfig).
--
-- Remotes:
--   BuyGrenade()                RemoteFunction -> ok, message. Spends Meltwater, needs the unlock zone.
--   ThrowGrenade(position)      RemoteFunction -> ok, message. position is where the client aims (a Vector3).
--   GrenadeBlast(position, thrower)  RemoteEvent, server -> all clients: play the throw and blast effect.
-- Replicated as attributes on the Folder Player.GadgetData: ThermiteOwned (bool), ThermiteReadyAt (server time).
--
-- The server checks everything: type and finiteness of the position, range from the thrower, cooldown, ownership
-- and that the landing zone is unlocked. The blast hurts every block of that zone within the radius by a fraction
-- of its max HP, through IceService.DamageBlock, so drops and stats work like any other break.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local GrenadeConfig = require(ReplicatedStorage.Shared.Config.GrenadeConfig)
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local GrenadeService = {}

local readyAt: { [Player]: number } = {} -- workspace:GetServerTimeNow() when the next throw is allowed
local lastBuy: { [Player]: number } = {}
local blastEvent: RemoteEvent

-- A Player holds at most 1024 bytes of attributes in total, so this system uses its own Folder.
local function gadgetInfo(player: Player): Folder
	local existing = player:FindFirstChild("GadgetData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "GadgetData"
	folder.Parent = player
	return folder
end

local function readyData(player: Player): PlayerData?
	return if DataService.IsReady(player) then DataService.GetData(player) else nil
end

local function publish(player: Player, data: PlayerData)
	local info = gadgetInfo(player)
	info:SetAttribute("ThermiteOwned", data.Gadgets[GrenadeConfig.Id] == true)
	info:SetAttribute("ThermiteReadyAt", readyAt[player] or 0)
end

local function onBuy(player: Player): (boolean, string?)
	local now = os.clock()
	if (lastBuy[player] or 0) + GrenadeConfig.ActionCooldown > now then
		return false, "Too fast"
	end
	lastBuy[player] = now
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if data.Gadgets[GrenadeConfig.Id] then
		return false, "Already owned"
	end
	if ZoneAccessService.GetHighestZone(player) < GrenadeConfig.UnlockZone then
		return false, `Reach Zone {GrenadeConfig.UnlockZone} first`
	end
	if not CurrencyService.Spend(player, GrenadeConfig.Price) then
		return false, "Not enough Meltwater"
	end
	data.Gadgets[GrenadeConfig.Id] = true
	publish(player, data)
	task.spawn(DataService.SaveNow, player)
	return true, nil
end

-- The zone whose field (plus the blast radius) contains the point, or nil.
local function zoneAt(position: Vector3): number?
	for zoneId in ZoneConfig.Zones do
		local min, max = ZoneService.GetFieldBounds(zoneId)
		local margin = GrenadeConfig.BlastRadius
		if position.X >= min.X - margin and position.X <= max.X + margin and position.Z >= min.Z - margin and position.Z <= max.Z + margin then
			return zoneId
		end
	end
	return nil
end

-- The grenade lands: a crater in terrain, or a hit on every block around.
local function land(player: Player, zoneId: number, position: Vector3)
	if not player.Parent then
		return
	end
	local radius = GrenadeConfig.BlastRadius
	if ZoneService.GetField(zoneId) then
		local crater = GrenadeConfig.CraterRadius
		IceService.RemoveFieldShare(player, zoneId, position, crater, function(spot: Vector3): number
			local out = (spot - position).Magnitude / crater
			if out > 1 then
				return 0
			end
			local slope = math.clamp((out - GrenadeConfig.CraterFloor) / (1 - GrenadeConfig.CraterFloor), 0, 1)
			return 1 + (GrenadeConfig.CraterRim - 1) * slope
		end)
		return
	end
	local ice = ZoneService.GetIceFolder(zoneId)
	if not ice then
		return
	end
	for _, block in ice:GetChildren() do
		if block:IsA("BasePart") then
			local dx, dz = block.Position.X - position.X, block.Position.Z - position.Z
			if dx * dx + dz * dz <= radius * radius then
				local maxHp = (block:GetAttribute("MaxHp") :: number?) or 0
				IceService.DamageBlock(player, block, maxHp * GrenadeConfig.DamageFraction)
			end
		end
	end
end

local function onThrow(player: Player, target: unknown): (boolean, string?)
	if typeof(target) ~= "Vector3" then
		return false, "Bad target"
	end
	local position = target :: Vector3
	if position.X ~= position.X or position.Y ~= position.Y or position.Z ~= position.Z or position.Magnitude > 1e5 then
		return false, "Bad target"
	end
	local data = readyData(player)
	if not data or player.Presence ~= Enum.PlayerPresence.Connected then
		return false, "Still loading"
	end
	if not data.Gadgets[GrenadeConfig.Id] then
		return false, "You don't own Thermite"
	end
	local now = workspace:GetServerTimeNow()
	if (readyAt[player] or 0) > now then
		return false, "Not ready"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false, "You can't throw right now"
	end
	local flat = Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
	if flat.Magnitude > GrenadeConfig.MaxThrowRange + GrenadeConfig.RangeLeeway then
		return false, "Too far"
	end
	local zoneId = zoneAt(position)
	if not zoneId or not ZoneAccessService.IsUnlocked(player, zoneId) then
		return false, "Throw it at the ice"
	end
	local ice = ZoneService.GetIceFolder(zoneId)
	local field = ZoneService.GetField(zoneId)
	if not ice and not field then
		return false, "Throw it at the ice"
	end

	readyAt[player] = now + ToolWait.Get(player, GrenadeConfig.Cooldown)
	publish(player, data)
	blastEvent:FireAllClients(position, player)
	task.delay(GrenadeConfig.FlightSeconds, land, player, zoneId, position)
	return true, nil
end

-- Shows a change made to the player's gadgets (DebugService).
function GrenadeService.Publish(player: Player)
	local data = readyData(player)
	if data then
		publish(player, data)
	end
end

function GrenadeService.Start()
	blastEvent = Remotes.Event("GrenadeBlast")
	Remotes.Function("BuyGrenade").OnServerInvoke = onBuy
	Remotes.Function("ThrowGrenade").OnServerInvoke = onThrow

	DataService.OnPlayerReady(function(player, data)
		publish(player, data)
	end)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		lastBuy[player] = nil
	end)
end

return GrenadeService
