--!strict
-- ViewmodelController: the arm and tool you see in first person. Your real character is hidden by Roblox in this view, so
-- this is a separate sleeve, glove and tool in front of the camera, on this client only. ToolController calls Update every
-- frame after the camera moved. While you melt, the arm reaches forward, turns the tool to the aim point and makes small
-- strokes; each hit kicks it back a little.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ToolModels = require(ReplicatedStorage.Shared.Util.ToolModels)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)

local ViewmodelController = {}

local player = Players.LocalPlayer

local model: Model? = nil
local arm: Model? = nil -- cuff and sleeve; always runs from the hand to the shoulder
local tip: Attachment? = nil
local shownTool = ""
local reach = 0 -- 0 at rest, 1 stretched out
local raised = 0 -- 0 hidden below the screen, 1 in place
local kick = 0
local walked = 0
local sway = Vector2.zero
local lastLook: CFrame? = nil

local SLEEVE = Color3.fromRGB(44, 116, 190)
local CUFF = Color3.fromRGB(250, 246, 238)
local SHOULDER = Vector3.new(1.5, -2.6, 0.6) -- studs from the camera
local GLOVE = Color3.fromRGB(70, 62, 78)

local function addPart(parent: Model, shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3, material: Enum.Material)
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material
	part.Parent = parent
end

local function build(toolId: string)
	if model then
		model:Destroy()
	end
	local new = ToolModels.Build(toolId)
	new.Name = "Viewmodel"
	-- Glove around the grip.
	addPart(new, Enum.PartType.Ball, Vector3.one * 0.74, CFrame.new(0.05, -0.16, 0.14), GLOVE, Enum.Material.Fabric)
	addPart(new, Enum.PartType.Block, Vector3.new(0.6, 0.17, 0.2), CFrame.new(0, 0.04, -0.24), GLOVE, Enum.Material.Fabric)
	addPart(new, Enum.PartType.Block, Vector3.new(0.6, 0.17, 0.2), CFrame.new(0, -0.15, -0.24), GLOVE, Enum.Material.Fabric)
	addPart(new, Enum.PartType.Block, Vector3.new(0.58, 0.17, 0.2), CFrame.new(0, -0.34, -0.2), GLOVE, Enum.Material.Fabric)
	addPart(new, Enum.PartType.Block, Vector3.new(0.2, 0.44, 0.22), CFrame.new(-0.27, 0.1, 0.06) * CFrame.Angles(0.3, 0, 0), GLOVE, Enum.Material.Fabric)
	-- The sleeve is a second model along -Z, turned on its own each frame.
	local sleeve = Instance.new("Model")
	sleeve.Name = "Arm"
	local along = CFrame.Angles(0, math.pi / 2, 0)
	addPart(sleeve, Enum.PartType.Cylinder, Vector3.new(0.24, 0.72, 0.72), CFrame.new(0, 0, -0.38) * along, CUFF, Enum.Material.Fabric)
	addPart(sleeve, Enum.PartType.Cylinder, Vector3.new(3.4, 0.62, 0.62), CFrame.new(0, 0, -2.1) * along, SLEEVE, Enum.Material.Fabric)
	sleeve.WorldPivot = CFrame.identity
	sleeve.Parent = new
	arm = sleeve
	for _, part in new:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
	model = new
	tip = new:FindFirstChild("Tip", true) :: Attachment
	shownTool = toolId
end

local function approach(value: number, goal: number, speed: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-speed * dt))
end

function ViewmodelController.Hide()
	if model then
		model.Parent = nil
	end
	lastLook = nil
	raised = 0
end

-- Each hit pushes the hand back for a moment.
function ViewmodelController.Kick()
	kick = 1
end

-- Places the arm and returns where the tool's tip is. `target` is the aim point (world).
function ViewmodelController.Update(dt: number, toolId: string, using: boolean, target: Vector3): Vector3
	local camera = workspace.CurrentCamera
	-- A swapped tool drops out of the picture, then the new one comes up.
	local swapping = model ~= nil and shownTool ~= toolId
	raised = approach(raised, if swapping then 0 else 1, 14, dt)
	if not model or (swapping and raised < 0.15) then
		build(toolId)
	end
	local current = model :: Model

	reach = approach(reach, if using then 1 else 0, ViewConfig.ReachSpeed, dt)
	kick = approach(kick, 0, 16, dt)

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local speed = if root and root:IsA("BasePart") then Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude else 0
	local walking = math.min(speed / 16, 1)
	walked += dt * (4 + speed * 0.35)

	-- The hand lags a little behind quick turns.
	local look = camera.CFrame.Rotation
	if lastLook then
		local x, y = (lastLook:Inverse() * look):ToOrientation()
		local turned = Vector2.new(y, -x) / math.max(dt, 1 / 240) * ViewConfig.SwaySize
		turned = Vector2.new(math.clamp(turned.X, -0.25, 0.25), math.clamp(turned.Y, -0.25, 0.25))
		sway = sway:Lerp(turned, 1 - math.exp(-10 * dt))
	end
	lastLook = look

	local now = os.clock()
	local bob = Vector3.new(math.sin(walked), -math.abs(math.cos(walked)), 0) * ViewConfig.BobSize * walking
	local breathe = Vector3.new(0, math.sin(now * 1.6) * 0.02, 0)
	local stroke = Vector3.new(math.sin(now * ViewConfig.StrokeSpeed), math.cos(now * ViewConfig.StrokeSpeed) * 0.6, math.sin(now * ViewConfig.StrokeSpeed * 0.5)) * ViewConfig.StrokeSize * reach
	local place = ViewConfig.HiddenOffset:Lerp(ViewConfig.RestOffset:Lerp(ViewConfig.UseOffset, reach), raised)
	place += bob + breathe + stroke + Vector3.new(sway.X, sway.Y, kick * ViewConfig.KickSize)

	-- At rest the tool points a little inwards; in use it turns to the aim point.
	local rest = CFrame.new(place) * CFrame.Angles(math.rad(4), math.rad(10), 0)
	local aim = camera.CFrame:PointToObjectSpace(target)
	if aim.Z > -4 then
		aim = Vector3.new(aim.X, aim.Y, -4)
	end
	local pointed = CFrame.lookAt(place, aim)
	if toolId == "Lighter" then
		pointed *= CFrame.Angles(math.rad(-28), 0, math.rad(6)) -- tips the flame towards the snow
	end
	local pose = rest:Lerp(pointed, reach)
	current:PivotTo(camera.CFrame * pose)
	local wrist = pose * Vector3.new(0.04, -0.2, 0.2);
	(arm :: Model):PivotTo(camera.CFrame * CFrame.lookAt(wrist, SHOULDER))
	current.Parent = camera
	return (tip :: Attachment).WorldPosition
end

return ViewmodelController
