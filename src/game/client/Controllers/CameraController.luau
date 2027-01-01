--!strict
-- CameraController: the player's view. First person is the main view (setting Camera = "First"); "Third" shows your character,
-- and riding a vehicle always does. It also draws the crosshair and decides when the mouse is free to click menus.
--
-- Input Action System: ReplicatedStorage.Inputs.ViewContext
--   FreeMouse  (press)  M: frees or locks the mouse in first person, to click the HUD
--   SwapView   (press)  V: first or third person (saved with the settings)
-- The mouse is also free while a panel or pop-up is open (PlayerGui attributes PanelOpen and MenuOpen). Closing the panel,
-- or clicking the world, locks it again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)

local CameraController = {}

local KICK_BACK = 13 -- how fast the view comes back after a kick

local player = Players.LocalPlayer

local firstPerson = true
local mouseFreed = false -- by the FreeMouse key
local pendingLook = Vector2.zero
local faceSpawn = 0 -- frames left in which a new character's view turns to where the spawn faces
local crosshair: Frame
local ring: UIStroke
local dot: Frame
local hint: TextLabel
local tickFrames: { Frame } = {}
local crossTool = "" -- whose crosshair is shown
local ringShown = true
local pulse = 0
local crossSize = 24 -- pixels, with the size of the hole the weapon makes
local crossShown = 24
local meter: Frame -- the ring that fills while a weapon gets ready again
local meterHalves: { UIGradient } = {}
local meterStrokes: { UIStroke } = {}
local shake = 0 -- studs, fades out
local shakeFade = 1
local kick, kickSpeed, kicked = 0, 0, 0 -- radians the view is thrown up by a shot; `kicked`: what the camera has now
local cutscene = false -- another controller has the camera
local giveWay: (() -> ())? = nil -- ends the scene that is on, if another one begins
local hintOff = false
local lockMouse = false -- the scene is moved with the mouse
local widen, widenNow = 0, 0 -- degrees added to the field of view
local turn: { From: number, FromPitch: number, To: number, Pitch: number, Started: number, Seconds: number, Last: Vector3 }? = nil

-- Steering something that flies: your turning moves the aim, and the view only a little (ViewConfig.Steering).
local steering = false
local aimYaw, aimPitch = 0, 0 -- radians the aim is away from the middle: to the left, and up
local steerLast: CFrame? = nil

local function usingMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function playerGui(): PlayerGui
	return player:WaitForChild("PlayerGui") :: PlayerGui
end

local function isRiding(): boolean
	local folder = player:FindFirstChild("VehicleData")
	local vehicle = folder and folder:GetAttribute("Vehicle")
	return type(vehicle) == "string" and vehicle ~= ""
end

local function wantsFirst(): boolean
	local settings = player:FindFirstChild("SettingsData")
	return not (settings and settings:GetAttribute("Camera") == "Third")
end

local function refreshView()
	local riding = isRiding()
	firstPerson = wantsFirst() and not riding
	-- Order matters: the smallest zoom may never be above the largest.
	player.CameraMinZoomDistance = 0.5
	if firstPerson then
		-- Not CameraMode.LockFirstPerson: that keeps the mouse locked even when a menu is open.
		player.CameraMaxZoomDistance = 0.5
	else
		player.CameraMaxZoomDistance = ViewConfig.ThirdMaxZoom
		player.CameraMinZoomDistance = if riding then ViewConfig.RideMinZoom else ViewConfig.ThirdMinZoom
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.FieldOfView = (if firstPerson then ViewConfig.FieldOfView else 70) + widenNow
	end
end

-- While on, tools rest and the crosshair is gone. The caller moves the camera. `leave`: called when another scene takes over, which
-- one without it can't be asked. `mouse`: the mouse moves something in it, so it stays locked.
function CameraController.SetCutscene(on: boolean, leave: (() -> ())?, mouse: boolean?)
	local before = giveWay
	giveWay = nil
	if on and cutscene and before then
		before()
	end
	giveWay = if on then leave else nil
	lockMouse = on and mouse == true
	cutscene = on
	local camera = workspace.CurrentCamera
	camera.CameraType = if on then Enum.CameraType.Scriptable else Enum.CameraType.Custom
	if not on then
		refreshView()
	end
end

function CameraController.IsCutscene(): boolean
	return cutscene
end

function CameraController.IsFirstPerson(): boolean
	return firstPerson
end

-- True while the mouse is for menus, so the tool must not fire.
function CameraController.IsMouseFree(): boolean
	local gui = playerGui()
	return cutscene or usingMouse() and (mouseFreed or gui:GetAttribute("PanelOpen") == true or gui:GetAttribute("MenuOpen") == true)
end

-- The ray through what the player points at: the crosshair, or the mouse cursor in third person.
function CameraController.GetAimRay(): Ray
	local camera = workspace.CurrentCamera
	if not firstPerson and usingMouse() then
		local mouse = UserInputService:GetMouseLocation()
		return camera:ViewportPointToRay(mouse.X, mouse.Y)
	end
	if aimYaw ~= 0 or aimPitch ~= 0 then
		local pitch, yaw = camera.CFrame:ToOrientation()
		return Ray.new(camera.CFrame.Position, CFrame.fromOrientation(math.clamp(pitch + aimPitch, -1.5, 1.5), yaw + aimYaw, 0).LookVector)
	end
	local size = camera.ViewportSize
	return camera:ViewportPointToRay(size.X / 2, size.Y / 2)
end

-- The line about the menus: off where there are none (a scene you walk about in).
function CameraController.SetHint(on: boolean)
	hintOff = not on
end

-- Every frame, by ToolController.
function CameraController.SetSteering(on: boolean)
	steering = on
end

-- Right after the camera script turned the view by what you did: gives most of that turn to the aim. The camera script goes on
-- from the view it finds, so nothing jumps back when the steering ends.
local function stepSteering(dt: number)
	local camera = workspace.CurrentCamera
	if not steering or not firstPerson or cutscene then
		steerLast = nil
		local fade = math.exp(-ViewConfig.Steering.Return * dt)
		aimYaw, aimPitch = aimYaw * fade, aimPitch * fade
		if math.abs(aimYaw) + math.abs(aimPitch) < 0.002 then
			aimYaw, aimPitch = 0, 0
		end
		return
	end
	local now = camera.CFrame
	local before = steerLast
	if before then
		local config = ViewConfig.Steering
		local pitch, yaw = now:ToOrientation()
		local oldPitch, oldYaw = before:ToOrientation()
		local turnedYaw = (yaw - oldYaw + math.pi) % (math.pi * 2) - math.pi
		local turnedPitch = pitch - oldPitch
		local mostYaw, mostPitch = math.rad(config.MostYaw), math.rad(config.MostPitch)
		local newYaw = math.clamp(aimYaw + turnedYaw * (1 - config.Share), -mostYaw, mostYaw)
		local newPitch = math.clamp(aimPitch + turnedPitch * (1 - config.Share), -mostPitch, mostPitch)
		-- What the aim doesn't take, the view does.
		local viewYaw, viewPitch = oldYaw + turnedYaw - (newYaw - aimYaw), math.clamp(oldPitch + turnedPitch - (newPitch - aimPitch), -1.39, 1.39)
		aimYaw, aimPitch = newYaw, newPitch
		now = CFrame.new(now.Position) * CFrame.fromOrientation(viewPitch, viewYaw, 0)
		camera.CFrame = now
	end
	steerLast = now
end

-- Turns the camera by a drag in pixels (the thumb that holds the Melt button).
function CameraController.AddLook(pixels: Vector2)
	pendingLook += pixels
end

-- `ready`: the crosshair is on something that melts.
function CameraController.SetAimState(ready: boolean)
	local color = if ready then Color3.fromRGB(255, 176, 66) else Color3.new(1, 1, 1)
	ring.Color = color
	dot.BackgroundColor3 = color
	ring.Transparency = if not ringShown then 1 elseif ready then 0.1 else 0.55
	for _, frame in tickFrames do
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = if ready then 0.05 else 0.35
	end
end

-- Every weapon has its own (ViewConfig.Crosshairs).
function CameraController.SetCrosshair(toolId: string)
	if toolId == crossTool then
		return
	end
	crossTool = toolId
	local config = ViewConfig.Crosshairs[toolId] or ViewConfig.Crosshairs.Other
	ringShown = config.Ring
	dot.Size = UDim2.fromOffset(config.Dot, config.Dot)
	for _, frame in tickFrames do
		frame:Destroy()
	end
	table.clear(tickFrames)
	for index, tick in config.Ticks do
		local turn = math.rad(tick.Turn)
		local out = Vector2.new(math.sin(turn), -math.cos(turn))
		local away = out * (tick.Gap + tick.Long / 2)
		local frame = Instance.new("Frame")
		frame.Name = "Tick"
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.new(0.5 + out.X / 2, away.X, 0.5 + out.Y / 2, away.Y)
		frame.Size = UDim2.fromOffset(tick.Wide, tick.Long)
		frame.Rotation = tick.Turn
		frame.BorderSizePixel = 0
		frame.Parent = crosshair
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0.5, 0)
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(20, 30, 50)
		edge.Transparency = 0.6
		edge.Parent = frame
		tickFrames[index] = frame
	end
end

-- The crosshair's ring is wider for weapons that make a wider hole (`radius` in studs).
function CameraController.SetHoleSize(radius: number)
	crossSize = 16 + math.min(radius, 30) * 2.1
end

-- A ring round the crosshair that fills from 0 to 1 (a weapon that gets ready again). nil hides it.
function CameraController.SetMeter(share: number?, color: Color3?)
	meter.Visible = share ~= nil
	if not share then
		return
	end
	-- Two half rings: the right one turns in first, then the left one.
	local turned = math.clamp(share, 0, 1) * 360
	meterHalves[1].Rotation = math.min(turned, 180)
	meterHalves[2].Rotation = math.max(turned, 180)
	for _, stroke in meterStrokes do
		stroke.Color = color or Color3.fromRGB(255, 176, 66)
	end
end

function CameraController.Pulse()
	pulse = 1
end

-- Shakes the view by up to `studs`, fading over `seconds`. Off for players who asked their device for less motion.
function CameraController.Shake(studs: number, seconds: number)
	if game:GetService("GuiService").ReducedMotionEnabled or studs < shake then
		return
	end
	shake, shakeFade = studs, studs / math.max(seconds, 0.1)
end

-- A heavy shot throws the view up by up to `degrees`; it comes back by itself. Off for players who asked for less motion.
function CameraController.Kick(degrees: number)
	if not game:GetService("GuiService").ReducedMotionEnabled then
		kickSpeed += math.rad(degrees) * KICK_BACK * math.exp(1)
	end
end

-- Widens the view by some degrees, smoothly (0 = back to normal).
function CameraController.Widen(degrees: number)
	widen = degrees
end

-- Turns the view towards a flat `direction` and a `pitch` (radians up) over some seconds. Looking around yourself ends it.
function CameraController.TurnTo(direction: Vector3, pitch: number, seconds: number)
	local look = workspace.CurrentCamera.CFrame
	local fromPitch, from = look:ToOrientation()
	local _, to = CFrame.lookAlong(Vector3.zero, direction):ToOrientation()
	-- The short way round.
	to = from + (to - from + math.pi) % (math.pi * 2) - math.pi
	turn = { From = from, FromPitch = fromPitch, To = to, Pitch = pitch, Started = os.clock(), Seconds = seconds, Last = look.LookVector }
end

local function stepTurn(camera: Camera)
	local now = turn
	if not now then
		return
	end
	if now.Last:Dot(camera.CFrame.LookVector) < 0.99995 then
		turn = nil -- the player looks somewhere themself
		return
	end
	local way = math.clamp((os.clock() - now.Started) / now.Seconds, 0, 1)
	local eased = way * way * (3 - 2 * way)
	camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.fromOrientation(now.FromPitch + (now.Pitch - now.FromPitch) * eased, now.From + (now.To - now.From) * eased, 0)
	now.Last = camera.CFrame.LookVector
	if way >= 1 then
		turn = nil
	end
end

local function buildGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "View"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -1
	gui.Parent = playerGui()

	crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(24, 24)
	crosshair.BackgroundTransparency = 1
	crosshair.Parent = gui
	Instance.new("UICorner", crosshair).CornerRadius = UDim.new(0.5, 0)
	ring = Instance.new("UIStroke")
	ring.Thickness = 2
	ring.Color = Color3.new(1, 1, 1)
	ring.Parent = crosshair
	dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(5, 5)
	dot.BorderSizePixel = 0
	dot.Parent = crosshair
	Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromRGB(20, 30, 50)
	outline.Transparency = 0.4
	outline.Parent = dot

	meter = Instance.new("Frame")
	meter.Name = "Meter"
	meter.AnchorPoint = Vector2.new(0.5, 0.5)
	meter.Position = UDim2.fromScale(0.5, 0.5)
	meter.Size = UDim2.new(1, 14, 1, 14)
	meter.BackgroundTransparency = 1
	meter.Visible = false
	meter.Parent = crosshair
	for index, side in { 0.5, 0 } do
		local half = Instance.new("Frame")
		half.Name = `Half{index}`
		half.Position = UDim2.new(side, if index == 1 then 0 else -4, 0, -4)
		half.Size = UDim2.new(0.5, 4, 1, 8)
		half.BackgroundTransparency = 1
		half.ClipsDescendants = true
		half.Parent = meter
		local circle = Instance.new("Frame")
		circle.AnchorPoint = Vector2.new(if index == 1 then 0.5 else 0.5, 0.5)
		circle.Position = UDim2.fromScale(if index == 1 then 0 else 1, 0.5)
		circle.Size = UDim2.new(2, -8, 1, -8)
		circle.BackgroundTransparency = 1
		circle.Parent = half
		Instance.new("UICorner", circle).CornerRadius = UDim.new(0.5, 0)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Parent = circle
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = stroke
		meterStrokes[index], meterHalves[index] = stroke, gradient
	end

	hint = Instance.new("TextLabel")
	hint.Name = "MouseHint"
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Size = UDim2.fromOffset(220, 18)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.FredokaOne
	hint.TextSize = 14
	hint.TextColor3 = Color3.new(1, 1, 1)
	hint.TextStrokeTransparency = 0.4
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.Text = "M: use the menus"
	hint.Parent = gui
	local function place()
		local clear = playerGui():GetAttribute("BottomClear")
		hint.Position = UDim2.new(0, 12, 1, -(if type(clear) == "number" then clear else 60))
	end
	playerGui():GetAttributeChangedSignal("BottomClear"):Connect(place)
	place()
end

local function buildInputs()
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "ViewContext"
	local function key(name: string, keyCode: Enum.KeyCode, pressed: () -> ())
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.KeyCode = keyCode
		binding.Parent = action
		action.Parent = context
		action.Pressed:Connect(pressed)
	end
	key("FreeMouse", Enum.KeyCode.M, function()
		mouseFreed = not mouseFreed
	end)
	local setRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSetting") :: RemoteFunction
	key("SwapView", Enum.KeyCode.V, function()
		setRemote:InvokeServer("Camera", if wantsFirst() then "Third" else "First")
	end)
	context.Parent = inputs
end

-- True if the mouse is over something it can click.
local function overButton(): boolean
	local mouse = UserInputService:GetMouseLocation()
	local inset = game:GetService("GuiService"):GetGuiInset()
	for _, object in playerGui():GetGuiObjectsAtPosition(mouse.X - inset.X, mouse.Y - inset.Y) do
		if object:IsA("GuiButton") then
			return true
		end
	end
	return false
end

function CameraController.Start()
	buildGui()
	buildInputs()

	local settings = player:WaitForChild("SettingsData")
	settings:GetAttributeChangedSignal("Camera"):Connect(refreshView)
	local function watchVehicle(folder: Instance)
		folder:GetAttributeChangedSignal("Vehicle"):Connect(refreshView)
	end
	local vehicle = player:FindFirstChild("VehicleData")
	if vehicle then
		watchVehicle(vehicle)
	end
	player.ChildAdded:Connect(function(child)
		if child.Name == "VehicleData" then
			watchVehicle(child)
			refreshView()
		end
	end)
	refreshView()

	playerGui():GetAttributeChangedSignal("PanelOpen"):Connect(function()
		if playerGui():GetAttribute("PanelOpen") ~= true then
			mouseFreed = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if mouseFreed and not processed and input.UserInputType == Enum.UserInputType.MouseButton1 and not overButton() then
			mouseFreed = false
		end
	end)

	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		faceSpawn = 10
	end)
	if player.Character then
		faceSpawn = 10
	end

	-- Before the camera script runs: it reads the camera's direction and keeps it.
	RunService:BindToRenderStep("MeltThumbLook", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local camera = workspace.CurrentCamera
		if kicked ~= 0 then
			camera.CFrame *= CFrame.Angles(-kicked, 0, 0) -- or the camera script would keep it
			kicked = 0
		end
		if math.abs(widen - widenNow) > 0.05 then
			local before = widenNow
			widenNow += (widen - widenNow) * math.min(dt * 2.5, 1)
			camera.FieldOfView += widenNow - before
		end
		if cutscene then
			pendingLook = Vector2.zero
			return
		end
		if pendingLook.Magnitude > 0 then
			turn = nil
		end
		stepTurn(camera)
		if faceSpawn > 0 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				faceSpawn -= 1
				local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
				local facing = if spawn then spawn.CFrame.LookVector else root.CFrame.LookVector
				camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, facing)
			end
			pendingLook = Vector2.zero
		elseif pendingLook.Magnitude > 0 then
			local speed = math.rad(ViewConfig.TouchLookSpeed)
			local pitch, yaw = camera.CFrame:ToOrientation()
			pitch = math.clamp(pitch - pendingLook.Y * speed, math.rad(-78), math.rad(78))
			camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.fromOrientation(pitch, yaw - pendingLook.X * speed, 0)
			pendingLook = Vector2.zero
		end
	end)
	-- Straight after the camera script, before the arm and the aim (ToolController).
	local lastPosition: Vector3? = nil
	local lastVelocity = Vector3.zero
	local trail = Vector3.zero -- how far the camera is behind the character
	local frame = 1 / 60 -- the usual frame time: the measured one jitters, although the screen's steps are even
	RunService:BindToRenderStep("MeltSmoothSteps", Enum.RenderPriority.Camera.Value + 1, function(dt)
		stepSteering(dt)
		-- A slow frame counts in full; small differences are averaged out.
		frame = if dt > frame * 1.6 then frame else frame + (dt - frame) * 0.05
		local step = if dt > frame * 1.6 then dt else frame
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if cutscene or not firstPerson or not root or not root:IsA("BasePart") then
			lastPosition = nil
			return
		end
		local position, velocity = root.Position, root.AssemblyLinearVelocity
		if lastPosition then
			-- What the character's speed does not explain is a step.
			local jolt = position - lastPosition - (velocity + lastVelocity) / 2 * step
			trail = if jolt.Magnitude > ViewConfig.StepMax then Vector3.zero else (trail - jolt) * math.exp(-ViewConfig.StepSmoothing * dt)
			if trail.Magnitude > ViewConfig.StepMax then
				trail = trail.Unit * ViewConfig.StepMax
			end
			workspace.CurrentCamera.CFrame += trail
		else
			trail = Vector3.zero
		end
		lastPosition, lastVelocity = position, velocity
	end)
	-- Shaking only moves the camera: the camera script would keep a turn. A kick is taken back before that script runs.
	RunService:BindToRenderStep("MeltShake", Enum.RenderPriority.Camera.Value + 2, function(dt)
		if kick ~= 0 or kickSpeed ~= 0 then
			local left = math.min(dt, 0.1)
			while left > 0 do
				local piece = math.min(left, 1 / 120)
				left -= piece
				kickSpeed -= (kick * KICK_BACK * KICK_BACK + kickSpeed * 2 * KICK_BACK) * piece
				kick += kickSpeed * piece
			end
			if math.abs(kick) < 1e-4 and math.abs(kickSpeed) < 1e-3 then
				kick, kickSpeed = 0, 0
			end
			if not cutscene then
				kicked = kick
				workspace.CurrentCamera.CFrame *= CFrame.Angles(kicked, 0, 0)
			end
		end
		if shake > 0 then
			local t = os.clock() * 34
			local camera = workspace.CurrentCamera
			camera.CFrame *= CFrame.new(math.noise(t, 1.5) * shake, math.noise(t, 7.5) * shake, 0)
			shake = math.max(shake - shakeFade * dt, 0)
		end
	end)
	-- After the camera script, which locks the mouse in first person every frame.
	local wasFree = false
	RunService:BindToRenderStep("MeltFreeMouse", Enum.RenderPriority.Last.Value, function()
		if cutscene and lockMouse then
			if usingMouse() then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			end
			wasFree = true
			return
		end
		local free = firstPerson and CameraController.IsMouseFree()
		if free then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		elseif wasFree and firstPerson then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		wasFree = free
	end)
	RunService.RenderStepped:Connect(function(dt)
		local free = CameraController.IsMouseFree()
		local mouse = usingMouse()
		-- In third person with a mouse the cursor itself is the aim.
		crosshair.Visible = not free and (firstPerson or not mouse)
		hint.Visible = firstPerson and mouse and not free and not hintOff
		UserInputService.MouseIconEnabled = not (mouse and (firstPerson and not free or cutscene and lockMouse))
		pulse *= math.exp(-14 * dt)
		crossShown += (crossSize - crossShown) * (1 - math.exp(-12 * dt))
		local size = crossShown + pulse * 7
		crosshair.Size = UDim2.fromOffset(size, size)
		if aimYaw ~= 0 or aimPitch ~= 0 then
			local ray = CameraController.GetAimRay()
			local spot = workspace.CurrentCamera:WorldToViewportPoint(ray.Origin + ray.Direction * 50)
			crosshair.Position = UDim2.fromOffset(spot.X, spot.Y)
		else
			crosshair.Position = UDim2.fromScale(0.5, 0.5)
		end
	end)
end

return CameraController
