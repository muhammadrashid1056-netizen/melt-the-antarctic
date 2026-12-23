--!strict
-- ToolController: input, aiming and the local melt effect for the player's own tool.
--
-- Input Action System (built here so it lives in Git):
--   ReplicatedStorage.Inputs.PlayContext
--     Melt        (hold)  Mouse left / ButtonR2 / on-screen Melt button
--     SwitchTool  (press) Q / ButtonY / on-screen Swap button
-- Auto-Melt pass (player attribute Pass_AutoMelt): the tool fires on its own while you aim. With a mouse, it fires
-- whenever the crosshair is on ice or snow in range (no button held). With touch or a gamepad the Melt button becomes
-- a toggle: tap once to start melting, tap again to stop. The server still checks every hit.
-- Aim: only what the crosshair points at (CameraController.GetAimRay), an ice block or a spot of snow. The tool never
-- picks a target by itself. The arm, tool and flame are ViewmodelController (first person), ToolPoseController (third
-- person) and ToolFlame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ToolHeat = require(ReplicatedStorage.Shared.Util.ToolHeat)
local CameraController = require(script.Parent.CameraController)
local NotificationController = require(script.Parent.NotificationController)
local SoundController = require(script.Parent.SoundController)
local ToolFlame = require(script.Parent.ToolFlame)
local ToolHitEffects = require(script.Parent.ToolHitEffects)
local ToolPoseController = require(script.Parent.ToolPoseController)
local ViewmodelController = require(script.Parent.ViewmodelController)

local ToolController = {}

local player = Players.LocalPlayer

local remotes: Folder
local meltRemote: RemoteEvent
local meltPointRemote: RemoteEvent
local equipRemote: RemoteEvent

local melting = false
local autoToggled = false -- Auto-Melt on touch or gamepad: the Melt button toggles
local nextHitAt = 0
local flame: ToolFlame.ToolFlame
local flameEnd = Vector3.zero
local heatState = ToolHeat.new()
local shownHeat = 0
local wasUsing = false
local wasMelting = false

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Include
aimParams.IgnoreWater = true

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

-- True for a spot on a field's snow or ice, false for bare ground (which is terrain too, at the field's lowest height).
local function isMeltable(position: Vector3): boolean
	for _, field in MeltConfig.Fields do
		local at = position - field.Corner
		if at.Y > MeltConfig.BareHeight and at.X >= 0 and at.X <= field.CellsX * MeltConfig.Cell and at.Z >= 0 and at.Z <= field.CellsZ * MeltConfig.Cell then
			return true
		end
	end
	return false
end

local function usingMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

type Aim = { Block: BasePart?, Point: Vector3?, Ice: boolean, FlameEnd: Vector3, TooFar: boolean? }

-- What the crosshair points at: an ice block, or a spot of snow or ice, in range. If the ray lands on bare ground, snow
-- within a step of that spot counts (ViewConfig.AssistRadius). Nothing else around the player is ever chosen.
-- `keep`: the tool is already melting; the spot sinks and slides away a little, so it may then be slightly further off
-- (within what the server allows).
local function findAim(root: BasePart, toolRange: number, keep: boolean): Aim
	local range = toolRange + (if keep then ToolConfig.KeepRange else 0)
	local ray = CameraController.GetAimRay()
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	local reachEnd = ray.Origin + ray.Direction * ((ray.Origin - root.Position).Magnitude + range)
	if not result then
		return { Ice = false, FlameEnd = reachEnd }
	end
	local position = result.Position
	if isIceBlock(result.Instance) then
		local block = result.Instance :: BasePart
		if distanceToBlock(root.Position, block) <= range then
			return { Block = block, Ice = true, FlameEnd = position }
		end
		return { Ice = false, FlameEnd = reachEnd, TooFar = true }
	end
	if ToolConfig.GetReach(root.Position, position) > range then
		return { Ice = false, FlameEnd = reachEnd, TooFar = isMeltable(position) }
	end
	if isMeltable(position) then
		return { Point = position, Ice = result.Material == Enum.Material.Glacier or result.Material == Enum.Material.Ice, FlameEnd = position }
	end
	local radius = if usingMouse() then ViewConfig.AssistRadius else ViewConfig.AssistRadiusThumb
	for index = 0, 7 do
		local angle = index / 8 * math.pi * 2
		local from = position + Vector3.new(math.cos(angle) * radius, 6, math.sin(angle) * radius)
		local near = workspace:Raycast(from, Vector3.new(0, -7, 0), terrainOnly)
		if near and isMeltable(near.Position) and ToolConfig.GetReach(root.Position, near.Position) <= range then
			return { Point = near.Position, Ice = false, FlameEnd = position }
		end
	end
	return { Ice = false, FlameEnd = position }
end

local function hasAutoMelt(): boolean
	return player:GetAttribute(MonetizationConfig.PassAttributePrefix .. "AutoMelt") == true
end

local function hideAll()
	flame:Hide()
	ViewmodelController.Hide()
	CameraController.SetAimState(false, false)
end

-- Runs every frame, straight after the camera moved.
local function step(dt: number)
	local auto = hasAutoMelt()
	if not auto then
		autoToggled = false
	end
	local toolId = player:GetAttribute("EquippedTool")
	local tool = type(toolId) == "string" and ToolConfig.Tools[toolId]
	local root = getRoot()
	if not tool or not root then
		hideAll()
		return
	end

	local aim = findAim(root, tool.Range, wasMelting)
	local onTarget = aim.Block ~= nil or aim.Point ~= nil
	-- With Auto-Melt and a mouse the tool fires by itself, but only at what you point at.
	local using = (melting or autoToggled or (auto and usingMouse() and onTarget)) and not CameraController.IsMouseFree()
	wasMelting = using and onTarget
	CameraController.SetAimState(onTarget, using and aim.TooFar == true)

	-- The flame glides after the crosshair instead of jumping.
	flameEnd = if using and wasUsing then flameEnd:Lerp(aim.FlameEnd, 1 - math.exp(-ViewConfig.AimSmoothing * dt)) else aim.FlameEnd
	wasUsing = using

	local tip: Vector3
	if CameraController.IsFirstPerson() then
		tip = ViewmodelController.Update(dt, toolId :: string, using, flameEnd)
	else
		ViewmodelController.Hide()
		local attachment = getToolTip()
		tip = if attachment then attachment.WorldPosition else root.Position
		if using then
			ToolPoseController.SetAim(player, flameEnd, 0.15)
		end
	end
	local heat = if using and onTarget and heatState.Tool == toolId then heatState.Value else 0
	shownHeat += (heat - shownHeat) * (1 - math.exp(-6 * dt))
	flame:Update(toolId :: string, tip, flameEnd, using, true, shownHeat)

	local now = os.clock()
	if not using or not onTarget or now < nextHitAt then
		return
	end
	-- Keeps the average rate exact although frames don't line up with it.
	local interval = 1 / tool.HitsPerSecond
	nextHitAt = if now - nextHitAt < interval then nextHitAt + interval else now + interval
	ViewmodelController.Kick()
	CameraController.Pulse()
	local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
	if aim.Block then
		meltRemote:FireServer(aim.Block)
		ToolHeat.Hit(heatState, toolId :: string, aim.Block.Position, now)
		ToolHitEffects.Show(toolId :: string, eye, tip, aim.FlameEnd, true, false)
	else
		local point = aim.Point :: Vector3
		meltPointRemote:FireServer(point)
		ToolHeat.Hit(heatState, toolId :: string, point, now)
		-- Shown at once, before the server's answer, which hides the network delay.
		ToolHitEffects.Show(toolId :: string, eye, tip, point, aim.Ice, true)
		SoundController.Play("MeltHit")
	end
end

-- The player's tools, in shop order (attributes ToolLevel_<Id>, 0 = not owned).
local function ownedTools(): { string }
	local ids = {}
	for toolId in ToolConfig.Tools do
		local level = player:GetAttribute("ToolLevel_" .. toolId)
		if type(level) == "number" and level > 0 then
			table.insert(ids, toolId)
		end
	end
	table.sort(ids, function(a, b)
		return ToolConfig.Tools[a].Order < ToolConfig.Tools[b].Order
	end)
	return ids
end

local function switchTool()
	local current = player:GetAttribute("EquippedTool")
	if type(current) ~= "string" then
		return
	end
	local ids = ownedTools()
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
		swap.Visible = touch and #ownedTools() > 1
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	for toolId in ToolConfig.Tools do
		player:GetAttributeChangedSignal("ToolLevel_" .. toolId):Connect(refresh)
	end
	refresh()

	-- The thumb that holds Melt also turns the camera, so you can sweep while melting.
	local last: { [InputObject]: Vector3 } = {}
	melt.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			last[input] = input.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local before = last[input]
		if before then
			local moved = input.Position - before
			last[input] = input.Position
			CameraController.AddLook(Vector2.new(moved.X, moved.Y))
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		last[input] = nil
	end)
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
			end
			return
		end
		melting = state == true
	end)
	switch.Pressed:Connect(switchTool)
end

function ToolController.Start()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	meltRemote = remotes:WaitForChild("MeltBlock") :: RemoteEvent
	meltPointRemote = remotes:WaitForChild("MeltPoint") :: RemoteEvent
	equipRemote = remotes:WaitForChild("EquipTool") :: RemoteEvent
	aimParams.FilterDescendantsInstances = { workspace:WaitForChild("Zones"), workspace.Terrain }
	flame = ToolFlame.new()

	local meltButton, swapButton = buildTouchButtons()
	buildInputs(meltButton, swapButton)

	-- Stop melting when the character respawns.
	player.CharacterAdded:Connect(function()
		melting = false
		autoToggled = false
	end)

	RunService:BindToRenderStep("MeltTool", Enum.RenderPriority.Camera.Value + 2, step)
end

-- For tests and other controllers.
function ToolController.IsMelting(): boolean
	return melting
end

return ToolController
