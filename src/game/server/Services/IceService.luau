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
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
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

-- A checked shot of a weapon that fires something (ToolConfig.IsShot).
export type Shot = {
	Player: Player,
	Tool: ToolConfig.Tool,
	Form: number,
	Field: MeltField.MeltField?, -- where it is aimed at, if that is ice of a zone
	Eye: Vector3,
	Point: Vector3,
	Air: boolean, -- there is nothing at the point: it flies on
	Struck: { [BasePart]: boolean }, -- event blocks it has hit
	Radius: number,
	Damage: number,
}

local IceService = {}

local lastHitAt: { [Player]: number } = {}
local readyClocks: { [Player]: { [string]: number } } = {} -- last hit per weapon with a cooldown, "" for all others
local lastShownAt: { [Player]: number } = {}
local bores: { [Player]: { Saved: number, At: number } } = {} -- seconds of free boring (MeltConfig.Bore) a player had left, and when
local heats: { [Player]: ToolHeat.State } = {} -- of weapons that overheat
local meltShown: UnreliableRemoteEvent
local shotHandler: ((Shot) -> ())? = nil -- ShotService
local toolHitHandler: ((Player, Vector3, MeltField.MeltField?) -> ())? = nil -- StormRingService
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

-- Returns false if the weapon is too hot to work.
local function heatUp(player: Player, tool: ToolConfig.Tool, form: number, now: number): boolean
	local overheat = tool.Overheat
	if not overheat or ToolWait.IsOff(player) then
		return true
	end
	local state = heats[player]
	if not state then
		state = ToolHeat.new()
		heats[player] = state
	end
	return ToolHeat.Hit(state, overheat, form, now)
end

-- Seconds a projectile's hits come before the server's own projectile gets there: the player's started a ping earlier.
-- `place`: where it goes.
function IceService.GetLead(player: Player, place: Vector3): number
	local _, field = fieldAt(place, 10)
	local cutting = if field and field.OnHit then ToolConfig.CutSeconds else 0
	return math.clamp(player:GetNetworkPing(), 0, ToolConfig.MostPing) + ToolConfig.ShowSeconds + cutting
end

-- May this weapon hit again? One with a cooldown has its own clock, which goes on while another weapon is used.
local function isReady(player: Player, tool: ToolConfig.Tool, now: number): boolean
	local clock = if tool.Cooldown then tool.Id else ""
	local clocks = readyClocks[player]
	if not clocks then
		clocks = {}
		readyClocks[player] = clocks
	end
	local interval = 1 / tool.HitsPerSecond
	if tool.Cooldown then
		interval = ToolWait.Get(player, interval)
	end
	local last = clocks[clock]
	if last and now - last < math.max(interval * ToolConfig.FireRateLeeway, interval - 0.3) then
		return false
	end
	clocks[clock] = now
	return true
end

-- Spends the shot if the weapon is ready.
local function trigger(player: Player, tool: ToolConfig.Tool, form: number): boolean
	local now = os.clock()
	if not isReady(player, tool, now) or not heatUp(player, tool, form, now) then
		return false
	end
	lastHitAt[player] = now
	return true
end

-- `air`: there is no ice at the point. Every weapon may be used anywhere; what it melts is decided here and in ShotService.
local function onMeltPoint(player: Player, target: unknown, inAir: unknown)
	-- Never trust remote arguments. A NaN fails every comparison.
	if typeof(target) ~= "Vector3" or not ((target :: Vector3).Magnitude < 1e5) then
		return
	end
	local point = target :: Vector3
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return
	end
	-- The same tool and fire rate checks as for a block.
	local toolId = data.Tools.Equipped
	local toolLevel = data.Tools.Levels[toolId]
	local tool = ToolConfig.Tools[toolId]
	if not tool or not toolLevel or tool.Comet or tool.Fall or player:GetAttribute("ToolOut") == toolId then
		return -- the Sunfall Staff has a way of its own (SunfallService)
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local form = ToolConfig.GetForm(toolLevel)
	local brush = MeltConfig.GetBrush(toolId, form)
	local damage = getDamage(player, data, toolId) * brush.Power
	local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
	local way = point - eye
	local most = tool.Range + ToolConfig.RangeLeeway * 2
	local air = inAir == true
	if way.Magnitude > most then
		if not ToolConfig.IsShot(tool) and not air then
			return
		end
		point, air = eye + way.Unit * most, true
	end
	local zoneId, field = fieldAt(point, 1)
	if ToolConfig.IsShot(tool) then
		if zoneId and not air then
			ZoneAccessService.CanMelt(player, zoneId) -- tells them if it is locked; the shot flies, but breaks nothing there
		end
		if shotHandler and trigger(player, tool, form) then
			showMelt(player, point, not air)
			shotHandler({ Player = player, Tool = tool, Form = form, Field = field, Eye = eye, Point = point, Air = air, Struck = {}, Radius = brush.Radius, Damage = damage })
		end
		return
	end
	if air then
		-- A flame in the air: only for the others to see.
		if not tool.Swing and trigger(player, tool, form) then
			showMelt(player, point, false)
		end
		return
	end
	if not zoneId or not field or not ZoneAccessService.CanMelt(player, zoneId) then
		return
	end
	if ToolConfig.GetReach(root.Position, point) > tool.Range + ToolConfig.RangeLeeway or not trigger(player, tool, form) then
		return
	end
	showMelt(player, point, true)
	local removed = field:Hit(MeltConfig.GetStroke(brush, eye, point), damage)
	if breakIce(player, zoneId, field, removed) and toolHitHandler then
		toolHitHandler(player, point, field)
	end
	if tool.Swing then
		ZoneService.ShowNow(zoneId)
	end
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
	if not tool or not toolLevel or tool.Comet or ToolConfig.IsShot(tool) or player:GetAttribute("ToolOut") == toolId then
		return -- shots always come through MeltPoint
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

	local now = os.clock()
	if not isReady(player, tool, now) or not heatUp(player, tool, ToolConfig.GetForm(toolLevel), now) then
		return
	end
	lastHitAt[player] = now
	showMelt(player, part.Position, true)

	local origin, center = root.Position, part.Position
	local damage = getDamage(player, data, toolId)
	if eventBlock then
		-- No splash or pierce: only the event block takes the hit. Reports the HP actually removed.
		local dealt = math.min(damage, hp)
		part:SetAttribute("Hp", hp - dealt)
		eventBlock.OnDamage(player, dealt)
		if toolHitHandler then
			toolHitHandler(player, part.Position, nil)
		end
		return
	end
	applyDamage(player, part, zoneId, damage)
	if tool.SplashRadius and tool.SplashFactor then
		splash(player, zoneId, center, part, damage * tool.SplashFactor, tool.SplashRadius)
	end
	if tool.PierceLength and tool.PierceFactor then
		pierce(player, zoneId, origin, center, part, damage * tool.PierceFactor, tool.PierceLength, part.Size.X / 2)
	end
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
	local removed = field:Hit(MeltConfig.GetStroke(brush, point, point), damage * brush.Power)
	return breakIce(player, zoneId, field, removed)
end

-- Seconds of free boring this player has left.
local function getSaved(player: Player): number
	local now = os.clock()
	local bore = bores[player]
	if not bore then
		bore = { Saved = MeltConfig.Bore.Saved, At = now }
		bores[player] = bore
	end
	bore.Saved = math.min(bore.Saved + now - bore.At, MeltConfig.Bore.Saved)
	bore.At = now
	return bore.Saved
end

-- Whether a player may bore a tunnel this long (studs of ice) without any power of its own.
function IceService.CanBore(player: Player, zoneId: number, length: number, radius: number): boolean
	local field = ZoneService.GetField(zoneId)
	if not field or field.CellsLeft <= 0 then
		return false
	end
	local cells = math.max(length / MeltConfig.Cell, 1) * math.pi * (radius / MeltConfig.Cell + MeltConfig.Swell) ^ 2
	-- With some left over, or the tunnel would get narrow at the end.
	return (getSaved(player) - MeltConfig.Bore.Saved * 0.25) * field.HpTotal / MeltConfig.Bore.Seconds >= cells * field.HpLeft / field.CellsLeft
end

-- HP one hit of this player's tool takes, with everything that makes it stronger (ThrowService).
function IceService.GetToolDamage(player: Player, toolId: string): number
	local data = DataService.IsReady(player) and DataService.GetData(player)
	return if data and data.Tools.Levels[toolId] then getDamage(player, data, toolId) else 0
end

-- Breaks the ice along a line with up to `damage` HP, in the zones the player may melt. The caller has checked everything else.
-- `near`: if there is no ice right there, it goes to the nearest that holds what stands there. `quiet`: this
-- sets off nothing else (OnToolHit). `core`: it flies through, and a tunnel of this radius opens all along (MeltConfig.Bore).
-- Returns the HP that went, without what was free.
function IceService.StrikePath(player: Player, from: Vector3, to: Vector3, radius: number, damage: number, near: boolean?, quiet: boolean?, core: number?): number
	if (damage <= 0 and not core) or damage ~= damage or not DataService.IsReady(player) then
		return 0
	end
	-- Either end: on its way out of the ice the last wall counts too.
	local zoneId, field = fieldAt(to, radius)
	if not field then
		zoneId, field = fieldAt(from, radius)
	end
	if not field then
		zoneId, field = fieldAt((from + to) / 2, radius)
	end
	if not zoneId or not field or not ZoneAccessService.IsUnlocked(player, zoneId) or ZoneService.IsFinishing(zoneId) then
		return 0
	end
	local rate = field.HpTotal / MeltConfig.Bore.Seconds
	local saved = if core then getSaved(player) else 0
	if core then
		-- When little is left the tunnel gets narrower, rather than stopping halfway.
		core *= MeltConfig.Bore.Narrow + (1 - MeltConfig.Bore.Narrow) * math.min(saved / MeltConfig.Bore.Saved * 2.5, 1)
	end
	local removed, free = field:Hit({ From = from, To = to, FromRadius = radius, ToRadius = radius }, math.max(damage, 0), not near, core, if core then saved * rate else nil)
	if free > 0 then
		bores[player].Saved -= free / rate
	end
	if breakIce(player, zoneId, field, removed) and not quiet and toolHitHandler then
		toolHitHandler(player, removed.Position, field)
	end
	ZoneService.ShowNow(zoneId)
	return removed.Hp - free
end

-- The same for event blocks near a line, each once per `struck` table.
function IceService.StrikeEventBlocks(player: Player, from: Vector3, to: Vector3, radius: number, damage: number, struck: { [BasePart]: boolean })
	for block, event in eventBlocks do
		local left = block:GetAttribute("Hp")
		if not struck[block] and type(left) == "number" and left > 0 and ZoneAccessService.IsUnlocked(player, event.ZoneId) then
			local way = to - from
			local along = if way.Magnitude > 0.01 then math.clamp((block.Position - from):Dot(way) / way:Dot(way), 0, 1) else 0
			if distanceToBlock(from + way * along, block) <= radius then
				struck[block] = true
				local dealt = math.min(damage, left)
				block:SetAttribute("Hp", left - dealt)
				event.OnDamage(player, dealt)
			end
		end
	end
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

-- handler(shot) runs for each allowed shot of a weapon that fires something (ShotService).
function IceService.OnShot(handler: (Shot) -> ())
	shotHandler = handler
end

-- handler(player, place, field) runs whenever a player's weapon has melted something. No field: an event block.
function IceService.OnToolHit(handler: (Player, Vector3, MeltField.MeltField?) -> ())
	toolHitHandler = handler
end

-- Could this weapon fire now? Spends nothing.
function IceService.CanShoot(player: Player, tool: ToolConfig.Tool): boolean
	local clocks = readyClocks[player]
	local last = clocks and clocks[if tool.Cooldown then tool.Id else ""]
	return not last or os.clock() - last >= ToolWait.Get(player, 1 / tool.HitsPerSecond) - 0.5
end

-- Fires the weapon in the player's hand at a place that the caller has checked, however far away. False if it isn't ready.
function IceService.Shoot(player: Player, tool: ToolConfig.Tool, point: Vector3): boolean
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local level = data and data.Tools.Levels[tool.Id]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not data or not level or data.Tools.Equipped ~= tool.Id or not root or not root:IsA("BasePart") or not shotHandler then
		return false
	end
	local form = ToolConfig.GetForm(level)
	local brush = MeltConfig.GetBrush(tool.Id, form)
	local zoneId, field = fieldAt(point, 1)
	if zoneId then
		ZoneAccessService.CanMelt(player, zoneId) -- tells them if it is locked; it falls, but breaks nothing there
	end
	if not trigger(player, tool, form) then
		return false
	end
	shotHandler({
		Player = player,
		Tool = tool,
		Form = form,
		Field = field,
		Eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0),
		Point = point,
		Air = false,
		Struck = {},
		Radius = brush.Radius,
		Damage = getDamage(player, data, tool.Id) * brush.Power,
	})
	return true
end

-- A player melts with something that isn't checked here (the comet).
function IceService.NoteHit(player: Player)
	lastHitAt[player] = os.clock()
end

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
	Remotes.Event("MeltPoint").OnServerEvent:Connect(onMeltPoint)

	task.spawn(settleLoop)

	Players.PlayerRemoving:Connect(function(player)
		lastHitAt[player] = nil
		lastShownAt[player] = nil
		heats[player] = nil
		bores[player] = nil
		readyClocks[player] = nil
		partBlocks[player] = nil
	end)
end

return IceService
