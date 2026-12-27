--!strict
-- ToolPoseController: what a melting player looks like from outside: the arm holds the tool out and reaches to the melted
-- spot, with flame and steam. Used for other players (the server's MeltShown event) and for yourself in third person.
-- Only visual, on this client. The arm is posed with an IKControl, which works with both old and new avatar joints.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)
local ShotController = require(script.Parent.ShotController)
local StarOrb = require(script.Parent.StarOrb)
local ToolFlame = require(script.Parent.ToolFlame)
local ToolHitEffects = require(script.Parent.ToolHitEffects)
local CameraController = require(script.Parent.CameraController)
local ViewmodelController = require(script.Parent.ViewmodelController)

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
	Orb: StarOrb.StarOrb?, -- the Star Heart over the hand
	OrbForm: number,
	OrbGrown: number, -- 0 to 1, after the last one was thrown
	Ice: boolean, -- its flame touches ice, or ends in the air
	StrikeAt: number, -- an axe comes down now (os.clock)
}

local poses: { [Player]: Pose } = {}

local function getPose(player: Player): Pose
	local pose = poses[player]
	if not pose then
		pose = { Flame = ToolFlame.new(), Target = Vector3.zero, Shown = Vector3.zero, Until = 0, Ice = true, StrikeAt = -10, OrbForm = 0, OrbGrown = 1 } :: Pose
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

-- An axe hits at `at` (os.clock); before and after that the arm holds it up.
function ToolPoseController.Strike(player: Player, at: number)
	getPose(player).StrikeAt = at
end

-- `place`: nil hides it.
local function stepOrb(player: Player, pose: Pose, place: Vector3?, dt: number)
	local form = ToolConfig.GetPlayerForm(player, "SolarLens")
	if pose.Orb and (not place or pose.OrbForm ~= form) then
		pose.Orb:Destroy()
		pose.Orb = nil
	end
	if not place then
		return
	end
	local orb = pose.Orb
	if not orb then
		orb = StarOrb.new(WeaponLookConfig.Get("SolarLens", form, Color3.new(1, 1, 1)), form, player ~= localPlayer)
		pose.Orb, pose.OrbForm = orb, form
	end
	local out = player:GetAttribute("OrbOut") == true
	local comet = ToolConfig.Tools.SolarLens.Comet :: ToolConfig.Comet
	pose.OrbGrown = if out then 0 else math.min(pose.OrbGrown + dt / comet.Cooldown, 1)
	orb:SetOn(pose.OrbGrown > 0.05)
	if pose.OrbGrown > 0.05 then
		local from = player:GetAttribute("OrbCharging") -- server time
		local charge = if type(from) == "number" then math.clamp((workspace:GetServerTimeNow() - from) / comet.ChargeSeconds, 0, 1) else 0
		local hover = 0.88 + 0.05 * math.sin(os.clock() * 1.9)
		orb:Set(place + Vector3.new(0, hover, 0), 0.66 * pose.OrbGrown, { Flow = Vector3.new(0, 0.05, 0), Gather = 1 - pose.OrbGrown, Charge = charge })
	end
end

local STRIKE_BEFORE, STRIKE_AFTER = 0.09, 0.2 -- seconds the arm is down around a hit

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
		stepOrb(player, pose, nil, dt)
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
			local config = ToolConfig.Tools[tostring(tool:GetAttribute("ToolId"))]
			local since = os.clock() - pose.StrikeAt
			local up = config ~= nil and config.Swing ~= nil and (since < -STRIKE_BEFORE or since > STRIKE_AFTER)
			goal = if up then Vector3.new(1.3, 2.4, -0.7) else shoulder + direction.Unit * 2.4 + Vector3.new(math.sin(now), math.cos(now), 0) * ViewConfig.StrokeSize
		end
	end
	hand.Position = hand.Position:Lerp(goal, 1 - math.exp(-(if os.clock() - pose.StrikeAt < STRIKE_AFTER then 26 else 12) * dt))

	-- A thrown weapon is not in the hand.
	local out = player:GetAttribute("ToolOut") == tool:GetAttribute("ToolId")
	if (tool:GetAttribute("HiddenHere") == true) ~= out then
		tool:SetAttribute("HiddenHere", out)
		for _, part in tool:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = if out then 1 else 0
			end
		end
	end

	local tip = tool:FindFirstChild("Tip", true)
	local toolId = tool:GetAttribute("ToolId")
	local seen = toolId == "SolarLens" and not (player == localPlayer and CameraController.IsFirstPerson())
	stepOrb(player, pose, if seen and tip and tip:IsA("Attachment") then tip.WorldPosition else nil, dt)
	if tip and tip:IsA("Attachment") and type(toolId) == "string" then
		-- Your own flame is drawn by ToolController.
		if player ~= localPlayer then
			pose.Flame:Update(toolId, tip.WorldPosition, pose.Shown, active and not out, not out, nil, ToolConfig.GetPlayerForm(player, toolId), if active and pose.Ice then tip.WorldPosition - pose.Shown else nil)
		end
	else
		pose.Flame:Hide()
	end
end

function ToolPoseController.Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeltShown") :: UnreliableRemoteEvent
	remote.OnClientEvent:Connect(function(player: Player, target: Vector3, ice: boolean)
		if player and player ~= localPlayer then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local tool = character and character:FindFirstChild("EquippedTool")
			local toolId = tool and tool:GetAttribute("ToolId")
			local config = type(toolId) == "string" and ToolConfig.Tools[toolId]
			ToolPoseController.SetAim(player, target, if config and config.Swing then 1.4 else ViewConfig.PoseHold)
			ToolPoseController.Strike(player, os.clock())
			getPose(player).Ice = ice
			-- A shot is drawn when ShotFired comes, which can't get lost.
			if root and root:IsA("BasePart") and tool and type(toolId) == "string" and config and ice and not ToolConfig.IsShot(config) then
				local tip = tool:FindFirstChild("Tip", true)
				local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
				ToolHitEffects.Show(player, toolId, eye, if tip and tip:IsA("Attachment") then tip.WorldPosition else eye, target, ice, true)
			end
		end
	end)
	ShotController.Start(function(player: Player): Vector3?
		if player == localPlayer and CameraController.IsFirstPerson() then
			return ViewmodelController.GetTip()
		end
		local character = player.Character
		local tool = character and character:FindFirstChild("EquippedTool")
		local tip = tool and tool:FindFirstChild("Tip", true)
		return if tip and tip:IsA("Attachment") then tip.WorldPosition else nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		local pose = poses[player]
		if pose then
			pose.Flame:Destroy()
			stepOrb(player, pose, nil, 0)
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
