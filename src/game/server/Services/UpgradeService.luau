--!strict
-- UpgradeService: buying the player upgrades with Meltwater.
--
-- Remotes:
--   BuyUpgrade(upgradeId) -> ok, why   RemoteFunction. Buys the next level of an upgrade.
-- Player attributes (replicated, read by the shop and HUD):
--   Upgrade_<Id>: number   current level (0 = not bought)
--                          (its value: UpgradeConfig.GetValue; not replicated, a player's attributes are limited to 1 KB)
-- Other services read data.Upgrades through UpgradeConfig.GetValue when they need a value
-- (IceService: Melt Power, ShardService: Mining Yield and Pickup Range, InventoryService: Backpack Size),
-- so a purchase only has to change the level. Move Speed and Deposit Slots are applied by their own
-- systems from the published values.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local InventoryService = require(script.Parent.InventoryService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local UpgradeService = {}

local BUY_COOLDOWN = 0.15 -- seconds between purchases per player, against remote spam
local lastBuyAt: { [Player]: number } = {}

local function publish(player: Player, data: PlayerData)
	for id in UpgradeConfig.Upgrades do
		local level = data.Upgrades[id] or 0
		player:SetAttribute("Upgrade_" .. id, level)
	end
end

local function onBuyUpgrade(player: Player, upgradeId: unknown): (boolean, string?)
	if type(upgradeId) ~= "string" or not UpgradeConfig.Upgrades[upgradeId] then
		return false, "Unknown upgrade"
	end
	local now = os.clock()
	local last = lastBuyAt[player]
	if last and now - last < BUY_COOLDOWN then
		return false, "Too fast"
	end
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return false, "Still loading"
	end

	local needs = UpgradeConfig.Get(upgradeId).Needs
	if needs and (data.Tools.Levels[needs] or 0) < 1 then
		return false, `You need the {ToolConfig.Get(needs).DisplayName} first`
	end
	local level = data.Upgrades[upgradeId] or 0
	local cost = UpgradeConfig.GetCost(upgradeId, level)
	if not cost then
		return false, "Max level"
	end
	if not CurrencyService.Spend(player, cost) then
		return false, "Not enough Meltwater"
	end

	lastBuyAt[player] = now
	data.Upgrades[upgradeId] = level + 1
	publish(player, data)
	InventoryService.Refresh(player) -- Backpack Size changes the capacity attribute
	task.spawn(DataService.SaveNow, player) -- purchases are saved straight away
	return true, nil
end

-- Public API ----------------------------------------------------------------

function UpgradeService.GetLevel(player: Player, upgradeId: string): number
	local data = DataService.GetData(player)
	return if data then data.Upgrades[upgradeId] or 0 else 0
end

function UpgradeService.GetValue(player: Player, upgradeId: string): number
	return UpgradeConfig.GetValue(upgradeId, UpgradeService.GetLevel(player, upgradeId))
end

-- After levels were changed elsewhere (DebugService).
function UpgradeService.Publish(player: Player)
	local data = DataService.GetData(player)
	if data then
		publish(player, data)
	end
end

function UpgradeService.Start()
	Remotes.Function("BuyUpgrade").OnServerInvoke = onBuyUpgrade

	DataService.OnPlayerReady(function(player, data)
		-- A save from an older version may lack a level, or hold one above the current max.
		for id, upgrade in UpgradeConfig.Upgrades do
			data.Upgrades[id] = math.clamp(math.floor(data.Upgrades[id] or 0), 0, upgrade.MaxLevel)
		end
		publish(player, data)
	end)

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastBuyAt[player] = nil
	end)
end

return UpgradeService
