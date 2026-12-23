--!strict
-- LobEffects: a glowing ball that flies in an arc and a blast where it lands (Thermite, Lava Cannon). Only looks: the
-- server melts when the shot lands. A helper module; it is not started by Main.client.
-- Low Performance: the ball only, no blast.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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

-- A bright bolt from `from` to `to` that thins out quickly.
function LobEffects.Bolt(from: Vector3, to: Vector3, width: number, color: Color3)
	local way = to - from
	if way.Magnitude < 1 then
		return
	end
	local place = CFrame.lookAt(from + way / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	for _, layer in { { Width = width * 0.45, Color = Color3.new(1, 1, 1), Clear = 0 }, { Width = width, Color = color, Clear = 0.55 } } do
		local bolt = glowingBall(1, layer.Color, from)
		bolt.Shape = Enum.PartType.Cylinder
		bolt.Size = Vector3.new(way.Magnitude, layer.Width, layer.Width)
		bolt.CFrame = place
		bolt.Transparency = layer.Clear
		local tween = TweenService:Create(bolt, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(way.Magnitude, 0.05, 0.05), Transparency = 1 })
		tween.Completed:Once(function()
			bolt:Destroy()
		end)
		tween:Play()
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
