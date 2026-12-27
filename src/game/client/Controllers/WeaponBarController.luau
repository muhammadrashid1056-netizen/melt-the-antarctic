--!strict
-- WeaponBarController: the bar at the bottom of the screen with all weapons, in shop order, and the Storm Ring in a round slot at the
-- end. Tap a slot, press its number, or use the D-pad to change weapon. A weapon you don't have yet is a dark shape; tapping it
-- opens the shop. A slot fills up again while its weapon recharges, also while you hold another one.
-- Its place beside the menu buttons comes from HudLayout; if there is no room for all slots, the bar scrolls.
-- Input Action System: ReplicatedStorage.Inputs.WeaponBarContext. Looks: WeaponBarConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local StormRingConfig = require(Shared.Config.StormRingConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local UiStyleConfig = require(Shared.Config.UiStyleConfig)
local WeaponBarConfig = require(Shared.Config.WeaponBarConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local ToolModels = require(Shared.Util.ToolModels)
local HudLayout = require(script.Parent.HudLayout)
local NotificationController = require(script.Parent.NotificationController)
local ShopController = require(script.Parent.ShopController)
local ToolController = require(script.Parent.ToolController)

local WeaponBarController = {}

local player = Players.LocalPlayer
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine }

type Slot = {
	Tool: ToolConfig.Tool,
	Button: TextButton,
	Scale: UIScale,
	Outline: UIStroke,
	Picture: ViewportFrame,
	Wait: Frame,
	Level: TextLabel,
	Key: TextLabel,
	Shown: string, -- what its picture shows now
}
local slots: { Slot } = {}
local bar: ScrollingFrame
local nameLabel: TextLabel
local nameTween: Tween? = nil

local function getLevel(toolId: string): number
	local level = player:GetAttribute("ToolLevel_" .. toolId)
	return if type(level) == "number" then level else 0
end

local function text(parent: Instance, name: string, size: number, anchor: Vector2, at: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.AnchorPoint = anchor
	label.Position = at
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Font = UiStyleConfig.Font
	label.TextSize = size
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = UiStyleConfig.Outline
	label.TextStrokeTransparency = 0.2
	label.ZIndex = 4
	label.Parent = parent
	return label
end

-- The Star Heart has no model to hold: a glass ball with its swirls.
local function buildOrb(form: number): Model
	local look = WeaponLookConfig.Get("SolarLens", form, Color3.new(1, 1, 1))
	local model = Instance.new("Model")
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one
	ball.Material = Enum.Material.SmoothPlastic
	ball.Color = look.Color:Lerp(Color3.new(0, 0, 0), 0.45)
	ball.Parent = model
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	for index, name in { "OrbStrands", "OrbTendril", "OrbStrands" } do
		local source = folder and folder:FindFirstChild(name)
		if source and source:IsA("MeshPart") then
			local swirl = source:Clone()
			swirl.Size *= 1.04 / math.max(swirl.Size.X, swirl.Size.Y, swirl.Size.Z)
			swirl.CFrame = CFrame.Angles(index * 1.4, index * 2.1, 0.4)
			swirl.Material = Enum.Material.Neon
			swirl.Color = look.Color:Lerp(look.Core, 0.3 * index - 0.1)
			swirl.Transparency = 0
			swirl.Parent = model
		end
	end
	model.PrimaryPart = ball
	return model
end

local function showPicture(slot: Slot, form: number, owned: boolean)
	local key = `{form}{owned}`
	if slot.Shown == key then
		return
	end
	slot.Shown = key
	slot.Picture:ClearAllChildren()
	local toolId = slot.Tool.Id
	local model = if slot.Tool.Worn then ToolModels.BuildRing(form) elseif slot.Tool.Comet then buildOrb(form) else ToolModels.Build(toolId, form)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			if part.Material == Enum.Material.Neon then
				part.Material = Enum.Material.SmoothPlastic -- neon shows as plain white in a picture
			end
		end
	end
	model.Parent = slot.Picture
	local camera = Instance.new("Camera")
	camera.FieldOfView = WeaponBarConfig.FieldOfView
	local frame = CFrame.lookAt(Vector3.zero, -WeaponBarConfig.View)
	if not WeaponBarConfig.Upright[toolId] then
		frame *= CFrame.Angles(0, 0, math.rad(WeaponBarConfig.Roll))
	end
	-- As large as fits, whatever its shape: seen from the camera.
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local at = frame:ToObjectSpace(part.CFrame)
			local half = part.Size / 2
			local reach = at.RightVector:Abs() * half.X + at.UpVector:Abs() * half.Y + at.LookVector:Abs() * half.Z
			low, high = low:Min(at.Position - reach), high:Max(at.Position + reach)
		end
	end
	local middle, size = (low + high) / 2, high - low
	local far = math.max(size.X, size.Y) / WeaponBarConfig.Fill / 2 / math.tan(math.rad(WeaponBarConfig.FieldOfView / 2)) + size.Z / 2
	camera.CFrame = frame * CFrame.new(middle + Vector3.new(0, 0, far))
	camera.Parent = slot.Picture
	slot.Picture.CurrentCamera = camera
	slot.Picture.ImageColor3 = if owned then Color3.new(1, 1, 1) else WeaponBarConfig.Locked
	slot.Picture.ImageTransparency = if owned then 0 else 0.15
end

local function choose(slot: Slot)
	local tool = slot.Tool
	if getLevel(tool.Id) > 0 then
		if tool.Worn then
			NotificationController.Show(`{tool.DisplayName}: worn with every weapon. Level it up in the shop.`, 3)
		else
			ToolController.Equip(tool.Id)
		end
	elseif tool.Worn then
		NotificationController.Show(`The {tool.DisplayName} is hidden in the {ZoneConfig.Get(StormRingConfig.Zone).Name}.`, 4)
	else
		ShopController.Open("Tools")
	end
end

local function makeSlot(tool: ToolConfig.Tool, index: number): Slot
	local button = Instance.new("TextButton")
	button.Name = tool.Id
	button.Text = ""
	button.AutoButtonColor = true
	button.LayoutOrder = index
	button.BackgroundColor3 = WeaponBarConfig.Back
	button.BackgroundTransparency = WeaponBarConfig.Clear
	local round = Instance.new("UICorner")
	round.CornerRadius = if tool.Worn then UDim.new(0.5, 0) else UDim.new(0, UiStyleConfig.ButtonCorner)
	round.Parent = button
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Thickness = UiStyleConfig.ButtonStroke
	outline.Color = WeaponBarConfig.Outline
	outline.Parent = button
	local scale = Instance.new("UIScale")
	scale.Parent = button

	local picture = Instance.new("ViewportFrame")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.Ambient = Color3.fromRGB(150, 156, 172)
	picture.LightColor = Color3.fromRGB(255, 250, 240)
	picture.LightDirection = Vector3.new(1, -1.6, 0.8)
	picture.ZIndex = 2
	picture.Parent = button

	-- Sinks away as the weapon recharges.
	local wait_ = Instance.new("Frame")
	wait_.Name = "Wait"
	wait_.BackgroundColor3 = WeaponBarConfig.Wait
	wait_.BackgroundTransparency = 0.4
	wait_.BorderSizePixel = 0
	wait_.Size = UDim2.fromScale(1, 0)
	wait_.ZIndex = 3
	wait_.Visible = false
	local waitRound = round:Clone()
	waitRound.Parent = wait_
	wait_.Parent = button

	local slot: Slot = {
		Tool = tool,
		Button = button,
		Scale = scale,
		Outline = outline,
		Picture = picture,
		Wait = wait_,
		Level = text(button, "Level", 12, Vector2.new(1, 1), UDim2.new(1, -4, 1, -1)),
		Key = text(button, "Key", 12, Vector2.zero, UDim2.fromOffset(5, 1)),
		Shown = "",
	}
	slot.Key.Text = if tool.Worn or index > #KEYS then "" else tostring(index)
	button.Activated:Connect(function()
		choose(slot)
	end)
	button.Parent = bar
	return slot
end

local function showName(tool: ToolConfig.Tool)
	if nameTween then
		nameTween:Cancel()
	end
	nameLabel.Text = `{tool.DisplayName}  Lv {getLevel(tool.Id)}`
	nameLabel.TextTransparency, nameLabel.TextStrokeTransparency = 0, 0.2
	local tween = TweenService:Create(nameLabel, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, WeaponBarConfig.NameSeconds), { TextTransparency = 1, TextStrokeTransparency = 1 })
	nameTween = tween
	tween:Play()
end

-- Brings the chosen slot into view when the bar scrolls.
local function scrollTo(slot: Slot)
	local pitch = slot.Button.Size.X.Offset + WeaponBarConfig.Gap
	local middle = WeaponBarConfig.Pad + (slot.Button.LayoutOrder - 0.5) * pitch
	local most = math.max(bar.CanvasSize.X.Offset - bar.Size.X.Offset, 0)
	TweenService:Create(bar, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { CanvasPosition = Vector2.new(math.clamp(middle - bar.Size.X.Offset / 2, 0, most), 0) }):Play()
end

local shownTool: unknown = nil
local function refresh()
	local equipped = player:GetAttribute("EquippedTool")
	local mouse = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	for _, slot in slots do
		local level = getLevel(slot.Tool.Id)
		local owned = level > 0
		local chosen = slot.Tool.Id == equipped
		showPicture(slot, if owned then ToolConfig.GetForm(level) else 1, owned)
		slot.Level.Text = if owned then tostring(level) elseif slot.Tool.Worn then "?" else `Zone {slot.Tool.UnlockZone}`
		slot.Level.TextSize = if owned then 13 else 10
		slot.Level.TextColor3 = if owned and level >= ToolConfig.MaxLevel then WeaponBarConfig.Chosen elseif owned then Color3.new(1, 1, 1) else UiStyleConfig.SnowShade
		slot.Key.Visible = mouse and owned
		slot.Button.BackgroundColor3 = if chosen then WeaponBarConfig.BackChosen else WeaponBarConfig.Back
		slot.Outline.Color = if chosen then WeaponBarConfig.Chosen else WeaponBarConfig.Outline
		slot.Outline.Thickness = if chosen then 3 else UiStyleConfig.ButtonStroke
		if chosen and shownTool ~= equipped then
			if shownTool ~= nil then
				showName(slot.Tool)
			end
			slot.Scale.Scale = 0.86
			TweenService:Create(slot.Scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			scrollTo(slot)
		end
	end
	shownTool = equipped
end

local function layout()
	local camera = workspace.CurrentCamera
	local size = if camera.ViewportSize.Y < WeaponBarConfig.SmallBelow then WeaponBarConfig.SmallSlot else WeaponBarConfig.Slot
	local pad = WeaponBarConfig.Pad
	local left, right, bottom, hidden = HudLayout.GetBarSpace(WeaponBarConfig.LeastSlots * (size + WeaponBarConfig.Gap), size + pad * 2)
	size = math.clamp(math.floor((right - left - pad * 2 + WeaponBarConfig.Gap) / #slots - WeaponBarConfig.Gap), WeaponBarConfig.LeastSlot, size)
	local needed = #slots * size + (#slots - 1) * WeaponBarConfig.Gap + pad * 2
	local width = math.min(needed, right - left)
	-- In the middle of the screen if there is room, or else as near to it as it gets.
	local x = math.clamp((camera.ViewportSize.X - width) / 2, left, math.max(right - width, left))
	bar.Size = UDim2.fromOffset(width, size + pad * 2)
	bar.CanvasSize = UDim2.fromOffset(needed, 0)
	bar.Position = UDim2.new(0, x, 1, -bottom + pad)
	bar.ScrollingEnabled = needed > width
	bar.Visible = not hidden
	nameLabel.Position = UDim2.new(0, x + width / 2, 1, -bottom - size - pad - 2)
	nameLabel.Visible = not hidden
	for _, slot in slots do
		slot.Button.Size = UDim2.fromOffset(size, size)
	end
	for _, slot in slots do
		if slot.Tool.Id == shownTool then
			scrollTo(slot)
		end
	end
end

local function buildInput()
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "WeaponBarContext"
	local function add(name: string, key: Enum.KeyCode, pressed: () -> ())
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.Name = "Binding"
		binding.KeyCode = key
		binding.Parent = action
		action.Parent = context
		action.Pressed:Connect(pressed)
	end
	for index, slot in slots do
		if KEYS[index] and not slot.Tool.Worn then
			add(`Weapon{index}`, KEYS[index], function()
				if getLevel(slot.Tool.Id) > 0 then
					ToolController.Equip(slot.Tool.Id)
				else
					NotificationController.Show(`You don't have the {slot.Tool.DisplayName} yet`, 2)
				end
			end)
		end
	end
	add("NextWeapon", Enum.KeyCode.DPadRight, function()
		ToolController.Switch(1)
	end)
	add("LastWeapon", Enum.KeyCode.DPadLeft, function()
		ToolController.Switch(-1)
	end)
	context.Parent = inputs
end

function WeaponBarController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "WeaponBar" -- UiStyleConfig.SkipGuis: it has a look of its own
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- under the menu's pop-ups
	gui.Parent = player:WaitForChild("PlayerGui")

	bar = Instance.new("ScrollingFrame")
	bar.Name = "Slots"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.ScrollBarThickness = 0
	bar.ScrollingDirection = Enum.ScrollingDirection.X
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, WeaponBarConfig.Gap)
	list.Parent = bar
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, WeaponBarConfig.Pad)
	padding.PaddingLeft = UDim.new(0, WeaponBarConfig.Pad)
	padding.Parent = bar
	bar.Parent = gui
	nameLabel = text(gui, "WeaponName", 18, Vector2.new(0.5, 1), UDim2.new())
	nameLabel.TextTransparency, nameLabel.TextStrokeTransparency = 1, 1

	local tools: { ToolConfig.Tool } = {}
	for _, tool in ToolConfig.Tools do
		table.insert(tools, tool)
	end
	table.sort(tools, function(a, b)
		return a.Order < b.Order
	end)
	for index, tool in tools do
		table.insert(slots, makeSlot(tool, index))
		player:GetAttributeChangedSignal("ToolLevel_" .. tool.Id):Connect(function()
			task.defer(refresh)
		end)
	end
	refresh()
	player:GetAttributeChangedSignal("EquippedTool"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	HudLayout.OnLayout(layout)
	buildInput()

	local nextLook = 0
	RunService.PreRender:Connect(function()
		local now = os.clock()
		if now < nextLook then
			return
		end
		nextLook = now + WeaponBarConfig.Refresh
		for _, slot in slots do
			local left = if slot.Tool.Worn or getLevel(slot.Tool.Id) == 0 then 0 else 1 - ToolController.GetReady(slot.Tool.Id)
			slot.Wait.Visible = left > 0.02
			if left > 0.02 then
				slot.Wait.Size = UDim2.fromScale(1, left)
			end
		end
	end)
end

return WeaponBarController
