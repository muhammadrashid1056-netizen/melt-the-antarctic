--!strict
-- Blizzard: a white-out over the zone (the sky and the snow are client effects: ZoneLookConfig.EventLooks.Blizzard
-- and EventEffectsController). On the server: some of the zone's melted ice refreezes, and heat beacons appear.
-- Shards earned within BlizzardBeaconRadius of a beacon count double (a short ShardYield boost, renewed while
-- you stand there). Nothing is taken away: refrozen ice is just more ice to melt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local Blizzard = {}

local beacons: { Part } = {}
local running = 0 -- token: a new event invalidates an old loop

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function buildBeacon(position: Vector3, parent: Instance): Part
	local pillar = Instance.new("Part")
	pillar.Name = "HeatBeacon"
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.CastShadow = false
	pillar.Material = Enum.Material.Neon
	pillar.Color = Color3.fromRGB(255, 95, 25)
	pillar.Transparency = 0.15
	pillar.Size = Vector3.new(2.4, 34, 2.4)
	pillar.Position = position + Vector3.new(0, 17, 0)

	-- A wide faint halo so the beacon still glows through the fog.
	local halo = Instance.new("Part")
	halo.Name = "Halo"
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.CanTouch = false
	halo.CastShadow = false
	halo.Material = Enum.Material.Neon
	halo.Color = Color3.fromRGB(255, 140, 50)
	halo.Transparency = 0.82
	halo.Shape = Enum.PartType.Cylinder
	halo.Size = Vector3.new(40, 11, 11)
	halo.CFrame = CFrame.new(pillar.Position) * CFrame.Angles(0, 0, math.rad(90))
	halo.Parent = pillar

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 40
	light.Brightness = 3
	light.Parent = pillar

	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 110, 40))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new(1.2, 0.2)
	embers.Transparency = NumberSequence.new(0, 1)
	embers.Lifetime = NumberRange.new(1.5, 2.5)
	embers.Rate = 40
	embers.Speed = NumberRange.new(6, 12)
	embers.SpreadAngle = Vector2.new(30, 30)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Parent = pillar

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 44)
	gui.StudsOffset = Vector3.new(0, 22, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = math.huge
	gui.Parent = pillar
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.fromRGB(255, 200, 120)
	label.TextStrokeTransparency = 0.4
	label.Text = "Heat beacon\nx2 shards"
	label.Parent = gui

	pillar.Parent = parent
	return pillar
end

local function destroyBeacons()
	for _, beacon in beacons do
		beacon:Destroy()
	end
	beacons = {}
end

function Blizzard.Start(ctx: EventTypes.Context)
	destroyBeacons()
	running += 1
	local token = running

	-- Some melted ice refreezes.
	local zoneFolder = ZoneService.GetZoneFolder(ctx.ZoneId)
	local total = if zoneFolder then zoneFolder:GetAttribute("BlocksTotal") else nil
	local left = if zoneFolder then zoneFolder:GetAttribute("BlocksLeft") else nil
	local refrozen = 0
	if type(total) == "number" and type(left) == "number" then
		local melted = total - left
		local count = math.min(math.floor(melted * EventConfig.BlizzardRefreezeFraction), EventConfig.BlizzardRefreezeMax)
		if count > 0 then
			refrozen = ZoneService.RefreezeBlocks(ctx.ZoneId, count)
		end
	end

	-- Beacons on random cells of the field, kept apart from each other.
	local minB, maxB = ZoneService.GetEventBounds(ctx.ZoneId)
	local random = Random.new()
	local folder = zoneFolder or workspace
	local attempts = 0
	while #beacons < EventConfig.BlizzardBeaconCount and attempts < 60 do
		attempts += 1
		local position = Vector3.new(random:NextNumber(minB.X + 8, maxB.X - 8), 0, random:NextNumber(minB.Z + 8, maxB.Z - 8))
		local apart = true
		for _, other in beacons do
			if (flat(other.Position) - position).Magnitude < EventConfig.BlizzardBeaconSpacing then
				apart = false
				break
			end
		end
		if apart then
			local ground = ZoneService.GetGroundHeight(ctx.ZoneId, position)
			table.insert(beacons, buildBeacon(position + Vector3.new(0, ground, 0), folder))
		end
	end
	if #beacons > 0 then
		ctx.SetSpot(beacons[1].Position + Vector3.new(0, 18, 0))
	end

	for _, player in ctx.GetPlayers() do
		ctx.Notice(player, "A blizzard is rolling in! Stay near a heat beacon for double shards.")
	end
	if refrozen > 0 then
		print(`[Blizzard] {refrozen} blocks refroze in zone {ctx.ZoneId}`)
	end

	-- Renew a short boost for everyone standing at a beacon.
	task.spawn(function()
		while running == token and #beacons > 0 do
			task.wait(EventConfig.BlizzardBeaconTick)
			for _, player in ctx.GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					for _, beacon in beacons do
						if (flat(root.Position) - flat(beacon.Position)).Magnitude <= EventConfig.BlizzardBeaconRadius then
							ctx.AddBoost(player, "ShardYield", EventConfig.BlizzardBeaconMultiplier, EventConfig.BlizzardBeaconTick * 3, "Heat beacon")
							break
						end
					end
				end
			end
		end
	end)
end

function Blizzard.Stop(ctx: EventTypes.Context, _result: string)
	running += 1
	destroyBeacons()
	ctx.RemoveBoosts()
end

return Blizzard
