--!strict
-- VipService (Lobby): knows who owns the VIP pass and builds the VIP lounge.
-- The pass is account-wide, so the Lobby checks it itself with MarketplaceService and sets the player attribute
-- Pass_VIP (the same attribute the Game place sets). With PassId 0 (not created yet) nobody is VIP, but the attribute
-- may be set by hand in Studio to test. VIP characters are put in a collision group that passes through the lounge door.

local MarketplaceService = game:GetService("MarketplaceService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LoungeConfig = require(ReplicatedStorage.Shared.Config.LoungeConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)

local VipService = {}

local ATTRIBUTE = MonetizationConfig.PassAttributePrefix .. "VIP"

local function isVip(player: Player): boolean
	return player:GetAttribute(ATTRIBUTE) == true
end

local function applyGroup(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local group = if isVip(player) then LoungeConfig.VipGroup else "Default"
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = group
		end
	end
end

local function wall(parent: Instance, name: string, size: Vector3, position: Vector3)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = LoungeConfig.WallColor
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
end

local function build()
	local center, size = LoungeConfig.Center, LoungeConfig.Size
	local thick, doorWidth = LoungeConfig.WallThickness, LoungeConfig.DoorWidth
	local folder = Instance.new("Folder")
	folder.Name = "VipLounge"

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(size.X, 1, size.Z)
	floor.Position = center + Vector3.new(0, 0.5, 0)
	floor.Color = LoungeConfig.FloorColor
	floor.Material = Enum.Material.Marble
	floor.Parent = folder

	local wallY = center.Y + size.Y / 2 + 1
	wall(folder, "Back", Vector3.new(size.X, size.Y, thick), Vector3.new(center.X, wallY, center.Z - size.Z / 2))
	wall(folder, "Left", Vector3.new(thick, size.Y, size.Z), Vector3.new(center.X - size.X / 2, wallY, center.Z))
	wall(folder, "Right", Vector3.new(thick, size.Y, size.Z), Vector3.new(center.X + size.X / 2, wallY, center.Z))
	-- Front wall (towards the spawn) with a doorway in the middle.
	local sideWidth = (size.X - doorWidth) / 2
	local frontZ = center.Z + size.Z / 2
	wall(folder, "FrontLeft", Vector3.new(sideWidth, size.Y, thick), Vector3.new(center.X - doorWidth / 2 - sideWidth / 2, wallY, frontZ))
	wall(folder, "FrontRight", Vector3.new(sideWidth, size.Y, thick), Vector3.new(center.X + doorWidth / 2 + sideWidth / 2, wallY, frontZ))
	wall(folder, "Lintel", Vector3.new(doorWidth, size.Y - 9, thick), Vector3.new(center.X, center.Y + 9 + (size.Y - 9) / 2 + 1, frontZ))

	local door = Instance.new("Part")
	door.Name = "Door"
	door.Anchored = true
	door.Size = Vector3.new(doorWidth, 9, 1)
	door.Position = Vector3.new(center.X, center.Y + 5.5, frontZ)
	door.Color = LoungeConfig.DoorColor
	door.Material = Enum.Material.Glass
	door.Transparency = 0.5
	door.CollisionGroup = LoungeConfig.DoorGroup
	door.Parent = folder

	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.CanCollide = false
	sign.Size = Vector3.new(doorWidth, 3, 0.4)
	sign.Position = Vector3.new(center.X, center.Y + 12, frontZ + thick / 2 + 0.3)
	sign.Color = Color3.fromRGB(30, 30, 40)
	sign.Parent = folder
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = LoungeConfig.SignText
	label.TextColor3 = LoungeConfig.DoorColor
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui

	folder.Parent = workspace
end

function VipService.IsVip(player: Player): boolean
	return isVip(player)
end

function VipService.Start()
	PhysicsService:RegisterCollisionGroup(LoungeConfig.VipGroup)
	PhysicsService:RegisterCollisionGroup(LoungeConfig.DoorGroup)
	PhysicsService:CollisionGroupSetCollidable(LoungeConfig.VipGroup, LoungeConfig.DoorGroup, false)
	build()

	local function watch(player: Player)
		player:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
			applyGroup(player)
		end)
		player.CharacterAdded:Connect(function(character)
			-- Parts can arrive after the character spawns (accessories), so tag new ones as well.
			task.defer(applyGroup, player)
			character.DescendantAdded:Connect(function(part)
				if part:IsA("BasePart") and isVip(player) then
					part.CollisionGroup = LoungeConfig.VipGroup
				end
			end)
		end)
		local passId = MonetizationConfig.Passes.VIP.PassId
		if passId ~= 0 then
			task.spawn(function()
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
				end)
				if ok and owns == true and player.Parent == Players then
					player:SetAttribute(ATTRIBUTE, true)
				end
			end)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return VipService
