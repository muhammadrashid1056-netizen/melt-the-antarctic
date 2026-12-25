--!strict
-- BeastBodies: what players bump into where a giant of Zone 1 stands in its ice (BeastConfig). The animals themselves are
-- drawn by each client (BeastController). Gone as soon as the animal is free: from then on it only passes by.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)

local BeastBodies = {}

local bodies: { [string]: Model } = {}

function BeastBodies.Release(beast: BeastConfig.Beast)
	local old = bodies[beast.Name]
	if old then
		old:Destroy()
		bodies[beast.Name] = nil
	end
end

function BeastBodies.Freeze(folder: Instance)
	for _, beast in BeastConfig.Beasts do
		BeastBodies.Release(beast)
		local model = Instance.new("Model")
		model.Name = `{beast.Name}Body`
		for _, capsule in BeastConfig.PlaceBody(beast) do
			local way = capsule.To - capsule.From
			local part = Instance.new("Part")
			part.Size = Vector3.new(capsule.Radius * 1.7, capsule.Radius * 1.7, way.Magnitude + capsule.Radius * 1.4)
			part.CFrame = CFrame.lookAt((capsule.From + capsule.To) / 2, capsule.To, if math.abs(way.Unit.Y) > 0.9 then beast.Frozen.LookVector else Vector3.yAxis)
			part.Transparency = 1
			part.Anchored = true
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Parent = model
		end
		model.Parent = folder
		bodies[beast.Name] = model
	end
end

return BeastBodies
