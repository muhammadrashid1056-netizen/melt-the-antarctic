--!strict
-- PetsWorldController: draws every player's equipped pets in the world (placeholder models; the art pass is
-- milestone 8) and plays the hit effect. Purely visual: the server decides what pets melt (PetService).
-- A pet is a small ball with two eyes in its species colour; Golden pets get a gold ring. Pets trot behind
-- their owner on a loose arc and bob (your own fly ahead of you in first person, or you would never see them); when the server says a pet hit a block (the PetHit event) the pet
-- lunges toward it and a thin flame line flashes to the block.
-- Reads each Player's "Pets" folder (Species, Rarity, Golden, Slot attributes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)

local CameraController = require(script.Parent.CameraController)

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
}

local views: { [string]: PetView } = {} -- "<userId>:<petId>"
local container: Folder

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
				local view = views[key]
				if view then
					view.Slot = slot
				else
					local model, body = buildModel(species, rarity, entry:GetAttribute("Golden") == true)
					model.Parent = container
					views[key] = { Model = model, Body = body, Owner = owner, Slot = slot, Bob = math.random() * 6.28, LungeUntil = 0, LungeTo = nil, NextLook = 0, Floor = -math.huge }
				end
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

function PetsWorldController.Start()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	container = Instance.new("Folder")
	container.Name = "PetModels"
	container.Parent = workspace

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
					view.LungeTo = target
					view.LungeUntil = now + LUNGE_SECONDS
					flash(view.Body.Position, target)
				end
			end
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local now = os.clock()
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
				local visible = camera == nil or (root.Position - camera.CFrame.Position).Magnitude <= SHOW_DISTANCE
				if visible then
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
					local position = current:Lerp(goal, alpha)
					if (current - goal).Magnitude > 60 then
						position = goal -- teleported: don't glide across the map
					end
					local lookAt = view.LungeTo
					local forward = if lookAt and now < view.LungeUntil then lookAt else position + root.CFrame.LookVector * 10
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
