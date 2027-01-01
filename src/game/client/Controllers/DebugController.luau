--!strict
-- DebugController: a small Debug panel for testing in Studio (bottom-right "Debug" button). Never created in a live game.
-- Every button calls the server's DebugCommand RemoteFunction (see DebugService) and shows its reply.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)

local PaleShapeController = require(script.Parent.PaleShapeController)

local DebugController = {}

local SECTIONS = {
	{ "Go to a zone (unlocks it)", { { "Zone 1", "Zone", 1 }, { "Zone 2", "Zone", 2 }, { "Zone 3", "Zone", 3 }, { "Cavern", "Zone", 4 }, { "Glacier", "Zone", 5 } } },
	{ "Start an event here", {
		{ "Golden Glacier", "Event", "GoldenGlacier" },
		{ "Supply drop", "Event", "SupplyDrop" },
		{ "Penguin thief", "Event", "PenguinThief" },
		{ "Blizzard", "Event", "Blizzard" },
		{ "Aurora Night", "Event", "AuroraNight" },
		{ "Fall through ice (Z3)", "Event", "FallThroughIce" },
		{ "Yeti abduction", "Event", "YetiAbduction" },
		{ "Creature thaw", "Event", "CreatureThaw" },
		{ "Cancel event", "Cancel", nil },
	} },
	{ "Story", {
		{ "Story: the test scene", "Story", "Test" },
		{ "Story: where are we?", "Story", "Info" },
		{ "Story: test the next scene", "Story", "Next" },
		{ "Story: skip the scene", "Story", "Skip" },
		{ "Pale shape in the ice (look at it)", "ClientPale", nil },
	} },
	{ "Helpers", {
		{ "Toggle Low Performance (this client)", "ClientLowPerf", nil },
		{ "Melt power x10", "Power", nil },
		{ "All tools + Thermite (again: undo)", "AllTools", nil },
		{ "Weapons: no cooldown (again: off)", "NoCooldown", nil },
		{ "Lent tools: level 1", "ToolLevel", 1 },
		{ "Lent tools: level 4", "ToolLevel", 4 },
		{ "Lent tools: level 7", "ToolLevel", 7 },
		{ "Lent tools: level 10", "ToolLevel", 10 },
		{ "Storm Ring upgrades: max / none", "RingUpgrades", nil },
		{ "Sunfall: a second star joins yours (again: off)", "StarPartner", nil },
		{ "Find the Storm Ring (lent)", "LoseRing", nil },
		{ "Arctic fox: next look (lent)", "PetLook", "ArcticFox" },
		{ "Dire wolf: next look (lent)", "PetLook", "DireWolfPup" },
		{ "Snow leopard: next look (lent)", "PetLook", "BabySabertooth" },
		{ "Baby mammoth: next look (lent)", "PetLook", "BabyMammoth" },
		{ "Snow owl: next look (lent)", "PetLook", "SnowOwl" },
		{ "Gecko: next look (lent)", "PetLook", "SealPup" },
		{ "Penguin: next look (lent)", "PetLook", "Penguin" },
		{ "Fill backpack", "FillBackpack", nil },
		{ "Almost melt this zone", "AlmostMelt", nil },
		{ "Cut the ice's base away", "CutBase", nil },
		{ "Replay the shore (locks forest)", "ReplayShore", nil },
		{ "Refreeze this zone", "Refreeze", nil },
		{ "Grant all passes (test)", "GrantPasses", nil },
		{ "Remove test passes", "ClearPasses", nil },
		{ "Quest progress +", "QuestProgress", nil },
		{ "Next day (daily gift)", "DailyShift", 1 },
		{ "Skip +5 min playtime", "PlaytimeSkip", 5 },
		{ "RESET SAVE", "Reset", nil },
	} },
}

-- A "Watch" button for every scene that is built (Ready in StoryConfig), in the order of the story. New ones appear by themselves.
local function listScenes(): { { any } }
	local entries = {}
	for _, id in StoryConfig.Order do
		local scene = StoryConfig.Scenes[id]
		if scene and scene.Ready and scene.Place == nil then
			if scene.Trigger.Kind == "Freed" then
				-- It needs the giant to break free: one for each (this freezes the shore again).
				for giant in StoryConfig.Giants do
					table.insert(entries, { `Watch {id}: {scene.Title} ({giant})`, "Story", `{id}:{giant}` })
				end
				continue
			end
			table.insert(entries, { `Watch {id}: {scene.Title}`, "Story", id })
		end
	end
	return entries
end

function DebugController.Start()
	if not RunService:IsStudio() then
		return
	end
	table.insert(SECTIONS, 3, { "Watch a cutscene", listScenes() })
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DebugCommand") :: RemoteFunction
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "DebugPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = playerGui

	local toggle = Instance.new("TextButton")
	toggle.AnchorPoint = Vector2.new(1, 1)
	toggle.Position = UDim2.new(1, -8, 1, -76) -- above the weapon bar
	toggle.Size = UDim2.fromOffset(80, 32)
	toggle.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
	toggle.TextColor3 = Color3.new(1, 1, 1)
	toggle.Font = Enum.Font.GothamBold
	toggle.TextSize = 15
	toggle.Text = "Debug"
	toggle.Parent = gui
	Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 8)

	local panel = Instance.new("ScrollingFrame")
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -8, 1, -114)
	panel.Size = UDim2.fromOffset(250, 380)
	panel.BackgroundColor3 = Color3.fromRGB(25, 30, 45)
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 6
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.CanvasSize = UDim2.new()
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.Parent = panel
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	padding.Parent = panel

	local status = Instance.new("TextLabel")
	status.LayoutOrder = 0
	status.Size = UDim2.new(1, 0, 0, 34)
	status.BackgroundTransparency = 1
	status.TextWrapped = true
	status.Font = Enum.Font.Gotham
	status.TextSize = 13
	status.TextColor3 = Color3.fromRGB(190, 255, 200)
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = "Pick a button."
	status.Parent = panel

	local order = 1
	for _, section in SECTIONS do
		local title = Instance.new("TextLabel")
		title.LayoutOrder = order
		order += 1
		title.Size = UDim2.new(1, 0, 0, 20)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 13
		title.TextColor3 = Color3.fromRGB(255, 220, 120)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = section[1] :: string
		title.Parent = panel
		for _, entry in section[2] :: { any } do
			local button = Instance.new("TextButton")
			button.LayoutOrder = order
			order += 1
			button.Size = UDim2.new(1, 0, 0, 28)
			button.BackgroundColor3 = if entry[2] == "Reset" then Color3.fromRGB(170, 60, 60) else Color3.fromRGB(60, 80, 120)
			button.TextColor3 = Color3.new(1, 1, 1)
			button.Font = Enum.Font.GothamMedium
			button.TextSize = 14
			button.Text = entry[1] :: string
			button.Parent = panel
			Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
			button.Activated:Connect(function()
				if entry[2] == "ClientLowPerf" then
					-- Client only: shows whether a stutter comes from the visual effects (bloom, sun rays, depth of field, clouds).
					local player = Players.LocalPlayer
					local on = player:GetAttribute("LowPerformance") ~= true
					player:SetAttribute("LowPerformance", on)
					status.Text = if on then "Low Performance ON (effects reduced)" else "Low Performance OFF (full effects)"
					return
				end
				if entry[2] == "ClientPale" then
					PaleShapeController.Show()
					status.Text = "Look at the giants' ice"
					return
				end
				status.Text = "..."
				local ok, reply = pcall(function()
					return remote:InvokeServer(entry[2], entry[3])
				end)
				status.Text = if ok then tostring(reply) else "Error talking to the server"
			end)
		end
	end

	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
end

return DebugController
