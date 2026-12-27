--!strict
-- CrackController: cracks that spread over the ice from where a tool hits, on this client. They follow the surface (each
-- bend is found with a raycast), grow while you keep melting the same spot, and go when their ice breaks. Only looks and sound.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local EffectsConfig = require(game:GetService("ReplicatedStorage").Shared.Config.EffectsConfig)
local SoundController = require(script.Parent.SoundController)

local CrackController = {}

local CONFIG = EffectsConfig.Cracks
local LIFT = 0.07 -- studs above the ice
local LIFT_TERRAIN = 0.2 -- terrain is drawn a little rougher than what a raycast finds
local ROUGH_THIN, ROUGH_WIDE = 2, 5 -- studs
local PROBE_UP, PROBE_DOWN = 2, 2.4 -- studs a bend looks up and down for the surface

type Node = { Offset: Vector3, Place: Vector3?, Point: Attachment }
type Line = { From: Node, To: Node, Tip: Attachment, Beam: Beam, Start: number, End: number } -- drawn between these shares of the growth
type Crack = { Center: Vector3, Normal: Vector3, Nodes: { Node }, Lines: { Line }, Growth: number, HitAt: number, FadeAt: number?, CheckAt: number }

local player = Players.LocalPlayer
local cracks: { Crack } = {}
local random = Random.new()
local rayParams = RaycastParams.new()

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function newPoint(): Attachment
	local point = Instance.new("Attachment")
	point.Name = "Crack"
	return point
end

-- Thin things like lamps have a rough outline to bump into, wider than what you see: a crack on it would hang in the air.
local function isRough(part: Instance): boolean
	if not part:IsA("TriangleMeshPart") or part.CollisionFidelity == Enum.CollisionFidelity.Default or part.CollisionFidelity == Enum.CollisionFidelity.PreciseConvexDecomposition then
		return false
	end
	local size = part.Size
	local thin = math.min(size.X, size.Y, size.Z)
	local long = math.max(size.X, size.Y, size.Z)
	return thin < ROUGH_THIN and size.X + size.Y + size.Z - thin - long < ROUGH_WIDE -- not a flat wall
end

local function findPlace(crack: Crack, offset: Vector3): Vector3?
	local result = workspace:Raycast(crack.Center + offset + crack.Normal * PROBE_UP, -crack.Normal * (PROBE_UP + PROBE_DOWN), rayParams)
	return if result and not isRough(result.Instance) then result.Position + result.Normal * (if result.Instance == workspace.Terrain then LIFT_TERRAIN else LIFT) else nil
end

local function addNode(crack: Crack, offset: Vector3): Node?
	local place = findPlace(crack, offset)
	if not place then
		return nil
	end
	local node: Node = { Offset = offset, Place = place, Point = newPoint() }
	node.Point.Parent = workspace.Terrain
	node.Point.WorldPosition = place
	table.insert(crack.Nodes, node)
	return node
end

local function addLine(crack: Crack, from: Node, to: Node, start: number, finish: number, widthFrom: number, widthTo: number)
	local tip = newPoint()
	tip.Parent = workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0 = from.Point
	beam.Attachment1 = tip
	beam.Width0 = widthFrom
	beam.Width1 = widthTo
	beam.Segments = 1
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(CONFIG.Color)
	beam.Transparency = NumberSequence.new(0.08)
	beam.LightInfluence = 0.45 -- no glow
	beam.ZOffset = 0.2
	beam.Enabled = false
	beam.Parent = tip
	table.insert(crack.Lines, { From = from, To = to, Tip = tip, Beam = beam, Start = start, End = finish })
end

local function destroy(crack: Crack)
	for _, line in crack.Lines do
		line.Tip:Destroy()
	end
	for _, node in crack.Nodes do
		node.Point:Destroy()
	end
end

-- Two bends at very different depths: a line between them would hang in the air.
local function isJump(crack: Crack, from: Node, to: Node): boolean
	local a, b = from.Place, to.Place
	return a == nil or b == nil or math.abs((a - b):Dot(crack.Normal)) > CONFIG.MaxJump
end

local function draw(crack: Crack)
	for _, line in crack.Lines do
		local from, to = line.From.Place, line.To.Place
		local grown = math.clamp((crack.Growth - line.Start) / (line.End - line.Start), 0, 1)
		if from and to and grown > 0 and not isJump(crack, line.From, line.To) then
			line.Tip.WorldPosition = from:Lerp(to, grown)
			line.Beam.Enabled = true
		else
			line.Beam.Enabled = false
		end
	end
end

local function newCrack(center: Vector3, normal: Vector3, now: number): Crack
	local crack: Crack = { Center = center, Normal = normal, Nodes = {}, Lines = {}, Growth = CONFIG.StartGrowth, HitAt = now, CheckAt = now + CONFIG.CheckSeconds }
	local side = normal:Cross(if math.abs(normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local up = normal:Cross(side)
	local low = isLow()
	local arms = if low then CONFIG.ArmsLow else CONFIG.Arms
	local steps = CONFIG.Steps
	local middle = addNode(crack, Vector3.zero)
	if not middle then
		return crack
	end
	local function toward(angle: number, length: number): Vector3
		return (side * math.cos(angle) + up * math.sin(angle)) * length
	end
	local turn = random:NextNumber(0, 6.28)
	for arm = 1, arms do
		local angle = turn + (arm + random:NextNumber(-0.3, 0.3)) / arms * 2 * math.pi
		local offset = Vector3.zero
		local from: Node = middle
		local long = random:NextNumber(0.6, 1.25)
		local main = angle
		for step = 1, steps do
			-- Zigzags around its own direction.
			angle = main + random:NextNumber(-0.65, 0.65)
			offset += toward(angle, CONFIG.StepLength * long * random:NextNumber(0.75, 1.25))
			local to = addNode(crack, offset)
			if not to or isJump(crack, from, to) then
				break
			end
			local start, finish = (step - 1) / steps, step / steps
			addLine(crack, from, to, start, finish, CONFIG.Width * (1 - start * 0.85), CONFIG.Width * (1 - finish * 0.85))
			if not low and step < steps and random:NextNumber() < 0.4 then
				local fork = angle + random:NextNumber(0.6, 1.1) * (if random:NextNumber() < 0.5 then 1 else -1)
				local branch = addNode(crack, offset + toward(fork, CONFIG.StepLength * random:NextNumber(0.6, 1.3)))
				if branch and not isJump(crack, to, branch) then
					addLine(crack, to, branch, finish, math.min(finish + 0.3, 1), CONFIG.Width * 0.5, CONFIG.Width * 0.15)
				end
			end
			from = to
		end
	end
	return crack
end

-- A hit at `point`, seen from the `eye`. `whole`: a heavy hit, which cracks it all at once.
function CrackController.Hit(point: Vector3, eye: Vector3, whole: boolean?)
	if (point - workspace.CurrentCamera.CFrame.Position).Magnitude > CONFIG.ShowRange then
		return
	end
	local way = point - eye
	if way.Magnitude < 0.1 then
		return
	end
	local now = os.clock()
	for _, crack in cracks do
		if not crack.FadeAt and (crack.Center - point).Magnitude <= CONFIG.JoinRadius then
			crack.Growth = math.min(crack.Growth + math.min(now - crack.HitAt, 0.5) / CONFIG.GrowSeconds, 1)
			if crack.Growth < 1 then
				SoundController.Play("Crack", point, 0.4 + 0.6 * crack.Growth)
			end
			crack.HitAt = now
			draw(crack)
			return
		end
	end
	local result = workspace:Raycast(point - way.Unit * 3, way.Unit * 5, rayParams)
	if not result or result.Instance:GetAttribute("Snow") or isRough(result.Instance) then
		return
	end
	if #cracks >= (if isLow() then CONFIG.MaxLow else CONFIG.Max) then
		destroy(table.remove(cracks, 1) :: Crack)
	end
	local crack = newCrack(result.Position, result.Normal, now)
	if whole then
		crack.Growth = 1
	end
	SoundController.Play("Crack", point, if whole then 1 else 0.4)
	draw(crack)
	table.insert(cracks, crack)
end

-- Fits a crack to the ice again: it sinks in as it melts, and lines over a hole go.
local function check(crack: Crack, now: number)
	local middle = true
	for number, node in crack.Nodes do
		local place = findPlace(crack, node.Offset)
		node.Place = place
		if place then
			node.Point.WorldPosition = place
		elseif number == 1 then
			middle = false
		end
	end
	if not crack.FadeAt and (not middle or now - crack.HitAt > CONFIG.Linger) then
		crack.FadeAt = now
	end
	draw(crack)
end

local function step()
	local now = os.clock()
	for at = #cracks, 1, -1 do
		local crack = cracks[at]
		if now >= crack.CheckAt then
			crack.CheckAt = now + CONFIG.CheckSeconds
			check(crack, now)
		end
		local fadeAt = crack.FadeAt
		if fadeAt then
			local gone = (now - fadeAt) / CONFIG.Fade
			if gone >= 1 then
				destroy(crack)
				table.remove(cracks, at)
			else
				local clear = NumberSequence.new(0.08 + 0.92 * gone)
				for _, line in crack.Lines do
					line.Beam.Transparency = clear
				end
			end
		end
	end
end

function CrackController.Start()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { workspace:WaitForChild("Zones"), workspace.Terrain }
	rayParams.IgnoreWater = true
	RunService.PreRender:Connect(step)
end

return CrackController
