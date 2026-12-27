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
local BoltEffects = require(script.Parent.BoltEffects)
local CrystalEffects = require(script.Parent.CrystalEffects)
local HandRig = require(script.Parent.HandRig)
local CameraController = require(script.Parent.CameraController)
local LavaEffects = require(script.Parent.LavaEffects)
local OrbHand = require(script.Parent.OrbHand)
local StarOrb = require(script.Parent.StarOrb)

local ViewmodelController = {}

local player = Players.LocalPlayer
local random = Random.new()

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
local grip = CFrame.identity -- the hand in the world, last frame

-- The two springs.
local pushed, pushing = Vector3.zero, Vector3.zero -- studs, studs per second
local turned, turning = Vector3.zero, Vector3.zero -- radians, radians per second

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
	loaded = true
	local look = WeaponLookConfig.Get(toolId, form, Color3.new(1, 1, 1))
	for _, part in new:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(weaponParts, part)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part:GetAttribute("Spin") then
				table.insert(spinParts, part)
			end
			if part.Name == "Load" then
				table.insert(loadParts, part)
			elseif part.Name == "Ember" then
				table.insert(warmParts, { Part = part, Cold = Color3.fromRGB(44, 42, 48), Hot = look.Tail:Lerp(Color3.new(0, 0, 0), 0.25) })
			elseif part.Name == "Core" then
				table.insert(warmParts, { Part = part, Cold = part.Color, Hot = Color3.new(0, 0, 0):Lerp(look.Core, 0.7) })
			end
		end
	end
	empty = false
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
	if shownTool ~= toolId then
		local handling = getHandling(toolId)
		push(Vector3.new(0, 2.2, -0.6) * vary(0.3), Vector3.new(-2.4 * vary(0.3), 1.2 * either() * vary(0.5), 1.6 * either() * vary(0.5)) * handling.Loose)
		warmth = 0
		swungAt, firedAt = -10, -10
	end
	shownTool, shownForm = toolId, form
	nextFidget = os.clock() + random:NextNumber(5, 9)
end

local function approach(value: number, goal: number, speed: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-speed * dt))
end

function ViewmodelController.Hide()
	if model then
		model.Parent = nil
	end
	if orb then
		orb:SetOn(false)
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
	firedAt = os.clock()
	warmth = 1
end

-- Every frame, before Update. `out`: where the orb flies. `ready`: 0 to 1, how far the next one has formed.
-- `charging`: it is being charged in the hand now. `steered`: the hand guides it.
function ViewmodelController.SetOrb(out: Vector3?, ready: number, charge: number, charging: boolean, steered: boolean)
	orbOut, orbReady, orbCharge, orbCharging, orbSteered = out, ready, charge, charging, steered
end

-- A throw. Returns the seconds until the orb leaves the hand.
function ViewmodelController.FlickOrb(): number
	return OrbHand.Flick()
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
		push(Vector3.new(0, 0.5, 0.9), Vector3.new(0.5, 0, 0.3))
	end
end

-- For shots that start later than the frame they were asked in.
function ViewmodelController.GetTip(): Vector3?
	return if tip and model and model.Parent then tip.WorldPosition else nil
end

-- Lava that drips from the cannon, small arcs that crawl over the coil.
local function stepIdle(now: number, form: number)
	local place = tip
	if now < nextIdle or not place or player:GetAttribute("LowPerformance") == true then
		return
	end
	local look = WeaponLookConfig.Get(shownTool, form, Color3.new(1, 1, 1))
	if shownTool == "LavaCannon" and form >= 2 then
		nextIdle = now + random:NextNumber(0.5, 1.3)
		LavaEffects.Gob(place.WorldPosition - Vector3.new(0, 0.25, 0), Vector3.zero, 0.16)
	elseif shownTool == "StormCoil" and form >= 4 then
		nextIdle = now + random:NextNumber(0.7, 1.6)
		local frame = place.WorldCFrame
		local from = frame.Position + frame:VectorToWorldSpace(random:NextUnitVector()) * 0.3
		BoltEffects.Strike(from, from + (grip.Position - frame.Position) * 0.4 + random:NextUnitVector() * 0.2, 0.025, look.Color, look.Core, 0.22)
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

-- The left hand under a heavy weapon, moving with it.
local function stepOffHand(now: number, camera: CFrame, interval: number)
	local arm, held = leftHand, ViewConfig.OffHand[shownTool]
	if not arm or not held then
		return
	end
	local place = held.Place
	if held.Move and held.From and held.To then
		local way = ((now - firedAt) / interval - held.From) / (held.To - held.From)
		if way > 0 and way < 1 then
			place += held.Move * math.sin(way * math.pi) ^ 1.5
		end
	end
	arm:Update(grip * OrbHand.Frame(place, held.Fingers, Vector3.yAxis), camera * (ViewConfig.Shoulder * Vector3.new(-1, 1, 1) + pushed * 0.4))
end

local function toTurn(v: Vector3): CFrame
	local size = v.Magnitude
	return if size > 1e-4 then CFrame.fromAxisAngle(v / size, size) else CFrame.identity
end

-- Now and then a tool at rest is shifted in the hand. Returns where to.
local function stepFidget(now: number, toolId: string, busy: boolean): (Vector3, Vector3)
	if busy then
		fidget = nil
		nextFidget = math.max(nextFidget, now + 4)
		return Vector3.zero, Vector3.zero
	end
	if not fidget then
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
	raised = approach(raised, if swapping then 0 else 1, if swapping then 15 else handling.Raise, dt)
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
	local fidgetMove, fidgetTurn = stepFidget(now, shownTool, busy)
	local heave = ViewConfig.Heave[shownTool]
	if heave and using then
		fidgetMove += heave.Push + Vector3.new(math.noise(now * 17, 1.7), math.noise(now * 19, 6.2), math.noise(now * 15, 3.3)) * 2 * heave.Tremble * handling.Stiff / 60
		CameraController.Shake(heave.Shake, 0.15)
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
		grip = camera.CFrame * pose
		current:PivotTo(grip)
		for _, part in spinParts do
			part.CFrame *= CFrame.Angles(0, 0, -dt * (1.5 + 30 * math.exp(-(now - firedAt) * 1.2)))
		end
		stepOffHand(now, camera.CFrame, if config then 1 / config.HitsPerSecond else 1)
	end
	if hand then
		hand:Update(grip * (ViewConfig.HandHold[shownTool] or CFrame.identity), camera.CFrame * (ViewConfig.Shoulder + pushed * 0.4))
	end

	-- What gets hot in use glows softly and cools again.
	stepIdle(now, shownForm)
	warmth = if using and not swung and not (config and config.Cooldown) then math.min(warmth + dt / 1.6, 1) else math.max(warmth - dt / (if swung or (config and config.Cooldown) then 0.9 else 2.6), 0)
	for _, warm in warmParts do
		warm.Part.Color = warm.Cold:Lerp(warm.Hot, warmth)
	end
	current.Parent = camera
	return (tip :: Attachment).WorldPosition
end

return ViewmodelController
