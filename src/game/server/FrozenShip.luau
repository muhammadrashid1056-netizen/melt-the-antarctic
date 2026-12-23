--!strict
-- FrozenShip: the ship stuck in the top of a zone's ice structure (FinaleConfig.Ships). When enough of the ice under it is
-- gone, or the finale starts, it crashes down and stays as a landmark. Clients draw the frozen and falling ship
-- (FrozenShipController, from the zone folder's attribute ShipFallAt); the solid one is placed here when it has landed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltField = require(script.Parent.MeltField)
local ZoneService = require(script.Parent.Services.ZoneService)

local FrozenShip = {}

local watched: { [number]: boolean } = {}

-- Nobody ends up inside the hull: players under it are set down beside it.
local function clearPlayers(ship: Model)
	local cframe, size = ship:GetBoundingBox()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local at = cframe:PointToObjectSpace(root.Position)
			if math.abs(at.X) < size.X / 2 + 2 and math.abs(at.Z) < size.Z / 2 + 2 then
				local side = cframe:PointToWorldSpace(Vector3.new(if at.X < 0 then -size.X / 2 - 5 else size.X / 2 + 5, 0, at.Z))
				character:PivotTo(CFrame.new(side.X, 5, side.Z) * root.CFrame.Rotation)
			end
		end
	end
end

function FrozenShip.Fall(zoneId: number)
	local spec = FinaleConfig.Ships[zoneId]
	local folder = ZoneService.GetZoneFolder(zoneId)
	local template = ReplicatedStorage:FindFirstChild("FrozenShip")
	if not spec or not folder or folder:GetAttribute("ShipFallAt") or not template or not template:IsA("Model") then
		return
	end
	if not watched[zoneId] then
		watched[zoneId] = true
		folder:GetAttributeChangedSignal("ShipFallAt"):Connect(function()
			local landed = folder:FindFirstChild("LandedShip")
			if folder:GetAttribute("ShipFallAt") == nil and landed then
				landed:Destroy() -- frozen again
			end
		end)
	end
	local at = workspace:GetServerTimeNow()
	folder:SetAttribute("ShipFallAt", at)
	task.delay(spec.FallSeconds, function()
		if folder:GetAttribute("ShipFallAt") ~= at then
			return
		end
		local ship = template:Clone()
		ship.Name = "LandedShip"
		ship:PivotTo(spec.Landed)
		clearPlayers(ship)
		ship.Parent = folder
	end)
end

-- Call now and then: falls when the ice under it has mostly gone.
function FrozenShip.Check(zoneId: number, field: MeltField.MeltField)
	local spec = FinaleConfig.Ships[zoneId]
	if spec and field:GetShareLeft(spec.HeldLow, spec.HeldHigh) < spec.FallShare then
		FrozenShip.Fall(zoneId)
	end
end

return FrozenShip
