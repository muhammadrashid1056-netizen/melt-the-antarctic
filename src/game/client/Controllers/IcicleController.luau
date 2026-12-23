--!strict
-- IcicleController: see-through icicles under the overhangs of the ice structures (MeltConfig.Icicles), on this client only.
-- They hang wherever the ice is; when the ice above one is gone it falls and shatters. A whole structure grows new ones.
-- Low Performance: none.

local Players = game:GetService("Players")

local MeltConfig = require(game:GetService("ReplicatedStorage").Shared.Config.MeltConfig)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)

local IcicleController = {}

local CHECK_EVERY = 0.4 -- seconds
local TRIES_PER_CHECK = 14
local SHOW_RANGE = 260 -- studs from the camera
local COLOR = Color3.fromRGB(186, 234, 252)

type Icicle = { Part: BasePart, Root: Vector3 } -- Root: where it hangs from the ice

local player = Players.LocalPlayer
local random = Random.new()
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local function tryGrow(spec: MeltConfig.Icicles, folder: Instance): Icicle?
	local from = Vector3.new(random:NextNumber(spec.Low.X, spec.High.X), spec.Low.Y, random:NextNumber(spec.Low.Z, spec.High.Z))
	local hit = workspace:Raycast(from, Vector3.new(0, spec.High.Y - spec.Low.Y, 0), terrainOnly)
	if not hit or hit.Normal.Y > -0.35 then
		return nil
	end
	local length = random:NextNumber(3, 9)
	local part = IceShardModel.new(random:NextInteger(1, IceShardModel.Kinds))
	part.Size = IceShardModel.GetSize(length, random:NextNumber(0.16, 0.24))
	part.Color = COLOR
	part.Transparency = 0.45
	part.CFrame = CFrame.new(hit.Position - Vector3.new(0, length * 0.3, 0))
		* CFrame.Angles(math.pi / 2 + random:NextNumber(-0.09, 0.09), 0, random:NextNumber(0, 6))
	part.Parent = folder
	return { Part = part, Root = hit.Position }
end

local function watch(zoneFolder: Instance, spec: MeltConfig.Icicles)
	local folder = Instance.new("Folder")
	folder.Name = "Icicles"
	folder.Parent = workspace
	local icicles: { Icicle } = {}
	while true do
		task.wait(CHECK_EVERY)
		local eye = workspace.CurrentCamera.CFrame.Position
		local near = (eye - (spec.Low + spec.High) / 2).Magnitude < SHOW_RANGE
		local wanted = near and player:GetAttribute("LowPerformance") ~= true
		for at = #icicles, 1, -1 do
			local icicle = icicles[at]
			local held = wanted and workspace:Raycast(icicle.Root - Vector3.new(0, 1.5, 0), Vector3.new(0, 4, 0), terrainOnly) ~= nil
			if not held then
				if wanted then
					IceBreakController.Drop(icicle.Part.Position, icicle.Part.CFrame.Rotation, icicle.Part.Size, COLOR, 0)
				end
				icicle.Part:Destroy()
				table.remove(icicles, at)
			end
		end
		-- Only a whole structure grows icicles.
		if wanted and zoneFolder:GetAttribute("MeltPercent") == 0 then
			for _ = 1, TRIES_PER_CHECK do
				if #icicles < spec.Count then
					local icicle = tryGrow(spec, folder)
					if icicle then
						table.insert(icicles, icicle)
					end
				end
			end
		end
	end
end

function IcicleController.Start()
	local zones = workspace:WaitForChild("Zones")
	for zoneId, config in MeltConfig.Fields do
		local spec = config.Icicles
		if spec then
			task.spawn(function()
				watch(zones:WaitForChild(`Zone{zoneId}`), spec)
			end)
		end
	end
end

return IcicleController
