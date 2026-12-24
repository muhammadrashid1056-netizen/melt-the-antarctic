--!strict
-- Elf supply drop: a crate parachutes down beside the zone's ice field. It cannot be melted: the party races to it and
-- the first player to hold the "Open" prompt (ProximityPrompt, hold E or press and hold on touch) rolls the loot (a timed
-- melt boost, a zone egg or a pile of the zone's shards). Everyone else in the zone near the crate gets a small Meltwater
-- thank-you. If nobody opens it, it despawns when the event's timer ends.
-- Loot that cannot be given (egg limit reached, backpack full) becomes Meltwater instead, so a prize is never lost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ZoneAccessService = require(script.Parent.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventHelpers = require(script.Parent.EventHelpers)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local SupplyDrop = {}

local random = Random.new()
local crate: Part? = nil
local opener: Player? = nil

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
	return ZoneService.KeepOpen(zoneId, Vector3.new(x, size / 2, z))
end

local function destroyCrate()
	if crate then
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
	opener = nil
	destroyCrate()
	local folder = EventHelpers.EventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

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
		ctx.Notice(player, "An elf supply crate is parachuting in! Run to it and open it first.")
	end

	local fall = TweenService:Create(part, TweenInfo.new(EventConfig.SupplyFallSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Position = landing })
	fall.Completed:Connect(function()
		if crate ~= part then
			return
		end
		chute:Destroy()
		-- Only now can it be opened. The prompt checks the distance; the server checks who may open it.
		local openPrompt = Instance.new("ProximityPrompt")
		openPrompt.ActionText = "Open"
		openPrompt.ObjectText = "Supply crate"
		openPrompt.HoldDuration = EventConfig.SupplyOpenSeconds
		openPrompt.MaxActivationDistance = EventConfig.SupplyOpenDistance
		openPrompt.RequiresLineOfSight = false
		openPrompt.Parent = part
		prompt = openPrompt
		openPrompt.Triggered:Connect(function(player: Player)
			if opener ~= nil or crate ~= part or not ZoneAccessService.IsUnlocked(player, ctx.ZoneId) then
				return
			end
			opener = player
			openPrompt.Enabled = false
			ctx.Finish("Won", `{player.DisplayName} opened the supply crate!`)
		end)
	end)
	fall:Play()
end

function SupplyDrop.Stop(ctx: EventTypes.Context, _result: string)
	local winner = opener
	local at = if crate then crate.Position else nil
	destroyCrate()
	if winner and winner.Parent == Players then
		rollLoot(ctx, winner)
		-- A thank-you for the others in the zone who were close enough to help.
		if at then
			for _, player in EventHelpers.PlayersInZone(ctx.ZoneId) do
				local root = EventHelpers.RootOf(player)
				if player ~= winner and root and (root.Position - at).Magnitude <= EventConfig.SupplyThanksRange then
					local amount = ctx.GiveMeltwater(player, EventConfig.SupplyConsolationBlocks)
					ctx.Notice(player, `Thanks for helping with the crate: +{amount} Meltwater.`)
				end
			end
		end
	end
	opener = nil
end

return SupplyDrop
