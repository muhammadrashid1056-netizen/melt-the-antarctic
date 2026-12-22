--!strict
-- VehicleController: one button per vehicle in a row under the Backpack panel (the Grenade button is the fifth in the row) (placeholder looks; the art
-- pass is milestone 8; the shop gets a Vehicles tab then).
--   Not owned: "<Name> <price>" buys it (the server checks the zone, the price and the Meltwater).
--   Owned: "Ride <Name>" mounts it, "Get off" dismounts.
-- Reads the player attributes VehicleOwned_<id>, Vehicle (the id being ridden), HighestZone and Meltwater.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VehicleConfig = require(ReplicatedStorage.Shared.Config.VehicleConfig)
local Format = require(ReplicatedStorage.Shared.Util.Format)
local NotificationController = require(script.Parent.NotificationController)

local HudLayout = require(script.Parent.HudLayout)

local VehicleController = {}

local player = Players.LocalPlayer

local BUY_COLOR = Color3.fromRGB(60, 170, 100)
local RIDE_COLOR = Color3.fromRGB(70, 130, 220)
local OFF_COLOR = Color3.fromRGB(200, 120, 50)
local LOCKED_COLOR = Color3.fromRGB(80, 90, 105)

-- Vehicle values live on the Folder Player.VehicleData (the Player's own attribute budget is nearly full).
local function vehicleAttribute(name: string): any
	local folder = player:FindFirstChild("VehicleData")
	return if folder then folder:GetAttribute(name) else nil
end

function VehicleController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Vehicles"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1
	gui.Parent = player:WaitForChild("PlayerGui")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local buyRemote = remotes:WaitForChild("BuyVehicle") :: RemoteFunction
	local rideRemote = remotes:WaitForChild("RideVehicle") :: RemoteFunction

	local busy = false
	local refreshers: { () -> () } = {}

	for index, vehicle in VehicleConfig.GetOrdered() do
		local button = Instance.new("TextButton")
		button.Name = "Vehicle_" .. vehicle.Id
		HudLayout.PlaceLeft(button, 12 + 70 * (index - 1), HudLayout.VehicleRowY)
		button.Size = UDim2.fromOffset(66, 44)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 11
		button.TextWrapped = true
		button.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = button

		local function refresh()
			local owned = vehicleAttribute("VehicleOwned_" .. vehicle.Id) == true
			local riding = vehicleAttribute("Vehicle") == vehicle.Id
			local highest = (player:GetAttribute("HighestZone") :: number?) or 1
			if riding then
				button.Text = "Get off"
				button.BackgroundColor3 = OFF_COLOR
			elseif owned then
				button.Text = `Ride {vehicle.DisplayName}`
				button.BackgroundColor3 = RIDE_COLOR
			elseif highest < vehicle.UnlockZone then
				button.Text = `{vehicle.DisplayName}\nZone {vehicle.UnlockZone}`
				button.BackgroundColor3 = LOCKED_COLOR
			else
				button.Text = `{vehicle.DisplayName}\n{Format.Short(vehicle.Price)}`
				local meltwater = (player:GetAttribute("Meltwater") :: number?) or 0
				button.BackgroundColor3 = if meltwater >= vehicle.Price then BUY_COLOR else LOCKED_COLOR
			end
		end
		table.insert(refreshers, refresh)

		button.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			task.spawn(function()
				local owned = vehicleAttribute("VehicleOwned_" .. vehicle.Id) == true
				local riding = vehicleAttribute("Vehicle") == vehicle.Id
				local ok, why
				if riding then
					ok, why = rideRemote:InvokeServer("")
				elseif owned then
					ok, why = rideRemote:InvokeServer(vehicle.Id)
				else
					ok, why = buyRemote:InvokeServer(vehicle.Id)
					if ok then
						NotificationController.Show(`You bought the {vehicle.DisplayName}!`)
					end
				end
				if not ok and type(why) == "string" then
					NotificationController.Show(why)
				end
				busy = false
			end)
		end)
	end

	local function refreshAll()
		for _, refresh in refreshers do
			refresh()
		end
	end
	player.AttributeChanged:Connect(refreshAll)
	local function watchData(folder: Instance)
		folder.AttributeChanged:Connect(refreshAll)
	end
	local existing = player:FindFirstChild("VehicleData")
	if existing then
		watchData(existing)
	end
	player.ChildAdded:Connect(function(child)
		if child.Name == "VehicleData" then
			watchData(child)
			refreshAll()
		end
	end)
	refreshAll()
end

return VehicleController
