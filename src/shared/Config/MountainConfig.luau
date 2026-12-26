--!strict
-- The ice mountain of Zone 5: the crags, crystals, stream and reflection that go with its ice (MountainShell on the server,
-- ServerStorage.GlacierKit.IceMountain). The ice itself, with its HP, is MeltConfig.Fields[5]. Start values.

local MountainConfig = {}

MountainConfig.ZoneId = 5
MountainConfig.Foot = Vector3.new(0, 64, 1597) -- the middle of the mountain on the ground: IceMountainBuilder.Foot
MountainConfig.WaterLevel = 60.2 -- the mirror lake in front

-- When a piece comes down: the share of the ice around its foot that is gone, and how many studs around it count.
MountainConfig.BreakAt = 0.4
MountainConfig.Reach = 15
MountainConfig.HeartBreakAt = 0.6 -- the crystals frozen in its middle
MountainConfig.HeartReach = 120
MountainConfig.MirrorBreakAt = 0.6 -- a ridge in the reflection

-- Looks. A piece cracks while the ice behind it is worn down. From: share of the wear that breaks it.
MountainConfig.Material = Enum.Material.SmoothPlastic
MountainConfig.CrackedMaterial = Enum.Material.Glacier
MountainConfig.Cracks = { { From = 0.1, Variant = "WaveCracked1" }, { From = 0.55, Variant = "WaveCracked2" } }
MountainConfig.Worn = Color3.fromRGB(190, 236, 250)

MountainConfig.MirrorTint = Color3.new(0.36, 0.42, 0.6) -- the copies under the lake shine by themselves (no light gets there), darker than the ice

-- Effects (CastleController).
MountainConfig.ShowRange = 650 -- studs before the mountain where Low Performance starts to simplify it
MountainConfig.EffectRange = 520 -- studs from the camera
MountainConfig.Push = 16 -- studs per second away from the middle as a piece falls

-- The copy of it that stands on the horizon of Zones 1 to 3 (FarMountainController).
MountainConfig.Far = {
	At = Vector3.new(0, 64, 1230), -- nearer than the real one, so the haze leaves it clear
	Scale = 2.1, -- far bigger than the real one: it has to tower over everything
	LastZone = 3, -- after that you see the real one
	LowSkips = "Frost", -- the layer Low Performance leaves out
}

return MountainConfig
