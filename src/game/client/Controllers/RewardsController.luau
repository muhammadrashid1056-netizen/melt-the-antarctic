--!strict
-- RewardsController: the "Rewards" button (bottom left, with a dot while something can be claimed) and its panel:
-- the 7-day login streak and the playtime gifts. Reads the Folder Player.RewardData (DailyRewardService); the claim
-- buttons call the ClaimDaily and ClaimPlaytime remotes and the server decides. Placeholder looks (art pass, task 14).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local NotificationController = require(script.Parent.NotificationController)

local RewardsController = {}

local player = Players.LocalPlayer

local BG = Color3.fromRGB(20, 35, 55)
local ROW = Color3.fromRGB(35, 60, 90)
local GREEN = Color3.fromRGB(60, 170, 90)
local GREY = Color3.fromRGB(80, 90, 105)
local GOLD = Color3.fromRGB(255, 200, 80)
local DIM = Color3.fromRGB(190, 215, 235)

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function round(parent: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number, color: Color3): TextLabel
	return make("TextLabel", {
		Text = text,
		Size = size,
		Position = position,
		BackgroundTransparency = 1,
		TextColor3 = color,
		Font = Enum.Font.GothamBold,
		TextSize = textSize,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = make("TextButton", {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
	}, parent)
	round(b, 8)
	return b
end

local function formatTime(seconds: number): string
	local whole = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

function RewardsController.Start()
	local gui = make("ScreenGui", { Name = "Rewards", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local claimDaily = remotes:WaitForChild("ClaimDaily") :: RemoteFunction
	local claimPlaytime = remotes:WaitForChild("ClaimPlaytime") :: RemoteFunction
	local data = player:WaitForChild("RewardData")

	local open = button(gui, "Rewards", Color3.fromRGB(200, 120, 40))
	open.Name = "Open"
	open.AnchorPoint = Vector2.new(0, 1)
	open.Position = UDim2.new(0, 12, 1, -12)
	open.Size = UDim2.fromOffset(96, 44)
	local dot = make("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Color3.fromRGB(230, 60, 60),
		Visible = false,
	}, open)
	round(dot, 8)

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.92, 0.92),
		BackgroundColor3 = BG,
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(440, 470) }, panel)
	round(panel, 12)
	make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, panel)

	label(panel, "Rewards", UDim2.new(1, -60, 0, 28), UDim2.new(), 22, Color3.new(1, 1, 1))
	local close = button(panel, "X", Color3.fromRGB(200, 70, 60))
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(44, 36)

	-- Daily streak ------------------------------------------------------------
	local streakTitle = label(panel, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 40), 15, GOLD)
	local dayRow = make("Frame", { Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1 }, panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, dayRow)
	local dayBoxes: { Frame } = {}
	for index = 1, #DailyRewardConfig.Days do
		local box = make("Frame", { LayoutOrder = index, Size = UDim2.new(1 / #DailyRewardConfig.Days, -4, 1, 0), BackgroundColor3 = ROW }, dayRow)
		round(box, 6)
		local text = make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = `Day {index}{if DailyRewardConfig.Days[index].BoostKind then "\n+Boost" else ""}`,
			TextColor3 = Color3.new(1, 1, 1),
			Font = Enum.Font.GothamBold,
			TextSize = 12,
		}, box)
		text.Name = "Text"
		dayBoxes[index] = box
	end
	local claim = button(panel, "", GREEN)
	claim.Position = UDim2.fromOffset(0, 130)
	claim.Size = UDim2.new(1, 0, 0, 44)
	local vipNote = label(panel, "", UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 178), 13, DIM)

	-- Playtime gifts -----------------------------------------------------------
	label(panel, "Playtime gifts (this visit)", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 206), 15, Color3.new(1, 1, 1))
	local list = make("Frame", { Position = UDim2.fromOffset(0, 230), Size = UDim2.new(1, 0, 1, -230), BackgroundTransparency = 1 }, panel)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local giftRows: { { Label: TextLabel, Button: TextButton } } = {}
	for index, gift in DailyRewardConfig.Playtime do
		local row = make("Frame", { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = ROW }, list)
		round(row, 6)
		local text = label(row, `{gift.Minutes} minutes`, UDim2.new(1, -120, 1, 0), UDim2.fromOffset(10, 0), 14, Color3.new(1, 1, 1))
		local b = button(row, "", GREY)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, -6, 0.5, 0)
		b.Size = UDim2.fromOffset(104, 28)
		b.TextSize = 13
		giftRows[index] = { Label = text, Button = b }
		b.Activated:Connect(function()
			task.spawn(function()
				local ok, message = claimPlaytime:InvokeServer(index)
				if type(message) == "string" then
					NotificationController.Show(message, if ok then 4 else 3)
				end
			end)
		end)
	end

	claim.Activated:Connect(function()
		task.spawn(function()
			local ok, message = claimDaily:InvokeServer()
			if type(message) == "string" then
				NotificationController.Show(message, if ok then 5 else 3.5)
			end
		end)
	end)
	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	local function refresh()
		local ready = data:GetAttribute("DailyReady") == true
		local streak = (data:GetAttribute("Streak") :: number?) or 1
		local day = (data:GetAttribute("DailyDay") :: number?) or 1
		local playStart = (data:GetAttribute("PlayStart") :: number?) or 0
		local claimedMask = (data:GetAttribute("PlaytimeClaimed") :: number?) or 0
		local elapsed = workspace:GetServerTimeNow() - playStart

		streakTitle.Text = if ready then `Day {streak} of your streak: claim today's gift!` else `Streak: {streak} day{if streak == 1 then "" else "s"}. Come back tomorrow!`
		for index, box in dayBoxes do
			local isToday = index == day
			box.BackgroundColor3 = if isToday and ready then GREEN elseif isToday then GOLD elseif index < day then GREY else ROW
			local dayText = box:FindFirstChild("Text") :: TextLabel
			dayText.TextColor3 = if isToday and not ready then Color3.fromRGB(40, 30, 0) else Color3.new(1, 1, 1)
		end
		claim.Text = if ready then "Claim daily gift" else "Claimed today"
		claim.BackgroundColor3 = if ready then GREEN else GREY
		vipNote.Text = if player:GetAttribute(MonetizationConfig.PassAttributePrefix .. "VIP") == true then "VIP: your daily gift is doubled!" else "VIP pass: doubles your daily gift."

		local canClaimPlaytime = false
		for index, gift in DailyRewardConfig.Playtime do
			local row = giftRows[index]
			local claimed = (claimedMask // 2 ^ (index - 1)) % 2 == 1
			local remaining = gift.Minutes * 60 - elapsed
			if claimed then
				row.Button.Text = "Claimed"
				row.Button.BackgroundColor3 = GREY
			elseif remaining <= 0 then
				row.Button.Text = "Claim"
				row.Button.BackgroundColor3 = GREEN
				canClaimPlaytime = true
			else
				row.Button.Text = formatTime(remaining)
				row.Button.BackgroundColor3 = GREY
			end
		end
		dot.Visible = ready or canClaimPlaytime
	end

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

return RewardsController
