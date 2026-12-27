--!strict
-- LavaEffects: lava as a thick fluid: a gush of blobs that hang together, stretch as they fly and tear into drops
-- (LavaEffects.Pour), gobs that fly off, stick to what they hit and run down it (Gob), lumps of crust that tumble away, and the
-- pool that is left. Blobs are WeaponModels.LavaBlob and LavaGob (our own), painted like flowing lava. Only looks: ShotService melts.
-- Settings: ViewConfig.Lava, ToolConfig.Flow. Low Performance: fewer blobs, no gobs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local ToolConfig = require(Shared.Config.ToolConfig)
local ViewConfig = require(Shared.Config.ViewConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ShotPath = require(Shared.Util.ShotPath)
local FireEffects = require(script.Parent.FireEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local LavaEffects = {}

local LAVA = ViewConfig.Lava
local WHITE = Color3.new(1, 1, 1)
local COLD = Color3.fromRGB(62, 78, 104) -- orange times this is dark stone, not dark red
local random = Random.new()

-- Called every frame with its age in seconds; false: it is over.
type Piece = { Part: BasePart, Age: number, Step: (age: number, dt: number) -> boolean }
local pieces: { Piece } = {}
local running: RBXScriptConnection? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function setGround()
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
end

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function step(dt: number)
	for index = #pieces, 1, -1 do
		local piece = pieces[index]
		piece.Age += dt
		if piece.Age >= 0 and not piece.Step(piece.Age, dt) then
			piece.Part:Destroy()
			pieces[index] = pieces[#pieces]
			table.remove(pieces)
		end
	end
	if #pieces == 0 and running then
		running:Disconnect()
		running = nil
	end
end

local function getShape(name: string): Vector3
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(name)
	return if source and source:IsA("BasePart") then source.Size else Vector3.one
end

local function clone(name: string): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(name)
	if not source or not source:IsA("BasePart") or #pieces >= LAVA.Most then
		return nil
	end
	local part = source:Clone()
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Size = Vector3.one * 0.05
	return part
end

local function add(part: BasePart, move: (number, number) -> boolean, late: number?)
	part.CFrame = CFrame.new(0, -500, 0)
	part.Parent = workspace.Terrain
	table.insert(pieces, { Part = part, Age = -(late or 0), Step = move })
	if not running then
		running = RunService.PreRender:Connect(step)
	end
end

-- `cooled`: 0 molten to 1 dark stone.
local function cool(paint: SurfaceAppearance?, glow: number, cooled: number)
	if paint then
		paint.Color = WHITE:Lerp(COLD, cooled)
		paint.EmissiveStrength = glow * (1 - cooled)
	end
end

local function along(place: Vector3, way: Vector3): CFrame
	return if way.Magnitude > 0.01 then CFrame.lookAlong(place, way) else CFrame.new(place)
end

-- A gob of lava: it flies, and where it hits something it spreads flat, sticks and runs down, cools and is gone.
function LavaEffects.Gob(place: Vector3, speed: Vector3, wide: number, late: number?)
	local part = if isLow() then nil else clone("LavaGob")
	if not part then
		return
	end
	setGround()
	local paint = part:FindFirstChildOfClass("SurfaceAppearance")
	local glow = LAVA.GobGlow -- small ones are molten through and through
	cool(paint, glow, 0)
	local roll = CFrame.Angles(0, 0, random:NextNumber(0, 6.28))
	local stuck: Vector3? = nil
	local stuckAt = 0
	local run = random:NextNumber(LAVA.RunDown * 0.5, LAVA.RunDown)
	local stay = random:NextNumber(LAVA.Stay * 0.6, LAVA.Stay)
	add(part, function(age, dt)
		if stuck then
			local since = age - stuckAt
			local way = since / stay
			if way >= 1 then
				return false
			end
			-- It slides down along the surface, slower and slower, and leaves a long drop.
			local down = -Vector3.yAxis - stuck * -stuck.Y
			local slope = down.Magnitude
			place += (if slope > 0.05 then down.Unit else Vector3.zero) * run * slope * math.exp(-1.6 * since) * dt
			local flat = math.min(since / 0.12, 1)
			local thin = 1 - way ^ 4
			local long = wide * (1 + (0.55 + 0.9 * slope * math.min(since * 1.5, 1)) * flat)
			part.Size = Vector3.new(wide * (1 + 0.4 * flat) * thin, wide * (1 - 0.68 * flat) * thin, long * thin) + Vector3.one * 0.02
			local ahead = if slope > 0.05 then down.Unit else stuck:Cross(Vector3.xAxis).Unit
			part.CFrame = CFrame.fromMatrix(place, ahead:Cross(stuck), stuck, -ahead)
			cool(paint, glow, math.clamp((way - 0.3) / 0.6, 0, 1))
			return true
		end
		if age > 2.2 then
			return false
		end
		speed -= Vector3.new(0, LAVA.Fall * dt, 0)
		local hit = if age > 0.05 then workspace:Raycast(place, speed * dt * 1.2, rayParams) else nil
		if hit then
			place, stuck, stuckAt = hit.Position, hit.Normal, age
			if wide > 0.3 and random:NextNumber() < 0.4 then
				MeltEffectsController.Quench(place, 1)
			end
			return true
		end
		place += speed * dt
		local stretch = math.min(1 + speed.Magnitude * 0.014, 1.5)
		local thick = wide * math.min(0.4 + age * 8, 1) / math.sqrt(stretch)
		part.Size = Vector3.new(thick, thick, wide * stretch)
		part.CFrame = along(place, speed) * roll
		return true
	end, late)
end

-- A gob that pulls a string of smaller ones behind it, as thick fluid does.
local function string(place: Vector3, speed: Vector3, wide: number)
	for index, share in { 1, 0.72, 0.46 } do
		LavaEffects.Gob(place, speed * (1 - 0.015 * (index - 1)), wide * share, (index - 1) * wide * 0.4 / math.max(speed.Magnitude, 8))
	end
end

-- Turns `normal` aside by `angle`, at `turn` round it.
local function tilt(normal: Vector3, angle: number, turn: number): Vector3
	local frame = CFrame.lookAlong(Vector3.zero, normal)
	return (frame.LookVector * math.cos(angle) + (frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)) * math.sin(angle)).Unit
end

local LONGEST_FALL = 4 -- seconds, as in ShotService

-- A gush of lava from the `tip`, along the way of ToolConfig.Flow. `touched(place)` runs when its head reaches the spot aimed
-- at, `ended(place)` where it stops. `air`: aimed at nothing: it falls until it touches something.
function LavaEffects.Pour(flow: ToolConfig.Flow, eye: Vector3, tip: Vector3, point: Vector3, air: boolean, look: WeaponLookConfig.Form, touched: (Vector3) -> (), ended: (Vector3) -> ())
	local velocity = ToolConfig.GetShotVelocity(flow, eye, point)
	local hitAt, touches = ToolConfig.GetFlowSeconds(flow, eye, point), true
	if air then
		hitAt, point, touches = ShotPath.FindLanding(flow, eye, velocity, 7 / flow.Speed, LONGEST_FALL)
	end
	-- It burns and smokes on its way.
	local burning = if isLow() then nil else FireEffects.newTail(flow.Size * 0.5, look, true)
	local goneAt = hitAt + flow.Through
	local aside = tip - eye -- it leaves from the tool and joins the true way soon
	local count = if isLow() then 5 else LAVA.Blobs
	local hasTouched, hasEnded = false, false
	for index = 1, count do
		local part = clone("LavaBlob")
		if not part then
			break
		end
		local back = (index - 1) / math.max(count - 1, 1) -- 0 = the head
		-- A fat head, an uneven body and a thin end.
		local full = flow.Size * (if index == 1 then 1.12 else (1 - 0.62 * back ^ 1.6) * random:NextNumber(0.82, 1.08))
		local paint = part:FindFirstChildOfClass("SurfaceAppearance")
		local glow = if paint then paint.EmissiveStrength else 0
		local roll, turning = random:NextNumber(0, 6.28), random:NextNumber(-3, 3)
		local seed = random:NextNumber(0, 100)
		local before: Vector3? = nil
		local nextDrip = random:NextNumber(0.3, 0.6)
		local nextSteam = 0
		add(part, function(age, dt)
			local way = math.min(age, goneAt)
			local wobble = Vector3.new(math.noise(age * 3, seed), math.noise(age * 3, seed + 20), math.noise(age * 3, seed + 40)) * LAVA.Wobble * math.min(age * 3, 1) * flow.Size
			local at = ToolConfig.GetShotPlace(flow, eye, velocity, way) + aside * math.max(1 - age / 0.3, 0) + wobble
			local moved = if before then at - before else velocity * dt
			before = at
			if index == 1 and burning and age < hitAt then
				burning.Point.WorldPosition = at - moved.Unit * flow.Size * 0.5
			end
			if index == 1 and age >= hitAt and not hasTouched then
				hasTouched = true
				if burning then
					FireEffects.EndTail(burning)
				end
				if touches then
					touched(point)
				end
			end
			if age >= goneAt then
				if not hasEnded then
					hasEnded = true
					if touches then
						ended(at)
					end
				end
				return false
			end
			if index % 4 == 1 and age > hitAt and age >= nextSteam then
				nextSteam = age + 0.05
				MeltEffectsController.Quench(at, 1.3) -- it eats its way in
			end
			-- It pulses like something thick; the further it flies, the more it tears into drops.
			local tear = math.clamp(age / 0.9, 0, 1)
			local pulse = 1 + math.sin(age * 15 + index * 1.9) * (0.05 + 0.13 * tear)
			local start = math.min(0.22 + age * 5, 1)
			local inside = if age > hitAt then 1 - 0.35 * (age - hitAt) / math.max(flow.Through, 0.01) else 1 -- it leaves some of itself on the ice
			local thick = full * pulse * start * inside
			local spacing = flow.Speed * LAVA.Seconds / count
			-- Never longer than it has come: it must not reach back past the barrel.
			local long = math.min(math.max(spacing * (1.9 - 0.45 * tear), thick * 1.15), 0.4 + age * flow.Speed * 1.6)
			part.Size = Vector3.new(thick, thick * (2 - pulse), long)
			part.CFrame = along(at, moved) * CFrame.Angles(0, 0, roll + turning * age)
			cool(paint, glow, math.min(age * 0.35, 0.4)) -- a skin forms in the cold air
			if age >= nextDrip and index % 2 == 0 then
				nextDrip = age + random:NextNumber(0.22, 0.5)
				LavaEffects.Gob(at, velocity * 0.45 + random:NextUnitVector() * 5, full * (0.07 + random:NextNumber() ^ 2 * 0.2))
			end
			return true
		end, back * LAVA.Seconds)
	end
end

-- Where the head hits: a crown of gobs that stick to the ice all round, and lumps of crust that tumble away.
function LavaEffects.Splash(place: Vector3, normal: Vector3, radius: number)
	if isLow() then
		return
	end
	local up = (normal + Vector3.new(0, 0.7, 0)).Unit
	for index = 1, LAVA.Gobs do
		local out = tilt(up, random:NextNumber(0.25, 1.25), index * 2.4)
		string(place + normal * 1.5, out * random:NextNumber(14, 34), math.min(radius * (0.012 + random:NextNumber() ^ 2 * 0.045), 1.4))
	end
	for index = 1, 5 do
		local part = clone("LavaChunk")
		if not part then
			return
		end
		local shape = getShape("LavaChunk") * radius * random:NextNumber(0.05, 0.1)
		local at, speed = place, tilt(up, random:NextNumber(0.3, 0.8), index * 1.26 + 0.4) * random:NextNumber(30, 44)
		local spin = random:NextUnitVector() * 9
		local turn = CFrame.identity
		add(part, function(age, dt)
			if age >= 1.3 then
				return false
			end
			speed -= Vector3.new(0, LAVA.Fall * dt, 0)
			at += speed * dt
			turn *= CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt)
			part.Size = shape * math.clamp((1.3 - age) * 5, 0.03, 1)
			part.CFrame = CFrame.new(at) * turn
			return true
		end)
	end
end

-- Round the hole the lava eats on into the ice: it runs down the walls, steam hisses out, and the glow dies slowly.
function LavaEffects.Seep(place: Vector3, eye: Vector3, radius: number)
	if isLow() then
		return
	end
	local back = eye - place
	local toYou = if back.Magnitude > 0.1 then back.Unit else Vector3.yAxis
	local frame = CFrame.lookAlong(place, toYou)
	-- A spot on the ice round the hole, or in it.
	local function find(share: number): RaycastResult?
		setGround()
		local turn = random:NextNumber(0, math.pi * 2)
		local out = frame.RightVector * math.cos(turn) + frame.UpVector * math.sin(turn)
		return workspace:Raycast(place + toYou * radius * 0.5, (out * share - toYou * random:NextNumber(0.2, 0.9)).Unit * radius * 2.2, rayParams)
	end
	for index = 1, LAVA.Seeps do
		-- Once the hole is there.
		task.delay(0.35 + index * 0.05, function()
			local hit = find(random:NextNumber(0.7, 1.3))
			if hit then
				LavaEffects.Gob(hit.Position + hit.Normal * 0.5, -hit.Normal * 12, radius * random:NextNumber(0.04, 0.085))
			end
		end)
	end
	task.spawn(function()
		local seconds = 0
		while seconds < LAVA.Steam do
			local left = 1 - seconds / LAVA.Steam
			for _ = 1, if left > 0.5 then 2 else 1 do
				local hit = find(random:NextNumber(0.2, 1.4))
				if hit then
					MeltEffectsController.Quench(hit.Position + hit.Normal * 0.6, 1.5 + 1.8 * left)
				end
			end
			if random:NextNumber() < 0.45 then
				SoundController.Play("MeltHit", place, 0.4 + 0.6 * left)
			end
			seconds += task.wait(0.1 + 0.1 * (1 - left))
		end
	end)
	local glow = Instance.new("Attachment")
	glow.Name = "LavaGlow"
	glow.Parent = workspace.Terrain
	glow.WorldPosition = place + toYou * 2
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = Color3.fromRGB(255, 122, 44), math.min(radius * 1.8, 40), 1.6, false
	lamp.Parent = glow
	TweenService:Create(lamp, TweenInfo.new(LAVA.Steam + 1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 0 }):Play()
	task.delay(LAVA.Steam + 1, glow.Destroy, glow)
end

-- A pool of lava on the floor under `place`: it spreads, spits, cools down and sinks away. `radius`: studs.
function LavaEffects.Pool(place: Vector3, radius: number, seconds: number, bubbles: number)
	setGround()
	local floor = workspace:Raycast(place, Vector3.new(0, -70, 0), rayParams)
	local part = if floor and floor.Normal.Y > 0.45 then clone("LavaPool") else nil
	if not floor or not part then
		return
	end
	local shape = getShape("LavaPool") * Vector3.new(radius * 2, radius * 1.1, radius * 2)
	local paint = part:FindFirstChildOfClass("SurfaceAppearance")
	local glow = if paint then paint.EmissiveStrength else 0
	-- A little up, so that it fills the round bottom of the hole.
	local base = CFrame.new(floor.Position + Vector3.new(0, radius * 0.02, 0)) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	add(part, function(age)
		if age >= seconds then
			return false
		end
		local spread = 1 - (1 - math.min(age / 0.7, 1)) ^ 3
		local gone = math.clamp((age - (seconds - 0.8)) / 0.8, 0, 1)
		local wide = math.max((0.15 + 0.85 * spread) * (1 - 0.25 * gone), 0.02)
		part.Size = Vector3.new(shape.X * wide, shape.Y, shape.Z * wide)
		part.CFrame = base - Vector3.new(0, gone * gone * (shape.Y + radius * 0.12), 0)
		cool(paint, glow, math.clamp((age - seconds * 0.35) / (seconds * 0.4), 0, 1))
		return true
	end)
	if isLow() then
		return
	end
	for index = 1, bubbles do
		task.delay(0.5 + index / bubbles * (seconds * 0.55), function()
			local angle, far = random:NextNumber(0, 6.28), radius * 0.6 * math.sqrt(random:NextNumber())
			local spot = base.Position + Vector3.new(math.cos(angle) * far, shape.Y * 0.8, math.sin(angle) * far)
			for _ = 1, 2 do
				LavaEffects.Gob(spot, tilt(Vector3.yAxis, random:NextNumber(0.1, 0.5), random:NextNumber(0, 6.28)) * random:NextNumber(11, 18), radius * random:NextNumber(0.04, 0.07))
			end
		end)
	end
end

local preloaded = false

-- Paint is only made ready once it is in the world, which takes seconds: a speck of each painted shape stays there.
function LavaEffects.Preload()
	if preloaded then
		return
	end
	preloaded = true
	for index, name in { "LavaChunk", "LavaPool", "LavaBlob", "LavaGob" } do
		local speck = clone(name)
		if speck then
			speck.Name = "PaintSpeck"
			speck.Position = Vector3.new(index, -60, 4)
			speck.Parent = workspace.Terrain
		end
	end
end

return LavaEffects
