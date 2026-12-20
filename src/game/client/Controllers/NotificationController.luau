--!strict
-- NotificationController: short banners at the top centre of the screen.
--   Show(text, duration?)   a banner that disappears by itself
--   Pin(key, text, color?)  a banner that stays until Unpin(key), e.g. "Backpack full"
-- Sized for phones first: scales with the screen, capped on large screens.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NotificationController = {}

local player = Players.LocalPlayer

local DEFAULT_DURATION = 2.5
local DEFAULT_COLOR = Color3.fromRGB(30, 60, 100)
local KIND_COLORS: { [string]: Color3 } = {
	Info = DEFAULT_COLOR,
	Celebrate = Color3.fromRGB(120, 60, 170),
}

local container: Frame
local pinned: { [string]: Frame } = {}
local order = 0

local function makeBanner(text: string, color: Color3): Frame
	order += 1
	local banner = Instance.new("Frame")
	banner.Name = "Banner"
	banner.LayoutOrder = order
	banner.Size = UDim2.new(1, 0, 0, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.BackgroundColor3 = color
	banner.BackgroundTransparency = 0.1

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = banner

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = banner

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = Enum.Font.GothamBold
	label.TextSize = 20
	label.TextWrapped = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = banner

	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = banner

	banner.Parent = container
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return banner
end

local function removeBanner(banner: Frame)
	local scale = banner:FindFirstChildOfClass("UIScale")
	if scale then
		local tween = TweenService:Create(scale, TweenInfo.new(0.15), { Scale = 0 })
		tween.Completed:Connect(function()
			banner:Destroy()
		end)
		tween:Play()
	else
		banner:Destroy()
	end
end

-- Public API ----------------------------------------------------------------

function NotificationController.Show(text: string, duration: number?, color: Color3?)
	local banner = makeBanner(text, color or DEFAULT_COLOR)
	task.delay(duration or DEFAULT_DURATION, function()
		if banner.Parent then
			removeBanner(banner)
		end
	end)
end

function NotificationController.Pin(key: string, text: string, color: Color3?)
	local existing = pinned[key]
	if existing then
		local label = existing:FindFirstChild("Text")
		if label and label:IsA("TextLabel") then
			label.Text = text
		end
		return
	end
	pinned[key] = makeBanner(text, color or DEFAULT_COLOR)
end

function NotificationController.Unpin(key: string)
	local banner = pinned[key]
	if banner then
		pinned[key] = nil
		removeBanner(banner)
	end
end

function NotificationController.IsPinned(key: string): boolean
	return pinned[key] ~= nil
end

function NotificationController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Notifications"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	container = Instance.new("Frame")
	container.Name = "Container"
	container.BackgroundTransparency = 1
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Parent = gui

	-- Below the HUD: in portrait the HUD stacks two panels, so the banners go lower and wider.
	local camera = workspace.CurrentCamera
	local function layout()
		local size = camera.ViewportSize
		if size.Y > size.X then
			container.Position = UDim2.new(0.5, 0, 0, 150)
			container.Size = UDim2.new(0.9, 0, 0, 0)
		else
			container.Position = UDim2.new(0.5, 0, 0, 80)
			container.Size = UDim2.new(0.6, 0, 0, 0)
		end
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	layout()

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(260, 0)
	sizeLimit.MaxSize = Vector2.new(460, math.huge)
	sizeLimit.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = container

	-- Server announcements for everyone, such as a zone melting.
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local announce = remotes:WaitForChild("Announce") :: RemoteEvent
		announce.OnClientEvent:Connect(function(text: unknown, duration: unknown, kind: unknown)
			if type(text) ~= "string" then
				return
			end
			local seconds = if type(duration) == "number" then duration else nil
			local color = if type(kind) == "string" then KIND_COLORS[kind] else nil
			NotificationController.Show(text, seconds, color)
		end)
	end)
end

return NotificationController
