--!strict
-- BoostHudController: a row of small chips at the top centre, one per active boost kind ("2x Melt power 14:32").
-- Reads the Folder Player.BoostData that BoostService replicates (attribute K = multiplier, K_EndsAt = server time it
-- ends). Shows event boosts too. Placeholder looks; the art pass is milestone 8 task 14.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostConfig = require(ReplicatedStorage.Shared.Config.BoostConfig)

local BoostHudController = {}

local player = Players.LocalPlayer

local COLORS: { [string]: Color3 } = {
	MeltPower = Color3.fromRGB(220, 110, 50),
	ShardYield = Color3.fromRGB(60, 140, 210),
	EggLuck = Color3.fromRGB(150, 90, 200),
	EggFind = Color3.fromRGB(60, 160, 120),
}

local function formatTime(seconds: number): string
	local whole = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function formatMultiplier(multiplier: number): string
	return if multiplier % 1 == 0 then `{multiplier}x` else string.format("%.1fx", multiplier)
end

function BoostHudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BoostHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 0)
	row.Position = UDim2.new(0.5, 0, 0, 52)
	row.Size = UDim2.new(0.6, 0, 0, 26)
	row.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	local chips: { [string]: TextLabel } = {}
	local order = 0
	for kind, info in BoostConfig.Kinds do
		order += 1
		local chip = Instance.new("TextLabel")
		chip.Name = kind
		chip.LayoutOrder = order
		chip.Visible = false
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.Size = UDim2.fromOffset(0, 26)
		chip.BackgroundColor3 = COLORS[kind] or Color3.fromRGB(60, 90, 130)
		chip.TextColor3 = Color3.new(1, 1, 1)
		chip.Font = Enum.Font.GothamBold
		chip.TextSize = 13
		chip.Text = info.DisplayName
		chip.Parent = row
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 13)
		corner.Parent = chip
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = chip
		chips[kind] = chip
	end

	local data = player:WaitForChild("BoostData")
	local function refresh()
		local now = workspace:GetServerTimeNow()
		for kind, chip in chips do
			local multiplier = data:GetAttribute(kind)
			local endsAt = data:GetAttribute(kind .. "_EndsAt")
			if type(multiplier) == "number" and type(endsAt) == "number" and endsAt > now and multiplier > 1 then
				chip.Visible = true
				chip.Text = `{formatMultiplier(multiplier)} {BoostConfig.Kinds[kind].DisplayName}  {formatTime(endsAt - now)}`
			else
				chip.Visible = false
			end
		end
	end
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.25)
		end
	end)
end

return BoostHudController
