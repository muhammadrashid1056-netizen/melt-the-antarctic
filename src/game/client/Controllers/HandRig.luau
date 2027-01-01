--!strict
-- HandRig: the arm in first person: the plain blocky Roblox arm (ReplicatedStorage.WeaponModels.Arm), in the skin colour of
-- the player's avatar and with its shirt. The hand itself stays bare, so that it stands out from the sleeve. The hand follows the tool; the arm bends at
-- the elbow and always keeps its length and width (ViewConfig.Arm): what is held far out brings the shoulder along.
-- A helper module of ViewmodelController; it is not started by Main.client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ARM = require(ReplicatedStorage.Shared.Config.ViewConfig).Arm

local HandRig = {}
HandRig.__index = HandRig

local player = Players.LocalPlayer
local ELBOW = 0.6 -- studs that the upper arm reaches over the forearm. The meshes are cut round at the elbow, which showed as a thin joint: the upper arm is turned over, so that its flat end covers that
local REST = 2.4 -- and that it goes on past the shoulder, out of the picture
local PARTS = { "RightHand", "RightLowerArm", "RightUpperArm" }

local function point(part: BasePart, name: string): CFrame
	local item = part:FindFirstChild(name)
	return if item and item:IsA("Attachment") then item.CFrame else CFrame.identity
end

-- Skin and shirt of the avatar. Its clothes may load after the character does, so it keeps listening.
local function dress(model: Model, hand: BasePart)
	local character = player.Character
	if not character then
		return
	end
	local colors = character:FindFirstChildOfClass("BodyColors")
	for _, name in PARTS do
		local part = if name == "RightHand" then hand else model:FindFirstChild(name)
		local own = character:FindFirstChild(name) or character:FindFirstChild("Right Arm")
		if part and part:IsA("BasePart") then
			if colors then
				part.Color = colors.RightArmColor3
			elseif own and own:IsA("BasePart") then
				part.Color = own.Color
			end
		end
	end
	local old, shirt = model:FindFirstChildOfClass("Shirt"), character:FindFirstChildOfClass("Shirt")
	if shirt and (not old or old.ShirtTemplate ~= shirt.ShirtTemplate) then
		if old then
			old:Destroy()
		end
		shirt:Clone().Parent = model
	end
end

local function build(source: Model, parent: Instance)
	local model = source:Clone()
	model.Name = "Arm"
	-- Clothes only show on a model with a Humanoid.
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.Parent = model
	local hand = model:FindFirstChild("RightHand") :: BasePart
	local lower = model:FindFirstChild("RightLowerArm") :: BasePart
	local upper = model:FindFirstChild("RightUpperArm") :: BasePart
	lower.Size = Vector3.new(ARM.Wide, ARM.Fore + 0.2, ARM.Wide) -- a little past the wrist and the elbow
	upper.Size = Vector3.new(ARM.Wide * 1.03, ARM.Upper + ELBOW + REST, ARM.Wide * 1.03) -- a hair wider: it lies over the forearm
	dress(model, hand)
	hand.Parent = parent -- outside the model with the shirt
	model.Parent = parent
	return setmetatable({
		_model = model,
		_hand = hand,
		_lower = lower,
		_upper = upper,
		_fromGrip = point(hand, "RightGripAttachment"):Inverse(),
		_wrist = point(hand, "RightWristRigAttachment"),
		_lowerWrist = CFrame.new(0, ARM.Fore / 2 + 0.06, 0),
		_dressAt = 0,
		_wristAt = CFrame.identity,
	}, HandRig)
end

export type HandRig = typeof(build(nil :: any, nil :: any))

-- nil if the place has no arm model.
function HandRig.new(parent: Instance): HandRig?
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild("Arm")
	if not source or not source:IsA("Model") or not source:FindFirstChild("RightHand") then
		return nil
	end
	return build(source, parent)
end

-- A limb from `from` to `to`: its Y runs along it, its X as near to `side` as that allows.
local function limb(from: Vector3, to: Vector3, side: Vector3): CFrame
	local up = (to - from).Unit
	local flat = side - up * side:Dot(up)
	return CFrame.fromMatrix(from, if flat.Magnitude > 0.01 then flat.Unit else up:Cross(Vector3.xAxis).Unit, up)
end

-- `grip`: where the handle is held, `shoulder`: where the arm comes from, `elbow`: which way it bends; all in the world.
function HandRig.Update(self: HandRig, grip: CFrame, shoulder: Vector3, elbow: Vector3?)
	local now = os.clock()
	if now >= self._dressAt then
		self._dressAt = now + 2
		dress(self._model, self._hand)
	end
	local hand = grip * self._fromGrip
	local wrist = (hand * self._wrist).Position
	local way = shoulder - wrist
	local far = math.clamp(way.Magnitude, 0.8, (ARM.Fore + ARM.Upper) * ARM.Bent)
	way = if way.Magnitude > 0.01 then way.Unit else Vector3.zAxis
	-- The corner of the triangle of wrist, elbow and shoulder.
	local along = math.clamp((ARM.Fore ^ 2 - ARM.Upper ^ 2 + far ^ 2) / (2 * far), -ARM.Fore, ARM.Fore)
	local out = math.sqrt(math.max(ARM.Fore ^ 2 - along ^ 2, 0))
	local bend = elbow or -Vector3.yAxis
	bend -= way * bend:Dot(way)
	local corner = wrist + way * along + (if bend.Magnitude > 0.01 then bend.Unit else Vector3.zero) * out
	local fore = limb(wrist, corner, hand.RightVector)
	self._hand.CFrame = hand
	self._wristAt = CFrame.fromMatrix(wrist, fore.RightVector, fore.UpVector)
	self._lower.CFrame = fore * self._lowerWrist
	self._upper.CFrame = limb(corner, wrist + way * far, fore.RightVector) * CFrame.new(0, self._upper.Size.Y / 2 - ELBOW, 0) * CFrame.Angles(math.pi, 0, 0)
end

-- An empty hand: `hand` is the hand itself, its fingers along -Y.
function HandRig.Reach(self: HandRig, hand: CFrame, shoulder: Vector3, elbow: Vector3?)
	self:Update(hand * self._fromGrip:Inverse(), shoulder, elbow)
end

-- Where the hand meets the arm, its Y towards the elbow, after Update.
function HandRig.GetWrist(self: HandRig): CFrame
	return self._wristAt
end

return HandRig
