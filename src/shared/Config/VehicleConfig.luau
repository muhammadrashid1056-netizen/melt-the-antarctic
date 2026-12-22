--!strict
-- Vehicles. A vehicle makes you faster and plows the soft SNOW blocks in front of it as you drive (design doc:
-- "vehicles plow snow and get you around faster, but they barely touch thick ice, so tools never become
-- pointless"). Plowed snow breaks and drops its shards like any block. Start values: tune in playtests.
-- Only the Bicycle exists so far; the ATV, Snowplow and Steamroller follow in this milestone.

export type Vehicle = {
	Id: string,
	DisplayName: string,
	Price: number, -- Meltwater to buy
	UnlockZone: number, -- zone that must be reached to buy it
	SpeedMultiplier: number, -- on the player's Move Speed while riding
	PlowWidth: number, -- studs: the lane it clears, centred on the vehicle
	PlowReach: number, -- studs in front of the vehicle that count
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
		Price = 1200,
		UnlockZone = 1,
		SpeedMultiplier = 1.6,
		PlowWidth = 5,
		PlowReach = 4,
		Order = 1,
		Color = Color3.fromRGB(220, 70, 60),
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
