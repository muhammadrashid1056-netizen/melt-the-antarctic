--!strict
-- PaleShapeController: while you melt Zone 1, half way to its checkpoint, something pale drifts through the ice you look at, once, like
-- breath on cold glass. Pip sees it too. No scene and no words; only on this client. Values: GiantsConfig.Pale.
-- It waits until you look at the ice from near. Nothing happens if the giants are free by then, or if you join later than that.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local GiantsConfig = require(ReplicatedStorage.Shared.Config.GiantsConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local PipController = require(script.Parent.PipController)
local SoundController = require(script.Parent.SoundController)

local PaleShapeController = {}

local PALE = GiantsConfig.Pale
local LOOKS = 7 -- places on its way

local folder: Instance? = nil -- the zone's
local waiting = false

-- Its way over the ice before you, or nil if you don't look at ice.
local function findWay(): { Vector3 }?
	local camera = workspace.CurrentCamera.CFrame
	local zone = folder
	if not zone then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { zone }
	local field = MeltConfig.Fields[BeastConfig.Zone]
	local side = if camera:PointToObjectSpace(BeastConfig.Lump).X > 0 then 1 else -1
	local way: { Vector3 } = {}
	for index = 1, LOOKS do
		local part = (index - 1) / (LOOKS - 1)
		local turn = math.rad(PALE.Wide) * (part - 0.5) * side
		local up = math.rad(3) * math.sin(part * math.pi)
		local look = (camera * CFrame.Angles(0, -turn, 0) * CFrame.Angles(up, 0, 0)).LookVector
		local hit = workspace:Raycast(camera.Position, look * PALE.Reach, params)
		if not hit or hit.Position.Y < field.Corner.Y + PALE.Above then
			return nil
		end
		table.insert(way, hit.Position - look * 0.4)
	end
	return way
end

local function drift(way: { Vector3 })
	local place = Instance.new("Attachment")
	place.Name = "PaleShape"
	place.WorldPosition = way[1]
	place.Parent = workspace.Terrain
	local size = math.clamp((way[4] - workspace.CurrentCamera.CFrame.Position).Magnitude * PALE.Size, PALE.Least, PALE.Most)
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(PALE.Color)
	mist.Size = NumberSequence.new(size * 0.5, size)
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, PALE.Clear), NumberSequenceKeypoint.new(1, 1) })
	mist.Lifetime = NumberRange.new(1, 1.7)
	mist.Speed = NumberRange.new(0.1, 0.5)
	mist.SpreadAngle = Vector2.new(50, 50)
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-20, 20)
	mist.LightInfluence = PALE.Light
	mist.ZOffset = PALE.Front
	mist.Rate = PALE.Rate
	mist.Parent = place

	SoundController.Play("ColdBreath")
	local since, seen = 0, false
	while since < PALE.Seconds do
		local along = since / PALE.Seconds * (#way - 1)
		local index = math.min(math.floor(along) + 1, #way - 1)
		place.WorldPosition = way[index]:Lerp(way[index + 1], along - index + 1)
		if not seen and since > PALE.Seconds * 0.35 then
			seen = true
			PipController.Sees(way[#way], PALE.PipSees, PALE.Honk)
		end
		since += RunService.Heartbeat:Wait()
	end
	mist.Enabled = false
	task.wait(1.8)
	place:Destroy()
end

-- Once, as soon as you look at the ice.
function PaleShapeController.Show()
	if waiting then
		return
	end
	waiting = true
	task.spawn(function()
		while folder and folder:GetAttribute("FinaleAt") == nil do
			-- Not in a scene: the camera is not yours then.
			local way = if workspace.CurrentCamera.CameraType ~= Enum.CameraType.Scriptable then findWay() else nil
			if way then
				drift(way)
				break
			end
			task.wait(PALE.Every)
		end
		waiting = false
	end)
end

function PaleShapeController.Start()
	task.spawn(function()
		local zone = workspace:WaitForChild("Zones"):WaitForChild(`Zone{BeastConfig.Zone}`)
		folder = zone
		local goal = FinaleConfig.StartAt * PALE.Share * 100
		local function read(): number
			local percent = zone:GetAttribute("MeltPercent")
			return if type(percent) == "number" then percent else 0
		end
		local last = read()
		zone:GetAttributeChangedSignal("MeltPercent"):Connect(function()
			local now = read()
			if last < goal and now >= goal then
				PaleShapeController.Show()
			end
			last = now
		end)
	end)
end

return PaleShapeController
