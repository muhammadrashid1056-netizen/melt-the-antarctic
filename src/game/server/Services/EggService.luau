--!strict
-- EggService: frozen eggs. Players find them while melting (a small chance per block broken, by tool or by
-- pet) and can thaw an egg at a zone's Thaw Station, either one they found (free) or by paying the egg's price in
-- Meltwater. A thaw rolls a pet on the server using EggOdds, the same odds the egg panel shows beforehand.
--
-- Remotes:
--   ShowEgg(eggId)               RemoteEvent, server to one client: open that egg's panel (station prompt used)
--   ThawEgg(eggId, useOwned)     RemoteFunction -> ok, message, speciesId?, rarity?
--                                  useOwned = true thaws a found egg, false buys and thaws one
--   Notice (text)                RemoteEvent, shared banner event (also used by ZoneAccessService)
-- Replicated on the Folder Player.EggData (attributes): Egg_<EggId> = found eggs held, EggLuck, PaidEggsRestricted.
-- Eggs found are in data.Eggs; the pet goes to PetService.Grant. Nothing is spent unless the pet is granted.

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local BoostService = require(script.Parent.BoostService)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local MonetizationService = require(script.Parent.MonetizationService)
local PetService = require(script.Parent.PetService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local EggService = {}

local random = Random.new()
local lastThaw: { [Player]: number } = {}
local paidRestricted: { [Player]: boolean } = {} -- filled once per player; missing means not looked up yet
local noticeRemote: RemoteEvent
local showRemote: RemoteEvent

-- A Player holds at most 1024 bytes of attributes in total, and the main attribute set is nearly full, so this
-- system keeps its replicated values on its own Folder under the Player.
local function eggInfo(player: Player): Folder
	local existing = player:FindFirstChild("EggData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "EggData"
	folder.Parent = player
	return folder
end

local function readyData(player: Player): PlayerData?
	return if DataService.IsReady(player) then DataService.GetData(player) else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Egg luck for a player: 1 times any EggLuck boosts (Aurora Night, 2x; BoostService).
local function luckOf(player: Player): number
	return BoostService.GetMultiplier(player, "EggLuck")
end

local function publish(player: Player, data: PlayerData)
	eggInfo(player):SetAttribute("EggLuck", luckOf(player))
	for eggId in EggOdds.Eggs do
		eggInfo(player):SetAttribute("Egg_" .. eggId, data.Eggs[eggId] or 0)
	end
end

-- Finding eggs ----------------------------------------------------------------

local function onBlockBroken(player: Player, broken: IceService.BrokenBlock)
	local data = readyData(player)
	local eggId = EggOdds.EggOfZone[broken.ZoneId]
	local egg = if eggId then EggOdds.Get(eggId) else nil
	if not data or not egg then
		return
	end
	if random:NextNumber() >= egg.FindChance * BoostService.GetMultiplier(player, "EggFind") then
		return
	end
	local held = data.Eggs[egg.Id] or 0
	if held >= EggOdds.MaxPerEgg then
		return
	end
	data.Eggs[egg.Id] = held + 1
	publish(player, data)
	noticeRemote:FireClient(player, `You found a {egg.DisplayName}! Thaw it at the Thaw Station.`)
end

-- Gives a player found eggs (event rewards). Returns how many were added (0 at the per-egg limit).
function EggService.GiveEgg(player: Player, eggId: string, count: number): number
	local data = readyData(player)
	local egg = if EggOdds.Eggs[eggId] then EggOdds.Get(eggId) else nil
	if not data or not egg or count < 1 then
		return 0
	end
	local held = data.Eggs[egg.Id] or 0
	local added = math.min(math.floor(count), EggOdds.MaxPerEgg - held)
	if added <= 0 then
		return 0
	end
	data.Eggs[egg.Id] = held + added
	publish(player, data)
	return added
end

-- Paid random items ---------------------------------------------------------------
-- Eggs are bought with Meltwater today, which is not real money. If an egg is ever sold for Robux it is a paid
-- random item, which some players' regions or ages do not allow. PolicyService says so per player. If the lookup
-- fails we treat the player as restricted (the safe side). Mirrored to the player attribute PaidEggsRestricted.

local function lookUpPolicy(player: Player)
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	local restricted = true
	if ok and type(info) == "table" then
		restricted = (info :: any).ArePaidRandomItemsRestricted ~= false
	else
		warn(`[EggService] Policy lookup failed for {player.Name}: {info}`)
	end
	if player.Parent then
		paidRestricted[player] = restricted
		eggInfo(player):SetAttribute("PaidEggsRestricted", restricted)
	end
end

-- Use before offering or accepting ANY egg purchase with Robux: false while the lookup is pending or failed.
function EggService.CanSellPaidEggs(player: Player): boolean
	return paidRestricted[player] == false
end

-- Paid eggs (Robux) ---------------------------------------------------------------

-- Checked BEFORE a paid egg is offered or paid for: the player may buy paid random items, and has room for a pet.
function EggService.CanBuyPaidEgg(player: Player): (boolean, string?)
	if not EggService.CanSellPaidEggs(player) then
		return false, if paidRestricted[player] == nil then "Checking if paid eggs are available for you, try again in a moment" else "Paid eggs are not available for your account"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if #data.Pets >= PetConfig.MaxOwned then
		return false, "Your pet collection is full"
	end
	return true, nil
end

-- Hatches one paid egg for the player now, rolling on the server with the same odds the shop showed. Returns
-- (species, rarity), or nil if it could not be given (nothing is lost then: the receipt is retried).
function EggService.HatchPaid(player: Player, eggId: string): (string?, number?)
	local egg = EggOdds.Get(eggId)
	if not egg or not egg.Paid or not EggService.CanBuyPaidEgg(player) then
		return nil, nil
	end
	local speciesId, rarity = EggOdds.Roll(egg.Id, luckOf(player), random)
	local pet = PetService.Grant(player, speciesId, rarity, false)
	if not pet then
		return nil, nil
	end
	local paidData = readyData(player)
	if paidData then
		paidData.Stats.EggsHatched += 1
	end
	task.spawn(DataService.SaveNow, player)
	return speciesId, rarity
end

local function CanBuyPaidEggGate(player: Player): (boolean, string?)
	return EggService.CanBuyPaidEgg(player)
end

-- Studio only (Debug RESET SAVE): removes every found egg.
function EggService.DebugClearEggs(player: Player)
	local data = readyData(player)
	if data then
		data.Eggs = {}
		publish(player, data)
	end
end

-- Studio only (DebugService): pretend the player's region does or does not allow paid random items.
function EggService.DebugSetPaidRestricted(player: Player, restricted: boolean)
	paidRestricted[player] = restricted
	eggInfo(player):SetAttribute("PaidEggsRestricted", restricted)
end

-- Thawing -----------------------------------------------------------------------

local function nearStation(player: Player, zoneId: number): boolean
	local root = rootOf(player)
	local station = EggOdds.StationPositions[zoneId]
	if not root or not station then
		return false
	end
	local offset = root.Position - station
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= EggOdds.ThawRange
end

local function onThaw(player: Player, eggId: unknown, useOwned: unknown): (boolean, string?, string?, number?)
	if type(eggId) ~= "string" or type(useOwned) ~= "boolean" then
		return false, "Unknown egg"
	end
	local egg = EggOdds.Get(eggId)
	if not egg or egg.Paid then
		return false, "Unknown egg"
	end
	local now = os.clock()
	if (lastThaw[player] or 0) + EggOdds.ThawCooldown > now then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if not ZoneAccessService.IsUnlocked(player, egg.Zone) then
		return false, "Unlock this zone first"
	end
	if not nearStation(player, egg.Zone) then
		return false, "Stand next to the Thaw Station"
	end
	if #data.Pets >= PetConfig.MaxOwned then
		return false, "Your pet collection is full"
	end
	if useOwned and (data.Eggs[egg.Id] or 0) < 1 then
		return false, `You have no {egg.DisplayName} to thaw`
	end
	lastThaw[player] = now

	-- Pay first (so a failed payment never gives a pet), then roll and grant.
	if useOwned then
		data.Eggs[egg.Id] -= 1
	elseif not CurrencyService.Spend(player, egg.Price) then
		return false, "Not enough Meltwater"
	end

	local speciesId, rarity = EggOdds.Roll(egg.Id, luckOf(player), random)
	local pet, why = PetService.Grant(player, speciesId, rarity, false)
	if pet then
		data.Stats.EggsHatched += 1
	end
	if not pet then
		-- Cannot happen after the checks above, but never lose a player's payment: give it back.
		if useOwned then
			data.Eggs[egg.Id] += 1
		else
			CurrencyService.Add(player, egg.Price)
		end
		publish(player, data)
		return false, why or "Could not hatch"
	end
	publish(player, data)
	task.spawn(DataService.SaveNow, player) -- a hatch is saved straight away
	return true, nil, speciesId, rarity
end

-- Stations ----------------------------------------------------------------------

local function buildStation(zone: ZoneConfig.Zone, folder: Folder)
	local eggId = EggOdds.EggOfZone[zone.Id]
	local position = EggOdds.StationPositions[zone.Id]
	local egg = if eggId then EggOdds.Get(eggId) else nil
	if not egg or not position then
		return
	end

	local base = Instance.new("Part")
	base.Name = "Station"
	base.Anchored = true
	base.Size = Vector3.new(5, 3, 5)
	base.Position = position + Vector3.new(0, 1.5, 0)
	base.Color = Color3.fromRGB(120, 150, 175)
	base.Material = Enum.Material.Slate
	base.Parent = folder

	local crystal = Instance.new("Part")
	crystal.Name = "EggDisplay"
	crystal.Shape = Enum.PartType.Ball
	crystal.Anchored = true
	crystal.CanCollide = false
	crystal.Size = Vector3.new(3, 3.8, 3)
	crystal.Position = position + Vector3.new(0, 5, 0)
	crystal.Color = Color3.fromRGB(170, 225, 255)
	crystal.Material = Enum.Material.Neon
	crystal.Transparency = 0.2
	crystal.Parent = base

	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(200, 50)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
	sign.AlwaysOnTop = true
	sign.MaxDistance = 100
	sign.Parent = crystal
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 30, 50)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.Text = `Thaw Station\n{zone.Name}`
	label.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ThawPrompt"
	prompt.ObjectText = "Thaw Station"
	prompt.ActionText = "Thaw eggs"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(function(player)
		if not readyData(player) then
			return
		end
		if not ZoneAccessService.IsUnlocked(player, zone.Id) then
			noticeRemote:FireClient(player, `{zone.Name} is locked. Find its gate to unlock it.`)
			return
		end
		showRemote:FireClient(player, egg.Id)
	end)
end

-- Public API ----------------------------------------------------------------

function EggService.Start()
	noticeRemote = Remotes.Event("Notice")
	showRemote = Remotes.Event("ShowEgg")
	Remotes.Function("ThawEgg").OnServerInvoke = onThaw

	-- The Premium egg is a Robux product. The gate runs before the player is asked to pay (PolicyService check and room
	-- for a pet); the handler hatches it when the purchase is confirmed and tells the client what came out.
	local paidHatchedRemote = Remotes.Event("PaidEggHatched")
	MonetizationService.RegisterProductGate("PremiumEgg", CanBuyPaidEggGate)
	MonetizationService.RegisterProduct("PremiumEgg", function(player: Player): boolean
		local speciesId, rarity = EggService.HatchPaid(player, "PremiumEgg")
		if not speciesId or not rarity then
			return false
		end
		paidHatchedRemote:FireClient(player, speciesId, rarity)
		return true
	end)
	BoostService.OnChanged(function(player)
		eggInfo(player):SetAttribute("EggLuck", luckOf(player))
	end)

	local folder = Instance.new("Folder")
	folder.Name = "ThawStations"
	for _, zone in ZoneConfig.Zones do
		buildStation(zone, folder)
	end
	folder.Parent = workspace

	IceService.OnBlockBroken(onBlockBroken)

	DataService.OnPlayerReady(function(player, data)
		-- An old or edited save: keep only known eggs with sane whole counts.
		for eggId, count in data.Eggs do
			if not EggOdds.Eggs[eggId] or type(count) ~= "number" or count ~= count then
				data.Eggs[eggId] = nil
			else
				data.Eggs[eggId] = math.clamp(math.floor(count), 0, EggOdds.MaxPerEgg)
			end
		end
		publish(player, data)
		task.spawn(lookUpPolicy, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastThaw[player] = nil
		paidRestricted[player] = nil
	end)
end

return EggService
