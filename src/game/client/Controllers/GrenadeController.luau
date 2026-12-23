--!strict
-- GrenadeController: the Thermite grenade's button, throw input and blast effect (placeholder looks).
--
-- Input Action System: ReplicatedStorage.Inputs.GadgetContext.ThrowGrenade (press)
--   G / ButtonX / the on-screen button (the same button buys the grenade until you own it).
-- Aim: the ice under the mouse cursor, else a point 30 studs in front of the character. The server checks range,
-- cooldown, ownership and zone, and does all the damage; this script only sends the intent and plays the effect.
-- Reads Player.GadgetData: ThermiteOwned, ThermiteReadyAt (server time).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GrenadeConfig = require(ReplicatedStorage.Shared.Config.GrenadeConfig)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local NotificationController = require(script.Parent.NotificationController)

local HudLayout = require(script.Parent.HudLayout)

local GrenadeController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local BUY_COLOR = Color3.fromRGB(60, 170, 100)
local THROW_COLOR = Color3.fromRGB(230, 90, 40)
local WAIT_COLOR = Color3.fromRGB(110, 90, 85)
local LOCKED_COLOR = Color3.fromRGB(80, 90, 105)
local AIM_AHEAD = 30
local FLIGHT_SECONDS = 0.45

local function gadgetAttribute(name: string): any
	local folder = player:FindFirstChild("GadgetData")
	return if folder then folder:GetAttribute(name) else nil
end

local function aimPoint(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		local zones = workspace:FindFirstChild("Zones")
		if zones then
			local mouse = UserInputService:GetMouseLocation()
			local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { zones, workspace.Terrain }
			params.IgnoreWater = true
			local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
			if result then
				local flat = Vector3.new(result.Position.X - root.Position.X, 0, result.Position.Z - root.Position.Z)
				if flat.Magnitude <= GrenadeConfig.MaxThrowRange then
					return result.Position
				end
			end
		end
	end
	local look = root.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	forward = if forward.Magnitude > 0.01 then forward.Unit else Vector3.new(0, 0, -1)
	return root.Position + forward * AIM_AHEAD
end

-- Placeholder effect: a small ball flies in an arc, then an orange blast sphere grows and fades.
local function playBlast(position: Vector3)
	if player:GetAttribute("LowPerformance") then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local start = if root and root:IsA("BasePart") then root.Position else position + Vector3.new(0, 20, 0)

	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 1.2
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromRGB(255, 120, 40)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CFrame = CFrame.new(start)
	ball.Parent = workspace.Terrain

	local t = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		t += dt
		local alpha = math.min(t / FLIGHT_SECONDS, 1)
		local flat = start:Lerp(position, alpha)
		ball.Position = flat + Vector3.new(0, math.sin(alpha * math.pi) * 14, 0)
		if alpha >= 1 then
			connection:Disconnect()
			ball:Destroy()
			local blast = Instance.new("Part")
			blast.Shape = Enum.PartType.Ball
			blast.Size = Vector3.one * 2
			blast.Material = Enum.Material.Neon
			blast.Color = Color3.fromRGB(255, 140, 40)
			blast.Transparency = 0.2
			blast.Anchored = true
			blast.CanCollide = false
			blast.CanQuery = false
			blast.CanTouch = false
			blast.Position = position
			blast.Parent = workspace.Terrain
			local tween = TweenService:Create(
				blast,
				TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.one * GrenadeConfig.BlastRadius * 2, Transparency = 1 }
			)
			tween.Completed:Once(function()
				blast:Destroy()
			end)
			tween:Play()
		end
	end)
end

function GrenadeController.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local buyRemote = remotes:WaitForChild("BuyGrenade") :: RemoteFunction
	local throwRemote = remotes:WaitForChild("ThrowGrenade") :: RemoteFunction
	local blastEvent = remotes:WaitForChild("GrenadeBlast") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "Grenade"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 0 -- under the panels (Shop and others are 1 or more)
	gui.Parent = player:WaitForChild("PlayerGui")

	local button = Instance.new("TextButton")
	button.Name = "GrenadeButton"
	HudLayout.PlaceLeft(button, 12, HudLayout.GrenadeRowY) -- under the deposit buttons
	button.Size = UDim2.fromOffset(66, 44)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 11
	button.TextWrapped = true
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button

	local busy = false

	local function refresh()
		local owned = gadgetAttribute("ThermiteOwned") == true
		local highest = (player:GetAttribute("HighestZone") :: number?) or 1
		if owned then
			local wait = ((gadgetAttribute("ThermiteReadyAt") :: number?) or 0) - workspace:GetServerTimeNow()
			if wait > 0 then
				button.Text = `Thermite\n{math.ceil(wait)}s`
				button.BackgroundColor3 = WAIT_COLOR
			else
				button.Text = "Throw\nThermite"
				button.BackgroundColor3 = THROW_COLOR
			end
		elseif highest < GrenadeConfig.UnlockZone then
			button.Text = `Thermite\nZone {GrenadeConfig.UnlockZone}`
			button.BackgroundColor3 = LOCKED_COLOR
		else
			button.Text = `Thermite\n{Format.Short(GrenadeConfig.Price)}`
			local meltwater = (player:GetAttribute("Meltwater") :: number?) or 0
			button.BackgroundColor3 = if meltwater >= GrenadeConfig.Price then BUY_COLOR else LOCKED_COLOR
		end
	end

	local function act()
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, why
			if gadgetAttribute("ThermiteOwned") == true then
				local target = aimPoint()
				if target then
					ok, why = throwRemote:InvokeServer(target)
				end
			else
				ok, why = buyRemote:InvokeServer()
				if ok then
					NotificationController.Show("You bought Thermite grenades!")
				end
			end
			if ok == false and type(why) == "string" and why ~= "Not ready" then
				NotificationController.Show(why)
			end
			busy = false
		end)
	end
	button.Activated:Connect(act)

	-- Input Action System: G / gamepad X press the same action as the button.
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "GadgetContext"
	local action = Instance.new("InputAction")
	action.Name = "ThrowGrenade"
	action.Type = Enum.InputActionType.Bool
	local keyboard = Instance.new("InputBinding")
	keyboard.Name = "KeyboardBinding"
	keyboard.KeyCode = Enum.KeyCode.G
	keyboard.Parent = action
	local gamepad = Instance.new("InputBinding")
	gamepad.Name = "GamepadBinding"
	gamepad.KeyCode = Enum.KeyCode.ButtonX
	gamepad.Parent = action
	action.Parent = context
	context.Parent = inputs
	action.Pressed:Connect(function()
		if gadgetAttribute("ThermiteOwned") == true then
			act()
		end
	end)

	blastEvent.OnClientEvent:Connect(function(position: unknown)
		if typeof(position) == "Vector3" then
			playBlast(position)
		end
	end)

	player.AttributeChanged:Connect(refresh)
	local function watch(folder: Instance)
		folder.AttributeChanged:Connect(refresh)
		refresh()
	end
	local existing = player:FindFirstChild("GadgetData")
	if existing then
		watch(existing)
	end
	player.ChildAdded:Connect(function(child)
		if child.Name == "GadgetData" then
			watch(child)
		end
	end)
	-- The cooldown countdown on the button.
	task.spawn(function()
		while true do
			task.wait(0.25)
			refresh()
		end
	end)
	refresh()
end

return GrenadeController
