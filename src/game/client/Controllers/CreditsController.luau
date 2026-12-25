--!strict
-- CreditsController: a small "Credits" button under the vehicle row that opens a panel listing the creators of
-- the third-party models in the map (CreditsConfig). Placeholder looks; the art pass restyles it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreditsConfig = require(ReplicatedStorage.Shared.Config.CreditsConfig)

local HudLayout = require(script.Parent.HudLayout)

local CreditsController = {}

local player = Players.LocalPlayer

function CreditsController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Credits"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local button = Instance.new("TextButton")
	button.Name = "CreditsButton"
	button.BackgroundColor3 = Color3.fromRGB(80, 90, 105)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 11
	button.Text = "Credits"
	HudLayout.AddToGroup("More", button, 3)
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 6)
	buttonCorner.Parent = button

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(0.8, 0, 0.7, 0)
	panel.BackgroundColor3 = Color3.fromRGB(30, 45, 65)
	panel.Visible = false
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(420, 420)
	limit.Parent = panel
	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 12)
	panelCorner.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -60, 0, 36)
	title.Position = UDim2.fromOffset(12, 6)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 20
	title.Text = "Map credits"
	title.Parent = panel

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(36, 30)
	close.Position = UDim2.new(1, -44, 0, 8)
	close.BackgroundColor3 = Color3.fromRGB(200, 70, 70)
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 16
	close.Text = "X"
	close.Parent = panel
	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = close

	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -24, 1, -56)
	list.Position = UDim2.fromOffset(12, 48)
	list.BackgroundTransparency = 1
	list.ScrollBarThickness = 5
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list

	local intro = Instance.new("TextLabel")
	intro.Size = UDim2.new(1, 0, 0, 36)
	intro.BackgroundTransparency = 1
	intro.TextWrapped = true
	intro.TextXAlignment = Enum.TextXAlignment.Left
	intro.TextColor3 = Color3.fromRGB(190, 210, 230)
	intro.Font = Enum.Font.Gotham
	intro.TextSize = 13
	intro.Text = "The scenery uses free models from the Roblox Creator Store. Thank you to their makers:"
	intro.Parent = list

	for index, credit in CreditsConfig.Credits do
		local row = Instance.new("TextLabel")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 22)
		row.BackgroundTransparency = 1
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.new(1, 1, 1)
		row.Font = Enum.Font.Gotham
		row.TextSize = 14
		row.TextWrapped = true
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.Text = `{credit.Asset}  by  {credit.Creator}{if credit.Note then `. {credit.Note}` else ""}`
		row.Parent = list
	end

	button.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

return CreditsController
