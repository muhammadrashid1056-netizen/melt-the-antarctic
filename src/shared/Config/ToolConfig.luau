--!strict
-- Melting tools. Each tier changes how you melt; each tool also has 10 levels bought with Meltwater.
-- Start values: a fresh Lighter breaks a Zone 1 block (10 HP) in about 2.5 seconds.

export type Tool = {
	Id: string,
	DisplayName: string,
	Tier: number,
	Damage: number, -- HP removed per hit at level 1, before Melt Power
	HitsPerSecond: number, -- the server rejects hits faster than this
	Range: number, -- studs from the character to the block
	Price: number, -- Meltwater to buy; 0 = owned from the start
	UnlockZone: number, -- zone that must be reached to buy it
	Order: number, -- display order in the shop
	FlameColor: Color3, -- client melt effect
	BeamWidth: number, -- studs, client melt effect
}

local ToolConfig = {}

ToolConfig.MaxLevel = 10
ToolConfig.DamagePerLevel = 0.15 -- +15% damage per level above 1
ToolConfig.LevelCostGrowth = 1.2
ToolConfig.StartingTool = "Lighter"

-- Server checks on each melt hit and tool switch. Leeway covers network lag and the character moving.
ToolConfig.RangeLeeway = 4 -- extra studs allowed beyond the tool's Range
ToolConfig.FireRateLeeway = 0.75 -- a hit may come this fraction of the normal interval after the last one
ToolConfig.SwitchCooldown = 0.3 -- seconds between tool switches (server-checked)

ToolConfig.Tools = {
	Lighter = {
		Id = "Lighter",
		DisplayName = "Lighter",
		Tier = 1,
		Damage = 1,
		HitsPerSecond = 4,
		Range = 12,
		Price = 0,
		UnlockZone = 1,
		Order = 1,
		FlameColor = Color3.fromRGB(255, 170, 60),
		BeamWidth = 0.3,
	},
	Blowtorch = {
		Id = "Blowtorch",
		DisplayName = "Blowtorch",
		Tier = 2,
		Damage = 3,
		HitsPerSecond = 6,
		Range = 20,
		Price = 750,
		UnlockZone = 1,
		Order = 2,
		FlameColor = Color3.fromRGB(90, 170, 255),
		BeamWidth = 0.6,
	},
} :: { [string]: Tool }

-- Level cost: the tool's price (or 50 for the free Lighter) * growth^(level - 1).
local MIN_LEVEL_BASE_COST = 50

function ToolConfig.Get(toolId: string): Tool
	local tool = ToolConfig.Tools[toolId]
	assert(tool, `ToolConfig: no tool {toolId}`)
	return tool
end

function ToolConfig.GetDamage(toolId: string, level: number): number
	local tool = ToolConfig.Get(toolId)
	local clamped = math.clamp(level, 1, ToolConfig.MaxLevel)
	return tool.Damage * (1 + ToolConfig.DamagePerLevel * (clamped - 1))
end

-- Cost to go from `level` to `level + 1`, or nil at max level.
function ToolConfig.GetLevelCost(toolId: string, level: number): number?
	if level >= ToolConfig.MaxLevel then
		return nil
	end
	local tool = ToolConfig.Get(toolId)
	local base = math.max(tool.Price, MIN_LEVEL_BASE_COST)
	return math.floor(base * ToolConfig.LevelCostGrowth ^ (level - 1))
end

return ToolConfig
