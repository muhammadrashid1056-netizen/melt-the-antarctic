--!strict
-- QuestsController: the "Quests" button (bottom left, next to Rewards; a dot when a quest can be claimed) and its panel with
-- today's 3 daily and this week's 2 weekly quests. Reads the Folder Player.QuestData (QuestService); Claim calls the
-- ClaimQuest remote and the server decides. Placeholder looks (art pass, task 14).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local NotificationController = require(script.Parent.NotificationController)

local QuestsController = {}

local player = Players.LocalPlayer

local BG = Color3.fromRGB(20, 35, 55)
local ROW = Color3.fromRGB(35, 60, 90)
local GREEN = Color3.fromRGB(60, 170, 90)
local GREY = Color3.fromRGB(80, 90, 105)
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
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = make("TextButton", { Text = text, BackgroundColor3 = color, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 15 }, parent)
	round(b, 8)
	return b
end

local function formatLeft(seconds: number): string
	local whole = math.max(seconds, 0)
	if whole >= 86400 then
		return string.format("%dd %dh", whole // 86400, (whole % 86400) // 3600)
	end
	return string.format("%dh %02dm", whole // 3600, (whole % 3600) // 60)
end

type Row = { Frame: Frame, Text: TextLabel, Bar: Frame, Button: TextButton, Id: string }

function QuestsController.Start()
	local gui = make("ScreenGui", { Name = "Quests", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))
	local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimQuest") :: RemoteFunction
	local data = player:WaitForChild("QuestData")

	local open = button(gui, "Quests", Color3.fromRGB(70, 120, 200))
	open.Name = "Open"
	open.AnchorPoint = Vector2.new(0, 1)
	open.Position = UDim2.new(0, 116, 1, -12) -- right of the Rewards button
	open.Size = UDim2.fromOffset(96, 44)
	local dot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Color3.fromRGB(230, 60, 60), Visible = false }, open)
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
	label(panel, "Quests", UDim2.new(1, -60, 0, 28), UDim2.new(), 22, Color3.new(1, 1, 1))
	local close = button(panel, "X", Color3.fromRGB(200, 70, 60))
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(44, 36)

	local rows: { Row } = {}
	local function section(title: string, prefix: string, count: number, y: number): TextLabel
		local header = label(panel, title, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, y), 15, Color3.fromRGB(255, 200, 80))
		for index = 1, count do
			local frame = make("Frame", { Position = UDim2.fromOffset(0, y + 24 + (index - 1) * 62), Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = ROW }, panel)
			round(frame, 8)
			local text = label(frame, "", UDim2.new(1, -112, 0, 22), UDim2.fromOffset(10, 4), 14, Color3.new(1, 1, 1))
			local back = make("Frame", { Position = UDim2.fromOffset(10, 34), Size = UDim2.new(1, -122, 0, 12), BackgroundColor3 = Color3.fromRGB(10, 20, 30) }, frame)
			round(back, 6)
			local bar = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GREEN }, back)
			round(bar, 6)
			local b = button(frame, "", GREY)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -8, 0.5, 0)
			b.Size = UDim2.fromOffset(94, 40)
			b.TextSize = 13
			local row: Row = { Frame = frame, Text = text, Bar = bar, Button = b, Id = "" }
			table.insert(rows, row)
			b.Activated:Connect(function()
				if row.Id == "" then
					return
				end
				task.spawn(function()
					local ok, message = claimRemote:InvokeServer(row.Id)
					if type(message) == "string" then
						NotificationController.Show(message, if ok then 4 else 3)
					end
				end)
			end)
			;(row :: any).Prefix = prefix
			;(row :: any).Index = index
		end
		return header
	end
	local dailyHeader = section("Daily quests", "D", 3, 44)
	local weeklyHeader = section("Weekly quests", "W", 2, 44 + 24 + 3 * 62 + 8)

	local function refresh()
		local anyClaimable = false
		for _, row in rows do
			local raw = data:GetAttribute(`{(row :: any).Prefix}{(row :: any).Index}`)
			local id, progress, target, claimed, reward = string.match(if type(raw) == "string" then raw else "", "^(.-)|(%d+)|(%d+)|(%d)|(%d+)$")
			local quest = if id then QuestConfig.Find(id) else nil
			if id and quest then
				row.Id = id
				row.Frame.Visible = true
				local p, t = tonumber(progress) or 0, math.max(tonumber(target) or 1, 1)
				row.Text.Text = `{quest.Text}  {p}/{t}`
				row.Bar.Size = UDim2.fromScale(math.clamp(p / t, 0, 1), 1)
				if claimed == "1" then
					row.Button.Text = "Claimed"
					row.Button.BackgroundColor3 = GREY
				elseif p >= t then
					row.Button.Text = `Claim +{reward}`
					row.Button.BackgroundColor3 = GREEN
					anyClaimable = true
				else
					row.Button.Text = `Reward {reward}`
					row.Button.BackgroundColor3 = GREY
				end
			else
				row.Id = ""
				row.Frame.Visible = false
			end
		end
		local now = DateTime.now().UnixTimestamp
		dailyHeader.Text = `Daily quests  (new in {formatLeft(((data:GetAttribute("DailyEndsAt") :: number?) or 0) - now)})`
		weeklyHeader.Text = `Weekly quests  (new in {formatLeft(((data:GetAttribute("WeeklyEndsAt") :: number?) or 0) - now)})`
		dot.Visible = anyClaimable
	end

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

return QuestsController
