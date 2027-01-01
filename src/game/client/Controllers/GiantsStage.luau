--!strict
-- GiantsStage: scene C3 through your own eyes. You walk in between the two frozen giants while Juno hears their hearts, and Pip runs
-- past you. Then it is your choice, and the game goes on from that very picture (the last shot is Free).
-- CutscenePlayer opens it, asks for every frame (Step) and closes it. It begins in your own eyes too, if you are near and in first
-- person (IsSoft); otherwise a few steps away, out of the dark. The server takes your character to your spot meanwhile (Scene.Spots).
-- The giants and their ice are the real ones of the zone (BeastController, ClearIce). Values: GiantsConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GiantsConfig = require(ReplicatedStorage.Shared.Config.GiantsConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local CameraController = require(script.Parent.CameraController)
local HeadMotion = require(script.Parent.HeadMotion)
local PipController = require(script.Parent.PipController)
local PipRig = require(script.Parent.PipRig)
local SoundController = require(script.Parent.SoundController)

local GiantsStage = {}

type View = { CFrame: CFrame, Lens: number, Cover: number, CoverColor: Color3 }
type Set = {
	Folder: Folder,
	Soft: boolean, -- it begins and ends in the player's own eyes
	Start: CFrame, -- the eyes at the beginning
	Bend: Vector3, -- your way is a curve: from Start, drawn to here, to Eyes
	Eyes: Vector3, -- at your spot
	Ground: Vector3, -- your spot
	Walks: number, -- seconds
	Steps: number, -- of yours, so far
	Pip: PipRig.PipRig?,
	Ahead: Vector3, -- where he stops
	From: Vector3, -- where he comes from
	Chirped: number,
	Shot: string,
	Done: { [string]: boolean },
	Clock: number,
	Dt: number,
	Head: HeadMotion.HeadMotion,
	Seen: Vector3, -- where your eyes were a frame ago
}

local BLACK = Color3.new(0, 0, 0)
local LOOK, PIP, WALK = GiantsConfig.Look, GiantsConfig.Pip, GiantsConfig.Walk
local EYES = 1.5 -- studs from the middle of the body up to the eyes
local BACK = 0.5 -- studs the camera is behind them (as the camera script has it in first person)
local HEIGHT = 3.9 -- studs: the middle of a body over the ground, if it can't be measured

local player = Players.LocalPlayer
local set: Set? = nil

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

-- Up to 1 and down again between two moments.
local function between(t: number, from: number, to: number, soft: number): number
	return ease((t - from) / soft) * (1 - ease((t - to + soft) / soft))
end

local function once(now: Set, name: string, when: boolean, run: () -> ())
	if when and not now.Done[name] then
		now.Done[name] = true
		run()
	end
end

local function rootOf(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Players are not in the picture: they stand right beside you.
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
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(place.X, 10, place.Z), Vector3.new(0, -30, 0), params)
	return if hit then hit.Position else Vector3.new(place.X, 0, place.Z)
end

local function build(index: number): Set
	local camera = workspace.CurrentCamera.CFrame
	local root = rootOf()
	local spot = groundAt(GiantsConfig.Spots[(index - 1) % #GiantsConfig.Spots + 1])
	local height = HEIGHT
	if root then
		local under = root.Position.Y - groundAt(root.Position).Y
		height = if under > 1.5 and under < 8 then under else HEIGHT
	end
	local eyes = spot + Vector3.new(0, height + EYES, 0)
	local soft = root ~= nil and CameraController.IsFirstPerson() and (root.Position - spot).Magnitude < GiantsConfig.Near
	local start = camera * CFrame.new(0, 0, -BACK)
	if not soft then
		local sign = if spot.X < 0 then -1 else 1
		local from = GiantsConfig.From * Vector3.new(sign, 1, 1)
		start = CFrame.lookAt(from + Vector3.new(0, eyes.Y, 0), LOOK.Ahead)
	end
	local a = start.Position
	local bend = a:Lerp(eyes, 0.5)
	local length = ((bend - a).Magnitude + (eyes - bend).Magnitude + (eyes - a).Magnitude) / 2

	local folder = Instance.new("Folder")
	folder.Name = "GiantsStage"
	local rig: PipRig.PipRig? = nil
	local models = ReplicatedStorage:FindFirstChild("KettleStage")
	local pip = models and models:FindFirstChild("Pip")
	if pip and pip:IsA("Model") and player:GetAttribute("HasPip") ~= false then
		local new = pip:Clone()
		new.Parent = folder
		rig = PipRig.new(new)
	end
	folder.Parent = workspace
	local comes = if length > 20 then a:Lerp(bend, 0.7):Lerp(bend:Lerp(eyes, 0.7), 0.7) + Vector3.new(0.8, 0, 0) else spot + PIP.Behind
	return {
		Folder = folder, Soft = soft, Start = start, Bend = bend, Eyes = eyes, Ground = spot,
		Walks = math.clamp(length / WALK.Speed, WALK.Least, WALK.Most), Steps = 0,
		Pip = rig, Ahead = groundAt(spot + PIP.Ahead), From = groundAt(comes), Chirped = -99,
		Shot = "", Done = {}, Clock = 0, Dt = 0, Head = HeadMotion.new(), Seen = start.Position,
	}
end

-- Your eyes --------------------------------------------------------------------------

local function facing(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(Vector3.zero, to - from)
end

local function seen(eyes: Vector3, turned: CFrame): CFrame
	return CFrame.new(eyes) * turned * CFrame.new(0, 0, BACK)
end

-- Pip ---------------------------------------------------------------------------------

local function putPip(now: Set, at: Vector3, toward: Vector3, act: { [string]: any })
	local pip = now.Pip
	if not pip then
		return
	end
	local does = act :: any
	local flat = Vector3.new(toward.X - at.X, 0, toward.Z - at.Z)
	does.Feet = CFrame.lookAlong(at, if flat.Magnitude > 0.05 then flat.Unit else Vector3.zAxis)
	does.Look = does.Look or now.Seen
	does.Chirp = now.Clock - now.Chirped
	pip:Update(now.Clock, now.Dt, does)
	if (does.Walk or 0) > 0.3 then
		once(now, "pip" .. pip:GetSteps(), true, function()
			SoundController.Play("PipStep")
		end)
	end
end

local function chirp(now: Set, name: string, when: boolean, loudness: number?)
	once(now, name, when, function()
		now.Chirped = now.Clock
		SoundController.Play("PipChirp", nil, loudness)
	end)
end

-- The shots ----------------------------------------------------------------------------

type Shot = (now: Set, into: number, lasts: number) -> CFrame
local SHOTS: { [string]: Shot } = {
	Near = function(now, into, lasts)
		once(now, "low", true, function()
			SoundController.Bed("DeepRumble", 0.55, 3)
		end)
		once(now, "hearts", into > 2.2, function()
			SoundController.Play("GiantHeart")
		end)
		local a, b, c = now.Start.Position, now.Bend, now.Eyes
		local time = math.clamp(into / now.Walks, 0, 1)
		local way = ease(time) * 0.6 + time * 0.4 -- you set off and stop softly, but mostly just walk
		way = if time < 0.15 then way * ease(time / 0.15 * 0.5 + 0.5) * ease(time / 0.1) else way
		local eyes = a:Lerp(b, way):Lerp(b:Lerp(c, way), way)
		-- You look where you go, then up: the claw, and over to the tusk.
		local up = ease((time - 0.55) / 0.5)
		local over = ease((into - now.Walks - 0.1) / math.max(lasts - now.Walks - 0.4, 0.6))
		local goal = LOOK.Ahead:Lerp(LOOK.Claw:Lerp(LOOK.Tusk, over), up)
		local turned = now.Start.Rotation:Lerp(facing(eyes, goal), ease((into - 0.05) / 1.5))
		local moving = between(time, 0.02, 0.98, 0.15)
		local gone = way * ((b - a).Magnitude + (c - b).Magnitude) / WALK.Stride
		if math.floor(gone) > now.Steps then
			now.Steps = math.floor(gone)
			SoundController.Play("SnowStep")
		end
		local phase = gone * math.pi
		local head = now.Head:Step(seen(eyes, turned), now.Dt) * CFrame.new(0, -WALK.Bob * math.abs(math.cos(phase)) * moving, 0) * CFrame.Angles(0, 0, math.rad(WALK.Roll) * math.sin(phase) * moving)
		-- Pip runs past you.
		local runs = math.max(now.Walks * PIP.Passes, 0.5)
		local there = math.clamp((into - runs) / PIP.Runs, 0, 1)
		local pace = there * 0.5 + ease(there) * 0.5
		local past = now.Ground + Vector3.new(2.6, 0, 3)
		local at = now.From:Lerp(past, pace):Lerp(past:Lerp(now.Ahead, pace), pace)
		local on = now.From:Lerp(past, pace + 0.03):Lerp(past:Lerp(now.Ahead, pace + 0.03), pace + 0.03)
		local going = there > 0 and there < 1
		putPip(now, at, if going then at + (on - at) else now.Ahead + Vector3.zAxis, {
			Walk = if going then 1 - ease((there - 0.93) / 0.07) else 0,
			Flap = if going then 0.35 else 0,
			Face = if going then "Determined" else nil,
			Look = at + Vector3.new(0, if going then 1 else 14, 12),
		})
		return head
	end,
	Choice = function(now, into, lasts)
		once(now, "quiet", into > lasts - 2, function()
			SoundController.Bed("DeepRumble", 0, 2)
			SoundController.Stop("GiantHeart", 2)
		end)
		-- Into your own eyes, exactly.
		local root = rootOf()
		local own = now.Eyes
		if root and (root.Position - now.Eyes).Magnitude < 6 then
			own = now.Eyes:Lerp(root.Position + Vector3.new(0, EYES, 0), ease(into / 1.5))
		end
		local goal = LOOK.Tusk:Lerp(LOOK.Both, ease(into / 1.7))
		local head = now.Head:Step(seen(own, facing(own, goal)), now.Dt, 1 - ease((into - lasts + 1.6) / 1.45))
		-- Pip turns round to you.
		local round = ease((into - PIP.Turns) / 0.6)
		local there = now.Ahead + Vector3.zAxis
		putPip(now, now.Ahead, there:Lerp(there + Vector3.xAxis, math.sin(round * math.pi)):Lerp(now.Ground, round), {
			Walk = between(into, PIP.Turns, PIP.Turns + 0.6, 0.12),
			Face = if into > PIP.Turns + 0.5 and into < PIP.Turns + 1.9 then "Happy" else nil,
			Look = if round < 0.2 then LOOK.Both else nil,
			Cock = 10 * round * (1 - ease((into - lasts + 0.9) / 0.8)),
		})
		return head
	end,
}

function GiantsStage.Open(index: number?)
	GiantsStage.Close()
	set = build(index or 1)
end

-- It goes on from what the player sees: no black before it.
function GiantsStage.IsSoft(): boolean
	return set ~= nil and set.Soft
end

-- For those it does begin in the dark for.
function GiantsStage.Warm(): ({ Instance }, { CFrame })
	local now = set :: Set
	return { now.Folder }, {
		now.Start,
		seen(now.Eyes, facing(now.Eyes, LOOK.Claw)),
		seen(now.Eyes, facing(now.Eyes, LOOK.Both)),
	}
end

function GiantsStage.Step(shot: string, into: number, lasts: number, dt: number): View
	local now = set :: Set
	now.Clock += dt
	now.Dt = dt
	if now.Shot ~= shot then
		now.Shot = shot
		now.Done = {}
	end
	-- The player's own view is somewhere else (not in first person, or far away): a short dark instead of a jump.
	local root = rootOf()
	local own = CameraController.IsFirstPerson() and root ~= nil and (root.Position - now.Eyes).Magnitude < 6
	if shot == "Go" then
		putPip(now, now.Ahead, now.Ground, {})
		return { CFrame = CFrame.identity, Lens = 0, Cover = if own then 0 else 1 - ease(into / lasts), CoverColor = BLACK }
	end
	showPlayers(false)
	local picture = SHOTS[shot]
	local at = if picture then picture(now, into, lasts) else now.Start
	now.Seen = at.Position
	return { CFrame = at, Lens = ViewConfig.FieldOfView, Cover = if shot == "Choice" and not own then ease((into - lasts + StoryConfig.FadeSeconds) / StoryConfig.FadeSeconds) else 0, CoverColor = BLACK }
end

function GiantsStage.Close()
	local now = set
	if not now then
		return
	end
	set = nil
	showPlayers(true)
	local pip = now.Pip
	if now.Shot == "Go" and pip and player:GetAttribute("HasPip") == true then
		PipController.Adopt(pip, pip.Model:GetPivot(), now.Clock) -- and up on your shoulder, if that is where he was
	end
	now.Folder:Destroy()
	SoundController.Stop("DeepRumble", 1)
	SoundController.Stop("GiantHeart", 1.5)
end

return GiantsStage
