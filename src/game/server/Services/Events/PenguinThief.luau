--!strict
-- Penguin Thief: a penguin steals EventConfig.ThiefFraction of the top shard carrier's backpack (never Meltwater;
-- it skips empty backpacks, so the event only starts when somebody in the zone carries shards) and runs round a ring
-- outside the zone's ice field, away from the nearest player. Whoever gets within ThiefCatchRange takes the shards
-- back (the victim) and a catch bonus on top (the catcher), CatchMultiplier times in total for a victim who catches
-- their own thief. If it escapes, the victim still gets the shards back unchanged.
-- Shards that no longer fit the backpack are paid as Meltwater instead, so nothing is ever lost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CurrencyService = require(script.Parent.Parent.CurrencyService)
local DataService = require(script.Parent.Parent.DataService)
local InventoryService = require(script.Parent.Parent.InventoryService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local PenguinThief = {}


local penguin: Part? = nil
local loop: RBXScriptConnection? = nil
local victim: Player? = nil
local stolen: { [string]: number } = {}
local catcher: Player? = nil

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function playersInZone(zoneId: number): { Player }
	local origin = flat(ZoneConfig.Get(zoneId).Origin)
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if player.Presence == Enum.PlayerPresence.Connected and DataService.IsReady(player) and root then
			if (flat(root.Position) - origin).Magnitude <= ZoneConfig.GetReach(zoneId) and ZoneConfig.IsAtLevel(zoneId, root.Position.Y) then
				table.insert(list, player)
			end
		end
	end
	return list
end

local function topCarrier(zoneId: number): Player?
	local best: Player? = nil
	local bestCount = EventConfig.ThiefMinCarried - 1
	for _, player in playersInZone(zoneId) do
		local count = InventoryService.GetCount(player)
		if count > bestCount then
			best, bestCount = player, count
		end
	end
	return best
end

-- Gives shards back; whatever does not fit is paid in Meltwater at the zone's sell value.
local function returnShards(player: Player, shards: { [string]: number }, multiplier: number, zoneId: number): (number, number)
	local sellMultiplier = ZoneConfig.Get(zoneId).SellMultiplier
	local given, converted = 0, 0
	for shardId, count in shards do
		local wanted = count * multiplier
		local added = InventoryService.Add(player, shardId, wanted)
		given += added
		local rest = wanted - added
		if rest > 0 then
			local meltwater = math.floor(ShardConfig.GetSellValue(shardId, sellMultiplier) * rest)
			if meltwater > 0 then
				CurrencyService.Add(player, meltwater)
				converted += meltwater
			end
		end
	end
	return given, converted
end

-- Ring around the field (a rectangle), parameterised by distance t along its perimeter.
local function boxPoint(t: number, minB: Vector3, maxB: Vector3, offset: number): Vector3
	local x0, x1 = minB.X - offset, maxB.X + offset
	local z0, z1 = minB.Z - offset, maxB.Z + offset
	local w, h = x1 - x0, z1 - z0
	local perimeter = 2 * (w + h)
	t %= perimeter
	if t < w then
		return Vector3.new(x0 + t, 0, z0)
	elseif t < w + h then
		return Vector3.new(x1, 0, z0 + (t - w))
	elseif t < 2 * w + h then
		return Vector3.new(x1 - (t - w - h), 0, z1)
	end
	return Vector3.new(x0, 0, z1 - (t - 2 * w - h))
end

-- The same, kept clear of the walls around a basin.
local function ringPoint(zoneId: number, t: number, minB: Vector3, maxB: Vector3, offset: number): Vector3
	return ZoneService.KeepOpen(zoneId, boxPoint(t, minB, maxB, offset))
end

local function stopLoop()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	if penguin then
		penguin:Destroy()
		penguin = nil
	end
end

local function buildPenguin(): Part
	local body = Instance.new("Part")
	body.Name = "PenguinThief"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(3.4, 4.4, 3.4)
	body.Color = Color3.fromRGB(25, 30, 40)
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false

	local function piece(name: string, size: Vector3, offset: Vector3, color: Color3, shape: Enum.PartType)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = body.CFrame * CFrame.new(offset)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = p
		weld.Parent = p
		p.Parent = body
	end
	piece("Belly", Vector3.new(2.4, 3.2, 1.6), Vector3.new(0, -0.3, -0.9), Color3.fromRGB(245, 245, 250), Enum.PartType.Ball)
	piece("Beak", Vector3.new(0.7, 0.5, 1.2), Vector3.new(0, 0.9, -1.8), Color3.fromRGB(255, 170, 40), Enum.PartType.Block)
	return body
end

local function eventPlayerName(player: Player): string
	return player.DisplayName
end

function PenguinThief.CanStart(zoneId: number): boolean
	return topCarrier(zoneId) ~= nil
end

function PenguinThief.Start(ctx: EventTypes.Context)
	stopLoop()
	catcher = nil
	stolen = {}
	local target = topCarrier(ctx.ZoneId)
	if not target then
		error("nobody carries shards")
	end
	victim = target
	stolen = InventoryService.TakeFraction(target, EventConfig.ThiefFraction)
	local count = 0
	for _, amount in stolen do
		count += amount
	end

	local minB, maxB = ZoneService.GetFieldBounds(ctx.ZoneId)
	local offset = EventConfig.ThiefRingOffset
	local perimeter = 2 * ((maxB.X - minB.X + 2 * offset) + (maxB.Z - minB.Z + 2 * offset))

	-- Start on the ring about StartDistance studs from the victim, so it is not caught at once.
	local victimRoot = rootOf(target)
	local startT, bestDistance = 0, math.huge
	for step = 0, 63 do
		local t = perimeter * step / 64
		local point = ringPoint(ctx.ZoneId, t, minB, maxB, offset)
		local distance = if victimRoot then math.abs((flat(victimRoot.Position) - flat(point)).Magnitude - EventConfig.ThiefStartDistance) else 0
		if distance < bestDistance then
			startT, bestDistance = t, distance
		end
	end

	local body = buildPenguin()
	local groundY = 2.2
	local t = startT
	local direction = 1
	body.CFrame = CFrame.new(ringPoint(ctx.ZoneId, t, minB, maxB, offset) + Vector3.new(0, groundY, 0))
	body.Parent = workspace
	penguin = body

	for _, player in ctx.GetPlayers() do
		if player == target then
			ctx.Notice(player, `A penguin stole {count} of your shards! Catch it for double!`)
		else
			ctx.Notice(player, `A penguin stole {count} shards from {eventPlayerName(target)}! Catch it!`)
		end
	end

	local sinceSpot = 0
	local grace = EventConfig.ThiefGraceSeconds
	loop = RunService.Heartbeat:Connect(function(dt: number)
		local part = penguin
		if not part or catcher then
			return
		end
		local here = flat(part.Position)

		-- Run away from the nearest player: pick the ring direction that leads away from them.
		local nearest: Player? = nil
		local nearestDistance = math.huge
		for _, player in ctx.GetPlayers() do
			local root = rootOf(player)
			if root then
				local distance = (flat(root.Position) - here).Magnitude
				if distance < nearestDistance then
					nearest, nearestDistance = player, distance
				end
			end
		end
		grace -= dt
		if nearest and grace <= 0 and nearestDistance <= EventConfig.ThiefCatchRange then
			catcher = nearest
			ctx.Finish("Won", `{eventPlayerName(nearest)} caught the penguin!`)
			return
		end
		if nearest then
			local root = rootOf(nearest)
			if root then
				local away = here - flat(root.Position)
				local ahead = ringPoint(ctx.ZoneId, t + 1, minB, maxB, offset) - ringPoint(ctx.ZoneId, t, minB, maxB, offset)
				local wanted = if away:Dot(ahead) >= 0 then 1 else -1
				-- Only turn round when the player is close, so it does not jitter on the far side of the ring.
				if wanted ~= direction and nearestDistance < 40 then
					direction = wanted
				end
			end
		end
		t += direction * EventConfig.ThiefSpeed * dt
		local position = ringPoint(ctx.ZoneId, t, minB, maxB, offset)
		local look = ringPoint(ctx.ZoneId, t + direction, minB, maxB, offset) - position
		part.CFrame = CFrame.lookAt(position + Vector3.new(0, groundY, 0), position + Vector3.new(0, groundY, 0) + look)

		sinceSpot += dt
		if sinceSpot >= 0.4 then
			sinceSpot = 0
			ctx.SetSpot(position + Vector3.new(0, groundY + 3, 0))
		end
	end)
	ctx.SetSpot(body.Position + Vector3.new(0, 3, 0))
end

function PenguinThief.Stop(ctx: EventTypes.Context, _result: string)
	stopLoop()
	local owner = victim
	local grabber = catcher
	local loot = stolen
	victim, catcher, stolen = nil, nil, {}

	-- The victim always gets the shards back. The catcher (who may be the victim) gets the rest of the multiplier
	-- on top, so catching it pays CatchMultiplier times the stolen shards in total when you catch your own thief.
	if owner and owner.Parent == Players then
		local given, converted = returnShards(owner, loot, 1, ctx.ZoneId)
		local extra = if converted > 0 then ` (+{converted} Meltwater for what did not fit)` else ""
		if grabber == owner then
			ctx.Notice(owner, `You caught the penguin! Your {given} shards are back.{extra}`)
		elseif grabber then
			ctx.Notice(owner, `{eventPlayerName(grabber)} caught the penguin. Your {given} shards are back.{extra}`)
		else
			ctx.Notice(owner, `The penguin got away but dropped your {given} shards.{extra}`)
		end
	end
	if grabber and grabber.Parent == Players then
		local given, converted = returnShards(grabber, loot, EventConfig.ThiefCatchMultiplier - 1, ctx.ZoneId)
		local extra = if converted > 0 then ` (+{converted} Meltwater for what did not fit)` else ""
		ctx.Notice(grabber, `Catch bonus: {given} more shards!{extra}`)
	end
end

return PenguinThief
