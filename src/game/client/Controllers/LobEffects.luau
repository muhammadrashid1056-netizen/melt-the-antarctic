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
