--!strict
-- ToolPicture: draws a weapon into a ViewportFrame, as large as fits (the weapon bar, the item card of a story scene).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ToolConfig = require(Shared.Config.ToolConfig)
local WeaponBarConfig = require(Shared.Config.WeaponBarConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ToolModels = require(Shared.Util.ToolModels)

local ToolPicture = {}

-- The Star Heart has no model to hold: a glass ball with its swirls.
local function buildOrb(form: number): Model
	local look = WeaponLookConfig.Get("SolarLens", form, Color3.new(1, 1, 1))
	local model = Instance.new("Model")
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one
	ball.Material = Enum.Material.SmoothPlastic
	ball.Color = look.Color:Lerp(Color3.new(0, 0, 0), 0.45)
	ball.Parent = model
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	for index, name in { "OrbStrands", "OrbTendril", "OrbStrands" } do
		local source = folder and folder:FindFirstChild(name)
		if source and source:IsA("MeshPart") then
			local swirl = source:Clone()
			swirl.Size *= 1.04 / math.max(swirl.Size.X, swirl.Size.Y, swirl.Size.Z)
			swirl.CFrame = CFrame.Angles(index * 1.4, index * 2.1, 0.4)
			swirl.Material = Enum.Material.Neon
			swirl.Color = look.Color:Lerp(look.Core, 0.3 * index - 0.1)
			swirl.Transparency = 0
			swirl.Parent = model
		end
	end
	model.PrimaryPart = ball
	return model
end

function ToolPicture.Draw(picture: ViewportFrame, toolId: string, form: number)
	picture:ClearAllChildren()
	local tool = ToolConfig.Get(toolId)
	local model = if tool.Worn then ToolModels.BuildRing(form) elseif tool.Comet then buildOrb(form) else ToolModels.Build(toolId, form)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			if part.Material == Enum.Material.Neon then
				part.Material = Enum.Material.SmoothPlastic -- neon shows as plain white in a picture
			end
		end
	end
	model.Parent = picture
	local camera = Instance.new("Camera")
	camera.FieldOfView = WeaponBarConfig.FieldOfView
	local frame = CFrame.lookAt(Vector3.zero, -WeaponBarConfig.View)
	if not WeaponBarConfig.Upright[toolId] then
		frame *= CFrame.Angles(0, 0, math.rad(WeaponBarConfig.Roll))
	end
	-- As large as fits, whatever its shape: seen from the camera.
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local at = frame:ToObjectSpace(part.CFrame)
			local half = part.Size / 2
			local reach = at.RightVector:Abs() * half.X + at.UpVector:Abs() * half.Y + at.LookVector:Abs() * half.Z
			low, high = low:Min(at.Position - reach), high:Max(at.Position + reach)
		end
	end
	local middle, size = (low + high) / 2, high - low
	local far = math.max(size.X, size.Y) / WeaponBarConfig.Fill / 2 / math.tan(math.rad(WeaponBarConfig.FieldOfView / 2)) + size.Z / 2
	camera.CFrame = frame * CFrame.new(middle + Vector3.new(0, 0, far))
	camera.Parent = picture
	picture.CurrentCamera = camera
end

return ToolPicture
