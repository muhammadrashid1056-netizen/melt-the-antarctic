--!strict
-- DepositController: two small buttons under the Shop button (placeholder looks):
--   "Place deposit n/m"  puts a deposit where you stand (n placed of m Deposit Slots)
--   "Pick up"            removes your nearest deposit
-- The server decides everything (position, slot limit, spacing); a refusal shows as a banner.
-- Reads the player attributes DepositsPlaced and Upgrade_DepositSlots.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local NotificationController = require(script.Parent.NotificationController)

local HudLayout = require(script.Parent.HudLayout)

local DepositController = {}

local player = Players.LocalPlayer

local function makeButton(parent: Instance, name: string, text: string, x: number, width: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	HudLayout.PlaceLeft(b, x, HudLayout.DepositRowY)
	b.Size = UDim2.fromOffset(width, 44)
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextWrapped = true
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	b.Parent = parent
	return b
end

local function call(remoteName: string)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(remoteName) :: RemoteFunction
		local ok, why = remote:InvokeServer()
		if not ok and type(why) == "string" then
			NotificationController.Show(why)
		end
	end)
end

function DepositController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DepositButtons"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 0 -- under the shop panel
	gui.Parent = player:WaitForChild("PlayerGui")

	local place = makeButton(gui, "PlaceDeposit", "Place deposit", 12, 130, Color3.fromRGB(60, 170, 120))
	local pickUp = makeButton(gui, "PickUpDeposit", "Pick up", 148, 90, Color3.fromRGB(150, 110, 70))

	place.Activated:Connect(function()
		call("PlaceDeposit")
	end)
	pickUp.Activated:Connect(function()
		call("PickUpDeposit")
	end)

	local function refresh()
		local placed = player:GetAttribute("DepositsPlaced")
		local level = player:GetAttribute("Upgrade_DepositSlots")
		local slots = UpgradeConfig.GetValue("DepositSlots", if type(level) == "number" then level else 0)
		placed = if type(placed) == "number" then placed else 0
		slots = if type(slots) == "number" then math.floor(slots) else 1
		place.Text = `Place deposit {placed}/{slots}`
		place.BackgroundColor3 = if placed >= slots then Color3.fromRGB(80, 90, 105) else Color3.fromRGB(60, 170, 120)
		pickUp.Visible = placed > 0
	end
	player:GetAttributeChangedSignal("DepositsPlaced"):Connect(refresh)
	player:GetAttributeChangedSignal("Upgrade_DepositSlots"):Connect(refresh)
	refresh()
end

return DepositController
