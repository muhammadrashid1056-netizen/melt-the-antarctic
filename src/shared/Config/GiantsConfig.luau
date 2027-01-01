--!strict
-- Scene C3, "Two Giants" (GiantsStage): you walk in between the two frozen giants of Zone 1, and it is your choice.
-- Places are in the world: the giants stand at z 150, the sea is at low z, the mammoth is at low x and the bear at high x. Times are seconds in their shot. The light is that of Zone 1.

local GiantsConfig = {}

-- Where the players stand from then on, one each, in the order they are in the party.
GiantsConfig.Spots = {
	Vector3.new(3, 0, 115),
	Vector3.new(-4, 0, 116),
	Vector3.new(10, 0, 117),
	Vector3.new(-11, 0, 117),
	Vector3.new(17, 0, 116),
	Vector3.new(-18, 0, 116),
	Vector3.new(24, 0, 114),
	Vector3.new(-25, 0, 114),
}
GiantsConfig.Near = 62 -- studs: from so far you walk there from your very place. From further away the scene begins ...
GiantsConfig.From = Vector3.new(13, 0, 97) -- ... here, out of the dark (on the other side for who stands there)
GiantsConfig.Walk = { Speed = 8.5, Least = 2, Most = 4.4, Stride = 3.6, Bob = 0.1, Roll = 0.4 } -- studs a second, seconds; studs a step, studs, degrees

-- What you look at.
GiantsConfig.Look = {
	Ahead = Vector3.new(1, 21, 142), -- as you walk
	Claw = Vector3.new(19, 35, 142),
	Tusk = Vector3.new(-12, 38, 144),
	Both = Vector3.new(1, 24, 141),
}

-- Not in the scene, but while you melt (PaleShapeController): something pale drifts through the ice you look at, once, when this much
-- of the way to the zone's checkpoint (FinaleConfig.StartAt) is done. Pip sees it too, if he stands there.
GiantsConfig.Pale = {
	Share = 0.5,
	Seconds = 4,
	Wide = 26, -- degrees of your view it crosses, towards the middle between the giants
	Reach = 70, -- studs: no further away than this. It waits until you look at the ice
	Every = 0.4, -- seconds between two looks
	Above = 2, -- studs over the ground at least
	Color = Color3.fromRGB(222, 240, 250),
	Size = 0.24, Least = 2.4, Most = 9, -- studs for every stud away
	Clear = 0.42, Rate = 30, Light = 0.25, -- how clear, puffs a second, how much the light of the zone counts
	Front = 4, -- studs nearer than it is, for the drawing order
	PipSees = 4.5, Honk = 0.22, -- seconds he looks there; how loud he honks
}

GiantsConfig.Pip = {
	Ahead = Vector3.new(-1.6, 0, 8.2), -- where he stops, from your place
	Behind = Vector3.new(2.2, 0, -5), -- and where he comes from, if you hardly walked
	Passes = 0.8, -- when you have gone this much of your way he runs past you
	Runs = 3, -- seconds
	Turns = 1.2, -- seconds into the last shot he turns to you
}

return GiantsConfig
