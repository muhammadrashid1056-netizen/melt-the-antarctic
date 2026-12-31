--!strict
-- PetsWorldController: draws every player's equipped pets in the world and plays the hit effect. Purely visual: the server
-- decides what pets melt (PetService). Pets walk on the ground and mind their own business: while the server has ice for one
-- (attribute Work, see PetWork) it runs there, round what is in its way, and strikes at it; otherwise it roams about near its
-- owner (PetLookConfig.Roam): walks somewhere, looks round, sits, visits another pet. It isn't tied to how the owner moves or
-- looks; only when they have gone far does it run after them. Every client roams on its own, so players see them in other spots.
-- A species with a model (PetLookConfig, PetRigs) moves like an animal; the others are still placeholders: a small ball with two
-- eyes in its species colour that hops along; Golden ones get a gold ring.
-- Reads each Player's "Pets" folder (Species, Rarity, Golden, Slot attributes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)

local PetLookConfig = require(ReplicatedStorage.Shared.Config.PetLookConfig)

local PetRigs = require(script.Parent.Parent.PetRigs)

local PetsWorldController = {}

local SHOW_DISTANCE = 220 -- studs from the camera; farther owners' pets are hidden
local LUNGE_SECONDS = 0.25

type PetView = {
	Model: Model,
	Body: BasePart,
	Owner: Player,
	Slot: number,
	Bob: number, -- phase so pets don't bob together
	LungeUntil: number,
	NextLook: number, -- os.clock of the next ground check
	Walker: Walker,
	Species: string,
	Work: Vector3?, -- the ice it is melting (server: PetWork); without, it roams
}

type Walker = {
	Rig: PetRigs.Rig?, -- only a species with a model
	Size: number, -- 1 is a big wolf
	Position: Vector3, -- of the paws
	Speed: number,
	Yaw: number,
	Up: Vector3, -- of the ground, smoothed
	Normal: Vector3,
	Height: number, -- of the ground under it
	Spot: Vector3?, -- where it is going or staying, on its own
	Pace: number,
	StayUntil: number, -- 0: still on its way
	Catching: boolean, -- it runs after its owner
	NoticeAt: number,
	Leash: number,
	WatchFrom: number,
	Going: boolean,
	RestSince: number,
	Steer: number, -- radians off the straight way, to get round something
	SteerUntil: number,
	Blocked: boolean, -- it stands at the ice it is going to
	Nearest: number, -- the closest it has come to its goal
	Stuck: number, -- seconds without coming closer
	Through: boolean, -- found no way round: it goes straight through
	AimAt: Vector3?,
	AimUntil: number,
	Drawn: boolean,
	Late: number, -- seconds not posed yet (far away: every third frame)
}

local views: { [string]: PetView } = {} -- "<userId>:<petId>"
local container: Folder
local landOrWater = RaycastParams.new() -- the same, and the sea
local solidGround = RaycastParams.new() -- everything you can stand on, except characters and pets
local frame = 0

local function lowPerformance(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function keyOf(owner: Player, petId: number): string
	return `{owner.UserId}:{petId}`
end

local function buildModel(species: string, rarity: number, golden: boolean): (Model, BasePart)
	local info = PetConfig.Get(species)
	local size = 1.35 * PetLookConfig.RarityScale[math.clamp(rarity, 1, #PetLookConfig.RarityScale)]
	local model = Instance.new("Model")
	model.Name = species

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(size, size, size)
	body.Color = info.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Parent = model

	for side = -1, 1, 2 do
		local eye = Instance.new("Part")
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(size * 0.18, size * 0.18, size * 0.18)
		eye.Color = Color3.new(0, 0, 0)
		eye.Anchored = false
		eye.CanCollide = false
		eye.CanQuery = false
		eye.CanTouch = false
		eye.Massless = true
		eye.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = body
		weld.Part1 = eye
		-- The model faces -Z (the body's front): eyes on the front, a little up and apart.
		weld.C0 = CFrame.new(side * size * 0.2, size * 0.12, -size * 0.45)
		weld.Parent = eye
	end

	if golden then
		local ring = Instance.new("Part")
		ring.Name = "GoldRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.12, size * 1.35, size * 1.35)
		ring.Color = Color3.fromRGB(255, 205, 60)
		ring.Material = Enum.Material.Neon
		ring.Massless = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = body
		weld.Part1 = ring
		weld.C0 = CFrame.Angles(0, 0, math.pi / 2) -- the ring lies flat around the body
		weld.Parent = ring
	end

	model.PrimaryPart = body
	return model, body
end

local function removeView(key: string)
	local view = views[key]
	if view then
		view.Model:Destroy()
		views[key] = nil
	end
end

local function between(range: NumberRange): number
	return range.Min + math.random() * (range.Max - range.Min)
end

local function newWalker(rig: PetRigs.Rig?, size: number): Walker
	return {
		Rig = rig,
		Size = size,
		Position = Vector3.new(0, -10000, 0), -- far off: it appears at its place
		Speed = 0,
		Yaw = 0,
		Up = Vector3.yAxis,
		Normal = Vector3.yAxis,
		Height = 0,
		Spot = nil,
		Pace = 5,
		StayUntil = 0,
		Catching = false,
		NoticeAt = 0,
		Leash = between(PetLookConfig.Roam.Leash),
		WatchFrom = 0,
		Going = false,
		RestSince = os.clock(),
		Steer = 0,
		SteerUntil = 0,
		Blocked = false,
		Nearest = math.huge,
		Stuck = 0,
		Through = false,
		AimAt = nil,
		AimUntil = 0,
		Drawn = false,
		Late = 0,
	}
end

-- One pet's view: made when it is new.
local function show(key: string, owner: Player, slot: number, species: string, rarity: number, golden: boolean)
	local known = views[key]
	if known then
		known.Slot = slot
		return
	end
	local rig = if PetRigs.Has(species) then PetRigs.Build(species, rarity, golden, lowPerformance()) else nil
	local model, body
	if rig then
		model, body = rig.Model, rig.Model.PrimaryPart :: BasePart
	else
		model, body = buildModel(species, rarity, golden)
	end
	views[key] = {
		Model = model,
		Body = body,
		Owner = owner,
		Slot = slot,
		Bob = math.random() * 6.28,
		LungeUntil = 0,
		NextLook = 0,
		Walker = newWalker(rig, if rig then rig.Scale else 0.6),
		Species = species,
	}
end

-- Makes the views for one owner match the pets in their folder that have a slot.
local function syncOwner(owner: Player)
	local folder = owner:FindFirstChild("Pets")
	local wanted: { [string]: boolean } = {}
	if folder then
		for _, entry in folder:GetChildren() do
			local petId = tonumber(entry.Name)
			local species = entry:GetAttribute("Species")
			local rarity = entry:GetAttribute("Rarity")
			local slot = entry:GetAttribute("Slot")
			if petId and type(species) == "string" and PetConfig.Species[species] and type(rarity) == "number" and type(slot) == "number" and slot > 0 then
				local key = keyOf(owner, petId)
				wanted[key] = true
				show(key, owner, slot, species, rarity, entry:GetAttribute("Golden") == true)
				local work = entry:GetAttribute("Work")
				local view = views[key]
				if work ~= view.Work then
					view.Walker.Stuck = 0
					view.Walker.Through = false
					view.Walker.Nearest = math.huge
				end
				view.Work = if typeof(work) == "Vector3" then work else nil
			end
		end
	end
	for key, view in views do
		if view.Owner == owner and not wanted[key] then
			removeView(key)
		end
	end
end

local function watchOwner(owner: Player)
	local function watchFolder(folder: Instance)
		folder.ChildAdded:Connect(function(entry)
			entry.AttributeChanged:Connect(function()
				syncOwner(owner)
			end)
			syncOwner(owner)
		end)
		folder.ChildRemoved:Connect(function()
			syncOwner(owner)
		end)
		for _, entry in folder:GetChildren() do
			entry.AttributeChanged:Connect(function()
				syncOwner(owner)
			end)
		end
		syncOwner(owner)
	end
	local existing = owner:FindFirstChild("Pets")
	if existing then
		watchFolder(existing)
	end
	owner.ChildAdded:Connect(function(child)
		if child.Name == "Pets" then
			watchFolder(child)
		end
	end)
end

local function flash(from: Vector3, to: Vector3)
	local distance = (to - from).Magnitude
	if distance < 0.5 then
		return
	end
	local line = Instance.new("Part")
	line.Anchored = true
	line.CanCollide = false
	line.CanQuery = false
	line.CanTouch = false
	line.Material = Enum.Material.Neon
	line.Color = Color3.fromRGB(255, 170, 60)
	line.Size = Vector3.new(0.12, 0.12, distance)
	line.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2)
	line.Parent = container
	task.delay(0.12, function()
		line:Destroy()
	end)
end

-- Thin strokes across the ice, seen from the pet: more and longer ones from a stronger pet.
local function strokes(from: Vector3, to: Vector3, rarity: number)
	local camera = workspace.CurrentCamera
	local look = PetLookConfig.Strike
	if (to - from).Magnitude < 0.5 or (camera and (to - camera.CFrame.Position).Magnitude > look.Range) then
		return
	end
	local face = CFrame.lookAt(to, from) * CFrame.Angles(0, 0, (if math.random() < 0.5 then 1 else -1) * (0.5 + math.random() * 0.3))
	local count = 3 + math.max(rarity - 3, 0)
	local size = PetLookConfig.RarityScale[math.clamp(rarity, 1, #PetLookConfig.RarityScale)]
	for k = 1, count do
		local i = k - (count + 1) / 2
		local long = look.Length * size * (1 - 0.2 * math.abs(i))
		local stroke = Instance.new("Part")
		stroke.Anchored = true
		stroke.CanCollide = false
		stroke.CanQuery = false
		stroke.CanTouch = false
		stroke.CastShadow = false
		stroke.Material = Enum.Material.Neon
		stroke.Color = look.Color
		stroke.Transparency = 0.25
		stroke.Size = Vector3.new(look.Width, 0.05, look.Width)
		stroke.CFrame = face * CFrame.new(i * 0.3, long / 2, -0.25)
		stroke.Parent = container
		local draw = TweenService:Create(stroke, TweenInfo.new(look.Fade * 0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Size = Vector3.new(look.Width, long, look.Width),
			CFrame = face * CFrame.new(i * 0.3, 0, -0.25),
		})
		draw:Play()
		task.delay(look.Fade * 0.4, function()
			TweenService:Create(stroke, TweenInfo.new(look.Fade, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
				Size = Vector3.new(0.01, long * 0.7, 0.01),
				Transparency = 1,
			}):Play()
		end)
		task.delay(look.Fade * 1.5, function()
			stroke:Destroy()
		end)
	end
end

local function turnTo(from: number, to: number, share: number): number
	local difference = (to - from + math.pi) % (math.pi * 2) - math.pi
	return from + difference * share
end

-- Angles a pet tries when something is in its way, on the side it last went round first.
local ROUND = { 0.6, 1.15, 1.75, -0.6, -1.15, -1.75 }

-- Looks where a pet is going: straight on, round something, or no further because this is the ice it wants.
local function steer(walker: Walker, away: Vector3, distance: number, now: number, working: boolean)
	walker.Blocked = false
	if walker.Through or distance < 1.5 then
		walker.Steer = 0
		return
	end
	local from = walker.Position + Vector3.new(0, 1.3, 0)
	local function open(angle: number): boolean
		local way = CFrame.Angles(0, angle, 0):VectorToWorldSpace(away.Unit)
		local hit = workspace:Raycast(from, way * math.min(3.4, distance + 1), solidGround)
		return hit == nil or hit.Normal.Y > 0.5
	end
	if open(0) then
		if now > walker.SteerUntil then
			walker.Steer = 0
		end
		return
	end
	if working and distance < 8 then
		walker.Blocked = true
		return
	end
	local sign = if walker.Steer < 0 then -1 else 1
	for _, angle in ROUND do
		if open(angle * sign) then
			walker.Steer = angle * sign
			walker.SteerUntil = now + 0.5
			return
		end
	end
	walker.Steer = math.pi * 0.9 * sign
	walker.SteerUntil = now + 0.5
end

-- A spot near the owner, on dry ground at about their height, with a free way from them.
local function pickSpot(view: PetView, walker: Walker, root: BasePart, near: number, far: number, fresh: boolean): Vector3?
	local roam = PetLookConfig.Roam
	local facing = math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)
	local friend: Vector3? = nil
	if not fresh and math.random() < roam.Meet then
		for _, other in views do
			if other ~= view and other.Owner == view.Owner and not other.Work and other.Walker.StayUntil > 0 and math.random() < 0.5 then
				friend = other.Walker.Position
			end
		end
	end
	for try = 1, 8 do
		local at: Vector3
		local turn = math.random() * math.pi * 2
		if friend and try <= 3 then
			at = Vector3.new(friend.X, root.Position.Y, friend.Z) + CFrame.Angles(0, turn, 0).LookVector * (2.6 + walker.Size * 1.6)
		else
			if math.random() < roam.Ahead then
				turn = facing + (math.random() - 0.5) * 2.2
			end
			at = root.Position + CFrame.Angles(0, turn, 0).LookVector * (near + math.random() * (far - near))
			local crowded = not fresh and ((at - walker.Position) * Vector3.new(1, 0, 1)).Magnitude < roam.Step
			for _, other in views do
				local taken = other.Work or other.Walker.Spot
				if other ~= view and taken and ((at - taken) * Vector3.new(1, 0, 1)).Magnitude < roam.Apart then
					crowded = true
				end
			end
			if crowded and try < 7 then
				continue
			end
		end
		local way = at - root.Position
		local wall = workspace:Raycast(root.Position + Vector3.new(0, 1, 0), way, solidGround)
		if wall and wall.Normal.Y < 0.5 then
			if wall.Distance < near then
				continue
			end
			at = root.Position + way.Unit * (wall.Distance - 2.5)
		end
		local ground = workspace:Raycast(at + Vector3.new(0, 8, 0), Vector3.new(0, -8 - roam.Drop, 0), landOrWater)
		if ground and ground.Material ~= Enum.Material.Water and ground.Normal.Y > 0.6 then
			return ground.Position
		end
	end
	return nil
end

-- What it does with no ice to melt: where to, how fast, for how long.
local function roamAbout(view: PetView, walker: Walker, root: BasePart, now: number)
	local roam = PetLookConfig.Roam
	local from = ((root.Position - walker.Position) * Vector3.new(1, 0, 1)).Magnitude
	if not walker.Catching then
		if from <= walker.Leash then
			walker.NoticeAt = 0
		elseif walker.NoticeAt == 0 then
			walker.NoticeAt = now + between(roam.Notice)
		elseif now > walker.NoticeAt then
			walker.Catching = true
			walker.Spot = nil
		end
	end
	local spot = walker.Spot
	if walker.Catching then
		-- You went on while it ran: it makes for another spot, but not at every step you take.
		if not spot or ((spot - root.Position) * Vector3.new(1, 0, 1)).Magnitude > walker.Leash * 0.7 then
			walker.Spot = pickSpot(view, walker, root, roam.Catch.Min, roam.Catch.Max, true) or root.Position - Vector3.new(0, 3, 0)
			walker.StayUntil = 0
			walker.Nearest = math.huge
			walker.Stuck = 0
		end
		return
	end
	if spot and (walker.StayUntil == 0 or now < walker.StayUntil) then
		return
	end
	walker.Spot = pickSpot(view, walker, root, roam.Near, roam.Far, false) or walker.Position
	walker.Pace = if math.random() < roam.Dash then roam.DashPace else between(roam.Pace)
	walker.StayUntil = 0
	walker.Nearest = math.huge
	walker.Stuck = 0
	walker.Through = false
end

-- It has come to its spot.
local function arrive(walker: Walker, now: number)
	local roam = PetLookConfig.Roam
	walker.Catching = false
	walker.NoticeAt = 0
	walker.StayUntil = now + between(if math.random() < roam.Nap then roam.NapStay else roam.Stay)
	walker.WatchFrom = if math.random() < roam.Watch then now + 0.5 + math.random() * 2 else math.huge
end

-- Moves a pet one frame and poses it.
local function walk(view: PetView, walker: Walker, root: BasePart, cameraAt: Vector3?, now: number, dt: number)
	local config = PetLookConfig.Walk
	local work = view.Work
	local apart = root.Position - walker.Position
	local flatApart = (apart * Vector3.new(1, 0, 1)).Magnitude
	if walker.Position.Y < -5000 or (not work and (flatApart > config.TooFar or math.abs(apart.Y) > 45)) then
		-- Just made, just arrived, or you were carried off: it is there at once.
		local at = pickSpot(view, walker, root, 5, 12, true) or root.Position - Vector3.new(0, 3, 0)
		walker.Position = at
		walker.Height = at.Y
		walker.Speed = 0
		walker.Yaw = math.random() * math.pi * 2
		walker.Spot = at
		walker.Going = false
		walker.Through = false
		arrive(walker, now)
		view.NextLook = 0
	end
	if work then
		walker.Spot = nil
		walker.Catching = false
	else
		roamAbout(view, walker, root, now)
	end

	-- The ground under it.
	local look = now >= view.NextLook
	if look then
		view.NextLook = now + config.RayEvery * (0.8 + math.random() * 0.4)
		-- Low, so that it doesn't end up on top of a low wall. Going straight through, it takes your height.
		local at = walker.Position
		local feet = if walker.Through and not work then root.Position.Y - 3 else at.Y
		local from = if feet - at.Y > 5 then feet + 5 else at.Y + 3
		local ground = workspace:Raycast(Vector3.new(at.X, from, at.Z), Vector3.new(0, -30, 0), solidGround)
		if not ground or ground.Position.Y < feet - 10 then
			ground = workspace:Raycast(Vector3.new(at.X, feet + 8, at.Z), Vector3.new(0, -40, 0), solidGround) or ground
		end
		if ground then
			walker.Height = ground.Position.Y
			walker.Normal = if ground.Normal.Y > 0.5 then ground.Normal else Vector3.yAxis
		else
			walker.Height = feet
			walker.Normal = Vector3.yAxis
		end
	end
	local goal = work or walker.Spot or walker.Position
	local away = (goal - walker.Position) * Vector3.new(1, 0, 1)
	local distance = away.Magnitude

	if look and distance > 0.1 then
		steer(walker, away, distance, now, work ~= nil)
		-- No nearer for a while: there is no way round.
		if distance < walker.Nearest - 0.5 or not walker.Going or walker.Blocked then
			walker.Nearest = distance
			walker.Stuck = 0
		else
			walker.Stuck += config.RayEvery
			if walker.Stuck > config.GiveUpAfter then
				if work or walker.Catching then
					walker.Through = true
				else
					arrive(walker, now) -- then it stays here
				end
			end
		end
		if not walker.Going then
			walker.Through = false
		end
	end

	if work then
		walker.Going = distance > config.Reach + config.ReachSize * walker.Size and not walker.Blocked
	else
		walker.Going = walker.StayUntil == 0 and distance > config.StopDistance
		if walker.StayUntil == 0 and not walker.Going then
			arrive(walker, now)
		end
	end
	local velocity = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local top = if work
		then PetConfig.Work.RunSpeed
		elseif walker.Catching then math.max(config.MinTop, velocity.Magnitude * config.TopFactor) + math.max(flatApart - config.HurryFrom, 0) * config.Hurry
		else walker.Pace
	local wanted = if walker.Going then math.clamp(distance * config.Chase, 2, top) else 0
	walker.Speed += (wanted - walker.Speed) * (1 - math.exp(-config.Accelerate * dt))
	if walker.Speed < 0.15 and wanted == 0 then
		walker.Speed = 0
	end
	local yawBefore = walker.Yaw
	local pace = walker.Speed
	local aiming = walker.AimAt ~= nil and now < walker.AimUntil
	if walker.Speed > 0.8 and distance > 0.05 then
		local way = CFrame.Angles(0, walker.Steer, 0):VectorToWorldSpace(away.Unit)
		walker.Yaw = turnTo(walker.Yaw, math.atan2(-way.X, -way.Z), 1 - math.exp(-config.Turn * dt))
		if not walker.Blocked then
			-- It turns first, then goes.
			pace *= math.clamp(CFrame.Angles(0, walker.Yaw, 0).LookVector:Dot(way), 0.1, 1)
			walker.Position += way * math.min(pace * dt, distance)
		end
		walker.RestSince = now
	elseif aiming then
		local to = (walker.AimAt :: Vector3) - walker.Position
		walker.Yaw = turnTo(walker.Yaw, math.atan2(-to.X, -to.Z), 1 - math.exp(-config.Turn * 0.6 * dt))
		walker.RestSince = now
	end
	local position = walker.Position
	local height = position.Y + (walker.Height - position.Y) * (1 - math.exp(-14 * dt))
	walker.Position = Vector3.new(position.X, height, position.Z)
	walker.Up = walker.Up:Lerp(walker.Normal, 1 - math.exp(-8 * dt))

	-- Far away it is posed less often.
	walker.Late += dt
	local far = cameraAt ~= nil and (cameraAt - walker.Position).Magnitude > PetLookConfig.NearDistance
	if (far and (frame + view.Slot) % 3 ~= 0) or (lowPerformance() and (frame + view.Slot) % 2 ~= 0) then
		return
	end
	local late = walker.Late
	walker.Late = 0
	local up = Vector3.yAxis:Lerp(walker.Up, 0.75).Unit
	local ahead = CFrame.Angles(0, walker.Yaw, 0).LookVector
	local side = ahead:Cross(up).Unit
	local ground = CFrame.fromMatrix(walker.Position, side, up)
	local turning = ((walker.Yaw - yawBefore + math.pi) % (math.pi * 2) - math.pi) / math.max(dt, 1 / 240)
	local rig = walker.Rig
	if rig then
		PetRigs.Pose(rig, ground, view.Species, {
			Speed = pace,
			Resting = now - walker.RestSince,
			Turning = math.clamp(turning, -6, 6),
			Aim = if aiming then walker.AimAt else nil,
			Watch = if not work and now > walker.WatchFrom and now < walker.WatchFrom + 3 then root.Position + Vector3.new(0, 1.5, 0) else nil,
		}, math.min(late, 0.1))
	else
		-- A ball: hops along, and throws itself at the ice.
		local half = view.Body.Size.Y / 2
		local go = math.clamp(walker.Speed / 5, 0, 1)
		view.Bob = (view.Bob + math.min(late, 0.1) * (2 + 7 * go)) % (math.pi * 2)
		local hop = math.abs(math.sin(view.Bob)) * 0.7 * go + (1 + math.sin(view.Bob)) * 0.04 * (1 - go)
		local lunge = view.LungeUntil - now
		local throw = if lunge > 0 then math.sin(lunge / LUNGE_SECONDS * math.pi) * 1.2 else 0
		view.Body.CFrame = ground * CFrame.new(0, half + hop + throw * 0.4, -throw)
	end
	if not walker.Drawn then
		walker.Drawn = true
		view.Model.Parent = container
	end
end

function PetsWorldController.Start()
	container = Instance.new("Folder")
	container.Name = "PetModels"
	container.Parent = workspace
	solidGround.FilterType = Enum.RaycastFilterType.Exclude
	solidGround.RespectCanCollide = true
	solidGround.IgnoreWater = true
	landOrWater.FilterType = Enum.RaycastFilterType.Exclude
	landOrWater.RespectCanCollide = true
	local function leaveOut()
		local out: { Instance } = { container }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(out, player.Character)
			end
		end
		solidGround.FilterDescendantsInstances = out
		landOrWater.FilterDescendantsInstances = out
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(leaveOut)
		player.CharacterRemoving:Connect(function()
			task.defer(leaveOut)
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	leaveOut()
	-- Pets lose or get back their mist, light and shadows.
	Players.LocalPlayer:GetAttributeChangedSignal("LowPerformance"):Connect(function()
		for key, view in views do
			if view.Walker.Rig then
				removeView(key)
			end
		end
		for _, player in Players:GetPlayers() do
			syncOwner(player)
		end
	end)
	-- The models may arrive after this script.
	task.spawn(function()
		if ReplicatedStorage:WaitForChild("PetModels", 30) then
			for key, view in views do
				if not view.Walker.Rig and PetRigs.Has(view.Species) then
					removeView(key)
				end
			end
			for _, player in Players:GetPlayers() do
				syncOwner(player)
			end
		end
	end)

	for _, owner in Players:GetPlayers() do
		watchOwner(owner)
	end
	Players.PlayerAdded:Connect(watchOwner)
	Players.PlayerRemoving:Connect(function(owner)
		for key, view in views do
			if view.Owner == owner then
				removeView(key)
			end
		end
	end)

	local hit = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PetHit") :: RemoteEvent
	hit.OnClientEvent:Connect(function(events: unknown)
		if type(events) ~= "table" then
			return
		end
		local now = os.clock()
		for _, event in events :: { any } do
			if type(event) == "table" and type(event[1]) == "number" and type(event[2]) == "number" then
				local owner = Players:GetPlayerByUserId(event[1])
				local view = if owner then views[keyOf(owner, event[2])] else nil
				if view and type(event[3]) == "number" and type(event[4]) == "number" and type(event[5]) == "number" then
					local target = Vector3.new(event[3], event[4], event[5])
					local walker = view.Walker
					local rig = walker.Rig
					walker.AimAt = target
					walker.AimUntil = now + 2
					local flat = (target - walker.Position) * Vector3.new(1, 0, 1)
					if walker.Drawn and walker.Speed < 3 and flat.Magnitude < 13 then
						if rig then
							task.delay(PetRigs.Strike(rig, view.Species), strokes, walker.Position + Vector3.new(0, 1.2, 0), target, rig.Rarity)
						else
							view.LungeUntil = now + LUNGE_SECONDS
							flash(view.Body.Position, target)
						end
					end
				end
			end
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local now = os.clock()
		frame += 1
		for _, view in views do
			local character = view.Owner.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local walker = view.Walker
				local eye = if camera then camera.CFrame.Position else root.Position
				if (root.Position - eye).Magnitude <= SHOW_DISTANCE or (walker.Position - eye).Magnitude <= SHOW_DISTANCE then
					walk(view, walker, root, eye, now, dt)
				else
					walker.Drawn = false
					view.Model.Parent = nil
				end
			end
		end
	end)
end

return PetsWorldController
