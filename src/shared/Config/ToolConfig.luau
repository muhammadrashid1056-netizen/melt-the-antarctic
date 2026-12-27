--!strict
-- Melting tools. Each tier changes how you melt; each tool also has 10 levels bought with Meltwater.
-- Each weapon works in its own way: docs/PLAN_WEAPONS.md. Its looks at levels 4, 7 and 10 are in WeaponLookConfig.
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
	Cooldown: boolean?, -- the time between two hits is a wait of its own: it goes on while you use another weapon
	Overheat: Overheat?, -- gets hot while you hold it (Util/ToolHeat)
	Flow: Flow?, -- pours out a gush that melts its way
	Lob: Lob?, -- throws a shot that lands a moment later
	Spread: Spread?, -- and it bursts into sparks there
	Shot: Shot?, -- fires a shot that flies on through the ice in an arc
	Chain: Chain?, -- lightning that jumps on
	Fall: Fall?, -- something big drops on the spot
	Comet: Comet?, -- flies out and follows your aim until you let go (Util/ToolComet)
	Swing: Swing?, -- swung like an axe: the hit lands a moment after you press
	Throw: Throw?, -- can be thrown and called back (ThrowService)
	LevelShare: number?, -- its levels cost this share of its price (the second weapon of a zone comes late)
	Forms: { string }?, -- what levels 4, 7 and 10 bring, for the shop
}

export type Overheat = { Seconds: number, Cool: number, BestCool: number, Locked: number } -- seconds until full, to cool (in the strongest form), locked when full
export type Spread = { Sparks: { number }, Away: number, Seconds: number, Step: number, Radius: number, Middle: number } -- how many by form (the first one bursts in the middle), studs from the middle, seconds they fly, seconds between two of them; the radius of each star and the middle's share of the power
export type Chain = { Jumps: { number }, Range: number, Apart: number, Step: number } -- how many by form, studs per jump, least studs between spots, seconds per jump
export type Fall = { Height: number, Seconds: number, Sink: number, Widths: { number }, Size: number } -- studs, seconds until it touches, seconds it melts in, share of the radius each time, studs across
export type Comet = {
	Seconds: number, -- longest flight
	Cooldown: number,
	Reach: number, -- studs from you
	Speed: number, -- studs per second
	Turn: number, -- how fast it follows
	BurstShare: number, -- of its power
	BurstRadius: number, -- studs
	BurstByForm: { number }, -- times the radius, by form
	ChargeForm: number, -- from this form on it can be charged in the hand, by holding
	ChargeSeconds: number, -- until it is charged
	ChargeGrow: number, -- charged, its burst is this much wider
	ChargePower: number, -- the burst is this many times stronger
	ChargeMelt: number, -- and so is what it melts on its way
	Stars: number, -- in the strongest form: small stars that fall around the burst
	StarsAway: number,
	StarRadius: number,
	StarSeconds: number,
}
-- A gush of fluid that flies in an arc, melts whatever is in its way, bursts where you aim and flows on into the ice.
export type Flow = {
	Speed: number, -- studs per second
	Gravity: number,
	Through: number, -- seconds it flows on behind the spot
	Radius: number, -- studs around its way that melt
	Share: number, -- of the power that goes into its way; the rest bursts on the spot
	End: number, -- studs: where it stops it melts this wide, with what is left
	Size: number, -- studs across
}
export type Lob = { Speed: number, Height: number, Size: number } -- studs per second, studs of arc, studs across

export type Swing = { Windup: number } -- seconds from the press to the hit

-- It flies in an arc to where you aim (Util/ToolThrow), sticks where it lands, and comes back when you call it, at any moment.
-- It breaks ice on both ways.
export type Throw = {
	FromLevel: number,
	Reach: number, -- studs; more with each form (ReachPerForm)
	ReachPerForm: number,
	Speed: number, -- studs per second
	Gravity: number, -- studs per second squared: more makes a higher arc
	BackSpeed: number,
	Radius: number, -- studs around its way that break
	Out: number, -- damage along the whole way there, in swings
	Back: number, -- and back
	HangSeconds: number, -- then it comes back by itself
	Cooldown: number, -- seconds after it is back in the hand
}

-- Leaves through the spot you aim at and falls more and more; the hole follows its way.
-- Blast: studs of the hole if you set it off right away.
export type Shot = { Speed: number, Gravity: number, Seconds: number, Size: number, Blast: number } -- studs per second (squared), longest flight, studs across

local ToolConfig = {}

ToolConfig.MaxLevel = 10
ToolConfig.DamagePerLevel = 0.15 -- +15% damage per level above 1
ToolConfig.LevelCostGrowth = 1.2
ToolConfig.FormLevels = { 4, 7, 10 } -- a weapon looks stronger from these levels on
ToolConfig.StartingTool = "Lighter"

-- Server checks on each melt hit and tool switch. Leeway covers network lag and the character moving.
-- Ice has to break as a projectile touches it. So the server strikes ahead of it by the player's ping (at most this much) and
-- the time the break needs to show.
ToolConfig.MostPing = 0.3
ToolConfig.ShowSeconds = 0.05
ToolConfig.CutSeconds = 0.06 -- on top for the walls of the castle and the village: the hole has to be cut out first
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
		Range = 8, -- each tier reaches further than the last
		Price = 0,
		UnlockZone = 1,
		Order = 1,
		FlameColor = Color3.fromRGB(255, 170, 60),
		BeamWidth = 0.3,
		Feel = "Bites small chunks out of the ice.",
		Forms = { "a taller flame", "a golden flame", "a white flame" },
	},
	Blowtorch = {
		Id = "Blowtorch",
		DisplayName = "Blowtorch",
		Tier = 2,
		Damage = 2,
		HitsPerSecond = 9,
		Range = 10,
		Price = 130, -- Zone 1 is played once: docs/balance/wave.py
		UnlockZone = 1,
		Order = 2,
		FlameColor = Color3.fromRGB(90, 170, 255),
		BeamWidth = 0.6,
		Feel = "Digs narrow, deep holes.",
		Forms = { "a sharper blue jet", "a violet jet", "a white jet" },
	},
	-- One heavy swing a second. From level 4 you can throw it and call it back. 13 x 1 = 13 HP/s at level 1.
	EmberAxe = {
		Id = "EmberAxe",
		DisplayName = "Ember Axe",
		Tier = 3,
		Damage = 13,
		HitsPerSecond = 1,
		Range = 10,
		Price = 900, -- docs/balance/weapons.py
		UnlockZone = 1,
		Order = 3,
		FlameColor = Color3.fromRGB(176, 96, 255),
		BeamWidth = 0.6,
		Feel = "Heavy swings that crack wide dents.",
		Forms = { "THROW it and call it back", "molten crystal, longer throws", "a white-hot star crystal" },
		LevelShare = 0.3,
		Swing = { Windup = 0.36 },
		Throw = { FromLevel = 4, Reach = 40, ReachPerForm = 8, Speed = 62, Gravity = 66, BackSpeed = 110, Radius = 4.5, Out = 1.6, Back = 1, HangSeconds = 4, Cooldown = 3 },
	},
	-- The id is that of the Solar Lens it replaced, so that saves stay valid. 1/6 a second: 4 s of flight and 2 s of wait.
	-- 330 / 6 = 55 HP/s at level 1.
	SolarLens = {
		Id = "SolarLens",
		DisplayName = "Star Heart",
		Tier = 4,
		Damage = 330,
		HitsPerSecond = 1 / 6,
		Range = 70,
		Price = 8000,
		UnlockZone = 2,
		Order = 4,
		FlameColor = Color3.fromRGB(86, 156, 232),
		BeamWidth = 0.9,
		Feel = "Tap to throw the orb. Hold the right mouse button to steer it through the ice, let go and it bursts.",
		Forms = { "a stronger orb with a wider burst", "hold for 3 seconds to charge it, for a much bigger burst", "the ultimate orb, with an aura: it bursts into falling stars" },
		Cooldown = true,
		Comet = { Seconds = 4, Cooldown = 2, Reach = 70, Speed = 48, Turn = 7, BurstShare = 0.4, BurstRadius = 12, BurstByForm = { 1, 1.15, 1.15, 1.25 }, ChargeForm = 3, ChargeSeconds = 3, ChargeGrow = 0.35, ChargePower = 2, ChargeMelt = 1.25, Stars = 5, StarsAway = 12, StarRadius = 6, StarSeconds = 0.4 },
	},
	-- 600 HP/s while it burns; with its heat about 420 on average.
	Flamethrower = {
		Id = "Flamethrower",
		DisplayName = "Flamethrower",
		Tier = 5,
		Damage = 25,
		HitsPerSecond = 6,
		Range = 18,
		Price = 150000,
		UnlockZone = 3,
		Order = 5,
		FlameColor = Color3.fromRGB(255, 120, 30),
		BeamWidth = 1.4,
		Feel = "Sweeps a wide cone. Let go before it gets too hot!",
		Forms = { "a brighter flame with embers", "hotter fire with a blue jet", "the hottest fire with a violet jet, cools faster" },
		Overheat = { Seconds = 7, Cool = 3, BestCool = 2.2, Locked = 3 },
		SplashRadius = 9,
		SplashFactor = 0.5,
	},
	-- 2,000 / 2.5 s = 800 HP/s, shared by its sparks.
	FireworkLauncher = {
		Id = "FireworkLauncher",
		DisplayName = "Firework Launcher",
		Tier = 6,
		Damage = 2000,
		HitsPerSecond = 0.4,
		Range = 60,
		Price = 650000, -- docs/balance/weapons.py
		UnlockZone = 3,
		Order = 6,
		FlameColor = Color3.fromRGB(232, 92, 78),
		BeamWidth = 1,
		Feel = "Shoots dead straight. The rocket bursts, and every star melts a hole of its own.",
		Forms = { "sparks in two colors", "sparks that crackle a second time", "a rainbow of eleven stars" },
		LevelShare = 0.22,
		Cooldown = true,
		Lob = { Speed = 150, Height = 0.4, Size = 1 }, -- as good as straight
		Spread = { Sparks = { 8, 8, 9, 12 }, Away = 20, Seconds = 0.36, Step = 0.045, Radius = 0.74, Middle = 0.3 },
	},
	-- Its shot bores a long tunnel and hardly falls; pressed again on the way it bursts with the power it has left.
	-- 6,600 / 2 s = 3,300 HP/s.
	PlasmaDrill = {
		Id = "PlasmaDrill",
		DisplayName = "Plasma Drill",
		Tier = 7,
		Damage = 6600,
		HitsPerSecond = 0.5,
		Range = 130, -- of the spot you aim at, so you can go on boring deep in a hole; the shot flies on
		Price = 1200000,
		UnlockZone = 4,
		Order = 7,
		FlameColor = Color3.fromRGB(138, 92, 214),
		BeamWidth = 1.2,
		Feel = "Hits like a truck and bores a long, straight tunnel. Press again to set it off on the way.",
		Forms = { "a brighter core", "crystals that spiral round the shot", "a star burst when it goes off" },
		Cooldown = true,
		Shot = { Speed = 160, Gravity = 12, Seconds = 1.5, Size = 3, Blast = 18 },
		PierceLength = 14,
		PierceFactor = 0.75,
	},
	-- 8,400 / 1.5 s = 5,600 HP/s, shared by its spots.
	StormCoil = {
		Id = "StormCoil",
		DisplayName = "Storm Coil",
		Tier = 8,
		Damage = 8400,
		HitsPerSecond = 1 / 1.5,
		Range = 40,
		Price = 5500000,
		UnlockZone = 4,
		Order = 8,
		FlameColor = Color3.fromRGB(96, 168, 226),
		BeamWidth = 1,
		Feel = "Lightning that jumps on to three more spots.",
		Forms = { "thicker lightning", "four jumps", "five jumps, and arcs that crawl over the coil" },
		LevelShare = 0.22,
		Cooldown = true,
		Chain = { Jumps = { 3, 3, 4, 5 }, Range = 20, Apart = 9, Step = 0.08 },
	},
	-- 8,500 HP/s.
	LavaCannon = {
		Id = "LavaCannon",
		DisplayName = "Lava Cannon",
		Tier = 9,
		Damage = 8500,
		HitsPerSecond = 1,
		Range = 90,
		Price = 200000000,
		UnlockZone = 5,
		Order = 9,
		FlameColor = Color3.fromRGB(226, 92, 32),
		BeamWidth = 2.2,
		Feel = "Pours out thick lava that melts everything along its arc, and a huge crater at the end.",
		Forms = { "lava drips from the barrel", "a thicker gush with embers", "the crater bubbles" },
		Cooldown = true,
		Flow = { Speed = 78, Gravity = 72, Through = 0.42, Radius = 11, Share = 0.45, End = 17, Size = 3.1 },
		SplashRadius = 16,
		SplashFactor = 0.6,
	},
	-- 102,000 / 6 s = 17,000 HP/s.
	SunfallStaff = {
		Id = "SunfallStaff",
		DisplayName = "Sunfall Staff",
		Tier = 10,
		Damage = 102000,
		HitsPerSecond = 1 / 6,
		Range = 150,
		Price = 600000000,
		UnlockZone = 5,
		Order = 10,
		FlameColor = Color3.fromRGB(240, 160, 52),
		BeamWidth = 1.2,
		Feel = "Calls down a small sun. Use another weapon while it recharges.",
		Forms = { "a brighter sun", "a ring of light before it lands", "a small sunrise over the zone" },
		LevelShare = 0.12,
		Cooldown = true,
		Fall = { Height = 60, Seconds = 1.5, Sink = 0.45, Widths = { 0.5, 0.78, 1 }, Size = 15 },
	},
} :: { [string]: Tool }

-- Level cost: the tool's price (or 50 for the free Lighter) * LevelShare * growth^(level - 1).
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
	return math.clamp((to - from).Magnitude / lob.Speed, 0.2, 1.3)
end

-- Does it fire something (ShotService)? The Star Heart is steered and goes its own way.
function ToolConfig.IsShot(tool: Tool): boolean
	return tool.Lob ~= nil or tool.Flow ~= nil or tool.Shot ~= nil or tool.Chain ~= nil or tool.Fall ~= nil
end

-- Seconds from the shot to its hit on the spot aimed at.
function ToolConfig.GetHitSeconds(tool: Tool, from: Vector3, to: Vector3): number
	if tool.Lob then
		return ToolConfig.GetFlightSeconds(tool.Lob, from, to)
	elseif tool.Flow then
		return ToolConfig.GetFlowSeconds(tool.Flow, from, to)
	elseif tool.Shot then
		return (to - from).Magnitude / tool.Shot.Speed
	elseif tool.Fall then
		return tool.Fall.Seconds
	end
	return 0
end

-- The start speed of a shot that goes through `to`, and where it is after some seconds. Server and clients use the same.
-- Seconds from the burst of a rocket until its star `index` (2 and up) lands.
function ToolConfig.GetSparkSeconds(spread: Spread, index: number): number
	return spread.Seconds + (index - 2) * spread.Step
end

-- Seconds until a gush reaches the spot.
function ToolConfig.GetFlowSeconds(flow: Flow, from: Vector3, to: Vector3): number
	return math.max((to - from).Magnitude, 1) / flow.Speed
end

type Arc = { Speed: number, Gravity: number }
function ToolConfig.GetShotVelocity(shot: Arc, from: Vector3, to: Vector3): Vector3
	local way = to - from
	local seconds = math.max(way.Magnitude, 1) / shot.Speed
	return (if way.Magnitude < 0.1 then Vector3.zAxis else way.Unit) * shot.Speed + Vector3.new(0, shot.Gravity * seconds / 2, 0)
end

function ToolConfig.GetShotPlace(shot: Arc, from: Vector3, velocity: Vector3, seconds: number): Vector3
	return from + velocity * seconds - Vector3.new(0, shot.Gravity * seconds * seconds / 2, 0)
end

-- How strong a weapon looks at a level: 1 to 4.
function ToolConfig.GetForm(level: number): number
	local form = 1
	for _, from in ToolConfig.FormLevels do
		if level >= from then
			form += 1
		end
	end
	return form
end

-- The form of the tool a player owns, from the replicated attribute ToolLevel_<Id>.
function ToolConfig.GetPlayerForm(player: Player, toolId: string): number
	local level = player:GetAttribute("ToolLevel_" .. toolId)
	return ToolConfig.GetForm(if type(level) == "number" then level else 1)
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
	local base = math.max(tool.Price * (tool.LevelShare or 1), MIN_LEVEL_BASE_COST)
	return math.floor(base * ToolConfig.LevelCostGrowth ^ (level - 1))
end

return ToolConfig
