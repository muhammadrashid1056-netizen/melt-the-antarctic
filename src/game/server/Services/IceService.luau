--!strict
-- IceService: the server side of melting.
--
-- Clients fire Remotes.MeltBlock(block) while they hold their tool on a block. The server checks
-- every hit (player ready, real ice, tool owned, in range, not faster than the tool's fire rate),
-- applies damage to the block's Hp attribute and breaks the block at 0. Each zone folder's
-- BlocksLeft and MeltPercent attributes are the shared melt bar; they replicate to every client.
--
-- Clients play effects by watching the Hp attribute and the block being removed.
--
-- Zones made of terrain (ZoneService.GetField) use Remotes.MeltPoint(position) instead, with the same checks. What a
-- hit removes is paid by OnFieldMelted; every block's worth of HP a player removes also counts as a broken block.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ToolHeat = require(ReplicatedStorage.Shared.Util.ToolHeat)
local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local MeltField = require(script.Parent.Parent.MeltField)
local Remotes = require(script.Parent.Parent.Remotes)

export type BrokenBlock = {
	ZoneId: number,
	Position: Vector3,
	MaxHp: number,
	Snow: boolean, -- a soft snow block (fewer shards, see ZoneConfig.SnowShardFactor)
	Field: boolean?, -- a block's worth of a terrain field: counts for stats, but OnFieldMelted pays for it
}

export type FieldMelt = {
	ZoneId: number,
	Position: Vector3,
	Share: number, -- share (0 to 1) of the whole structure's HP that this removed
}

local IceService = {}

local lastHitAt: { [Player]: number } = {}
local lastShownAt: { [Player]: number } = {}
local heats: { [Player]: ToolHeat.State } = {} -- of tools that get hotter on one spot
local meltShown: UnreliableRemoteEvent
local shotStopped: UnreliableRemoteEvent
local brokenCallbacks: { (Player, BrokenBlock) -> () } = {}
local zoneMeltedCallbacks: { (number) -> () } = {}
local fieldMeltedCallbacks: { (Player, FieldMelt) -> () } = {}
local partBlocks: { [Player]: { [number]: number } } = {} -- melted share of the next block equivalent, per zone

-- Event blocks (Golden Glacier): a part outside the zone's ice field that tools can melt. The event keeps its Hp
-- and MaxHp attributes (the client fades it like ice) and is told about every hit through onDamage.
type EventBlock = { ZoneId: number, OnDamage: (Player, number) -> () }
local eventBlocks: { [BasePart]: EventBlock } = {}

-- Distance from a point to the nearest point on a block (0 if inside it).
local function distanceToBlock(point: Vector3, block: BasePart): number
	local localPoint = block.CFrame:PointToObjectSpace(point)
	local half = block.Size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

-- Returns the block's zone id if it is a live ice block in a zone's current field.
local function getZoneOfBlock(block: BasePart): number?
	local zoneId = block:GetAttribute("ZoneId")
	if type(zoneId) ~= "number" then
		return nil
	end
	local ice = ZoneService.GetIceFolder(zoneId)
	if not ice or block.Parent ~= ice then
		return nil
	end
	return zoneId
end

local function updateMeltBar(zoneId: number)
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	local ice = ZoneService.GetIceFolder(zoneId)
	if not zoneFolder or not ice then
		return
	end
	local total = zoneFolder:GetAttribute("BlocksTotal")
	local left = #ice:GetChildren()
	zoneFolder:SetAttribute("BlocksLeft", left)
	if type(total) == "number" and total > 0 then
		local percent = math.floor((total - left) / total * 1000 + 0.5) / 10 -- one decimal place
		zoneFolder:SetAttribute("MeltPercent", percent)
		if left == 0 then
			for _, callback in zoneMeltedCallbacks do
				task.spawn(callback, zoneId)
			end
		end
	end
end

local function breakBlock(player: Player, block: BasePart, zoneId: number)
	local broken: BrokenBlock = {
		ZoneId = zoneId,
		Position = block.Position,
		MaxHp = (block:GetAttribute("MaxHp") :: number?) or 0,
		Snow = block:GetAttribute("Snow") == true,
	}
	-- Hp 0 replicates before the removal, so clients can tell a break from streaming out.
	block:SetAttribute("Hp", 0)
	block:Destroy()

	local data = DataService.GetData(player)
	if data then
		data.Stats.BlocksMelted += 1
	end

	updateMeltBar(zoneId)
	for _, callback in brokenCallbacks do
		task.spawn(callback, player, broken)
	end
end

-- Damages one live block of a zone for a player and breaks it at 0 HP. Range, fire rate and zone access are
-- the caller's job. Returns true if the block took damage.
local function applyDamage(player: Player, block: BasePart, zoneId: number, damage: number): boolean
	local hp = block:GetAttribute("Hp")
	if type(hp) ~= "number" or hp <= 0 then
		return false
	end
	local newHp = math.max(hp - damage, 0)
	if newHp <= 0 then
		breakBlock(player, block, zoneId)
	else
		block:SetAttribute("Hp", newHp)
	end
	return true
end

-- Tools with a SplashRadius also hit the other blocks of the zone whose centre is within that many studs of the
-- hit block's centre, for damage * SplashFactor. Done on the server only, from the hit that was already checked.
local function splash(player: Player, zoneId: number, center: Vector3, source: BasePart, damage: number, radius: number)
	local ice = ZoneService.GetIceFolder(zoneId)
	if not ice then
		return
	end
	local radiusSquared = radius * radius
	for _, other in ice:GetChildren() do
		if other ~= source and other:IsA("BasePart") then
			local offset = other.Position - center
			if offset:Dot(offset) <= radiusSquared then
				applyDamage(player, other, zoneId, damage)
			end
		end
	end
end

-- Tools with a PierceLength also hit the blocks of the zone in a straight line behind the hit block, seen from the
-- character (flat, ignoring height): a block counts if its centre is past the hit block's centre, within
-- PierceLength studs of it along that line, and no more than half a block width off the line.
local function pierce(player: Player, zoneId: number, origin: Vector3, center: Vector3, source: BasePart, damage: number, length: number, halfWidth: number)
	local ice = ZoneService.GetIceFolder(zoneId)
	local flat = Vector3.new(center.X - origin.X, 0, center.Z - origin.Z)
	if not ice or flat.Magnitude < 0.01 then
		return
	end
	local direction = flat.Unit
	for _, other in ice:GetChildren() do
		if other ~= source and other:IsA("BasePart") then
			local offset = other.Position - center
			local along = offset.X * direction.X + offset.Z * direction.Z
			if along > 0 and along <= length then
				local sideways = math.abs(offset.X * direction.Z - offset.Z * direction.X)
				if sideways <= halfWidth then
					applyDamage(player, other, zoneId, damage)
				end
			end
		end
	end
end

-- Pays and counts what a player removed from a terrain field. Returns true if anything went.
local function recordField(player: Player, zoneId: number, field: MeltField.MeltField, removed: MeltField.Removed): boolean
	local hp = removed.Hp
	if hp <= 0 then
		return false
	end
	ZoneService.PublishField(zoneId)

	local melt: FieldMelt = {
		ZoneId = zoneId,
		Position = removed.Position,
		Share = hp / field.HpTotal,
	}
	for _, callback in fieldMeltedCallbacks do
		task.spawn(callback, player, melt)
	end

	local perBlock = field.HpTotal / field.Config.Blocks
	local parts = partBlocks[player]
	if not parts then
		parts = {}
		partBlocks[player] = parts
	end
	local progress = (parts[zoneId] or 0) + hp / perBlock
	local whole = math.floor(progress)
	parts[zoneId] = progress - whole
	if whole > 0 then
		local data = DataService.GetData(player)
		if data then
			data.Stats.BlocksMelted += whole
		end
		local broken: BrokenBlock = { ZoneId = zoneId, Position = removed.Position, MaxHp = perBlock, Snow = false, Field = true }
		for _ = 1, whole do
			for _, callback in brokenCallbacks do
				task.spawn(callback, player, broken)
			end
		end
	end

	if field.CellsLeft <= 0 then
		for _, callback in zoneMeltedCallbacks do
			task.spawn(callback, zoneId)
		end
	end
	return true
end

-- The player who last broke something in a zone is paid for what comes down because of it.
local lastBreaker: { [number]: Player } = {}

local function breakIce(player: Player, zoneId: number, field: MeltField.MeltField, removed: MeltField.Removed): boolean
	if removed.Hp > 0 then
		lastBreaker[zoneId] = player
	end
	return recordField(player, zoneId, field, removed)
end

local function settleLoop()
	while true do
		task.wait(MeltConfig.SettleSeconds)
		for zoneId in MeltConfig.Fields do
			local field = ZoneService.GetField(zoneId)
			if field and field.Unsettled and not ZoneService.IsFinishing(zoneId) and (field.Config.SplitX or not ZoneService.IsThawed(zoneId)) then
				local player = lastBreaker[zoneId]
				local shell = ZoneService.GetShell(zoneId)
				local gone = if shell then shell:TakeLoose() else {}
				for _, fallen in field:Settle() do
					table.insert(gone, fallen)
				end
				for _, fallen in gone do
					if player and player.Parent == Players then
						recordField(player, zoneId, field, fallen)
					else
						ZoneService.PublishField(zoneId)
					end
				end
			end
		end
	end
end

-- The terrain field a point belongs to (or is within `margin` studs of).
local function fieldAt(point: Vector3, margin: number): (number?, MeltField.MeltField?)
	for zoneId in MeltConfig.Fields do
		local field = ZoneService.GetField(zoneId)
		if field then
			local low, high = field.Low, field.High
			if
				point.X >= low.X - margin
				and point.X <= high.X + margin
				and point.Y >= low.Y - margin
				and point.Y <= high.Y + margin
				and point.Z >= low.Z - margin
				and point.Z <= high.Z + margin
			then
				return zoneId, field
			end
		end
	end
	return nil, nil
end

-- Tells everyone else where a player melts, so they see the arm, flame and steam (ToolPoseController). Effects only.
local function showMelt(player: Player, point: Vector3, ice: boolean)
	local now = os.clock()
	if now - (lastShownAt[player] or 0) < ViewConfig.ShowMeltEvery then
		return
	end
	lastShownAt[player] = now
	for _, other in Players:GetPlayers() do
		if other ~= player then
			meltShown:FireClient(other, player, point, ice)
		end
	end
end

local function getDamage(player: Player, data: DataConfig.PlayerData, toolId: string): number
	return ToolConfig.GetDamage(toolId, data.Tools.Levels[toolId]) * UpgradeConfig.GetValue("MeltPower", data.Upgrades.MeltPower) * BoostService.GetMultiplier(player, "MeltPower")
end

local function heatUp(player: Player, toolId: string, spot: Vector3, now: number): number
	local state = heats[player]
	if not state then
		state = ToolHeat.new()
		heats[player] = state
	end
	return ToolHeat.GetPower(toolId, ToolHeat.Hit(state, toolId, spot, now))
end

-- Runs `hit` now, or for a lobbed shot when it lands (if the player is still here).
local function whenItLands(player: Player, tool: ToolConfig.Tool, from: Vector3, to: Vector3, hit: () -> ())
	if not tool.Lob then
		hit()
		return
	end
	task.delay(ToolConfig.GetFlightSeconds(tool.Lob, from, to), function()
		if player.Parent then
			hit()
		end
	end)
end

-- A shot that flies through the ice in an arc (ToolConfig.Shot): breaks what it passes, step by step, until its damage is
-- used up, it reaches the ground or its time is over.
local SHOT_STEP = 0.1 -- seconds
local SHOT_EARLY = 4 -- studs before the spot aimed at, where the hole starts
local function fly(player: Player, zoneId: number, field: MeltField.MeltField, shot: ToolConfig.Shot, eye: Vector3, point: Vector3, radius: number, damage: number)
	local velocity = ToolConfig.GetShotVelocity(shot, eye, point)
	local flown = math.max((point - eye).Magnitude - SHOT_EARLY, 0) / shot.Speed
	if flown > 0 then
		task.wait(flown)
	end
	local before = ToolConfig.GetShotPlace(shot, eye, velocity, flown)
	local left = damage
	local first = true -- aimed at a crag: the ice that holds it
	while flown < shot.Seconds and before.Y > field.Low.Y and player.Parent do
		flown += task.wait(SHOT_STEP)
		local place = ToolConfig.GetShotPlace(shot, eye, velocity, flown)
		local removed = field:Hit({ From = before, To = place, FromRadius = radius, ToRadius = radius }, left, not first)
		first = false
		breakIce(player, zoneId, field, removed)
		left -= removed.Hp
		before = place
		if left < damage * 0.01 then
			shotStopped:FireAllClients(player, place)
			return
		end
	end
end

local function onMeltPoint(player: Player, target: unknown)
	-- Never trust remote arguments. A NaN fails every comparison, so fieldAt rejects it.
	if typeof(target) ~= "Vector3" then
		return
	end
	local point = target :: Vector3
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return
	end
	local zoneId, field = fieldAt(point, 1)
	if not zoneId or not field or not ZoneAccessService.CanMelt(player, zoneId) then
		return
	end

	-- The same tool, fire rate and range checks as for a block.
	local toolId = data.Tools.Equipped
	local toolLevel = data.Tools.Levels[toolId]
	local tool = ToolConfig.Tools[toolId]
	if not tool or not toolLevel then
		return
	end
	local now = os.clock()
	local last = lastHitAt[player]
	if last and now - last < (1 / tool.HitsPerSecond) * ToolConfig.FireRateLeeway then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if ToolConfig.GetReach(root.Position, point) > tool.Range + ToolConfig.RangeLeeway then
		return
	end
	lastHitAt[player] = now

	local brush = MeltConfig.GetBrush(toolId)
	local damage = getDamage(player, data, toolId)
	local heat = heatUp(player, toolId, point, now)
	local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
	showMelt(player, point, true)
	if tool.Shot then
		task.spawn(fly, player, zoneId, field, tool.Shot, eye, point, brush.Radius, damage * brush.Power * heat)
		return
	end
	whenItLands(player, tool, eye, point, function()
		breakIce(player, zoneId, field, field:Hit(MeltConfig.GetStroke(brush, eye, point), damage * brush.Power * heat))
	end)
end

local function onMeltBlock(player: Player, block: unknown)
	-- Never trust remote arguments: check the type first.
	if typeof(block) ~= "Instance" or not (block :: Instance):IsA("BasePart") then
		return
	end
	local part = block :: BasePart

	if not DataService.IsReady(player) then
		return
	end
	local data = DataService.GetData(player)
	if not data then
		return
	end

	local eventBlock = eventBlocks[part]
	local zoneId = if eventBlock then eventBlock.ZoneId else getZoneOfBlock(part)
	if not zoneId then
		return
	end
	local hp = part:GetAttribute("Hp")
	if type(hp) ~= "number" or hp <= 0 then
		return
	end
	if not ZoneAccessService.CanMelt(player, zoneId) then
		return
	end

	-- The equipped tool must be one the player owns.
	local toolId = data.Tools.Equipped
	local toolLevel = data.Tools.Levels[toolId]
	local tool = ToolConfig.Tools[toolId]
	if not tool or not toolLevel then
		return
	end

	-- Fire rate.
	local now = os.clock()
	local minInterval = (1 / tool.HitsPerSecond) * ToolConfig.FireRateLeeway
	local last = lastHitAt[player]
	if last and now - last < minInterval then
		return
	end

	-- Range, measured from the character to the block's nearest face.
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if distanceToBlock(root.Position, part) > tool.Range + ToolConfig.RangeLeeway then
		return
	end

	lastHitAt[player] = now
	showMelt(player, part.Position, true)

	local origin, center = root.Position, part.Position
	local damage = getDamage(player, data, toolId) * heatUp(player, toolId, center, now)
	whenItLands(player, tool, origin, center, function()
		if eventBlock then
			-- No splash or pierce: only the event block takes the hit. Reports the HP actually removed.
			local left = part:GetAttribute("Hp")
			if eventBlocks[part] == eventBlock and type(left) == "number" and left > 0 then
				local dealt = math.min(damage, left)
				part:SetAttribute("Hp", left - dealt)
				eventBlock.OnDamage(player, dealt)
			end
			return
		end
		if part.Parent then
			applyDamage(player, part, zoneId, damage)
		end
		if tool.SplashRadius and tool.SplashFactor then
			splash(player, zoneId, center, part, damage * tool.SplashFactor, tool.SplashRadius)
		end
		if tool.PierceLength and tool.PierceFactor then
			pierce(player, zoneId, origin, center, part, damage * tool.PierceFactor, tool.PierceLength, part.Size.X / 2)
		end
	end)
end

-- Damages a live ice block for a player without a tool hit (pets use this). The caller has already checked
-- range; we check that the block is real, alive and in a zone the player has unlocked (silently, no banner).
-- Returns true if the block took damage. A block that reaches 0 breaks and counts for the player exactly
-- like a tool kill: stats, melt bar and drops.
function IceService.DamageBlock(player: Player, block: BasePart, damage: number): boolean
	if damage <= 0 or damage ~= damage or not DataService.IsReady(player) then
		return false
	end
	local zoneId = getZoneOfBlock(block)
	if not zoneId or not ZoneAccessService.IsUnlocked(player, zoneId) then
		return false
	end
	return applyDamage(player, block, zoneId, damage)
end

-- The same for a zone that is a terrain field: a hit at a point (pets). The caller has already checked range.
function IceService.DamageField(player: Player, zoneId: number, point: Vector3, brush: MeltConfig.Brush, damage: number): boolean
	local field = ZoneService.GetField(zoneId)
	if not field or damage <= 0 or damage ~= damage or not DataService.IsReady(player) or not ZoneAccessService.IsUnlocked(player, zoneId) then
		return false
	end
	return breakIce(player, zoneId, field, field:Hit(MeltConfig.GetStroke(brush, point, point), damage * brush.Power))
end

-- Takes a share of the starting ice from every cell within `radius` that passes `test` (vehicles, grenades).
function IceService.RemoveFieldShare(player: Player, zoneId: number, center: Vector3, radius: number, test: (Vector3) -> boolean | number): boolean
	local field = ZoneService.GetField(zoneId)
	if not field or not DataService.IsReady(player) or not ZoneAccessService.IsUnlocked(player, zoneId) then
		return false
	end
	return breakIce(player, zoneId, field, field:RemoveShare(center, radius, test))
end

-- Pays a player for terrain that melted by itself (FinaleService), like their own hit.
function IceService.PayField(player: Player, zoneId: number, removed: MeltField.Removed)
	local field = ZoneService.GetField(zoneId)
	if field then
		recordField(player, zoneId, field, removed)
	end
end

-- os.clock of a player's last accepted tool hit, 0 before the first.
function IceService.GetLastHitAt(player: Player): number
	return lastHitAt[player] or 0
end

-- Public API ----------------------------------------------------------------

-- Makes `block` meltable by tools. It must be a BasePart with attributes Hp and MaxHp and the attribute
-- EventBlock = true (the client only targets parts that have it or sit in an Ice folder).
function IceService.RegisterEventBlock(block: BasePart, zoneId: number, onDamage: (Player, number) -> ())
	eventBlocks[block] = { ZoneId = zoneId, OnDamage = onDamage }
end

function IceService.UnregisterEventBlock(block: BasePart)
	eventBlocks[block] = nil
end

-- callback(player, block) runs after a player breaks a block. ShardService uses this for drops.
function IceService.OnBlockBroken(callback: (Player, BrokenBlock) -> ())
	table.insert(brokenCallbacks, callback)
end

-- callback(player, melt) runs after a player melts some of a terrain field. ShardService uses this for drops.
function IceService.OnFieldMelted(callback: (Player, FieldMelt) -> ())
	table.insert(fieldMeltedCallbacks, callback)
end

-- callback(zoneId) runs when a zone reaches 100%. Used by the zone reset/event (a terrain zone ends in FinaleService).
function IceService.OnZoneMelted(callback: (number) -> ())
	table.insert(zoneMeltedCallbacks, callback)
end

function IceService.Start()
	Remotes.Event("MeltBlock").OnServerEvent:Connect(onMeltBlock)
	meltShown = Remotes.Unreliable("MeltShown")
	shotStopped = Remotes.Unreliable("ShotStopped") -- (player, where): a shot got stuck in the ice, for effects
	Remotes.Event("MeltPoint").OnServerEvent:Connect(onMeltPoint)

	task.spawn(settleLoop)

	Players.PlayerRemoving:Connect(function(player)
		lastHitAt[player] = nil
		lastShownAt[player] = nil
		heats[player] = nil
		partBlocks[player] = nil
	end)
end

return IceService
