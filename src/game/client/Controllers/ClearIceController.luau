--!strict
-- ClearIceController: draws the see-through ice (MeltConfig Field.Clear) on this client. The server's invisible blocks
-- (ClearIce) say where there is ice and how cracked it is; ClearIceMesh turns that into one cut-glass shape. Where meshes
-- can't be made (the experience's setting "Allow Mesh / Image APIs" is off), ClearIceRocks
-- does it with ice rocks instead.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeastIce = require(ReplicatedStorage.Shared.BeastIce)
local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ClearIceMesh = require(script.Parent.ClearIceMesh)
local ClearIceRocks = require(script.Parent.ClearIceRocks)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)

local ClearIceController = {}

local CELL = MeltConfig.Cell
local SLICE, SLICE_LOW = 0.004, 0.002 -- seconds a frame

type Ice = { Part: Instance, Set: (Ice, x: number, y: number, z: number, look: number) -> (), Update: (Ice, seconds: number) -> boolean }

local player = Players.LocalPlayer
local drawn: Instance? = nil -- the ice of the giants

local function watch(zoneFolder: Instance, config: MeltConfig.Field)
	local model = zoneFolder:WaitForChild("ClearIce")
	local bodies = {}
	for place, beast in BeastConfig.Beasts do
		bodies[place] = BeastConfig.PlaceBody(beast)
	end
	local cells = { X = config.CellsX, Y = config.CellsY, Z = config.CellsZ, Low = config.Corner }
	local function isHidden(at: Vector3): boolean
		return BeastConfig.GetDistance(bodies[if at.X < BeastConfig.SplitX then 1 else 2], at) < -0.5
	end
	local smooth = ClearIceMesh.new(cells, isHidden, BeastIce.GetDistance)
	if smooth then
		smooth.Part.Transparency = MeltConfig.ClearIce.Transparency
	end
	local ice: Ice = (smooth or ClearIceRocks.new(cells, isHidden)) :: any
	ice.Part.Parent = workspace
	drawn = ice.Part

	-- A cold light in the heart of each piece, as strong as there is ice left around it.
	local lights: { PointLight } = {}
	local left, most = { 0, 0 }, { 1, 1 }
	for place, beast in BeastConfig.Beasts do
		local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, capsule in bodies[place] do
			low, high = low:Min(capsule.From):Min(capsule.To), high:Max(capsule.From):Max(capsule.To)
		end
		local heart = Instance.new("Attachment")
		heart.Name = `IceGlow{beast.Name}`
		heart.Parent = workspace.Terrain
		heart.WorldPosition = (low + high) / 2
		local light = Instance.new("PointLight")
		light.Color = MeltConfig.ClearIce.Glow
		light.Range = MeltConfig.ClearIce.GlowRange
		light.Shadows = false
		light.Brightness = 0
		light.Parent = heart
		lights[place] = light
	end
	local function count(x: number, change: number)
		local place = if config.Corner.X + (x + 0.5) * CELL < BeastConfig.SplitX then 1 else 2
		left[place] += change
		most[place] = math.max(most[place], left[place])
		lights[place].Brightness = MeltConfig.ClearIce.GlowBrightness * left[place] / most[place]
	end

	-- Crystals at the foot. Each stands as long as there is ice in the cell under it.
	local crystals: { [number]: { BasePart } } = {}
	for place, beast in BeastConfig.Beasts do
		local rng = Random.new(20 + place)
		for number, spot in BeastIce.GetRim(beast, MeltConfig.ClearIce.Crystals, rng:NextNumber()) do
			local part, size, upright = IceShardModel.newCluster((number + place) % IceShardModel.ClusterKinds + 1)
			local tall = rng:NextNumber(MeltConfig.ClearIce.CrystalHeight.Min, MeltConfig.ClearIce.CrystalHeight.Max)
			-- Lower on the side of the beach, so the animal stays in sight.
			tall = if spot.Out.Z < -0.3 then MeltConfig.ClearIce.CrystalHeight.Min else tall
			part.Name = "FootCrystal"
			part.Size = size * tall
			part.CFrame = CFrame.new(spot.At + spot.Out * 3 + Vector3.new(0, tall * 0.42, 0)) * CFrame.fromAxisAngle(Vector3.yAxis:Cross(spot.Out).Unit, 0.2) * CFrame.Angles(0, rng:NextNumber(0, 6), 0) * upright
			local cell = (spot.At + Vector3.yAxis - config.Corner) / CELL
			local key = (math.floor(cell.Z) * config.CellsY + math.floor(cell.Y)) * config.CellsX + math.floor(cell.X)
			crystals[key] = crystals[key] or {}
			table.insert(crystals[key], part)
		end
	end
	local function showCrystals(key: number, shown: boolean)
		for _, part in crystals[key] or {} do
			if not shown and part.Parent then
				IceBreakController.Shatter(part.Position, 5)
			end
			part.Parent = if shown then workspace else nil
		end
	end

	-- The server swaps a row's blocks for new ones: a cell is only empty when the block that filled it last is gone.
	local owners: { [number]: BasePart } = {}
	local function eachCell(block: BasePart, visit: (key: number, x: number, y: number, z: number) -> ())
		local low = (block.Position - block.Size / 2 - config.Corner) / CELL
		local first, y, z = math.round(low.X), math.round(low.Y), math.round(low.Z)
		for x = first, first + math.round(block.Size.X / CELL) - 1 do
			visit((z * config.CellsY + y) * config.CellsX + x, x, y, z)
		end
	end
	local function add(block: Instance)
		if block:IsA("BasePart") then
			local look = block:GetAttribute("Look")
			eachCell(block, function(key, x, y, z)
				if not owners[key] then
					count(x, 1)
				end
				owners[key] = block
				showCrystals(key, true)
				ice:Set(x, y, z, if type(look) == "number" then look else 1)
			end)
		end
	end
	model.ChildAdded:Connect(add)
	model.ChildRemoved:Connect(function(block)
		if block:IsA("BasePart") then
			eachCell(block, function(key, x, y, z)
				if owners[key] == block then
					owners[key] = nil
					showCrystals(key, false)
					count(x, -1)
					ice:Set(x, y, z, 0)
				end
			end)
		end
	end)
	for _, block in model:GetChildren() do
		add(block)
	end
	RunService.PreRender:Connect(function()
		ice:Update(if player:GetAttribute("LowPerformance") == true then SLICE_LOW else SLICE)
	end)
end

-- All of it has just burst: gone at once, and not only when its shape is worked out again.
function ClearIceController.SetHidden(on: boolean)
	local ice = drawn
	if ice and ice:IsA("BasePart") then
		ice.Transparency = if on then 1 else MeltConfig.ClearIce.Transparency
	end
end

function ClearIceController.Start()
	local zones = workspace:WaitForChild("Zones")
	for zoneId, config in MeltConfig.Fields do
		if config.Clear then
			task.spawn(function()
				watch(zones:WaitForChild(`Zone{zoneId}`), config)
			end)
		end
	end
end

return ClearIceController
