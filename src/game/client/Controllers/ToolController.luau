--!strict
-- ToolController: input, aiming and the local melt effect for the player's own tool.
--
-- Input Action System (built here so it lives in Git):
--   ReplicatedStorage.Inputs.PlayContext
--     Melt        (hold)  Mouse left / ButtonR2 / on-screen Melt button
--     SwitchTool  (press) Q / ButtonY / on-screen Swap button
-- Auto-Melt pass (player attribute Pass_AutoMelt): the tool fires on its own while you aim. With a mouse, it fires
-- whenever the cursor is over an ice block in range (no button held). With touch or a gamepad the Melt button becomes
-- a toggle: tap once to start melting, tap again to stop. The server still checks every hit.
-- Aim: with a mouse, the ice block under the cursor; otherwise (or if the cursor misses), the
-- nearest block in range, preferring blocks in front. The server re-checks everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local NotificationController = require(script.Parent.NotificationController)

local ToolController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local remotes: Folder
local meltRemote: RemoteEvent
local equipRemote: RemoteEvent

local melting = false
local autoToggled = false -- Auto-Melt on touch or gamepad: the Melt button toggles
local nextHitAt = 0
local zonesFolder: Instance? = nil

-- Local flame beam, shown only while hitting a block.
local beam: Beam? = nil
local targetAttachment: Attachment? = nil

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getToolTip(): Attachment?
	local character = player.Character
	local model = character and character:FindFirstChild("EquippedTool")
	local tip = model and model:FindFirstChild("Tip", true)
	return if tip and tip:IsA("Attachment") then tip else nil
end

local function isIceBlock(part: Instance): boolean
	return part:IsA("BasePart") and part.Parent ~= nil and (part.Parent.Name == "Ice" or part:GetAttribute("EventBlock") == true) and part:GetAttribute("Hp") ~= nil
end

local function distanceToBlock(point: Vector3, block: BasePart): number
	local localPoint = block.CFrame:PointToObjectSpace(point)
	local half = block.Size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

-- The block under the mouse cursor, if it's ice and in range.
local function blockUnderCursor(root: BasePart, range: number): BasePart?
	if UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse or not zonesFolder then
		return nil
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { zonesFolder :: Instance }
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local hit = result and result.Instance
	if hit and isIceBlock(hit) and distanceToBlock(root.Position, hit :: BasePart) <= range then
		return hit :: BasePart
	end
	return nil
end

-- The nearest ice block in range, preferring ones in front of the character.
local function nearestBlock(root: BasePart, range: number): BasePart?
	if not zonesFolder then
		return nil
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { zonesFolder :: Instance }
	local parts = workspace:GetPartBoundsInRadius(root.Position, range + 4, params)

	local best: BasePart? = nil
	local bestScore = math.huge
	local forward = root.CFrame.LookVector
	for _, part in parts do
		if isIceBlock(part) then
			local distance = distanceToBlock(root.Position, part)
			if distance <= range then
				local direction = (part.Position - root.Position).Unit
				-- Blocks behind the player count as further away.
				local score = distance + (1 - forward:Dot(direction)) * 4
				if score < bestScore then
					bestScore = score
					best = part
				end
			end
		end
	end
	return best
end

local function hideBeam()
	if beam then
		beam.Enabled = false
	end
end

local function showBeam(block: BasePart, tool: ToolConfig.Tool)
	local tip = getToolTip()
	if not tip or player:GetAttribute("LowPerformance") then
		hideBeam()
		return
	end
	if not targetAttachment then
		local attachment = Instance.new("Attachment")
		attachment.Name = "MeltTarget"
		attachment.Parent = workspace.Terrain
		targetAttachment = attachment
	end
	if not beam then
		local newBeam = Instance.new("Beam")
		newBeam.Name = "MeltBeam"
		newBeam.FaceCamera = true
		newBeam.LightEmission = 1
		newBeam.Segments = 1
		newBeam.Transparency = NumberSequence.new(0.1, 0.6)
		newBeam.Parent = workspace.Terrain
		beam = newBeam
	end
	local target = targetAttachment :: Attachment
	local flame = beam :: Beam
	local root = getRoot()
	-- Aim at the face of the block nearest the player.
	local aimFrom = if root then root.Position else tip.WorldPosition
	local localPoint = block.CFrame:PointToObjectSpace(aimFrom)
	local half = block.Size / 2
	target.WorldPosition = block.CFrame:PointToWorldSpace(Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	))
	flame.Attachment0 = tip
	flame.Attachment1 = target
	flame.Color = ColorSequence.new(tool.FlameColor, Color3.new(1, 1, 1))
	flame.Width0 = tool.BeamWidth
	flame.Width1 = tool.BeamWidth * 2
	flame.Enabled = true
end

local function hasAutoMelt(): boolean
	return player:GetAttribute(MonetizationConfig.PassAttributePrefix .. "AutoMelt") == true
end

local function usingMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function step()
	local auto = hasAutoMelt()
	if not auto then
		autoToggled = false
	end
	if not melting and not autoToggled and not (auto and usingMouse()) then
		hideBeam()
		return
	end
	local toolId = player:GetAttribute("EquippedTool")
	local tool = type(toolId) == "string" and ToolConfig.Tools[toolId]
	local root = getRoot()
	if not tool or not root then
		hideBeam()
		return
	end

	local underCursor = blockUnderCursor(root, tool.Range)
	if not melting and not autoToggled and not underCursor then
		-- Mouse Auto-Melt only fires while you aim at a block.
		hideBeam()
		return
	end
	local target = underCursor or nearestBlock(root, tool.Range)
	if not target then
		hideBeam()
		return
	end
	showBeam(target, tool)

	local now = os.clock()
	if now >= nextHitAt then
		nextHitAt = now + 1 / tool.HitsPerSecond
		meltRemote:FireServer(target)
	end
end

local function switchTool()
	local owned = player:GetAttribute("OwnedTools")
	local current = player:GetAttribute("EquippedTool")
	if type(owned) ~= "string" or type(current) ~= "string" then
		return
	end
	local ids = string.split(owned, ",")
	if #ids < 2 then
		return
	end
	local index = table.find(ids, current) or 0
	local nextId = ids[index % #ids + 1]
	equipRemote:FireServer(nextId)
end

-- On-screen buttons for touch. Shown only when the player is using touch.
local function buildTouchButtons(): (TextButton, TextButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ToolButtons"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local function makeButton(name: string, text: string, size: number, position: UDim2): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.Text = text
		button.AnchorPoint = Vector2.new(1, 1)
		button.Size = UDim2.fromOffset(size, size)
		button.Position = position
		button.BackgroundColor3 = Color3.fromRGB(255, 140, 50)
		button.BackgroundTransparency = 0.15
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextScaled = true
		button.Font = Enum.Font.GothamBold
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = button
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.18, 0)
		padding.PaddingRight = UDim.new(0.18, 0)
		padding.Parent = button
		button.Parent = gui
		return button
	end

	-- Placed left of the jump button, within thumb reach.
	local melt = makeButton("MeltButton", "Melt", 90, UDim2.new(1, -150, 1, -40))
	local swap = makeButton("SwapButton", "Swap", 56, UDim2.new(1, -150, 1, -145))
	swap.BackgroundColor3 = Color3.fromRGB(80, 140, 220)

	local function refresh()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		melt.Visible = touch
		local owned = player:GetAttribute("OwnedTools")
		swap.Visible = touch and type(owned) == "string" and string.find(owned, ",") ~= nil
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	player:GetAttributeChangedSignal("OwnedTools"):Connect(refresh)
	refresh()
	return melt, swap
end

local function addBinding(action: InputAction, name: string, keyCode: Enum.KeyCode?, button: GuiButton?)
	local binding = Instance.new("InputBinding")
	binding.Name = name
	if keyCode then
		binding.KeyCode = keyCode
	end
	if button then
		binding.UIButton = button
	end
	binding.Parent = action
end

local function buildInputs(meltButton: TextButton, swapButton: TextButton)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage

	local context = Instance.new("InputContext")
	context.Name = "PlayContext"

	local melt = Instance.new("InputAction")
	melt.Name = "Melt"
	melt.Type = Enum.InputActionType.Bool
	addBinding(melt, "KeyboardBinding", Enum.KeyCode.MouseLeftButton, nil)
	addBinding(melt, "GamepadBinding", Enum.KeyCode.ButtonR2, nil)
	addBinding(melt, "TouchBinding", nil, meltButton)
	melt.Parent = context

	local switch = Instance.new("InputAction")
	switch.Name = "SwitchTool"
	switch.Type = Enum.InputActionType.Bool
	addBinding(switch, "KeyboardBinding", Enum.KeyCode.Q, nil)
	addBinding(switch, "GamepadBinding", Enum.KeyCode.ButtonY, nil)
	addBinding(switch, "TouchBinding", nil, swapButton)
	switch.Parent = context

	context.Parent = inputs

	melt.StateChanged:Connect(function(state: any)
		if hasAutoMelt() and not usingMouse() then
			-- Auto-Melt on touch or gamepad: each press toggles melting on or off.
			if state == true then
				autoToggled = not autoToggled
				NotificationController.Show(if autoToggled then "Auto-Melt on (tap Melt to stop)" else "Auto-Melt off", 2)
				if not autoToggled then
					hideBeam()
				end
			end
			return
		end
		melting = state == true
		if not melting then
			hideBeam()
		end
	end)
	switch.Pressed:Connect(switchTool)
end

function ToolController.Start()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	meltRemote = remotes:WaitForChild("MeltBlock") :: RemoteEvent
	equipRemote = remotes:WaitForChild("EquipTool") :: RemoteEvent
	zonesFolder = workspace:WaitForChild("Zones")

	local meltButton, swapButton = buildTouchButtons()
	buildInputs(meltButton, swapButton)

	-- Stop melting when the character respawns.
	player.CharacterAdded:Connect(function()
		melting = false
		autoToggled = false
		hideBeam()
	end)

	RunService.Heartbeat:Connect(step)
end

-- For tests and other controllers.
function ToolController.IsMelting(): boolean
	return melting
end

return ToolController
