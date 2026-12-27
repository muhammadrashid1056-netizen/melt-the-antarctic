--!strict
-- Sound: every sound the game plays, in one table. The clips are from the Pro Sound Effects library, which Roblox offers
-- free on the Creator Store (Audio tab). A sound has a few clips, so repeats differ; no clips = silent.
-- A clip can use only a part of its recording (From and To, in seconds): most have silence at the start or several hits.
-- Volumes are multiplied by the player's Music or Sfx setting (Settings panel). They can go above 1, for quiet recordings.

export type Clip = { Id: number, From: number?, To: number? }

export type Sfx = {
	Clips: { Clip },
	Volume: number,
	PitchMin: number, -- each play picks a pitch in this range; low = bigger and heavier
	PitchMax: number,
	MinInterval: number, -- seconds; at most one play per about this time (melting hits many times a second)
	Range: number?, -- studs: how far away it can be heard, when played at a place
	Voices: number?, -- how many can sound at once
	Fade: { In: number, Out: number }?, -- seconds; for long sounds: they swell, die away, and are never cut off by the next one
}

export type Loop = { Id: number, From: number, To: number, Volume: number, Pitch: number }

export type Track = { Id: string, Volume: number }

local SoundConfig = {}

local ICE_CRACKS: { Clip } = {
	{ Id = 9114858583, From = 0, To = 2 },
	{ Id = 9114858583, From = 2.1, To = 3 },
	{ Id = 9114858588, From = 0.15, To = 1.1 },
	{ Id = 9114858588, From = 1.4, To = 2.9 },
	{ Id = 9114858605, From = 0.15, To = 2.1 },
}
local ICE_BREAKS: { Clip } = {
	{ Id = 9114857473, From = 0.35, To = 1.5 },
	{ Id = 9114857307, From = 0.15, To = 1.1 },
	{ Id = 9114857626, From = 0.55, To = 1.4 },
	{ Id = 9114857470, From = 0.35, To = 1.4 },
	{ Id = 9114857819, From = 0.15, To = 1.4 },
	{ Id = 9114857058, From = 0.15, To = 1.2 },
}
local BIG_CRASHES: { Clip } = {
	{ Id = 9113216700 },
	{ Id = 9125366799 },
}

SoundConfig.Sfx = {
	-- Ice
	MeltHit = { -- the sizzle of ice you are melting
		Clips = {
			{ Id = 9119166424 },
			{ Id = 9119166199 },
			{ Id = 9119166195, From = 0.15 },
			{ Id = 9119165933, To = 1.2 },
			{ Id = 9119166217 },
			{ Id = 9119166435 },
		},
		Volume = 0.22, PitchMin = 0.7, PitchMax = 1, MinInterval = 0.5, Range = 50,
	},
	Crack = { Clips = ICE_CRACKS, Volume = 0.3, PitchMin = 1, PitchMax = 1.35, MinInterval = 0.7, Range = 60 }, -- a crack runs over the ice
	BlockBreak = { Clips = ICE_BREAKS, Volume = 0.6, PitchMin = 0.8, PitchMax = 1.1, MinInterval = 0.1, Range = 90, Voices = 6 }, -- a piece of ice breaks out
	Shatter = { -- a window or a pillar of the castle bursts
		Clips = {
			{ Id = 9114614830, To = 1.6 },
			{ Id = 9114615010, From = 0.15, To = 1.2 },
			{ Id = 9114592245, From = 0.35, To = 1.4 },
			{ Id = 9114592102, From = 0.55, To = 1.7 },
		},
		Volume = 0.7, PitchMin = 0.75, PitchMax = 0.95, MinInterval = 0.12, Range = 140,
	},
	Snap = { Clips = ICE_CRACKS, Volume = 0.8, PitchMin = 0.55, PitchMax = 0.7, MinInterval = 0.4, Range = 200 }, -- something big breaks loose
	Crash = { Clips = BIG_CRASHES, Volume = 1.4, PitchMin = 0.7, PitchMax = 0.9, MinInterval = 0.3, Range = 280 }, -- and hits the ground
	MammothRoar = { Clips = { { Id = 9114300941 } }, Volume = 1.6, PitchMin = 0.62, PitchMax = 0.68, MinInterval = 1 }, -- the giants of Zone 1
	BearRoar = { Clips = { { Id = 9116302511 }, { Id = 9125629454 } }, Volume = 1.6, PitchMin = 0.6, PitchMax = 0.66, MinInterval = 1 },
	GiantStep = { Clips = BIG_CRASHES, Volume = 0.5, PitchMin = 0.55, PitchMax = 0.65, MinInterval = 0.14, Range = 240 },
	Rumble = { Clips = { { Id = 9113220683 } }, Volume = 1.5, PitchMin = 0.8, PitchMax = 0.9, MinInterval = 2 }, -- the whole structure shakes
	Wave = { Clips = { { Id = 9120610532, From = 0.15 } }, Volume = 1, PitchMin = 0.8, PitchMax = 0.9, MinInterval = 2 }, -- meltwater rolls over you
	Geyser = { Clips = { { Id = 9120610532, From = 0.15 } }, Volume = 0.6, PitchMin = 1, PitchMax = 1.2, MinInterval = 3, Range = 110 }, -- it erupts
	Warning = { Clips = ICE_CRACKS, Volume = 0.8, PitchMin = 1, PitchMax = 1.2, MinInterval = 0.8, Range = 110 }, -- an icicle is about to fall

	Thunder = { -- far away over the lake: whole rolls, from their start until they have died away (very quiet recordings)
		Clips = { { Id = 9120018411, From = 13, To = 38 }, { Id = 9120018421, From = 7, To = 32 }, { Id = 9120018627, From = 13, To = 38 } },
		Volume = 3, PitchMin = 0.85, PitchMax = 1, MinInterval = 14, Fade = { In = 0.8, Out = 11 },
	},
	FireLight = { Clips = { { Id = 9114446277, From = 0.15, To = 0.9 } }, Volume = 0.3, PitchMin = 0.55, PitchMax = 0.7, MinInterval = 0.2, Range = 70 }, -- an old torch flares up

	-- Tools
	AxeSwing = { Clips = { { Id = 9114446277, From = 0.15, To = 0.7 } }, Volume = 0.4, PitchMin = 1.25, PitchMax = 1.45, MinInterval = 0.15, Range = 60 }, -- a fiery swish
	AxeHit = { Clips = { { Id = 9113216700, To = 1.1 }, { Id = 9125366799, To = 1.1 } }, Volume = 0.65, PitchMin = 1.05, PitchMax = 1.25, MinInterval = 0.1, Range = 110 },
	AxeCatch = { Clips = { { Id = 9120388507, To = 0.5 }, { Id = 9120388733, To = 0.5 } }, Volume = 0.3, PitchMin = 1.2, PitchMax = 1.4, MinInterval = 0.2, Range = 40 }, -- back in the hand
	LavaShot = { Clips = { { Id = 9114446277, From = 0.15, To = 0.9 } }, Volume = 0.9, PitchMin = 0.8, PitchMax = 0.95, MinInterval = 0.1, Range = 80 },
	Muzzle = { Clips = { { Id = 9117985933, From = 0.15, To = 1 }, { Id = 9117986652, From = 0.15, To = 1 } }, Volume = 0.85, PitchMin = 0.62, PitchMax = 0.72, MinInterval = 0.1, Range = 110 }, -- the deep thump of a heavy shot
	PlasmaBolt = { Clips = { { Id = 9117405979 }, { Id = 9117406165 } }, Volume = 0.7, PitchMin = 0.8, PitchMax = 1, MinInterval = 0.1, Range = 90 },
	Blast = { -- lava and thermite
		Clips = { { Id = 9117985933, From = 0.15, To = 1.4 }, { Id = 9117986652, From = 0.15 } },
		Volume = 0.8, PitchMin = 0.7, PitchMax = 0.9, MinInterval = 0.15, Range = 160,
	},

	Vent = { Clips = { { Id = 9120610532, From = 0.15, To = 2.4 } }, Volume = 0.45, PitchMin = 1.7, PitchMax = 1.9, MinInterval = 0.5, Range = 60 }, -- too hot: steam comes out
	CometLaunch = { Clips = { { Id = 9114446277, From = 0.15, To = 0.9 } }, Volume = 0.5, PitchMin = 0.95, PitchMax = 1.1, MinInterval = 0.1, Range = 80 },
	OrbCharged = { Clips = { { Id = 9114446277, From = 0.15, To = 1.2 } }, Volume = 0.55, PitchMin = 1.45, PitchMax = 1.55, MinInterval = 0.3, Range = 80 },
	CometBurst = { Clips = { { Id = 9113216700, To = 1.4 }, { Id = 9125366799, To = 1.4 } }, Volume = 0.8, PitchMin = 0.75, PitchMax = 0.9, MinInterval = 0.1, Range = 140 },
	RocketLaunch = { Clips = { { Id = 9114446277, From = 0.15, To = 0.9 } }, Volume = 0.7, PitchMin = 1.45, PitchMax = 1.65, MinInterval = 0.1, Range = 90 },
	RocketBurst = { Clips = { { Id = 9117985933, From = 0.15, To = 1.4 }, { Id = 9117986652, From = 0.15 } }, Volume = 0.6, PitchMin = 1.25, PitchMax = 1.4, MinInterval = 0.1, Range = 160 },
	SparkPop = { Clips = { { Id = 9117985933, From = 0.15, To = 0.9 } }, Volume = 0.32, PitchMin = 1.6, PitchMax = 2, MinInterval = 0.04, Range = 130, Voices = 4 },
	SparkCrackle = { Clips = { { Id = 9116275998, To = 0.6 } }, Volume = 0.25, PitchMin = 1.3, PitchMax = 1.7, MinInterval = 0.05, Range = 110, Voices = 3 },
	Zap = { Clips = { { Id = 9116275998 } }, Volume = 0.6, PitchMin = 0.9, PitchMax = 1.05, MinInterval = 0.1, Range = 130 },
	ZapJump = { Clips = { { Id = 9116275998, To = 0.7 } }, Volume = 0.3, PitchMin = 1.15, PitchMax = 1.4, MinInterval = 0.04, Range = 110, Voices = 4 },
	SunCall = { Clips = { { Id = 9114446277, From = 0.15 } }, Volume = 0.6, PitchMin = 0.5, PitchMax = 0.55, MinInterval = 0.3, Range = 160 },

	-- Rewards and messages
	Pickup = { Clips = { { Id = 9126073001 } }, Volume = 0.8, PitchMin = 0.95, PitchMax = 1.3, MinInterval = 0.09, Voices = 4 }, -- shards reach your backpack
	Sell = { Clips = { { Id = 9113728639, To = 1.4 } }, Volume = 0.45, PitchMin = 1, PitchMax = 1, MinInterval = 0.4 }, -- sold at a deposit
	UiClick = { Clips = { { Id = 9119717529 } }, Volume = 0.25, PitchMin = 0.96, PitchMax = 1.04, MinInterval = 0.05 }, -- any button
	Notice = { Clips = { { Id = 9126073318 } }, Volume = 1, PitchMin = 0.8, PitchMax = 0.8, MinInterval = 0.5 }, -- banners and announcements
	Hatch = { Clips = { { Id = 9119447936, From = 0.35, To = 3 } }, Volume = 2.5, PitchMin = 1, PitchMax = 1, MinInterval = 0.5 }, -- a pet hatches
	EventStart = { Clips = { { Id = 9119077201 } }, Volume = 0.35, PitchMin = 0.9, PitchMax = 0.9, MinInterval = 1 }, -- a ship's horn
} :: { [string]: Sfx }

-- What a tool sounds like while it is on, by tool id. The part From..To repeats. Weapons that fire something only have shots.
SoundConfig.ToolLoops = {
	Lighter = { Id = 9120192582, From = 1.8, To = 6, Volume = 2, Pitch = 1.1 },
	Blowtorch = { Id = 9114199884, From = 2.7, To = 5.7, Volume = 1.8, Pitch = 1 },
	Flamethrower = { Id = 9125934760, From = 1, To = 4.4, Volume = 1.8, Pitch = 1 },
	SolarLens = { Id = 9114245635, From = 0.4, To = 7, Volume = 0.3, Pitch = 1.3 }, -- while its comet is out
} :: { [string]: Loop }

SoundConfig.LoopFade = 12 -- how fast a tool's sound comes and goes (higher = quicker)
SoundConfig.LoopRange = 60 -- studs: how far away other players' tools can be heard
SoundConfig.NearRange = 10 -- studs: full volume up to here
SoundConfig.IntervalJitter = 0.35 -- share by which MinInterval varies, so nothing sounds like a machine

-- Zone music, by zone id. Missing or empty = silence in that zone.
SoundConfig.Music = {
	[1] = { Id = "", Volume = 0.5 },
	[2] = { Id = "", Volume = 0.5 },
	[3] = { Id = "", Volume = 0.5 },
	[4] = { Id = "", Volume = 0.5 },
	[5] = { Id = "", Volume = 0.5 },
} :: { [number]: Track }

SoundConfig.MusicFadeSeconds = 3
SoundConfig.ZoneCheckSeconds = 2
SoundConfig.BreakHearDistance = 25 -- a block that vanishes this close counts as broken (streaming removes far ones too)
SoundConfig.HearDistance = 60 -- melt sounds from other players' blocks are heard within this many studs

return SoundConfig
