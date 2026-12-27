--!strict
-- MarkEffects: what heavy weapons leave behind on the ice for a moment: glowing splinters round a drilled hole, scorch marks round a
-- blast, crusts of lava. It is cold here: they go dark, freeze over and are gone after a few seconds. Only looks, only on
-- ice, nothing in Low Performance. Tuning: ViewConfig.Marks.
-- They are thin solid flakes (the shape of WeaponModels.LavaPool): the clear ice is painted over see-through things that lie on it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)

local MarkEffects = {}

local MARKS = ViewConfig.Marks
local TICK = 0.05 -- seconds between two looks at them
local random = Random.new()

type Mark = { Part: BasePart, Size: Vector3, Hot: Color3, Dark: Color3, Born: number, Seconds: number, Place: Vector3, Normal: Vector3, LookAt: number }
local marks: { Mark } = {} -- the oldest first
local running = false

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

-- The ice at a place beside the middle, seen from outside.
local function findIce(place: Vector3, out: Vector3, deep: number): RaycastResult?
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local hit = workspace:Raycast(place + out * deep, out * -deep * 2, rayParams)
	return if hit and (MeltConfig.IsIceHit(hit) or hit.Instance:GetAttribute("Hp") ~= nil or hit.Instance:GetAttribute("Melts") == true) then hit else nil
end

-- False when it is over: its time is up, or its ice has melted away.
local function show(mark: Mark, now: number): boolean
	local way = (now - mark.Born) / mark.Seconds
	if way >= 1 then
		return false
	end
	if now >= mark.LookAt then
		mark.LookAt = now + 0.4
		if not workspace:Raycast(mark.Place + mark.Normal, mark.Normal * -2.2, rayParams) then
			return false
		end
	end
	local part = mark.Part
	if way < MARKS.HotShare then
		part.Color = mark.Hot:Lerp(mark.Dark, way / MARKS.HotShare)
	else
		part.Color = mark.Dark:Lerp(MARKS.Frost, math.clamp((way - MARKS.FrostFrom) / (0.9 - MARKS.FrostFrom), 0, 1))
	end
	part.Transparency = math.clamp((way - 0.85) / 0.15, 0, 1)
	-- It gets smaller as the frost closes over it from its edges.
	local wide = 1 - 0.45 * math.clamp((way - 0.6) / 0.4, 0, 1)
	part.Size = Vector3.new(mark.Size.X * wide, mark.Size.Y, mark.Size.Z * wide)
	return true
end

local function add(part: BasePart, size: Vector3, at: CFrame, normal: Vector3, hot: Color3, dark: Color3, seconds: number)
	if #marks >= MARKS.Most then
		(table.remove(marks, 1) :: Mark).Part:Destroy()
	end
	part.Name = "Mark"
	part.Material = Enum.Material.Slate -- neon would be a flat blot
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.CFrame = at
	local now = os.clock()
	local mark: Mark = { Part = part, Size = size, Hot = hot, Dark = dark, Born = now, Seconds = seconds, Place = at.Position, Normal = normal, LookAt = now + 0.4 }
	show(mark, now)
	part.Parent = workspace.Terrain
	table.insert(marks, mark)
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #marks > 0 do
			task.wait(TICK)
			local time = os.clock()
			for index = #marks, 1, -1 do
				if not show(marks[index], time) then
					marks[index].Part:Destroy()
					table.remove(marks, index)
				end
			end
		end
		running = false
	end)
end

-- Lies flat on the surface, turned any way.
local function flat(hit: RaycastResult): CFrame
	local side = if math.abs(hit.Normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	return CFrame.fromMatrix(hit.Position + hit.Normal * MARKS.Thick * 0.25, hit.Normal:Cross(side).Unit, hit.Normal) * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
end

-- Stains scattered over the ice round a hole. `kind`: ViewConfig.Marks.Kinds. `out`: away from the ice. `hot`: glows in this colour.
function MarkEffects.Scatter(kind: string, place: Vector3, out: Vector3, radius: number, count: number, hot: Color3?)
	local config = MARKS.Kinds[kind]
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local shape = folder and folder:FindFirstChild("LavaPool")
	if isLow() or not shape or not shape:IsA("BasePart") then
		return
	end
	-- Once the hole is there.
	task.delay(MARKS.Wait, function()
		local frame = CFrame.lookAlong(place, out)
		for index = 1, count do
			local turn = (index + random:NextNumber(-0.35, 0.35)) / count * math.pi * 2
			local away = radius * random:NextNumber(config.Near, config.Far)
			local hit = findIce(place + frame.RightVector * math.cos(turn) * away + frame.UpVector * math.sin(turn) * away, out, radius + 3)
			if hit then
				local part = shape:Clone()
				part:ClearAllChildren() -- without its paint
				local wide = radius * random:NextNumber(config.Small, config.Large)
				add(part, Vector3.new(wide * random:NextNumber(0.5, 1), MARKS.Thick, wide), flat(hit), hit.Normal, hot or config.Hot, config.Dark, random:NextNumber(MARKS.Seconds[1], MARKS.Seconds[2]))
			end
		end
	end)
end

return MarkEffects
