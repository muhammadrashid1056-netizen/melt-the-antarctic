--!strict
-- AshoreStage: scene C2 through your own eyes. You lie on your back on the beach; Pip, a small penguin in a red scarf, pecks you awake
-- and you hold up a hand against him. To your side the ship's radio calls, out of reach, until Pip pushes it over. You answer on your back,
-- get up slowly, look out to sea, and turn round to the two giants in the ice; the title. It ends exactly in the player's own eyes, so
-- the game goes on without a cut (the last shot is Free). CutscenePlayer opens it, asks for every frame (Step) and closes it.
-- Everything stands where the player does, so each one in a party wakes at their own place. Radio and Pip are on this client only; the
-- light is that of the zone. The models (ReplicatedStorage.KettleStage) are free ones, listed in CreditsConfig. Values: AshoreConfig.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AshoreConfig = require(ReplicatedStorage.Shared.Config.AshoreConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local HeadMotion = require(script.Parent.HeadMotion)
local HandRig = require(script.Parent.HandRig)
local PipController = require(script.Parent.PipController)
local PipRig = require(script.Parent.PipRig)
local SoundController = require(script.Parent.SoundController)

local AshoreStage = {}

type View = { CFrame: CFrame, Lens: number, Cover: number, CoverColor: Color3 }
type Set = {
	Folder: Folder,
	Ground: CFrame, -- where the player stands, looking out to sea
	Eyes: CFrame, -- their own eyes, looking out to sea
	Radio: BasePart?,
	Lamp: PointLight?,
	Pip: PipRig.PipRig?,
	Chirped: number, -- when Pip last cheeped (Clock)
	Far: CFrame, -- the radio, before and after Pip has pushed it
	Near: CFrame,
	Hand: HandRig.HandRig?,
	Glow: Highlight?,
	Shot: string,
	Done: { [string]: boolean }, -- what has happened in this shot
	Clock: number,
	Dt: number,
	View: Vector3, -- where your eyes were a frame ago: what Pip looks at
	Talks: boolean, -- Juno, on the radio
	Off: number, -- seconds Pip has waited for you
	Head: HeadMotion.HeadMotion,
	Away: { Instance }, -- the wreck, while this scene keeps it out of sight
}

local BLACK = Color3.new(0, 0, 0)
local EYES, RADIO, PIP = AshoreConfig.Eyes, AshoreConfig.Radio, AshoreConfig.Pip
local BEDS = { "ShoreSwell", "ShoreWind", "RadioStatic", "DeepRumble" }

local player = Players.LocalPlayer
local set: Set? = nil

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

local function lerp(a: number, b: number, way: number): number
	return a + (b - a) * way
end

local function once(now: Set, name: string, when: boolean, run: () -> ())
	if when and not now.Done[name] then
		now.Done[name] = true
		run()
	end
end

local function turned(degrees: Vector3): CFrame
	return CFrame.fromOrientation(math.rad(degrees.X), math.rad(degrees.Y), math.rad(degrees.Z))
end

-- Players are not in the picture: they all stand on the beach already.
local function showPlayers(shown: boolean)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		for _, part in if character then character:GetDescendants() else {} do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = if shown and other ~= player then 0 else 1
			end
		end
	end
end

local function groundAt(place: Vector3): Vector3
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(place + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position else place
end

local function build(): Set
	local folder = Instance.new("Folder")
	folder.Name = "Ashore"
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = AshoreConfig.Shore + Vector3.new(0, 3.9, 0)
	if root and root:IsA("BasePart") and (root.Position - AshoreConfig.Shore).Magnitude < AshoreConfig.Near then
		at = root.Position
	end
	local ground = CFrame.lookAlong(groundAt(at), AshoreConfig.Sea)
	local function place(offset: Vector3): CFrame
		return ground * CFrame.new(offset.X, 0, -offset.Z)
	end
	local models = ReplicatedStorage:FindFirstChild(AshoreConfig.Folder)
	local source = models and models:FindFirstChild("Radio")
	local function lying(offset: Vector3): CFrame
		return CFrame.new(groundAt(place(offset).Position) + Vector3.new(0, offset.Y, 0)) * ground.Rotation * turned(RADIO.Lean)
	end
	local far = lying(RADIO.Far)
	local radio: BasePart?, lamp: PointLight? = nil, nil
	if source and source:IsA("BasePart") then
		local new = source:Clone()
		new.Size *= RADIO.Scale
		new.CFrame = far
		new.Parent = folder
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = RADIO.Lit, 5, 0
		light.Parent = new
		radio, lamp = new, light
	end
	local rig: PipRig.PipRig? = nil
	local pip = models and models:FindFirstChild("Pip")
	if pip and pip:IsA("Model") then
		local new = pip:Clone()
		new.Parent = folder
		rig = PipRig.new(new)
	end
	folder.Parent = workspace
	return {
		Folder = folder, Ground = ground, Eyes = CFrame.lookAlong(at + Vector3.new(0, 1.5, 0), AshoreConfig.Sea),
		Radio = radio, Lamp = lamp, Pip = rig, Chirped = -99, Far = far, Near = lying(RADIO.Near), Shot = "", Done = {}, Clock = 0,
		Dt = 0, View = at, Talks = false, Off = 0, Away = {}, Head = HeadMotion.new(),
	}
end

local function spot(now: Set, offset: Vector3): Vector3
	return (now.Ground * CFrame.new(offset.X, offset.Y, -offset.Z)).Position
end

-- Your hand -------------------------------------------------------------------------

-- The same place, but at least so high over the snow: your arm never goes into it.
local function above(point: Vector3, least: number): Vector3
	local floor = groundAt(point).Y + least
	return if point.Y < floor then Vector3.new(point.X, floor, point.Z) else point
end

-- Where your arm comes from and which way the elbow points. `low` 1: you lie on your side and it goes out flat over the snow, level
-- with the ground however your head is tilted; 0: as you sit or stand.
local function armOf(eyes: CFrame, low: number): (Vector3, Vector3)
	local arm = AshoreConfig.Arm
	local flat = CFrame.lookAlong(eyes.Position, Vector3.new(eyes.LookVector.X, 0, eyes.LookVector.Z) + Vector3.new(0, 0, 1e-4))
	local shoulder = above(flat * arm.From, arm.Shoulder)
	return (eyes * RADIO.Shoulder):Lerp(shoulder, low), eyes:VectorToWorldSpace(Vector3.new(0.5, -1, 0.3)):Lerp(flat:VectorToWorldSpace(arm.Elbow), low)
end

local function handOf(now: Set): HandRig.HandRig?
	now.Hand = now.Hand or HandRig.new(now.Folder)
	return now.Hand
end

-- The fist round the lower half of the radio, or as it lies in the snow (`low` 0) round what sticks out.
local function gripOf(radio: BasePart, at: CFrame, low: number): CFrame
	return at * CFrame.new(0, -radio.Size.Y * lerp(-0.03, 0.3, low), 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.Angles(0, 0, math.pi / 2)
end

local function grip(now: Set, eyes: CFrame, at: CFrame, low: number)
	local hand = handOf(now)
	if hand then
		local shoulder, elbow = armOf(eyes, low)
		hand:Update(at.Rotation + above(at.Position, AshoreConfig.Arm.Hand), shoulder, elbow)
	end
end

-- The radio in your hand. `up`: 0 out of the picture, 1 before you.
local function hold(now: Set, eyes: CFrame, up: number, from: CFrame?, way: number?)
	local radio = now.Radio
	if not radio then
		return
	end
	local t = now.Clock
	local drift = Vector3.new(math.noise(t * 0.5, 3), math.noise(t * 0.6, 7), 0) * 0.05
	local held = eyes * CFrame.new(RADIO.Low:Lerp(RADIO.Held, up) + drift) * turned(RADIO.HeldTurn)
	radio.CFrame = if from and way then from:Lerp(held, way) + Vector3.new(0, 0.45 * math.sin(way * math.pi), 0) else held -- up out of the snow first
	grip(now, eyes, gripOf(radio, radio.CFrame, way or 1), if way then 1 - ease((way - 0.35) / 0.5) else 0)
end

-- Through places with a time each, without a stop on the way (a cubic curve; it starts and ends at rest).
local function along(keys: { { any } }, field: number, t: number): Vector3
	if t <= keys[1][1] then
		return keys[1][field]
	end
	local function slope(index: number): Vector3
		local before, after = keys[index - 1], keys[index + 1]
		return if before and after then (after[field] - before[field]) / (after[1] - before[1]) else Vector3.zero
	end
	for index = 1, #keys - 1 do
		local from, to = keys[index], keys[index + 1]
		if t < to[1] then
			local long = to[1] - from[1]
			local x = (t - from[1]) / long
			local x2, x3 = x * x, x * x * x
			return from[field] * (2 * x3 - 3 * x2 + 1) + slope(index) * long * (x3 - 2 * x2 + x) + to[field] * (3 * x2 - 2 * x3) + slope(index + 1) * long * (x3 - x2)
		end
	end
	return keys[#keys][field]
end

-- Your empty hand comes up, moves Pip aside and sinks again. Returns how far it has pushed him, in studs to your left.
local function sweep(now: Set, eyes: CFrame, into: number): number
	local keys = AshoreConfig.Sweep
	local place = along(keys, 2, into)
	local hand = handOf(now)
	if hand then
		hand:Reach(eyes * CFrame.new(place) * turned(along(keys, 3, into)), eyes * AshoreConfig.SweepFrom, eyes:VectorToWorldSpace(Vector3.new(0.35, -0.5, 0.8)))
	end
	return if into < PIP.Meets then 0 else math.clamp(keys[2][2].X - along(keys, 2, math.min(into, keys[3][1])).X, 0, 2) * 0.82 -- he gives way a little, so it stays against him
end

-- Stretched out to the radio, and short of it. `out`: 0 to 1, and a little over when it strains.
local function reach(now: Set, eyes: CFrame, out: number, strain: number)
	local hand = handOf(now)
	if hand then
		local config = AshoreConfig.Reach
		local goal = now.Far.Position + Vector3.new(0, config.Past.Y, 0) - now.Ground.LookVector * -config.Past.Z
		local from = eyes * config.From
		local way = goal - from
		local place = above(from, config.Height):Lerp(goal - way.Unit * config.Short, out) + way.Unit * config.Strain * strain + Vector3.new(0, 0.25 * math.sin(out * math.pi), 0)
		place = above(place, config.Height)
		local shoulder, elbow = armOf(eyes, 1)
		hand:Reach(CFrame.lookAt(place, Vector3.new(goal.X, place.Y - 0.05, goal.Z)) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.Angles(0, math.rad(config.Roll), 0), shoulder, elbow)
	end
end

-- Pip -------------------------------------------------------------------------------

-- `offset` on the ground, `facing` another place his feet point to. He looks at you, unless told otherwise.
local function putPip(now: Set, offset: Vector3, facing: Vector3, act: { [string]: any }?)
	local pip = now.Pip
	if not pip then
		return
	end
	local at, to = spot(now, offset), spot(now, facing)
	to = Vector3.new(to.X, at.Y, to.Z)
	local does = (act or {}) :: any
	does.Feet = CFrame.lookAt(at, if (to - at).Magnitude > 0.01 then to else at + now.Ground.LookVector)
	does.Look = does.Look or now.View
	does.Chirp = now.Clock - now.Chirped
	pip:Update(now.Clock, now.Dt, does)
end

-- Up to 1 and down again between two moments.
local function between(t: number, from: number, to: number, soft: number): number
	return ease((t - from) / soft) * (1 - ease((t - to + soft) / soft))
end

-- One peck: he draws back (-1), strikes (1) and comes up again. `t`: seconds since the blow began.
local function pecking(t: number): number
	local back = PIP.Draw
	if t < -back or t > 0.32 then
		return 0
	elseif t < 0 then
		return -ease((t + back) / (back * 0.8))
	elseif t < 0.09 then
		return lerp(-1, 1, ease(t / 0.09))
	end
	return 1 - ease((t - 0.09) / 0.23)
end

-- A place on the way through these points, at an even pace, and one a little further on.
local function along(points: { Vector3 }, way: number): (Vector3, Vector3)
	local total = 0
	for index = 2, #points do
		total += (points[index] - points[index - 1]).Magnitude
	end
	local function at(length: number): Vector3
		for index = 2, #points do
			local piece = points[index] - points[index - 1]
			if length <= piece.Magnitude or index == #points then
				return points[index - 1] + piece.Unit * length
			end
			length -= piece.Magnitude
		end
		return points[1]
	end
	-- The mean over a stretch rounds the corners.
	local function smooth(length: number): Vector3
		local sum = Vector3.zero
		for shift = -2, 2 do
			sum += at(math.clamp(length + shift * 0.25, 0, total))
		end
		return sum / 5
	end
	local length = math.clamp(way, 0, 1) * total
	return smooth(length), smooth(length) + (smooth(length + 0.3) - smooth(length - 0.3)).Unit
end

local function walkPip(now: Set, points: { Vector3 }, way: number, ends: Vector3, act: { [string]: any }?)
	local does = act or {}
	if way <= 0 or way >= 1 then
		putPip(now, points[if way <= 0 then 1 else #points], ends, does)
		return
	end
	local at, to = along(points, way)
	if way > 0.85 then
		to = to:Lerp(at + (ends - at).Unit, (way - 0.85) / 0.15)
	end
	does.Walk = ease(way / 0.04) * (1 - ease((way - 0.96) / 0.04))
	does.Look = does.Look or (spot(now, to) + Vector3.new(0, 0.9, 0))
	putPip(now, at, to, does)
	local pip = now.Pip
	if pip then
		once(now, "step" .. pip:GetSteps(), true, function()
			SoundController.Play("PipStep")
		end)
	end
end

local function chirp(now: Set, name: string, when: boolean)
	once(now, name, when, function()
		now.Chirped = now.Clock
		SoundController.Play("PipChirp")
	end)
end

-- Your eyes -------------------------------------------------------------------------

-- On your back, looking up, your feet to the sea.
local function lying(now: Set): CFrame
	return CFrame.new(spot(now, EYES.Lie)) * now.Ground.Rotation * CFrame.Angles(math.rad(EYES.Up), 0, 0)
end

-- Your head turned to the radio: between where it lay and where it comes to. `up`: you look up from it, at Pip behind it.
local function aside(now: Set, near: number, up: number?): CFrame
	local goal = now.Far.Position:Lerp(now.Near.Position, near * 0.75) + Vector3.new(0, 0.25, 0)
	goal = goal:Lerp(spot(now, PIP.Round[#PIP.Round]) + Vector3.new(0, 1.1, 0), (up or 0) * 0.6)
	return CFrame.lookAt(spot(now, EYES.Side), goal) * CFrame.Angles(0, 0, math.rad(EYES.Roll))
end

-- Your own eyes, turned `round` of the way from the sea to the giants, looking up so many degrees.
local function standing(now: Set, round: number, up: number): CFrame
	local look = CFrame.new(now.Eyes.Position) * now.Eyes.Rotation * CFrame.Angles(0, -math.pi * round, 0) * CFrame.Angles(math.rad(up), 0, 0)
	return look * CFrame.new(0, 0, 0.5) -- half a stud back, as the camera script has it in first person
end

-- He waits where the shot "Turn" left him, looks at you, and now and then hops: come on!
local function waits(now: Set)
	local from = PIP.Ahead[#PIP.Ahead]
	local t = now.Off
	local joy = between(t % 2.6, 0, 1, 0.15)
	putPip(now, from, Vector3.zero, { Face = if joy > 0.1 then "Happy" else nil, Flap = joy, Jump = math.abs(math.sin(t * 6.5)) * 0.25 * joy })
end

-- Getting up is work: a first push of `first` (of the whole way), a moment to gather yourself, and the rest.
local function pushes(x: number, first: number): number
	return first * ease(x / 0.42) + (1 - first) * ease((x - 0.48) / 0.52)
end

type Shot = (now: Set, into: number, lasts: number) -> (CFrame, number?)
local SHOTS: { [string]: Shot } = {
	Wake = function(now, into, lasts)
		once(now, "sounds", true, function()
			SoundController.Bed("ShoreSwell", 1, 3)
			SoundController.Bed("ShoreWind", 1, 4)
		end)
		once(now, "crackle", into > lasts - 1.9, function()
			SoundController.Bed("RadioStatic", 1, 0.8)
		end)
		-- Your eyes open a little, fall shut, and open.
		local open = if into < 2.5 then 0.55 * ease((into - 1.1) / 0.7) * (1 - ease((into - 1.9) / 0.5)) else ease((into - 2.7) / 0.9)
		-- You look down your nose at him, and up again when he is gone.
		local down = ease((into - PIP.Comes - 0.2) / 0.9) * (1 - ease((into - PIP.Gone) / 1.1))
		local after = ease((into - PIP.Meets) / 0.9) * (1 - ease((into - PIP.Gone) / 1.1)) -- you look after him
		local eyes = (lying(now) + Vector3.new(0, PIP.Raise * down, 0)) * CFrame.Angles(math.rad(-PIP.Tilt) * down, 0, 0)
		local at = now.Head:Step(eyes * CFrame.fromOrientation(math.rad(-4) * after, math.rad(PIP.Follow) * after, math.rad(3) * after), now.Dt)
		-- Pip comes, cocks his head at you, and pecks.
		local peck, hits = 0, 0
		for index, when in PIP.Pecks do
			local part = pecking(into - when)
			if math.abs(part) > math.abs(peck) then
				peck = part
			end
			local since = math.max(into - when - 0.05, 0) / 0.085
			hits += since * math.exp(1 - since) -- pushed back quickly, and slowly forward again
			once(now, "peck" .. index, into > when + 0.07, function()
				SoundController.Play("PipPeck")
			end)
		end
		chirp(now, "hello", into > PIP.Comes + 0.55)
		chirp(now, "hey", into > PIP.Backs)
		-- Your hand: it takes him along, he braces, hops off flapping, shakes himself, and then hears the radio too.
		local pushed = sweep(now, eyes, into)
		local leans = between(into, PIP.Meets - 0.1, PIP.Backs + 0.25, 0.25)
		local comes, backs = ease((into - PIP.Comes) / 0.9), ease((into - PIP.Backs) / 0.6)
		local near = comes * (1 - backs)
		local scared = between(into, PIP.Backs, PIP.Backs + 1, 0.15)
		putPip(now, PIP.Back:Lerp(PIP.Beside - Vector3.new(pushed, 0, 0), near), Vector3.new(0, 0, -1), {
			Walk = between(into, PIP.Comes, PIP.Comes + 0.9, 0.2),
			Lean = PIP.Lean * near,
			Peck = peck,
			Cock = 16 * between(into, PIP.Comes + 0.6, PIP.Pecks[1], 0.2) - 18 * between(into, PIP.Pecks[2] + 0.35, PIP.Pecks[3], 0.15) + 14 * leans,
			Crouch = 0.35 * leans,
			Jump = math.sin(math.clamp((into - PIP.Backs) / 0.6, 0, 1) * math.pi) * 0.4 + math.sin(math.clamp((into - PIP.Comes - 0.25) / 0.45, 0, 1) * math.pi) * 0.35,
			Flap = math.max(scared, 0.45 * leans),
			-- You don't wake up! Then: a hand! And shaking makes him dizzy.
			Face = if into > PIP.Pecks[2] + 0.35 and into < PIP.Pecks[3] + 0.15 then "Annoyed" elseif into > PIP.Meets - 0.25 and into < PIP.Backs + 0.1 then "Surprised" elseif scared > 0.1 then "Scared" elseif into > PIP.Shakes + 0.6 and into < PIP.Shakes + 1.2 then "Dizzy" else nil,
			Shake = into - PIP.Shakes,
			Look = if into > lasts - 1.6 then now.Far.Position else nil,
			Still = near,
		})
		-- Your head gives way a little at every peck.
		local flinch = math.min(hits, 1.2)
		return at * CFrame.Angles(math.rad(-1.5) * flinch, math.rad(-2.2) * flinch, math.rad(-1.5) * flinch), 1 - open
	end,
	Call = function(now, into)
		-- Pip pushes: every shove a third of the way.
		local pushed, shoving = 0, 0
		for index, when in PIP.Shoves do
			local part = math.clamp((into - when) / PIP.Shove, 0, 1)
			pushed += ease(part) / #PIP.Shoves
			shoving = math.max(shoving, math.sin(part * math.pi))
			once(now, "shove" .. index, part > 0, function()
				SoundController.Play("PipPush")
			end)
		end
		local radio = now.Radio
		if radio then
			radio.CFrame = now.Far:Lerp(now.Near, pushed) * CFrame.Angles(0, 0, math.rad(4) * shoving)
		end
		local arm = AshoreConfig.Reach
		local slow = arm.Slow
		local proud = PIP.Shoves[#PIP.Shoves] + PIP.Shove + 0.2
		chirp(now, "mine", into > PIP.Walks[2] + 0.1)
		chirp(now, "there", into > proud)
		-- You see him behind the radio, and look back to it as it comes.
		local sees = between(into, arm.Sees, PIP.Shoves[1] + 0.5, 0.5)
		local round = arm.Listens * ease((into - arm.Hears) / slow.Hear) + (1 - arm.Listens) * ease((into - arm.Turns) / slow.Turn)
		local at = now.Head:Step(lying(now):Lerp(aside(now, pushed, sees), round), now.Dt)
		local far = now.Far.Position
		if into < PIP.Walks[2] then
			-- He looks at the radio, at you, how you reach for it: and runs.
			walkPip(now, PIP.Round, (into - PIP.Walks[1]) / (PIP.Walks[2] - PIP.Walks[1]), Vector3.zero, {
				Look = if into < 1.5 or (into > 3 and into < 4.6) or (into > PIP.Walks[1] - 0.5 and into < PIP.Walks[1] + 0.3) or into > PIP.Walks[2] - 0.8 then far elseif into < PIP.Walks[1] then now.View else nil,
				Face = if into > PIP.Walks[1] - 0.3 then "Determined" else nil,
				Flap = 0.3 * between(into, PIP.Walks[1], PIP.Walks[2], 0.3),
			})
		else
			local joy = between(into, proud, proud + 1.1, 0.15)
			local waits = into < PIP.Shoves[1]
			putPip(now, RADIO.Far:Lerp(RADIO.Near, pushed) * Vector3.new(1, 0, 1) + Vector3.new(lerp(PIP.Round[#PIP.Round].X - RADIO.Far.X, PIP.Behind, ease((into - PIP.Shoves[1] + 0.4) / 0.35)), 0, 0), Vector3.new(-2, 0, 0.5), {
				Push = ease(shoving * 1.6),
				Look = if shoving > 0.1 or waits and into > PIP.Shoves[1] - 0.35 then now.Near.Position else nil,
				Face = if waits then (if into < PIP.Shoves[1] - 0.35 then "Happy" else "Determined") elseif into < proud - 0.2 then "Effort" elseif joy > 0.1 then "Happy" else "Wink",
				Flap = joy,
				Jump = math.abs(math.sin((into - proud) * 8)) * 0.12 * joy,
			})
		end
		-- You reach for it, and strain, and only let your arm sink when you have seen him.
		local out = ease((into - arm.Out) / slow.Out) * (1 - ease((into - arm.Sinks) / slow.Sink))
		local strain = 0
		for _, when in arm.Strains do
			strain = math.max(strain, ease((into - when) / 0.45) * (1 - ease((into - when - 0.7) / 0.45)))
		end
		reach(now, at, out, strain * out)
		return at, 0
	end,
	Grab = function(now)
		local at = now.Head:Step(aside(now, 1), now.Dt)
		local radio = now.Radio
		if radio then
			radio.CFrame = now.Near
		end
		-- He waits: looks at it, looks at you, and treads from foot to foot.
		local t = now.Clock
		putPip(now, PIP.Feet[1], Vector3.zero, {
			Look = if t % 2.2 < 0.9 then now.Near.Position else nil,
			Walk = 0.35,
			Face = "Pleading",
			Cock = 10 * math.sin(t * 2.8),
		})
		reach(now, at, 0, 0)
		return at, 0
	end,
	Take = function(now, into, lasts)
		local arm = AshoreConfig.Reach
		local there = ease(into / arm.Grasp) -- your hand gets to it ...
		local back = ease((into - arm.Grasp - 0.1) / arm.Back) -- ... and you roll on your back again, with it over you
		once(now, "grip", into > arm.Grasp - 0.05, function()
			SoundController.Play("RadioGrip")
			SoundController.Bed("RadioStatic", 0.45, 1.5)
		end)
		local at = now.Head:Step(aside(now, 1):Lerp(lying(now), back), now.Dt)
		local radio = now.Radio
		if radio then
			if back > 0 then
				hold(now, at, 1, now.Near, back)
			else
				radio.CFrame = now.Near
				local goal = gripOf(radio, now.Near, 0)
				grip(now, at, (goal.Rotation + at * AshoreConfig.Reach.From):Lerp(goal, there), 1)
			end
		end
		putPip(now, PIP.Feet[1], Vector3.zero, { Look = if radio then radio.Position else nil, Face = if into > arm.Grasp and into < arm.Grasp + 0.9 then "Surprised" elseif into >= arm.Grasp + 0.9 then "Happy" else "Pleading" })
		return at, 0
	end,
	Rise = function(now, into, lasts)
		-- On your back for her first words; then you sit up, and get to your feet, slowly, and the sea comes into sight.
		local sit = pushes((into - 7) / 5, 0.38) -- up on your elbow, and up
		local stand = pushes((into - 14) / 7.4, 0.45) -- on one knee, and up
		local toElbow, toKnee = between(into, 7.3, 11.2, 1.4), between(into, 14.3, 20, 1.6) -- you lean to the side you push from
		local seated = CFrame.new(spot(now, EYES.Sit)) * now.Ground.Rotation * CFrame.Angles(0, math.rad(-5), 0) * CFrame.Angles(math.rad(-9), 0, 0)
		local at = lying(now):Lerp(seated, sit)
		local look = ease((into - 21.4) / 1.9) * (1 - ease((into - lasts + 3.4) / 2.2)) -- you see the wreck, stay on it, and look away
		local up = standing(now, 0, 0) * CFrame.Angles(0, math.rad(AshoreConfig.WreckLook) * look, 0)
		at = at:Lerp(up, stand) * CFrame.new(0.22 * toKnee - 0.16 * toElbow, 0, 0) * CFrame.Angles(math.sin(stand * math.pi) * -0.13 - 0.05 * toElbow, 0.05 * toElbow - 0.04 * toKnee, 0.07 * toElbow - 0.06 * toKnee)
		at = now.Head:Step(at, now.Dt)
		hold(now, at, 1)
		-- Pip is glad with you, comes to your feet, listens, tidies his feathers, cheers you on as you stand, and looks out to sea with you.
		local voice = if now.Radio and now.Talks then now.Radio.Position else nil
		if into < 6 then
			local joy = between(into, 0.5, 1.9, 0.2)
			walkPip(now, PIP.Feet, (into - 2) / 4, Vector3.zero, { Glad = joy, Flap = joy, Jump = math.abs(math.sin(into * 7)) * 0.13 * joy })
			chirp(now, "alive", into > 0.6)
		else
			local turn = ease((into - 21) / 1.2)
			local preen = between(into, 9.2, 11.6, 0.35)
			local cheer = between(into, 15, 16.6, 0.2)
			local own = PIP.Feet[#PIP.Feet]
			local look = if preen > 0.3 then spot(now, own + Vector3.new(0.8, 0.45, 0.35)) elseif into > 21 and into < 26 then spot(now, Vector3.new(-3, 3, 40)) elseif into > 28.5 then nil else voice
			putPip(now, own, Vector3.zero:Lerp(Vector3.new(-3, 0, 12), turn), {
				Look = look,
				Walk = math.sin(turn * math.pi),
				Crouch = 0.5 * between(into, 6.5, 14.5, 0.6),
				Open = preen * (0.35 + 0.35 * math.sin(into * 22)),
				Shake = into - 12,
				-- Poor Juno, all by herself; then his feathers; up you get! And a wink: this way.
				Face = if into < 9 then "Pleading" elseif into < 11.6 then "Content" elseif into > 12.8 and into < 14.6 then "Love" elseif cheer > 0.1 then "Happy" elseif into > 29 and into < 30.6 then "Happy" elseif into >= 30.6 and into < 32 then "Wink" else nil,
				Flap = cheer,
				Jump = math.abs(math.sin(into * 7)) * 0.14 * cheer,
				Still = preen,
			})
			chirp(now, "up", into > 15.1)
			chirp(now, "sea", into > 29.2)
		end
		return at, 0
	end,
	Turn = function(now, into)
		once(now, "low", into > 1.5, function()
			SoundController.Bed("RadioStatic", 0, 1.5)
			SoundController.Bed("DeepRumble", 0.7, 2)
		end)
		local pulse = AshoreConfig.Pulse
		once(now, "pulse", into > pulse.At, function()
			SoundController.Bed("DeepRumble", 1.3, pulse.Seconds / 2)
			local mountain = workspace:FindFirstChild("FarMountain", true)
			if mountain then
				local glow = Instance.new("Highlight")
				glow.FillColor = pulse.Color
				glow.OutlineTransparency = 1
				glow.FillTransparency = 1
				glow.DepthMode = Enum.HighlightDepthMode.Occluded
				glow.Adornee = mountain
				glow.Parent = now.Folder
				now.Glow = glow
			end
		end)
		if now.Glow then
			now.Glow.FillTransparency = 1 - (1 - pulse.Most) * math.sin(math.clamp((into - pulse.At) / pulse.Seconds, 0, 1) * math.pi) ^ 2
		end
		-- Your head goes first, your feet come after it; then you look up.
		local round = 0.52 * ease(into / 2) + 0.48 * ease((into - 1.35) / 2.3)
		local at = now.Head:Step(standing(now, round, lerp(0, AshoreConfig.Ahead, ease((into - 2.3) / 1.9))), now.Dt)
		hold(now, at, 1 - ease((into - 0.6) / 1.6))
		-- He runs ahead, turns round to you, and hops: come on!
		local joy = ease((into - 4) / 0.2)
		walkPip(now, PIP.Ahead, into / 3.9, Vector3.zero, { Face = if joy > 0.5 then "Happy" else "Determined", Flap = math.max(joy, between(into, 0.4, 3.6, 0.4) * 0.35), Jump = math.abs(math.sin((into - 4) * 6.5)) * 0.28 * joy })
		chirp(now, "look", into > 4)
		return at, 0
	end,
	Title = function(now, into, lasts)
		once(now, "quiet", true, function()
			SoundController.Stop("RadioStatic", 0.6)
		end)
		once(now, "fade", into > lasts - 2, function()
			SoundController.Bed("ShoreSwell", 0, 2)
			SoundController.Bed("ShoreWind", 0, 2)
		end)
		-- Over the giants: nothing gets dark, and the game goes on from this very picture.
		now.Off = into
		waits(now)
		local at = now.Head:Step(standing(now, 1, AshoreConfig.Ahead), now.Dt, 1 - ease((into - lasts + 1.6) / 1.45))
		hold(now, at, 0)
		return at, 0
	end,
}

function AshoreStage.Open()
	AshoreStage.Close()
	set = build()
end

-- What CutscenePlayer loads, and looks at behind the black, before the scene: Pip face to face, the radio, the sea with the wreck, the giants.
function AshoreStage.Warm(): ({ Instance }, { CFrame })
	local now = set :: Set
	putPip(now, PIP.Beside, Vector3.new(0, 0, -1))
	local eyes = lying(now).Position + Vector3.new(0, PIP.Raise, 0)
	local sea = now.Eyes.LookVector
	local things: { Instance } = { now.Folder }
	local wreck = workspace:FindFirstChild(AshoreConfig.Wreck, true)
	if wreck then
		table.insert(things, wreck)
	end
	return things, {
		CFrame.lookAt(eyes, spot(now, PIP.Beside) + Vector3.new(0, 1, 0)),
		lying(now),
		aside(now, 0),
		standing(now, 0, 0) * CFrame.Angles(0, math.rad(AshoreConfig.WreckLook), 0),
		CFrame.lookAlong(now.Eyes.Position, -sea) * CFrame.Angles(math.rad(AshoreConfig.Ahead), 0, 0),
	}
end

-- The wreck is out of sight, on this screen only, until you get up. (Every frame: it may only just be streamed in.)
local function showWreck(now: Set, shown: boolean)
	if shown then
		for _, thing in now.Away do
			if thing:IsA("BasePart") then
				thing.LocalTransparencyModifier = 0
			elseif thing:IsA("ParticleEmitter") or thing:IsA("Light") then
				thing.Enabled = true
			end
		end
		table.clear(now.Away)
		return
	end
	local wreck = workspace:FindFirstChild(AshoreConfig.Wreck, true)
	for _, thing in if wreck then wreck:GetDescendants() else {} do
		if thing:IsA("BasePart") and thing.LocalTransparencyModifier < 1 then
			thing.LocalTransparencyModifier = 1
			table.insert(now.Away, thing)
		elseif (thing:IsA("ParticleEmitter") or thing:IsA("Light")) and thing.Enabled then
			thing.Enabled = false
			if thing:IsA("ParticleEmitter") then
				thing:Clear()
			end
			table.insert(now.Away, thing)
		end
	end
end

function AshoreStage.Step(shot: string, into: number, lasts: number, dt: number, speaker: string?): View
	local now = set :: Set
	now.Clock += dt
	now.Dt = dt
	now.Talks = speaker == "Juno"
	if now.Shot ~= shot then
		now.Shot = shot
		now.Done = {}
		if now.Glow then
			now.Glow:Destroy()
			now.Glow = nil
		end
	end
	if shot == "Go" then
		now.Off += dt
		waits(now)
		return { CFrame = CFrame.identity, Lens = 0, Cover = 0, CoverColor = BLACK } -- the player has the camera
	end
	showPlayers(false)
	showWreck(now, AshoreConfig.WreckFrom[shot] == true)
	local picture = SHOTS[shot]
	local at, cover = now.Eyes, 0
	if picture then
		local shown: number? = nil
		at, shown = picture(now, into, lasts)
		cover = shown or 0
		now.View = at.Position
	end
	if now.Lamp then
		-- It blinks while it calls, and glows with her voice.
		local calls = if speaker == "Juno" then 0.9 + 0.5 * math.noise(now.Clock * 14, 2) elseif now.Clock % 1 < 0.35 then 0.8 else 0.1
		now.Lamp.Brightness = calls * 1.4
	end
	-- Breathing, and a hand that is never quite still; gone when the camera becomes yours.
	local calm = if GuiService.ReducedMotionEnabled then 0 elseif shot == "Title" then 1 - ease((into - lasts + 1.4) / 1.3) else 1
	local t = now.Clock
	at *= CFrame.Angles((math.sin(t * 1.5) * 0.004 + math.noise(t * 0.4, 1) * 0.012) * calm, math.noise(t * 0.35, 5) * 0.014 * calm, math.noise(t * 0.3, 9) * 0.006 * calm)
	return { CFrame = at, Lens = ViewConfig.FieldOfView, Cover = cover, CoverColor = BLACK }
end

function AshoreStage.Close()
	local now = set
	if not now then
		return
	end
	set = nil
	showPlayers(true)
	showWreck(now, true)
	if now.Shot == "Go" then
		-- From here on he is the player's companion.
		local pip = now.Pip
		if pip then
			PipController.Adopt(pip, pip.Model:GetPivot(), now.Clock)
		end
	end
	now.Folder:Destroy()
	for _, name in BEDS do
		SoundController.Stop(name, 0.8)
	end
end

return AshoreStage
