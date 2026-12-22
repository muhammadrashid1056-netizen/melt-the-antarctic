--!strict
-- InfoController (Lobby): a small label at the top of the screen with the date of the next update (GameInfo.NextUpdate).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

local InfoController = {}

function InfoController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbyInfo"
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 56)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 28)
	label.BackgroundColor3 = Color3.fromRGB(20, 35, 55)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.fromRGB(255, 220, 120)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.Text = `Next update: {GameInfo.NextUpdate}`
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = label
end

return InfoController
