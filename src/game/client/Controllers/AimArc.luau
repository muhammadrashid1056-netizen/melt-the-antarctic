--!strict
-- AimArc: a faint dotted line that shows how a charged Plasma Drill will fly, and a ring where it comes down. Drawn on the
-- screen, so that ice never hides it. ToolController calls Show every frame while it is charged. Tuning: ViewConfig.Arc.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ShotPath = require(ReplicatedStorage.Shared.Util.ShotPath)

local AimArc = {}

local ARC = ViewConfig.Arc
local gui: Frame? = nil
local dots: { Frame } = {}
local places: { Vector3 } = {} -- in the world: first the line, then the ring
local lineCount = 0
local lookAt = 0 -- os.clock: when the way is worked out again

local function build(): Frame
	local screen = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("View")
	local frame = Instance.new("Frame")
	frame.Name = "AimArc"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = screen
	for index = 1, ARC.Dots + ARC.RingDots do
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BorderSizePixel = 0
		dot.Parent = frame
		Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
		dots[index] = dot
	end
	gui = frame
	return frame
end

local function findWay(shot: ToolConfig.Shot, eye: Vector3, target: Vector3)
	table.clear(places)
	local velocity = ToolConfig.GetAimedVelocity(shot, eye, target)
	local before, landing = eye, nil :: Vector3?
	local seconds = 0
	while seconds < shot.Seconds do
		seconds += ARC.Step
		local place = ToolConfig.GetShotPlace(shot, eye, velocity, seconds)
		landing = ShotPath.FindGround(before, place)
		if landing then
			break
		end
		before = place
	end
	-- Even pieces of the way, the first ones left out: they lie on the crosshair.
	for index = 1, ARC.Dots do
		places[index] = ToolConfig.GetShotPlace(shot, eye, velocity, seconds * (index / ARC.Dots))
	end
	lineCount = ARC.Dots
	if landing then
		places[ARC.Dots] = landing
		for index = 1, ARC.RingDots do
			local turn = index / ARC.RingDots * math.pi * 2
			places[ARC.Dots + index] = landing + Vector3.new(math.cos(turn) * shot.Blast, 0.5, math.sin(turn) * shot.Blast)
		end
	end
end

-- `charge`: 0 to 1; the line gets clearer with it.
function AimArc.Show(shot: ToolConfig.Shot, eye: Vector3, target: Vector3, charge: number, color: Color3)
	local frame = gui or build()
	local now = os.clock()
	if now >= lookAt or not frame.Visible then
		lookAt = now + ARC.Refresh
		findWay(shot, eye, target)
	end
	frame.Visible = true
	local camera = workspace.CurrentCamera
	local middle = camera.ViewportSize / 2
	local tint = Color3.new(1, 1, 1):Lerp(color, 0.35)
	for index, dot in dots do
		local place = places[index]
		local at, seen = Vector3.zero, false
		if place then
			at, seen = camera:WorldToViewportPoint(place)
		end
		local ring = index > lineCount
		dot.Visible = seen and (Vector2.new(at.X, at.Y) - middle).Magnitude > (if ring then 0 else ARC.Clear)
		if dot.Visible then
			local size = if ring then 3 else 5 - 2 * index / ARC.Dots
			dot.Size = UDim2.fromOffset(size, size)
			dot.Position = UDim2.fromOffset(at.X, at.Y)
			dot.BackgroundColor3 = tint
			dot.BackgroundTransparency = 1 - ARC.Clearest * (0.35 + 0.65 * charge)
		end
	end
end

function AimArc.Hide()
	if gui then
		gui.Visible = false
	end
end

return AimArc
