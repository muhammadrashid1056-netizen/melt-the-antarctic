--!strict
-- Pip's body (PipRig): how far and how fast everything on him moves. Angles in degrees, times in seconds, studs at his real size.
-- The model is made by tools/pip/rig_pip.py.

local PipConfig = {}

PipConfig.Breath = { Every = 2.4, Chest = 1.8, Flippers = 3 }
PipConfig.Shift = { Every = 3.7, Hips = 2.5 } -- his weight from foot to foot

-- A blink every so often, quick looks about, the head a moment later.
PipConfig.Blink = { Every = 2.9, Lasts = 0.12, Twice = 0.3 } -- Twice: how often he blinks a second time at once
PipConfig.Glance = { Every = 1.15, Turn = 9, Nod = 5 }
PipConfig.Tilt = { Every = 2.3, Most = 13 } -- he cocks his head
PipConfig.Eyes = { Turn = 20, Nod = 14, Aside = 7 } -- the most his eyes move by themselves; Aside: from here on he is drawn looking to the side
PipConfig.Head = { Turn = 72, Nod = 38, Quick = 9 } -- the most his head turns; Quick: how fast it follows his eyes

-- His face is drawn, like in a cartoon: one picture of the eyes at a time, and marks beside them (each is a bone in the model; what isn't
-- shown is kept inside his head, Hide studs to the middle and back).
PipConfig.Frames = { "Open", "Left", "Right", "Puppy", "Half", "Angry", "Glad", "Line", "Squeeze", "Wide", "Heart", "Swirl" }
PipConfig.Hide = Vector3.new(0.076, 0, 0.19)
-- Eyes: a frame; Other: another one for his right eye. Brow: degrees their inner ends go down, and studs up. Open: his beak, at least.
export type Face = { Eyes: string, Other: string?, Brow: Vector2?, Open: number?, Blush: boolean?, Tear: boolean?, Sweat: boolean?, Anger: boolean? }
PipConfig.Faces = {
	Normal = { Eyes = "Open" },
	Happy = { Eyes = "Glad", Brow = Vector2.new(0, 0.02), Open = 0.8, Blush = true },
	Content = { Eyes = "Glad", Brow = Vector2.new(0, 0.01) },
	Wink = { Eyes = "Open", Other = "Glad", Brow = Vector2.new(0, 0.015), Open = 0.6, Blush = true },
	Love = { Eyes = "Heart", Brow = Vector2.new(0, 0.022), Open = 0.9, Blush = true },
	Pleading = { Eyes = "Puppy", Brow = Vector2.new(-14, 0.022), Blush = true },
	Crying = { Eyes = "Puppy", Brow = Vector2.new(-16, 0.022), Open = 0.5, Tear = true },
	Surprised = { Eyes = "Wide", Brow = Vector2.new(-6, 0.035), Open = 0.55 },
	Scared = { Eyes = "Wide", Brow = Vector2.new(-12, 0.035), Open = 0.8, Sweat = true },
	Determined = { Eyes = "Angry", Brow = Vector2.new(18, -0.016) },
	Angry = { Eyes = "Angry", Brow = Vector2.new(20, -0.018), Open = 0.5, Anger = true },
	Annoyed = { Eyes = "Half", Brow = Vector2.new(8, -0.02) },
	Effort = { Eyes = "Squeeze", Brow = Vector2.new(12, -0.012), Sweat = true },
	Dizzy = { Eyes = "Swirl", Brow = Vector2.new(-10, 0.01), Open = 0.5 },
	Asleep = { Eyes = "Line" },
} :: { [string]: Face }

PipConfig.Beak = { Shut = 38, Upper = 7, Wide = 16, Tongue = 0.09 } -- the model's beak stands open: Shut closes it, Wide opens it further

PipConfig.Walk = {
	Length = 0.95, Slow = 1.7, Fast = 6.5, -- studs he gets with a step of both feet; the fewest and most of those a second
	Roll = 9, Turn = 9, Bob = 0.06, Lean = 6, -- of his whole body
	Stride = 0.11, Lift = 0.1, Toes = 26, -- of each foot
	Flippers = 34, Swing = 14, -- held out to the sides, and rowing
	Head = 0.75, -- this much of the rolling the head makes good
}

PipConfig.Peck = { Back = 0.45, Hips = 13, Spine = 11, Chest = 6, Head = -20 } -- Back: how far he draws back first, as a part of the blow
PipConfig.Push = { Lean = 24, Head = -16, Flippers = 62, Scrabble = 3.4 } -- Scrabble: steps a second of his feet that slip in the snow
PipConfig.Flap = { Beats = 6.5, Up = 62, Tip = 30 } -- Beats a second
PipConfig.Chirp = { Lasts = 0.75, Cheeps = 3, Nod = 10 }
PipConfig.Shake = { Lasts = 0.9, Beats = 7, Turn = 20, Roll = 7 } -- he shakes the snow off

-- What swings after him: Stiff pulls it back, Damp stills it, Much is how strongly it takes part.
PipConfig.Loose = { Stiff = 190, Damp = 11, Much = 1.1, Most = 32 }

-- Pip as your companion (PipController, PipService). Once you have met him in scene C2 he waits for you to pick him up, and rides on
-- your shoulder. You don't see him there in first person; the others do, and you in third person.
PipConfig.Scale = 0.3821 -- of the model in ReplicatedStorage.KettleStage
PipConfig.Scene = "C2" -- after this scene you have him
PipConfig.Companion = {
	Size = 0.68, -- on your shoulder; 1 is as he stands on the ground
	Shoulder = Vector3.new(-0.51, 0.45, 0.02), -- in parts of your chest's size from its middle: your left shoulder
	Turn = 8, -- degrees he looks outward there
	PickUp = 11, -- studs
	Prompt = 2.8, -- studs over his middle where "Pick up" shows; his tuft ends at 1
	Hops = 0.55, High = 1.6, -- seconds and studs, up to you and down again
	Side = Vector3.new(-1.1, -0.35, 0.5), -- from your eyes: where he goes to in first person, just out of sight
	Down = 9, -- studs before you where he is put
	Near = Vector3.new(-3, 0, -7), -- from you, looking ahead: where he waits when you come into the game without him on your shoulder
	Greets = 16, -- studs: he sees you come, and asks to be picked up
	Shown = 110, -- studs: others' Pips further away aren't drawn
	Step = 0.4, -- seconds between two looks at the ground under him, as it may melt
	Cooldown = 0.35, -- seconds between two requests
}

return PipConfig
