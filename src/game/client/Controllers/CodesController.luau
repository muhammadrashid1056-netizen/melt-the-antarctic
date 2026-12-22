--!strict
-- CodesController: the "Codes" button (bottom left, after Quests) and a small panel with a text box and Redeem.
-- The server checks the code; this only sends the text and shows the answer. Placeholder looks (art pass, task 14).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local CodesController = {}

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

function CodesController.Start()
	local gui = make("ScreenGui", { Name = "Codes", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))
	local redeemRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RedeemCode") :: RemoteFunction

	local open = make("TextButton", {
		Name = "Open",
		Text = "Codes",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 220, 1, -12),
		Size = UDim2.fromOffset(96, 44),
		BackgroundColor3 = Color3.fromRGB(120, 90, 190),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
	}, gui)
	round(open, 8)

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.92, 0, 0, 230),
		BackgroundColor3 = Color3.fromRGB(20, 35, 55),
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(400, 230) }, panel)
	round(panel, 12)
	make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, panel)

	make("TextLabel", {
		Text = "Redeem a code",
		Size = UDim2.new(1, -60, 0, 28),
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local close = make("TextButton", {
		Text = "X",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 36),
		BackgroundColor3 = Color3.fromRGB(200, 70, 60),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
	}, panel)
	round(close, 8)

	local box = make("TextBox", {
		Name = "Input",
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Color3.fromRGB(10, 20, 30),
		TextColor3 = Color3.new(1, 1, 1),
		PlaceholderText = "Type your code here",
		PlaceholderColor3 = Color3.fromRGB(130, 150, 170),
		Text = "",
		ClearTextOnFocus = false,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		MaxVisibleGraphemes = 24,
	}, panel)
	round(box, 8)
	local redeem = make("TextButton", {
		Text = "Redeem",
		Position = UDim2.fromOffset(0, 104),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Color3.fromRGB(60, 170, 90),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	}, panel)
	round(redeem, 8)
	local result = make("TextLabel", {
		Position = UDim2.fromOffset(0, 154),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 220, 120),
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
	}, panel)

	local busy = false
	local function submit()
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, message = redeemRemote:InvokeServer(box.Text)
			busy = false
			if type(message) == "string" then
				result.Text = message
				result.TextColor3 = if ok then Color3.fromRGB(120, 230, 150) else Color3.fromRGB(255, 130, 110)
			end
			if ok then
				box.Text = ""
			end
		end)
	end
	redeem.Activated:Connect(submit)
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submit()
		end
	end)
	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		result.Text = ""
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

return CodesController
