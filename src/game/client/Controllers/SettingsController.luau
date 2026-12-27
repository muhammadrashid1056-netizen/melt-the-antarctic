--!strict
-- SettingsController: the "Settings" button (bottom left, after Codes) and its panel: music volume, sound effects volume
-- (the sound system is built in task 12; it reads the same values) and the Low Performance mode (Auto, On or Off).
-- Each change is sent to the server (SetSetting), which saves it and replicates it back on Player.SettingsData.
-- Placeholder looks (art pass, task 14).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.Shared.Config.SettingsConfig)

local HudLayout = require(script.Parent.HudLayout)

local SettingsController = {}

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

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = make("TextButton", { Text = text, BackgroundColor3 = color, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 16 }, parent)
	round(b, 8)
	return b
end

function SettingsController.Start()
	local gui = make("ScreenGui", { Name = "Settings", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))
	local setRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSetting") :: RemoteFunction
	local data = player:WaitForChild("SettingsData")

	local open = button(gui, "Settings", Color3.fromRGB(90, 100, 120))
	open.Name = "Open"
	HudLayout.AddToGroup("More", open, 2)

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.92, 0, 0, 350),
		BackgroundColor3 = Color3.fromRGB(20, 35, 55),
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(400, 350) }, panel)
	round(panel, 12)
	make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, panel)
	make("TextLabel", { Text = "Settings", Size = UDim2.new(1, -60, 0, 28), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left }, panel)
	local close = button(panel, "X", Color3.fromRGB(200, 70, 60))
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(44, 36)

	local function send(key: string, value: number | string)
		task.spawn(function()
			setRemote:InvokeServer(key, value)
		end)
	end

	-- A volume row: [-] 70% [+].
	local function volumeRow(key: string, title: string, y: number)
		make("TextLabel", { Text = title, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, -170, 0, 44), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }, panel)
		local minus = button(panel, "-", Color3.fromRGB(80, 90, 105))
		minus.AnchorPoint = Vector2.new(1, 0)
		minus.Position = UDim2.new(1, -114, 0, y)
		minus.Size = UDim2.fromOffset(44, 44)
		local value = make("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -58, 0, y), Size = UDim2.fromOffset(56, 44), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(255, 220, 120), Font = Enum.Font.GothamBold, TextSize = 16 }, panel)
		local plus = button(panel, "+", Color3.fromRGB(80, 90, 105))
		plus.AnchorPoint = Vector2.new(1, 0)
		plus.Position = UDim2.new(1, 0, 0, y)
		plus.Size = UDim2.fromOffset(44, 44)
		local function current(): number
			local v = data:GetAttribute(key)
			return if type(v) == "number" then v else (SettingsConfig.Defaults[key] :: number)
		end
		minus.Activated:Connect(function()
			send(key, current() - SettingsConfig.VolumeStep)
		end)
		plus.Activated:Connect(function()
			send(key, current() + SettingsConfig.VolumeStep)
		end)
		local function show()
			value.Text = string.format("%d%%", math.floor(current() * 100 + 0.5))
		end
		data:GetAttributeChangedSignal(key):Connect(show)
		show()
	end
	volumeRow("Music", "Music", 50)
	volumeRow("Sfx", "Sound effects", 104)

	local perf = button(panel, "", Color3.fromRGB(60, 120, 190))
	perf.Position = UDim2.fromOffset(0, 164)
	perf.Size = UDim2.new(1, 0, 0, 44)
	local function showPerf()
		local v = data:GetAttribute("Performance")
		perf.Text = `Low Performance mode: {if type(v) == "string" then v else "Auto"}`
	end
	perf.Activated:Connect(function()
		local v = data:GetAttribute("Performance")
		local index = table.find(SettingsConfig.PerformanceChoices, if type(v) == "string" then v else "Auto") or 1
		send("Performance", SettingsConfig.PerformanceChoices[index % #SettingsConfig.PerformanceChoices + 1])
	end)
	data:GetAttributeChangedSignal("Performance"):Connect(showPerf)
	showPerf()
	make("TextLabel", { Text = "Auto turns it on by itself if the game runs slowly.", Position = UDim2.fromOffset(0, 212), Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(190, 215, 235), Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, panel)

	local view = button(panel, "", Color3.fromRGB(60, 120, 190))
	view.Position = UDim2.fromOffset(0, 236)
	view.Size = UDim2.new(1, 0, 0, 40)
	local function showView()
		view.Text = if data:GetAttribute("Camera") == "Third" then "View: third person" else "View: first person"
	end
	view.Activated:Connect(function()
		send("Camera", if data:GetAttribute("Camera") == "Third" then "First" else "Third")
	end)
	data:GetAttributeChangedSignal("Camera"):Connect(showView)
	showView()

	local shake = button(panel, "", Color3.fromRGB(60, 120, 190))
	shake.Position = UDim2.fromOffset(0, 284)
	shake.Size = UDim2.new(1, 0, 0, 40)
	local function showShake()
		shake.Text = `Phone and controller vibration: {if data:GetAttribute("Vibration") == "Off" then "Off" else "On"}`
	end
	shake.Activated:Connect(function()
		send("Vibration", if data:GetAttribute("Vibration") == "Off" then "On" else "Off")
	end)
	data:GetAttributeChangedSignal("Vibration"):Connect(showShake)
	showShake()

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

return SettingsController
