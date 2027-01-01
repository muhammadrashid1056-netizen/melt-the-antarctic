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
	Loop: boolean?, -- goes on until it is stopped (SoundController.Bed)
	Tone: { Low: number, Mid: number, High: number, From: number, To: number }?, -- only with Loop. Decibels below, between and above two pitches (Hz)
	Fade: { In: number, Out: number }?, -- seconds; for long sounds: they swell, die away, and are never cut off by the next one
}

export type Loop = { Id: number, From: number, To: number, Volume: number, Pitch: number, Rise: number? } -- Rise: how much higher it gets as it is charged (1 = twice as high)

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
	-- The opening, aboard the Kettle
	Heartbeat = { Clips = { { Id = 9043365842, To = 14 } }, Volume = 1.3, PitchMin = 0.8, PitchMax = 0.8, MinInterval = 1 },
	KettleBow = { Clips = { { Id = 9112750614 } }, Volume = 0.55, PitchMin = 0.95, PitchMax = 0.95, MinInterval = 1, Loop = true }, -- the bow in the water, and her engine
	SeaSwell = { Clips = { { Id = 9126201576, From = 0.5, To = 9 } }, Volume = 1.6, PitchMin = 0.85, PitchMax = 0.85, MinInterval = 1, Loop = true }, -- long waves roll by
	SeaWind = { Clips = { { Id = 4175285709 } }, Volume = 0.8, PitchMin = 0.9, PitchMax = 0.9, MinInterval = 1, Loop = true },
	DeepRumble = { Clips = { { Id = 9112775910 } }, Volume = 0.6, PitchMin = 0.9, PitchMax = 0.9, MinInterval = 1, Loop = true }, -- under everything, from the first fog on
	-- The sea gets unstable. A deep rumble cannot be heard on laptops and phones: this one is played higher, and lifted where those are loud.
	SeaRumble = { Clips = { { Id = 9117899280, From = 1 } }, Volume = 1.5, PitchMin = 1.2, PitchMax = 1.2, MinInterval = 1, Loop = true, Tone = { Low = -3, Mid = 8, High = -9, From = 130, To = 700 } },
	WaveDeep = { Clips = { { Id = 9112823563, From = 1 } }, Volume = 1.3, PitchMin = 0.85, PitchMax = 0.85, MinInterval = 1, Loop = true, Tone = { Low = -2, Mid = 6, High = -6, From = 120, To = 600 } }, -- the great wave: its weight
	WaveRoar = { Clips = { { Id = 9120549896, From = 1 } }, Volume = 2.4, PitchMin = 0.62, PitchMax = 0.62, MinInterval = 1, Loop = true }, -- its water, like a great fall
	WaveFlood = { Clips = { { Id = 9114492901, From = 2, To = 50 } }, Volume = 1.5, PitchMin = 0.8, PitchMax = 0.8, MinInterval = 1, Loop = true }, -- and its crest, breaking
	HullWave = { Clips = { { Id = 9120610532, From = 0.15 } }, Volume = 0.85, PitchMin = 0.85, PitchMax = 0.95, MinInterval = 1 }, -- a sea breaks against the ship
	-- The blow, all at once at the cut: a boom that rolls on into the black, a hard crack, a blast and the water.
	BlowBoom = { Clips = { { Id = 1845133529, From = 0.1 } }, Volume = 2.4, PitchMin = 1.15, PitchMax = 1.15, MinInterval = 1 },
	BlowCrack = { Clips = { { Id = 9113216700, From = 0.08 } }, Volume = 2.4, PitchMin = 0.72, PitchMax = 0.72, MinInterval = 1 },
	BlowBlast = { Clips = { { Id = 9114362135, From = 0.58 } }, Volume = 2, PitchMin = 0.85, PitchMax = 0.85, MinInterval = 1 },
	WaveHit = { Clips = { { Id = 9120607089, From = 0.36 } }, Volume = 1.3, PitchMin = 0.7, PitchMax = 0.7, MinInterval = 1 },
	Underwater = { Clips = { { Id = 9112889917, From = 1 } }, Volume = 0.7, PitchMin = 0.9, PitchMax = 0.9, MinInterval = 1, Loop = true }, -- under the sea
	UnderBurst = { Clips = { { Id = 9125558770 } }, Volume = 0.8, PitchMin = 0.6, PitchMax = 0.75, MinInterval = 0.5 }, -- you thrash about in it
	-- Washed ashore
	ShoreSwell = { Clips = { { Id = 9126201576, From = 0.5, To = 9 } }, Volume = 0.55, PitchMin = 0.95, PitchMax = 0.95, MinInterval = 1, Loop = true },
	ShoreWind = { Clips = { { Id = 4175285709 } }, Volume = 0.3, PitchMin = 0.85, PitchMax = 0.85, MinInterval = 1, Loop = true },
	RadioStatic = { Clips = { { Id = 9113733528, From = 1.5, To = 5 } }, Volume = 0.3, PitchMin = 1.15, PitchMax = 1.15, MinInterval = 1, Loop = true },
	RadioGrip = { Clips = { { Id = 9120388507, To = 0.5 } }, Volume = 0.4, PitchMin = 0.8, PitchMax = 0.9, MinInterval = 0.5 }, -- you take it out of the snow
	PipChirp = { Clips = { { Id = 9117236949, To = 0.9 } }, Volume = 0.55, PitchMin = 0.72, PitchMax = 0.82, MinInterval = 0.4 }, -- Pip
	PipPeck = { Clips = { { Id = 9120388507, To = 0.14 } }, Volume = 0.45, PitchMin = 1.5, PitchMax = 1.7, MinInterval = 0.1 },
	PipStep = { Clips = { { Id = 9119316609, To = 0.3 } }, Volume = 0.12, PitchMin = 1.8, PitchMax = 2.1, MinInterval = 0.1 }, -- small feet in the snow
	PipPush = { Clips = { { Id = 9119316609, To = 0.7 } }, Volume = 0.35, PitchMin = 1.1, PitchMax = 1.25, MinInterval = 0.3 }, -- the radio slides
	MammothRoar = { Clips = { { Id = 9114300941 } }, Volume = 1.6, PitchMin = 0.62, PitchMax = 0.68, MinInterval = 1 }, -- the giants of Zone 1
	-- Between the giants (scene C3)
	GiantHeart = { Clips = { { Id = 9043365842, To = 14 } }, Volume = 1.5, PitchMin = 0.56, PitchMax = 0.56, MinInterval = 1 }, -- slow and deep
	ColdBreath = { Clips = { { Id = 4175285709, To = 5 } }, Volume = 0.35, PitchMin = 1.5, PitchMax = 1.5, MinInterval = 1, Fade = { In = 0.8, Out = 1.2 } }, -- something moves in the ice
	SnowStep = { Clips = { { Id = 9119316609, To = 0.4 } }, Volume = 0.3, PitchMin = 0.72, PitchMax = 0.85, MinInterval = 0.2 }, -- your own steps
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
	-- The Lava Cannon: a wet glug, and it lands with a heavy splat.
	LavaShot = { Clips = { { Id = 9125498766, From = 0.18, To = 0.85 } }, Volume = 3, PitchMin = 0.5, PitchMax = 0.6, MinInterval = 0.1, Range = 100 },
	LavaThump = { Clips = { { Id = 9116973348 } }, Volume = 0.5, PitchMin = 0.42, PitchMax = 0.5, MinInterval = 0.1, Range = 110 },
	LavaSplat = { Clips = { { Id = 9125702803 }, { Id = 9125702439 }, { Id = 9125703168 }, { Id = 9125703162 } }, Volume = 2.6, PitchMin = 0.42, PitchMax = 0.55, MinInterval = 0.1, Range = 160, Voices = 4 },
	RocketThump = { Clips = { { Id = 9116973350 }, { Id = 9116973593 }, { Id = 9116973348 } }, Volume = 0.75, PitchMin = 0.68, PitchMax = 0.78, MinInterval = 0.1, Range = 130 }, -- a rocket leaves its tube, like a mortar
	-- The Plasma Drill: while it is charged and flies it whines (ToolLoops). A clank when it is ready, a crackling whoosh when it leaves.
	DrillReady = { Clips = { { Id = 9114583506, From = 1.95, To = 2.7 } }, Volume = 0.6, PitchMin = 1.1, PitchMax = 1.2, MinInterval = 0.3, Range = 60 },
	DrillLaunch = { Clips = { { Id = 9114157695, From = 0.2, To = 1.1 }, { Id = 9114156616, To = 0.9 } }, Volume = 1.7, PitchMin = 0.6, PitchMax = 0.7, MinInterval = 0.1, Range = 110 },
	PlasmaGrow = { Clips = { { Id = 9117405979 }, { Id = 9117406165 } }, Volume = 0.9, PitchMin = 0.45, PitchMax = 0.52, MinInterval = 0.2, Range = 160 }, -- the drill swells up
	Blast = { -- lava and thermite
		Clips = { { Id = 9117985933, From = 0.15, To = 1.4 }, { Id = 9117986652, From = 0.15 } },
		Volume = 0.8, PitchMin = 0.7, PitchMax = 0.9, MinInterval = 0.15, Range = 160,
	},

	Vent = { Clips = { { Id = 9120610532, From = 0.15, To = 2.4 } }, Volume = 0.45, PitchMin = 1.7, PitchMax = 1.9, MinInterval = 0.5, Range = 60 }, -- too hot: steam comes out
	CometLaunch = { Clips = { { Id = 9114446277, From = 0.15, To = 0.9 } }, Volume = 0.5, PitchMin = 0.95, PitchMax = 1.1, MinInterval = 0.1, Range = 80 },
	OrbCharged = { Clips = { { Id = 9114446277, From = 0.15, To = 1.2 } }, Volume = 0.55, PitchMin = 1.45, PitchMax = 1.55, MinInterval = 0.3, Range = 80 },
	CometBurst = { Clips = { { Id = 9113216700, To = 1.4 }, { Id = 9125366799, To = 1.4 } }, Volume = 0.8, PitchMin = 0.75, PitchMax = 0.9, MinInterval = 0.1, Range = 140 },
	RocketLaunch = { Clips = { { Id = 9125648149, From = 0.07 } }, Volume = 0.9, PitchMin = 0.95, PitchMax = 1.1, MinInterval = 0.1, Range = 90 }, -- and it whistles away
	RocketBurst = { Clips = { { Id = 9116973611 }, { Id = 9116973607 } }, Volume = 0.55, PitchMin = 0.95, PitchMax = 1.1, MinInterval = 0.1, Range = 190 },
	SparkPop = { Clips = { { Id = 9116973350, To = 0.4 }, { Id = 9116973593, To = 0.4 } }, Volume = 0.2, PitchMin = 1.5, PitchMax = 2, MinInterval = 0.05, Range = 160, Voices = 5 },
	SparkCrackle = { Clips = { { Id = 9114447505, From = 0.4, To = 1.6 }, { Id = 9114447275, From = 0.35, To = 1.5 }, { Id = 9114447277, From = 0.45, To = 1.5 } }, Volume = 0.9, PitchMin = 0.95, PitchMax = 1.15, MinInterval = 0.25, Range = 170, Voices = 3 }, -- real fireworks
	-- Hands at work, and hot metal that cools down.
	RocketGrab = { Clips = { { Id = 9116974047, To = 0.4 } }, Volume = 0.4, PitchMin = 1.1, PitchMax = 1.25, MinInterval = 0.2, Range = 30 },
	RocketLoad = { Clips = { { Id = 9116973855, From = 0.83 }, { Id = 9116974047, From = 0.57 } }, Volume = 0.6, PitchMin = 0.95, PitchMax = 1.05, MinInterval = 0.2, Range = 40 },
	CellOut = { Clips = { { Id = 9116738000, From = 0.1 } }, Volume = 1.1, PitchMin = 1.05, PitchMax = 1.15, MinInterval = 0.2, Range = 30 },
	CellIn = { Clips = { { Id = 9116738317, From = 0.08, To = 0.7 } }, Volume = 0.8, PitchMin = 0.85, PitchMax = 0.95, MinInterval = 0.2, Range = 40 },
	CoolHiss = { Clips = { { Id = 9119625292 }, { Id = 9119623306 } }, Volume = 0.12, PitchMin = 1.4, PitchMax = 1.6, MinInterval = 1, Range = 30 },
	Zap = { Clips = { { Id = 9116275998 } }, Volume = 0.6, PitchMin = 0.9, PitchMax = 1.05, MinInterval = 0.1, Range = 130 },
	ZapJump = { Clips = { { Id = 9116275998, To = 0.7 } }, Volume = 0.3, PitchMin = 1.15, PitchMax = 1.4, MinInterval = 0.04, Range = 110, Voices = 4 },
	RingZap = { Clips = { { Id = 9116275998 } }, Volume = 0.34, PitchMin = 1, PitchMax = 1.2, MinInterval = 0.1, Range = 120 },
	StaffStomp = { Clips = BIG_CRASHES, Volume = 0.75, PitchMin = 0.8, PitchMax = 0.88, MinInterval = 0.2, Range = 120 }, -- the staff strikes the ground
	StaffRise = { Clips = { { Id = 9114446277, From = 0.15, To = 0.7 } }, Volume = 0.6, PitchMin = 0.72, PitchMax = 0.8, MinInterval = 0.3, Range = 80 }, -- up you go
	StarLand = { Clips = { { Id = 9113220683 } }, Volume = 1.3, PitchMin = 0.72, PitchMax = 0.8, MinInterval = 0.3, Range = 420 },
	StarsMeet = { Clips = { { Id = 9114446277, From = 0.15 } }, Volume = 0.9, PitchMin = 0.8, PitchMax = 0.86, MinInterval = 0.2, Range = 420 }, -- two stars become one
	SunCall = { Clips = { { Id = 9114446277, From = 0.15 } }, Volume = 0.7, PitchMin = 0.5, PitchMax = 0.55, MinInterval = 0.3, Range = 420 },

	-- The voices of the story: one blip for each word (StoryConfig.Speakers)
	VoiceHum = { Clips = { { Id = 9114621053, From = 0.7, To = 0.85 }, { Id = 9114621053, From = 1.7, To = 1.85 } }, Volume = 0.9, PitchMin = 0.36, PitchMax = 0.42, MinInterval = 0.1, Voices = 4 }, -- Borrin
	VoiceChirp = { Clips = { { Id = 9126073001, From = 0.1, To = 0.3 } }, Volume = 0.8, PitchMin = 1.75, PitchMax = 2.1, MinInterval = 0.08, Voices = 4 }, -- Ysolde
	VoiceRadio = { Clips = { { Id = 9113733528, From = 1.5, To = 1.62 }, { Id = 9113733528, From = 3.4, To = 3.52 }, { Id = 9113733528, From = 4.45, To = 4.57 }, { Id = 9113733528, From = 4.8, To = 4.92 } }, Volume = 0.6, PitchMin = 1.05, PitchMax = 1.25, MinInterval = 0.08 }, -- Juno
	VoiceChime = { Clips = { { Id = 9114369623, From = 1.2, To = 1.5 }, { Id = 9114369623, From = 2.6, To = 2.9 } }, Volume = 0.9, PitchMin = 0.55, PitchMax = 0.65, MinInterval = 0.12, Voices = 4 }, -- the Rime
	VoiceBell = { Clips = { { Id = 9126073318, From = 0.16, To = 0.7 } }, Volume = 0.6, PitchMin = 1.1, PitchMax = 1.2, MinInterval = 0.16, Voices = 5 }, -- Aurelia

	-- Rewards and messages
	Pickup = { Clips = { { Id = 9126073001 } }, Volume = 0.8, PitchMin = 0.95, PitchMax = 1.3, MinInterval = 0.09, Voices = 4 }, -- shards reach your backpack
	Sell = { Clips = { { Id = 9113728639, To = 1.4 } }, Volume = 0.45, PitchMin = 1, PitchMax = 1, MinInterval = 0.4 }, -- sold at a deposit
	UiClick = { Clips = { { Id = 9119717529 } }, Volume = 0.25, PitchMin = 0.96, PitchMax = 1.04, MinInterval = 0.05 }, -- any button
	Notice = { Clips = { { Id = 9126073318 } }, Volume = 1, PitchMin = 0.8, PitchMax = 0.8, MinInterval = 0.5 }, -- banners and announcements
	Hatch = { Clips = { { Id = 9119447936, From = 0.35, To = 3 } }, Volume = 2.5, PitchMin = 1, PitchMax = 1, MinInterval = 0.5 }, -- a pet hatches
	EventStart = { Clips = { { Id = 9119077201 } }, Volume = 0.35, PitchMin = 0.9, PitchMax = 0.9, MinInterval = 1 }, -- a ship's horn
} :: { [string]: Sfx }

-- What a tool sounds like while it is on, by tool id. The part From..To repeats. The drill whines while it is charged, and as it flies (DrillFlight).
SoundConfig.ToolLoops = {
	Lighter = { Id = 9120192582, From = 1.8, To = 6, Volume = 2, Pitch = 1.1 },
	Blowtorch = { Id = 9114199884, From = 2.7, To = 5.7, Volume = 1.8, Pitch = 1 },
	Flamethrower = { Id = 9125934760, From = 1, To = 4.4, Volume = 1.8, Pitch = 1 },
	SolarLens = { Id = 9114245635, From = 0.4, To = 7, Volume = 0.3, Pitch = 1.3 }, -- while its comet is out
	PlasmaDrill = { Id = 9114243723, From = 0.9, To = 3.6, Volume = 0.55, Pitch = 0.5, Rise = 1.5 },
	DrillFlight = { Id = 9114243723, From = 0.9, To = 3.6, Volume = 0.6, Pitch = 0.42, Rise = 1.3 },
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
