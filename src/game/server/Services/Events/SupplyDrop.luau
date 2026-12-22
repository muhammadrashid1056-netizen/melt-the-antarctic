--!strict
-- Elf supply drop: a crate parachutes down beside the zone's ice field. The party races to melt it open; the player
-- who breaks it rolls the loot (a timed melt boost, a zone egg or a pile of the zone's shards). Everyone else who
-- hit it gets a small Meltwater thank-you. If nobody opens it, it despawns when the event's timer ends.
-- Loot that cannot be given (egg limit reached, backpack full) becomes Meltwater instead, so a prize is never lost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoostService = require(script.Parent.Parent.BoostService)
local DataService = require(script.Parent.Parent.DataService)
local IceService = require(script.Parent.Parent.IceService)
local ZoneAccessService = require(script.Parent.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local SupplyDrop = {}

local random = Random.new()
local crate: Part? = nil
local hitBy: { [Player]: boolean } = {}
local opener: Player? = nil

local function meltPerSecond(player: Player): number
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

local function eventFolder(zoneId: number): Folder?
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

-- A random spot on the ground just outside one of the four sides of the zone's field.
local function pickSpot(zoneId: number, size: number): Vector3
	local minBound, maxBound = ZoneService.GetFieldBounds(zoneId)
	local offset = EventConfig.SupplyEdgeOffset
	local side = random:NextInteger(1, 4)
	local x = random:NextNumber(minBound.X, maxBound.X)
	local z = random:NextNumber(minBound.Z, maxBound.Z)
	if side == 1 then
		z = maxBound.Z + offset
	elseif side == 2 then
		z = minBound.Z - offset
	elseif side == 3 then
		x = maxBound.X + offset
	else
		x = minBound.X - offset
	end
	return Vector3.new(x, size / 2, z)
end

local function destroyCrate()
	if crate then
		IceService.UnregisterEventBlock(crate)
		crate:Destroy()
		crate = nil
	end
end

local function rollLoot(ctx: EventTypes.Context, player: Player)
	local zone = ZoneConfig.Get(ctx.ZoneId)
	local blocks = EventConfig.Get(ctx.EventId).RewardBlocks
	local total = 0
	for _, weight in EventConfig.SupplyLoot do
		total += weight
	end
	local pick = random:NextNumber(0, total)
	local kind = "Shards"
	for name, weight in EventConfig.SupplyLoot do
		pick -= weight
		if pick <= 0 then
			kind = name
			break
		end
	end

	if kind == "Boost" then
		ctx.AddBoost(player, EventConfig.SupplyBoostKind, EventConfig.SupplyBoostMultiplier, EventConfig.SupplyBoostSeconds, "Supply drop")
		ctx.Notice(player, `Supply crate: melt power x{EventConfig.SupplyBoostMultiplier} for {EventConfig.SupplyBoostSeconds // 60} minutes!`)
		return
	end
	if kind == "Egg" and ctx.GiveEgg(player, 1) > 0 then
		ctx.Notice(player, "Supply crate: a zone egg! Thaw it at the Thaw Station.")
		return
	end
	if kind == "Shards" then
		local count = EventConfig.ShardsWorth(ctx.ZoneId, blocks)
		local given = ctx.GiveShards(player, count)
		if given > 0 then
			-- A full backpack takes only part of the pile: the rest is paid as Meltwater of the same worth.
			local extra = if given < count then ctx.GiveMeltwater(player, blocks * (count - given) / count) else 0
			ctx.Notice(player, if extra > 0 then `Supply crate: {given} {zone.DropShard} shards and {extra} Meltwater!` else `Supply crate: {given} {zone.DropShard} shards!`)
			return
		end
	end
	-- The prize could not be given (egg limit, full backpack): Meltwater of the same size instead.
	local amount = ctx.GiveMeltwater(player, blocks)
	ctx.Notice(player, `Supply crate: {amount} Meltwater!`)
end

function SupplyDrop.Start(ctx: EventTypes.Context)
	hitBy = {}
	opener = nil
	destroyCrate()
	local folder = eventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

	local strongest = 0
	for _, player in ctx.GetPlayers() do
		if ZoneAccessService.IsUnlocked(player, ctx.ZoneId) then
			strongest = math.max(strongest, meltPerSecond(player))
		end
	end
	local maxHp = math.max(strongest, 1) * EventConfig.SupplyHitSeconds

	local size = EventConfig.SupplyCrateSize
	local landing = pickSpot(ctx.ZoneId, size)
	local startHeight = 90

	local part = Instance.new("Part")
	part.Name = "SupplyCrate"
	part.Anchored = true
	part.Size = Vector3.new(size, size, size)
	part.Position = landing + Vector3.new(0, startHeight, 0)
	part.Material = Enum.Material.WoodPlanks
	part.Color = Color3.fromRGB(200, 60, 60)
	part:SetAttribute("Hp", maxHp)
	part:SetAttribute("MaxHp", maxHp)
	part:SetAttribute("ZoneId", ctx.ZoneId)
	part:SetAttribute("EventBlock", true)

	local chute = Instance.new("Part")
	chute.Name = "Parachute"
	chute.Shape = Enum.PartType.Ball
	chute.Size = Vector3.new(10, 6, 10)
	chute.CFrame = part.CFrame * CFrame.new(0, size / 2 + 6, 0)
	chute.Color = Color3.fromRGB(245, 245, 255)
	chute.Material = Enum.Material.Fabric
	chute.CanCollide = false
	chute.CanQuery = false
	chute.CanTouch = false
	chute.Massless = true
	chute.Anchored = false
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = chute
	weld.Parent = chute
	chute.Parent = part

	part.Parent = folder
	crate = part
	ctx.SetSpot(landing + Vector3.new(0, size / 2, 0))
	for _, player in ctx.GetPlayers() do
		ctx.Notice(player, "An elf supply crate is parachuting in! Melt it open first.")
	end

	local fall = TweenService:Create(part, TweenInfo.new(EventConfig.SupplyFallSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Position = landing })
	fall.Completed:Connect(function()
		if crate ~= part then
			return
		end
		chute:Destroy()
		IceService.RegisterEventBlock(part, ctx.ZoneId, function(player: Player, _dealt: number)
			hitBy[player] = true
			local hp = part:GetAttribute("Hp")
			if opener == nil and type(hp) == "number" and hp <= 0.0001 then
				opener = player
				ctx.Finish("Won", `{player.DisplayName} opened the supply crate!`)
			end
		end)
	end)
	fall:Play()
end

function SupplyDrop.Stop(ctx: EventTypes.Context, _result: string)
	local winner = opener
	destroyCrate()
	if winner and winner.Parent == Players then
		rollLoot(ctx, winner)
	end
	for player in hitBy do
		if player ~= winner and player.Parent == Players then
			local amount = ctx.GiveMeltwater(player, EventConfig.SupplyConsolationBlocks)
			ctx.Notice(player, `Thanks for helping with the crate: +{amount} Meltwater.`)
		end
	end
	hitBy = {}
	opener = nil
end

return SupplyDrop
