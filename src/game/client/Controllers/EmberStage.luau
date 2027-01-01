--!strict
-- EmberStage: scene C4 through your own eyes. The giant you freed bursts out of its ice; the steam rolls over you, and when it clears
-- you look over at the other one: frost covers it, and yours runs right through it. It comes back and talks, strolling about, breaks
-- the ice round the axe that stood between the two, you walk up and take it, and it goes through the wall.
-- Then the game goes on from that very picture (the last shot is Free).
-- CutscenePlayer opens it, asks for every frame (Step) and closes it. The scene runs by the clock of the giant's own finale (Since).
-- The giants, their ice and the wall are the real ones (BeastController, ClearIceController, FinaleService). Values: EmberConfig.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EmberConfig = require(ReplicatedStorage.Shared.Config.EmberConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local AxeIceController = require(script.Parent.AxeIceController)
local BeastController = require(script.Parent.BeastController)
local CameraController = require(script.Parent.CameraController)
local HandRig = require(script.Parent.HandRig)
local HeadMotion = require(script.Parent.HeadMotion)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local PipController = require(script.Parent.PipController)
local PipRig = require(script.Parent.PipRig)
local SoundController = require(script.Parent.SoundController)

local EmberStage = {}

type View = { CFrame: CFrame, Lens: number, Cover: number, CoverColor: Color3 }
type Set = {
	Folder: Folder,
	Near: boolean, -- it begins in the player's own view
	Start: CFrame, -- the eyes at the beginning
	Back: Vector3, -- the eyes while it talks
	Eyes: Vector3, -- at your spot, by the axe
	Ice: AxeIceController.AxeIce,
	Lump: Vector3, -- where it stands
	Turn: CFrame, -- its side to you
	Steps: number, -- of yours
	Hand: HandRig.HandRig?,
	Pip: PipRig.PipRig?,
	PipAt: Vector3,
	PipFrom: Vector3,
	Chirped: number,
	Shot: string,
	Done: { [string]: boolean },
	Clock: number,
	Dt: number,
	Head: HeadMotion.HeadMotion,
	Aim: Vector3?, -- what you look at, softened
	Seen: CFrame,
	Shake: number, -- studs, fades out
	Lens: number, -- degrees the view is closed in now
}

local BLACK = Color3.new(0, 0, 0)
local STEAM, LUMP, TAKE, PIP, SHAKE, WALK = EmberConfig.Steam, EmberConfig.Lump, EmberConfig.Take, EmberConfig.Pip, EmberConfig.Shake, EmberConfig.Walk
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

local function turned(degrees: Vector3): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(degrees.X), math.rad(degrees.Y), math.rad(degrees.Z))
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
	local root = rootOf()
	local place = (index - 1) % #EmberConfig.Spots + 1
	local spot, back = groundAt(EmberConfig.Spots[place]), groundAt(EmberConfig.GetBack(place))
	local turn = CFrame.Angles(0, -math.rad(EmberConfig.Angles[place]), 0)
	local height = HEIGHT
	if root then
		local under = root.Position.Y - groundAt(root.Position).Y
		height = if under > 1.5 and under < 8 then under else HEIGHT
	end
	local folder = Instance.new("Folder")
	folder.Name = "EmberStage"
	local ice = AxeIceController.Build(folder)
	local lump = groundAt(BeastConfig.Lump)
	AxeIceController.Place(ice, lump, turn, 1)
	ice.Axe:PivotTo(AxeIceController.GetAxe(lump, turn))
	AxeIceController.SetAside(true)
	local rig: PipRig.PipRig? = nil
	local models = ReplicatedStorage:FindFirstChild("KettleStage")
	local pip = models and models:FindFirstChild("Pip")
	if pip and pip:IsA("Model") and player:GetAttribute("HasPip") ~= false then
		local new = pip:Clone()
		new.Parent = folder
		rig = PipRig.new(new)
	end
	folder.Parent = workspace
	local start = workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -BACK)
	return {
		Folder = folder, Near = root ~= nil and (root.Position - spot).Magnitude < StoryConfig.SpotsReach,
		Start = start, Back = back + Vector3.new(0, height + EYES, 0), Eyes = spot + Vector3.new(0, height + EYES, 0),
		Ice = ice, Lump = lump, Turn = turn, Steps = 0, Hand = nil,
		Pip = rig, PipAt = groundAt(lump + turn * (PIP.At * Vector3.new(1, 1, -1))), PipFrom = groundAt(back + PIP.Comes), Chirped = -99,
		Shot = "", Done = {}, Clock = 0, Dt = 0, Head = HeadMotion.new(), Aim = nil, Seen = start, Shake = 0, Lens = 0,
	}
end

-- Your eyes --------------------------------------------------------------------------

local function facing(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(Vector3.zero, to - from)
end

local function seen(eyes: Vector3, look: CFrame): CFrame
	return CFrame.new(eyes) * look * CFrame.new(0, 0, BACK)
end

-- The great head, or where it will be.
local function headNow(): Vector3
	return BeastController.GetHead() or Vector3.new(0, 30, 146)
end

local function otherNow(): Vector3
	for _, beast in BeastConfig.Beasts do
		local zone = workspace:FindFirstChild("Zones") and workspace.Zones:FindFirstChild(`Zone{BeastConfig.Zone}`)
		if zone and zone:GetAttribute("Champion") ~= beast.Name then
			return beast.Frozen * Vector3.new(0, 25, -10)
		end
	end
	return headNow()
end

-- Your head follows what you look at with a little delay, and holds still where it only nods.
local function look(now: Set, eyes: Vector3, goal: Vector3, quick: number, calm: number?): CFrame
	local aim = if now.Aim then now.Aim:Lerp(goal, 1 - math.exp(-now.Dt * quick)) else goal
	now.Aim = aim
	return now.Head:Step(seen(eyes, facing(eyes, aim)), now.Dt, calm)
end

-- Things -----------------------------------------------------------------------------

local function axeIn(now: Set): CFrame
	return AxeIceController.GetAxe(now.Lump, now.Turn)
end

local function glowAt(now: Set, much: number)
	now.Ice.Glow.Brightness = LUMP.Bright * much * (1 + 0.15 * math.sin(now.Clock * 2.1))
end

-- The ice round the axe is off.
local function bare(now: Set)
	for _, crystal in now.Ice.Shell do
		crystal.Part.Transparency = 1
	end
end

-- The axe in your hand, lifted from the ice (`way` 0 to 1), and let down again (`low` 0 to 1).
local function holdAxe(now: Set, eyes: CFrame, way: number, show: number, low: number)
	local axe = now.Ice.Axe
	local drift = Vector3.new(math.noise(now.Clock * 0.5, 3), math.noise(now.Clock * 0.6, 7), 0) * 0.05
	local held = eyes * CFrame.new(TAKE.Held:Lerp(TAKE.Low, low) + drift) * turned(TAKE.Turn + TAKE.Shows * show)
	local from = axeIn(now)
	local at = from:Lerp(held, way) + Vector3.new(0, 0.5 * math.sin(way * math.pi), 0)
	axe:PivotTo(at)
	now.Hand = now.Hand or HandRig.new(now.Folder)
	if now.Hand then
		now.Hand:Update(at, eyes * ViewConfig.Shoulder, eyes:VectorToWorldSpace(ViewConfig.Elbow))
	end
end

-- Your empty hand on its way to the handle. `out`: 0 to 1.
local function reach(now: Set, eyes: CFrame, out: number)
	if out <= 0 then
		return
	end
	now.Hand = now.Hand or HandRig.new(now.Folder)
	local hand = now.Hand
	if hand then
		local goal = axeIn(now)
		local from = eyes * CFrame.new(1.2, -3.2, -0.9) * CFrame.Angles(math.rad(-50), 0, 0)
		hand:Update(from:Lerp(goal, out) + Vector3.new(0, 0.35 * math.sin(out * math.pi), 0), eyes * ViewConfig.Shoulder, eyes:VectorToWorldSpace(ViewConfig.Elbow))
	end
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
	does.Look = does.Look or now.Seen.Position
	does.Chirp = now.Clock - now.Chirped
	pip:Update(now.Clock, now.Dt, does)
	if (does.Walk or 0) > 0.3 then
		once(now, "pip" .. pip:GetSteps(), true, function()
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

-- The shots ----------------------------------------------------------------------------

type Shot = (now: Set, into: number, lasts: number) -> CFrame
local SHOTS: { [string]: Shot } = {
	Free = function(now, into, lasts)
		-- All the steam of its ice, in a ring round it.
		once(now, "ring", into > EmberConfig.Ring.At, function()
			for _, beast in BeastConfig.Beasts do
				if (beast.Frozen * Vector3.new(0, 25, -10) - otherNow()).Magnitude > 1 then
					for puff = 1, EmberConfig.Ring.Puffs do
						local angle = puff / EmberConfig.Ring.Puffs * math.pi * 2
						MeltEffectsController.Burst(beast.Frozen.Position + Vector3.new(math.cos(angle), 0.15, math.sin(angle)) * EmberConfig.Ring.Radius)
					end
				end
			end
		end)
		once(now, "roar", into > BeastConfig.FreeSeconds + 0.15, function()
			now.Shake = math.max(now.Shake, SHAKE.Roar)
		end)
		once(now, "land", into > 2.55, function()
			now.Shake = math.max(now.Shake, SHAKE.Land)
		end)
		local there = not now.Near or into > (STEAM.Comes + STEAM.Clears) / 2
		local head = headNow()
		if not there then
			-- Still where you were: you turn to it.
			local from = now.Start.Position
			return now.Head:Step(seen(from, now.Start.Rotation:Lerp(facing(from, head), ease(into / 1.1) * 0.6)), now.Dt)
		end
		once(now, "there", true, function()
			now.Aim = nil
			now.Head:Reset()
		end)
		return look(now, now.Back, head - Vector3.new(0, 3, 0), 5)
	end,
	Other = function(now, into, lasts)
		-- Over to the other one. Frost creeps up it; then yours runs through it, and you look after it.
		local hit = BeastConfig.Told.SmashAt - StoryConfig.GetStart(EmberConfig.Id, StoryConfig.DefaultGiant, "Other") -- (the same in both versions)
		local over = ease(into / 1.05) * (1 - ease((into - hit - 0.35) / 1.1))
		once(now, "smash", into > hit, function()
			now.Shake = math.max(now.Shake, SHAKE.Smash)
		end)
		return look(now, now.Back, headNow():Lerp(otherNow(), over) - Vector3.new(0, 3, 0), 5)
	end,
	Talk = function(now, into, lasts)
		return look(now, now.Back, headNow() - Vector3.new(0, 4, 0), 3.5)
	end,
	Axe = function(now, into, lasts)
		-- It stamps its foot, the ice falls off the axe, and you walk up to it.
		local goal = axeIn(now).Position + Vector3.new(0, 0.7, 0)
		glowAt(now, 0.5 + 0.5 * ease(into / 1.4))
		once(now, "stomp", into > LUMP.Stamps, function()
			now.Shake = math.max(now.Shake, SHAKE.Stomp)
			bare(now)
			AxeIceController.Shatter(now.Lump)
			MeltEffectsController.Vent(now.Lump + Vector3.new(0, 3, 0))
		end)
		local way = math.clamp((into - WALK.From) / WALK.Seconds, 0, 1)
		local gone = ease(way) * 0.6 + way * 0.4
		gone = if way < 0.15 then gone * ease(way / 0.15 * 0.5 + 0.5) else gone
		gone += (ease(way) - gone) * ease((way - 0.7) / 0.3) -- and it stops softly
		local steps = (now.Eyes - now.Back).Magnitude * gone / WALK.Step
		if math.floor(steps) > now.Steps then
			now.Steps = math.floor(steps)
			SoundController.Play("SnowStep")
		end
		local walks = between(way, 0.02, 0.98, 0.15)
		local eyes = now.Back:Lerp(now.Eyes, gone)
		local head = look(now, eyes, headNow():Lerp(goal, ease((into - 0.25) / 0.9)), 6)
		head *= CFrame.new(0, -WALK.Bob * math.abs(math.cos(steps * math.pi)) * walks, 0) * CFrame.Angles(0, 0, math.rad(0.5) * math.sin(steps * math.pi) * walks)
		reach(now, head * CFrame.new(0, 0, -BACK), ease((into - lasts + TAKE.Reach) / TAKE.Reach))
		return head
	end,
	Take = function(now, into, lasts)
		local lift = ease(into / TAKE.Lift)
		glowAt(now, 1)
		once(now, "take", true, function()
			SoundController.Play("Pickup")
		end)
		chirp(now, "honk", into > 1.3)
		-- Up with it, and on to the giant behind it.
		bare(now)
		local goal = axeIn(now).Position + Vector3.new(0, 0.7, 0)
		local up = now.Eyes + (headNow() - now.Eyes).Unit * 30 - Vector3.new(0, 8, 0)
		local head = look(now, now.Eyes, goal:Lerp(up, ease((into - 0.2) / 1.5)), 6)
		holdAxe(now, head * CFrame.new(0, 0, -BACK), lift, ease((into - 0.8) / (lasts - 0.6)), ease((into - lasts + 0.45) / TAKE.Sinks))
		return head
	end,
	Charge = function(now, into, lasts)
		local hit = EmberConfig.Leaves * -1 + BeastConfig.ImpactAt - BeastConfig.TalkAt
		once(now, "hit", into > hit, function()
			now.Shake = math.max(now.Shake, SHAKE.Impact)
		end)
		local past = ease((into - hit - 0.1) / 1.5)
		local own = now.Eyes
		local root = rootOf()
		if root and (root.Position - now.Eyes).Magnitude < 6 then
			own = now.Eyes:Lerp(root.Position + Vector3.new(0, EYES, 0), ease(into / 2)) -- into your own eyes, exactly
		end
		local head = look(now, own, (headNow() - Vector3.new(0, 5, 0)):Lerp(EmberConfig.Gap, past), 6, 1 - ease((into - lasts + 1.6) / 1.45))
		local sunk = ease((into + 0.45) / TAKE.Sinks)
		glowAt(now, 1 - sunk)
		bare(now)
		now.Ice.Base.Part.Transparency = LUMP.BaseClear + (1 - LUMP.BaseClear) * ease(into / 2) -- what is left of it melts away
		holdAxe(now, head * CFrame.new(0, 0, -BACK), 1, 1, sunk)
		return head
	end,
}

-- Pip comes running when the steam clears, and stays by the axe.
local function stepPip(now: Set, shot: string, into: number, speaker: string?)
	if shot == "Free" then
		local way = math.clamp((into - 1.9) / PIP.Runs, 0, 1)
		local going = way > 0 and way < 1
		putPip(now, now.PipFrom:Lerp(now.PipAt, ease(way) * 0.5 + way * 0.5), now.PipAt + Vector3.zAxis * 0.5, { Walk = if going then 1 else 0, Flap = if going then 0.35 else 0, Look = headNow() })
	elseif shot == "Axe" then
		putPip(now, now.PipAt, now.PipAt:Lerp(now.Lump, ease(into / 0.5)) + Vector3.new(0, 0, 0.3), { Look = now.Lump + Vector3.new(0, 2, 0), Cock = 10 * between(into, 0.6, 2.6, 0.5) })
	elseif shot == "Take" or shot == "Go" then
		putPip(now, now.PipAt, if shot == "Go" then now.PipAt + Vector3.zAxis else now.Lump, { Face = if shot == "Take" then "Happy" else nil, Look = if shot == "Go" then EmberConfig.Gap else nil })
	else
		putPip(now, now.PipAt, now.PipAt + Vector3.zAxis, { Look = headNow() })
	end
end

function EmberStage.Open(index: number?)
	EmberStage.Close()
	set = build(index or 1)
end

-- The giant's finale is its clock.
function EmberStage.Since(): number?
	return BeastController.GetSince()
end

-- It goes on from what the player sees, and the steam covers the way to their spot.
function EmberStage.IsSoft(): boolean
	return set ~= nil and set.Near
end

-- For those who are far away.
function EmberStage.Warm(): ({ Instance }, { CFrame })
	local now = set :: Set
	return { now.Folder }, { seen(now.Back, facing(now.Back, headNow())), seen(now.Back, facing(now.Back, otherNow())) }
end

function EmberStage.Step(shot: string, into: number, lasts: number, dt: number, speaker: string?): View
	local now = set :: Set
	now.Clock += dt
	now.Dt = dt
	if now.Shot ~= shot then
		now.Shot = shot
		now.Done = {}
	end
	BeastController.SetSpeaking(speaker ~= nil)
	-- The player's own view is somewhere else (not in first person, or far away): a short dark instead of a jump.
	local root = rootOf()
	local own = CameraController.IsFirstPerson() and root ~= nil and (root.Position - now.Eyes).Magnitude < 6
	stepPip(now, shot, into, speaker)
	if shot == "Go" then
		return { CFrame = CFrame.identity, Lens = 0, Cover = if own then 0 else 1 - ease(into / lasts), CoverColor = BLACK }
	end
	showPlayers(false)
	local picture = SHOTS[shot]
	local at = if picture then picture(now, into, lasts) else now.Seen
	now.Seen = at
	now.Shake *= math.exp(-dt * SHAKE.Fades)
	if now.Shake > 0.003 and not GuiService.ReducedMotionEnabled then
		at *= CFrame.new(math.noise(now.Clock * 9, 1.5) * now.Shake, math.noise(now.Clock * 9, 7.5) * now.Shake, 0) * CFrame.Angles(math.noise(now.Clock * 8, 3) * now.Shake * 0.06, 0, math.noise(now.Clock * 8, 11) * now.Shake * 0.05)
	end
	now.Lens += ((if shot == "Talk" then EmberConfig.Close else 0) - now.Lens) * (1 - math.exp(-dt / 0.9))
	local cover, color = 0, STEAM.Color
	if shot == "Free" and now.Near then
		cover = ease((into - 0.08) / (STEAM.Comes - 0.08)) * (1 - ease((into - STEAM.Clears) / STEAM.Long))
	elseif shot == "Charge" and not own then
		cover, color = ease((into - lasts + StoryConfig.FadeSeconds) / StoryConfig.FadeSeconds), BLACK
	end
	return { CFrame = at, Lens = ViewConfig.FieldOfView - now.Lens, Cover = cover, CoverColor = color }
end

function EmberStage.Close()
	local now = set
	if not now then
		return
	end
	set = nil
	showPlayers(true)
	BeastController.SetSpeaking(false)
	AxeIceController.SetAside(false)
	local pip = now.Pip
	if now.Shot == "Go" and pip and player:GetAttribute("HasPip") == true then
		PipController.Adopt(pip, pip.Model:GetPivot(), now.Clock)
	end
	now.Folder:Destroy()
end

return EmberStage
