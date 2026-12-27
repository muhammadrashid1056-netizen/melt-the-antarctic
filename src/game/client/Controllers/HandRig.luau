--!strict
-- HandRig: the arm in first person: the plain blocky Roblox arm (ReplicatedStorage.WeaponModels.Arm), in the skin colour of
-- the player's avatar and with its shirt. The hand itself stays bare, so that it stands out from the sleeve. The hand follows the tool; the forearm always runs back to the shoulder.
-- A helper module of ViewmodelController; it is not started by Main.client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandRig = {}
HandRig.__index = HandRig

local player = Players.LocalPlayer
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
		_lowerWrist = point(lower, "RightWristRigAttachment"):Inverse(),
		_lowerElbow = point(lower, "RightElbowRigAttachment"),
		_upperSize = upper.Size,
		_dressAt = 0,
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

-- `grip`: where the handle is held, `shoulder`: where the arm comes from, both in the world.
function HandRig.Update(self: HandRig, grip: CFrame, shoulder: Vector3)
	local now = os.clock()
	if now >= self._dressAt then
		self._dressAt = now + 2
		dress(self._model, self._hand)
	end
	local hand = grip * self._fromGrip
	local wrist = hand * self._wrist
	-- The forearm: its Y runs up to the shoulder, turned with the hand as far as that allows.
	local up = (shoulder - wrist.Position).Unit
	local side = hand.RightVector
	side = (side - up * side:Dot(up)).Unit
	local forearm = CFrame.fromMatrix(wrist.Position, side, up)
	local lower = forearm * self._lowerWrist
	self._hand.CFrame = hand
	self._lower.CFrame = lower
	-- A hand that is held far out needs a longer sleeve, or you would see where the arm ends.
	local elbow = (lower * self._lowerElbow).Position
	local long = math.max(self._upperSize.Y, (shoulder - elbow):Dot(up) + 0.6)
	self._upper.Size = Vector3.new(self._upperSize.X, long, self._upperSize.Z)
	self._upper.CFrame = CFrame.fromMatrix(elbow + up * (long / 2 - 0.08), side, up)
end

return HandRig
