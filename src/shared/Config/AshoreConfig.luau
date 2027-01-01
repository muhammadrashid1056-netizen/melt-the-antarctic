--!strict
-- Scene C2, "Washed Ashore" (AshoreStage): on your back on the beach of Zone 1, Pip, the radio, the sea, and the two giants.
-- Places are studs from where the player stands on the ground: X to the right of somebody who looks out to sea, Y up, Z out to sea.
-- You lie with your feet to the sea. The light is that of Zone 1.

local AshoreConfig = {}

AshoreConfig.Folder = "KettleStage" -- in ReplicatedStorage: Radio, Pip
AshoreConfig.Shore = Vector3.new(2, 0, 66) -- where the scene is for somebody who isn't near the beach
AshoreConfig.Wreck = "KettleWreck" -- in Workspace.Scenery.Shore: what is left of the ship, broken in two, far out
AshoreConfig.WreckFrom = { Rise = true, Turn = true, Title = true, Go = true } -- the shots it is there in: you first see it as you get up
AshoreConfig.WreckLook = 9 -- degrees to the left you look at it then
AshoreConfig.Near = 90 -- studs from there that count as near
AshoreConfig.Sea = -Vector3.zAxis -- this way lies the sea; the giants are the other way

AshoreConfig.Eyes = {
	Lie = Vector3.new(0, 0.45, 0), -- your head in the snow
	Up = 78, -- degrees: you look at the sky
	Side = Vector3.new(0.1, 1.55, 0), -- you turn on your side to look, up on your elbow
	Roll = -24, -- degrees, your head tilted then
	Sit = Vector3.new(0, 2.7, 0.3),
}

AshoreConfig.Radio = {
	Far = Vector3.new(3.9, 0.38, 0.5), -- where it lies: out of reach
	Near = Vector3.new(1.95, 0.5, 0.45), -- and where Pip pushes it
	Lean = Vector3.new(38, -62, -14), -- degrees, its face to you
	Scale = 1.05,
	Lit = Color3.fromRGB(190, 255, 130), -- its light blinks while she calls
	Held = Vector3.new(0.85, -0.2, -1.75), -- in your hand, from your eyes
	HeldTurn = Vector3.new(-8, 14, -6),
	Low = Vector3.new(1, -2.6, -1.5), -- and when you let it sink
	Shoulder = Vector3.new(1.6, -2.9, -0.6),
}

-- You move Pip off your chest, in one sweep: seconds in the shot "Wake", where your hand is from your eyes, and how it is turned (degrees).
AshoreConfig.Sweep = {
	{ 5.15, Vector3.new(1.5, -2.3, -1.15), Vector3.new(-55, -14, 204) },
	{ 5.8, Vector3.new(0.84, -0.5, -1.45), Vector3.new(-14, -6, 196) }, -- it meets him ...
	{ 6.3, Vector3.new(-0.26, -0.48, -1.55), Vector3.new(-12, 12, 166) }, -- ... takes him along ...
	{ 7, Vector3.new(0.9, -2.5, -1.15), Vector3.new(-48, -4, 190) }, -- ... and sinks
}
AshoreConfig.SweepFrom = Vector3.new(1.5, -3.3, -0.9) -- your shoulder
-- Stretched out to the radio, over the snow: Short studs away from a place Past it; Strain is how far it stretches once more.
AshoreConfig.Reach = { From = Vector3.new(1.6, 0, 1), Past = Vector3.new(0, 0.2, -0.38), Short = 1.45, Strain = 0.3, Height = 0.42, Roll = 12,
	-- Seconds in the shot "Call". You listen first, turn your head a little to the sound, and then all the way; you reach out, strain,
	-- notice Pip behind the radio, and let your arm sink.
	Hears = 0.5, Turns = 1.4, Out = 3.7, Strains = { 6, 7.2 }, Sees = 8, Sinks = 8.7,
	Slow = { Hear = 1, Turn = 1.6, Out = 1.9, Sink = 1.4 }, -- and how long each takes
	Listens = 0.22, -- this much of the way your head turns at first
	Grasp = 1.1, Back = 2.1 } -- in the shot "Take": your hand goes to the radio, and you roll on your back again
-- Your arm as you lie on your side, from your eyes but level with the ground. Shoulder, Hand: at least so high over the snow (it is half a stud thick).
AshoreConfig.Arm = { From = Vector3.new(0.7, -0.95, 0.75), Elbow = Vector3.new(1, 0.3, 0), Shoulder = 0.6, Hand = 0.62 }

AshoreConfig.Pip = {
	-- In the shot "Wake", seconds: he hops on your chest, face to face with you, pecks, and your hand moves him off.
	Comes = 2.3,
	Pecks = { 3.5, 4.1, 4.9, 5.25 },
	Meets = 5.8, -- your hand does (Sweep): he is pushed along with it, and hops off
	Follow = 25, -- degrees you look after him
	Gone = 7.3, -- you look up at the sky again
	Backs = 6.18,
	Shakes = 6.9, -- the snow off him
	Draw = 0.15, -- seconds he draws back before each peck
	Lean = 12, -- degrees, over you
	Beside = Vector3.new(-0.08, 0.2, 1.5), -- on your chest
	Tilt = 47, Raise = 0.4, -- degrees your eyes go down to him then, and studs you lift your head
	Back = Vector3.new(-1.75, 0, 0.2),
	-- Around your head to the far side of the radio, in the shot "Call": he runs while you still reach for it.
	Round = { Vector3.new(-1.75, 0, 0.2), Vector3.new(-1.3, 0, -1.7), Vector3.new(0.9, 0, -2.3), Vector3.new(3.2, 0, -1.5), Vector3.new(4.7, 0, -0.5), Vector3.new(4.75, 0, 0.5) },
	Walks = { 4.9, 8.1 }, -- seconds
	Shoves = { 9.7, 10.6, 11.5 }, -- and each takes:
	Shove = 0.75,
	Behind = 0.72, -- studs between him and the radio he pushes
	-- Then he waits at your feet, and runs ahead to the giants, where he waits for you to pick him up (PipController).
	Feet = { Vector3.new(2.67, 0, 0.45), Vector3.new(2.5, 0, 2.6), Vector3.new(0.6, 0, 4.4), Vector3.new(-1.3, 0, 4.4) },
	Ahead = { Vector3.new(-1.3, 0, 4.4), Vector3.new(-2.3, 0, 0.6), Vector3.new(-2, 0, -13) },
}

-- The glow of the far glacier, once, in the shot "Turn".
AshoreConfig.Pulse = { At = 3.1, Seconds = 2.4, Color = Color3.fromRGB(120, 205, 255), Most = 0.5 } -- Most: 0 fills the mountain, 1 is nothing

AshoreConfig.Ahead = 6 -- degrees you look up at the giants

return AshoreConfig
