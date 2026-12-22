--!strict
-- OfferController: two tiles on the right edge of the screen (like the shop offers in the reference games):
--   "Offer": the next game pass you do not own yet, with its price. Tapping asks the server to start the purchase.
--   "Boosts": opens the Shop on its Store tab (boosts, eggs and every pass).
-- The server decides everything about a purchase (MonetizationService); this only asks. Hidden for a pass you own.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local HudLayout = require(script.Parent.HudLayout)
local NotificationController = require(script.Parent.NotificationController)
local ShopController = require(script.Parent.ShopController)

local OfferController = {}

local player = Players.LocalPlayer

local TILE_SIZE = Vector2.new(78, 54)

local function orderedPasses(): { any }
	local list = {}
	for _, pass in MonetizationConfig.Passes do
		table.insert(list, pass)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

local function tile(parent: Instance, name: string, color: Color3, order: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.fromOffset(TILE_SIZE.X, TILE_SIZE.Y)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 13
	b.TextWrapped = true
	b.LayoutOrder = order
	b.Parent = parent
	return b
end

function OfferController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Offers"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 0 -- under the panels
	gui.Parent = player:WaitForChild("PlayerGui")

	local column = Instance.new("Frame")
	column.Name = "OfferColumn"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(1, 0.5)
	HudLayout.OnLayout(function()
		-- beside the touch Melt and jump buttons, not under them
		if HudLayout.IsPortrait() then
			-- portrait: the top right corner is free (the HUD card is on the left)
			column.AnchorPoint = Vector2.new(1, 0)
			column.Position = UDim2.new(1, -8, 0, 8)
		else
			column.AnchorPoint = Vector2.new(1, 0.5)
			column.Position = UDim2.new(1, -(8 + HudLayout.RightInset()), 0.5, UiStyleConfig.OfferColumnOffsetY)
		end
	end)
	column.Size = UDim2.fromOffset(TILE_SIZE.X, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Parent = gui
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.Parent = column

	local offer = tile(column, "OfferTile", Color3.fromRGB(240, 150, 30), 1)
	local boosts = tile(column, "BoostsTile", Color3.fromRGB(150, 90, 220), 2)
	boosts.Text = "Boosts\nand packs"

	local passes = orderedPasses()
	local shown: any = nil
	local priceText: { [string]: string } = {}

	local function priceOf(pass: any): string
		local cached = priceText[pass.Id]
		if cached then
			return cached
		end
		priceText[pass.Id] = `R$ {pass.SuggestedPrice}`
		if pass.PassId ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(pass.PassId, Enum.InfoType.GamePass)
				end)
				if ok and info and info.PriceInRobux then
					priceText[pass.Id] = `R$ {info.PriceInRobux}`
					if shown == pass then
						offer.Text = `{pass.Name}\n{priceText[pass.Id]}`
					end
				end
			end)
		end
		return priceText[pass.Id]
	end

	local function refresh()
		shown = nil
		for _, pass in passes do
			if player:GetAttribute(MonetizationConfig.PassAttributePrefix .. pass.Id) ~= true then
				shown = pass
				break
			end
		end
		offer.Visible = shown ~= nil
		if shown then
			offer.Text = `{shown.Name}\n{priceOf(shown)}`
		end
	end
	player.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, #MonetizationConfig.PassAttributePrefix) == MonetizationConfig.PassAttributePrefix then
			refresh()
		end
	end)
	refresh()

	local busy = false
	offer.Activated:Connect(function()
		local pass = shown
		if not pass or busy then
			return
		end
		busy = true
		task.spawn(function()
			local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Purchase") :: RemoteFunction
			local ok, message = remote:InvokeServer("Pass", pass.Id)
			if type(message) == "string" then
				NotificationController.Show(message, if ok then 4 else 3.5)
			end
			task.wait(1)
			busy = false
		end)
	end)
	boosts.Activated:Connect(function()
		ShopController.Open("Store")
	end)
end

return OfferController
