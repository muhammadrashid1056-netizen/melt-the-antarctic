--!strict
-- Creature thaw (a zone event, started by ZoneEventService when a zone reaches 100% melted): the frozen creatures of the
-- zone thaw out and wander in from outside the field. Players drive them back with their tools (each creature is an event
-- block with HP). A creature at 0 HP scampers off. Zone 1's penguin colony is friendly; the other zones' creatures chill a
-- player they touch (a slow, never damage). Everyone who helped is paid by damage share (scaled by how many were driven
-- back). On a win, a creature can be tamed as a pet, once per save per species: every helper in Zone 1, else the top helper.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataService = require(script.Parent.Parent.DataService)
local IceService = require(script.Parent.Parent.IceService)
local MovementService = require(script.Parent.Parent.MovementService)
local PetService = require(script.Parent.Parent.PetService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventHelpers = require(script.Parent.EventHelpers)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local CreatureThaw = {}

type Creature = {
	Part: Part,
	Home: Vector3, -- where it settles near the field edge
	Fleeing: boolean,
}

local creatures: { Creature } = {}
local damageBy: { [Player]: number } = {}
local lastChill: { [Player]: number } = {}
local total = 0
local driven = 0
local connection: RBXScriptConnection? = nil
local activeZone = 0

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

-- A placeholder animal: round body, belly, head, two eyes. The front is -Z.
local function buildCreature(look: any, position: Vector3, hp: number, zoneId: number, folder: Folder): Part
	local size: number = look.Size
	local body = Instance.new("Part")
	body.Name = "ThawedCreature"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(size * 0.9, size * 0.9, size * 1.2)
	body.Color = look.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CFrame = CFrame.new(position + Vector3.new(0, size * 0.55, 0))
	body:SetAttribute("Hp", hp)
	body:SetAttribute("MaxHp", hp)
	body:SetAttribute("ZoneId", zoneId)
	body:SetAttribute("EventBlock", true)

	local function piece(name: string, size3: Vector3, offset: Vector3, color: Color3)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Ball
		p.Size = size3
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = body.CFrame * CFrame.new(offset)
		weld(body, p)
	end
	piece("Belly", Vector3.new(size * 0.6, size * 0.6, size * 0.6), Vector3.new(0, -size * 0.12, -size * 0.3), look.Belly)
	piece("Head", Vector3.new(size * 0.6, size * 0.6, size * 0.6), Vector3.new(0, size * 0.42, -size * 0.55), look.Color)
	piece("EyeL", Vector3.new(size * 0.1, size * 0.1, size * 0.1), Vector3.new(-size * 0.15, size * 0.5, -size * 0.82), Color3.fromRGB(15, 15, 25))
	piece("EyeR", Vector3.new(size * 0.1, size * 0.1, size * 0.1), Vector3.new(size * 0.15, size * 0.5, -size * 0.82), Color3.fromRGB(15, 15, 25))

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 24)
	gui.StudsOffset = Vector3.new(0, size * 0.9 + 1, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 300
	gui.Parent = body
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.TextColor3 = if look.Friendly then Color3.fromRGB(190, 255, 200) else Color3.fromRGB(255, 220, 190)
	label.TextStrokeTransparency = 0.4
	label.Text = if look.Friendly then "Nudge me home!" else "Drive me back!"
	label.Parent = gui

	body.Parent = folder
	return body
end

local function cleanup()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, creature in creatures do
		IceService.UnregisterEventBlock(creature.Part)
		creature.Part:Destroy()
	end
	creatures = {}
end

local function tame(player: Player, speciesId: string, ctx: EventTypes.Context)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data or data.TamedCreatures[speciesId] then
		return
	end
	local species = PetConfig.Get(speciesId)
	local pet, why = PetService.Grant(player, speciesId, species.MinRarity, false)
	if pet then
		data.TamedCreatures[speciesId] = true
		ctx.Notice(player, `A {species.DisplayName} followed you home! Check your pets.`)
	elseif why then
		ctx.Notice(player, `A {species.DisplayName} wanted to follow you, but: {why}`)
	end
end

function CreatureThaw.CanStart(zoneId: number): boolean
	return EventConfig.CreatureZones[zoneId] ~= nil and #EventHelpers.PlayersInZone(zoneId) > 0
end

function CreatureThaw.Start(ctx: EventTypes.Context)
	cleanup()
	damageBy, lastChill, driven = {}, {}, 0
	activeZone = ctx.ZoneId
	local look = EventConfig.CreatureZones[ctx.ZoneId]
	if not look then
		error("no creatures for this zone")
	end
	local players = EventHelpers.PlayersInZone(ctx.ZoneId)
	if #players == 0 then
		error("nobody in the zone")
	end
	local folder = EventHelpers.EventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

	local strongest = 1
	for _, player in players do
		strongest = math.max(strongest, EventHelpers.MeltPerSecond(player))
	end
	local hp = strongest * EventConfig.CreatureHitSeconds
	total = math.min(EventConfig.CreatureBaseCount + #players, EventConfig.CreatureMaxCount)

	local minB, maxB = ZoneService.GetFieldBounds(ctx.ZoneId)
	local centre = Vector3.new((minB.X + maxB.X) / 2, 0, (minB.Z + maxB.Z) / 2)
	local halfX = (maxB.X - minB.X) / 2
	local halfZ = (maxB.Z - minB.Z) / 2
	local random = Random.new()
	local startAngle = random:NextNumber(0, math.pi * 2)

	for index = 1, total do
		local angle = startAngle + (index - 1) / total * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- Outside the field: scale to the rectangle's edge, then out by the ring offset.
		local edge = 1 / math.max(math.abs(direction.X) / halfX, math.abs(direction.Z) / halfZ)
		local home = centre + direction * (edge + 12)
		local spawn = centre + direction * (edge + EventConfig.CreatureRingOffset)
		local part = buildCreature(look, spawn, hp, ctx.ZoneId, folder)
		local creature: Creature = { Part = part, Home = home, Fleeing = false }
		table.insert(creatures, creature)

		IceService.RegisterEventBlock(part, ctx.ZoneId, function(player: Player, dealt: number)
			damageBy[player] = (damageBy[player] or 0) + dealt
			local left = part:GetAttribute("Hp")
			if type(left) == "number" and left <= 0.0001 and not creature.Fleeing then
				creature.Fleeing = true
				driven += 1
				IceService.UnregisterEventBlock(part)
				if driven >= total then
					ctx.Finish("Won", `All the {look.Name} were driven back!`)
				end
			end
		end)
	end

	local clock = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		clock += dt
		local sum, alive = Vector3.zero, 0
		for _, creature in creatures do
			local part = creature.Part
			if part.Parent then
				local position = part.Position
				if creature.Fleeing then
					local away = Vector3.new(position.X - centre.X, 0, position.Z - centre.Z).Unit
					part.CFrame = CFrame.lookAt(position, position + away) + away * (30 / EventConfig.CreatureFleeSeconds) * dt
					part.Transparency = math.clamp(part.Transparency + dt / EventConfig.CreatureFleeSeconds, 0, 1)
					if part.Transparency >= 1 then
						part:Destroy()
					end
				else
					local goal = Vector3.new(creature.Home.X, position.Y, creature.Home.Z)
					local offset = goal - position
					if offset.Magnitude > 1 then
						local step = math.min(offset.Magnitude, EventConfig.CreatureWalkSpeed * dt)
						part.CFrame = CFrame.lookAt(position, position + offset) + offset.Unit * step
					end
					sum += position
					alive += 1
					if not look.Friendly then
						for _, player in ctx.GetPlayers() do
							local root = EventHelpers.RootOf(player)
							if root and (root.Position - position).Magnitude <= EventConfig.CreatureChillRange then
								if os.clock() - (lastChill[player] or -100) >= EventConfig.CreatureChillCooldown then
									lastChill[player] = os.clock()
									MovementService.Slow(player, EventConfig.CreatureChillFactor, EventConfig.CreatureChillSeconds)
									ctx.Notice(player, `The {look.Name} chilled you! Melt them back.`)
								end
							end
						end
					end
				end
			end
		end
		if alive > 0 and clock >= 1 then
			clock = 0
			ctx.SetSpot(sum / alive + Vector3.new(0, 6, 0))
		end
	end)

	ctx.SetSpot(centre + Vector3.new(0, 6, 0))
	for _, player in ctx.GetPlayers() do
		ctx.Notice(player, if look.Friendly then `The {look.Name} thawed out! Nudge them home with your tools.` else `The {look.Name} thawed out! Drive them back, they chill you if they touch you.`)
	end
end

function CreatureThaw.Stop(ctx: EventTypes.Context, result: string)
	local look = EventConfig.CreatureZones[activeZone]
	local fraction = if total > 0 then driven / total else 0
	local damage = damageBy
	damageBy, lastChill = {}, {}
	cleanup()
	for _, player in Players:GetPlayers() do
		MovementService.ClearSlow(player)
	end
	if not look then
		return
	end

	local sum = 0
	local topPlayer: Player? = nil
	local topDamage = 0
	for player, dealt in damage do
		sum += dealt
		if player.Parent == Players and dealt > topDamage then
			topPlayer, topDamage = player, dealt
		end
	end
	if sum > 0 then
		local pool = EventConfig.Get(ctx.EventId).RewardBlocks * fraction
		for player, dealt in damage do
			if player.Parent == Players then
				local amount = ctx.GiveMeltwater(player, pool * dealt / sum)
				ctx.Notice(player, `Creature thaw: you did {math.floor(dealt / sum * 100 + 0.5)}% of the work: +{amount} Meltwater.`)
			end
		end
	end

	if result == "Won" then
		if look.Friendly then
			for player in damage do
				if player.Parent == Players then
					tame(player, look.Species, ctx)
				end
			end
		elseif topPlayer then
			tame(topPlayer, look.Species, ctx)
		end
	end
	total, driven = 0, 0
end

return CreatureThaw
