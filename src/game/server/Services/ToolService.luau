--!strict
-- ToolService: which tool each player owns and holds, buying tools, and the tool model in their hand.
--
-- Remotes:
--   EquipTool(toolId)            RemoteEvent. Equips an owned tool.
--   BuyTool(toolId) -> ok, why   RemoteFunction. Buys a tool with Meltwater and equips it.
--   LevelUpTool(toolId) -> ok, why  RemoteFunction. Buys the next level of an owned tool.
-- Player attributes (replicated, read by the client tool and the shop):
--   EquippedTool: string
--   ToolLevel_<Id>: number       level of each tool (0 = not owned)
-- The Storm Ring is a tool that is worn (ToolConfig.Worn): it has levels like the others, but is never equipped or bought.
--
-- The model in the hand is built by Shared.Util.ToolModels, in the form that goes with the tool's level.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local StormRingConfig = require(ReplicatedStorage.Shared.Config.StormRingConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local ToolModels = require(ReplicatedStorage.Shared.Util.ToolModels)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local ToolService = {}

local MODEL_NAME = "EquippedTool"
local RING_NAME = "StormRing"
local RING_HAND = 0.515 -- studs: the width of the hand its model fits
local LEVEL_UP_COOLDOWN = 0.15 -- seconds between level-ups per player, against remote spam
local lastSwitchAt: { [Player]: number } = {}
local lastLevelUpAt: { [Player]: number } = {}

local function getHighestZone(data: PlayerData): number
	return math.max(data.HighestZone or 1, 1)
end

-- Every part of a model moves with `body`.
local function weldTo(model: Model, body: BasePart)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = body
			weld.Part1 = part
			weld.Parent = part
		end
	end
end

-- Puts the equipped tool's model in the character's right hand, replacing any old one.
local function attachModel(player: Player, toolId: string, level: number)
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

	local model = ToolModels.Build(toolId, ToolConfig.GetForm(level))
	model.Name = MODEL_NAME
	model:SetAttribute("ToolId", toolId)
	-- In the fist, pointing along the arm: the arm is stretched out while melting (ToolPoseController on the clients).
	model:PivotTo(hand.CFrame * CFrame.new(0, -0.12, 0) * CFrame.Angles(-math.pi / 2, 0, 0))
	local primary = model.PrimaryPart :: BasePart
	weldTo(model, hand)
	primary.Name = "Handle"
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local back = ToolModels.BuildBack(toolId, ToolConfig.GetForm(level))
	if back and torso and torso:IsA("BasePart") then
		back.Name = "Back"
		back:PivotTo(torso.CFrame * CFrame.new(0, 0, torso.Size.Z / 2))
		weldTo(back, torso)
		back.Parent = model
	end
	model.Parent = character
end

-- The ring round the wrist, for the others to see. Your own one in first person: StormRingController.
local function attachRing(player: Player, data: PlayerData)
	local character = player.Character
	local old = character and character:FindFirstChild(RING_NAME)
	if old then
		old:Destroy()
	end
	local level = data.Tools.Levels[StormRingConfig.Id]
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if not character or not level or not hand or not hand:IsA("BasePart") then
		return
	end
	local ring = ToolModels.BuildRing(ToolConfig.GetForm(level))
	if not ring then
		return
	end
	ring.Name = RING_NAME
	ring:ScaleTo(hand.Size.X / RING_HAND)
	local wrist = hand:FindFirstChild("RightWristRigAttachment")
	ring:PivotTo(hand.CFrame * (if wrist and wrist:IsA("Attachment") then wrist.CFrame else CFrame.new(0, -hand.Size.Y * 0.3, 0)) * CFrame.Angles(StormRingConfig.Tilt, 0, 0))
	weldTo(ring, hand)
	ring.Parent = character
end

-- ToolLevel_<Id> = level (0 = not owned) for every tool, for the shop.
local function publishLevels(player: Player, data: PlayerData)
	for toolId in ToolConfig.Tools do
		player:SetAttribute("ToolLevel_" .. toolId, data.Tools.Levels[toolId] or 0)
	end
end

local function publish(player: Player, data: PlayerData)
	player:SetAttribute("EquippedTool", data.Tools.Equipped)
	publishLevels(player, data)
	attachModel(player, data.Tools.Equipped, data.Tools.Levels[data.Tools.Equipped] or 1)
	attachRing(player, data)
end

local function equip(player: Player, data: PlayerData, toolId: string): boolean
	if not ToolConfig.Tools[toolId] or ToolConfig.Tools[toolId].Worn or not data.Tools.Levels[toolId] then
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
	if tool.Worn then
		return false, `The {tool.DisplayName} is hidden in the {ZoneConfig.Get(StormRingConfig.Zone).Name}`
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
	if ToolConfig.GetForm(level + 1) ~= ToolConfig.GetForm(level) then
		-- It looks stronger now.
		if data.Tools.Equipped == toolId then
			attachModel(player, toolId, level + 1)
		elseif toolId == StormRingConfig.Id then
			attachRing(player, data)
		end
	end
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

-- Gives the player something they found. `hold`: it is in their hand from now on, also if they had one.
function ToolService.Grant(player: Player, toolId: string, hold: boolean?)
	local data = DataService.GetData(player)
	if not data or (data.Tools.Levels[toolId] and not hold) then
		return
	end
	data.Tools.Levels[toolId] = data.Tools.Levels[toolId] or 1
	if hold then
		data.Tools.Equipped = toolId
	end
	publish(player, data)
	task.spawn(DataService.SaveNow, player)
end

-- Shows a change made to the player's tools (DebugService).
function ToolService.Publish(player: Player)
	local data = DataService.GetData(player)
	if data then
		publish(player, data)
	end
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
		local equipped = ToolConfig.Tools[data.Tools.Equipped]
		if not equipped or equipped.Worn or not data.Tools.Levels[data.Tools.Equipped] then
			data.Tools.Equipped = ToolConfig.StartingTool
			data.Tools.Levels[ToolConfig.StartingTool] = data.Tools.Levels[ToolConfig.StartingTool] or 1
		end
		publish(player, data)
		player.CharacterAdded:Connect(function()
			local current = DataService.GetData(player)
			if current then
				-- Wait a frame so the character's parts are in place.
				task.defer(attachModel, player, current.Tools.Equipped, current.Tools.Levels[current.Tools.Equipped] or 1)
				task.defer(attachRing, player, current)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSwitchAt[player] = nil
		lastLevelUpAt[player] = nil
	end)
end

return ToolService
