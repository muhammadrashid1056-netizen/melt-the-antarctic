--!strict
-- ShardController: draws shard drops on this client. The server owns the drops and decides who
-- collects them; this only plays the effects: pop out of the block, bob on the ground, and fly to
-- the player who collected them. Everything runs in one Heartbeat loop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ShardConfig = require(ReplicatedStorage.Shared.Config.ShardConfig)

local ShardController = {}

local player = Players.LocalPlayer

local POP_TIME = 0.35 -- seconds to arc from the block to the ground
local POP_HEIGHT = 3
local FLY_TIME = 0.3 -- seconds to fly into a player
local BOB_HEIGHT = 0.3
local SPIN_SPEED = 2 -- radians per second
local SHARD_SIZE = 0.9

type Visual = {
	Part: BasePart,
	From: Vector3,
	Landing: Vector3,
	State: "Pop" | "Idle" | "Fly",
	StartedAt: number,
	FlyFrom: Vector3?,
	Target: Player?,
	Phase: number,
}

local visuals: { [number]: Visual } = {}
local folder: Folder

local function lowPerformance(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function makePart(shardId: string): BasePart
	local shard = ShardConfig.Shards[shardId]
	local part = Instance.new("Part")
	part.Name = "Shard"
	part.Size = Vector3.one * SHARD_SIZE
	part.Color = if shard then shard.Color else Color3.new(1, 1, 1)
	part.Material = Enum.Material.Glass
	part.Transparency = 0.15
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function onDropped(encoded: { { any } })
	local now = os.clock()
	for _, entry in encoded do
		local id, shardId = entry[1] :: number, entry[2] :: string
		if not visuals[id] then
			local landing = Vector3.new(entry[4] :: number, entry[5] :: number, entry[6] :: number)
			local from = Vector3.new(entry[7] :: number, entry[8] :: number, entry[9] :: number)
			visuals[id] = {
				Part = makePart(shardId),
				From = from,
				Landing = landing,
				State = "Pop",
				StartedAt = now,
				FlyFrom = nil,
				Target = nil,
				Phase = math.random() * math.pi * 2,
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
			visual.Part.CFrame = CFrame.new(position) * CFrame.Angles(math.rad(45), t * 4, math.rad(45))
			if t >= 1 then
				visual.State = "Idle"
			end
		elseif visual.State == "Idle" then
			if not simple then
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
				visual.Part.Size = Vector3.one * SHARD_SIZE * (1 - eased * 0.6)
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
