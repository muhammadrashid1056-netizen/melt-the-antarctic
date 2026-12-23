--!strict
-- Thermite grenade: a thrown area blast on a cooldown, bought once (design doc tool tier 5, Zone 3). It is a
-- gadget held beside the main tool, not a tool. Start values: tune in playtests.

local GrenadeConfig = {}

GrenadeConfig.Id = "Thermite"
GrenadeConfig.DisplayName = "Thermite"
GrenadeConfig.Price = 400000 -- Meltwater, bought once
GrenadeConfig.UnlockZone = 3
GrenadeConfig.Cooldown = 8 -- seconds between throws
GrenadeConfig.BlastRadius = 14 -- studs, flat, from the landing point to a block's centre
GrenadeConfig.DamageFraction = 0.5 -- of each block's max HP (so it scales with every zone)
-- On snow and ice terrain it leaves a crater: everything goes in the middle, and less and less towards the rim.
GrenadeConfig.CraterRadius = 20 -- studs, in every direction: the hole it blows in an ice structure (MeltConfig.Fields)
GrenadeConfig.CraterFloor = 0.8 -- share of that radius that breaks completely
GrenadeConfig.CraterRim = 0.3 -- share of the ice that goes at the rim, which leaves it cracked
GrenadeConfig.FlightSeconds = 0.45 -- it melts when it lands
GrenadeConfig.MaxThrowRange = 60 -- studs from the thrower to the landing point
GrenadeConfig.RangeLeeway = 6 -- extra studs the server allows for lag
GrenadeConfig.ActionCooldown = 0.5 -- seconds between buy attempts

return GrenadeConfig
