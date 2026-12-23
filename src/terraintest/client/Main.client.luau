--!strict
-- Terrain test, client: melting by hand, the automatic test and its result panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

local shared_ = ReplicatedStorage:WaitForChild("TerrainTest")
local TestConfig = require(shared_:WaitForChild("TestConfig")) :: any
local meltRemote = shared_:WaitForChild("Melt") :: RemoteEvent
local probeRemote = shared_:WaitForChild("Probe") :: RemoteEvent
local loadRemote = shared_:WaitForChild("SetLoad") :: RemoteEvent
local unstuckRemote = shared_:WaitForChild("Unstuck") :: RemoteEvent

local player = Players.LocalPlayer
local terrain = workspace.Terrain

local toolId = "Sweep"
local melting = false
local testing = false

---------------------------------------------------------------- Screen

StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false) -- it covers the readout on small screens
local gui = Instance.new("ScreenGui")
gui.Name = "TerrainTestGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function style(object: any, color: Color3)
	object.BackgroundColor3 = color
	object.BackgroundTransparency = 0.1
	object.TextColor3 = Color3.new(1, 1, 1)
	object.Font = Enum.Font.GothamBold
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = object
end

local function makeButton(text: string, size: Vector2, position: UDim2, anchor: Vector2, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = text
	button.Text = text
	button.TextSize = 16
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.AnchorPoint = anchor
	button.Position = position
	style(button, color)
	button.Parent = gui
	return button
end

local ORANGE, BLUE, GREEN = Color3.fromRGB(225, 110, 30), Color3.fromRGB(45, 95, 170), Color3.fromRGB(30, 130, 70)
local meltButton = makeButton("Melt", Vector2.new(90, 90), UDim2.new(1, -120, 1, -20), Vector2.new(1, 1), ORANGE)
local toolButton = makeButton("Tool: Sweep", Vector2.new(110, 40), UDim2.new(1, -120, 1, -118), Vector2.new(1, 1), BLUE)
local startButton = makeButton("Start test", Vector2.new(110, 40), UDim2.new(1, -8, 0, 8), Vector2.new(1, 0), GREEN)
local unstuckButton = makeButton("Unstuck", Vector2.new(110, 40), UDim2.new(1, -8, 0, 54), Vector2.new(1, 0), BLUE)

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0, 8)
status.Size = UDim2.fromOffset(250, 58)
status.TextSize = 13
status.TextWrapped = true
style(status, Color3.fromRGB(20, 30, 55))
status.Parent = gui

local results = Instance.new("TextLabel")
results.Name = "Results"
results.AnchorPoint = Vector2.new(0.5, 0.5)
results.Position = UDim2.fromScale(0.5, 0.5)
results.Size = UDim2.new(0.96, 0, 0.9, 0)
results.TextScaled = true
results.TextXAlignment = Enum.TextXAlignment.Left
results.Visible = false
results.ZIndex = 5
style(results, Color3.fromRGB(15, 22, 42))
results.BackgroundTransparency = 0
local textLimit = Instance.new("UITextSizeConstraint")
textLimit.MaxTextSize = 18
textLimit.MinTextSize = 8
textLimit.Parent = results
local padding = Instance.new("UIPadding")
padding.PaddingLeft = UDim.new(0, 14)
padding.PaddingRight = UDim.new(0, 14)
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 8)
padding.Parent = results
results.Parent = gui

local closeButton = makeButton("Close", Vector2.new(90, 40), UDim2.new(0.98, -8, 0.95, -8), Vector2.new(1, 1), BLUE)
closeButton.ZIndex = 6
closeButton.Visible = false
closeButton.Activated:Connect(function()
	results.Visible = false
	closeButton.Visible = false
end)

---------------------------------------------------------------- Input

local function addAction(context: InputContext, name: string, keys: { Enum.KeyCode }, button: GuiButton): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton = button
	touch.Parent = action
	action.Parent = context
	return action
end

local context = Instance.new("InputContext")
context.Name = "TerrainTestContext"
local meltAction = addAction(context, "Melt", { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 }, meltButton)
local toolAction = addAction(context, "SwitchTool", { Enum.KeyCode.Q, Enum.KeyCode.ButtonY }, toolButton)
context.Parent = ReplicatedStorage

meltAction.StateChanged:Connect(function(state: any)
	melting = state == true
end)
toolAction.Pressed:Connect(function()
	toolId = if toolId == "Sweep" then "Carve" else "Sweep"
	toolButton.Text = `Tool: {toolId}`
end)
unstuckButton.Activated:Connect(function()
	unstuckRemote:FireServer()
end)

---------------------------------------------------------------- Melting by hand

local steamSpot = Instance.new("Attachment")
steamSpot.Name = "MySteam"
steamSpot.Parent = terrain
local steam = Instance.new("ParticleEmitter")
steam.Rate = 25
steam.Lifetime = NumberRange.new(0.8, 1.5)
steam.Speed = NumberRange.new(4, 8)
steam.SpreadAngle = Vector2.new(30, 30)
steam.Size = NumberSequence.new(1.5, 6)
steam.Transparency = NumberSequence.new(0.5, 1)
steam.Enabled = false
steam.Parent = steamSpot

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { terrain }
terrainOnly.IgnoreWater = true

-- Mouse: the ground under the cursor. Touch and gamepad: where the camera looks, or the ground just ahead.
local function findAim(root: BasePart): Vector3?
	local camera = workspace.CurrentCamera
	local range = TestConfig.Range
	local hit: RaycastResult? = nil
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		hit = workspace:Raycast(ray.Origin, ray.Direction * 300, terrainOnly)
	else
		hit = workspace:Raycast(root.Position + Vector3.new(0, 2, 0), camera.CFrame.LookVector * range, terrainOnly)
		if not hit then
			local ahead = root.Position + root.CFrame.LookVector * 9 + Vector3.new(0, 10, 0)
			hit = workspace:Raycast(ahead, Vector3.new(0, -30, 0), terrainOnly)
		end
	end
	if hit and (hit.Position - root.Position).Magnitude <= range then
		return hit.Position
	end
	return nil
end

local nextHit = 0
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local aim = if melting and root and root:IsA("BasePart") then findAim(root) else nil
	steam.Enabled = aim ~= nil
	if not aim then
		return
	end
	steamSpot.WorldPosition = aim
	local now = os.clock()
	if now >= nextHit then
		nextHit = now + 1 / TestConfig.HitsPerSecond
		meltRemote:FireServer(aim, toolId)
	end
end)

---------------------------------------------------------------- Measuring

type Sample = {
	Frames: { number }, -- seconds each
	Delays: { number },
	Timeouts: number,
	Received: { number },
	Memory: { number }, -- one a second
	TerrainMemory: number,
	Cells: { number },
	ServerWork: { number },
	WorstFlush: number,
}

local sample: Sample? = nil
RunService.RenderStepped:Connect(function(delta)
	if sample then
		table.insert(sample.Frames, delta)
	end
end)

local function average(values: { number }): number
	local total = 0
	for _, value in values do
		total += value
	end
	return if #values > 0 then total / #values else 0
end

-- The value that `share` (0 to 1) of the list is at or below.
local function percentile(values: { number }, share: number): number
	if #values == 0 then
		return 0
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(#sorted * share), 1, #sorted)]
end

local probeRegion = Region3.new(TestConfig.ProbeCorner, TestConfig.ProbeCorner + Vector3.one * TestConfig.Cell)
local function readProbe(): number
	local _, fills = terrain:ReadVoxels(probeRegion, TestConfig.Cell)
	return (fills :: any)[1][1][1]
end

-- Seconds from asking the server for a terrain change to seeing it here, or nil if it never came.
local function probe(): number?
	local before = readProbe()
	local started = os.clock()
	probeRemote:FireServer()
	while os.clock() - started < TestConfig.ProbeTimeout do
		RunService.Heartbeat:Wait()
		if math.abs(readProbe() - before) > 0.5 then
			return os.clock() - started
		end
	end
	return nil
end

-- Roblox's own count of the memory it uses. The operating system's total jumps by itself when the device pages
-- memory out, so it is only the fallback when tracking is off.
local function readMemory(): number
	if not Stats.MemoryTrackingEnabled then
		return Stats:GetTotalMemoryUsageMb()
	end
	local total = 0
	for _, tag in Enum.DeveloperMemoryTag:GetEnumItems() do
		total += Stats:GetMemoryUsageMbForTag(tag :: Enum.DeveloperMemoryTag)
	end
	return total
end

local function runPhase(phase: any, index: number): Sample
	loadRemote:FireServer(phase.Bots, true)
	status.Text = `Test {index} of {#TestConfig.Phases}: {phase.Name}\nGetting ready...`
	task.wait(TestConfig.SettleSeconds)
	local current: Sample = {
		Frames = {}, Delays = {}, Timeouts = 0, Received = {}, Memory = {},
		TerrainMemory = 0, Cells = {}, ServerWork = {}, WorstFlush = 0,
	}
	sample = current
	-- The QuickTest attribute shortens the run, to check the test itself in Studio. Its verdicts mean nothing.
	local seconds = if workspace:GetAttribute("QuickTest") then 8 else phase.Seconds
	local started = os.clock()
	local probing = true
	task.spawn(function()
		while probing do
			local delay = probe()
			if delay then
				table.insert(current.Delays, delay)
			else
				current.Timeouts += 1
			end
			task.wait(TestConfig.ProbeEvery)
		end
	end)
	while os.clock() - started < seconds do
		task.wait(1)
		table.insert(current.Received, Stats.DataReceiveKbps)
		table.insert(current.Memory, readMemory())
		table.insert(current.Cells, (workspace:GetAttribute("CellsPerSecond") or 0) :: number)
		table.insert(current.ServerWork, (workspace:GetAttribute("ServerWorkMs") or 0) :: number)
		current.WorstFlush = math.max(current.WorstFlush, (workspace:GetAttribute("WorstFlushMs") or 0) :: number)
		local left = math.max(math.ceil(seconds - (os.clock() - started)), 0)
		status.Text = `Test {index} of {#TestConfig.Phases}: {phase.Name}\n{left} s left. Keep the field in view.`
	end
	probing = false
	sample = nil
	if Stats.MemoryTrackingEnabled then
		current.TerrainMemory = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.TerrainVoxels)
	end
	return current
end

local function getFps(current: Sample): (number, number)
	local worst = percentile(current.Frames, 0.95) -- 95% of frames were at least this fast
	return 1 / math.max(average(current.Frames), 0.0001), 1 / math.max(worst, 0.0001)
end

local function memoryGrowth(current: Sample): number
	local count = math.min(30, #current.Memory // 2)
	local first, last = {}, {}
	for index = 1, count do
		table.insert(first, current.Memory[index])
		table.insert(last, current.Memory[#current.Memory - count + index])
	end
	return percentile(last, 0.5) - percentile(first, 0.5)
end

local function report(samples: { Sample })
	local lines = { "TERRAIN TEST RESULTS (take a screenshot)", "" }
	for index, current in samples do
		local fps, slow = getFps(current)
		table.insert(lines, string.format(
			"%s: %.0f fps (slow frames %.0f), delay %.2f s (worst %.2f, lost %d), %.0f KB/s, %.0f MB",
			TestConfig.Phases[index].Name, fps, slow, percentile(current.Delays, 0.5), percentile(current.Delays, 1),
			current.Timeouts, average(current.Received), percentile(current.Memory, 0.5)
		))
	end
	local eight, long = samples[3], samples[4]
	table.insert(lines, string.format(
		"Server: %.0f cells/s, %.1f ms work per second, worst write %.1f ms. Terrain memory %.0f MB",
		average(eight.Cells), average(eight.ServerWork), math.max(eight.WorstFlush, long.WorstFlush), long.TerrainMemory
	))
	table.insert(lines, "")

	local function verdict(name: string, passed: boolean, detail: string)
		table.insert(lines, `{if passed then "PASS" else "FAIL"}  {name}: {detail}`)
	end
	local fps = math.min((getFps(eight)), (getFps(long)))
	verdict("Frame rate", fps >= TestConfig.PassFps, string.format("%.0f fps, needs %d", fps, TestConfig.PassFps))
	local delay = math.max(percentile(eight.Delays, 0.5), percentile(long.Delays, 0.5))
	local arrived = #eight.Delays > 0 and #long.Delays > 0
	verdict("Melt delay", arrived and delay <= TestConfig.PassDelay,
		if arrived then string.format("%.2f s, needs %.2f or less", delay, TestConfig.PassDelay) else "no change ever arrived")
	local growth = memoryGrowth(long)
	verdict("Memory", growth <= TestConfig.PassMemoryGrowth,
		string.format("%+.0f MB in 3 minutes, needs +%d or less%s", growth, TestConfig.PassMemoryGrowth,
			if Stats.MemoryTrackingEnabled then "" else " (rough: tracking is off)"))

	results.Text = table.concat(lines, "\n")
	results.Visible = true
	closeButton.Visible = true
	print(results.Text)
end

local function runTest()
	if testing then
		return
	end
	testing = true
	startButton.Visible = false
	local samples = {}
	for index, phase in TestConfig.Phases do
		table.insert(samples, runPhase(phase, index))
	end
	loadRemote:FireServer(0, true)
	report(samples)
	startButton.Visible = true
	testing = false
end
startButton.Activated:Connect(runTest)
workspace:GetAttributeChangedSignal("StartTest"):Connect(runTest) -- lets a Studio script start it too

-- Live readout while no test is running.
local frames = 0
RunService.RenderStepped:Connect(function()
	frames += 1
end)
while true do
	frames = 0
	local started = os.clock()
	task.wait(1)
	if not testing then
		local melted = (workspace:GetAttribute("Melted") or 0) :: number
		status.Text = string.format("%.0f fps, %.0f%% melted\nHold Melt to try it, or press Start test",
			frames / (os.clock() - started), melted * 100)
	end
end
