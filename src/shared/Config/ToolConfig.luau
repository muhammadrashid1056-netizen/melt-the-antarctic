--!strict
-- Melting tools. Each tier changes how you melt; each tool also has 10 levels bought with Meltwater.
-- The first four hit often, the last two fire single big shots.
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
	SplashRadius: number?, -- studs: other blocks whose centre is this close to the hit block also take damage
	SplashFactor: number?, -- their damage as a fraction of the hit's (0 to 1)
	PierceLength: number?, -- studs: blocks in a straight line behind the hit block (from the character) also take damage
	PierceFactor: number?, -- their damage as a fraction of the hit's (0 to 1)
	Feel: string, -- one short line for the shop. The shape on an ice structure is MeltConfig.Brushes
	Heat: Heat?, -- grows stronger while held on one spot (Util/ToolHeat)
	Lob: Lob?, -- throws a shot that lands a moment later
	Shot: Shot?, -- fires a shot that flies on through the ice in an arc
}

export type Heat = { Seconds: number, HoldRadius: number, Low: number, High: number } -- damage x Low when cold, x High when hot
export type Lob = { Speed: number, Height: number, Size: number } -- studs per second, studs of arc, studs across

-- Leaves through the spot you aim at and falls more and more; the hole follows its way.
export type Shot = { Speed: number, Gravity: number, Seconds: number, Size: number } -- studs per second (squared), longest flight, studs across

local ToolConfig = {}

ToolConfig.MaxLevel = 10
ToolConfig.DamagePerLevel = 0.15 -- +15% damage per level above 1
ToolConfig.LevelCostGrowth = 1.2
ToolConfig.StartingTool = "Lighter"

-- Server checks on each melt hit and tool switch. Leeway covers network lag and the character moving.
ToolConfig.RangeLeeway = 4 -- extra studs allowed beyond the tool's Range
ToolConfig.KeepRange = 2 -- studs: once melting, the client lets the spot be this much further off (less than the leeway)
ToolConfig.FireRateLeeway = 0.75 -- a hit may come this fraction of the normal interval after the last one
ToolConfig.EyeHeight = 1.5 -- studs above the root part: where a tool's cone or tunnel is aimed from
ToolConfig.SwitchCooldown = 0.3 -- seconds between tool switches (server-checked)

ToolConfig.Tools = {
	Lighter = {
		Id = "Lighter",
		DisplayName = "Lighter",
		Tier = 1,
		Damage = 0.5,
		HitsPerSecond = 8,
		Range = 7, -- each tier reaches further than the last
		Price = 0,
		UnlockZone = 1,
		Order = 1,
		FlameColor = Color3.fromRGB(255, 170, 60),
		BeamWidth = 0.3,
		Feel = "Bites small chunks out of the ice.",
	},
	Blowtorch = {
		Id = "Blowtorch",
		DisplayName = "Blowtorch",
		Tier = 2,
		Damage = 2,
		HitsPerSecond = 9,
		Range = 9,
		Price = 130, -- Zone 1 is played once: docs/balance/wave.py
		UnlockZone = 1,
		Order = 2,
		FlameColor = Color3.fromRGB(90, 170, 255),
		BeamWidth = 0.6,
		Feel = "Digs narrow, deep holes.",
	},
	-- Tier 3: a focused beam. Zone 2 tool. 7.5 x 8 = 60 HP/s at level 1.
	SolarLens = {
		Id = "SolarLens",
		DisplayName = "Solar Lens",
		Tier = 3,
		Damage = 7.5,
		HitsPerSecond = 8,
		Range = 12,
		Price = 8000,
		UnlockZone = 2,
		Order = 3,
		FlameColor = Color3.fromRGB(255, 235, 120),
		BeamWidth = 0.9,
		Feel = "Hold it on one spot: it gets hotter.",
		Heat = { Seconds = 2.5, HoldRadius = 3, Low = 0.7, High = 2 },
	},
	-- Tier 4: burns the hit block hard and its neighbours at half power. Zone 3 tool. 25 x 6 = 150 HP/s on
	-- the target, 75 HP/s on each block within 9 studs (about 3.5x the HP removed in a full field).
	Flamethrower = {
		Id = "Flamethrower",
		DisplayName = "Flamethrower",
		Tier = 4,
		Damage = 25,
		HitsPerSecond = 6,
		Range = 14,
		Price = 150000,
		UnlockZone = 3,
		Order = 4,
		FlameColor = Color3.fromRGB(255, 90, 30),
		BeamWidth = 1.4,
		Feel = "Breaks a wide cone in front of you.",
		SplashRadius = 9,
		SplashFactor = 0.5,
	},
	-- Tier 5: its shot bores a tunnel and falls in an arc (Shot, MeltConfig.Brushes). Zone 4 tool. On blocks: 1,664 x 1.25 =
	-- 2,080 HP/s on the target and 75% on every block in the 14 studs behind it, in a line from the character.
	PlasmaDrill = {
		Id = "PlasmaDrill",
		DisplayName = "Plasma Drill",
		Tier = 5,
		Damage = 1664,
		HitsPerSecond = 1.25,
		Range = 130, -- of the spot you aim at, so you can go on boring deep in a hole; the shot flies on
		Price = 1200000, -- docs/balance/cavern.py
		UnlockZone = 4,
		Order = 5,
		FlameColor = Color3.fromRGB(190, 90, 255),
		BeamWidth = 1.2,
		Feel = "Its shot bores through the ice and falls in an arc.",
		Shot = { Speed = 120, Gravity = 62, Seconds = 1.9, Size = 2.6 },
		PierceLength = 14,
		PierceFactor = 0.75,
	},
	-- Tier 6: slow, huge blast. Zone 5 tool. One shot a second: 2,400 HP/s on the target and 60% on every block within
	-- 16 studs of it.
	LavaCannon = {
		Id = "LavaCannon",
		DisplayName = "Lava Cannon",
		Tier = 6,
		Damage = 2400,
		HitsPerSecond = 1,
		Range = 45,
		Price = 250000000, -- docs/balance/glacier.py
		UnlockZone = 5,
		Order = 6,
		FlameColor = Color3.fromRGB(255, 60, 20),
		BeamWidth = 2.2,
		Feel = "Blasts out a huge crater.",
		Lob = { Speed = 55, Height = 9, Size = 2 },
		SplashRadius = 16,
		SplashFactor = 0.6,
	},
} :: { [string]: Tool }

-- Level cost: the tool's price (or 50 for the free Lighter) * growth^(level - 1).
local MIN_LEVEL_BASE_COST = 50

function ToolConfig.Get(toolId: string): Tool
	local tool = ToolConfig.Tools[toolId]
	assert(tool, `ToolConfig: no tool {toolId}`)
	return tool
end

-- How far a spot on the ice counts for Range: mostly the flat distance, so ice a bit above your head is in reach.
local FREE_HEIGHT = 5 -- studs above or below the character's middle that cost no range
function ToolConfig.GetReach(from: Vector3, spot: Vector3): number
	local way = spot - from
	return Vector3.new(way.X, math.max(math.abs(way.Y) - FREE_HEIGHT, 0), way.Z).Magnitude
end

-- Seconds a lobbed shot is in the air. The server melts when it lands.
function ToolConfig.GetFlightSeconds(lob: Lob, from: Vector3, to: Vector3): number
	return math.clamp((to - from).Magnitude / lob.Speed, 0.2, 0.9)
end

-- The start speed of a shot that goes through `to`, and where it is after some seconds. Server and clients use the same.
function ToolConfig.GetShotVelocity(shot: Shot, from: Vector3, to: Vector3): Vector3
	local way = to - from
	local seconds = math.max(way.Magnitude, 1) / shot.Speed
	return (if way.Magnitude < 0.1 then Vector3.zAxis else way.Unit) * shot.Speed + Vector3.new(0, shot.Gravity * seconds / 2, 0)
end

function ToolConfig.GetShotPlace(shot: Shot, from: Vector3, velocity: Vector3, seconds: number): Vector3
	return from + velocity * seconds - Vector3.new(0, shot.Gravity * seconds * seconds / 2, 0)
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
