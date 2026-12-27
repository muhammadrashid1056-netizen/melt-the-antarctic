--!strict
-- StormBolts: the Storm Ring's lightning. A helper module of StormRingController.
--   Leap(...)     a bolt that leaps in an arch from one spot to the next: a pale core that runs ahead, darker strands that wind
--                 round it, and twigs. It writhes while it stands, then its tail runs after it.
--   Crawl(...)    thin arcs that run out over the ice from where it struck, and follow its surface.
-- All thin solid rods (the clear ice is drawn over everything see-through), taken from a pool. Nothing flickers: every shape
-- moves smoothly. Low Performance: only the core, and no arcs. Numbers: StormRingConfig.Bolt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CONFIG = require(ReplicatedStorage.Shared.Config.StormRingConfig).Bolt
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)

local StormBolts = {}

type Line = {
	Points: { Vector3 }, -- its shape; for a line on another one: from there
	Live: { Vector3 }, -- where they are now
	Rods: { Part },
	Width: number,
	Wild: number, -- studs it writhes
	Wind: number, -- studs it winds round its parent
	Turns: number,
	Seed: number,
	Age: number, -- below 0: waits
	Grow: number,
	Hold: number,
	Fade: number,
	On: Line?, -- the bolt it belongs to
	At: number?, -- grows out of this point of it; nil: runs along the whole of it
	Right: Vector3,
	Up: Vector3,
}

local AWAY = CFrame.new(0, 9000, 0)
local lines: { Line } = {}
local pool: { Part } = {}
local used = 0
local running: RBXScriptConnection? = nil
local random = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function takeRod(color: Color3, core: boolean): Part?
	if used >= (if isLow() then CONFIG.MostLow else CONFIG.Most) * (if core then 1 else CONFIG.Spare) then
		return nil
	end
	used += 1
	local part = table.remove(pool)
	if not part then
		part = Instance.new("Part")
		part.Name = "StormBolt"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.CFrame = AWAY
		part.Parent = workspace.Terrain
	end
	(part :: Part).Color = color
	return part
end

local function free(line: Line)
	for _, rod in line.Rods do
		rod.CFrame = AWAY
		table.insert(pool, rod)
	end
	used -= #line.Rods
end

local function addLine(points: { Vector3 }, along: Vector3, color: Color3, width: number, wild: number, delay_: number, grow: number, hold: number, fade: number, isCore: boolean?): Line?
	local rods = {}
	for _ = 1, #points - 1 do
		local rod = takeRod(color, isCore == true)
		if not rod then
			break
		end
		table.insert(rods, rod)
	end
	if #rods == 0 then
		return nil
	end
	local frame = CFrame.lookAlong(Vector3.zero, if along.Magnitude > 0.01 then along else Vector3.yAxis)
	local line: Line = {
		Points = points,
		Live = table.clone(points),
		Rods = rods,
		Width = width,
		Wild = wild,
		Wind = 0,
		Turns = 0,
		Seed = random:NextNumber(0, 500),
		Age = -delay_,
		Grow = grow,
		Hold = hold,
		Fade = fade,
		Right = frame.RightVector,
		Up = frame.UpVector,
	}
	table.insert(lines, line)
	return line
end

local function place(line: Line)
	local count = #line.Points
	local age = line.Age
	local parent = line.On
	for index, point in line.Points do
		local share = (index - 1) / (count - 1)
		local at = point
		local wild = line.Wild
		if parent and line.At then
			at += parent.Live[line.At]
			wild *= share
		elseif parent then
			-- Winds round the core, tight at both ends.
			local angle = line.Seed + share * line.Turns * math.pi * 2 - age * CONFIG.Spin
			local out = line.Wind * math.sin(share * math.pi) ^ 0.6 * (0.65 + 0.5 * math.noise(share * 5, line.Seed))
			at = parent.Live[index] + (line.Right * math.cos(angle) + line.Up * math.sin(angle)) * out
			wild = 0
		else
			wild *= math.sin(share * math.pi)
		end
		if wild > 0 then
			local time = age * CONFIG.Writhe
			at += (line.Right * math.noise(index * 0.83, time, line.Seed) + line.Up * math.noise(index * 0.83, time, line.Seed + 60)) * wild * 2
		end
		line.Live[index] = at
	end
end

local function step(dt: number)
	for index = #lines, 1, -1 do
		local line = lines[index]
		line.Age += dt
		if line.Age >= line.Grow + line.Hold + line.Fade then
			free(line)
			table.remove(lines, index)
		end
	end
	local eye = workspace.CurrentCamera.CFrame.Position
	-- Parents come before what grows on them.
	for _, line in lines do
		if line.Age < 0 then
			continue
		end
		place(line)
		local count = #line.Points - 1
		local head = math.min(line.Age / line.Grow, 1) * count
		local gone = math.clamp((line.Age - line.Grow - line.Hold) / line.Fade, 0, 1)
		local tail = gone ^ 1.4 * count
		-- Thick for a moment as it lands.
		local swell = if line.Age > line.Grow then 1 + CONFIG.Swell * math.exp((line.Grow - line.Age) * 16) else 1
		local wide = line.Width * swell * (1 - gone ^ 2 * 0.7)
		for index, rod in line.Rods do
			if index - 1 >= head or index <= tail then
				rod.CFrame = AWAY
				continue
			end
			local from, to = line.Live[index], line.Live[index + 1]
			if index - 1 < tail then
				from = from:Lerp(to, tail - index + 1)
			end
			if index > head then
				to = from:Lerp(to, head - index + 1)
			end
			local long = (to - from).Magnitude
			if long < 0.01 then
				rod.CFrame = AWAY
				continue
			end
			-- Thinner towards the tips of twigs and arcs.
			local near = math.clamp(((from + to) / 2 - eye).Magnitude / CONFIG.Near, CONFIG.NearLeast, 1.4)
			local thin = wide * near * (if line.At or (not line.On and line.Wild == 0) then 1 - 0.75 * index / count else 1)
			rod.Size = Vector3.new(thin, thin, long + thin * 0.5)
			rod.CFrame = CFrame.lookAt((from + to) / 2, to)
		end
	end
	if #lines == 0 and running then
		running:Disconnect()
		running = nil
	end
end

local function run()
	if not running then
		running = RunService.PreRender:Connect(step)
	end
end

local function dim(color: Color3, share: number): Color3
	return Color3.new():Lerp(color, share) -- at full brightness the bloom blurs its edge
end

-- `grow`: seconds until it lands. `lift`: which way it arches, 1 long.
function StormBolts.Leap(from: Vector3, to: Vector3, lift: Vector3, form: number, look: WeaponLookConfig.Form, width: number, grow: number)
	local way = to - from
	local far = way.Magnitude
	if far < 0.1 then
		return
	end
	local low = isLow()
	local count = math.clamp(math.round(far / CONFIG.Piece), 4, if low then 6 else 20)
	local frame = CFrame.lookAlong(from, way)
	local high = math.clamp(far * CONFIG.Arch, 0.6, CONFIG.MostArch) * random:NextNumber(0.8, 1.25)
	local side = frame.RightVector * random:NextNumber(-0.4, 0.4) * high
	local rough = math.min(far * 0.055, 1.2)
	local points = {}
	local seed = random:NextNumber(0, 500)
	for index = 0, count do
		local share = index / count
		local arch = 4 * share * (1 - share)
		local bend = if index == 0 or index == count then 0 else rough
		points[index + 1] = from + way * share + (lift * high + side) * arch + (frame.RightVector * (math.noise(share * 4, seed) * 2.6 + random:NextNumber(-0.5, 0.5)) + frame.UpVector * (math.noise(share * 4, seed + 70) * 2.6 + random:NextNumber(-0.5, 0.5))) * bend
	end
	local core = addLine(points, way, dim(look.Color:Lerp(look.Core, 0.72), 0.8), width, rough * CONFIG.Wild, 0, grow, CONFIG.Hold, CONFIG.Fade, true)
	run()
	if not core or low then
		return
	end
	for index = 1, CONFIG.Strands[form] do
		local strand = addLine(table.clone(points), way, dim(if index % 2 == 1 then look.Color else look.Tail, 0.74), width * 0.5, 0, 0, grow, CONFIG.Hold + 0.03, CONFIG.Fade * 1.2)
		if strand then
			strand.On = core
			strand.Wind = math.min(0.2 + far * 0.022, 0.7) * (1 + 0.35 * (index - 1))
			strand.Turns = far / 17 * (if index % 2 == 1 then 1 else -1)
		end
	end
	local forward = way.Unit
	for _ = 1, CONFIG.Twigs[form] do
		local at = random:NextInteger(2, count)
		local out = (random:NextUnitVector() + forward * 0.9 + lift * 0.5).Unit * random:NextNumber(0.14, 0.32) * math.min(far, 18)
		local twig = { Vector3.zero }
		for index = 1, 4 do
			twig[index + 1] = out * index / 4 + random:NextUnitVector() * out.Magnitude * 0.11
		end
		local line = addLine(twig, out, dim(look.Color:Lerp(look.Core, 0.35), 0.72), width * 0.42, 0.3, grow * at / count, 0.05, CONFIG.Hold * 0.6, CONFIG.Fade * 0.8)
		if line then
			line.On, line.At = core, at
		end
	end
end

-- `size`: studs the arcs run out.
function StormBolts.Crawl(spot: Vector3, normal: Vector3, count: number, size: number, look: WeaponLookConfig.Form, width: number)
	if isLow() then
		return
	end
	local zones = workspace:FindFirstChild("Zones")
	rayParams.FilterDescendantsInstances = if zones then { zones, workspace.Terrain } else { workspace.Terrain }
	local frame = CFrame.lookAlong(spot, normal)
	local turn = random:NextNumber(0, math.pi * 2)
	for arm = 1, count do
		local angle = turn + arm / count * math.pi * 2 + random:NextNumber(-0.3, 0.3)
		local points = {}
		local out = size * 0.18
		for _ = 1, 6 do
			local at = spot + (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle)) * out
			local hit = workspace:Raycast(at + normal * CONFIG.Probe, -normal * CONFIG.Probe * 2, rayParams)
			if not hit then
				break
			end
			local place_ = hit.Position + hit.Normal * 0.1
			local last = points[#points]
			if last and (last - place_).Magnitude > size * 0.6 then
				break -- over an edge
			end
			if last then
				-- A small sharp bend halfway.
				table.insert(points, last:Lerp(place_, random:NextNumber(0.35, 0.65)) + (random:NextUnitVector() * 0.16 + hit.Normal * 0.06) * (place_ - last).Magnitude)
			end
			table.insert(points, place_)
			out += size * random:NextNumber(0.13, 0.2)
			angle += random:NextNumber(-0.34, 0.34)
		end
		if #points >= 3 then
			addLine(points, normal, dim(look.Color:Lerp(look.Core, if arm % 2 == 0 then 0.6 else 0.3), 0.72), width * 0.55, 0, random:NextNumber(0, 0.05), 0.12, 0.1, 0.22)
		end
	end
	run()
end

return StormBolts
