--!strict
-- VehicleService: buying and riding vehicles (VehicleConfig), and plowing.
--
-- Remotes (both RemoteFunctions returning ok, message):
--   BuyVehicle(vehicleId)   spends Meltwater, needs the vehicle's unlock zone
--   RideVehicle(vehicleId)  mounts an owned vehicle; nil or "" gets off
-- Replicated as attributes on the Folder Player.VehicleData: Vehicle = id being ridden ("" = none), VehicleOwned_<id>.
--
-- Riding multiplies the player's speed (MovementService.SetVehicleMultiplier, server authoritative) and a loop
-- every VehicleConfig.PlowTick seconds breaks every SNOW block in the vehicle's lane through
-- IceService.DamageBlock, so plowed snow drops shards like any broken block. Ice blocks are untouched, except by a
-- vehicle with IceMeltPerSecond (the heated Steamroller), which wears ice down while you drive over it.
-- The vehicle model is a placeholder welded to the character; it goes away when the player gets off, dies or leaves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local VehicleConfig = require(ReplicatedStorage.Shared.Config.VehicleConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CurrencyService = require(script.Parent.CurrencyService)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local MovementService = require(script.Parent.MovementService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local VehicleService = {}

local riding: { [Player]: { Id: string, Model: Model } } = {}
local lastAction: { [Player]: number } = {}

-- A Player holds at most 1024 bytes of attributes in total, and the main attribute set is nearly full, so this
-- system keeps its replicated values on its own Folder under the Player.
local function vehicleInfo(player: Player): Folder
	local existing = player:FindFirstChild("VehicleData")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "VehicleData"
	folder.Parent = player
	return folder
end

local function readyData(player: Player): PlayerData?
	return if DataService.IsReady(player) then DataService.GetData(player) else nil
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if (lastAction[player] or 0) + VehicleConfig.ActionCooldown > now then
		return true
	end
	lastAction[player] = now
	return false
end

local function publish(player: Player, data: PlayerData)
	for id in VehicleConfig.Vehicles do
		vehicleInfo(player):SetAttribute("VehicleOwned_" .. id, data.Vehicles[id] == true)
	end
	local current = riding[player]
	vehicleInfo(player):SetAttribute("Vehicle", if current then current.Id else "")
end

local function dismount(player: Player)
	local current = riding[player]
	if not current then
		return
	end
	riding[player] = nil
	current.Model:Destroy()
	MovementService.SetVehicleMultiplier(player, 1)
	vehicleInfo(player):SetAttribute("Vehicle", "")
end

-- Placeholder model: two wheels, a frame and a front scoop, welded under the character's root part. The art pass
-- (milestone 8) replaces it. The character faces -Z.
local function buildModel(vehicle: VehicleConfig.Vehicle, root: BasePart): Model
	local model = Instance.new("Model")
	model.Name = vehicle.Id

	local function part(name: string, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Metal
		if shape then
			p.Shape = shape
		end
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = root.CFrame * offset
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
		return p
	end

	local dark = Color3.fromRGB(40, 40, 45)
	part("Frame", Vector3.new(0.3, 0.3, 3.6), CFrame.new(0, -1.6, 0), vehicle.Color)
	part("RearWheel", Vector3.new(0.3, 2.2, 2.2), CFrame.new(0, -1.9, 1.8), dark, Enum.PartType.Cylinder)
	part("FrontWheel", Vector3.new(0.3, 2.2, 2.2), CFrame.new(0, -1.9, -1.8), dark, Enum.PartType.Cylinder)
	local scoop = part("Scoop", Vector3.new(vehicle.PlowWidth, 0.4, 1.4), CFrame.new(0, -2.4, -3.4), Color3.fromRGB(200, 205, 215))
	scoop.Material = Enum.Material.SmoothPlastic
	return model
end

local function mount(player: Player, vehicle: VehicleConfig.Vehicle): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false
	end
	dismount(player)
	local model = buildModel(vehicle, root)
	model.Parent = character
	riding[player] = { Id = vehicle.Id, Model = model }
	MovementService.SetVehicleMultiplier(player, vehicle.SpeedMultiplier)
	vehicleInfo(player):SetAttribute("Vehicle", vehicle.Id)
	return true
end

local function onBuy(player: Player, vehicleId: unknown): (boolean, string?)
	if type(vehicleId) ~= "string" then
		return false, "Unknown vehicle"
	end
	local vehicle = VehicleConfig.Vehicles[vehicleId]
	if not vehicle then
		return false, "Unknown vehicle"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if data.Vehicles[vehicle.Id] then
		return false, "Already owned"
	end
	if ZoneAccessService.GetHighestZone(player) < vehicle.UnlockZone then
		return false, `Reach Zone {vehicle.UnlockZone} first`
	end
	if not CurrencyService.Spend(player, vehicle.Price) then
		return false, "Not enough Meltwater"
	end
	data.Vehicles[vehicle.Id] = true
	publish(player, data)
	task.spawn(DataService.SaveNow, player)
	return true, nil
end

local function onRide(player: Player, vehicleId: unknown): (boolean, string?)
	if vehicleId ~= nil and type(vehicleId) ~= "string" then
		return false, "Unknown vehicle"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if vehicleId == nil or vehicleId == "" then
		dismount(player)
		return true, nil
	end
	local vehicle = VehicleConfig.Vehicles[vehicleId]
	if not vehicle then
		return false, "Unknown vehicle"
	end
	if not data.Vehicles[vehicle.Id] then
		return false, "You don't own that vehicle"
	end
	if not mount(player, vehicle) then
		return false, "You can't ride right now"
	end
	return true, nil
end

-- Plowing ---------------------------------------------------------------------

local function plowTick()
	for player, ride in riding do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and player.Presence == Enum.PlayerPresence.Connected then
			local velocity = root.AssemblyLinearVelocity
			local flatSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			if flatSpeed >= VehicleConfig.PlowMinSpeed then
				local vehicle = VehicleConfig.Vehicles[ride.Id]
				local look = root.CFrame.LookVector
				local forward = Vector3.new(look.X, 0, look.Z)
				if forward.Magnitude > 0.01 then
					forward = forward.Unit
					local right = Vector3.new(-forward.Z, 0, forward.X)
					local position = root.Position
					for zoneId in ZoneConfig.Zones do
						local min, max = ZoneService.GetFieldBounds(zoneId)
						local margin = vehicle.PlowReach + vehicle.PlowWidth
						local near = position.X >= min.X - margin
							and position.X <= max.X + margin
							and position.Z >= min.Z - margin
							and position.Z <= max.Z + margin
						local field = ZoneService.GetField(zoneId)
						if near and vehicle.IceMeltPerSecond and field then
							-- An ice structure: a heated vehicle grinds a way through it.
							local share = vehicle.IceMeltPerSecond * VehicleConfig.PlowTick
							local lowest = if field.Config.Basin then -3 else -8 -- on a lake it must not dig up the ice it drives on
							IceService.RemoveFieldShare(player, zoneId, position, margin, function(spot: Vector3): number
								local offset = spot - position
								local ahead = offset.X * forward.X + offset.Z * forward.Z
								local side = math.abs(offset.X * right.X + offset.Z * right.Z)
								local inLane = offset.Y >= lowest and offset.Y <= 8 and ahead > -2 and ahead < vehicle.PlowReach + 2 and side < vehicle.PlowWidth / 2 + 1
								return if inLane then share else 0
							end)
						end
						local ice = if near and ZoneAccessService.IsUnlocked(player, zoneId) then ZoneService.GetIceFolder(zoneId) else nil
						if ice then
							for _, block in ice:GetChildren() do
								local isSnow = block:GetAttribute("Snow") == true
								if block:IsA("BasePart") and (isSnow or vehicle.IceMeltPerSecond) then
									local offset = block.Position - position
									local half = block.Size.X / 2
									if math.abs(offset.Y) <= 8 then
										local ahead = offset.X * forward.X + offset.Z * forward.Z
										local side = math.abs(offset.X * right.X + offset.Z * right.Z)
										if ahead > -half and ahead < vehicle.PlowReach + half and side < vehicle.PlowWidth / 2 + half then
											if isSnow then
												IceService.DamageBlock(player, block, VehicleConfig.PlowDamage)
											else
												local maxHp = (block:GetAttribute("MaxHp") :: number?) or 0
												IceService.DamageBlock(player, block, maxHp * (vehicle.IceMeltPerSecond :: number) * VehicleConfig.PlowTick)
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

-- Public API ----------------------------------------------------------------

-- The id of the vehicle the player is riding, or nil.
function VehicleService.GetRiding(player: Player): string?
	local current = riding[player]
	return if current then current.Id else nil
end

function VehicleService.Start()
	Remotes.Function("BuyVehicle").OnServerInvoke = onBuy
	Remotes.Function("RideVehicle").OnServerInvoke = onRide

	DataService.OnPlayerReady(function(player, data)
		-- An old or edited save: keep only vehicles that exist.
		for id in data.Vehicles do
			if not VehicleConfig.Vehicles[id] then
				data.Vehicles[id] = nil
			end
		end
		publish(player, data)
		player.CharacterRemoving:Connect(function()
			dismount(player)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		riding[player] = nil
		lastAction[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(VehicleConfig.PlowTick)
			plowTick()
		end
	end)
end

return VehicleService
