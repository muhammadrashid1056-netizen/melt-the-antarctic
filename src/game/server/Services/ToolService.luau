--!strict
-- ToolService: which tool each player owns and holds, buying tools, and the tool model in their hand.
--
-- Remotes:
--   EquipTool(toolId)            RemoteEvent. Equips an owned tool.
--   BuyTool(toolId) -> ok, why   RemoteFunction. Buys a tool with Meltwater and equips it.
--   LevelUpTool(toolId) -> ok, why  RemoteFunction. Buys the next level of an owned tool.
-- Player attributes (replicated, read by the client tool and the shop):
--   EquippedTool: string         OwnedTools: string, comma-separated
--   ToolLevel_<Id>: number       level of each tool (0 = not owned)
--
-- The model in the hand is ServerStorage.ToolModels[toolId] if it exists (a Model with a PrimaryPart
-- and an Attachment named "Tip" where the flame comes out), else a simple placeholder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local ToolService = {}

local MODEL_NAME = "EquippedTool"
local LEVEL_UP_COOLDOWN = 0.15 -- seconds between level-ups per player, against remote spam
local lastSwitchAt: { [Player]: number } = {}
local lastLevelUpAt: { [Player]: number } = {}

local function getHighestZone(data: PlayerData): number
	return math.max(data.HighestZone or 1, 1)
end

local function ownedToolIds(data: PlayerData): { string }
	local ids = {}
	for toolId in data.Tools.Levels do
		if ToolConfig.Tools[toolId] then
			table.insert(ids, toolId)
		end
	end
	table.sort(ids, function(a, b)
		return ToolConfig.Tools[a].Order < ToolConfig.Tools[b].Order
	end)
	return ids
end

local function buildPlaceholder(toolId: string): Model
	local tool = ToolConfig.Get(toolId)
	local model = Instance.new("Model")

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	if toolId == "Blowtorch" then
		handle.Shape = Enum.PartType.Cylinder
		handle.Size = Vector3.new(1.8, 0.5, 0.5) -- cylinder length runs along X
		handle.Color = Color3.fromRGB(70, 75, 85)
		handle.Material = Enum.Material.Metal
	elseif toolId == "SolarLens" then
		handle.Size = Vector3.new(0.9, 0.9, 0.25) -- a thin disc held up, facing forward
		handle.Color = Color3.fromRGB(255, 220, 90)
		handle.Material = Enum.Material.Glass
	elseif toolId == "PlasmaDrill" then
		handle.Size = Vector3.new(0.4, 0.4, 1.6)
		handle.Color = Color3.fromRGB(150, 80, 220)
		handle.Material = Enum.Material.Neon
	elseif toolId == "LavaCannon" then
		handle.Size = Vector3.new(0.8, 0.8, 2.2)
		handle.Color = Color3.fromRGB(60, 40, 35)
		handle.Material = Enum.Material.Slate
	elseif toolId == "Flamethrower" then
		handle.Size = Vector3.new(0.5, 0.5, 1.8)
		handle.Color = Color3.fromRGB(190, 60, 30)
		handle.Material = Enum.Material.Metal
	else
		handle.Size = Vector3.new(0.35, 0.3, 0.7)
		handle.Color = Color3.fromRGB(200, 40, 40)
		handle.Material = Enum.Material.SmoothPlastic
	end
	handle.Parent = model
	model.PrimaryPart = handle

	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Parent = handle
	if toolId == "Blowtorch" then
		-- The cylinder's length is along X: point that axis forward and put the tip at the front end.
		handle.PivotOffset = CFrame.Angles(0, math.rad(90), 0)
		tip.Position = Vector3.new(-handle.Size.X / 2, 0, 0)
	else
		tip.Position = Vector3.new(0, 0, -handle.Size.Z / 2)
	end

	model:SetAttribute("Placeholder", true)
	model:SetAttribute("FlameColor", tool.FlameColor)
	return model
end

local function getToolModel(toolId: string): Model
	local folder = ServerStorage:FindFirstChild("ToolModels")
	local custom = folder and folder:FindFirstChild(toolId)
	if custom and custom:IsA("Model") and custom.PrimaryPart then
		return custom:Clone()
	end
	return buildPlaceholder(toolId)
end

-- Puts the equipped tool's model in the character's right hand, replacing any old one.
local function attachModel(player: Player, toolId: string)
	local character = player.Character
	if not character then
		return
	end
	local old = character:FindFirstChild(MODEL_NAME)
	if old then
		old:Destroy()
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then
		return
	end

	local model = getToolModel(toolId)
	model.Name = MODEL_NAME
	model:SetAttribute("ToolId", toolId)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	-- Held in front of the hand, pointing where the character faces.
	model:PivotTo(hand.CFrame * CFrame.new(0, -0.25, -0.35))
	local primary = model.PrimaryPart :: BasePart
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
	primary.Name = "Handle"
	model.Parent = character
end

-- ToolLevel_<Id> = level (0 = not owned) for every tool, for the shop.
local function publishLevels(player: Player, data: PlayerData)
	for toolId in ToolConfig.Tools do
		player:SetAttribute("ToolLevel_" .. toolId, data.Tools.Levels[toolId] or 0)
	end
end

local function publish(player: Player, data: PlayerData)
	player:SetAttribute("EquippedTool", data.Tools.Equipped)
	player:SetAttribute("OwnedTools", table.concat(ownedToolIds(data), ","))
	publishLevels(player, data)
	attachModel(player, data.Tools.Equipped)
end

local function equip(player: Player, data: PlayerData, toolId: string): boolean
	if not ToolConfig.Tools[toolId] or not data.Tools.Levels[toolId] then
		return false
	end
	data.Tools.Equipped = toolId
	publish(player, data)
	return true
end

local function onEquipTool(player: Player, toolId: unknown)
	if type(toolId) ~= "string" then
		return
	end
	local now = os.clock()
	local last = lastSwitchAt[player]
	if last and now - last < ToolConfig.SwitchCooldown then
		return
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data or data.Tools.Equipped == toolId then
		return
	end
	if equip(player, data, toolId) then
		lastSwitchAt[player] = now
	end
end

local function onBuyTool(player: Player, toolId: unknown): (boolean, string?)
	if type(toolId) ~= "string" then
		return false, "Unknown tool"
	end
	local tool = ToolConfig.Tools[toolId]
	if not tool then
		return false, "Unknown tool"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return false, "Still loading"
	end
	if data.Tools.Levels[toolId] then
		return false, "Already owned"
	end
	if getHighestZone(data) < tool.UnlockZone then
		return false, `Reach Zone {tool.UnlockZone} first`
	end
	if not CurrencyService.Spend(player, tool.Price) then
		return false, "Not enough Meltwater"
	end

	data.Tools.Levels[toolId] = 1
	equip(player, data, toolId)
	task.spawn(DataService.SaveNow, player) -- purchases are saved straight away
	return true, nil
end

local function onLevelUpTool(player: Player, toolId: unknown): (boolean, string?)
	if type(toolId) ~= "string" or not ToolConfig.Tools[toolId] then
		return false, "Unknown tool"
	end
	local now = os.clock()
	local last = lastLevelUpAt[player]
	if last and now - last < LEVEL_UP_COOLDOWN then
		return false, "Too fast"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return false, "Still loading"
	end
	local level = data.Tools.Levels[toolId]
	if not level then
		return false, "You don't own this tool"
	end
	local cost = ToolConfig.GetLevelCost(toolId, level)
	if not cost then
		return false, "Max level"
	end
	if not CurrencyService.Spend(player, cost) then
		return false, "Not enough Meltwater"
	end

	lastLevelUpAt[player] = now
	data.Tools.Levels[toolId] = level + 1
	publishLevels(player, data)
	task.spawn(DataService.SaveNow, player) -- purchases are saved straight away
	return true, nil
end

-- Public API ----------------------------------------------------------------

-- Back to the starting tool at level 1 (used by Refreeze).
function ToolService.Reset(player: Player)
	local data = DataService.GetData(player)
	if not data then
		return
	end
	data.Tools.Levels = { [ToolConfig.StartingTool] = 1 }
	data.Tools.Equipped = ToolConfig.StartingTool
	publish(player, data)
end

-- The tool the player is holding, or nil before their data loads.
function ToolService.GetEquipped(player: Player): string?
	local data = DataService.GetData(player)
	return if data then data.Tools.Equipped else nil
end

function ToolService.Start()
	Remotes.Event("EquipTool").OnServerEvent:Connect(onEquipTool)
	Remotes.Function("BuyTool").OnServerInvoke = onBuyTool
	Remotes.Function("LevelUpTool").OnServerInvoke = onLevelUpTool

	DataService.OnPlayerReady(function(player, data)
		-- A save from an older version could point at a tool that no longer exists.
		if not ToolConfig.Tools[data.Tools.Equipped] or not data.Tools.Levels[data.Tools.Equipped] then
			data.Tools.Equipped = ToolConfig.StartingTool
			data.Tools.Levels[ToolConfig.StartingTool] = data.Tools.Levels[ToolConfig.StartingTool] or 1
		end
		publish(player, data)
		player.CharacterAdded:Connect(function()
			local current = DataService.GetData(player)
			if current then
				-- Wait a frame so the character's parts are in place.
				task.defer(attachModel, player, current.Tools.Equipped)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSwitchAt[player] = nil
		lastLevelUpAt[player] = nil
	end)
end

return ToolService
