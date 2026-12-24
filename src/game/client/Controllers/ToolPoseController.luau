--!strict
-- ToolPoseController: what a melting player looks like from outside: the arm holds the tool out and reaches to the melted
-- spot, with flame and steam. Used for other players (the server's MeltShown event) and for yourself in third person.
-- Only visual, on this client. The arm is posed with an IKControl, which works with both old and new avatar joints.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local LobEffects = require(script.Parent.LobEffects)
local ToolFlame = require(script.Parent.ToolFlame)
local ToolHitEffects = require(script.Parent.ToolHitEffects)

local ToolPoseController = {}

local localPlayer = Players.LocalPlayer
local REST = Vector3.new(1.05, -0.35, -1.5) -- the hand at rest, in studs from the root part

type Pose = {
	Character: Model?,
	Control: IKControl?,
	Hand: Attachment?,
	Flame: ToolFlame.ToolFlame,
	Target: Vector3, -- where the last hit landed
	Shown: Vector3, -- the same, smoothed
	Until: number,
}

local poses: { [Player]: Pose } = {}

local function getPose(player: Player): Pose
	local pose = poses[player]
	if not pose then
		pose = { Flame = ToolFlame.new(), Target = Vector3.zero, Shown = Vector3.zero, Until = 0 } :: Pose
		poses[player] = pose
	end
	return pose
end

-- A player melts at `target` now; the arm stays out for `hold` seconds.
function ToolPoseController.SetAim(player: Player, target: Vector3, hold: number)
	local pose = getPose(player)
	if os.clock() > pose.Until then
		pose.Shown = target
	end
	pose.Target = target
	pose.Until = os.clock() + hold
end

local function rig(pose: Pose, character: Model, root: BasePart): boolean
	if pose.Character == character and pose.Control and pose.Control.Parent then
		return true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hand = character:FindFirstChild("RightHand")
	local upper = character:FindFirstChild("RightUpperArm")
	if not humanoid or not hand or not upper then
		return false
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "ToolHand"
	attachment.Position = REST
	attachment.Parent = root
	local control = Instance.new("IKControl")
	control.Name = "ToolArm"
	control.Type = Enum.IKControlType.Position
	control.ChainRoot = upper
	control.EndEffector = hand
	control.Target = attachment
	control.SmoothTime = 0.08
	control.Parent = humanoid
	pose.Character, pose.Control, pose.Hand = character, control, attachment
	return true
end

local function update(player: Player, dt: number, eye: Vector3)
	local pose = getPose(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local tool = character and character:FindFirstChild("EquippedTool")
	if not character or not root or not root:IsA("BasePart") or not tool or (root.Position - eye).Magnitude > ViewConfig.PoseRange then
		pose.Flame:Hide()
		if pose.Control then
			pose.Control.Enabled = false
		end
		return
	end
	if not rig(pose, character, root) then
		return
	end
	local vehicle = player:FindFirstChild("VehicleData")
	local riding = vehicle ~= nil and (vehicle:GetAttribute("Vehicle") or "") ~= ""
	local active = os.clock() < pose.Until
	local control, hand = pose.Control :: IKControl, pose.Hand :: Attachment
	control.Enabled = not riding or active
	local goal = REST
	if active then
		pose.Shown = pose.Shown:Lerp(pose.Target, 1 - math.exp(-14 * dt))
		local shoulder = Vector3.new(1, 0.6, 0)
		local direction = root.CFrame:PointToObjectSpace(pose.Shown) - shoulder
		if direction.Magnitude > 0.1 then
			local now = os.clock() * ViewConfig.StrokeSpeed
			goal = shoulder + direction.Unit * 2.4 + Vector3.new(math.sin(now), math.cos(now), 0) * ViewConfig.StrokeSize
		end
	end
	hand.Position = hand.Position:Lerp(goal, 1 - math.exp(-12 * dt))

	local tip = tool:FindFirstChild("Tip", true)
	local toolId = tool:GetAttribute("ToolId")
	if tip and tip:IsA("Attachment") and type(toolId) == "string" then
		-- Your own flame is drawn by ToolController.
		if player ~= localPlayer then
			pose.Flame:Update(toolId, tip.WorldPosition, pose.Shown, active, true)
		end
	else
		pose.Flame:Hide()
	end
end

function ToolPoseController.Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeltShown") :: UnreliableRemoteEvent
	remote.OnClientEvent:Connect(function(player: Player, target: Vector3, ice: boolean)
		if player and player ~= localPlayer then
			ToolPoseController.SetAim(player, target, ViewConfig.PoseHold)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local tool = character and character:FindFirstChild("EquippedTool")
			local toolId = tool and tool:GetAttribute("ToolId")
			if root and root:IsA("BasePart") and tool and type(toolId) == "string" then
				local tip = tool:FindFirstChild("Tip", true)
				local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
				ToolHitEffects.Show(player, toolId, eye, if tip and tip:IsA("Attachment") then tip.WorldPosition else eye, target, ice, true)
			end
		end
	end)
	local stopped = ReplicatedStorage.Remotes:WaitForChild("ShotStopped") :: UnreliableRemoteEvent
	stopped.OnClientEvent:Connect(LobEffects.Stop)
	Players.PlayerRemoving:Connect(function(player)
		local pose = poses[player]
		if pose then
			pose.Flame:Destroy()
			poses[player] = nil
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local eye = workspace.CurrentCamera.CFrame.Position
		for _, player in Players:GetPlayers() do
			update(player, dt, eye)
		end
	end)
end

return ToolPoseController
