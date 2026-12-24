--!strict
-- ShardController: draws shard drops on this client. The server owns the drops and decides who
-- collects them; this only plays the effects: pop out of the block, bob on the ground, and fly to
-- the player who collected them. Everything runs in one Heartbeat loop.
-- Chunks from ice structures (look "Ice") are bigger the more they hold, and rest on the snow around them,
-- sinking as it melts. They tumble out, bounce twice and lie still; Low Performance skips the tumbling.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)
local IceShardModel = require(script.Parent.IceShardModel)

local ShardController = {}

local player = Players.LocalPlayer

local POP_TIME = 0.35 -- seconds to arc from the block to the ground
local POP_HEIGHT = 3
local TUMBLE_TIME = 0.95 -- seconds for a chunk to fly out and bounce to rest
local FLY_TIME = 0.3 -- seconds to fly into a player
local BOB_HEIGHT = 0.3
local SPIN_SPEED = 2 -- radians per second
local SHARD_SIZE = 0.9
local CHUNK_SIZE = 1.1 -- studs, for a chunk of 1 shard; grows with the cube root of the amount
local CHUNK_MAX_SIZE = 3
local CHUNK_HEIGHT = 1.35 -- a chunk is this much taller than its size
local CHUNK_RISE = 0.5 -- its middle above the ground, times its size: the foot sits in the snow
local GROUND_CHECK = 0.4 -- seconds between checks of the snow under a chunk

type Visual = {
	Part: BasePart,
	Shape: Vector3, -- its size in studs at Size 1
	From: Vector3,
	Landing: Vector3,
	State: "Pop" | "Idle" | "Fly",
	StartedAt: number,
	FlyFrom: Vector3?,
	Target: Player?,
	Phase: number,
	Size: number,
	Look: string?,
	GroundY: number,
	NextCheck: number,
	Turn: CFrame, -- how a chunk lies
	Axis: Vector3, -- what it tumbles around
}

local visuals: { [number]: Visual } = {}
local folder: Folder

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

-- The top of the snow at a chunk's spot, or its own ground position when bare.
-- `rise`: how far its middle lies above the ground.
local function restingPlace(position: Vector3, groundY: number, rise: number): Vector3
	local hit = workspace:Raycast(Vector3.new(position.X, groundY + 5, position.Z), Vector3.new(0, -52, 0), terrainOnly)
	return Vector3.new(position.X, if hit then hit.Position.Y + rise else groundY, position.Z)
end

local function sizeOf(look: string?, amount: number): number
	return if look then math.min(CHUNK_SIZE * math.max(amount, 1) ^ (1 / 3), CHUNK_MAX_SIZE) else SHARD_SIZE
end

local function makePart(shardId: string, look: string?, size: number): (BasePart, Vector3, CFrame)
	local shard = ShardConfig.Shards[shardId]
	local part: BasePart, shape: Vector3, turn: CFrame
	if look == "Ice" then
		part, shape, turn = IceShardModel.newCluster(math.random(1, IceShardModel.ClusterKinds))
		shape *= CHUNK_HEIGHT
		turn = CFrame.Angles(0, math.random() * 6, 0) * CFrame.Angles((math.random() - 0.5) * 0.5, 0, (math.random() - 0.5) * 0.5) * turn
		if not lowPerformance() then
			local sparkle = Instance.new("ParticleEmitter")
			sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sparkle.Color = ColorSequence.new(Color3.fromRGB(225, 246, 255))
			sparkle.LightEmission = 1
			sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 0) })
			sparkle.Lifetime = NumberRange.new(0.6, 1)
			sparkle.Rate = 1.5
			sparkle.Speed = NumberRange.new(0.2, 0.6)
			sparkle.Parent = part
			-- A small light just above it, so it stands out inside a dark tunnel.
			local above = Instance.new("Attachment")
			above.Position = turn:VectorToObjectSpace(Vector3.new(0, 3, 0))
			above.Parent = part
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(130, 215, 255)
			light.Range = 10
			light.Brightness = 2
			light.Shadows = false
			light.Parent = above
		end
	else
		part, shape, turn = Instance.new("Part"), Vector3.one, CFrame.identity
		part.Color = if shard then shard.Color else Color3.new(1, 1, 1)
		part.Material = Enum.Material.Glass
		part.Transparency = 0.15
	end
	part.Name = "Shard"
	part.Size = shape * size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part, shape, turn
end

local function onDropped(encoded: { { any } })
	local now = os.clock()
	for _, entry in encoded do
		local id, shardId = entry[1] :: number, entry[2] :: string
		local look = entry[10] :: string?
		local size = sizeOf(look, entry[3] :: number)
		local existing = visuals[id]
		if existing then
			-- The same chunk grew.
			if existing.State ~= "Fly" then
				existing.Size = size
				existing.Part.Size = existing.Shape * size
			end
		else
			local landing = Vector3.new(entry[4] :: number, entry[5] :: number, entry[6] :: number)
			local from = Vector3.new(entry[7] :: number, entry[8] :: number, entry[9] :: number)
			local part, shape, turn = makePart(shardId, look, size)
			visuals[id] = {
				Part = part,
				Shape = shape,
				From = from,
				Landing = if look then restingPlace(landing, landing.Y, size * CHUNK_RISE) else landing,
				State = "Pop",
				StartedAt = now,
				FlyFrom = nil,
				Target = nil,
				Phase = math.random() * math.pi * 2,
				Size = size,
				Look = look,
				GroundY = landing.Y,
				NextCheck = now + GROUND_CHECK,
				Turn = turn,
				Axis = Vector3.new(math.random() - 0.5, 0.3, math.random() - 0.5).Unit,
			}
		end
	end
end

local function onCollected(ids: { number }, collector: Player)
	local now = os.clock()
	for _, id in ids do
		local visual = visuals[id]
		if visual then
			visual.State = "Fly"
			visual.StartedAt = now
			visual.FlyFrom = visual.Part.Position
			visual.Target = collector
		end
	end
end

local function onRemoved(ids: { number })
	for _, id in ids do
		local visual = visuals[id]
		if visual then
			visual.Part:Destroy()
			visuals[id] = nil
		end
	end
end

local function targetPosition(target: Player?): Vector3?
	local character = target and target.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function update()
	local now = os.clock()
	local simple = lowPerformance()
	for id, visual in visuals do
		local elapsed = now - visual.StartedAt
		if visual.State == "Pop" then
			local t = math.min(elapsed / POP_TIME, 1)
			local position = visual.From:Lerp(visual.Landing, t) + Vector3.new(0, math.sin(t * math.pi) * POP_HEIGHT, 0)
			if visual.Look and not simple then
				-- Three hops, each lower and shorter: 55%, 28% and 17% of the time.
				t = math.min(elapsed / TUMBLE_TIME, 1)
				local hop, from, length = 1, 0, 0.55
				if t > 0.83 then
					hop, from, length = 0.1, 0.83, 0.17
				elseif t > 0.55 then
					hop, from, length = 0.32, 0.55, 0.28
				end
				local rise = math.sin((t - from) / length * math.pi) * POP_HEIGHT * hop
				local slide = 1 - (1 - t) ^ 2
				visual.Part.CFrame = CFrame.new(visual.From:Lerp(visual.Landing, slide) + Vector3.new(0, rise, 0)) * CFrame.fromAxisAngle(visual.Axis, (1 - slide) * 11) * visual.Turn
			else
				visual.Part.CFrame = CFrame.new(position) * CFrame.Angles(math.rad(45), t * 4, math.rad(45))
			end
			if t >= 1 then
				visual.State = "Idle"
			end
		elseif visual.State == "Idle" then
			if visual.Look and now >= visual.NextCheck then
				visual.NextCheck = now + GROUND_CHECK
				visual.Landing = restingPlace(visual.Landing, visual.GroundY, visual.Size * CHUNK_RISE)
				visual.Part.CFrame = CFrame.new(visual.Landing) * visual.Turn
			end
			if not simple and not visual.Look then
				local bob = math.sin(now * 3 + visual.Phase) * BOB_HEIGHT
				visual.Part.CFrame = CFrame.new(visual.Landing + Vector3.new(0, bob + 0.3, 0))
					* CFrame.Angles(math.rad(45), now * SPIN_SPEED + visual.Phase, math.rad(45))
			end
		else
			local destination = targetPosition(visual.Target)
			local t = math.min(elapsed / FLY_TIME, 1)
			if not destination or t >= 1 then
				visual.Part:Destroy()
				visuals[id] = nil
			else
				-- Ease in, so shards speed up as they reach the player.
				local eased = t * t
				visual.Part.CFrame = CFrame.new((visual.FlyFrom :: Vector3):Lerp(destination, eased))
				visual.Part.Size = visual.Shape * visual.Size * (1 - eased * 0.6)
			end
		end
	end
end

function ShardController.Start()
	folder = Instance.new("Folder")
	folder.Name = "ShardDrops"
	folder.Parent = workspace

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild("ShardsDropped") :: RemoteEvent).OnClientEvent:Connect(onDropped)
	;(remotes:WaitForChild("ShardsCollected") :: RemoteEvent).OnClientEvent:Connect(onCollected)
	;(remotes:WaitForChild("ShardsRemoved") :: RemoteEvent).OnClientEvent:Connect(onRemoved)

	RunService.Heartbeat:Connect(update)
end

-- For tests.
function ShardController.GetVisualCount(): number
	local count = 0
	for _ in visuals do
		count += 1
	end
	return count
end

return ShardController
