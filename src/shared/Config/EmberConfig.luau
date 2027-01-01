--!strict
-- Scene C4, "The Ember Axe" (EmberStage): the giant you freed breaks out, talks to you, gives you the axe and goes through the wall.
-- The giant itself is the real one (BeastController); while it talks, its finale waits (BeastConfig.TalkAt, the zone's attribute Talk).
-- Places are in the world, times are seconds in their shot. The light is that of Zone 1.

local BeastConfig = require(script.Parent.BeastConfig)

local EmberConfig = {}

EmberConfig.Id = "C4"
-- Where the players stand, one each, in the order they are in the party: round the ice with the axe, looking at it.
-- While the giant talks you see it from further back (Back), and walk up to the axe when its ice is broken.
EmberConfig.Angles = { 0, -32, 32, -64, 64, -96, 96, 128 } -- degrees from the side of the beach
EmberConfig.Near = 4.6 -- studs from the axe
EmberConfig.Back = 22
EmberConfig.Fan = 0.35 -- share of their angle back there
local function around(degrees: number, far: number): Vector3
	local angle = math.rad(degrees)
	return BeastConfig.Lump + Vector3.new(math.sin(angle), 0, -math.cos(angle)) * far
end
EmberConfig.Spots = {} :: { Vector3 }
for _, degrees in EmberConfig.Angles do
	table.insert(EmberConfig.Spots, around(degrees, EmberConfig.Near))
end
function EmberConfig.GetBack(index: number): Vector3
	return around(EmberConfig.Angles[index] * EmberConfig.Fan, EmberConfig.Back)
end
EmberConfig.Leaves = 0.9 -- seconds before the shot "Charge" the giant stops listening to you and goes on

-- The ice bursts, and its steam rolls over you. Behind it you come to your place.
EmberConfig.Steam = { Comes = 0.5, Clears = 0.95, Long = 0.9, Color = Color3.fromRGB(226, 236, 242) }
EmberConfig.Ring = { Puffs = 14, Radius = 24, At = 0.95 }
EmberConfig.Shake = { Roar = 0.16, Land = 0.3, Smash = 0.4, Stomp = 0.3, Impact = 0.34, Fades = 3.2 } -- studs; how fast

-- The ice between the two giants, with the axe standing in it from the very beginning (AxeIceController). They froze as they fought over it.
-- The giant stamps its foot, and the ice falls off the axe.
EmberConfig.Lump = {
	-- Crystals round the axe: which (IceShardModel), studs high, aside, and degrees turned. Those fall off; the Base stays.
	Shell = {
		{ Kind = 1, High = 16, At = Vector3.new(0, 0, 0.4), Turn = 20 },
		{ Kind = 2, High = 10, At = Vector3.new(-2.6, 0, 1.2), Turn = 130 },
		{ Kind = 3, High = 9, At = Vector3.new(2.7, 0, 1.4), Turn = 250 },
	},
	Base = { Kind = 3, High = 2.9, At = Vector3.new(0, 0, 0.2), Turn = 75 },
	Clear = 0.5, BaseClear = 0.12,
	Sunk = 0.14, -- share of their height in the snow
	Color = Color3.fromRGB(176, 220, 240),
	Axe = Vector3.new(0, 3.7, -0.1), -- its grip: it stands upright, blades up
	Lean = Vector3.new(-9, 0, 7), Roll = 90, -- degrees: a little aslant, its broad side to you
	Solid = Vector3.new(4, 10, 4), -- what you bump into
	Stamps = 0.75, -- seconds into the shot "Axe"
	Glow = Color3.fromRGB(255, 170, 74), Range = 12, Bright = 1.1,
}
EmberConfig.Walk = { From = 1.25, Seconds = 2.3, Step = 2.8, Bob = 0.13 } -- seconds into "Axe", how long; studs a step, and up and down

-- Your hand takes it. Seconds before the end of "Axe" it starts out; then it lifts it up before you, turns it, and lets it sink.
EmberConfig.Take = {
	Reach = 0.95, Lift = 1.1,
	Held = Vector3.new(0.85, -1.15, -2.5), Turn = Vector3.new(6, 62, -8),
	Shows = Vector3.new(0, 26, 0), -- degrees it turns while you look at it
	Low = Vector3.new(1.3, -4.4, -1.8), Sinks = 0.9,
}

EmberConfig.Close = 9 -- degrees your view closes in on the giant while it talks
EmberConfig.Gap = Vector3.new(0, 17, 250) -- the forest behind the wall
EmberConfig.Pip = { At = Vector3.new(-3.3, 0, 2.6), Comes = Vector3.new(-5, 0, -14), Runs = 1.9 }

return EmberConfig
