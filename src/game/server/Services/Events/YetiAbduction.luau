--!strict
-- Yeti abduction (a zone event, started by ZoneEventService when a zone reaches 100% melted): a friendly cartoon Yeti
-- carries the round's top melter to its lair beyond the field and shuts them in an ice cage. It is meant as an honour,
-- not a punishment. The party melts the cage open before the timer ends: its HP is everyone's melt damage in the zone for
-- EventConfig.YetiCageSeconds, or, for a lone player, their own damage for YetiSoloSeconds (they break out by mashing Melt).
-- A win gives everyone in the zone a melt boost and the captive a Most Wanted crown. Everyone who hit the cage is paid
-- by damage share, a part-melted cage pays that fraction, and the captive is always released unharmed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IceService = require(script.Parent.Parent.IceService)
local MovementService = require(script.Parent.Parent.MovementService)
local ZoneEventService = require(script.Parent.Parent.ZoneEventService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventHelpers = require(script.Parent.EventHelpers)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local YetiAbduction = {}

local cage: Part? = nil
local yeti: Part? = nil
local captive: Player? = nil
local damageBy: { [Player]: number } = {}
local leaving: RBXScriptConnection? = nil
local winner: Player? = nil

local function weld(body: BasePart, part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = body
	joint.Part1 = part
	joint.Parent = part
	part.Parent = body
end

-- A placeholder Yeti: a big white furry body, a round head with a grin, two long arms. Faces -Z (towards the field).
local function buildYeti(position: Vector3): Part
	local body = Instance.new("Part")
	body.Name = "Yeti"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(11, 13, 9)
	body.Color = Color3.fromRGB(238, 246, 255)
	body.Material = Enum.Material.Fabric
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CFrame = CFrame.new(position + Vector3.new(0, 7, 0))

	local function piece(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = material
		p.CFrame = body.CFrame * CFrame.new(offset)
		weld(body, p)
	end
	piece("Head", Enum.PartType.Ball, Vector3.new(6.5, 6.5, 6), Vector3.new(0, 8, -0.8), Color3.fromRGB(245, 250, 255), Enum.Material.Fabric)
	piece("FaceMask", Enum.PartType.Ball, Vector3.new(4.2, 3.6, 2), Vector3.new(0, 7.7, -3.2), Color3.fromRGB(150, 205, 240), Enum.Material.SmoothPlastic)
	piece("EyeL", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.5), Vector3.new(-1, 8.3, -4.1), Color3.fromRGB(20, 25, 40), Enum.Material.SmoothPlastic)
	piece("EyeR", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.5), Vector3.new(1, 8.3, -4.1), Color3.fromRGB(20, 25, 40), Enum.Material.SmoothPlastic)
	piece("Grin", Enum.PartType.Block, Vector3.new(2.2, 0.35, 0.4), Vector3.new(0, 7, -4.15), Color3.fromRGB(20, 25, 40), Enum.Material.SmoothPlastic)
	piece("ArmL", Enum.PartType.Ball, Vector3.new(3.2, 9, 3.2), Vector3.new(-6.8, 1, -1.5), Color3.fromRGB(238, 246, 255), Enum.Material.Fabric)
	piece("ArmR", Enum.PartType.Ball, Vector3.new(3.2, 9, 3.2), Vector3.new(6.8, 1, -1.5), Color3.fromRGB(238, 246, 255), Enum.Material.Fabric)
	return body
end

local function buildCage(position: Vector3, hp: number, zoneId: number, folder: Folder, name: string): Part
	local size = EventConfig.YetiCageSize
	local part = Instance.new("Part")
	part.Name = "YetiCage"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Size = Vector3.one * size
	part.Position = position + Vector3.new(0, size / 2, 0)
	part.Material = Enum.Material.Ice
	part.Color = Color3.fromRGB(120, 190, 240)
	part.Transparency = 0.4
	part.Reflectance = 0.3
	part.CastShadow = false
	part:SetAttribute("Hp", hp)
	part:SetAttribute("MaxHp", hp)
	part:SetAttribute("ZoneId", zoneId)
	part:SetAttribute("EventBlock", true)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 46)
	gui.StudsOffset = Vector3.new(0, size / 2 + 3, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 800
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 17
	label.TextColor3 = Color3.fromRGB(200, 240, 255)
	label.TextStrokeTransparency = 0.4
	label.Text = `The Yeti has {name}!\nMelt the cage open`
	label.Parent = gui

	part.Parent = folder
	return part
end

local function cleanup()
	if leaving then
		leaving:Disconnect()
		leaving = nil
	end
	if cage then
		IceService.UnregisterEventBlock(cage)
		cage:Destroy()
		cage = nil
	end
	if yeti then
		yeti:Destroy()
		yeti = nil
	end
end

-- A golden crown on the winner's head until they respawn or CrownSeconds pass.
local function giveCrown(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not character or not head or not head:IsA("BasePart") then
		return
	end
	local old = character:FindFirstChild("MostWantedCrown")
	if old then
		old:Destroy()
	end
	local crown = Instance.new("Part")
	crown.Name = "MostWantedCrown"
	crown.Shape = Enum.PartType.Cylinder
	crown.Size = Vector3.new(0.5, 2.5, 2.5)
	crown.Color = Color3.fromRGB(255, 205, 60)
	crown.Material = Enum.Material.Metal
	crown.CFrame = head.CFrame * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(90))
	weld(head, crown)
	crown.Parent = character
	for index = 0, 4 do
		local angle = index / 5 * math.pi * 2
		local spike = Instance.new("Part")
		spike.Name = "Spike"
		spike.Size = Vector3.new(0.35, 0.8, 0.35)
		spike.Color = Color3.fromRGB(255, 225, 90)
		spike.Material = Enum.Material.Neon
		spike.CFrame = head.CFrame * CFrame.new(math.cos(angle) * 1.1, 1.45, math.sin(angle) * 1.1)
		weld(crown, spike)
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 30)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 120
	gui.Adornee = head
	gui.Parent = crown
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(255, 220, 90)
	label.TextStrokeTransparency = 0.3
	label.Text = "MOST WANTED"
	label.Parent = gui
	task.delay(EventConfig.YetiCrownSeconds, function()
		if crown.Parent then
			crown:Destroy()
		end
	end)
end

function YetiAbduction.CanStart(zoneId: number): boolean
	return #EventHelpers.PlayersInZone(zoneId) > 0
end

function YetiAbduction.Start(ctx: EventTypes.Context)
	cleanup()
	damageBy = {}
	winner = nil
	local players = EventHelpers.PlayersInZone(ctx.ZoneId)
	if #players == 0 then
		error("nobody in the zone")
	end

	-- The round's top melter, if they are here; otherwise whoever is.
	local top = ZoneEventService.GetTopMelter(ctx.ZoneId)
	local chosen = players[1]
	for _, player in players do
		if player == top then
			chosen = player
		end
	end
	captive = chosen
	local folder = EventHelpers.EventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

	local totalDps = 0
	for _, player in players do
		totalDps += EventHelpers.MeltPerSecond(player)
	end
	local maxHp = if #players == 1
		then math.max(EventHelpers.MeltPerSecond(chosen), 1) * EventConfig.YetiSoloSeconds
		else math.max(totalDps, 1) * EventConfig.YetiCageSeconds

	local minB, maxB = ZoneService.GetFieldBounds(ctx.ZoneId)
	local origin = ZoneConfig.Get(ctx.ZoneId).Origin
	local lair = ZoneService.KeepOpen(ctx.ZoneId, Vector3.new(origin.X, 0, maxB.Z + EventConfig.YetiLairOffset))

	yeti = buildYeti(lair + Vector3.new(0, 0, 9))
	yeti.Parent = workspace
	cage = buildCage(lair, maxHp, ctx.ZoneId, folder, chosen.DisplayName)
	local cageRef = cage :: Part

	-- Carried off: the captive appears inside the cage and is held there.
	local character = chosen.Character
	if character then
		character:PivotTo(CFrame.new(lair + Vector3.new(0, 3.5, 0)))
	end
	MovementService.Slow(chosen, 0, ctx.Seconds + 2)

	IceService.RegisterEventBlock(cageRef, ctx.ZoneId, function(player: Player, dealt: number)
		damageBy[player] = (damageBy[player] or 0) + dealt
		local hp = cageRef:GetAttribute("Hp")
		if type(hp) == "number" and hp <= 0.0001 and winner == nil then
			winner = player
			ctx.Finish("Won", `{chosen.DisplayName} is free! The Yeti is beaten, and {chosen.DisplayName} is Most Wanted!`)
		end
	end)

	leaving = Players.PlayerRemoving:Connect(function(player)
		if player == chosen then
			ctx.Finish("Ended", "")
		end
	end)

	ctx.SetSpot(lair + Vector3.new(0, EventConfig.YetiCageSize + 2, 0))
	for _, player in ctx.GetPlayers() do
		if player == chosen then
			ctx.Notice(player, if #players == 1 then "The Yeti picked you as the top melter! Mash Melt to break out of the cage." else "The Yeti picked you as the top melter! Your team will melt you out.")
		else
			ctx.Notice(player, `The Yeti carried off {chosen.DisplayName}, the top melter! Melt the ice cage to free them.`)
		end
	end
end

function YetiAbduction.Stop(ctx: EventTypes.Context, _result: string)
	local owner = captive
	local won = winner ~= nil
	local part = cage
	local maxHp = if part then part:GetAttribute("MaxHp") else nil
	local hp = if part then part:GetAttribute("Hp") else nil
	local progress = 0
	if type(maxHp) == "number" and type(hp) == "number" and maxHp > 0 then
		progress = if won then 1 else math.clamp(1 - hp / maxHp, 0, 1)
	end
	local damage = damageBy
	captive, winner, damageBy = nil, nil, {}
	cleanup()

	if owner and owner.Parent == Players then
		MovementService.ClearSlow(owner)
	end

	-- Everyone who hit the cage is paid by damage share.
	local total = 0
	for _, dealt in damage do
		total += dealt
	end
	if total > 0 then
		local pool = EventConfig.Get(ctx.EventId).RewardBlocks * progress
		for player, dealt in damage do
			if player.Parent == Players then
				local amount = ctx.GiveMeltwater(player, pool * dealt / total)
				ctx.Notice(player, `Yeti cage: you did {math.floor(dealt / total * 100 + 0.5)}% of the melting: +{amount} Meltwater.`)
			end
		end
	end

	if won then
		for _, player in EventHelpers.PlayersInZone(ctx.ZoneId) do
			ctx.AddBoost(player, EventConfig.YetiBoostKind, EventConfig.YetiBoostMultiplier, EventConfig.YetiBoostSeconds, "Yeti defeated")
			ctx.Notice(player, `The Yeti is beaten! Melt power x{EventConfig.YetiBoostMultiplier} for {EventConfig.YetiBoostSeconds // 60} minutes.`)
		end
		if owner and owner.Parent == Players then
			giveCrown(owner)
			local bonus = ctx.GiveMeltwater(owner, EventConfig.YetiCaptiveBonusBlocks)
			ctx.Notice(owner, `You are Most Wanted! +{bonus} Meltwater and a crown.`)
		end
	elseif owner and owner.Parent == Players then
		ctx.Notice(owner, "The Yeti let you go. Better luck next round!")
	end
end

return YetiAbduction
