--!strict
-- HudController: the always-on HUD.
--   Top-left:   Meltwater, and the backpack fill bar (orange when nearly full, red when full)
--   Top-centre: the zone's shared melt bar
-- Reads replicated values only: player attributes Meltwater, BackpackCount, BackpackCapacity and the
-- zone folder's MeltPercent. Scales with the screen height, phones first.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Util.Format)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local HudController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local DESIGN_HEIGHT = 720 -- screen height the sizes below are designed for
local NEARLY_FULL = 0.8

local PANEL_COLOR = Color3.fromRGB(20, 35, 55)
local WATER_COLOR = Color3.fromRGB(90, 190, 255)
local FILL_COLOR = Color3.fromRGB(120, 210, 255)
local WARN_COLOR = Color3.fromRGB(255, 170, 60)
local FULL_COLOR = Color3.fromRGB(230, 80, 60)
local MELT_COLOR = Color3.fromRGB(110, 230, 200)

local BAR_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local currentZone = 1 -- the zone whose melt bar is shown: the one nearest to the player

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.Size = size
	text.Position = position
	text.Font = Enum.Font.GothamBold
	text.TextSize = textSize
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Parent = parent
	return text
end

-- A rounded bar with a fill inside it. Returns the background and the fill.
local function bar(parent: Instance, name: string, size: UDim2, position: UDim2, color: Color3): (Frame, Frame)
	local back = Instance.new("Frame")
	back.Name = name
	back.Size = size
	back.Position = position
	back.BackgroundColor3 = Color3.fromRGB(10, 20, 30)
	back.BackgroundTransparency = 0.2
	back.ClipsDescendants = true
	corner(back, 8)
	back.Parent = parent

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	corner(fill, 8)
	fill.Parent = back
	return back, fill
end

local function panel(parent: Instance, name: string, size: UDim2, position: UDim2, anchor: Vector2): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor
	frame.BackgroundColor3 = PANEL_COLOR
	frame.BackgroundTransparency = 0.25
	corner(frame, 12)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = frame
	frame.Parent = parent
	return frame
end

function HudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	-- ScreenInsets stays at the default, CoreUISafeInsets: clear of phone notches AND Roblox's top bar.
	gui.Parent = player:WaitForChild("PlayerGui")

	local scale = Instance.new("UIScale")
	scale.Parent = gui

	-- Top-left: Meltwater and backpack -------------------------------------------
	local stats = panel(gui, "Stats", UDim2.fromOffset(210, 84), UDim2.fromOffset(12, 12), Vector2.zero)

	local waterIcon = Instance.new("Frame")
	waterIcon.Name = "WaterIcon"
	waterIcon.Size = UDim2.fromOffset(22, 22)
	waterIcon.Position = UDim2.fromOffset(0, 4)
	waterIcon.BackgroundColor3 = WATER_COLOR
	waterIcon.Rotation = 45
	corner(waterIcon, 11)
	waterIcon.Parent = stats

	local water = label(stats, "Meltwater", UDim2.new(1, -32, 0, 30), UDim2.fromOffset(32, 0), 26)
	local waterScale = Instance.new("UIScale")
	waterScale.Parent = water

	local backpackText = label(stats, "BackpackText", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 34), 16)
	backpackText.TextColor3 = Color3.fromRGB(200, 225, 245)
	local _, backpackFill = bar(stats, "BackpackBar", UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 54), FILL_COLOR)

	-- Top-centre: zone melt bar -------------------------------------------------
	local melt = panel(gui, "MeltBar", UDim2.fromOffset(300, 54), UDim2.new(0.5, 0, 0, 12), Vector2.new(0.5, 0))
	local meltText = label(melt, "Text", UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 0), 16)
	meltText.TextXAlignment = Enum.TextXAlignment.Center
	local meltBack, meltFill = bar(melt, "Bar", UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 24), MELT_COLOR)
	-- A gold line where the finale starts, for zones that have one.
	local finaleMark = Instance.new("Frame")
	finaleMark.Name = "FinaleMark"
	finaleMark.AnchorPoint = Vector2.new(0.5, 0)
	finaleMark.Position = UDim2.fromScale(FinaleConfig.StartAt, 0)
	finaleMark.Size = UDim2.new(0, 3, 1, 0)
	finaleMark.BackgroundColor3 = Color3.fromRGB(255, 205, 90)
	finaleMark.BorderSizePixel = 0
	finaleMark.ZIndex = 3
	finaleMark.Parent = meltBack

	-- Layout: scale with the screen's short side; in portrait there is no room
	-- beside the stats panel, so the melt bar goes under it.
	local function layout()
		local size = camera.ViewportSize
		-- Not below 0.9: smaller makes the labels unreadable on phones.
		scale.Scale = math.clamp(math.min(size.X, size.Y) / DESIGN_HEIGHT, 0.9, 1.3)
		if size.Y > size.X then
			melt.AnchorPoint = Vector2.zero
			melt.Position = UDim2.fromOffset(12, 104)
		else
			melt.AnchorPoint = Vector2.new(0.5, 0)
			melt.Position = UDim2.new(0.5, 0, 0, 12)
		end
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	layout()

	-- Updates ---------------------------------------------------------------------
	local lastWater: number? = nil
	local function updateWater()
		local value = player:GetAttribute("Meltwater")
		if type(value) ~= "number" then
			water.Text = "..."
			return
		end
		water.Text = Format.Short(value)
		if lastWater and value > lastWater then
			waterScale.Scale = 1.25
			TweenService:Create(waterScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		lastWater = value
	end

	local function updateBackpack()
		local count = player:GetAttribute("BackpackCount")
		local capacity = player:GetAttribute("BackpackCapacity")
		if type(count) ~= "number" or type(capacity) ~= "number" or capacity <= 0 then
			backpackText.Text = "Backpack"
			return
		end
		local ratio = math.clamp(count / capacity, 0, 1)
		backpackText.Text = `Backpack  {Format.Short(count)} / {Format.Short(capacity)}`
		local color = if ratio >= 1 then FULL_COLOR elseif ratio >= NEARLY_FULL then WARN_COLOR else FILL_COLOR
		TweenService:Create(backpackFill, BAR_TWEEN, { Size = UDim2.fromScale(ratio, 1), BackgroundColor3 = color }):Play()
	end

	local zoneFolder: Instance? = nil
	local meltConnection: RBXScriptConnection? = nil
	local function updateMelt()
		local zone = ZoneConfig.Zones[currentZone]
		local percent = if zoneFolder then zoneFolder:GetAttribute("MeltPercent") else nil
		local value = if type(percent) == "number" then percent else 0
		local thawed = zoneFolder ~= nil and zoneFolder:GetAttribute("Thawed") == true
		local finishing = zoneFolder ~= nil and zoneFolder:GetAttribute("FinaleAt") ~= nil
		local state = if thawed then "thawed!" elseif finishing then "thawing..." else `{Format.Percent(value)} melted`
		meltText.Text = `{if zone then zone.Name else "Zone"}  ·  {state}`
		finaleMark.Visible = MeltConfig.Fields[currentZone] ~= nil and not thawed and not finishing
		TweenService:Create(meltFill, BAR_TWEEN, { Size = UDim2.fromScale(math.clamp(value / 100, 0, 1), 1) }):Play()
	end

	player:GetAttributeChangedSignal("Meltwater"):Connect(updateWater)
	player:GetAttributeChangedSignal("BackpackCount"):Connect(updateBackpack)
	player:GetAttributeChangedSignal("BackpackCapacity"):Connect(updateBackpack)
	updateWater()
	updateBackpack()
	updateMelt()

	-- The melt bar shows the zone whose field is nearest to the player.
	local function nearestZone(): number
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return currentZone
		end
		local best, bestDistance = currentZone, math.huge
		for zoneId, zone in ZoneConfig.Zones do
			local distance = (zone.Origin - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = zoneId, distance
			end
		end
		return best
	end

	local function bindZone(zoneId: number)
		local zones = workspace:WaitForChild("Zones")
		local folder = zones:WaitForChild(`Zone{zoneId}`)
		if meltConnection then
			meltConnection:Disconnect()
		end
		currentZone = zoneId
		zoneFolder = folder
		meltConnection = folder.AttributeChanged:Connect(updateMelt)
		updateMelt()
	end

	task.spawn(function()
		bindZone(currentZone)
		while true do
			task.wait(0.5)
			local nearest = nearestZone()
			if nearest ~= currentZone then
				bindZone(nearest)
			end
		end
	end)
end

return HudController
