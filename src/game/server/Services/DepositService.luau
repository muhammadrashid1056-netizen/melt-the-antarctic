--!strict
-- DepositService: selling shards for Meltwater.
--
-- A deposit is a pad on the ground. A player standing on it sells their whole backpack; the server
-- checks who is on which pad every DepositTick, so nothing depends on the client.
-- Each zone has a base deposit beside the spawn (EconomyConfig.BaseDeposits). Players can also place
-- deposits, up to their Deposit Slots; they are in the same list, so anyone can sell at them.
-- Remotes: PlaceDeposit() -> ok, why and PickUpDeposit() -> ok, why (RemoteFunctions). Player
-- attribute DepositsPlaced = how many the player has out.
--
-- Model: ServerStorage.DepositModel (a Model with a PrimaryPart, pivot at the pad's centre on the
-- ground) if it exists, else a placeholder pad with a SELL sign.
-- Remote: Sold(shardCount, meltwater) server -> the seller, for feedback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local MonetizationService = require(script.Parent.MonetizationService)
local UpgradeService = require(script.Parent.UpgradeService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

type Deposit = {
	ZoneId: number,
	Position: Vector3, -- centre of the pad, on the ground
	Model: Model,
	Owner: Player?, -- who placed it; nil for the base deposits
}

local DepositService = {}

local deposits: { Deposit } = {}
local lastSaleAt: { [Player]: number } = {}
local lastPlaceAt: { [Player]: number } = {}
local soldRemote: RemoteEvent

local RIM = 0.55 -- studs: the glowing edge of the pad

local function buildPlaceholder(): Model
	local model = Instance.new("Model")

	-- Unrotated, invisible root at the pad's centre on the ground: the model's pivot.
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.CFrame = CFrame.new(0, 0, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model

	local pad = Instance.new("Part")
	pad.Name = "Pad"
	pad.Shape = Enum.PartType.Cylinder
	-- A cylinder's length runs along X; turn it so the flat face points up.
	pad.Size = Vector3.new(0.6, EconomyConfig.DepositRadius * 2, EconomyConfig.DepositRadius * 2)
	pad.CFrame = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90))
	pad.Color = Color3.fromRGB(60, 200, 140)
	pad.Material = Enum.Material.Neon
	pad.Anchored = true
	pad.CanCollide = false
	pad.CastShadow = false
	pad.Parent = model
	-- Only its rim glows.
	local plate = pad:Clone()
	plate.Name = "Plate"
	plate.Size = Vector3.new(0.7, pad.Size.Y - RIM * 2, pad.Size.Z - RIM * 2)
	plate.CFrame = pad.CFrame * CFrame.new(0.05, 0, 0)
	plate.Color = Color3.fromRGB(34, 104, 96)
	plate.Material = Enum.Material.SmoothPlastic
	plate.Parent = model

	local post = Instance.new("Part")
	post.Name = "SignPost"
	post.Size = Vector3.new(0.6, 8, 0.6)
	post.CFrame = CFrame.new(0, 4, EconomyConfig.DepositRadius + 1)
	post.Color = Color3.fromRGB(90, 70, 55)
	post.Material = Enum.Material.Wood
	post.Anchored = true
	post.Parent = model

	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromScale(8, 2.5)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	sign.MaxDistance = 150
	sign.Parent = post
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 110, 80)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = "SELL SHARDS"
	label.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = label

	model.PrimaryPart = root
	model:SetAttribute("Placeholder", true)
	return model
end

local function createDeposit(zoneId: number, position: Vector3, owner: Player?): Deposit
	local template = ServerStorage:FindFirstChild("DepositModel")
	local model: Model
	if template and template:IsA("Model") and template.PrimaryPart then
		model = template:Clone()
	else
		model = buildPlaceholder()
	end
	model.Name = "Deposit"
	model:PivotTo(CFrame.new(position))
	if owner then
		model:SetAttribute("OwnerUserId", owner.UserId)
	end
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	model.Parent = zoneFolder or workspace
	return { ZoneId = zoneId, Position = position, Model = model, Owner = owner }
end

local function countOwned(player: Player): number
	local n = 0
	for _, deposit in deposits do
		if deposit.Owner == player then
			n += 1
		end
	end
	return n
end

local function publishPlaced(player: Player)
	player:SetAttribute("DepositsPlaced", countOwned(player))
end

local function removeDeposit(deposit: Deposit)
	local index = table.find(deposits, deposit)
	if index then
		table.remove(deposits, index)
	end
	deposit.Model:Destroy()
	if deposit.Owner then
		publishPlaced(deposit.Owner)
	end
end

local function placeCooldownOk(player: Player): boolean
	local now = os.clock()
	local last = lastPlaceAt[player]
	if last and now - last < EconomyConfig.PlaceCooldown then
		return false
	end
	lastPlaceAt[player] = now
	return true
end

-- PlaceDeposit(): puts a deposit on the ground under the caller. The position is taken on the
-- server from the character, never from the client.
local function onPlaceDeposit(player: Player): (boolean, string?)
	if not placeCooldownOk(player) then
		return false, "Too fast"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not data or not character or not root or not root:IsA("BasePart") then
		return false, "Still loading"
	end

	local slots = math.floor(UpgradeService.GetValue(player, "DepositSlots"))
	if countOwned(player) >= slots then
		return false, if slots == 1 then "You can only have 1 deposit out" else `You can only have {slots} deposits out`
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { character }
	local zonesFolder = workspace:FindFirstChild("Zones")
	if zonesFolder then
		table.insert(ignore, zonesFolder)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(EconomyConfig.PlaceGroundReach + 3), 0), params)
	if not hit then
		return false, "Stand on the ground to place a deposit"
	end
	local position = hit.Position

	local zoneId = ZoneConfig.Nearest(position)
	local min, max = ZoneService.GetFieldBounds(zoneId)
	local margin = EconomyConfig.PlaceFieldMargin
	local field = ZoneService.GetField(zoneId)
	if field and (field.Config.OnLand or field.Config.Basin and field.Config.Basin.Cave) then
		-- The ice stands all over the cave or the village: only keep off the pillars and houses.
		if #field:FindNearest(position, EconomyConfig.DepositRadius + margin, 1) > 0 then
			return false, "Too close to the ice"
		end
	elseif position.X > min.X - margin and position.X < max.X + margin and position.Z > min.Z - margin and position.Z < max.Z + margin then
		return false, "Too close to the ice"
	end
	for _, deposit in deposits do
		local offset = deposit.Position - position
		if Vector3.new(offset.X, 0, offset.Z).Magnitude < EconomyConfig.PlaceMinSpacing then
			return false, "Too close to another deposit"
		end
	end

	table.insert(deposits, createDeposit(zoneId, position, player))
	publishPlaced(player)
	return true, nil
end

-- PickUpDeposit(): removes the caller's nearest deposit within PickupRange.
local function onPickUpDeposit(player: Player): (boolean, string?)
	if not placeCooldownOk(player) then
		return false, "Too fast"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false, "Still loading"
	end
	local best: Deposit? = nil
	local bestDistance = EconomyConfig.PickupRange
	for _, deposit in deposits do
		if deposit.Owner == player then
			local distance = (deposit.Position - root.Position).Magnitude
			if distance <= bestDistance then
				best, bestDistance = deposit, distance
			end
		end
	end
	if not best then
		return false, "No deposit of yours nearby"
	end
	removeDeposit(best)
	return true, nil
end

local function isOnDeposit(position: Vector3, deposit: Deposit): boolean
	local offset = position - deposit.Position
	local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return flat <= EconomyConfig.DepositRadius and offset.Y >= -2 and offset.Y <= EconomyConfig.DepositHeight
end

-- The sell multiplier of the zone that drops this shard (falls back to the deposit's zone).
local function sellMultiplierOf(shardId: string, fallback: ZoneConfig.Zone): number
	for _, zone in ZoneConfig.Zones do
		if zone.DropShard == shardId then
			return zone.SellMultiplier
		end
	end
	return fallback.SellMultiplier
end

local function sell(player: Player, zoneId: number)
	local data = DataService.GetData(player)
	local depositZone = ZoneConfig.Zones[zoneId]
	if not data or not depositZone or InventoryService.GetCount(player) <= 0 then
		return
	end
	local contents = InventoryService.TakeAll(player)
	local boost = EconomyConfig.GetSellBoost(data.Refreezes)
	if MonetizationService.OwnsPass(player, "Meltwater2x") then
		boost *= MonetizationConfig.SellMultiplier
	end
	local count = 0
	local value = 0
	for shardId, amount in contents do
		if ShardConfig.Shards[shardId] then
			count += amount
			-- A shard sells for the multiplier of the zone it drops in, wherever it is sold, so carrying
			-- cheap Zone 1 shards to a Zone 2 deposit gains nothing.
			value += ShardConfig.GetSellValue(shardId, sellMultiplierOf(shardId, depositZone)) * amount * boost
		end
	end
	local earned = math.floor(value)
	CurrencyService.Add(player, earned)
	data.Stats.ShardsSold += count
	soldRemote:FireClient(player, count, earned)
end

local function depositTick()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local last = lastSaleAt[player]
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if DataService.IsReady(player) and root and root:IsA("BasePart") and (not last or now - last >= EconomyConfig.SellCooldown) then
			for _, deposit in deposits do
				if isOnDeposit(root.Position, deposit) then
					if InventoryService.GetCount(player) > 0 then
						lastSaleAt[player] = now
						sell(player, deposit.ZoneId)
					end
					break
				end
			end
		end
	end
end

-- Auto-Sell pass: when the backpack is full, sell from anywhere (same price rules; a shard sells for its own zone's
-- multiplier, so the zone given here only matters for unknown shards). Respects the sale cooldown.
local function autoSell(player: Player)
	if not MonetizationService.OwnsPass(player, "AutoSell") or not DataService.IsReady(player) then
		return
	end
	if InventoryService.GetSpace(player) > 0 or InventoryService.GetCount(player) <= 0 then
		return
	end
	local wait = EconomyConfig.SellCooldown - (os.clock() - (lastSaleAt[player] or -100))
	if wait > 0 then
		task.delay(wait + 0.05, autoSell, player)
		return
	end
	lastSaleAt[player] = os.clock()
	sell(player, 1)
end

-- Public API ----------------------------------------------------------------

-- Adds a base deposit pad (no owner, never removed).
function DepositService.AddDeposit(zoneId: number, position: Vector3): Model
	local deposit = createDeposit(zoneId, position, nil)
	table.insert(deposits, deposit)
	return deposit.Model
end

function DepositService.Start()
	soldRemote = Remotes.Event("Sold")
	InventoryService.OnFull(autoSell)
	MonetizationService.OnPassChanged(function(player: Player, passId: string, owns: boolean)
		if passId == "AutoSell" and owns then
			autoSell(player)
		end
	end)

	for zoneId, position in EconomyConfig.BaseDeposits do
		DepositService.AddDeposit(zoneId, position)
	end

	Remotes.Function("PlaceDeposit").OnServerInvoke = onPlaceDeposit
	Remotes.Function("PickUpDeposit").OnServerInvoke = onPickUpDeposit

	-- Placed deposits are not saved: they disappear with their owner.
	Players.PlayerRemoving:Connect(function(player)
		lastSaleAt[player] = nil
		lastPlaceAt[player] = nil
		for i = #deposits, 1, -1 do
			if deposits[i].Owner == player then
				removeDeposit(deposits[i])
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(EconomyConfig.DepositTick)
			depositTick()
		end
	end)
end

return DepositService
