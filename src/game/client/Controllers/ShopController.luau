--!strict
-- ShopController: the shop screen (placeholder looks; the art pass is milestone 8).
--   A "Shop" button on the left edge and the B key open it; four tabs: Upgrades, Tools, Refreeze and Store (Robux).
--   Upgrades: level, current -> next value, price.   Tools: buy, level up (price), equip.
-- Reads replicated player attributes only (Meltwater, Upgrade_<Id>, ToolLevel_<Id>, EquippedTool).
-- Purchases go through the BuyUpgrade, BuyTool and LevelUpTool remotes; the server
-- decides everything and replies ok or a reason, which is shown as a banner.
-- Sized for phones first: the panel fills most of a small screen and the list scrolls.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Util.Format)
local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local StormRingConfig = require(ReplicatedStorage.Shared.Config.StormRingConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local NotificationController = require(script.Parent.NotificationController)

local HudLayout = require(script.Parent.HudLayout)

local ShopController = {}

local player = Players.LocalPlayer

local PANEL_COLOR = Color3.fromRGB(20, 35, 55)
local ROW_COLOR = Color3.fromRGB(35, 60, 90)
local TAB_ON = Color3.fromRGB(60, 120, 190)
local TAB_OFF = Color3.fromRGB(35, 60, 90)
local BUY_COLOR = Color3.fromRGB(60, 170, 90)
local DISABLED_COLOR = Color3.fromRGB(80, 90, 105)
local EQUIP_COLOR = Color3.fromRGB(80, 140, 220)
local TEXT_DIM = Color3.fromRGB(190, 215, 235)

local MULTIPLIERS: { [string]: boolean } = { MiningYield = true, MeltPower = true }

local gui: ScreenGui
local panel: Frame
local tabButtons: { [string]: TextButton } = {}
local lists: { [string]: ScrollingFrame } = {}
local activeTab = "Upgrades"
local refreshPending = false
local requestRefresh: () -> () -- defined below, after refresh

local rowUpdaters: { () -> () } = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number, color: Color3): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = position
	t.Font = Enum.Font.GothamBold
	t.TextSize = textSize
	t.TextColor3 = color
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Parent = parent
	return t
end

local function button(parent: Instance, name: string, size: UDim2, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = position
	b.AutoButtonColor = true
	b.BackgroundColor3 = BUY_COLOR
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	corner(b, 8)
	b.Parent = parent
	return b
end

local function meltwater(): number
	local value = player:GetAttribute("Meltwater")
	return if type(value) == "number" then value else 0
end

local function attrNumber(name: string, default: number): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function trimmed(n: number): string
	local s = string.format("%.2f", n)
	s = string.gsub(string.gsub(s, "0+$", ""), "%.$", "")
	return s
end

local function formatValue(upgradeId: string, value: number): string
	local unit = UpgradeConfig.Get(upgradeId).Unit
	if unit then
		return `+{trimmed(value)} {unit}`
	end
	return (if MULTIPLIERS[upgradeId] then "x" else "") .. trimmed(value)
end

-- Runs a purchase remote without blocking the UI; shows the reason if the server says no.
local function invoke(remoteName: string, id: string)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(remoteName) :: RemoteFunction
		local ok, why = remote:InvokeServer(id)
		if not ok and type(why) == "string" then
			NotificationController.Show(why)
		end
	end)
end

local function setBuy(b: TextButton, label: string, price: number?, enabled: boolean)
	if price then
		b.Text = `{label}\n{Format.Short(price)}`
	else
		b.Text = label
	end
	b.BackgroundColor3 = if enabled then BUY_COLOR else DISABLED_COLOR
end

local function makeRow(list: ScrollingFrame, order: number, height: number): Frame
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, height)
	row.BackgroundColor3 = ROW_COLOR
	corner(row, 10)
	row.Parent = list
	return row
end

local function buildUpgradeRow(list: ScrollingFrame, upgrade: UpgradeConfig.Upgrade)
	local row = makeRow(list, upgrade.Order, 76)
	local title = text(row, "Title", UDim2.new(1, -130, 0, 22), UDim2.fromOffset(10, 6), 17, Color3.new(1, 1, 1))
	local desc = text(row, "Desc", UDim2.new(1, -130, 0, 18), UDim2.fromOffset(10, 28), 13, TEXT_DIM)
	desc.Text = upgrade.Description
	local values = text(row, "Values", UDim2.new(1, -130, 0, 20), UDim2.fromOffset(10, 48), 15, Color3.fromRGB(150, 230, 190))
	local buy = button(row, "Buy", UDim2.fromOffset(110, 56), UDim2.new(1, -120, 0.5, -28))

	buy.Activated:Connect(function()
		invoke("BuyUpgrade", upgrade.Id)
	end)

	table.insert(rowUpdaters, function()
		row.Visible = not upgrade.Needs or attrNumber("ToolLevel_" .. upgrade.Needs, 0) > 0
		local level = attrNumber("Upgrade_" .. upgrade.Id, 0)
		title.Text = `{upgrade.DisplayName}  Lv {level}/{upgrade.MaxLevel}`
		local cost = UpgradeConfig.GetCost(upgrade.Id, level)
		if cost then
			local now = UpgradeConfig.GetValue(upgrade.Id, level)
			local nextValue = UpgradeConfig.GetValue(upgrade.Id, level + 1)
			values.Text = `{formatValue(upgrade.Id, now)}  >  {formatValue(upgrade.Id, nextValue)}`
			setBuy(buy, "Buy", cost, meltwater() >= cost)
		else
			values.Text = formatValue(upgrade.Id, UpgradeConfig.GetValue(upgrade.Id, level))
			setBuy(buy, "Max", nil, false)
		end
	end)
end

local function buildToolRow(list: ScrollingFrame, tool: ToolConfig.Tool)
	local row = makeRow(list, tool.Order, 96)
	local title = text(row, "Title", UDim2.new(1, -130, 0, 22), UDim2.fromOffset(10, 6), 17, Color3.new(1, 1, 1))
	local stats = text(row, "Stats", UDim2.new(1, -130, 0, 60), UDim2.fromOffset(10, 30), 13, TEXT_DIM)
	stats.TextWrapped = true
	stats.TextYAlignment = Enum.TextYAlignment.Top
	local main = button(row, "Main", UDim2.fromOffset(110, 42), UDim2.new(1, -120, 0, 6))
	local equip = button(row, "Equip", UDim2.fromOffset(110, 34), UDim2.new(1, -120, 0, 54))
	equip.BackgroundColor3 = EQUIP_COLOR

	main.Activated:Connect(function()
		if attrNumber("ToolLevel_" .. tool.Id, 0) > 0 then
			invoke("LevelUpTool", tool.Id)
		else
			invoke("BuyTool", tool.Id)
		end
	end)
	equip.Activated:Connect(function()
		if player:GetAttribute("EquippedTool") ~= tool.Id then
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EquipTool") :: RemoteEvent):FireServer(tool.Id)
		end
	end)

	table.insert(rowUpdaters, function()
		local level = attrNumber("ToolLevel_" .. tool.Id, 0)
		local shownLevel = math.max(level, 1)
		local damage = ToolConfig.GetDamage(tool.Id, shownLevel)
		local perSecond = damage * tool.HitsPerSecond * MeltConfig.GetBrush(tool.Id).Power -- what really goes, so tools compare fairly
		stats.Text = `{tool.Feel}\nMelts {if perSecond < 1000 then trimmed(perSecond) else Format.Short(perSecond)}/s  ·  Range {tool.Range}`
		-- What the next stronger form brings.
		local nextForm = tool.Forms and tool.Forms[ToolConfig.GetForm(shownLevel)]
		if nextForm then
			stats.Text ..= `\nLevel {ToolConfig.FormLevels[ToolConfig.GetForm(shownLevel)]}: {nextForm}`
		end
		if tool.Chain then
			local jumps, range = StormRingConfig.GetChain(ToolConfig.GetForm(shownLevel), attrNumber("Upgrade_StormReach", 0), attrNumber("Upgrade_StormChain", 0))
			stats.Text = string.gsub(stats.Text, "Range %d+", `{jumps} jumps of up to {range} studs`)
		end
		if level > 0 then
			title.Text = `{tool.DisplayName}  Lv {level}/{ToolConfig.MaxLevel}`
			local cost = ToolConfig.GetLevelCost(tool.Id, level)
			if cost then
				setBuy(main, "Level up", cost, meltwater() >= cost)
			else
				setBuy(main, "Max", nil, false)
			end
			local equipped = player:GetAttribute("EquippedTool") == tool.Id
			equip.Visible = not tool.Worn
			equip.Text = if equipped then "Equipped" else "Equip"
			equip.BackgroundColor3 = if equipped then DISABLED_COLOR else EQUIP_COLOR
		elseif tool.Worn then
			title.Text = tool.DisplayName
			stats.Text = `{tool.Feel}\nHidden in the {ZoneConfig.Get(StormRingConfig.Zone).Name}.`
			setBuy(main, "Find it", nil, false)
			equip.Visible = false
		else
			title.Text = tool.DisplayName
			setBuy(main, "Buy", tool.Price, meltwater() >= tool.Price)
			equip.Visible = false
		end
	end)
end

-- The Refreeze tab: what it does, the sell boost now and after, and a two-step button
-- ("Refreeze" then "Confirm refreeze"). The server runs the same two steps and checks them.
local function buildRefreezeRow(list: ScrollingFrame)
	local row = makeRow(list, 1, 230)
	local info = text(row, "Info", UDim2.new(1, -20, 0, 130), UDim2.fromOffset(10, 8), 15, Color3.new(1, 1, 1))
	info.TextWrapped = true
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextTruncate = Enum.TextTruncate.None
	local go = button(row, "Go", UDim2.new(1, -20, 0, 52), UDim2.new(0, 10, 1, -62))
	go.TextSize = 17

	local confirming = false
	local requestId = 0

	local function minZone(): number
		return EconomyConfig.RefreezeMinZone
	end

	local function setConfirming(on: boolean)
		confirming = on
		requestId += 1
		if on then
			local mine = requestId
			-- The server's confirm window; drop back to the first step when it runs out.
			task.delay(EconomyConfig.RefreezeConfirmWindow, function()
				if confirming and requestId == mine then
					setConfirming(false)
					requestRefresh()
				end
			end)
		end
	end

	go.Activated:Connect(function()
		task.spawn(function()
			local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Refreeze") :: RemoteFunction
			local ok, message = remote:InvokeServer(if confirming then "confirm" else "request")
			if not ok then
				setConfirming(false)
				if type(message) == "string" then
					NotificationController.Show(message)
				end
			elseif confirming then
				setConfirming(false)
				if type(message) == "string" then
					NotificationController.Show(message, 4)
				end
			else
				setConfirming(true)
			end
			requestRefresh()
		end)
	end)

	table.insert(rowUpdaters, function()
		local count = attrNumber("Refreezes", 0)
		local highest = attrNumber("HighestZone", 1)
		local nowBoost = EconomyConfig.GetSellBoost(count)
		local nextBoost = EconomyConfig.GetSellBoost(count + 1)
		info.Text = `Refreeze resets your Meltwater, tools and zone unlocks. You keep your upgrades and gain a permanent sell boost.\n\nRefreezes: {count}\nSell boost: x{trimmed(nowBoost)}  >  x{trimmed(nextBoost)}`
		if highest < minZone() then
			go.Text = `Unlock zone {minZone()} first`
			go.BackgroundColor3 = DISABLED_COLOR
		elseif confirming then
			go.Text = "Confirm refreeze"
			go.BackgroundColor3 = Color3.fromRGB(200, 70, 60)
		else
			go.Text = "Refreeze"
			go.BackgroundColor3 = BUY_COLOR
		end
	end)
end

-- The Store tab: game passes and developer products (MonetizationConfig). Buying only asks the server, which prompts
-- Roblox (or, in Studio while an id is still 0, gives a clearly marked TEST item). Owned passes show "Owned".
local function buildStoreSection(list: ScrollingFrame, order: number, title: string)
	local header = text(list, "Section", UDim2.new(1, 0, 0, 24), UDim2.new(), 17, Color3.fromRGB(255, 220, 120))
	header.LayoutOrder = order
	header.Text = title
end

-- Paid eggs: the odds of every pet are shown BEFORE the purchase can be confirmed (and the server refuses the
-- purchase for players whose region or age does not allow paid random items; the row says so).
local eggOddsDialog: Frame? = nil

local function eggDataValue(name: string): any
	local folder = player:FindFirstChild("EggData")
	return if folder then folder:GetAttribute(name) else nil
end

local function paidEggState(): string -- "ok", "restricted" or "checking"
	local restricted = eggDataValue("PaidEggsRestricted")
	if restricted == false then
		return "ok"
	end
	return if restricted == true then "restricted" else "checking"
end

local function showEggOdds(item: any, confirm: () -> ())
	if eggOddsDialog then
		eggOddsDialog:Destroy()
	end
	local dialog = Instance.new("Frame")
	dialog.Name = "EggOdds"
	dialog.Size = UDim2.fromScale(1, 1)
	dialog.BackgroundColor3 = PANEL_COLOR
	dialog.ZIndex = 20
	corner(dialog, 12)
	dialog.Parent = panel
	eggOddsDialog = dialog

	local title = text(dialog, "Title", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(12, 10), 20, Color3.new(1, 1, 1))
	title.Text = item.Name
	title.ZIndex = 21
	local note = text(dialog, "Note", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 38), 13, TEXT_DIM)
	note.Text = "This is a random item. One pet hatches when you buy. Your chances:"
	note.TextWrapped = true
	note.TextTruncate = Enum.TextTruncate.None
	note.ZIndex = 21

	local luck = eggDataValue("EggLuck")
	local y = 76
	for _, outcome in EggOdds.GetOutcomes("PremiumEgg", if type(luck) == "number" then luck else 1) do
		local species = PetConfig.Get(outcome.Species)
		local rarity = PetConfig.GetRarity(outcome.Rarity)
		local line = text(dialog, "Outcome", UDim2.new(1, -90, 0, 22), UDim2.fromOffset(12, y), 15, if rarity then rarity.Color else Color3.new(1, 1, 1))
		line.Text = `{species.DisplayName}  ·  {if rarity then rarity.Id else "?"}`
		line.ZIndex = 21
		local pct = text(dialog, "Percent", UDim2.fromOffset(70, 22), UDim2.new(1, -82, 0, y), 15, Color3.new(1, 1, 1))
		pct.TextXAlignment = Enum.TextXAlignment.Right
		pct.Text = if outcome.Percent >= 10 then string.format("%.0f%%", outcome.Percent) else string.format("%.1f%%", outcome.Percent)
		pct.ZIndex = 21
		y += 24
	end

	local state = paidEggState()
	local confirmButton = button(dialog, "Confirm", UDim2.new(0.5, -18, 0, 44), UDim2.new(0.5, 6, 1, -56))
	confirmButton.ZIndex = 21
	confirmButton.Text = if state == "ok" then "Buy" elseif state == "restricted" then "Not available for you" else "Checking..."
	if state ~= "ok" then
		confirmButton.BackgroundColor3 = DISABLED_COLOR
		confirmButton.Active = false
	end
	local cancel = button(dialog, "Cancel", UDim2.new(0.5, -18, 0, 44), UDim2.new(0, 12, 1, -56))
	cancel.ZIndex = 21
	cancel.Text = "Cancel"
	cancel.BackgroundColor3 = DISABLED_COLOR
	cancel.Activated:Connect(function()
		dialog:Destroy()
		eggOddsDialog = nil
	end)
	confirmButton.Activated:Connect(function()
		if paidEggState() ~= "ok" then
			return
		end
		dialog:Destroy()
		eggOddsDialog = nil
		confirm()
	end)
end

local function buildStoreRow(list: ScrollingFrame, order: number, kind: string, item: any, robloxId: number)
	local row = makeRow(list, order, 84)
	local name = text(row, "Title", UDim2.new(1, -130, 0, 22), UDim2.fromOffset(10, 6), 17, Color3.new(1, 1, 1))
	name.Text = item.Name
	local desc = text(row, "Desc", UDim2.new(1, -130, 0, 34), UDim2.fromOffset(10, 28), 13, TEXT_DIM)
	desc.Text = item.Description
	desc.TextWrapped = true
	desc.TextYAlignment = Enum.TextYAlignment.Top
	desc.TextTruncate = Enum.TextTruncate.None
	local price = text(row, "Price", UDim2.new(1, -130, 0, 18), UDim2.fromOffset(10, 62), 14, Color3.fromRGB(150, 230, 190))
	local buy = button(row, "Buy", UDim2.fromOffset(110, 56), UDim2.new(1, -120, 0.5, -28))

	price.Text = if robloxId == 0 then `TEST (suggested R$ {item.SuggestedPrice})` else "..."
	if robloxId ~= 0 then
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(robloxId, if kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
			end)
			if ok and info and info.PriceInRobux then
				price.Text = `R$ {info.PriceInRobux}`
			else
				price.Text = `R$ {item.SuggestedPrice}`
			end
		end)
	end

	local function purchase()
		task.spawn(function()
			local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Purchase") :: RemoteFunction
			local ok, message = remote:InvokeServer(kind, item.Id)
			if type(message) == "string" then
				NotificationController.Show(message, if ok then 4 else 3.5)
			end
		end)
	end
	local isPaidEgg = kind == "Product" and item.Id == "PremiumEgg"
	buy.Activated:Connect(function()
		if isPaidEgg then
			showEggOdds(item, purchase) -- odds first, then the player confirms
		else
			purchase()
		end
	end)

	table.insert(rowUpdaters, function()
		if kind == "Pass" and player:GetAttribute(MonetizationConfig.PassAttributePrefix .. item.Id) == true then
			buy.Text = "Owned"
			buy.BackgroundColor3 = DISABLED_COLOR
			buy.Active = false
		elseif isPaidEgg and paidEggState() == "restricted" then
			buy.Text = "Not available"
			buy.BackgroundColor3 = DISABLED_COLOR
			buy.Active = false
		else
			buy.Text = if isPaidEgg then "See odds" else "Buy"
			buy.BackgroundColor3 = BUY_COLOR
			buy.Active = true
		end
	end)
end

local function buildStore(list: ScrollingFrame)
	task.spawn(function()
		local hatched = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PaidEggHatched") :: RemoteEvent
		hatched.OnClientEvent:Connect(function(speciesId: unknown, rarityIndex: unknown)
			if type(speciesId) == "string" and type(rarityIndex) == "number" and PetConfig.Species[speciesId] then
				local rarity = PetConfig.GetRarity(rarityIndex)
				NotificationController.Show(`Hatched: {PetConfig.Get(speciesId).DisplayName} ({if rarity then rarity.Id else "?"})!`, 5, if rarity then rarity.Color else nil)
			end
		end)
	end)
	buildStoreSection(list, 0, "Game passes (yours forever)")
	for index, pass in MonetizationConfig.SortedPasses() do
		buildStoreRow(list, index, "Pass", pass, pass.PassId)
	end
	buildStoreSection(list, 100, "Boosts and eggs")
	for index, product in MonetizationConfig.SortedProducts() do
		buildStoreRow(list, 100 + index, "Product", product, product.ProductId)
	end
end

local function refresh()
	for _, update in rowUpdaters do
		update()
	end
	for name, b in tabButtons do
		b.BackgroundColor3 = if name == activeTab then TAB_ON else TAB_OFF
		lists[name].Visible = name == activeTab
	end
end

-- Coalesces bursts of attribute changes into one refresh, and only while the shop is open.
function requestRefresh()
	if refreshPending or not panel.Visible then
		return
	end
	refreshPending = true
	task.defer(function()
		refreshPending = false
		refresh()
	end)
end

local function setOpen(open: boolean)
	panel.Visible = open
	if open then
		refresh()
	end
end

local function makeList(name: string, parent: Instance): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.Name = name
	list.Size = UDim2.new(1, 0, 1, -92)
	list.Position = UDim2.fromOffset(0, 92)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10) -- room for the scroll bar
	pad.Parent = list
	list.Parent = parent
	return list
end

local function buildInput(openButton: GuiButton)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage

	local context = Instance.new("InputContext")
	context.Name = "ShopContext"
	local toggle = Instance.new("InputAction")
	toggle.Name = "ToggleShop"
	toggle.Type = Enum.InputActionType.Bool
	local key = Instance.new("InputBinding")
	key.Name = "KeyboardBinding"
	key.KeyCode = Enum.KeyCode.B
	key.Parent = toggle
	toggle.Parent = context
	context.Parent = inputs

	toggle.Pressed:Connect(function()
		setOpen(not panel.Visible)
	end)
	openButton.Activated:Connect(function()
		setOpen(not panel.Visible)
	end)
end

-- Opens the shop, on one of its tabs when given ("Upgrades", "Tools", "Refreeze" or "Store").
function ShopController.Open(tab: string?)
	if not panel then
		return
	end
	if tab and lists[tab] then
		activeTab = tab
	end
	setOpen(true)
end

function ShopController.Start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1 -- above the deposit buttons
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Open button: left edge, middle of the screen, clear of the HUD and the touch melt buttons.
	local openButton = Instance.new("TextButton")
	openButton.Name = "OpenShop"
	openButton.BackgroundColor3 = Color3.fromRGB(255, 140, 50)
	openButton.Text = "Shop"
	HudLayout.Dock(openButton, 1)
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.Font = Enum.Font.GothamBold
	openButton.TextSize = 18
	corner(openButton, 12)
	openButton.Parent = gui

	-- The panel: up to 460x440, otherwise 92% of the screen.
	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.92, 0.92)
	panel.BackgroundColor3 = PANEL_COLOR
	panel.Visible = false
	corner(panel, 14)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(460, 440)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = panel
	panel.Parent = gui

	local header = text(panel, "Title", UDim2.new(1, -60, 0, 30), UDim2.fromOffset(0, 0), 22, Color3.new(1, 1, 1))
	header.Text = "Shop"
	local wallet = text(panel, "Wallet", UDim2.new(1, -60, 0, 20), UDim2.fromOffset(0, 30), 16, Color3.fromRGB(90, 190, 255))
	local closeButton = button(panel, "Close", UDim2.fromOffset(44, 44), UDim2.new(1, -44, 0, 0))
	closeButton.Text = "X"
	closeButton.TextSize = 20
	closeButton.BackgroundColor3 = Color3.fromRGB(200, 70, 60)
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)

	-- Tabs
	local tabNames = { "Upgrades", "Tools", "Refreeze", "Store" }
	for i, name in tabNames do
		local count = #tabNames
		local tab = button(panel, name .. "Tab", UDim2.new(1 / count, -6, 0, 34), UDim2.new((i - 1) / count, if i == 1 then 0 else 4 * (i - 1), 0, 54))
		tab.Text = name
		tab.TextSize = 15
		tab.Activated:Connect(function()
			activeTab = name
			refresh()
		end)
		tabButtons[name] = tab
		lists[name] = makeList(name .. "List", panel)
	end

	local upgrades: { UpgradeConfig.Upgrade } = {}
	for _, upgrade in UpgradeConfig.Upgrades do
		table.insert(upgrades, upgrade)
	end
	table.sort(upgrades, function(a, b)
		return a.Order < b.Order
	end)
	for _, upgrade in upgrades do
		buildUpgradeRow(if upgrade.Needs then lists.Tools else lists.Upgrades, upgrade)
	end
	local tools: { ToolConfig.Tool } = {}
	for _, tool in ToolConfig.Tools do
		table.insert(tools, tool)
	end
	table.sort(tools, function(a, b)
		return a.Order < b.Order
	end)
	for _, tool in tools do
		buildToolRow(lists.Tools, tool)
	end

	buildRefreezeRow(lists.Refreeze)
	buildStore(lists.Store)

	table.insert(rowUpdaters, function()
		wallet.Text = `Meltwater: {Format.Short(meltwater())}`
	end)

	player.AttributeChanged:Connect(requestRefresh)
	buildInput(openButton)
end

return ShopController
