--!strict
-- The 6 player upgrades, bought with Meltwater. Levels start at 0 (nothing bought).
-- Value at a level = Base + PerLevel * level. Cost of the next level = BaseCost * CostGrowth^level.
-- Start values: aim for a first purchase within about 2 minutes of play.

export type Upgrade = {
	Id: string,
	DisplayName: string,
	Description: string,
	Base: number,
	PerLevel: number,
	MaxLevel: number,
	BaseCost: number,
	Order: number,
}

local UpgradeConfig = {}

UpgradeConfig.CostGrowth = 1.2

UpgradeConfig.Upgrades = {
	MiningYield = {
		Id = "MiningYield",
		DisplayName = "Mining Yield",
		Description = "More shards from everything you melt",
		Base = 1, -- multiplier
		PerLevel = 0.1,
		MaxLevel = 25,
		BaseCost = 40,
		Order = 1,
	},
	MeltPower = {
		Id = "MeltPower",
		DisplayName = "Melt Power",
		Description = "Melts snow and ice faster",
		Base = 1, -- multiplier
		PerLevel = 0.1,
		MaxLevel = 25,
		BaseCost = 40,
		Order = 2,
	},
	BackpackSize = {
		Id = "BackpackSize",
		DisplayName = "Backpack Size",
		Description = "Shards carried before you must sell",
		Base = 50, -- shards
		PerLevel = 10,
		MaxLevel = 25,
		BaseCost = 30,
		Order = 3,
	},
	PickupRange = {
		Id = "PickupRange",
		DisplayName = "Pickup Range",
		Description = "Magnet radius for collecting shards",
		Base = 10, -- studs
		PerLevel = 1,
		MaxLevel = 25,
		BaseCost = 30,
		Order = 4,
	},
	MoveSpeed = {
		Id = "MoveSpeed",
		DisplayName = "Move Speed",
		Description = "Walking and running speed",
		Base = 16, -- studs per second
		PerLevel = 0.4,
		MaxLevel = 25,
		BaseCost = 35,
		Order = 5,
	},
	DepositSlots = {
		Id = "DepositSlots",
		DisplayName = "Deposit Slots",
		Description = "How many deposit points you can place",
		Base = 1, -- slots
		PerLevel = 1,
		MaxLevel = 3, -- 1 slot up to 4
		BaseCost = 500,
		Order = 6,
	},
} :: { [string]: Upgrade }

function UpgradeConfig.Get(upgradeId: string): Upgrade
	local upgrade = UpgradeConfig.Upgrades[upgradeId]
	assert(upgrade, `UpgradeConfig: no upgrade {upgradeId}`)
	return upgrade
end

function UpgradeConfig.GetValue(upgradeId: string, level: number): number
	local upgrade = UpgradeConfig.Get(upgradeId)
	return upgrade.Base + upgrade.PerLevel * math.clamp(level, 0, upgrade.MaxLevel)
end

-- Cost to go from `level` to `level + 1`, or nil at max level.
function UpgradeConfig.GetCost(upgradeId: string, level: number): number?
	local upgrade = UpgradeConfig.Get(upgradeId)
	if level >= upgrade.MaxLevel then
		return nil
	end
	return math.floor(upgrade.BaseCost * UpgradeConfig.CostGrowth ^ level)
end

return UpgradeConfig
