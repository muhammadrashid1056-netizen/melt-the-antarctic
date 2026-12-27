--!strict
-- PetsWorldController: draws every player's equipped pets in the world and plays the hit effect. Purely visual: the server
-- decides what pets melt (PetService). A species with a model (PetLookConfig, PetRigs) walks on the ground beside its owner
-- like an animal. While the server has ice for it (attribute Work, see PetWork) it runs there, round what is in its way, and
-- strikes at it; otherwise it stays with its owner: gets up when they go, runs to keep up, stops at walls, sits when they rest.
-- The others are still placeholders: a small ball with two eyes in its species colour; Golden pets get a gold ring. Pets trot behind
-- their owner on a loose arc and bob (your own fly ahead of you in first person, or you would never see them); when the server says a pet hit a block (the PetHit event) the pet
-- lunges toward it and a thin flame line flashes to the block.
-- Reads each Player's "Pets" folder (Species, Rarity, Golden, Slot attributes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)

local PetLookConfig = require(ReplicatedStorage.Shared.Config.PetLookConfig)

local CameraController = require(script.Parent.CameraController)
local PetRigs = require(script.Parent.Parent.PetRigs)

local PetsWorldController = {}

local terrainOnly = RaycastParams.new()

local SHOW_DISTANCE = 220 -- studs from the camera; farther owners' pets are hidden
local FOLLOW_SPEED = 9 -- higher is snappier
local LUNGE_SECONDS = 0.25

type PetView = {
	Model: Model,
	Body: BasePart,
	Owner: Player,
	Slot: number,
	Bob: number, -- phase so pets don't bob together
	LungeUntil: number,
	LungeTo: Vector3?,
	NextLook: number, -- os.clock of the next ground check
	Floor: number, -- lowest height over the ground here
	Walker: Walker?, -- only a species with a model
	Species: string,
	Work: Vector3?, -- the ice it is melting (server: PetWork); without, it stays with its owner
}

type Walker = {
	Rig: PetRigs.Rig,
	Position: Vector3, -- of the paws
	Speed: number,
	Yaw: number,
	Up: Vector3, -- of the ground, smoothed
	Normal: Vector3,
	Height: number, -- of the ground under it
	Place: number, -- which of the places in PetLookConfig.Walk
	PlaceUntil: number,
	Wall: number, -- how far along the way to its place it may go (0 to 1)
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
	local size = 1.2 + 0.12 * (rarity - 1)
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

local function newWalker(rig: PetRigs.Rig): Walker
	return {
		Rig = rig,
		Position = Vector3.new(0, -10000, 0), -- far off: it appears at its place
		Speed = 0,
		Yaw = 0,
		Up = Vector3.yAxis,
		Normal = Vector3.yAxis,
		Height = 0,
		Place = 1,
		PlaceUntil = 0,
		Wall = 1,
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
		model.Parent = container
	end
	views[key] = {
		Model = model,
		Body = body,
		Owner = owner,
		Slot = slot,
		Bob = math.random() * 6.28,
		LungeUntil = 0,
		LungeTo = nil,
		NextLook = 0,
		Floor = -math.huge,
		Walker = if rig then newWalker(rig) else nil,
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
				if view.Walker and work ~= view.Work then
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

-- Three thin strokes across the ice, seen from the pet.
local function strokes(from: Vector3, to: Vector3)
	local camera = workspace.CurrentCamera
	local look = PetLookConfig.Strike
	if (to - from).Magnitude < 0.5 or (camera and (to - camera.CFrame.Position).Magnitude > look.Range) then
		return
	end
	local face = CFrame.lookAt(to, from) * CFrame.Angles(0, 0, (if math.random() < 0.5 then 1 else -1) * (0.5 + math.random() * 0.3))
	for i = -1, 1 do
		local long = look.Length * (if i == 0 then 1 else 0.72)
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

-- Moves a walking pet one frame and poses it.
local function walk(view: PetView, walker: Walker, root: BasePart, total: number, cameraAt: Vector3?, now: number, dt: number)
	local config = PetLookConfig.Walk
	local velocity = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local facing = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	facing = if facing.Magnitude > 0.1 then facing.Unit else Vector3.new(0, 0, -1)
	local right = facing:Cross(Vector3.yAxis)

	-- Its place: behind you on an arc, or left and right in front of you when you look through your own eyes. Where ice or a
	-- wall is in the way it takes the next free one: closer, beside you, behind you.
	local mine = view.Owner == Players.LocalPlayer and CameraController.IsFirstPerson()
	local places = if mine then config.OwnPlaces else config.Places
	local side = if view.Slot % 2 == 1 then -1 else 1
	local row = (view.Slot - 1) // 2
	local across = (view.Slot - (total + 1) / 2) * config.Spread
	local function placeAt(i: number): Vector3
		local at = places[i]
		if at.X == 0 then
			return right * across + facing * (at.Y + math.abs(across) * 0.2) + velocity * config.Lead
		end
		return right * side * (at.X + row * at.Z) + facing * (at.Y - row * 2.4) + velocity * config.Lead
	end

	local work = view.Work
	if work and walker.Position.Y < -5000 then
		work = nil -- just made: first it appears beside its owner
	end

	-- The ground under it, and the walls between you and its place.
	local look = now >= view.NextLook
	if look then
		view.NextLook = now + config.RayEvery * (0.8 + math.random() * 0.4)
		-- Low, so that they don't end up on top of a low wall; a slope is no wall.
		local feet = if work then walker.Position.Y else root.Position.Y - 3
		local function free(offset: Vector3): number
			local wall = workspace:Raycast(root.Position - Vector3.new(0, 1.4, 0), offset, solidGround)
			if wall and wall.Normal.Y > 0.5 then
				wall = workspace:Raycast(root.Position + Vector3.new(0, 1.5, 0), offset, solidGround)
			end
			return if wall then math.clamp((wall.Distance - 1.8) / math.max(offset.Magnitude, 0.1), 0, 1) else 1
		end
		-- It keeps its place for a while, so that it doesn't run to and fro.
		local kept = if work then 1 elseif walker.Place <= #places then free(placeAt(walker.Place)) else 0
		if not work and (kept < 0.8 or now > walker.PlaceUntil) then
			local best, bestFree = 1, -1
			for i in places do
				local share = free(placeAt(i))
				if share > bestFree then
					best, bestFree = i, share
				end
				if share >= 0.95 then
					break
				end
			end
			if best ~= walker.Place then
				walker.PlaceUntil = now + config.KeepPlace
			end
			walker.Place, kept = best, bestFree
		end
		walker.Wall = kept
		local at = walker.Position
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
	local goal = work or root.Position + placeAt(math.min(walker.Place, #places)) * walker.Wall
	local away = (goal - walker.Position) * Vector3.new(1, 0, 1)
	local distance = away.Magnitude

	if distance > config.TooFar or (not work and distance < 30 and math.abs(root.Position.Y - walker.Position.Y) > 45) then
		-- Just arrived, or you were carried off: it is there at once.
		local at = if work then root.Position else goal
		walker.Position = Vector3.new(at.X, root.Position.Y - 3, at.Z)
		walker.Height = root.Position.Y - 3
		walker.Speed = 0
		walker.Yaw = math.atan2(-facing.X, -facing.Z)
		view.NextLook = 0
		away, distance = Vector3.zero, 0
	end

	if look and distance > 0.1 then
		steer(walker, away, distance, now, work ~= nil)
		-- No nearer for a while: there is no way round.
		if distance < walker.Nearest - 0.5 or not walker.Going or walker.Blocked then
			walker.Nearest = distance
			walker.Stuck = 0
		else
			walker.Stuck += config.RayEvery
			walker.Through = walker.Through or walker.Stuck > config.GiveUpAfter
		end
		if not walker.Going then
			walker.Through = false
		end
	end

	-- It only gets up when you have really gone, so it doesn't jump round you whenever you turn.
	if work then
		walker.Going = distance > config.Reach and not walker.Blocked
	elseif walker.Going then
		walker.Going = distance > config.StopDistance
	else
		walker.Going = distance > config.StartDistance or (velocity.Magnitude > 4 and distance > config.StopDistance * 2)
	end
	local top = if work then PetConfig.Work.RunSpeed else math.max(config.MinTop, velocity.Magnitude * config.TopFactor + 4, distance * 0.7)
	local wanted = if walker.Going then math.clamp(distance * config.Chase, 2, top) else 0
	walker.Speed += (wanted - walker.Speed) * (1 - math.exp(-config.Accelerate * dt))
	if walker.Speed < 0.15 and wanted == 0 then
		walker.Speed = 0
	end
	local yawBefore = walker.Yaw
	local aiming = walker.AimAt ~= nil and now < walker.AimUntil
	if walker.Speed > 0.8 and distance > 0.05 then
		local way = CFrame.Angles(0, walker.Steer, 0):VectorToWorldSpace(away.Unit)
		walker.Yaw = turnTo(walker.Yaw, math.atan2(-way.X, -way.Z), 1 - math.exp(-config.Turn * dt))
		if not walker.Blocked then
			walker.Position += way * math.min(walker.Speed * dt, distance)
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
	PetRigs.Pose(walker.Rig, ground, view.Species, {
		Speed = walker.Speed,
		Resting = now - walker.RestSince,
		Turning = math.clamp(turning, -6, 6),
		Aim = if aiming then walker.AimAt else nil,
	}, math.min(late, 0.1))
	if not walker.Drawn then
		walker.Drawn = true
		view.Model.Parent = container
	end
end

function PetsWorldController.Start()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	container = Instance.new("Folder")
	container.Name = "PetModels"
	container.Parent = workspace
	solidGround.FilterType = Enum.RaycastFilterType.Exclude
	solidGround.RespectCanCollide = true
	solidGround.IgnoreWater = true
	local function leaveOut()
		local out: { Instance } = { container }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(out, player.Character)
			end
		end
		solidGround.FilterDescendantsInstances = out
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
			if view.Walker then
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
				if not view.Walker and PetRigs.Has(view.Species) then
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
					if walker then
						walker.AimAt = target
						walker.AimUntil = now + 2
						local flat = (target - walker.Position) * Vector3.new(1, 0, 1)
						if walker.Drawn and walker.Speed < 3 and flat.Magnitude < 12 then
							local from = walker.Position + Vector3.new(0, 1.2, 0)
							local lands = PetRigs.Strike(walker.Rig, view.Species)
							if lands > 0 then
								task.delay(lands, strokes, from, target)
							else
								strokes(from, target)
							end
						end
					else
						view.LungeTo = target
						view.LungeUntil = now + LUNGE_SECONDS
						flash(view.Body.Position, target)
					end
				end
			end
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local now = os.clock()
		frame += 1
		local alpha = 1 - math.exp(-FOLLOW_SPEED * dt)
		-- How many pets each owner has out, to spread them evenly.
		local counts: { [Player]: number } = {}
		for _, view in views do
			counts[view.Owner] = math.max(counts[view.Owner] or 0, view.Slot)
		end
		for _, view in views do
			local character = view.Owner.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local walker = view.Walker
				local eye = if camera then camera.CFrame.Position else root.Position
				local visible = (root.Position - eye).Magnitude <= SHOW_DISTANCE or (view.Body.Position - eye).Magnitude <= SHOW_DISTANCE
				if visible and walker then
					walk(view, walker, root, counts[view.Owner] or 1, if camera then camera.CFrame.Position else nil, now, dt)
				elseif walker then
					walker.Drawn = false
					view.Model.Parent = nil
				elseif visible then
					local total = counts[view.Owner] or 1
					local spread = (view.Slot - (total + 1) / 2) * 3.2
					local bob = math.sin(now * 3 + view.Bob) * 0.35
					local offset = CFrame.new(spread, 0.4 + bob, 3.8)
					if view.Owner == Players.LocalPlayer and CameraController.IsFirstPerson() then
						-- Behind you they would never be seen: they fly ahead, left and right of the crosshair.
						local side = if view.Slot % 2 == 1 then -1 else 1
						local row = (view.Slot - 1) // 2
						offset = CFrame.new(side * (4.5 + row * 2), 0.4 + bob + row * 0.8, -9 - row * 2)
					end
					local goal = (root.CFrame * offset).Position
					local work = view.Work
					if work then
						local flat = (view.Body.Position - work) * Vector3.new(1, 0, 1)
						goal = work + (if flat.Magnitude > 0.1 then flat.Unit * 3.6 else Vector3.zero) + Vector3.new(0, 1 + bob, 0)
					end
					-- Never inside the snow.
					if now >= view.NextLook then
						view.NextLook = now + 0.15
						local ground = workspace:Raycast(goal + Vector3.new(0, 12, 0), Vector3.new(0, -24, 0), terrainOnly)
						view.Floor = if ground then ground.Position.Y + 1.6 else -math.huge
					end
					goal = Vector3.new(goal.X, math.max(goal.Y, view.Floor + bob), goal.Z)
					if view.LungeTo and now < view.LungeUntil then
						goal = goal:Lerp(view.LungeTo, 0.35)
					end
					local current = view.Body.Position
					local step = (goal - current) * alpha
					local most = (if work then PetConfig.Work.RunSpeed else math.max(30, root.AssemblyLinearVelocity.Magnitude * 1.5)) * dt
					local position = current + (if step.Magnitude > most then step.Unit * most else step)
					if (current - goal).Magnitude > PetLookConfig.Walk.TooFar then
						position = goal -- teleported: don't glide across the map
					end
					local lookAt = view.LungeTo
					local forward = if work then work + (work - position) elseif lookAt and now < view.LungeUntil then lookAt else position + root.CFrame.LookVector * 10
					view.Body.CFrame = CFrame.lookAt(position, Vector3.new(forward.X, position.Y, forward.Z))
					view.Model.Parent = container
				else
					view.Model.Parent = nil
				end
			end
		end
	end)
end

return PetsWorldController
