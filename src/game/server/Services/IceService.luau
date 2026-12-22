--!strict
-- IceService: the server side of melting.
--
-- Clients fire Remotes.MeltBlock(block) while they hold their tool on a block. The server checks
-- every hit (player ready, real ice, tool owned, in range, not faster than the tool's fire rate),
-- applies damage to the block's Hp attribute and breaks the block at 0. Each zone folder's
-- BlocksLeft and MeltPercent attributes are the shared melt bar; they replicate to every client.
--
-- Clients play effects by watching the Hp attribute and the block being removed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

export type BrokenBlock = {
	ZoneId: number,
	Position: Vector3,
	MaxHp: number,
	Snow: boolean, -- a soft snow block (fewer shards, see ZoneConfig.SnowShardFactor)
}

local IceService = {}

local lastHitAt: { [Player]: number } = {}
local brokenCallbacks: { (Player, BrokenBlock) -> () } = {}
local zoneMeltedCallbacks: { (number) -> () } = {}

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

	local damage = ToolConfig.GetDamage(toolId, toolLevel) * UpgradeConfig.GetValue("MeltPower", data.Upgrades.MeltPower) * BoostService.GetMultiplier(player, "MeltPower")
	if eventBlock then
		-- No splash or pierce: only the event block takes the hit. Reports the HP actually removed.
		local dealt = math.min(damage, hp)
		part:SetAttribute("Hp", hp - dealt)
		eventBlock.OnDamage(player, dealt)
		return
	end
	local center = part.Position
	applyDamage(player, part, zoneId, damage)
	if tool.SplashRadius and tool.SplashFactor then
		splash(player, zoneId, center, part, damage * tool.SplashFactor, tool.SplashRadius)
	end
	if tool.PierceLength and tool.PierceFactor then
		pierce(player, zoneId, root.Position, center, part, damage * tool.PierceFactor, tool.PierceLength, part.Size.X / 2)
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

-- callback(zoneId) runs when a zone reaches 100%. Used by the zone reset/event.
function IceService.OnZoneMelted(callback: (number) -> ())
	table.insert(zoneMeltedCallbacks, callback)
end

function IceService.Start()
	Remotes.Event("MeltBlock").OnServerEvent:Connect(onMeltBlock)

	Players.PlayerRemoving:Connect(function(player)
		lastHitAt[player] = nil
	end)
end

return IceService
