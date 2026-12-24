--!strict
-- TutorialController: a small panel at the top centre for new players: the current step's text, "Step n of 7", a Skip
-- button, and for steps with a place to go (deposit, Thaw Station, ship) a needle that points there with the distance in studs.
-- The step number comes from the server (Player.TutorialData.Step; 0 = finished or skipped, panel hidden).
-- Placeholder looks (art pass, task 14).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EconomyConfig = require(ReplicatedStorage.Shared.Config.EconomyConfig)
local EggOdds = require(ReplicatedStorage.Shared.Config.EggOdds)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Config.TutorialConfig)

local TutorialController = {}

local player = Players.LocalPlayer

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function round(parent: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

-- Makes the Shop button throb while the player should press it.
local function pulseShop(on: boolean)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local button = gui and gui:FindFirstChild("OpenShop", true)
	if not button then
		return
	end
	local scale = button:FindFirstChild("TutorialPulse") :: UIScale?
	if on then
		if not scale then
			scale = make("UIScale", { Name = "TutorialPulse" }, button)
		end
		(scale :: UIScale).Scale = 1.07 + math.sin(os.clock() * 6) * 0.07
	elseif scale then
		scale:Destroy()
	end
end

local function targetPosition(target: string?): Vector3?
	if target == "Deposit" then
		return EconomyConfig.BaseDeposits[1]
	elseif target == "Station" then
		return EggOdds.StationPositions[1]
	elseif target == "Ship" then
		return FinaleConfig.Ships[1].Frozen.Position
	elseif target == "Penguin" then
		for _, penguin in FinaleConfig.Penguins[1] do
			if not penguin.Colony then
				return Vector3.new(penguin.X, 0, penguin.Z)
			end
		end
	end
	return nil
end

function TutorialController.Start()
	local gui = make("ScreenGui", { Name = "Tutorial", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
	local skipRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SkipTutorial") :: RemoteEvent
	local data = player:WaitForChild("TutorialData")

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(232, 92),
		BackgroundColor3 = Color3.fromRGB(20, 35, 55),
		BackgroundTransparency = 0.1,
		Visible = false,
	}, gui)
		round(panel, 12)
	make("UIStroke", { Color = Color3.fromRGB(255, 200, 80), Thickness = 2 }, panel)

	-- Landscape: top right, right of the zone melt bar (which ends 150 studs right of the centre). Portrait: under the HUD.
	local function layoutPanel()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local size = camera.ViewportSize
		if size.Y > size.X then
			panel.AnchorPoint = Vector2.new(0.5, 0)
			panel.Position = UDim2.new(0.5, 0, 0, 168 + 60 + 100)
			panel.Size = UDim2.new(0.94, 0, 0, 92)
		else
			panel.AnchorPoint = Vector2.new(1, 0)
			panel.Position = UDim2.new(1, -8, 0, 8)
			panel.Size = UDim2.fromOffset(math.clamp(size.X / 2 - 166, 220, 340), 92)
		end
	end
	local viewCamera = workspace.CurrentCamera
	if viewCamera then
		viewCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutPanel)
	end
	layoutPanel()

	local stepLabel = make("TextLabel", {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -110, 0, 16),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 200, 80),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local text = make("TextLabel", {
		Position = UDim2.fromOffset(12, 24),
		Size = UDim2.new(1, -78, 0, 64),
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, panel)
	local skip = make("TextButton", {
		Text = "Skip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(52, 22),
		BackgroundColor3 = Color3.fromRGB(80, 90, 105),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, panel)
	round(skip, 6)
	skip.Activated:Connect(function()
		skipRemote:FireServer()
	end)

	-- The needle: a bar that turns to point at the target, with the distance under it.
	local needleHolder = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 30),
		Size = UDim2.fromOffset(52, 40),
		BackgroundTransparency = 1,
		Visible = false,
	}, panel)
	local needle = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(6, 24),
		BackgroundColor3 = Color3.fromRGB(255, 120, 60),
	}, needleHolder)
	round(needle, 3)
	make("Frame", { Size = UDim2.fromScale(1, 0.4), BackgroundColor3 = Color3.fromRGB(255, 240, 200), BorderSizePixel = 0 }, needle)
	local distance = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 220, 160),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
	}, needleHolder)

	local pulsing = false
	RunService.RenderStepped:Connect(function()
		local step = data:GetAttribute("Step")
		local info = if type(step) == "number" then TutorialConfig.Steps[step] else nil
		local water = player:GetAttribute("Meltwater")
		local saving = if info and type(water) == "number" and water < TutorialConfig.CheapestUpgrade then info.Saving else nil
		local wanted = info ~= nil and info.Id == "Upgrade" and saving == nil
		if wanted or pulsing then
			pulsing = wanted
			pulseShop(wanted)
		end
		if not info then
			panel.Visible = false
			return
		end
		panel.Visible = true
		stepLabel.Text = `TUTORIAL  ·  STEP {step} OF {#TutorialConfig.Steps}`
		local count, capacity = player:GetAttribute("BackpackCount"), player:GetAttribute("BackpackCapacity")
		local full = type(count) == "number" and type(capacity) == "number" and capacity > 0 and count >= capacity
		text.Text = if full then TutorialConfig.FullText elseif saving then string.format(saving, math.floor(water :: number)) else info.Text
		local target = targetPosition(if full then "Deposit" else info.Target)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if target and root and root:IsA("BasePart") and camera then
			needleHolder.Visible = true
			local offset = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
			local look = camera.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if offset.Magnitude > 0.01 and flatLook.Magnitude > 0.01 then
				local forward = flatLook.Unit
				local dir = offset.Unit
				local cross = forward.X * dir.Z - forward.Z * dir.X
				local dot = forward:Dot(dir)
				needle.Rotation = math.deg(math.atan2(cross, dot))
			end
			distance.Text = `{math.floor(offset.Magnitude)} studs`
		else
			needleHolder.Visible = false
		end
	end)
end

return TutorialController
