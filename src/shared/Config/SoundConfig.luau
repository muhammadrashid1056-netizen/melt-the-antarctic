--!strict
-- Sound: every sound the game plays, in one table. An empty Id ("") means "no audio chosen yet": that sound is skipped
-- silently, so the game runs fine with any mix of chosen and missing sounds. To add one, take an audio asset from the
-- Creator Store (Audio tab, free), copy its number, and write it as Id = "rbxassetid://123456789".
-- Volumes are 0 to 1 and are multiplied by the player's Music or Sfx setting (Settings panel).

export type Sfx = {
	Id: string,
	Volume: number,
	PitchMin: number, -- each play picks a pitch in this range, so repeats do not sound identical
	PitchMax: number,
	MinInterval: number, -- seconds; at most one play per this time (melting hits many times a second)
}

export type Track = { Id: string, Volume: number }

local SoundConfig = {}

SoundConfig.Sfx = {
	MeltHit = { Id = "", Volume = 0.35, PitchMin = 0.9, PitchMax = 1.15, MinInterval = 0.12 }, -- a block takes a hit nearby
	BlockBreak = { Id = "", Volume = 0.6, PitchMin = 0.85, PitchMax = 1.1, MinInterval = 0.08 }, -- a block melts away nearby
	Pickup = { Id = "", Volume = 0.45, PitchMin = 0.95, PitchMax = 1.3, MinInterval = 0.05 }, -- shards reach your backpack
	Sell = { Id = "", Volume = 0.7, PitchMin = 1, PitchMax = 1, MinInterval = 0.2 }, -- sold at a deposit
	UiClick = { Id = "", Volume = 0.4, PitchMin = 0.98, PitchMax = 1.02, MinInterval = 0.05 }, -- any button
	Notice = { Id = "", Volume = 0.5, PitchMin = 1, PitchMax = 1, MinInterval = 0.3 }, -- banners and announcements
	Hatch = { Id = "", Volume = 0.8, PitchMin = 1, PitchMax = 1, MinInterval = 0.5 }, -- a pet hatches
	EventStart = { Id = "", Volume = 0.7, PitchMin = 1, PitchMax = 1, MinInterval = 1 },
	Warning = { Id = "", Volume = 0.6, PitchMin = 1, PitchMax = 1, MinInterval = 0.8 }, -- icicle and hazard warnings
	Blast = { Id = "", Volume = 0.8, PitchMin = 0.9, PitchMax = 1.1, MinInterval = 0.2 }, -- grenades
} :: { [string]: Sfx }

-- Zone music, by zone id. Missing or empty = silence in that zone.
SoundConfig.Music = {
	[1] = { Id = "", Volume = 0.5 },
	[2] = { Id = "", Volume = 0.5 },
	[3] = { Id = "", Volume = 0.5 },
	[4] = { Id = "", Volume = 0.5 },
} :: { [number]: Track }

SoundConfig.MusicFadeSeconds = 3
SoundConfig.ZoneCheckSeconds = 2
SoundConfig.BreakHearDistance = 25 -- a block that vanishes this close counts as broken (streaming removes far ones too)
SoundConfig.HearDistance = 60 -- melt sounds from other players' blocks are heard within this many studs

return SoundConfig
