--!strict
-- EggController: the Thaw Station panel (placeholder looks; the art pass is milestone 8).
-- The server opens it (ShowEgg event, from the station's prompt). It shows the egg, the odds of every pet it can
-- hatch as percentages (BEFORE anything is spent), how many found eggs you hold, and two buttons:
--   "Thaw a found egg" (free, uses one you found) and "Buy and thaw" (costs Meltwater).
-- The odds come from EggOdds.GetOutcomes, the same function the server rolls from, with the player's EggLuck
-- attribute. The server decides everything (distance, price, roll); a result banner shows what hatched.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local SoundController = require(script.Parent.SoundController)
local NotificationController = require(script.Parent.NotificationController)

local EggController = {}

local player = Players.LocalPlayer

local BG = Color3.fromRGB(20, 30, 50)
local ROW = Color3.fromRGB(35, 50, 80)
local GREEN = Color3.fromRGB(60, 170, 100)
local GREY = Color3.fromRGB(80, 90, 105)
local RED = Color3.fromRGB(200, 70, 60)

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = make("TextButton", {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

local function percentText(percent: number): string
	if percent >= 10 then
		return string.format("%.0f%%", percent)
	end
	return string.format("%.1f%%", percent)
end

-- Egg values live on the Folder Player.EggData (the Player's own attribute budget is nearly full).
local function eggAttribute(name: string): any
	local folder = player:FindFirstChild("EggData")
	return if folder then folder:GetAttribute(name) else nil
end

function EggController.Start()
	local gui = make("ScreenGui", { Name = "Eggs", ResetOnSpawn = false, DisplayOrder = 2 }, player:WaitForChild("PlayerGui"))
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local showRemote = remotes:WaitForChild("ShowEgg") :: RemoteEvent
	local thawRemote = remotes:WaitForChild("ThawEgg") :: RemoteFunction

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.92, 0.92),
		BackgroundColor3 = BG,
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(420, 440) }, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	}, panel)

	local title = make("TextLabel", {
		Size = UDim2.new(1, -60, 0, 28),
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local summary = make("TextLabel", {
		Size = UDim2.new(1, -60, 0, 20),
		Position = UDim2.fromOffset(0, 30),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(150, 210, 255),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local close = button(panel, "X", RED)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(44, 40)
	close.TextSize = 18

	make("TextLabel", {
		Text = "What can hatch",
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 60),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(200, 210, 225),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)

	local list = make("Frame", {
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 1, -84 - 130),
		BackgroundTransparency = 1,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)

	local result = make("TextLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -112),
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		Text = "",
	}, panel)

	local thawOwned = button(panel, "", GREEN)
	thawOwned.AnchorPoint = Vector2.new(0, 1)
	thawOwned.Position = UDim2.new(0, 0, 1, -56)
	thawOwned.Size = UDim2.new(1, 0, 0, 48)
	local buy = button(panel, "", GREEN)
	buy.AnchorPoint = Vector2.new(0, 1)
	buy.Position = UDim2.fromScale(0, 1)
	buy.Size = UDim2.new(1, 0, 0, 48)

	local currentEgg: string? = nil
	local busy = false

	local function render()
		local eggId = currentEgg
		local egg = if eggId then EggOdds.Get(eggId) else nil
		if not eggId or not egg then
			return
		end
		title.Text = egg.DisplayName
		local owned = (eggAttribute("Egg_" .. eggId) :: number?) or 0
		local meltwater = (player:GetAttribute("Meltwater") :: number?) or 0
		local luck = (eggAttribute("EggLuck") :: number?) or 1
		summary.Text = `Found eggs: {owned}  ·  Meltwater: {Format.Short(meltwater)}`

		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for index, outcome in EggOdds.GetOutcomes(eggId, luck) do
			local species = PetConfig.Get(outcome.Species)
			local rarity = PetConfig.GetRarity(outcome.Rarity)
			local row = make("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = ROW, LayoutOrder = index }, list)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
			make("Frame", {
				Size = UDim2.new(0, 6, 1, 0),
				BackgroundColor3 = if rarity then rarity.Color else GREY,
				BorderSizePixel = 0,
			}, row)
			make("TextLabel", {
				Position = UDim2.fromOffset(14, 0),
				Size = UDim2.new(1, -90, 1, 0),
				BackgroundTransparency = 1,
				Text = `{species.DisplayName}  ·  {if rarity then rarity.Id else "?"}`,
				TextColor3 = if rarity then rarity.Color else Color3.new(1, 1, 1),
				Font = Enum.Font.GothamMedium,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			make("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -8, 0, 0),
				Size = UDim2.fromOffset(70, 34),
				BackgroundTransparency = 1,
				Text = percentText(outcome.Percent),
				TextColor3 = Color3.new(1, 1, 1),
				Font = Enum.Font.GothamBold,
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, row)
		end

		thawOwned.Text = if owned > 0 then `Thaw a found egg ({owned})` else "No found eggs"
		thawOwned.BackgroundColor3 = if owned > 0 then GREEN else GREY
		buy.Text = `Buy and thaw  ·  {Format.Short(egg.Price)} Meltwater`
		buy.BackgroundColor3 = if meltwater >= egg.Price then GREEN else GREY
	end

	local function thaw(useOwned: boolean)
		local eggId = currentEgg
		if busy or not eggId then
			return
		end
		busy = true
		task.spawn(function()
			local ok, message, speciesId, rarity = thawRemote:InvokeServer(eggId, useOwned)
			busy = false
			if ok and type(speciesId) == "string" and type(rarity) == "number" and PetConfig.Species[speciesId] then
				local rarityInfo = PetConfig.GetRarity(rarity)
				SoundController.Play("Hatch")
				result.Text = `Hatched: {PetConfig.Get(speciesId).DisplayName} ({if rarityInfo then rarityInfo.Id else "?"})!`
				result.TextColor3 = if rarityInfo then rarityInfo.Color else Color3.new(1, 1, 1)
			elseif type(message) == "string" then
				result.Text = message
				result.TextColor3 = Color3.fromRGB(255, 130, 110)
			end
			render()
		end)
	end

	thawOwned.Activated:Connect(function()
		thaw(true)
	end)
	buy.Activated:Connect(function()
		thaw(false)
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	showRemote.OnClientEvent:Connect(function(eggId: unknown)
		if type(eggId) == "string" and EggOdds.Get(eggId) then
			currentEgg = eggId
			result.Text = ""
			panel.Visible = true
			render()
		end
	end)

	-- Keep the numbers current while the panel is open.
	local function refreshIfOpen()
		if panel.Visible then
			render()
		end
	end
	player.AttributeChanged:Connect(refreshIfOpen)
	local function watchData(folder: Instance)
		folder.AttributeChanged:Connect(refreshIfOpen)
	end
	local existingData = player:FindFirstChild("EggData")
	if existingData then
		watchData(existingData)
	end
	player.ChildAdded:Connect(function(child)
		if child.Name == "EggData" then
			watchData(child)
		end
	end)
end

return EggController
