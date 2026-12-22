--!strict
-- EventController: the event panel (name, one-line goal, countdown) at the right edge, a marker over the event spot,
-- and the result banner. Everything comes from the server's EventState folder (late joiners see the running event too) and the
-- EventEnded remote. Placeholder looks; the art pass is milestone 8.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local EventController = {}

local player = Players.LocalPlayer

local PANEL_COLOR = Color3.fromRGB(30, 60, 100)
local RESULT_COLORS: { [string]: Color3 } = {
	Won = Color3.fromRGB(40, 140, 80),
	Failed = Color3.fromRGB(150, 70, 60),
	Ended = Color3.fromRGB(30, 60, 100),
}

local state: Folder
local panel: Frame
local nameLabel: TextLabel
local goalLabel: TextLabel
local timeLabel: TextLabel
local marker: Part? = nil
local markerLabel: TextLabel? = nil

local function formatTime(seconds: number): string
	local whole = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function clearMarker()
	if marker then
		marker:Destroy()
		marker = nil
		markerLabel = nil
	end
end

local function updateMarker()
	local spot = state:GetAttribute("Spot")
	if typeof(spot) ~= "Vector3" or not state:GetAttribute("Active") then
		clearMarker()
		return
	end
	if not marker then
		local part = Instance.new("Part")
		part.Name = "EventMarker"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.new(1, 1, 1)

		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(120, 56)
		gui.AlwaysOnTop = true
		gui.StudsOffset = Vector3.new(0, 4, 0)
		gui.MaxDistance = math.huge
		gui.Parent = part

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.TextColor3 = Color3.fromRGB(255, 230, 120)
		label.TextStrokeTransparency = 0.4
		label.Text = "!"
		label.Parent = gui

		part.Parent = workspace
		marker = part
		markerLabel = label
	end
	if marker then
		marker.Position = spot
	end
end

local function refresh()
	local active = state:GetAttribute("Active") == true
	panel.Visible = active
	if not active then
		clearMarker()
		return
	end
	local eventId = state:GetAttribute("EventId")
	local def = if type(eventId) == "string" then EventConfig.Events[eventId] else nil
	if def then
		nameLabel.Text = def.DisplayName
		goalLabel.Text = def.Goal
	end
	updateMarker()
end

local function tick()
	if not panel.Visible then
		return
	end
	local endsAt = state:GetAttribute("EndsAt")
	if type(endsAt) == "number" then
		local left = endsAt - workspace:GetServerTimeNow()
		timeLabel.Text = formatTime(left)
		timeLabel.TextColor3 = if left <= 10 then Color3.fromRGB(255, 140, 120) else Color3.new(1, 1, 1)
	end
	local part = marker
	local label = markerLabel
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if part and label and root and root:IsA("BasePart") then
		label.Text = `!\n{math.floor((part.Position - root.Position).Magnitude)} studs`
	end
end

local function makeLabel(name: string, size: number, font: Enum.Font, order: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = font
	label.TextSize = size
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Parent = panel
	return label
end

function EventController.Start()
	state = ReplicatedStorage:WaitForChild("EventState") :: Folder

	local gui = Instance.new("ScreenGui")
	gui.Name = "Events"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9
	gui.Parent = player:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.Name = "EventPanel"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = PANEL_COLOR
	panel.BackgroundTransparency = 0.1
	panel.Visible = false
	panel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = panel
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = panel
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = panel

	nameLabel = makeLabel("Name", 20, Enum.Font.GothamBold, 1)
	nameLabel.TextColor3 = Color3.fromRGB(255, 230, 120)
	goalLabel = makeLabel("Goal", 15, Enum.Font.Gotham, 2)
	timeLabel = makeLabel("Time", 20, Enum.Font.GothamBold, 3)

	-- Right edge, a little above the middle: the top is the HUD and the banners, the bottom right is the jump button.
	local camera = workspace.CurrentCamera
	local function layout()
		local size = camera.ViewportSize
		panel.Position = UDim2.new(1, -8, 0.4, 0)
		panel.Size = if size.Y > size.X then UDim2.new(0.5, 0, 0, 0) else UDim2.new(0, 260, 0, 0)
	end
	layout()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)

	state:GetAttributeChangedSignal("Active"):Connect(refresh)
	state:GetAttributeChangedSignal("EventId"):Connect(refresh)
	state:GetAttributeChangedSignal("Spot"):Connect(updateMarker)
	refresh()
	RunService.Heartbeat:Connect(tick)

	local ended = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EventEnded") :: RemoteEvent
	ended.OnClientEvent:Connect(function(id: string, result: string, text: string)
		local def = EventConfig.Events[id]
		local name = if def then def.DisplayName else "Event"
		local message = if text ~= "" then text elseif result == "Won" then `{name} complete!` elseif result == "Failed" then `{name} failed.` else `{name} is over.`
		NotificationController.Show(message, EventConfig.ResultBannerSeconds, RESULT_COLORS[result] or RESULT_COLORS.Ended)
	end)
end

return EventController
