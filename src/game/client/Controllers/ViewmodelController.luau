--!strict
-- ViewmodelController: the arm and tool you see in first person. Your real character is hidden by Roblox in this view, so
-- this is a separate arm (HandRig) and tool in front of the camera, on this client only. ToolController calls Update every
-- frame after the camera moved.
-- Weight: the hand hangs on two springs (place and turn). Looking round, landing, hits and catches push them; a heavy tool
-- has soft springs, so it lags behind and swings past (ViewConfig.Handling). No movement is the same twice: swings take
-- turns, pushes differ a little, and a tool at rest is shifted in the hand now and then (ViewConfig.Fidgets).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolModels = require(ReplicatedStorage.Shared.Util.ToolModels)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local WeaponMoves = require(ReplicatedStorage.Shared.Config.WeaponMoves)
local BoltEffects = require(script.Parent.BoltEffects)
local FireEffects = require(script.Parent.FireEffects)
local HandRig = require(script.Parent.HandRig)
local CameraController = require(script.Parent.CameraController)
local LavaEffects = require(script.Parent.LavaEffects)
local OrbHand = require(script.Parent.OrbHand)
local HapticController = require(script.Parent.HapticController)
local SoundController = require(script.Parent.SoundController)
local StarOrb = require(script.Parent.StarOrb)
local StormRingController = require(script.Parent.StormRingController)

local ViewmodelController = {}

local player = Players.LocalPlayer
local random = Random.new()
local DRAINED = Color3.fromRGB(46, 40, 48) -- an empty bottle

type Warm = { Part: BasePart, Cold: Color3, Hot: Color3 }

local model: Model? = nil
local hand: HandRig.HandRig? = nil
local slash: Trail? = nil
local tip: Attachment? = nil
local shownTool = ""
local shownForm = 0
local weaponParts: { BasePart } = {} -- without the arm
local loadParts: { BasePart } = {} -- what it fires; gone until it is loaded again
local loaded = true
local nextIdle = 0
local warmParts: { Warm } = {} -- glow a little with use and cool down again
local warmth = 0
-- What the left hand puts into the weapon (WeaponMoves.Reloads), and where it sits, from the grip.
local carryParts: { { Part: BasePart, Rest: CFrame } } = {}
local reloadAt: number? = nil -- os.clock
local carrying = false
local drainedUntil = 0 -- os.clock: the bottle in the drill is empty
-- How use changes the metal (ViewConfig.React).
type Metal = { Part: BasePart, Base: Color3, Hot: number, Frost: number }
local metals: { Metal } = {}
local barrel, frost = 0, 0 -- 0 to 1: how hot, and how frozen over
local shownBarrel, shownFrost = 0, 0
local restedFrom = 0 -- os.clock
local steam: ParticleEmitter? = nil

-- The swing or throw that is going on.
local swing: ViewConfig.Swing = ViewConfig.Swings[1]
local lastSwing = 0
local swungAt = -10 -- os.clock
local swingWindup = 0.36
local struckAt: number? = nil -- it hit something: it stops there for a moment
local swingFrom, swingFromMove = Vector3.zero, Vector3.zero -- where the hand was when it began
local swingTurn, swingMove = Vector3.zero, Vector3.zero -- now: a turn (axis times radians) and studs

local empty = false -- the weapon is thrown
local calling = false -- and on its way back
local call = 0 -- 0 to 1: how far the open hand is held up for it
local reach = 0 -- 0 at rest, 1 stretched out
local raised = 0 -- 0 hidden below the screen, 1 in place
local away = false -- SetAway
local walked = 0
local aimDepth = 8 -- studs ahead of the camera that the tool points at
local lastLook: CFrame? = nil
local lastFall = 0
-- The Star Heart: carried over the palm, or out and steered (OrbHand).
local orb: StarOrb.StarOrb? = nil
local orbOut: Vector3? = nil
local orbReady, orbCharge = 1, 0
local orbCharging, orbSteered = false, false
local orbPlace, orbFlow = Vector3.zero, Vector3.zero
local leftHand: HandRig.HandRig? = nil -- the orb's, or under a heavy weapon (ViewConfig.OffHand)
local firedAt = -10 -- os.clock
local spinParts: { BasePart } = {} -- the drill's bit
local circling: { { Part: BasePart, Speed: number, Wheel: boolean } } = {} -- turn round the staff's star: round its shaft, or like a wheel
local charge = 0 -- 0 to 1: the drill is being charged
local heat, needleAt = 0, 0 -- 0 to 1: how hot the weapon is, and where the needle of its gauge is
local dial: BasePart?, needle: BasePart? = nil, nil
local gather: FireEffects.Gather? = nil -- plasma that is drawn to its bit
local nextArc = 0
local grip = CFrame.identity -- the hand in the world, last frame

-- The two springs.
local pushed, pushing = Vector3.zero, Vector3.zero -- studs, studs per second
local turned, turning = Vector3.zero, Vector3.zero -- radians, radians per second

-- The movement that is played (WeaponMoves), where it began and where it is now.
type Pose = { Move: Vector3, Turn: Vector3, Left: Vector3, Elbow: Vector3, Lift: Vector3, Roll: Vector3 }
local REST: Pose = { Move = Vector3.zero, Turn = Vector3.zero, Left = Vector3.zero, Elbow = Vector3.zero, Lift = Vector3.zero, Roll = Vector3.zero }
local clip: WeaponMoves.Clip? = nil
local clipIdle = false -- a trick: it stops as soon as you do something
local clipAt = 0
local clipHeard = 0 -- how many of its sounds have played
local clipFrom, clipPose = REST, REST
local lastClip: { [string]: WeaponMoves.Clip } = {}
local wasUsing, usedAt = false, 0
local wasHot = false

local fidget: ViewConfig.Fidget? = nil
local fidgetAt = 0
local fidgetSide = 1
local nextFidget = 0

local function vary(by: number): number
	return 1 + random:NextNumber(-by, by)
end

local function either(): number
	return if random:NextNumber() < 0.5 then -1 else 1
end

local function getHandling(toolId: string): ViewConfig.Handling
	return ViewConfig.Handling[toolId] or ViewConfig.Handling.Other
end

local function push(place: Vector3, turn: Vector3)
	pushing += place
	turning += turn
end

-- Starts a movement of this kind for the weapon you hold, not the same one twice in a row. False if it has none.
local function play(kind: string, idle: boolean?): boolean
	local moves = WeaponMoves.Moves[shownTool]
	local all: { WeaponMoves.Clip }? = moves and (moves :: any)[kind]
	if not all then
		return false
	end
	local key = shownTool .. kind
	local fits = {}
	for _, one in all do
		if (one.From or 1) <= shownForm and (one.Upto or 4) >= shownForm then
			table.insert(fits, one)
			-- What only this look can do comes more often.
			if one.From == shownForm then
				table.insert(fits, one)
			end
		end
	end
	if #fits == 0 then
		return false
	end
	local new = fits[random:NextInteger(1, #fits)]
	for _ = 1, 6 do
		if new ~= lastClip[key] then
			break
		end
		new = fits[random:NextInteger(1, #fits)]
	end
	lastClip[key] = new
	clip, clipIdle, clipAt, clipFrom, clipHeard = new, idle == true, os.clock(), clipPose, 0
	return true
end

local SETTLE: WeaponMoves.Clip = { Keys = { { At = 0.16 } } } -- back to rest

local function stepClip(now: number)
	local current = clip
	if not current then
		clipPose = REST
		return
	end
	local seconds = now - clipAt
	local heard = current.Sounds and current.Sounds[clipHeard + 1]
	if heard and seconds >= heard.At then
		clipHeard += 1
		SoundController.Play(heard.Name, grip.Position)
		HapticController.Play("Load")
	end
	local before: any, beforeAt = clipFrom, 0
	for _, key in current.Keys do
		if seconds < key.At then
			local way = (seconds - beforeAt) / (key.At - beforeAt)
			way = if key.Snap then 1 - (1 - way) ^ 3 elseif key.Fall then way ^ 2.4 else way * way * (3 - 2 * way)
			local new = {}
			for name, rest in REST :: any do
				new[name] = (before[name] or rest):Lerp((key :: any)[name] or rest, way)
			end
			clipPose = new :: any
			return
		end
		before, beforeAt = key, key.At
	end
	clip, clipIdle, clipPose = nil, false, REST
end

-- The parts that glow after a shot, the more the nearer they are to its tip, and that freeze over, each a little differently.
local function findMetals(new: Model, toolId: string)
	local react = ViewConfig.React
	local glow = react.Glow[toolId]
	local ending = new:FindFirstChild("Tip", true)
	local front = if ending and ending:IsA("Attachment") then ending.WorldPosition else Vector3.zero
	for _, part in new:GetDescendants() do
		if part:IsA("BasePart") and table.find(react.Metal, part.Name) then
			local near = if glow then math.clamp(1 - (part.Position - front).Magnitude / glow.Reach, 0, 1) else 0
			table.insert(metals, { Part = part, Base = part.Color, Hot = math.sqrt(near) * react.HotMost, Frost = random:NextNumber(0.3, 1) * react.FrostMost })
		end
	end
	steam = nil
	if ending and ending:IsA("Attachment") and player:GetAttribute("LowPerformance") ~= true then
		steam = FireEffects.newWisp(ending)
	end
end

local function build(toolId: string, form: number)
	if model then
		model:Destroy()
	end
	local new = ToolModels.Build(toolId, form)
	new.Name = "Viewmodel"
	table.clear(weaponParts)
	table.clear(warmParts)
	table.clear(loadParts)
	table.clear(spinParts)
	table.clear(circling)
	table.clear(carryParts)
	table.clear(metals)
	reloadAt, carrying, drainedUntil = nil, false, 0
	shownBarrel, shownFrost = 0, 0
	loaded = true
	dial, needle = nil, nil
	for _, part in new:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "Dial" then
			dial = part
		elseif part:IsA("BasePart") and part.Name == "Needle" then
			needle = part
		end
	end
	local look = WeaponLookConfig.Get(toolId, form, Color3.new(1, 1, 1))
	for _, part in new:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(weaponParts, part)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part:GetAttribute("Carry") then
				table.insert(carryParts, { Part = part, Rest = part.CFrame })
			end
			if part:GetAttribute("Spin") then
				table.insert(spinParts, part)
			end
			local orbit, wheel = part:GetAttribute("Orbit"), part:GetAttribute("Wheel")
			if type(orbit) == "number" or type(wheel) == "number" then
				table.insert(circling, { Part = part, Speed = (wheel or orbit) :: number, Wheel = wheel ~= nil })
			end
			if part.Name == "Load" then
				table.insert(loadParts, part)
			elseif part.Name == "Ember" then
				table.insert(warmParts, { Part = part, Cold = Color3.fromRGB(44, 42, 48), Hot = look.Tail:Lerp(Color3.new(0, 0, 0), 0.25) })
			elseif part.Name == "Core" and part:GetAttribute("From") then
				-- Rings and gems of the higher looks sit close to your eyes: they must not glare.
				table.insert(warmParts, { Part = part, Cold = part.Color, Hot = Color3.new(0, 0, 0):Lerp(look.Color, 0.72) })
			elseif part.Name == "Core" then
				table.insert(warmParts, { Part = part, Cold = part.Color, Hot = Color3.new(0, 0, 0):Lerp(look.Core, 0.7) })
			end
		end
	end
	empty = false
	findMetals(new, toolId)
	-- The edge draws a faint arc while it is swung.
	slash = nil
	local top, low = new:FindFirstChild("EdgeTop", true), new:FindFirstChild("EdgeLow", true)
	if top and low and top:IsA("Attachment") and low:IsA("Attachment") and player:GetAttribute("LowPerformance") ~= true then
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, low
		trail.Color = ColorSequence.new(look.Color:Lerp(look.Core, 0.4), look.Color)
		trail.Transparency = NumberSequence.new(0.62, 1)
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.Lifetime = 0.11
		trail.LightEmission = 0
		trail.LightInfluence = 0.3
		trail.Enabled = false
		trail.Parent = new
		slash = trail
	end
	if orb then
		orb:Destroy()
		orb = nil
	end
	local tool = ToolConfig.Tools[toolId]
	if tool and tool.Comet then
		orb = StarOrb.new(look, form)
		OrbHand.Reset()
		orbPlace, orbFlow = Vector3.zero, Vector3.zero
	end
	hand = HandRig.new(new)
	leftHand = if orb or ViewConfig.OffHand[toolId] then HandRig.new(new) else nil
	model = new
	tip = new:FindFirstChild("Tip", true) :: Attachment
	-- A swapped tool comes up with a swing of its own.
	local swapped = shownTool ~= toolId
	clip, clipPose, wasUsing = nil, REST, false
	if swapped then
		local handling = getHandling(toolId)
		push(Vector3.new(0, 2.2, -0.6) * vary(0.3), Vector3.new(-2.4 * vary(0.3), 1.2 * either() * vary(0.5), 1.6 * either() * vary(0.5)) * handling.Loose)
		warmth = 0
		barrel, frost, restedFrom = 0, 0, os.clock()
		swungAt, firedAt = -10, -10
	end
	shownTool, shownForm = toolId, form
	if swapped then
		play("Draw")
	end
	nextFidget = os.clock() + random:NextNumber(5, 9)
end

local function approach(value: number, goal: number, speed: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-speed * dt))
end

-- Lowers the arm and tool out of the picture, before a scene takes the camera without a cut.
function ViewmodelController.SetAway(on: boolean)
	away = on
end

function ViewmodelController.Hide()
	StormRingController.Wear(nil, 0)
	if model then
		model.Parent = nil
	end
	if orb then
		orb:SetOn(false)
	end
	if gather then
		gather:Set(nil, 0, nil)
	end
	lastLook = nil
	raised = 0
end

-- Each hit of a flame pushes the hand back a little, never quite the same way.
function ViewmodelController.Kick()
	local loose = getHandling(shownTool).Loose
	push(Vector3.new(random:NextNumber(-0.25, 0.25), random:NextNumber(0, 0.3), 1) * ViewConfig.KickSize * loose, Vector3.new(random:NextNumber(0.1, 0.35), random:NextNumber(-0.2, 0.2), random:NextNumber(-0.25, 0.25)) * loose)
end

-- A shot: a heavy weapon jumps back in the hand (ViewConfig.Recoil).
function ViewmodelController.Fire()
	local recoil = ViewConfig.Recoil[shownTool]
	if recoil then
		push(recoil.Push * vary(0.15), recoil.Turn * vary(0.25) + Vector3.new(0, random:NextNumber(-0.5, 0.5), random:NextNumber(-0.6, 0.6)))
		if recoil.Kick then
			CameraController.Kick(recoil.Kick)
		end
		if recoil.Settle then
			-- Then its weight drops back into the hands, and the view dips with it.
			local toolId = shownTool
			task.delay(recoil.Settle, function()
				if shownTool == toolId then
					push(Vector3.new(0, -recoil.Push.Y * 1.3, -recoil.Push.Z * 0.25), -recoil.Turn * 0.45)
					CameraController.Kick(-(recoil.Kick or 0) * 0.3)
				end
			end)
		end
	end
	play("Fire")
	firedAt = os.clock()
	warmth = 1
	local glow = ViewConfig.React.Glow[shownTool]
	barrel = math.min(barrel + (glow and glow.Shot or 0), 1)
	local reload = WeaponMoves.Reloads[shownTool]
	if reload then
		reloadAt = firedAt + reload.After
		drainedUntil = firedAt + 1.32 -- the new one comes into view
	end
end

-- The drill in the air is made to grow: the arms throw it on.
function ViewmodelController.Grow()
	play("Grow")
end

-- Every frame, before Update. `out`: where the orb flies. `ready`: 0 to 1, how far the next one has formed.
-- `charging`: it is being charged in the hand now. `steered`: the hand guides it.
function ViewmodelController.SetOrb(out: Vector3?, ready: number, charge: number, charging: boolean, steered: boolean)
	orbOut, orbReady, orbCharge, orbCharging, orbSteered = out, ready, charge, charging, steered
end

-- Every frame, before Update: how far the drill is charged, 0 to 1.
function ViewmodelController.SetCharge(value: number)
	charge = value
end

-- A throw. Returns the seconds until the orb leaves the hand.
function ViewmodelController.FlickOrb(): number
	return OrbHand.Flick()
end

-- Every frame, before Update: how close the weapon is to overheating, 0 to 1. The needle of its gauge shows it.
function ViewmodelController.SetHeat(value: number)
	heat = value
end

-- It is charged: a jolt runs through the arms.
function ViewmodelController.ChargeOrb()
	push(Vector3.new(0, 0.6, 2.6), Vector3.new(1.4, 0, 0.8))
end

function ViewmodelController.LetGoOrb()
	OrbHand.LetGo()
	push(Vector3.new(0, -0.3, 0.8), Vector3.new(-0.6, 0, 0.5))
end

-- `much`: 0 to 1, how near it burst.
function ViewmodelController.BurstOrb(much: number)
	OrbHand.Burst()
	push(ViewConfig.Orb.KickPush * much * vary(0.2), ViewConfig.Orb.KickTurn * much * vary(0.25))
end

-- The orb in the hand, at `goal` in camera space: it hovers, lags behind a little, and grows
-- back out of nothing.
local function stepOrb(dt: number, goal: Vector3)
	local shown = orb
	if not shown then
		return
	end
	local grown = 1 - (1 - math.clamp((orbReady - 0.4) / 0.6, 0, 1)) ^ 2 -- not before the burst is over
	if orbOut or grown < 0.04 then
		shown:SetOn(false)
		orbPlace = Vector3.zero
		return
	end
	local size = ViewConfig.Orb.Size * (1 + 0.05 * (shownForm - 1)) * grown
	local before = orbPlace
	orbPlace = if before == Vector3.zero then goal else before:Lerp(goal, 1 - math.exp(-(if OrbHand.IsThrowing() then 60 else 22) * dt))
	local moved = (orbPlace - before) / math.max(dt, 1 / 240)
	if before == Vector3.zero or moved.Magnitude > 30 then
		moved = Vector3.zero
	end
	orbFlow = orbFlow:Lerp(-moved * 0.07, 1 - math.exp(-10 * dt))
	local view = workspace.CurrentCamera.CFrame
	shown:SetOn(true)
	shown:Set(view * orbPlace, math.max(size, 0.05), {
		Flow = view:VectorToWorldSpace(orbFlow) + Vector3.new(0, size * 0.05, 0),
		Gather = (1 - grown) * 0.8,
		Charge = orbCharge,
	})
end

-- Shows or hides what the weapon fires next; it is pushed in with a small jolt.
function ViewmodelController.SetLoaded(on: boolean)
	if loaded == on then
		return
	end
	loaded = on
	for _, part in loadParts do
		part.LocalTransparencyModifier = if on then 0 else 1
	end
	if on and #loadParts > 0 then
		play("Ready")
		push(Vector3.new(0, 0.5, 0.9), Vector3.new(0.5, 0, 0.3))
	end
end

-- For shots that start later than the frame they were asked in.
function ViewmodelController.GetTip(): Vector3?
	return if tip and model and model.Parent then tip.WorldPosition else nil
end

-- Lava that drips from the cannon.
local function stepIdle(now: number, form: number)
	local place = tip
	if now < nextIdle or not place or player:GetAttribute("LowPerformance") == true then
		return
	end
	if shownTool == "LavaCannon" and form >= 2 then
		local wait = ViewConfig.Lava.Drip
		nextIdle = now + random:NextNumber(wait[1], wait[2])
		LavaEffects.Gob(place.WorldPosition - Vector3.new(0, 0.25, 0), Vector3.zero, 0.16)
	else
		nextIdle = now + 1
	end
end

local function begin(which: ViewConfig.Swing, windup: number)
	swing, swungAt, swingWindup = which, os.clock(), windup
	swingFrom, swingFromMove = swingTurn, swingMove
	struckAt = nil
	fidget = nil
	nextFidget = swungAt + random:NextNumber(6, 11)
end

-- Starts a swing that hits after `windup` seconds. Never the same one twice in a row.
function ViewmodelController.Swing(windup: number)
	local index = random:NextInteger(1, #ViewConfig.Swings)
	if index == lastSwing then
		index = index % #ViewConfig.Swings + 1
	end
	lastSwing = index
	begin(ViewConfig.Swings[index], windup)
end

-- The swing hit the ice: the blade stops dead, bites, and has to be pulled out.
function ViewmodelController.Impact()
	struckAt = os.clock()
	warmth = 1
	push(Vector3.new(random:NextNumber(-0.5, 0.5), 1.1, 2.2) * vary(0.2), Vector3.new(2.6 * vary(0.25), random:NextNumber(-0.8, 0.8), random:NextNumber(-1.4, 1.4)))
end

-- The arm draws back and throws; the weapon leaves the hand after `windup` seconds (SetEmpty).
function ViewmodelController.Throw(windup: number)
	begin(ViewConfig.ThrowSwing, windup)
end

-- The weapon is back in the hand: its weight carries the arm along.
function ViewmodelController.Catch()
	local catch = ViewConfig.Catches[random:NextInteger(1, #ViewConfig.Catches)]
	push(catch.Push * vary(0.2), catch.Turn * vary(0.2))
	warmth = 0.7
	swungAt = -10
	nextFidget = os.clock() + random:NextNumber(4, 8)
end

-- The weapon is out of the hand (thrown); the open hand stays, and reaches out while it is on its way back.
function ViewmodelController.SetEmpty(on: boolean, back: boolean?)
	calling = on and back == true
	if empty ~= on then
		empty = on
		for _, part in weaponParts do
			part.LocalTransparencyModifier = if on then 1 else 0
		end
	end
end

-- The hand in the world: a thrown weapon leaves from here and comes back to here.
function ViewmodelController.GetGrip(): CFrame
	return grip
end

local function smooth(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

-- Sets swingTurn and swingMove: slowly up and back, down faster and faster, a dead stop in the ice (or on past the spot,
-- if it hit nothing), and heavily back to rest. Returns how much the edge leads, 0 to 1.
local function stepSwing(now: number): number
	local seconds = now - swungAt
	local lift = swingWindup * 0.64
	local lifted, struck = swing.Lift * math.pi / 180, swing.Strike * math.pi / 180
	if seconds < lift then
		local way = math.sin(seconds / lift * math.pi / 2)
		swingTurn, swingMove = swingFrom:Lerp(lifted, way), swingFromMove:Lerp(swing.LiftMove, way)
		return 0
	elseif seconds < swingWindup then
		local way = ((seconds - lift) / (swingWindup - lift)) ^ 2.4
		swingTurn, swingMove = lifted:Lerp(struck, way), swing.LiftMove:Lerp(swing.StrikeMove, way)
		return way
	end
	local after = seconds - swingWindup
	local hold, past = ViewConfig.SwingHold, 1
	if struckAt then
		-- Shivers while it is stuck.
		local shiver = math.exp(-after * 26) * 0.05
		swingTurn = struck + Vector3.new(math.sin(after * 120), 0, math.cos(after * 97)) * shiver
		swingMove = swing.StrikeMove
	else
		past = 1 + 0.2 * smooth(after / hold)
		swingTurn, swingMove = struck * past, swing.StrikeMove * past
	end
	if after < hold then
		return 1
	end
	local way = 1 - smooth((after - hold) / swing.Recover)
	swingTurn, swingMove = struck * past * way, swing.StrikeMove * past * way
	return way
end

-- The left hand on a heavy weapon, moving with it.
local function stepOffHand(camera: CFrame)
	local arm, held = leftHand, ViewConfig.OffHand[shownTool]
	if not arm or not held then
		return
	end
	local place = held.Place + clipPose.Left
	local shoulders = ViewConfig.Shoulders[shownTool]
	arm:Update(grip * OrbHand.Frame(place, held.Fingers, held.Palm or Vector3.yAxis), camera * ((if shoulders then shoulders.Left else ViewConfig.Shoulder * Vector3.new(-1, 1, 1)) + pushed * 0.4 + clipPose.Move * 0.45), camera:VectorToWorldSpace((ViewConfig.Elbow + clipPose.Elbow) * Vector3.new(-1, 1, 1)))
end

-- What the left hand is putting into the weapon goes with it: out of sight, then in its place.
local function stepCarry(now: number)
	local held, reload = ViewConfig.OffHand[shownTool], WeaponMoves.Reloads[shownTool]
	local windows = clip and clip.Carry
	if not held or not reload or (not windows and not carrying) then
		return
	end
	carrying = windows ~= nil
	local off: Vector3? = Vector3.zero
	local shown = true
	if windows then
		local seconds = now - clipAt
		if seconds < windows[1][1] then
			shown = loaded or loadParts[1] == nil or carryParts[1].Part.Name ~= "Load"
		elseif seconds < windows[#windows][2] then
			off = nil
			for _, window in windows do
				if seconds >= window[1] and seconds < window[2] then
					off = held.Place + clipPose.Left - reload.Seat
				end
			end
			shown = off ~= nil
		end
	else
		shown = loaded or carryParts[1].Part.Name ~= "Load"
	end
	local away = off or Vector3.zero
	-- It leans the way it is carried.
	local at = grip * CFrame.new(away) * CFrame.Angles(math.clamp(away.Y * 0.2, -0.5, 0.5), math.clamp(-away.X * 0.25, -0.5, 0.5), 0)
	for _, piece in carryParts do
		piece.Part.CFrame = at * piece.Rest
		piece.Part.LocalTransparencyModifier = if shown then 0 else 1
	end
end

-- The barrel glows after shots and steams while it cools; at rest frost creeps over the weapon, until it is used again.
local function stepReact(now: number, dt: number, using: boolean)
	local react = ViewConfig.React
	local glow = react.Glow[shownTool]
	local burning = using and glow ~= nil and glow.Burn ~= nil
	if burning and glow then
		barrel = math.min(barrel + (glow.Burn or 0) * dt, 1)
	else
		barrel = math.max(barrel - dt / react.Cool, 0)
	end
	if using or charge > 0 or now - firedAt < 1 or now - swungAt < 1 then
		restedFrom = now
	end
	local goal = math.clamp((now - restedFrom - react.FrostAfter) / react.FrostSeconds, 0, 1)
	if goal < frost then
		if frost > 0.3 and frost - dt * 2.2 <= 0.3 and steam then
			steam:Emit(8) -- it melts off
		end
		frost = math.max(frost - dt * 2.2, goal)
	else
		frost = goal
	end
	local cooling = not burning and barrel > 0.12 and barrel < 0.8
	if steam then
		if cooling and not steam.Enabled then
			SoundController.Play("CoolHiss", steam.Parent and (steam.Parent :: Attachment).WorldPosition)
		end
		steam.Enabled = cooling
	end
	if math.abs(barrel - shownBarrel) < 0.008 and math.abs(frost - shownFrost) < 0.008 then
		return
	end
	shownBarrel, shownFrost = barrel, frost
	for _, metal in metals do
		metal.Part.Color = metal.Base:Lerp(react.Frost, metal.Frost * frost):Lerp(react.Hot, metal.Hot * barrel)
	end
end

local function toTurn(v: Vector3): CFrame
	local size = v.Magnitude
	return if size > 1e-4 then CFrame.fromAxisAngle(v / size, size) else CFrame.identity
end

-- Now and then a tool at rest is shifted in the hand. Returns where to.
local function stepFidget(now: number, toolId: string, busy: boolean): (Vector3, Vector3)
	if busy then
		fidget = nil
		if clip and clipIdle then
			clip, clipIdle, clipAt, clipFrom = SETTLE, false, now, clipPose
		end
		nextFidget = math.max(nextFidget, now + 4)
		return Vector3.zero, Vector3.zero
	end
	if not fidget then
		-- A trick, or a small shift in the hand.
		if now >= nextFidget and random:NextNumber() < 0.6 and play("Idle", true) then
			nextFidget = now + random:NextNumber(7, 14)
		end
		local list = ViewConfig.Fidgets[toolId]
		if not list or now < nextFidget then
			return Vector3.zero, Vector3.zero
		end
		fidget, fidgetAt, fidgetSide = list[random:NextInteger(1, #list)], now, either()
	end
	local current = fidget :: ViewConfig.Fidget
	local way = (now - fidgetAt) / current.Seconds
	if way >= 1 then
		fidget = nil
		nextFidget = now + random:NextNumber(6, 13)
		return Vector3.zero, Vector3.zero
	end
	local much = math.sin(way * math.pi) ^ 2
	if current.Waves > 0 then
		much *= math.sin(way * math.pi * 2 * current.Waves)
	end
	local turn = current.Turn * (math.pi / 180 * much)
	return current.Move * much, Vector3.new(turn.X, turn.Y * fidgetSide, turn.Z * fidgetSide)
end

-- Moves the springs towards the goals. Small steps, so that a slow frame can't make them explode.
local function stepSprings(goalPlace: Vector3, goalTurn: Vector3, handling: ViewConfig.Handling, dt: number)
	local left = math.min(dt, 0.1)
	local stiff = handling.Stiff
	local damp = 2 * math.sqrt(stiff) * handling.Damp
	while left > 0 do
		local piece = math.min(left, 1 / 120)
		left -= piece
		pushing += ((goalPlace - pushed) * stiff - pushing * damp) * piece
		pushed += pushing * piece
		turning += ((goalTurn - turned) * stiff - turning * damp) * piece
		turned += turning * piece
	end
end

-- Places the arm and returns where the tool's tip is. `target` is the aim point (world).
function ViewmodelController.Update(dt: number, toolId: string, using: boolean, target: Vector3, form: number?): Vector3
	local camera = workspace.CurrentCamera
	-- A swapped tool drops out of the picture, then the new one comes up.
	local swapping = model ~= nil and shownTool ~= toolId
	local wanted = form or 1
	local handling = getHandling(toolId)
	raised = approach(raised, if swapping or away then 0 else 1, if swapping then 15 elseif away then 5 else handling.Raise, dt)
	if not model or (swapping and raised < 0.15) or (not swapping and shownForm ~= wanted) then
		build(toolId, wanted)
	end
	local current = model :: Model
	local config = ToolConfig.Tools[shownTool]
	local swung = config ~= nil and config.Swing ~= nil
	local now = os.clock()

	reach = approach(reach, if using then 1 else 0, handling.Raise, dt)

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local velocity = if root and root:IsA("BasePart") then root.AssemblyLinearVelocity else Vector3.zero
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local walking = if math.abs(velocity.Y) > 6 then 0 else math.min(speed / 16, 1)
	walked += dt * (3 + speed * 0.35) * handling.Step
	-- Landing: the weight goes on down for a moment.
	if lastFall < -18 and velocity.Y > -4 then
		push(Vector3.new(0, math.max(lastFall, -60) * 0.05, 0) * handling.Loose, Vector3.new(lastFall * 0.03, 0, 0) * handling.Loose)
	end
	lastFall = velocity.Y

	-- The hand lags behind when you look round.
	local look = camera.CFrame.Rotation
	local lag = Vector2.zero
	if lastLook then
		local x, y = (lastLook:Inverse() * look):ToOrientation()
		lag = Vector2.new(y, x) / math.max(dt, 1 / 240) * ViewConfig.SwaySize * handling.Sway
		lag = Vector2.new(math.clamp(lag.X, -0.3, 0.3), math.clamp(lag.Y, -0.3, 0.3))
	end
	lastLook = look

	local busy = using or empty or swapping or walking > 0.3 or now - swungAt < 2
	-- Fire that starts throws the arms back; when it stops they come to rest.
	if using ~= wasUsing then
		if not swung and not (config and config.Cooldown) and now - usedAt > 0.25 then
			play(if using then "Start" else "Stop")
		end
		wasUsing, usedAt = using, now
	end
	local hot = heat >= 0.99
	if hot and not wasHot then
		play("Hot")
	end
	wasHot = hot
	local fidgetMove, fidgetTurn = stepFidget(now, shownTool, busy or (clip ~= nil and not clipIdle))
	if reloadAt and now >= reloadAt then
		reloadAt = nil
		play("Reload")
	end
	stepClip(now)
	local heave = ViewConfig.Heave[shownTool]
	if heave and using then
		fidgetMove += heave.Push + Vector3.new(math.noise(now * 17, 1.7), math.noise(now * 19, 6.2), math.noise(now * 15, 3.3)) * 2 * heave.Tremble * handling.Stiff / 60
		CameraController.Shake(heave.Shake, 0.15)
	end
	if charge > 0 then
		-- The drill winds up: it is drawn back and shakes harder and harder.
		local shaking = 0.02 + 0.09 * charge
		fidgetMove += Vector3.new(0, 0.05, 0.34) * charge + Vector3.new(math.noise(now * 21, 1.7), math.noise(now * 23, 6.2), math.noise(now * 19, 3.3)) * 2 * shaking
		CameraController.Shake(0.035 * charge, 0.12)
	end
	stepSprings(
		Vector3.new(lag.X, -lag.Y, 0) + Vector3.new(0, math.clamp(-velocity.Y * 0.005, -0.2, 0.2), 0) + fidgetMove,
		Vector3.new(-lag.Y * 0.9, -lag.X * 1.1, lag.X * 0.7) + fidgetTurn,
		handling,
		dt
	)

	-- Walking: a slow figure of eight; it rolls a little with every step.
	local bobSize = ViewConfig.BobSize * handling.Loose * walking
	local bob = Vector3.new(math.sin(walked), -math.abs(math.cos(walked)), 0) * bobSize
	local roll = math.sin(walked) * bobSize * 0.45
	-- Breathing and a slow drift that never repeats.
	local drift = Vector3.new(math.noise(now * 0.35, 3.1), math.sin(now * 1.5) * 0.4 + math.noise(now * 0.4, 8.7), math.noise(now * 0.3, 5.9)) * 0.045
	local driftTurn = Vector3.new(math.noise(now * 0.33, 12.4), math.noise(now * 0.27, 17.8), math.noise(now * 0.3, 23.2)) * 0.05
	-- In use: uneven small strokes instead of perfect circles.
	local pace = now * ViewConfig.StrokeSpeed
	local stroke = Vector3.new(math.sin(pace) + math.noise(now * 2.1, 31.5), math.cos(pace * 0.83) * 0.6 + math.noise(now * 1.9, 37.2), math.sin(pace * 0.5)) * ViewConfig.StrokeSize * handling.Stroke * reach

	local place = ViewConfig.HiddenOffset:Lerp(ViewConfig.RestOffset:Lerp(ViewConfig.UseOffset, if swung then reach * 0.35 else reach), raised)
	place += bob + drift + stroke + pushed + (ViewConfig.Hold[shownTool] or Vector3.zero)
	local free = CFrame.Angles(turned.X + driftTurn.X, turned.Y + driftTurn.Y, turned.Z + driftTurn.Z + roll)

	-- At rest the tool points a little inwards; in use it turns to the aim point.
	local rest = CFrame.new(place) * CFrame.Angles(math.rad(4), math.rad(10), 0)
	local aim = camera.CFrame:PointToObjectSpace(target)
	if aim.Z > -4 then
		aim = Vector3.new(aim.X, aim.Y, -4)
	end
	-- How far the ice is jumps when you look round. The tool must not jerk along with that.
	aimDepth = approach(aimDepth, math.min(-aim.Z, 30), 5, dt)
	aim *= aimDepth / -aim.Z
	local pointed = CFrame.lookAt(place, aim)
	if toolId == "Lighter" then
		pointed *= CFrame.Angles(math.rad(-28), 0, math.rad(6)) -- tips the flame towards the snow
	end
	local pose: CFrame
	if swung then
		-- Held upright, leaning back a little, and swung around the grip. The edge turns to where it is going.
		local lead = stepSwing(now)
		local yaw = math.rad(ViewConfig.AxeTurn + (swing.Lead - ViewConfig.AxeTurn) * lead)
		pose = CFrame.new(place + ViewConfig.AxeOffset + swingMove) * free * toTurn(swingTurn) * CFrame.Angles(math.rad(16), yaw + math.rad(10), math.rad(-9))
	else
		pose = rest:Lerp(pointed, reach)
		pose = CFrame.new(pose.Position) * free * pose.Rotation
	end
	if slash then
		local since = now - swungAt
		slash.Enabled = not empty and swing ~= ViewConfig.ThrowSwing and since > swingWindup * 0.72 and since < swingWindup + 0.03
	end
	-- An empty hand is held up, open, and stretches out for the weapon that comes back; it trembles with the effort.
	call = approach(call, if empty then (if calling then 1 else 0.4) else 0, if empty then 8 else 9, dt)
	if call > 0.01 then
		local strain = if calling then Vector3.new(math.noise(now * 14, 1.3), math.noise(now * 13, 4.1), 0) * 0.05 else Vector3.zero
		local open = CFrame.new(ViewConfig.CallOffset + bob + drift + pushed + strain) * free * CFrame.Angles(math.rad(26), math.rad(18), math.rad(-14))
		pose = pose:Lerp(open, call)
	end
	if orb then
		local held, other, otherShown, orbGoal = OrbHand.Step(dt, {
			Out = if orbOut and orbSteered then camera.CFrame:PointToObjectSpace(orbOut) else nil,
			Aim = CameraController.GetAimRay().Direction.Unit,
			Look = camera.CFrame,
			Charge = orbCharge,
			Charging = orbCharging,
			Ready = orbReady,
			Idle = not busy and orbReady >= 1 and orbOut == nil,
		})
		local moved = (ViewConfig.HiddenOffset - ViewConfig.RestOffset) * (1 - raised) + (bob + drift + pushed) * 0.8
		pose = CFrame.new(held.Position + moved) * free * held.Rotation
		grip = camera.CFrame * pose
		stepOrb(dt, orbGoal + moved)
		current:PivotTo(if orbPlace == Vector3.zero then grip else CFrame.new(camera.CFrame * orbPlace))
		if leftHand then
			local there = if otherShown then CFrame.new(other.Position + moved * 0.8) * free * other.Rotation else CFrame.new(-2, -9, -1)
			leftHand:Update(camera.CFrame * there, camera.CFrame * (ViewConfig.Shoulder * Vector3.new(-1, 1, 1)))
		end
	else
		pose = CFrame.new(pose.Position + clipPose.Move) * toTurn(clipPose.Turn * math.pi / 180) * pose.Rotation
		grip = camera.CFrame * pose
		current:PivotTo(grip * CFrame.new(clipPose.Lift) * toTurn(clipPose.Roll * math.pi / 180))
		if dial and needle then
			-- From the left end of the scale to the right one; it trembles in the red.
			needleAt = approach(needleAt, math.max(heat, charge), 14, dt)
			local shown = needleAt + (if needleAt > 0.7 then math.noise(now * 24, 5.3) * 0.05 else 0)
			local size = dial.Size.X
			needle.CFrame = dial.CFrame * CFrame.Angles(0, 0, math.rad(130 - 260 * math.clamp(shown, 0, 1.02))) * CFrame.new(0, size * 0.15, size * 0.04)
		end
		for _, part in spinParts do
			part.CFrame *= CFrame.Angles(0, 0, -dt * (part:GetAttribute("Spin") :: number) * (1.5 + 26 * charge ^ 1.5 + 14 * math.exp(-(now - firedAt) * 1.2)))
		end
		if #circling > 0 and tip then
			local head = tip.WorldCFrame
			local front = CFrame.new(head.Position) * current:GetPivot().Rotation
			local by = dt * (1 + 14 * math.exp(-(now - firedAt) * 1.2))
			for _, piece in circling do
				local frame = if piece.Wheel then front else head
				piece.Part.CFrame = frame * (if piece.Wheel then CFrame.Angles(0, 0, piece.Speed * by) else CFrame.Angles(0, piece.Speed * by, 0)) * frame:ToObjectSpace(piece.Part.CFrame)
			end
		end
		stepOffHand(camera.CFrame)
		stepCarry(now)
	end
	if hand then
		local shoulders = ViewConfig.Shoulders[shownTool]
		hand:Update(grip * (ViewConfig.HandHold[shownTool] or CFrame.identity), camera.CFrame * ((if shoulders then shoulders.Right else ViewConfig.Shoulder) + pushed * 0.4 + clipPose.Move * 0.45), camera.CFrame:VectorToWorldSpace(ViewConfig.Elbow + clipPose.Elbow))
		StormRingController.Wear(hand:GetWrist(), dt)
	end

	-- Plasma streams to the bit while it is charged, and small lightning jumps over it.
	if charge > 0.02 and #spinParts > 0 and player:GetAttribute("LowPerformance") ~= true then
		local glow = WeaponLookConfig.Get(shownTool, shownForm, Color3.new(1, 1, 1))
		local bit = spinParts[1]
		for _, part in spinParts do
			if part.Name == "Load" then
				bit = part
			end
		end
		local shown = gather or FireEffects.newGather()
		gather = shown
		shown:Set(bit.Position, charge, glow)
		if now >= nextArc and charge > 0.25 then
			nextArc = now + 0.2 - 0.13 * charge
			local turn = random:NextNumber(0, 6.28)
			local function rim(angle: number, far: number, z: number): Vector3
				return grip.Rotation * Vector3.new(math.cos(angle) * far, math.sin(angle) * far, z) + bit.Position
			end
			local z = random:NextNumber(-0.7, 0.6)
			BoltEffects.Strike(rim(turn, 0.34, z), rim(turn + random:NextNumber(0.8, 1.6), 0.55, z + random:NextNumber(-0.4, 0.4)), 0.022, glow.Color, glow.Core, 0.12)
		end
	elseif gather then
		gather:Set(nil, 0, nil)
	end

	-- What gets hot in use glows softly and cools again.
	stepIdle(now, shownForm)
	warmth = if using and not swung and not (config and config.Cooldown) then math.min(warmth + dt / 1.6, 1) else math.max(warmth - dt / (if swung or (config and config.Cooldown) then 0.9 else 2.6), 0)
	for _, warm in warmParts do
		warm.Part.Color = warm.Cold:Lerp(warm.Hot, warmth)
	end
	if now < drainedUntil then
		for _, piece in carryParts do
			if piece.Part.Name == "Core" then
				piece.Part.Color = DRAINED
			end
		end
	end
	stepReact(now, dt, using and not (config and config.Cooldown))
	current.Parent = camera
	return (tip :: Attachment).WorldPosition
end

return ViewmodelController
