--!strict
-- LobEffects: a glowing ball that flies in an arc and a blast where it lands (Thermite, Lava Cannon),
-- and the Plasma Drill's shot, which flies on through the ice. Only looks: the
-- server melts when the shot lands. A helper module; it is not started by Main.client.
-- Low Performance: the ball only, no blast.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)

local LobEffects = {}

local function glowingBall(size: number, color: Color3, position: Vector3): Part
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * size
	ball.Material = Enum.Material.Neon
	ball.Color = color
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Position = position
	ball.Parent = workspace.Terrain
	return ball
end

-- `height`: studs of arc above the straight line. `landed` runs when it arrives.
function LobEffects.Throw(from: Vector3, to: Vector3, seconds: number, height: number, size: number, color: Color3, landed: () -> ())
	local ball = glowingBall(size, color, from)
	local flown = 0
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		flown += dt
		local way = math.min(flown / seconds, 1)
		ball.Position = from:Lerp(to, way) + Vector3.new(0, math.sin(way * math.pi) * height, 0)
		if way >= 1 then
			connection:Disconnect()
			ball:Destroy()
			landed()
		end
	end)
end

-- A glowing shot that flies through the ice in an arc (ToolConfig.Shot) and leaves a bright tail. `crossed(place, from)` runs
-- where it goes into the ice and where it comes out, `ended(place)` on the ground or when the server says it is stuck.
type Flight = { Owner: Player, Stop: (Vector3?) -> () }
local flights: { Flight } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true
rayParams.FilterDescendantsInstances = { workspace.Terrain }

function LobEffects.Shoot(owner: Player, shot: ToolConfig.Shot, eye: Vector3, tip: Vector3, point: Vector3, color: Color3, crossed: (Vector3, Vector3) -> (), ended: (Vector3) -> ())
	local low = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local velocity = ToolConfig.GetShotVelocity(shot, eye, point)
	local ball = glowingBall(shot.Size, color:Lerp(Color3.new(1, 1, 1), 0.45), tip)
	for index, side in { 0.5, -0.5 } do
		local end_ = Instance.new("Attachment")
		end_.Name = `Tail{index}`
		end_.Position = Vector3.new(0, side * shot.Size, 0)
		end_.Parent = ball
	end
	local tail = Instance.new("Trail")
	tail.Attachment0 = ball:FindFirstChild("Tail1") :: Attachment
	tail.Attachment1 = ball:FindFirstChild("Tail2") :: Attachment
	tail.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	tail.Transparency = NumberSequence.new(0.1, 1)
	tail.WidthScale = NumberSequence.new(1, 0.15)
	tail.Lifetime = if low then 0.25 else 0.55
	tail.LightEmission = 1
	tail.LightInfluence = 0
	tail.FaceCamera = true
	tail.Parent = ball
	if not low then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 22
		light.Brightness = 1.6
		light.Shadows = false
		light.Parent = ball
	end
	local aside = tip - eye -- it leaves from the tool and joins the true way soon
	local flown = 0
	local place, before = tip, eye
	local connection: RBXScriptConnection
	local flight: Flight
	local function stop(where: Vector3?)
		local index = table.find(flights, flight)
		if not index then
			return
		end
		table.remove(flights, index)
		connection:Disconnect()
		ball.Transparency = 1
		task.delay(1, function()
			ball:Destroy() -- after its tail
		end)
		if where then
			ended(where)
		end
	end
	flight = { Owner = owner, Stop = stop }
	table.insert(flights, flight)
	connection = RunService.PreRender:Connect(function(dt)
		flown += dt
		place = ToolConfig.GetShotPlace(shot, eye, velocity, flown)
		ball.Position = place + aside * math.max(1 - flown / 0.25, 0)
		local way = place - before
		local into = workspace:Raycast(before, way, rayParams)
		if into and not MeltConfig.IsIce(into.Position, into.Material) then
			stop(into.Position)
			return
		end
		local out = workspace:Raycast(place, -way, rayParams)
		for _, hit in { into, out } do
			if hit and MeltConfig.IsIce(hit.Position, hit.Material) then
				crossed(hit.Position, hit.Position + hit.Normal * 4)
			end
		end
		before = place
		if flown >= shot.Seconds then
			stop(nil)
		end
	end)
end

-- The server: this player's oldest shot got stuck here.
function LobEffects.Stop(owner: Player, where: Vector3)
	for _, flight in flights do
		if flight.Owner == owner then
			flight.Stop(where)
			return
		end
	end
end

function LobEffects.Blast(position: Vector3, radius: number, color: Color3)
	if Players.LocalPlayer:GetAttribute("LowPerformance") == true then
		return
	end
	local blast = glowingBall(2, color, position)
	blast.Transparency = 0.35
	local tween = TweenService:Create(blast, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 2, Transparency = 1 })
	tween.Completed:Once(function()
		blast:Destroy()
	end)
	tween:Play()
end

return LobEffects
