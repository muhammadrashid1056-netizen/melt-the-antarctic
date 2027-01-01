--!strict
-- THE RULE (the owner, 2027-01-01): whenever the player is busy with something else (a loading screen, a black screen, a cutscene,
-- a zone's finale), the game uses that time to load what comes next, so a new place is there and looks right when they arrive.
-- Nobody waits for it. LoadAheadService decides what and when, LoadAheadController loads it on each player's device.
-- A new zone: add it to Zones. A new long moment: call LoadAheadService.Next(player) or .Zone(player, zoneId) when it begins.

local LoadAheadConfig = {}

export type Place = {
	Around: { Vector3 }, -- the map round these points is streamed in
	Scenery: { string }, -- folders of Workspace.Scenery, whose meshes and pictures are loaded; the zone's own folder always is
}

LoadAheadConfig.Zones = {
	[1] = { Around = { Vector3.new(0, 10, 66), Vector3.new(0, 10, 144) }, Scenery = { "Shore", "Backdrop", "Detail" } },
	[2] = { Around = { Vector3.new(0, 10, 332), Vector3.new(224, 10, 400) }, Scenery = { "Forest", "ForestBarrier", "Detail" } },
	[3] = { Around = { Vector3.new(132, 0, 600), Vector3.new(132, 0, 740) }, Scenery = { "Detail" } },
	[4] = { Around = { Vector3.new(0, -100, 900), Vector3.new(0, -100, 1052) }, Scenery = { "Cavern" } },
	[5] = { Around = { Vector3.new(0, 60, 1100), Vector3.new(0, 60, 1332), Vector3.new(0, 90, 1700) }, Scenery = { "GlacierCanyon", "GlacierCrystals", "Glacier", "MirrorLake", "CanyonEdge" } },
} :: { [number]: Place }

LoadAheadConfig.Shared = { "KettleStage" } -- in ReplicatedStorage: what the scenes bring with them (Pip, the radio); loaded while joining
LoadAheadConfig.StreamSeconds = 20 -- the longest one place may take to stream in
LoadAheadConfig.Batch = 20 -- meshes and pictures at a time, so that what is on the screen goes first
LoadAheadConfig.Pause = 0.1 -- seconds between two batches

return LoadAheadConfig
