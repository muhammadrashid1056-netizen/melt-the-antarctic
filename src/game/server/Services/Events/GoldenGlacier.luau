--!strict
-- Golden Glacier: a giant golden block beside the far edge of the zone's ice field. The party melts it with
-- their tools before the timer runs out. Its HP is the party's own melt damage for EventConfig.GoldenFightSeconds, so
-- it is a fair fight at any tool level and grows with the party. The Meltwater pool (EventConfig RewardBlocks, in
-- blocks worth of the zone) is split by damage share; a part-melted block pays that fraction of the pool, so
-- helpers always earn something and nothing is lost on a timeout.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostService = require(script.Parent.Parent.BoostService)
local DataService = require(script.Parent.Parent.DataService)
local IceService = require(script.Parent.Parent.IceService)
local ZoneAccessService = require(script.Parent.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)

local GoldenGlacier = {}

local block: Part? = nil
local damageBy: { [Player]: number } = {}

-- Melt damage per second of a player with their current tool, upgrades and boosts.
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

local function destroyBlock()
	if block then
		IceService.UnregisterEventBlock(block)
		block:Destroy()
		block = nil
	end
end

function GoldenGlacier.Start(ctx: EventTypes.Context)
	damageBy = {}
	destroyBlock()
	local folder = eventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

	local totalDps = 0
	for _, player in ctx.GetPlayers() do
		if ZoneAccessService.IsUnlocked(player, ctx.ZoneId) then
			totalDps += meltPerSecond(player)
		end
	end
	local maxHp = math.max(totalDps, 1) * EventConfig.GoldenFightSeconds

	local size = EventConfig.GoldenSize
	local minBound, maxBound = ZoneService.GetEventBounds(ctx.ZoneId)
	local random = Random.new()
	local x = random:NextNumber(minBound.X + size, maxBound.X - size)
	local position = ZoneService.KeepOpen(ctx.ZoneId, Vector3.new(x, size / 2, maxBound.Z + EventConfig.GoldenEdgeOffset))

	local part = Instance.new("Part")
	part.Name = "GoldenGlacier"
	part.Anchored = true
	part.Size = Vector3.new(size, size, size)
	part.Position = position
	part.Material = Enum.Material.Metal
	part.Color = Color3.fromRGB(255, 205, 60)
	part:SetAttribute("Hp", maxHp)
	part:SetAttribute("MaxHp", maxHp)
	part:SetAttribute("ZoneId", ctx.ZoneId)
	part:SetAttribute("EventBlock", true)
	part.Parent = folder
	block = part

	IceService.RegisterEventBlock(part, ctx.ZoneId, function(player: Player, dealt: number)
		damageBy[player] = (damageBy[player] or 0) + dealt
		local hp = part:GetAttribute("Hp")
		if type(hp) == "number" and hp <= 0.0001 then
			ctx.Finish("Won", "Golden Glacier melted! Rewards are on the way.")
		end
	end)

	ctx.SetSpot(position + Vector3.new(0, size / 2, 0))
end

function GoldenGlacier.Stop(ctx: EventTypes.Context, result: string)
	local part = block
	local maxHp = if part then part:GetAttribute("MaxHp") else nil
	local hp = if part then part:GetAttribute("Hp") else nil
	local progress = 0
	if type(maxHp) == "number" and type(hp) == "number" and maxHp > 0 then
		progress = if result == "Won" then 1 else math.clamp(1 - hp / maxHp, 0, 1)
	end
	destroyBlock()

	local total = 0
	for _, dealt in damageBy do
		total += dealt
	end
	if total > 0 then
		local pool = EventConfig.Get(ctx.EventId).RewardBlocks * progress
		for player, dealt in damageBy do
			if player.Parent == Players then
				local share = dealt / total
				local amount = ctx.GiveMeltwater(player, pool * share)
				ctx.Notice(player, `Golden Glacier: you did {math.floor(share * 100 + 0.5)}% of the melting and earned {amount} Meltwater.`)
			end
		end
	end
	damageBy = {}
end

return GoldenGlacier
