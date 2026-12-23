--!strict
-- Terrain test, server: builds the ground, checks and applies hits, runs the fake players, reports its own cost.
-- Remotes (client to server): Melt(point, toolId), Probe(), SetLoad(bots, refill), Unstuck()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local TestConfig = require(ReplicatedStorage.TerrainTest.TestConfig)
local MeltField = require(script.Parent.MeltField)

local terrain = workspace.Terrain

local function makeRemote(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = ReplicatedStorage.TerrainTest
	return remote
end

-- Ground: sand, with a sea behind the spawn.
terrain:FillBlock(CFrame.new(0, -6, 100), Vector3.new(240, 12, 280), Enum.Material.Sand)
terrain:FillBlock(CFrame.new(0, -6, -80), Vector3.new(240, 8, 80), Enum.Material.Water)
MeltField.Refill()
while MeltField.Flush() > 0 do
	task.wait()
end

-- A limit per player for each remote: true if this call is allowed.
local lastCalls: { [Player]: { [string]: number } } = {}
local function allow(player: Player, name: string, seconds: number): boolean
	local calls = lastCalls[player]
	if not calls then
		calls = {}
		lastCalls[player] = calls
	end
	local now = os.clock()
	if now - (calls[name] or 0) < seconds then
		return false
	end
	calls[name] = now
	return true
end
Players.PlayerRemoving:Connect(function(player)
	lastCalls[player] = nil
end)

makeRemote("Melt").OnServerEvent:Connect(function(player, point: unknown, toolId: unknown)
	if typeof(point) ~= "Vector3" or point ~= point or type(toolId) ~= "string" then
		return
	end
	local tool = TestConfig.Tools[toolId]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not tool or not root or not root:IsA("BasePart") then
		return
	end
	if (root.Position - point).Magnitude > TestConfig.Range + TestConfig.RangeLeeway then
		return
	end
	-- A little under the real interval, so network jitter doesn't drop fair hits.
	if allow(player, "Melt", 0.7 / TestConfig.HitsPerSecond) then
		MeltField.Hit(point, tool)
	end
end)

makeRemote("Probe").OnServerEvent:Connect(function(player)
	if allow(player, "Probe", 0.5) then
		MeltField.ToggleProbe()
	end
end)

makeRemote("Unstuck").OnServerEvent:Connect(function(player)
	local character = player.Character
	if character and allow(player, "Unstuck", 1) then
		character:PivotTo(CFrame.new(0, 5, 0) * CFrame.Angles(0, math.pi, 0))
	end
end)

-- Fake players: glowing balls with steam that move over the snow and around the ice.
local botCount = 0
local bots: { Part } = {}
for index = 1, TestConfig.MaxBots do
	local ball = Instance.new("Part")
	ball.Name = `Bot{index}`
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 2
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromRGB(255, 150, 60)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Transparency = 1
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 12
	steam.Lifetime = NumberRange.new(0.8, 1.4)
	steam.Speed = NumberRange.new(4, 7)
	steam.SpreadAngle = Vector2.new(25, 25)
	steam.Size = NumberSequence.new(1.5, 5)
	steam.Transparency = NumberSequence.new(0.6, 1)
	steam.Enabled = false
	steam.Parent = ball
	ball.Position = TestConfig.Snow.Corner
	ball.Parent = workspace
	bots[index] = ball
end

local function setBots(count: number)
	botCount = count
	for index, ball in bots do
		ball.Transparency = if index <= count then 0 else 1;
		(ball :: any).Steam.Enabled = index <= count
	end
end

makeRemote("SetLoad").OnServerEvent:Connect(function(player, count: unknown, refill: unknown)
	if type(count) ~= "number" or count ~= count or not allow(player, "SetLoad", 0.5) then
		return
	end
	setBots(math.clamp(math.floor(count), 0, TestConfig.MaxBots))
	if refill == true then
		MeltField.Refill()
	end
end)

local function moveBot(index: number, now: number)
	local ball = bots[index]
	-- The last IceBots of the 8 carve, the rest sweep. A single bot sweeps.
	if index > TestConfig.MaxBots - TestConfig.IceBots then
		local angle = now * 0.35 + index * 2.1
		local height = 4 + (math.sin(now * 0.23 + index) + 1) * 12
		local point = MeltField.FindIceSurface(angle, height)
		if point then
			ball.Position = point
			MeltField.Hit(point, TestConfig.BotIce)
		end
		return
	end
	local snow = TestConfig.Snow
	local x = (math.sin(now * (0.21 + index * 0.017) + index * 1.7) + 1) / 2 * snow.CellsX * TestConfig.Cell
	local z = (math.sin(now * (0.29 + index * 0.023) + index * 2.9) + 1) / 2 * snow.CellsZ * TestConfig.Cell
	local ground = snow.Corner + Vector3.new(x, 0, z)
	ball.Position = ground + Vector3.new(0, MeltField.GetSnowDepth(ground) + 1, 0)
	MeltField.Hit(ground, TestConfig.BotSnow)
end

local hitTimer, flushTimer, statTimer = 0, 0, 0
local workSeconds, worstFlush, cellsAtStat = 0, 0, MeltField.CellsWritten
RunService.Heartbeat:Connect(function(delta)
	local started = os.clock()
	hitTimer += delta
	if hitTimer >= 1 / TestConfig.HitsPerSecond then
		hitTimer %= 1 / TestConfig.HitsPerSecond
		for index = 1, botCount do
			-- With 8 bots, use all of them; with fewer, only sweepers come first.
			moveBot(index, started)
		end
		if botCount > 0 and MeltField.GetMelted() >= TestConfig.RefillAt then
			MeltField.Refill()
		end
	end
	flushTimer += delta
	if flushTimer >= 1 / TestConfig.FlushPerSecond then
		flushTimer %= 1 / TestConfig.FlushPerSecond
		local flushStarted = os.clock()
		MeltField.Flush()
		worstFlush = math.max(worstFlush, os.clock() - flushStarted)
	end
	workSeconds += os.clock() - started

	statTimer += delta
	if statTimer >= 1 then
		workspace:SetAttribute("Melted", MeltField.GetMelted())
		workspace:SetAttribute("CellsPerSecond", (MeltField.CellsWritten - cellsAtStat) / statTimer)
		workspace:SetAttribute("ServerWorkMs", workSeconds / statTimer * 1000) -- ms of work per second
		workspace:SetAttribute("WorstFlushMs", worstFlush * 1000)
		workspace:SetAttribute("ServerStepMs", Stats.HeartbeatTime * 1000)
		cellsAtStat = MeltField.CellsWritten
		statTimer, workSeconds, worstFlush = 0, 0, 0
	end
end)

workspace:SetAttribute("TerrainTestReady", true)
