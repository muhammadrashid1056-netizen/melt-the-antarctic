--!strict
-- The story as data: every scene of docs/STORY.md (locked: change a line only with the owner's OK, in both places). StoryService
-- decides when a scene plays, CutscenePlayer (S0b) shows it. The boss fights, radio lines and whispers are not in here.
--
-- A scene is a list of shots. A shot has the camera marker "<scene>_<number>" in Workspace.StoryMarkers (GetMarker), and lines.
-- A marker is an invisible part that looks where the camera looks (its front). With a second one, "<scene>_<number>_End", the camera
-- moves there during the shot. Attributes of a marker: Lens (field of view, degrees), Glide (seconds the camera takes to come over
-- from the shot before; without it the picture cuts). A shot without a marker keeps the view it finds.
-- Where the two paths differ, a scene has Versions, or a shot or line has Only. "Ally" is the giant the party freed, "Other" the
-- other leader. <i> marks a stressed word.

local BeastConfig = require(script.Parent.BeastConfig)
local EmberConfig = require(script.Parent.EmberConfig)
local GiantsConfig = require(script.Parent.GiantsConfig)
local KettleConfig = require(script.Parent.KettleConfig)

export type Giant = "Borrin" | "Ysolde"
export type Speaker = { Name: string, Color: Color3, Blip: string } -- Blip: the sound of a word (SoundConfig.Sfx)
export type Line = {
	Who: string, -- a Speakers id, or "Ally" / "Other"
	Text: string,
	As: string?, -- the Rime borrows a voice: "Ally", "Juno" or "You"
	Tone: string?, -- how it is said
	Beat: boolean?, -- a short pause after it
	At: number?, -- seconds into the shot; left out: after the line before it. The shot does not wait for a line with At ...
	Lasts: number?, -- ... which may stay for so many seconds only
	When: string?, -- in a playable scene: where the player has to be
	Only: Giant?,
}
export type Shot = {
	Note: string, -- what we see, in short; STORY.md has it in full
	Id: string?, -- for a scene with a Stage: which of its pictures
	Later: boolean?, -- not built yet: left out
	Seconds: number?, -- at least this long; left out: worked out by GetTimings
	Lines: { Line }?,
	Screen: string?, -- text on the screen
	Card: { Tool: string?, Title: string, Text: string, Aside: boolean? }?, -- an item or name card; Aside: on the left, clear of your hand
	InPerson: boolean?, -- Juno stands there, although the scene has her on the radio
	Board: boolean?, -- the server takes the player to the Scene's Deck or Spots now
	Loosen: number?, -- so many seconds before the end the server lets go of the player, who can't walk yet: the jolt is out of sight
	Free: boolean?, -- the player looks, walks and melts themself; without it the scene has the camera
	Wait: string?, -- the scene goes on only when its Stage says this has happened (IsReady) ...
	WaitMost: number?, -- ... or after this many seconds more
	Ask: string?, -- a button with these words: the scene goes on when it is pressed (or the mouse, or A), or after WaitMost
	Only: Giant?,
}
-- What starts a scene. It plays once per expedition.
--   Join      a player who hasn't seen it is in the game      Zone      ... enters zone Zone
--   Near      ... is within Radius of Place, or of the part Marker in Workspace.StoryMarkers
--   Percent   zone Zone is Percent melted                     Thawed    zone Zone is finished
--   Freed     the first giant breaks free (FinaleService calls StoryService.Free)                     After     scene Scene is over
--   Manual    another service calls StoryService.Fire
export type Trigger =
	{ Kind: "Manual" }
	| { Kind: "Join" }
	| { Kind: "Freed" }
	| { Kind: "After", Scene: string }
	| { Kind: "Zone", Zone: number }
	| { Kind: "Thawed", Zone: number }
	| { Kind: "Percent", Zone: number, Percent: number }
	| { Kind: "Near", Place: Vector3?, Marker: string?, Radius: number, Frozen: boolean? } -- Frozen: only while both giants are in their ice
export type Scene = {
	Id: string,
	Title: string,
	Ready: boolean, -- false until the scene is built: it never starts by itself, and nobody's save says they saw it
	Trigger: Trigger,
	Length: number, -- seconds it should take
	Playable: boolean?, -- the player walks about: it ends when the client says so, at the latest after Limit
	Limit: number?,
	Deck: { Vector3 }?, -- where the players stand in it, in order; they are brought back afterwards
	Spots: { Vector3 }?, -- where the players stand from then on, in order: the server takes them there at a shot with Board
	Place: string?, -- "Lobby": not for the Game place
	Radio: boolean?, -- Juno is on the radio
	Stage: string?, -- a set of its own moves the camera, not the markers (CutscenePlayer.Stages)
	Follow: boolean?, -- the next scene comes straight after it: the screen stays black for it (FollowSeconds)
	Load: { Vector3 }?, -- places to load before the camera is there
	SkipAfter: number?, -- seconds before it can be skipped the first time
	Relic: string?, -- the tool everyone in the scene gets
	Shots: { Shot }?,
	Versions: { [Giant]: { Shot } }?,
}

local StoryConfig = {}

StoryConfig.CheckSeconds = 0.5 -- how often StoryService looks at the triggers
StoryConfig.GapSeconds = 12 -- the least time to play between a scene and one that starts at a place (Near)
StoryConfig.SpotsReach = 150 -- studs: players further than this from their spot (Scene.Spots) stay where they are
StoryConfig.Grace = 12 -- seconds after a scene should be over that the others wait for a player who says nothing
StoryConfig.WordsPerLine = 15 -- longer lines are shown in pieces
StoryConfig.LineSeconds = 2.5 -- a line stays this long ...
StoryConfig.LetterSeconds = 0.05 -- ... and this much longer for each letter
StoryConfig.BeatSeconds = 0.8
StoryConfig.ShotSeconds = 2.5 -- the shortest shot
StoryConfig.TypeSeconds = 0.03 -- for each letter that appears
StoryConfig.CurtainSeconds = 20 -- the longest a player looks at black while joining (CutscenePlayer.LowerCurtain)
StoryConfig.HoldLookSeconds = 0.25 -- the view stays put this long when a scene gives the camera to the player
StoryConfig.DriftSeconds = 0.25 -- how slowly the view then comes from where the scene had it to the player's own eyes ...
StoryConfig.DriftMost = 4 -- ... unless it is further than this
StoryConfig.DriftLeast = 0.03 -- (a smaller step than this can't be seen)
StoryConfig.FirstSteps = 0.7 -- and the time from standing to full speed, for a player who already holds a key
StoryConfig.FadeSeconds = 0.4 -- to black and back, before and after a scene
StoryConfig.FollowSeconds = 1.6 -- the longest that black lasts between two scenes
-- While a scene plays, what comes after it is loaded (LoadAheadConfig has the rule), so a scene finds its things ready and starts at
-- once. Only if something is still missing it stays black for a moment (CutscenePlayer, stepLoading).
StoryConfig.LoadLeast = 0.25 -- seconds to look at the scene's views once, behind the black
StoryConfig.LoadMost = 5 -- the longest it waits: then it starts with what there is
StoryConfig.LoadHint = 2.5 -- after this long the player is told that it loads
StoryConfig.LoadFrames = 3 -- how long it looks at each view
StoryConfig.HoldSeconds = 0.8 -- how long the skip button is held
StoryConfig.LongScreen = 30 -- letters: a longer text on the screen is smaller and stands lower
StoryConfig.CardSeconds = 5 -- an item card stays at most this long
StoryConfig.Lens = 60 -- degrees, for a marker without its own
StoryConfig.Borrowed = Color3.fromRGB(214, 192, 255) -- the Rime's words in somebody else's voice: a faint violet
StoryConfig.StreamBeyond = 400 -- studs: places of a scene further away than this are loaded before the camera gets there
StoryConfig.MarkerFolder = "StoryMarkers"

StoryConfig.Giants = {
	Borrin = { Beast = BeastConfig.Beasts[1].Name, Other = "Ysolde" },
	Ysolde = { Beast = BeastConfig.Beasts[2].Name, Other = "Borrin" },
} :: { [Giant]: { Beast: string, Other: Giant } }
StoryConfig.DefaultGiant = "Borrin" :: Giant -- for a save from before the story

StoryConfig.Relics = { EmberAxe = true, SolarLens = true, StormRing = true, SunfallStaff = true } :: { [string]: boolean } -- tool ids; the Star Heart is SolarLens

StoryConfig.Speakers = {
	Juno = { Name = "JUNO", Color = Color3.fromRGB(255, 205, 130), Blip = "VoiceRadio" },
	Borrin = { Name = "BORRIN", Color = Color3.fromRGB(226, 178, 138), Blip = "VoiceHum" },
	Ysolde = { Name = "YSOLDE", Color = Color3.fromRGB(150, 220, 240), Blip = "VoiceChirp" },
	Rime = { Name = "THE RIME", Color = Color3.fromRGB(196, 160, 255), Blip = "VoiceChime" },
	Aurelia = { Name = "AURELIA", Color = Color3.fromRGB(255, 240, 200), Blip = "VoiceBell" },
	Fox = { Name = "MOTHER FOX", Color = Color3.fromRGB(255, 190, 150), Blip = "VoiceChirp" },
} :: { [string]: Speaker }

local giantsMiddle = BeastConfig.Beasts[1].Frozen.Position:Lerp(BeastConfig.Beasts[2].Frozen.Position, 0.5)

StoryConfig.Order = {} :: { string }
for number = 0, 23 do
	table.insert(StoryConfig.Order, `C{number}`)
end

StoryConfig.Scenes = {
	C0 = {
		Id = "C0", Title = "Later", Ready = false, Trigger = { Kind = "Join" }, Length = 90, Playable = true, Limit = 240, Place = "Lobby",
		Shots = {
			{ Note = "Black. A heartbeat." },
			{ Note = "A violet sky with a dark eye, over a mountain of ice." },
			{ Note = "You on the summit from behind, with a spear of white-gold light. Two armies far below." },
			{ Note = "You throw. The spear becomes a comet with wings of light." },
			{ Note = "It strikes the sky, lightning bursts across the dome. Hard cut to black on the impact." },
			{ Note = "Your breathing. A pit in the frozen lake, something huge under the ice, a dark orb pulsing in your hand. Radio static." },
			{ Note = "The dark eye glows and hums. You dig, violet stars burst overhead.", Screen = "Melt down! Take cover." },
			{ Note = "An abyssal sphere rises, wrapped in dark violet ice. About 15 seconds of melting.", Screen = "Melt its armour." },
			{ Note = "A figure climbs out of the trench: you.", Lines = { { Who = "Rime", As = "You", Tone = "smiling", Text = "You chose this." } } },
			{ Note = "It steps closer. Frost races up your arm, your melting sputters out.", Lines = { { Who = "Rime", As = "You", Text = "And you'll choose it again. You always pick." } } },
			{ Note = "It touches your chest. The screen cracks white from the centre." },
			{ Note = "Black.", Screen = "Antarctica. Three days earlier." },
		},
	},
	-- The opening, all of it through your own eyes: a short filler flash-forward (C0 comes in its place), waking opposite Juno, a walk
	-- about the deck with the first melt, fog, the wave. The Kettle lies far out at sea (Workspace.KettleSea); KettleStage does the rest.
	-- Juno never turns to you. Pip comes out of the ice later (phase S0d).
	C1 = {
		Id = "C1", Title = "The Kettle", Ready = true, Trigger = { Kind = "Join" }, Length = 103, SkipAfter = 5, Stage = "Kettle", Follow = true,
		Playable = true, Limit = 220, Deck = KettleConfig.GetSpots(), Load = { KettleConfig.Heart },
		Shots = {
			{ Id = "Heart", Seconds = 2.4, Note = "Filler. Black. A heartbeat." },
			{ Id = "Giants", Seconds = 3.6, Note = "Filler. The two giants under a violet sky." },
			{ Id = "Spear", Seconds = 3.2, Note = "Filler. A spear of light climbs into the violet sky." },
			{ Id = "Strike", Seconds = 0.9, Note = "Filler. It strikes, lightning bursts across the sky. Hard cut to black." },
			{ Id = "Black", Seconds = 4.4, Board = true, Note = "Black.", Screen = "Antarctica. Three days earlier." },
			{ Id = "Wake", Seconds = 9.5, Loosen = 2.2, Note = "A ship's horn. You wake against the right rail at the front of the ship and stand up. Across the deck Juno leans on the other rail and looks out to sea.", Lines = {
				{ Who = "Juno", Text = "You were talking in your sleep.", Beat = true },
				{ Who = "Juno", Text = "Something about the sky." },
			} },
			{ Id = "Deck", Free = true, Note = "You can walk. Juno talks, always looking out to sea.", Screen = "Explore the deck.", Lines = {
				{ Who = "Juno", Text = "Satellites caught the ice moving last week. Not drifting. <i>Moving.</i>" },
				{ Who = "Juno", Text = "I'm not going to tell you what's down there. Mostly because I don't know.", Beat = true },
				{ Who = "Juno", Text = "So that's the job. We go ashore, you melt us a way in, and we find out." },
			} },
			{ Id = "Sample", Free = true, Wait = "Melting", WaitMost = 25, Note = "Up ahead by the rail: a crate stamped SAMPLE 7 with a cube of sea ice.", Screen = "Melt the ice sample.", Lines = {
				{ Who = "Juno", Text = "See that ice on the crate? Pulled it out of the water this morning." },
				{ Who = "Juno", Text = "Go on, try your lighter on it. Hold it, and mean it." },
			} },
			{ Id = "Rule", Free = true, Wait = "Melted", WaitMost = 4, Note = "While you melt, Juno walks up to the bow.", Lines = {
				{ Who = "Juno", Text = "Rule one of the Thaw Crew, recruit.", Beat = true },
				{ Who = "Juno", Text = "We melt to free things. Not to break them." },
				{ Who = "Juno", Text = "The sea's been strange all week. Too quiet." },
			} },
			{ Id = "Mist", Seconds = 3.4, Free = true, Note = "Fog. The far sea is gone already, the wind gets up, the deck trembles.", Lines = {
				{ Who = "Juno", Text = "Hang on. Where's this fog coming from?" },
			} },
			{ Id = "Fog", Seconds = 4.6, Free = true, Note = "It is all round. The wind howls, a sea breaks against the hull, the ship shakes, and far off something roars like water.", Lines = {
				{ Who = "Juno", Text = "Hold on to something!", At = 1.4 }, -- as the sea breaks against the ship
			} },
			{ Id = "NotFog", Seconds = 4.4, Note = "Your head turns to the bow and you step forward, in the fog. Juno at the bow. Something huge and dark behind the fog.", Lines = {
				{ Who = "Juno", Text = "...That's not fog.", At = 1.5 },
			} },
			{ Id = "Wall", Seconds = 3.6, Note = "In the fog: a wall of black water, rushing at the ship and curling over you.", Lines = {
				{ Who = "Juno", Text = "Recruit! Get down! Take cover!", At = 3.2, Lasts = 3 }, -- 3 seconds before the blow (the end of Hit)
			} },
			{ Id = "Hit", Seconds = 2.6, Note = "It knocks you down. You look up from the deck as it closes over you, and hold up your hand. Its top comes down on you: cut to black at the blow." },
			{ Id = "Under", Seconds = 7.5, Note = "A massive blow, two and a half seconds of black. Three short glimpses of the sea from below, black between them: crates, a barrel, rope and a lantern tumble round you, your hand reaches for the light, you sink. Black." },
		},
	},
	C2 = {
		Id = "C2", Title = "Washed Ashore", Ready = true, Trigger = { Kind = "After", Scene = "C1" }, Length = 72, Radio = true, Stage = "Ashore",
		Load = { Vector3.new(0, 20, 130) },
		Shots = {
			{ Id = "Wake", Seconds = 9.2, Note = "Black. Wind, water. Your eyes open on the sky: you lie on your back. Pip hops on your chest and pecks you awake, face to face. You hold up a hand, he jumps back. Something crackles." },
			{ Id = "Call", Seconds = 13.8, Note = "You look to your side: the ship's radio. You reach for it, too far. While you still stretch, Pip runs round your head to it; you see him behind it, let your arm sink, and he pushes it to you.", Lines = {
				{ Who = "Juno", Tone = "ragged", Text = "...anyone. This is Juno Hale of the Kettle. Is anyone receiving? Recruit?", Beat = true, At = 0.5 },
				{ Who = "Juno", Text = "...Please.", At = 6.9 },
			} },
			{ Id = "Grab", Seconds = 0.5, Ask = "Pick up the radio", WaitMost = 6, Note = "It waits for you, and so does Pip." },
			{ Id = "Take", Seconds = 3.4, Note = "You take it and roll on your back again." },
			{ Id = "Rise", Note = "You answer on your back. While she talks you slowly sit up and get to your feet; the sea comes into sight.", Lines = {
				{ Who = "Juno", Text = "Oh, you're alive. Oh, thank goodness.", Beat = true },
				{ Who = "Juno", Text = "I washed up somewhere... else. Rocks, snow, no Kettle. I think I'm on the other side of the bay. Maybe the other side of everything.", Lasts = 3.4 },
				{ Who = "Juno", Text = "I'm fine. I've got a flare gun, a blanket and one emergency biscuit. I'll find my way to you. Don't wait for me.", Lasts = 3.5 },
				{ Who = "Juno", Text = "Okay, recruit. New plan. You melt your way to whatever did that, and I'll walk until I find you. I'll ration the biscuit.", Lasts = 3.6 },
			} },
			{ Id = "Turn", Seconds = 5.8, Note = "You turn round: two giants in the ice, mid-roar, towering over the beach. Far behind them the glacier's glow pulses once. Pip runs ahead. (The violet flicker of the sky is out for now.)" },
			{ Id = "Title", Seconds = 5.4, Note = "Title card, over the giants. Nothing gets dark: Pip waits by the giants, and the game begins from this picture.", Screen = "MELT THE ANTARCTIC" },
			{ Id = "Go", Seconds = 0.5, Free = true, Note = "The camera is yours, without a cut." },
		},
	},
	C3 = {
		Id = "C3", Title = "Two Giants", Ready = true, Trigger = { Kind = "Near", Place = giantsMiddle, Radius = 66, Frozen = true }, Length = 11, Radio = true, Stage = "Giants",
		Spots = GiantsConfig.Spots,
		Shots = {
			{ Id = "Near", Seconds = 6.6, Board = true, Note = "From your own eyes, without a cut: you walk in between the giants and look up. Claw and tusk, an arm's length apart. Pip runs past you. Slow hearts.", Lines = {
				{ Who = "Juno", Text = "Recruit... those aren't statues. I'm reading heartbeats. Slow ones. They're asleep.", At = 0.6, Lasts = 5.9 },
			} },
			{ Id = "Choice", Seconds = 4, Note = "Both giants. You stand between them, and the game goes on from this picture.", Screen = "Free one giant. The first one freed chooses your path." },
			{ Id = "Go", Seconds = 0.5, Free = true, Note = "The camera is yours, without a cut." },
		},
	},
	C4 = {
		Id = "C4", Title = "The Ember Axe", Ready = true, Trigger = { Kind = "Freed" }, Length = 34, Relic = "EmberAxe", Stage = "Ember",
		Spots = EmberConfig.Spots, Load = { Vector3.new(0, 20, 130) },
		-- The finale of the giant waits while it talks: BeastConfig.TalkAt, EmberConfig. Both begin at the same moment.
		Versions = {
			Borrin = {
				{ Id = "Free", Seconds = 3.5, Board = true, Note = "The mammoth's ice bursts, and its steam rolls over you. Out of it: he shakes off the frost and calls out." },
				{ Id = "Other", Seconds = 4.4, Note = "You look round at the other giant: frost creeps up over it until it is white all over. Then yours runs right through it." },
				{ Id = "Talk", Note = "It comes back in a bow, glad to walk again, shakes itself, and lowers its great head to you.", Lines = {
					{ Who = "Borrin", Text = "A small warm thing. You broke a thousand years of winter... with a little flame.", Lasts = 4.2 },
					{ Who = "Borrin", Text = "I am Borrin, Tuskwarden of Frosthold. My people are still frozen beyond that wall, in the middle of a battle with the Bearclan. They took our home.", Lasts = 3.3 },
				} },
				{ Id = "Axe", Seconds = 4.8, Note = "It stamps its foot: the ice between the two places falls off the axe. You walk up to it, and your hand goes out.", Lines = {
					{ Who = "Borrin", Text = "The first Tuskwarden carried this. Take it.", Lasts = 3.4 },
				} },
				{ Id = "Take", Seconds = 3.4, Note = "You take it, lift it up before you and turn it in the light.", Card = { Tool = "EmberAxe", Title = "EMBER AXE", Text = "relic of the Tuskwarden", Aside = true }, Lines = {
					{ Who = "Borrin", Text = "Where we're going, the ice will not ask nicely.", At = 0.2, Lasts = 3.1 },
				} },
				{ Id = "Charge", Seconds = 6.4, Note = "It runs round right past you and through the wall. Behind it: the forest.", Lines = {
					{ Who = "Borrin", Text = "Frosthold. Help me take it back.", At = 3.2, Lasts = 2.9 },
				} },
				{ Id = "Go", Seconds = 0.5, Free = true, Note = "The camera is yours, without a cut." },
			},
			Ysolde = {
				{ Id = "Free", Seconds = 3.5, Board = true, Note = "The bear's ice bursts, and its steam rolls over you. Out of it: she lands on all fours and roars." },
				{ Id = "Other", Seconds = 4.4, Note = "You look round at the other giant: frost creeps up over it until it is white all over. Then yours runs right through it." },
				{ Id = "Talk", Note = "It comes back in a bow, glad to walk again, shakes itself, and lowers its great head to you.", Lines = {
					{ Who = "Ysolde", Text = "You're small. You're warm. And your timing is terrible.", Beat = true, Lasts = 3.2 },
					{ Who = "Ysolde", Text = "Good. I like terrible timing.", Lasts = 2.2 },
					{ Who = "Ysolde", Text = "I'm Ysolde of the White Pelt, captain of the Bearclan. The Tuskfolk have been marching on Frosthold for a thousand years. They're still marching. They're just frozen.", Lasts = 3.6 },
				} },
				{ Id = "Axe", Seconds = 4.8, Note = "It stamps its foot: the ice between the two places falls off the axe. You walk up to it, and your hand goes out.", Lines = {
					{ Who = "Ysolde", Text = "This axe has guarded Frosthold since before my grandmother's grandmother. It's warm. It always was.", Lasts = 4.3 },
				} },
				{ Id = "Take", Seconds = 3.4, Note = "You take it, lift it up before you and turn it in the light.", Card = { Tool = "EmberAxe", Title = "EMBER AXE", Text = "relic of the Bearclan", Aside = true }, Lines = {
					{ Who = "Ysolde", Text = "It wants a warm hand.", At = 0.2, Lasts = 3.1 },
				} },
				{ Id = "Charge", Seconds = 6.4, Note = "It runs round right past you and through the wall. Behind it: the forest.", Lines = {
					{ Who = "Ysolde", Text = "Frosthold. Help me hold it.", At = 3.2, Lasts = 2.9 },
				} },
				{ Id = "Go", Seconds = 0.5, Free = true, Note = "The camera is yours, without a cut." },
			},
		},
	},
	C5 = {
		Id = "C5", Title = "Frosthold", Ready = false, Trigger = { Kind = "Zone", Zone = 2 }, Length = 35, Radio = true,
		Shots = {
			{ Note = "Over the dark forest: the village of ice, the castle, the old battlefield frozen mid-charge.", Lines = {
				{ Who = "Juno", Text = "Recruit, I'm counting... a lot of heartbeats. That's not a village. That's a war someone pressed pause on." },
			} },
			{ Note = "Your ally stops at the village edge.", Lines = {
				{ Who = "Borrin", Only = "Borrin", Text = "The Bearclan sealed the village in ice the night the winter came. Break it open. Free my Tuskfolk. And the Star Heart, the warm heart of Frosthold, is in the throne room. They stole it from us. We take it back." },
				{ Who = "Ysolde", Only = "Ysolde", Text = "Every wall, every house, there's a bear frozen inside it. Cut them out. And the Star Heart, Frosthold's warm heart, is in the throne room. Get to it before the tusks do." },
			} },
			{ Note = "Pip looks at the castle, then at your ally, and doesn't move.", Lines = {
				{ Who = "Juno", Text = "Rule one, recruit.", Beat = true },
				{ Who = "Juno", Text = "Just... keep it in your pocket." },
			} },
		},
	},
	C6 = {
		Id = "C6", Title = "The Other Side", Ready = false, Trigger = { Kind = "Percent", Zone = 2, Percent = 50 }, Length = 20,
		Versions = {
			Borrin = {
				{ Note = "At the castle gate the ice cracks round Ysolde's face, half thawed.", Lines = {
					{ Who = "Ysolde", Text = "Stop! You don't know what's in that throne room. The Heart is the only thing keeping it—" },
				} },
				{ Note = "Borrin stamps. Fresh frost seals her mouth.", Lines = {
					{ Who = "Borrin", Tone = "gently, too gently", Text = "The Bearclan always had pretty words. Keep going, little one." },
				} },
			},
			Ysolde = {
				{ Note = "On the battlefield the ice cracks round Borrin's eye, half thawed.", Lines = {
					{ Who = "Borrin", Text = "Small one... the Heart must stay where it is. If it leaves its place, the cold that ended our world—" },
				} },
				{ Note = "Ysolde slams a paw into the ice beside him. Frost spreads over his face.", Lines = {
					{ Who = "Ysolde", Tone = "lightly, too lightly", Text = "He'd say anything to reach it first. Keep going." },
				} },
			},
		},
	},
	C7 = {
		Id = "C7", Title = "The Star Heart", Ready = false, Trigger = { Kind = "Thawed", Zone = 2 }, Length = 75, Radio = true, Relic = "SolarLens",
		Shots = {
			{ Note = "The throne room melts away. On a throne of ice floats a small dark sphere full of drifting light. A music box." },
			{ Note = "Your ally steps in behind you, voice warm.", Lines = {
				{ Who = "Ally", Text = "There. The heart of Frosthold. Go on, little warm one. You've earned it." },
			} },
			{ Note = "The Heart drifts into your hand. Hold on it for a second: something shifts inside, like an eye in deep water.", Card = { Tool = "SolarLens", Title = "STAR HEART", Text = "the heart of Frosthold" } },
			{ Note = "Every lantern goes out at once. The drifting stars fall like snow. The colour drains. Silence." },
			{ Note = "The soldiers stop and look up. The other leader, free now, staggers in.", Lines = {
				{ Who = "Ysolde", Only = "Borrin", Text = "No. No, no, no. The Heart was the <i>lock.</i> The Queen put it there so it could never wake. What have you done?" },
				{ Who = "Borrin", Only = "Ysolde", Text = "Child... the Heart was never treasure. It was a lock. Our Queen left it so the cold would sleep." },
			} },
			{ Note = "Your radio crackles, faint and far away.", Lines = {
				{ Who = "Juno", Text = "Recruit, the temperature where you are just dropped forty degrees. I ran the numbers. The cold isn't coming from the castle.", Beat = true },
				{ Who = "Juno", Text = "It's coming from your friend." },
			} },
			{ Note = "Close on your ally. The smile is too wide, frost pours from its eyes. From the second line on the voice is both giants' and neither's.", Lines = {
				{ Who = "Ally", Text = "Clever captain." },
				{ Who = "Ally", Tone = "both voices, and neither", Text = "Thank you, little warm one. Truly. You opened the door. You carried my key. You broke my lock." },
			} },
			{ Note = "It breathes out. Frost pins the other leader to the wall, frozen still but unhurt.", Lines = {
				{ Who = "Ally", Tone = "both voices, and neither", Text = "Ice keeps things, you know. Some it keeps safe. Some it keeps... in." },
			} },
			{ Note = "Static. Her radio is dead until Zone 4.", Lines = {
				{ Who = "Juno", Text = "Recruit, get out of there. Run—" },
			} },
			{ Note = "Your ally rears up, eyes burning pale blue. The back wall cracks from floor to ceiling. Pip honks, and you run." },
		},
	},
	C8 = {
		Id = "C8", Title = "Into the Old Wood", Ready = false, Trigger = { Kind = "After", Scene = "C7" }, Length = 25,
		Shots = {
			{ Note = "Out of the castle's back gate, Pip on your shoulder. Behind you the wall explodes: the possessed giant." },
			{ Note = "Between trunks as wide as houses. Frost races up the bark, frozen leaves shatter like glass." },
			{ Note = "You slide under a falling trunk, then leap a cracking root bridge in slow motion, the scarf streaming." },
			{ Note = "Silence. Nothing is following. The trees thin, light opens ahead." },
		},
	},
	C9 = {
		Id = "C9", Title = "Frostbound", Ready = false, Trigger = { Kind = "Zone", Zone = 3 }, Length = 35,
		Shots = {
			{ Note = "The shore of a vast frozen lake, spikes and pillars in the ice. Pip hops down and won't follow." },
			{ Note = "In the middle of the lake sits the giant, waiting, calm.", Lines = {
				{ Who = "Rime", As = "Ally", Text = "Did you enjoy the forest? I wasn't chasing you, little flame.", Beat = true },
				{ Who = "Rime", As = "Ally", Text = "I was walking you here." },
			} },
			{ Note = "It rises. Plates of lake ice grow over its body, spikes down its spine.", Lines = {
				{ Who = "Rime", As = "Ally", Text = "A thousand years I waited in the crack between two angry hearts. Let's see how warm you really are." },
			} },
			{ Note = "Name card.", Only = "Borrin", Card = { Title = "BORRIN, FROSTBOUND", Text = "" } },
			{ Note = "Name card.", Only = "Ysolde", Card = { Title = "YSOLDE, FROSTBOUND", Text = "" } },
		},
	},
	C10 = {
		Id = "C10", Title = "True Form", Ready = false, Trigger = { Kind = "Manual" }, Length = 35,
		Shots = {
			{ Note = "The giant lies still, breathing. A pale shimmer pulls out of its chest like smoke running backwards." },
			{ Note = "It gathers into an abyssal sphere. The Star Heart in your hand pulls towards it like a compass needle.", Lines = {
				{ Who = "Rime", Text = "You see it now? The pretty orb in your hand. A piece of me. She tore it out a long, long time ago. It's been so lonely. Did you like my welcome? The wave? I wanted you to stay." },
			} },
			{ Note = "It ripples and becomes Juno, a little too smooth.", Lines = {
				{ Who = "Rime", As = "Juno", Text = "Perhaps you'd prefer this form? You trust this voice. You've been missing it." },
			} },
			{ Note = "It ripples again: your avatar, your clothes, your lighter.", Lines = {
				{ Who = "Rime", As = "You", Text = "Or this one. We're very alike, you and I. We both break things and call it helping." },
			} },
			{ Note = "The abyssal shape sinks into the lake like ink. The sky darkens to violet-grey.", Screen = "Find the Rime. Melt the lake.", Lines = {
				{ Who = "Rime", Tone = "from under the ice", Text = "Come and find me, little flame." },
			} },
		},
	},
	C11 = {
		Id = "C11", Title = "The Violet Sky", Ready = false, Trigger = { Kind = "Manual" }, Length = 35,
		Shots = {
			{ Note = "The Rime's shape cracks, and it laughs, softly.", Lines = {
				{ Who = "Rime", As = "You", Tone = "smiling", Text = "Oh, little flame. You can't break me. You can only make me bigger." },
			} },
			{ Note = "It smiles, then shoots straight up like a falling star in reverse." },
			{ Note = "It bursts: a violet dome over all of Antarctica, a dark eye at its centre.", Lines = {
				{ Who = "Rime", Tone = "from the whole sky", Text = "Look up. I'm everywhere now. Isn't it lovely?" },
			} },
			{ Note = "The giant stirs but doesn't wake. Both armies stare at the sky. Nobody speaks." },
			{ Note = "Violet sparks drift into the crevice. Pip chases them on his belly and vanishes." },
			{ Note = "You alone in the middle of the lake. The radio hisses. Slow fade to black." },
		},
	},
	C12 = {
		Id = "C12", Title = "Yourself", Ready = false, Trigger = { Kind = "Manual" }, Length = 25, Playable = true, Limit = 120,
		Shots = {
			{ Note = "The tunnel narrows to a crack of light. In front of it: you, in violet ice, lighter in hand.", Lines = {
				{ Who = "Rime", As = "You", Text = "Turn back. Everything you touch, you break. You'll break this too." },
			} },
			{ Note = "From far beyond it, small and real: Pip's honk." },
			{ Note = "You walk into it. It cracks from the chest outward and falls into soft, harmless snow. Light pours in." },
			{ Note = "You click your lighter. One small flame in the dark." },
		},
	},
	C13 = {
		Id = "C13", Title = "The Cave Remembers", Ready = false, Trigger = { Kind = "Zone", Zone = 4 }, Length = 30,
		Shots = {
			{ Note = "Into darkness. The crystals light up one by one as you pass, warm amber this time." },
			{ Note = "A fox family in the first wall, glowing warm. You melt them free; the mother looks at you for a long moment.", Lines = {
				{ Who = "Fox", Text = "You're warm. The bad cold was violet.", Beat = true },
				{ Who = "Fox", Text = "Others hid down here. Please find them." },
			} },
		},
	},
	C14 = {
		Id = "C14", Title = "The Storm Ring", Ready = false, Trigger = { Kind = "Percent", Zone = 4, Percent = 50 }, Length = 30, Radio = true, Relic = "StormRing",
		Shots = {
			{ Note = "Thunder underground. Lightning crawls to a ledge over a dark pool, where a ring of dark metal floats.", Lines = {
				{ Who = "Rime", Tone = "a whisper from the walls", Text = "That was hers. Her storm guard's. Leave it. It's heavy." },
			} },
			{ Note = "You take it. Lightning leaps up the crevice and strikes the sky: for one heartbeat, real blue.", Card = { Tool = "StormRing", Title = "STORM RING", Text = "worn by the Queen's storm guard" } },
			{ Note = "The radio crackles to life.", Lines = {
				{ Who = "Juno", Text = "—cruit? Recruit! Oh, thank goodness. I've been calling for an hour. Don't ever do that to me again.", Beat = true },
				{ Who = "Juno", Text = "...Where's Pip?" },
			} },
		},
	},
	C15 = {
		Id = "C15", Title = "Memories", Ready = false, Trigger = { Kind = "Manual" }, Length = 45, Radio = true,
		Shots = {
			{ Note = "In the biggest crystal: a snow owl with a crown of ice on Frosthold's walls. Below, mammoths and bears roar; a violet shimmer whispers from ear to ear." },
			{ Note = "The Queen tears a piece out of the shimmer, seals it in a sphere of starlight and sets it on her throne.", Lines = {
				{ Who = "Aurelia", Tone = "in the memory", Text = "If it cannot be destroyed, it can be kept. The Heart will hold its piece. The ice will hold the rest." },
			} },
			{ Note = "She raises a staff crowned with a star. A wave of ice rolls over the land.", Lines = {
				{ Who = "Aurelia", Text = "And one day, a warm hand will finish this." },
			} },
			{ Note = "The memory fades. Then: you, on the first day, on the beach, clicking your lighter.", Lines = {
				{ Who = "Juno", Text = "That's who you are, recruit. Still." },
			} },
		},
	},
	C16 = {
		Id = "C16", Title = "Pip", Ready = false, Trigger = { Kind = "Thawed", Zone = 4 }, Length = 60, Radio = true,
		Shots = {
			{ Note = "The deepest cave, a pool under a crack to the violet sky. Pip in clear ice, frozen mid-slide." },
			{ Note = "You melt him free: his thaw from C1, shot for shot.", Lines = {
				{ Who = "Juno", Tone = "softly", Text = "Hey, partner." },
			} },
			{ Note = "Footsteps. Your giant, awake, and the other leader, both peoples behind them." },
			{ Note = "Your giant speaks first.", Lines = {
				{ Who = "Borrin", Only = "Borrin", Text = "I remember the night of the truce. A cold that whispered. Then nothing, for a very long time.", Beat = true },
				{ Who = "Borrin", Only = "Borrin", Text = "You freed me. Twice." },
				{ Who = "Ysolde", Only = "Ysolde", Text = "I was going to sign it. The truce. I had the pen in my paw.", Beat = true },
				{ Who = "Ysolde", Only = "Ysolde", Text = "You freed me twice. Once from the ice, and once from that." },
			} },
			{ Note = "The other leader.", Lines = {
				{ Who = "Other", Text = "It wore both our faces a thousand years ago. We have been fighting a ghost." },
			} },
			{ Note = "Tusk meets paw. The soldiers lower their heads. Your giant bows to you; its youngest joins you as a pet.", Lines = {
				{ Who = "Ally", Text = "Thaw-hand." },
			} },
			{ Note = "Juno.", Lines = {
				{ Who = "Juno", Text = "Rule one, recruit. You remembered it when it counted." },
			} },
		},
	},
	C17 = {
		Id = "C17", Title = "The Way Up", Ready = false, Trigger = { Kind = "After", Scene = "C16" }, Length = 20,
		Shots = {
			{ Note = "The pool boils. A column of steam roars up the crack towards the violet sky." },
			{ Note = "Pip jumps in first with a delighted honk and shoots upward. Everyone follows." },
		},
	},
	C18 = {
		Id = "C18", Title = "Under a Stolen Sky", Ready = false, Trigger = { Kind = "Zone", Zone = 5 }, Length = 35, Radio = true,
		Shots = {
			{ Note = "Up into the canyon. The violet dome, its eye over the glacier, threads hanging into the peak like roots.", Lines = {
				{ Who = "Juno", Text = "Recruit, look at the sky. All those threads come down to one place.", Beat = true },
				{ Who = "Juno", Text = "That's what you melt." },
			} },
			{ Note = "Below, the whole map: the lake, the grey forest, the beach.", Lines = {
				{ Who = "Juno", Text = "Every drop of water you freed started up here. This is where the river is born." },
			} },
			{ Note = "Over the canyon rim the armies of Frosthold appear side by side.", Lines = {
				{ Who = "Borrin", Text = "The Tuskfolk ride with you." },
				{ Who = "Ysolde", Text = "So does the Bearclan.", Beat = true },
				{ Who = "Ysolde", Text = "Try to keep up, old tusk." },
			} },
			{ Note = "Pip climbs onto your shoulder and settles there." },
		},
	},
	C19 = {
		Id = "C19", Title = "The Sunfall Staff", Ready = false, Trigger = { Kind = "Near", Marker = "C19_Start", Radius = 30 }, Length = 30, Radio = true, Relic = "SunfallStaff",
		Shots = {
			{ Note = "At the foot of the mountain a tall staff stands sunk in the ice, the star in its claws dark." },
			{ Note = "You pull it free. The star flickers once, then stays dim.", Card = { Tool = "SunfallStaff", Title = "SUNFALL STAFF", Text = "the Queen's staff (its star is dark)" } },
			{ Note = "You and the staff.", Lines = {
				{ Who = "Juno", Text = "It's... not doing anything." },
				{ Who = "Rime", Tone = "from the sky", Text = "She drove it into the ice to freeze the world, and it broke. It's an empty stick, little flame. Carry it up the mountain if you like. She's too tired to care." },
			} },
		},
	},
	C20 = {
		Id = "C20", Title = "The Queen", Ready = false, Trigger = { Kind = "Manual" }, Length = 60,
		Shots = {
			{ Note = "The last ice turns clear. Queen Aurelia, threads wrapped round her like roots. You melt them; her eyes open, gold and tired.", Lines = {
				{ Who = "Aurelia", Text = "A warm hand. At last." },
			} },
			{ Note = "She tries to rise, and can't.", Lines = {
				{ Who = "Aurelia", Text = "I have held the door shut for a thousand years. I have nothing left to fight with." },
			} },
			{ Note = "She sees the Staff, then the Star Heart with its dark shape turning inside.", Lines = {
				{ Who = "Aurelia", Text = "My staff. My Heart. And what I locked inside it." },
			} },
			{ Note = "She breathes on the Heart. The dark shape dissolves into a single snowflake; the orb is a tiny sun.", Lines = {
				{ Who = "Aurelia", Text = "It was never a heart. It was a cage. Now it can be what I always meant it to be." },
			} },
			{ Note = "She sets the little sun into the Staff's claws. They close into a blade of white-gold light.", Card = { Title = "SUNFALL SPEAR", Text = "forged by the Queen" }, Lines = {
				{ Who = "Aurelia", Text = "Ice could only keep it. Warmth can let it go. The sky it stole is only borrowed.", Beat = true },
				{ Who = "Aurelia", Text = "Give it back." },
			} },
			{ Note = "The Rime screams for the first time. The threads tear out, the dark eye turns on you." },
		},
	},
	C21 = {
		Id = "C21", Title = "Sunrise", Ready = false, Trigger = { Kind = "Manual" }, Length = 40,
		Shots = {
			{ Note = "The Spear blazes, the glacier shakes. Slow motion: you draw back and throw." },
			{ Note = "It climbs, trailing gold, and grows into a comet with an owl's wings of light." },
			{ Note = "It strikes the dome at the eye. The sky bends like glass, the Spear strains and dims.", Lines = {
				{ Who = "Rime", Tone = "everywhere, shouting at last", Text = "No. No! It's <i>mine</i>—" },
			} },
			{ Note = "The Storm Ring flares. A bolt races up the golden trail; lightning runs across the dome, leaving cracks of gold." },
			{ Note = "Juno far away, Pip, both leaders, both armies roaring. One last blinding web. Silence. One small crack." },
			{ Note = "The dome shatters outward, violet shards turning gold. Behind them a real sky, and the sun." },
			{ Note = "The sunlight reaches the glacier, and the mountain melts in one long breath (5 to 8 seconds)." },
			{ Note = "One violet snowflake drifts down and lands in your open hand." },
		},
	},
	C22 = {
		Id = "C22", Title = "Spring", Ready = false, Trigger = { Kind = "After", Scene = "C21" }, Length = 120, Radio = true,
		Shots = {
			{ Note = "The sound comes back first: running water, then birds." },
			{ Note = "The camera follows the water: cavern, lake, green forest, warm lanterns, Frosthold being rebuilt, the Kettle pushed back on its keel.", Lines = {
				{ Who = "Juno", Tone = "very quietly", Text = "Recruit... I can see grass. In Antarctica.", Beat = true },
				{ Who = "Juno", Text = "I'm going to need a minute." },
			} },
			{ Note = "The snowflake in your palm, shivering. Aurelia lands beside you. You seal it in a bead and tie it to Pip's scarf.", Lines = {
				{ Who = "Aurelia", Text = "Even the cold needs somewhere to belong. Keep it warm. Perhaps it will learn." },
			} },
			{ Note = "On the rebuilt bridge both leaders sign the truce. Ysolde holds up a very old pen.", Lines = {
				{ Who = "Ysolde", Text = "I kept the pen." },
				{ Who = "Borrin", Text = "You kept the pen for a thousand years." },
				{ Who = "Ysolde", Text = "It was frozen to my paw. Not by choice." },
			} },
			{ Note = "Pip slides into the sea and pops up with a fish, the bead glinting." },
			{ Note = "Over the dunes: Juno, limping, waving her radio. She stops beside you and Aurelia.", InPerson = true, Lines = {
				{ Who = "Aurelia", Text = "Your captain told me her rule. It's a good rule. Better than mine." },
			} },
			{ Note = "Juno and you, the new sun behind her.", InPerson = true, Screen = "We melt to free things.", Lines = {
				{ Who = "Juno", Text = "Rule one of the Thaw Crew, recruit." },
				{ Who = "Juno", Text = "Not to break them.", Beat = true },
				{ Who = "Juno", Text = "Although you did break a castle. And the sky. We'll call it a learning experience." },
			} },
			{ Note = "Wide shot of the thawed continent under a real blue sky. Credits." },
		},
	},
	C23 = {
		Id = "C23", Title = "Sleigh Bells", Ready = false, Trigger = { Kind = "After", Scene = "C22" }, Length = 15, Radio = true,
		Shots = {
			{ Note = "The beach at night, soft snow. Far out, a single red light." },
			{ Note = "Faint bells. A sleigh crosses the moon, pulled by something that is definitely not a reindeer.", Lines = {
				{ Who = "Juno", Text = "...Recruit? Please tell me you hear that." },
			} },
			{ Note = "Black.", Screen = "Next winter." },
		},
	},
	-- Studio only, for STOP S0: every voice, a camera move, a glide, an item card and text on the screen. Not in Order, so it never plays by itself.
	Test = {
		Id = "Test", Title = "Test scene", Ready = false, Trigger = { Kind = "Manual" }, Length = 45, Radio = true,
		Shots = {
			{ Note = "Between the two giants.", Lines = { { Who = "Juno", Text = "Recruit... those aren't statues. I'm reading heartbeats. Slow ones. They're asleep." } } },
			{ Note = "The mammoth.", Lines = { { Who = "Borrin", Text = "Free me... small warm thing... The Bearclan broke the oath..." } } },
			{ Note = "The bear.", Lines = { { Who = "Ysolde", Text = "Don't listen to the old tusk. Free <i>me.</i> Frosthold must be held..." } } },
			{ Note = "The way north.", Lines = {
				{ Who = "Rime", Text = "Come and find me, little flame." },
				{ Who = "Rime", As = "Juno", Text = "You trust this voice. You've been missing it." },
			} },
			{ Note = "An item card.", Card = { Tool = "EmberAxe", Title = "EMBER AXE", Text = "relic of the Tuskwarden" }, Lines = { { Who = "Aurelia", Text = "A warm hand. At last." } } },
			{ Note = "The title.", Screen = "MELT THE ANTARCTIC" },
		},
	},
} :: { [string]: Scene }

-- The giant whose animal has this name (the attribute Champion of Zone 1).
function StoryConfig.GiantOf(beast: unknown): Giant?
	for giant, info in StoryConfig.Giants do
		if info.Beast == beast then
			return giant
		end
	end
	return nil
end

-- A save or a client can hold anything.
function StoryConfig.CleanGiant(value: unknown): Giant?
	return if value == "Borrin" or value == "Ysolde" then value :: Giant else nil
end

-- The shots of a scene for one path, with "Ally" and "Other" filled in.
function StoryConfig.GetShots(sceneId: string, giant: Giant): { Shot }
	local scene = StoryConfig.Scenes[sceneId]
	assert(scene, `StoryConfig: no scene {sceneId}`)
	local function fits(only: Giant?): boolean
		return only == nil or only == giant
	end
	local function who(id: string): string
		return if id == "Ally" then giant elseif id == "Other" then StoryConfig.Giants[giant].Other else id
	end
	local shots: { Shot } = {}
	for _, shot in (if scene.Versions then scene.Versions[giant] else scene.Shots) or {} do
		if shot.Later or not fits(shot.Only) then
			continue
		end
		local copy = table.clone(shot)
		if shot.Lines then
			local lines: { Line } = {}
			for _, line in shot.Lines do
				if fits(line.Only) then
					local own = table.clone(line)
					own.Who = who(line.Who)
					own.As = if line.As then who(line.As) else nil
					table.insert(lines, own)
				end
			end
			copy.Lines = lines
		end
		table.insert(shots, copy)
	end
	return shots
end

-- The camera marker of a shot; `index` counts the shots of GetShots.
function StoryConfig.GetMarker(sceneId: string, index: number): string
	return `{sceneId}_{index}`
end

-- A line in pieces that fit the screen: whole sentences where it can, otherwise at a comma, otherwise between words.
function StoryConfig.Split(text: string): { string }
	local words = string.split(text, " ")
	local pieces: { string } = {}
	local first = 1
	while first <= #words do
		local last = math.min(first + StoryConfig.WordsPerLine - 1, #words)
		if last < #words then
			local comma: number? = nil
			local sentence: number? = nil
			for index = first, last do
				local word = string.gsub(words[index], "</?i>", "")
				if string.match(word, "[%.%?!]$") then
					sentence = index
				elseif string.match(word, ",$") then
					comma = index
				end
			end
			last = sentence or comma or last
		end
		table.insert(pieces, table.concat(words, " ", first, last))
		first = last + 1
	end
	return pieces
end

-- How long a piece of a line (Split) stays.
function StoryConfig.GetPieceSeconds(piece: string): number
	local plain = string.gsub(piece, "</?i>", "")
	return StoryConfig.LineSeconds + StoryConfig.LetterSeconds * (utf8.len(plain) or #plain)
end

function StoryConfig.GetLineSeconds(line: Line): number
	local seconds = if line.Beat then StoryConfig.BeatSeconds else 0
	for _, piece in StoryConfig.Split(line.Text) do
		seconds += math.min(StoryConfig.GetPieceSeconds(piece), line.Lasts or math.huge)
	end
	return seconds
end

-- Seconds of every shot, and of the whole scene. Shots with lines last as long as their lines; the silent ones share what is left of Length.
function StoryConfig.GetTimings(sceneId: string, giant: Giant): ({ number }, number)
	local shots = StoryConfig.GetShots(sceneId, giant)
	local timings: { number } = {}
	local open: { number } = {}
	local total = 0
	for index, shot in shots do
		local seconds = 0
		for _, line in shot.Lines or {} do
			seconds += if line.At then 0 else StoryConfig.GetLineSeconds(line)
		end
		timings[index] = math.max(seconds, shot.Seconds or StoryConfig.ShotSeconds)
		if seconds == 0 and not shot.Seconds then
			table.insert(open, index)
		else
			total += timings[index]
		end
	end
	local share = math.max((StoryConfig.Scenes[sceneId].Length - total) / math.max(#open, 1), StoryConfig.ShotSeconds)
	for _, index in open do
		timings[index] = share
		total += share
	end
	return timings, total
end

-- Seconds into the scene at which the shot with this Id begins.
function StoryConfig.GetStart(sceneId: string, giant: Giant, shotId: string): number
	local timings = StoryConfig.GetTimings(sceneId, giant)
	local total = 0
	for index, shot in StoryConfig.GetShots(sceneId, giant) do
		if shot.Id == shotId then
			return total
		end
		total += timings[index]
	end
	error(`StoryConfig: {sceneId} has no shot {shotId}`)
end

return StoryConfig
