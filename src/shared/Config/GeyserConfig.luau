--!strict
-- The geyser in the middle of the cavern (Zone 4): the way up to the last zone. It breaks out of the big crystal once the
-- cavern is thawed, throws you high above the ground, and you glide down where you like. Start values.
-- Used by GeyserSimulation (movement, server and client), GeyserService (server) and GeyserController (effects).

local GeyserConfig = {}

GeyserConfig.Zone = 4 -- its thaw wakes the geyser (zone folder attributes GeyserAt and GeyserOpen)
GeyserConfig.Vent = Vector3.new(0, -107.4, 1044) -- the top of the island

-- Waking up, in seconds after the zone is thawed.
GeyserConfig.WakeAfter = 14.5 -- once the result card has closed
GeyserConfig.QuakeSeconds = 4 -- the ground shakes and the crystal cracks, then it bursts
GeyserConfig.CrystalReach = 10 -- studs around the vent: these crystals burst
GeyserConfig.StumpScale = 0.32 -- what is left of them, in a ring around the vent
GeyserConfig.StumpRing = 9

-- Eruptions, in seconds. They follow the game's clock, so every screen shows the same.
GeyserConfig.Every = 8
GeyserConfig.Erupts = 3
GeyserConfig.CatchSeconds = 2.2 -- from the start of an eruption: how long it still takes people along

-- The launch. Studs and studs per second.
GeyserConfig.CatchRadius = 6.5
GeyserConfig.CatchBelow = 8 -- how far under and over the vent the water takes hold of you
GeyserConfig.CatchAbove = 14
GeyserConfig.Top = 130 -- height the launch ends at
GeyserConfig.RiseSpeed = 130
GeyserConfig.RiseSlowing = 62 -- how sharply the launch slows down near the top
GeyserConfig.PullToMiddle = 3
GeyserConfig.HangSeconds = 0.5 -- almost still, to take in the view

-- The glide down.
GeyserConfig.GlideSpeed = 14 -- downwards
GeyserConfig.GlideDrift = 24 -- forwards (+Z) by itself: enough to clear the hill, so doing nothing also lands on the slope
GeyserConfig.GlideSteer = 24
GeyserConfig.GlideTurn = 2.2 -- how quickly steering takes effect
GeyserConfig.GlideFrom = 986 -- Z: the glide stays between these and between the canyon's walls (GetGlideLane)
GeyserConfig.GlideTo = 1500
GeyserConfig.GlideClear = 22 -- studs kept from the walls, where peaks and ice lean in

-- Jumping back down into the cavern through the crevice: a slow fall into the pool.
GeyserConfig.CreviceLow = Vector3.new(-45, -60, 990)
GeyserConfig.CreviceHigh = Vector3.new(45, 34, 1120)
GeyserConfig.FloatFrom = 20 -- falling at least this fast
GeyserConfig.FloatSpeed = 26
GeyserConfig.FloatSteer = 9

GeyserConfig.LongestFlight = 45 -- seconds: whatever happens, then you fall normally

-- Effects
GeyserConfig.ColumnHeight = 176 -- of an eruption: well out of the crevice
GeyserConfig.IdleHeight = 5 -- between eruptions
GeyserConfig.ColumnWidth = 11
GeyserConfig.RideFieldOfView = 12 -- degrees wider during the launch
GeyserConfig.ViewTurnSeconds = 2.6 -- the view turns towards the glacier on the way up
GeyserConfig.ViewPitch = 6 -- degrees upwards

-- Middle and half width (X) of the way through the canyon at a Z. The same shape as Path and Wide in the place's
-- ServerStorage.GlacierKit.GlacierBuilder.
function GeyserConfig.GetGlideLane(z: number): (number, number)
	local middle = math.sin(math.clamp((z - 1190) / 340, 0, 1) * math.pi * 2) * 15
	local half = 74 - math.clamp((z - 1130) / 160, 0, 1) * 27
	return middle, half - GeyserConfig.GlideClear
end

-- 0 to 1: how high the column stands at a time on the game's clock.
function GeyserConfig.GetHeight(now: number): number
	local at = now % GeyserConfig.Every
	if at < 0.45 then
		return math.sin(at / 0.45 * math.pi / 2)
	elseif at < GeyserConfig.Erupts then
		return 1
	end
	return math.max(1 - (at - GeyserConfig.Erupts) / 1.1, 0) ^ 1.6
end

return GeyserConfig
