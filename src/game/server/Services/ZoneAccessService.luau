--!strict
-- ZoneAccessService: which zones a player has unlocked, and the gates that unlock them.
--
-- data.HighestZone is the furthest zone unlocked (zones open in order). Each zone with a GatePrice
-- gets a placeholder gate at ZoneConfig.GatePosition with a ProximityPrompt; triggering it spends
-- Meltwater (server-checked) and unlocks the zone for that player, saved at once.
-- A zone in FinaleConfig.Walls has no price: an ice wall closes the way, and thawing the zone before it opens it for
-- everyone (OnZoneThawed), also for players who join later.
-- IceService asks CanMelt before accepting a hit, so a locked zone can't be mined even if a player
-- walks around the gate.
-- Player attribute (replicated): HighestZone.  Remote: Notice(text) server -> one client, a banner.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local ZoneService = require(script.Parent.ZoneService)
local IceWall = require(script.Parent.Parent.IceWall)
local Remotes = require(script.Parent.Parent.Remotes)

local ZoneAccessService = {}

local NOTICE_COOLDOWN = 2 -- seconds between "zone locked" banners for one player
local lastNoticeAt: { [Player]: number } = {}
local noticeRemote: RemoteEvent

local function notice(player: Player, text: string)
	noticeRemote:FireClient(player, text)
end

local function getHighest(player: Player): number
	local data = DataService.GetData(player)
	return if data then math.max(data.HighestZone or 1, 1) else 1
end

local function onGateTriggered(player: Player, zoneId: number)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local zone = ZoneConfig.Zones[zoneId]
	if not data or not zone then
		return
	end
	local highest = getHighest(player)
	if highest >= zoneId then
		notice(player, `{zone.Name} is already unlocked`)
		return
	end
	if highest < zoneId - 1 then
		notice(player, `Unlock {ZoneConfig.Zones[zoneId - 1].Name} first`)
		return
	end
	if not CurrencyService.Spend(player, zone.GatePrice) then
		notice(player, `Not enough Meltwater: {zone.Name} costs {Format.Short(zone.GatePrice)}`)
		return
	end
	data.HighestZone = zoneId
	player:SetAttribute("HighestZone", zoneId)
	task.spawn(DataService.SaveNow, player) -- purchases are saved straight away
	notice(player, `{zone.Name} unlocked!`)
end

-- A simple arch with a prompt. Placeholder looks; the art pass is milestone 8.
local function buildGate(zone: ZoneConfig.Zone, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "Gate"

	local function part(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = position + offset
		p.Color = color
		p.Material = Enum.Material.Wood
		p.Anchored = true
		p.Parent = model
		return p
	end
	local wood = Color3.fromRGB(110, 80, 55)
	part("PostLeft", Vector3.new(2, 14, 2), Vector3.new(-11, 7, 0), wood)
	part("PostRight", Vector3.new(2, 14, 2), Vector3.new(11, 7, 0), wood)
	local beam = part("Beam", Vector3.new(24, 2, 2), Vector3.new(0, 15, 0), wood)

	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromScale(12, 3)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	sign.MaxDistance = 200
	sign.Parent = beam
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(30, 60, 100)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = `{zone.Name}  ·  {Format.Short(zone.GatePrice)} Meltwater`
	label.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = label

	-- The prompt sits on a pedestal at chest height so it is easy to reach and see on a phone.
	local pedestal = part("Pedestal", Vector3.new(3, 4, 3), Vector3.new(0, 2, -4), Color3.fromRGB(90, 100, 115))
	pedestal.Material = Enum.Material.Slate

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UnlockPrompt"
	prompt.ObjectText = zone.Name
	prompt.ActionText = `Unlock ({Format.Short(zone.GatePrice)})`
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pedestal
	prompt.Triggered:Connect(function(player)
		onGateTriggered(player, zone.Id)
	end)

	model.PrimaryPart = beam
	model:SetAttribute("Placeholder", true)
	model.Parent = ZoneService.GetZoneFolder(zone.Id) or workspace
end

-- Unlocks a zone for free.
local function grant(player: Player, zoneId: number)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if data and getHighest(player) < zoneId then
		data.HighestZone = zoneId
		player:SetAttribute("HighestZone", zoneId)
		task.spawn(DataService.SaveNow, player)
	end
end

-- Public API ----------------------------------------------------------------

function ZoneAccessService.GetHighestZone(player: Player): number
	return getHighest(player)
end

-- Opens or closes the ice walls: open once the zone before is thawed, or if someone here got past it earlier.
function ZoneAccessService.RefreshWalls(instant: boolean?)
	for zoneId in FinaleConfig.Walls do
		local open = ZoneService.IsThawed(zoneId - 1)
		for _, player in Players:GetPlayers() do
			open = open or getHighest(player) >= zoneId
		end
		if open then
			IceWall.Open(zoneId, instant == true)
		else
			IceWall.Close(zoneId)
		end
	end
end

-- A zone was finished: everyone here may go on to the next one.
function ZoneAccessService.OnZoneThawed(zoneId: number)
	local wall = FinaleConfig.Walls[zoneId + 1]
	if wall and (wall.Geyser or not wall.Sealed) then
		for _, player in Players:GetPlayers() do
			grant(player, zoneId + 1)
		end
	end
	ZoneAccessService.RefreshWalls()
end

-- Locks every zone but the first again (used by Refreeze).
function ZoneAccessService.Reset(player: Player)
	local data = DataService.GetData(player)
	if data then
		data.HighestZone = 1
		player:SetAttribute("HighestZone", 1)
		ZoneAccessService.RefreshWalls()
	end
end

function ZoneAccessService.IsUnlocked(player: Player, zoneId: number): boolean
	return getHighest(player) >= zoneId
end

-- True if the player may melt in this zone. Otherwise shows a throttled banner and returns false.
function ZoneAccessService.CanMelt(player: Player, zoneId: number): boolean
	if getHighest(player) >= zoneId then
		return true
	end
	local now = os.clock()
	local last = lastNoticeAt[player]
	if not last or now - last >= NOTICE_COOLDOWN then
		lastNoticeAt[player] = now
		local zone = ZoneConfig.Zones[zoneId]
		if FinaleConfig.Walls[zoneId] then
			notice(player, `Thaw {ZoneConfig.Get(zoneId - 1).Name} first to melt here.`)
		else
			notice(player, `{if zone then zone.Name else "This zone"} is locked. Find its gate to unlock it.`)
		end
	end
	return false
end

function ZoneAccessService.Start()
	noticeRemote = Remotes.Event("Notice")

	for _, zone in ZoneConfig.Zones do
		if zone.GatePrice > 0 and zone.GatePosition then
			buildGate(zone, zone.GatePosition)
		end
	end

	DataService.OnPlayerReady(function(player, data)
		-- An old save has no HighestZone yet (the template fills it in), or holds a bad value.
		data.HighestZone = math.clamp(math.floor(data.HighestZone or 1), 1, #ZoneConfig.Zones)
		player:SetAttribute("HighestZone", data.HighestZone)
		for zoneId, wall in FinaleConfig.Walls do
			if (wall.Geyser or not wall.Sealed) and ZoneService.IsThawed(zoneId - 1) then
				grant(player, zoneId)
			end
		end
		ZoneAccessService.RefreshWalls(true)
	end)
	ZoneAccessService.RefreshWalls()

	Players.PlayerRemoving:Connect(function(player)
		lastNoticeAt[player] = nil
	end)
end

return ZoneAccessService
