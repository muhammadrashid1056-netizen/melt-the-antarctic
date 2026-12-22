--!strict
-- MonetizationService: game passes and developer products (see MonetizationConfig).
--
-- Passes: ownership is asked from Roblox when the player's data is ready (UserOwnsGamePassAsync), kept in memory, and
-- published as the player attribute "Pass_<Id>" = true for the client. Other services ask OwnsPass(player, id) and can
-- listen with OnPassChanged. A pass bought during play is picked up from PromptGamePassPurchaseFinished.
-- Products: other services register a handler with RegisterProduct(id, handler). ProcessReceipt looks the product up,
-- runs the handler once per PurchaseId (handled ids are saved in data.Receipts, so a repeated receipt never pays twice),
-- saves, and only then says it is granted. If the player or their data is not ready it answers NotProcessedYet.
--
-- Studio only: an item whose Creator Hub id is still 0 can be "bought" as a TEST grant (passes stay on the player for this
-- play session only, never saved). In a live game an id of 0 means "Not on sale yet".
-- Remote: Purchase(kind "Pass"|"Product", id) -> (ok, message). The client only asks; the server decides.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoostService = require(script.Parent.BoostService)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)
local BoostConfig = require(ReplicatedStorage.Shared.Config.BoostConfig)
local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)

local MonetizationService = {}

type ProductHandler = (Player) -> boolean

local owned: { [Player]: { [string]: boolean } } = {}
local testOwned: { [Player]: { [string]: boolean } } = {}
local gates: { [string]: (Player) -> (boolean, string?) } = {}
local handlers: { [string]: ProductHandler } = {}
local listeners: { (Player, string, boolean) -> () } = {}
local lastPurchaseAt: { [Player]: number } = {}

local function isStudio(): boolean
	return RunService:IsStudio()
end

local function publish(player: Player, passId: string)
	local has = (owned[player] and owned[player][passId]) or (testOwned[player] and testOwned[player][passId]) or false
	player:SetAttribute(MonetizationConfig.PassAttributePrefix .. passId, if has then true else nil)
	for _, listener in listeners do
		task.spawn(listener, player, passId, has == true)
	end
end

local function passIdFromRobloxId(robloxId: number): string?
	for id, pass in MonetizationConfig.Passes do
		if pass.PassId ~= 0 and pass.PassId == robloxId then
			return id
		end
	end
	return nil
end

local function productKeyFromRobloxId(robloxId: number): string?
	for id, product in MonetizationConfig.Products do
		if product.ProductId ~= 0 and product.ProductId == robloxId then
			return id
		end
	end
	return nil
end

-- Public API ----------------------------------------------------------------

function MonetizationService.OwnsPass(player: Player, passId: string): boolean
	return (owned[player] ~= nil and owned[player][passId] == true) or (testOwned[player] ~= nil and testOwned[player][passId] == true)
end

-- callback(player, passId, owns): fired when a pass is gained or (a test pass) removed.
function MonetizationService.OnPassChanged(callback: (Player, string, boolean) -> ())
	table.insert(listeners, callback)
end

-- handler(player) -> true when the product was given. It may be called again for the same purchase only if it returned
-- false or errored, never after it returned true.
function MonetizationService.RegisterProduct(productId: string, handler: ProductHandler)
	handlers[productId] = handler
end

-- gate(player) -> (ok, message): runs before a product is prompted for or test-granted. A refusal costs nothing.
function MonetizationService.RegisterProductGate(productKey: string, gate: (Player) -> (boolean, string?))
	gates[productKey] = gate
end

function MonetizationService.HasProduct(productId: string): boolean
	return handlers[productId] ~= nil
end

-- Only for tests that registered a temporary handler.
function MonetizationService.UnregisterProduct(productId: string)
	handlers[productId] = nil
end

-- Studio only: gives or removes a pass for this play session (not saved).
function MonetizationService.SetTestPass(player: Player, passId: string, on: boolean): boolean
	if not isStudio() or not MonetizationConfig.Passes[passId] then
		return false
	end
	local set = testOwned[player]
	if not set then
		set = {}
		testOwned[player] = set
	end
	set[passId] = if on then true else nil
	publish(player, passId)
	return true
end

-- ProcessReceipt, exposed so tests can call it with a made-up receipt.
function MonetizationService.ProcessReceipt(info: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- they left: Roblox asks again when they return
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(info.PurchaseId)
	for _, handled in data.Receipts do
		if handled == purchaseId then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	local key = productKeyFromRobloxId(info.ProductId)
	local handler = if key then handlers[key] else nil
	if not key or not handler then
		warn(`[MonetizationService] no handler for product {info.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok, given = pcall(handler, player)
	if not ok or given ~= true then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	table.insert(data.Receipts, purchaseId)
	while #data.Receipts > MonetizationConfig.ReceiptHistory do
		table.remove(data.Receipts, 1)
	end
	pcall(DataService.SaveNow, player) -- best effort; the id is already in memory
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Remote ----------------------------------------------------------------------

local function onPurchase(player: Player, kind: unknown, id: unknown): (boolean, string?)
	if type(kind) ~= "string" or type(id) ~= "string" then
		return false, "Bad request"
	end
	local now = os.clock()
	if now - (lastPurchaseAt[player] or -10) < 1 then
		return false, nil
	end
	lastPurchaseAt[player] = now
	if not DataService.IsReady(player) then
		return false, "Still loading"
	end

	if kind == "Pass" then
		local pass = MonetizationConfig.Passes[id]
		if not pass then
			return false, "Unknown item"
		end
		if MonetizationService.OwnsPass(player, id) then
			return false, "You already own this"
		end
		if pass.PassId == 0 then
			if isStudio() then
				MonetizationService.SetTestPass(player, id, true)
				return true, `TEST: {pass.Name} unlocked for this play session`
			end
			return false, "Not on sale yet"
		end
		MarketplaceService:PromptGamePassPurchase(player, pass.PassId)
		return true, nil
	elseif kind == "Product" then
		local product = MonetizationConfig.Products[id]
		if not product then
			return false, "Unknown item"
		end
		local gate = gates[id]
		if gate then
			local allowed, why = gate(player)
			if not allowed then
				return false, why or "Not available right now"
			end
		end
		if product.ProductId == 0 then
			if not isStudio() then
				return false, "Not on sale yet"
			end
			local handler = handlers[id]
			if not handler then
				return false, "Coming soon"
			end
			local ok, given = pcall(handler, player)
			if ok and given == true then
				return true, `TEST: {product.Name} given (no Robux spent)`
			end
			return false, "Could not give it right now"
		end
		MarketplaceService:PromptProductPurchase(player, product.ProductId)
		return true, nil
	end
	return false, "Bad request"
end

-- Boost products: buying one starts (or extends) a boost of that kind. The end time is saved in data.PaidBoosts as an
-- os.time() so it survives leaving and rejoining (it keeps counting while offline). Buying again adds the time.
local function startPaidBoost(player: Player, data: DataConfig.PlayerData, product: MonetizationConfig.Product, addSeconds: number)
	local info = product.Boost
	if not info then
		return
	end
	local now = os.time()
	local endsAt = math.max(data.PaidBoosts[info.Kind] or 0, now) + addSeconds
	endsAt = math.min(endsAt, now + BoostConfig.MaxSeconds)
	data.PaidBoosts[info.Kind] = endsAt
	BoostService.Add(player, info.Kind, info.Multiplier, endsAt - now, MonetizationConfig.PaidBoostSourcePrefix .. info.Kind, product.Name)
end

function MonetizationService.Start()
	for id, product in MonetizationConfig.Products do
		if product.Boost then
			MonetizationService.RegisterProduct(id, function(player: Player): boolean
				local data = DataService.GetData(player)
				if not data or not product.Boost then
					return false
				end
				startPaidBoost(player, data, product, product.Boost.Seconds)
				return true
			end)
		end
	end

	MarketplaceService.ProcessReceipt = MonetizationService.ProcessReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, robloxId: number, wasPurchased: boolean)
		local passId = passIdFromRobloxId(robloxId)
		if passId and wasPurchased then
			local set = owned[player]
			if set then
				set[passId] = true
				publish(player, passId)
			end
		end
	end)

	DataService.OnPlayerReady(function(player: Player, data: DataConfig.PlayerData)
		-- Bought boosts that are still running (or came back from a save).
		for _, product in MonetizationConfig.Products do
			local info = product.Boost
			local endsAt = if info then data.PaidBoosts[info.Kind] else nil
			if info and endsAt and endsAt > os.time() then
				BoostService.Add(player, info.Kind, info.Multiplier, endsAt - os.time(), MonetizationConfig.PaidBoostSourcePrefix .. info.Kind, product.Name)
			end
		end
		local set: { [string]: boolean } = {}
		owned[player] = set
		for id, pass in MonetizationConfig.Passes do
			if pass.PassId ~= 0 then
				task.spawn(function()
					local ok, result = pcall(function()
						return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.PassId)
					end)
					if ok and result == true and player.Parent == Players then
						set[id] = true
						publish(player, id)
					end
				end)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		owned[player] = nil
		testOwned[player] = nil
		lastPurchaseAt[player] = nil
	end)

	Remotes.Function("Purchase").OnServerInvoke = onPurchase
end

return MonetizationService
