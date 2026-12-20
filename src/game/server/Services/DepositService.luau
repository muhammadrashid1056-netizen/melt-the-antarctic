--!strict
-- DepositService: selling shards for Meltwater.
--
-- A deposit is a pad on the ground. A player standing on it sells their whole backpack; the server
-- checks who is on which pad every DepositTick, so nothing depends on the client.
-- Each zone has a base deposit beside the spawn (EconomyConfig.BaseDeposits). Placeable deposits
-- (milestone 3) will be added to the same list.
--
-- Model: ServerStorage.DepositModel (a Model with a PrimaryPart, pivot at the pad's centre on the
-- ground) if it exists, else a placeholder pad with a SELL sign.
-- Remote: Sold(shardCount, meltwater) server -> the seller, for feedback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

type Deposit = {
	ZoneId: number,
	Position: Vector3, -- centre of the pad, on the ground
	Model: Model,
}

local DepositService = {}

local deposits: { Deposit } = {}
local lastSaleAt: { [Player]: number } = {}
local soldRemote: RemoteEvent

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

local function createDeposit(zoneId: number, position: Vector3): Deposit
	local template = ServerStorage:FindFirstChild("DepositModel")
	local model: Model
	if template and template:IsA("Model") and template.PrimaryPart then
		model = template:Clone()
	else
		model = buildPlaceholder()
	end
	model.Name = "Deposit"
	model:PivotTo(CFrame.new(position))
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	model.Parent = zoneFolder or workspace
	return { ZoneId = zoneId, Position = position, Model = model }
end

local function isOnDeposit(position: Vector3, deposit: Deposit): boolean
	local offset = position - deposit.Position
	local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return flat <= EconomyConfig.DepositRadius and offset.Y >= -2 and offset.Y <= EconomyConfig.DepositHeight
end

local function sell(player: Player, deposit: Deposit)
	local data = DataService.GetData(player)
	local zone = ZoneConfig.Zones[deposit.ZoneId]
	if not data or not zone or InventoryService.GetCount(player) <= 0 then
		return
	end
	local contents = InventoryService.TakeAll(player)
	local boost = EconomyConfig.GetSellBoost(data.Refreezes)
	local count = 0
	local value = 0
	for shardId, amount in contents do
		if ShardConfig.Shards[shardId] then
			count += amount
			value += ShardConfig.GetSellValue(shardId, zone.SellMultiplier) * amount * boost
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
						sell(player, deposit)
					end
					break
				end
			end
		end
	end
end

-- Public API ----------------------------------------------------------------

-- Adds a deposit pad. Used for the base deposits now and placeable deposits later.
function DepositService.AddDeposit(zoneId: number, position: Vector3): Model
	local deposit = createDeposit(zoneId, position)
	table.insert(deposits, deposit)
	return deposit.Model
end

function DepositService.Start()
	soldRemote = Remotes.Event("Sold")

	for zoneId, position in EconomyConfig.BaseDeposits do
		DepositService.AddDeposit(zoneId, position)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastSaleAt[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(EconomyConfig.DepositTick)
			depositTick()
		end
	end)
end

return DepositService
