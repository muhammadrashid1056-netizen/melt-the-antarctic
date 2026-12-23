--!strict
-- Vehicles. A vehicle makes you faster and plows the soft SNOW blocks in front of it as you drive (design doc:
-- "vehicles plow snow and get you around faster, but they barely touch thick ice, so tools never become
-- pointless"). Plowed snow breaks and drops its shards like any block. Start values: tune in playtests.
-- The Snowplow's passenger seat and the Sleigh are not built yet.

export type Vehicle = {
	Id: string,
	DisplayName: string,
	Price: number, -- Meltwater to buy
	UnlockZone: number, -- zone that must be reached to buy it
	SpeedMultiplier: number, -- on the player's Move Speed while riding
	PlowWidth: number, -- studs: the lane it clears, centred on the vehicle
	PlowReach: number, -- studs in front of the vehicle that count
	IceMeltPerSecond: number?, -- share of an ice block's max HP melted per second of contact (heated steamroller only)
	Order: number,
	Color: Color3, -- placeholder model colour
}

local VehicleConfig = {}

VehicleConfig.ActionCooldown = 0.5 -- seconds between a player's ride and buy actions (server-checked)
VehicleConfig.PlowTick = 0.1 -- seconds between the server's plow checks
VehicleConfig.PlowMinSpeed = 3 -- studs per second: a parked vehicle plows nothing
VehicleConfig.PlowDamage = 1e9 -- snow is soft: any plow contact breaks it

VehicleConfig.Vehicles = {
	Bicycle = {
		Id = "Bicycle",
		DisplayName = "Bicycle",
		Price = 300, -- Zone 1 is played once: docs/balance/shore.py
		UnlockZone = 1,
		SpeedMultiplier = 1.6,
		PlowWidth = 5,
		PlowReach = 4,
		Order = 1,
		Color = Color3.fromRGB(220, 70, 60),
	},
	ATV = {
		Id = "ATV",
		DisplayName = "ATV",
		Price = 60000,
		UnlockZone = 2,
		SpeedMultiplier = 1.9,
		PlowWidth = 9,
		PlowReach = 5,
		Order = 2,
		Color = Color3.fromRGB(70, 150, 70),
	},
	Snowplow = {
		Id = "Snowplow",
		DisplayName = "Snowplow",
		Price = 3000000,
		UnlockZone = 3,
		SpeedMultiplier = 2.1,
		PlowWidth = 16,
		PlowReach = 6,
		Order = 3,
		Color = Color3.fromRGB(235, 170, 40),
	},
	Steamroller = {
		Id = "Steamroller",
		DisplayName = "Steamroller",
		Price = 250000000,
		UnlockZone = 4,
		SpeedMultiplier = 2.2,
		PlowWidth = 16,
		PlowReach = 6,
		IceMeltPerSecond = 0.6,
		Order = 4,
		Color = Color3.fromRGB(200, 90, 40),
	},
} :: { [string]: Vehicle }

function VehicleConfig.Get(vehicleId: string): Vehicle
	local vehicle = VehicleConfig.Vehicles[vehicleId]
	assert(vehicle, `VehicleConfig: no vehicle {vehicleId}`)
	return vehicle
end

-- Vehicles in shop order.
function VehicleConfig.GetOrdered(): { Vehicle }
	local list: { Vehicle } = {}
	for _, vehicle in VehicleConfig.Vehicles do
		table.insert(list, vehicle)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

return VehicleConfig
