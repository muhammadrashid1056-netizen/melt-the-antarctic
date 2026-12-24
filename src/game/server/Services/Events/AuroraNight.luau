--!strict
-- Aurora Night: a clear night with northern lights (the sky is ZoneLookConfig.EventLooks.AuroraNight and
-- EventEffectsController's ribbons). For everyone on the server, egg luck and egg find chance are doubled for the whole
-- event. A few glowing crystals stand beside the zone's field; whoever breaks one gets the shards of
-- AuroraCrystalShardBlocks ice blocks (Meltwater of the same size if the backpack is full).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataService = require(script.Parent.Parent.DataService)
local IceService = require(script.Parent.Parent.IceService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local AuroraNight = {}

local crystals: { Part } = {}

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

local function removeCrystal(crystal: Part)
	IceService.UnregisterEventBlock(crystal)
	local index = table.find(crystals, crystal)
	if index then
		table.remove(crystals, index)
	end
	crystal:Destroy()
end

local function destroyCrystals()
	for index = #crystals, 1, -1 do
		removeCrystal(crystals[index])
	end
end

-- Spot `index` of `count`: one per side of the field in turn, at a random place along that side.
local function crystalSpot(zoneId: number, index: number, random: Random): Vector3
	local minB, maxB = ZoneService.GetEventBounds(zoneId)
	local offset = EventConfig.AuroraCrystalEdgeOffset
	local side = (index - 1) % 4 + 1
	local x = random:NextNumber(minB.X + 6, maxB.X - 6)
	local z = random:NextNumber(minB.Z + 6, maxB.Z - 6)
	if side == 1 then
		z = maxB.Z + offset
	elseif side == 2 then
		x = maxB.X + offset
	elseif side == 3 then
		z = minB.Z - offset
	else
		x = minB.X - offset
	end
	return ZoneService.KeepOpen(zoneId, Vector3.new(x, 4, z))
end

local function buildCrystal(position: Vector3, hp: number, zoneId: number, hue: number, folder: Folder): Part
	local crystal = Instance.new("Part")
	crystal.Name = "AuroraCrystal"
	crystal.Anchored = true
	crystal.Size = Vector3.new(4, 8, 4)
	crystal.CFrame = CFrame.new(position) * CFrame.Angles(math.rad(14), math.rad(hue * 360), math.rad(10))
	crystal.Material = Enum.Material.Neon
	crystal.Color = Color3.fromHSV(0.42 + hue * 0.3, 0.7, 1)
	crystal.Transparency = 0.1
	crystal.CastShadow = false
	crystal:SetAttribute("Hp", hp)
	crystal:SetAttribute("MaxHp", hp)
	crystal:SetAttribute("ZoneId", zoneId)
	crystal:SetAttribute("EventBlock", true)

	local light = Instance.new("PointLight")
	light.Color = crystal.Color
	light.Range = 30
	light.Brightness = 2.2
	light.Parent = crystal

	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(crystal.Color)
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new(0.9, 0)
	sparkle.Transparency = NumberSequence.new(0, 1)
	sparkle.Lifetime = NumberRange.new(1, 2)
	sparkle.Rate = 10
	sparkle.Speed = NumberRange.new(2, 5)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = crystal

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 40)
	gui.StudsOffset = Vector3.new(0, 7, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 400
	gui.Parent = crystal
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 17
	label.TextColor3 = Color3.fromRGB(190, 255, 235)
	label.TextStrokeTransparency = 0.4
	label.Text = `Aurora crystal x{EventConfig.AuroraCrystalShardBlocks}`
	label.Parent = gui

	crystal.Parent = folder
	return crystal
end

function AuroraNight.Start(ctx: EventTypes.Context)
	destroyCrystals()
	ctx.AddBoost("Server", "EggLuck", EventConfig.AuroraEggMultiplier, ctx.Seconds, "Aurora Night")
	ctx.AddBoost("Server", "EggFind", EventConfig.AuroraEggMultiplier, ctx.Seconds, "Aurora Night")

	local folder = eventFolder(ctx.ZoneId)
	if folder then
		local random = Random.new()
		local hp = ZoneConfig.GetBlockHp(ctx.ZoneId, ctx.PartySize) * EventConfig.AuroraCrystalHpBlocks
		local zone = ZoneConfig.Get(ctx.ZoneId)
		local shards = EventConfig.ShardsWorth(ctx.ZoneId, EventConfig.AuroraCrystalShardBlocks)
		for index = 1, EventConfig.AuroraCrystalCount do
			local crystal = buildCrystal(crystalSpot(ctx.ZoneId, index, random), hp, ctx.ZoneId, random:NextNumber(), folder)
			table.insert(crystals, crystal)
			IceService.RegisterEventBlock(crystal, ctx.ZoneId, function(player: Player, _dealt: number)
				local left = crystal:GetAttribute("Hp")
				if type(left) ~= "number" or left > 0.0001 or not crystal.Parent then
					return
				end
				removeCrystal(crystal)
				local given = ctx.GiveShards(player, shards)
				if given > 0 then
					local extra = if given < shards then ctx.GiveMeltwater(player, EventConfig.AuroraCrystalShardBlocks * (shards - given) / shards) else 0
					ctx.Notice(player, if extra > 0 then `Aurora crystal! +{given} {zone.DropShard} shards and {extra} Meltwater.` else `Aurora crystal! +{given} {zone.DropShard} shards.`)
				else
					local amount = ctx.GiveMeltwater(player, EventConfig.AuroraCrystalShardBlocks)
					ctx.Notice(player, `Aurora crystal! +{amount} Meltwater (your backpack is full).`)
				end
			end)
		end
		if #crystals > 0 then
			ctx.SetSpot(crystals[1].Position + Vector3.new(0, 6, 0))
		end
	end

	for _, player in ctx.GetPlayers() do
		ctx.Notice(player, "Aurora Night! Egg luck is doubled. Break the glowing crystals for shards.")
	end
end

function AuroraNight.Stop(ctx: EventTypes.Context, _result: string)
	destroyCrystals()
	ctx.RemoveBoosts()
end

return AuroraNight
