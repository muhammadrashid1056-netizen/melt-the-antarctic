--!strict
-- The Storm Ring: an accessory you find in the Crystal Cavern. Worn round the wrist with any weapon; lightning jumps on from what
-- your weapon melts. Its power, jumps and range are in ToolConfig (its id there is that of the Storm Coil it replaced, so that saves
-- stay valid), its looks in WeaponLookConfig.

local ToolConfig = require(script.Parent.ToolConfig)
local UpgradeConfig = require(script.Parent.UpgradeConfig)

local StormRingConfig = {}

StormRingConfig.Id = "StormCoil"

-- Where it is found. It shows itself once this much of the zone is melted, only to players who don't have it.
StormRingConfig.Zone = 4
StormRingConfig.FromPercent = 50
StormRingConfig.Place = Vector3.new(112, -103.5, 1062)
StormRingConfig.TakeRadius = 8 -- studs
StormRingConfig.CheckSeconds = 0.4

StormRingConfig.Picks = 5 -- of so many spots, the lightning takes the one most in front of the player, where they can see it

-- Looks
StormRingConfig.FoundScale = 6 -- times its size on the wrist
StormRingConfig.SeenFrom = 260 -- studs
StormRingConfig.ArcSeconds = { 0.35, 0.9 } -- between two small arcs while it waits to be found
StormRingConfig.WornScale = 0.86 -- in first person
StormRingConfig.Turn = 0.7 -- radians a second round the wrist
StormRingConfig.StruckTurn = 9 -- and just after a strike
StormRingConfig.Along = -0.02 -- studs from the wrist towards the elbow
StormRingConfig.Tilt = 0.14 -- radians
StormRingConfig.BoltWidth = 0.15 -- studs; the stronger forms are thicker
StormRingConfig.Bolt = { -- StormBolts
	Most = 520, -- rods at once; what isn't a core stops at Spare of it
	Spare = 0.85,
	MostLow = 60,
	Piece = 1.2, -- studs between two bends
	Arch = 0.24, -- of the way: how high it leaps
	MostArch = 7, -- studs
	Strands = { 1, 1, 2, 2 }, -- that wind round the core, per form
	Twigs = { 3, 4, 6, 7 },
	Arcs = { 3, 3, 4, 4 }, -- that run over the ice from each spot; twice as many from the last
	Near = 26, -- studs: closer than this everything is thinner, down to NearLeast
	NearLeast = 0.35,
	Sparks = { 3, 4, 5, 6 }, -- small bolts that spring from the last spot
	Spin = 6, -- radians a second the strands turn
	Wild = 0.9,
	Writhe = 5,
	Swell = 0.6, -- thicker as it lands
	Hold = 0.18, -- seconds
	Fade = 0.24,
	Probe = 6, -- studs above and below a spot where arcs look for the surface
	Light = { Brightness = 1.3, Range = 20, Seconds = 0.35 },
}

-- How often the lightning jumps on, and how far (studs), with the ring's form and the levels of its two upgrades.
function StormRingConfig.GetChain(form: number, reachLevel: number, chainLevel: number): (number, number)
	local chain = ToolConfig.Get(StormRingConfig.Id).Chain :: ToolConfig.Chain
	return chain.Jumps[form] + UpgradeConfig.GetValue("StormChain", chainLevel), chain.Range[form] + UpgradeConfig.GetValue("StormReach", reachLevel)
end

-- Can it be found now? `folder`: of its zone. RingShown is set by the Studio-only Debug panel.
function StormRingConfig.IsOut(folder: Instance): boolean
	local percent = folder:GetAttribute("MeltPercent")
	return folder:GetAttribute("Thawed") == true or folder:GetAttribute("RingShown") == true or (type(percent) == "number" and percent >= StormRingConfig.FromPercent)
end

return StormRingConfig
