--!strict
-- ClearIce: what a see-through ice structure (MeltConfig Field.Clear) is made of on the server: invisible blocks, one for
-- each run of cells along X that look alike. Players stand on them and tools hit them. They are also all a client needs to
-- know to draw the ice (ClearIceController): where a block is there is ice, and its attribute Look says how cracked
-- (MeltField.GetLook; left out for whole ice).

local MeltConfig = require(game:GetService("ReplicatedStorage").Shared.Config.MeltConfig)
local MeltField = require(script.Parent.MeltField)

local ClearIce = {}

local CELL = MeltConfig.Cell

function ClearIce.new(field: MeltField.MeltField, zoneFolder: Instance)
	local config = field.Config
	local model = Instance.new("Model")
	model.Name = "ClearIce"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- a client that knew only half of it would draw holes
	model.Parent = zoneFolder
	local rows: { [number]: { Part } } = {}
	field.OnRow = function(y: number, z: number)
		local key = z * config.CellsY + y
		for _, part in rows[key] or {} do
			part:Destroy()
		end
		local parts = {}
		local first, look = 0, 0
		for x = 0, config.CellsX do
			local now = if x < config.CellsX then field:GetLook(x, y, z) else 0
			if now ~= look then
				if look > 0 then
					local part = Instance.new("Part")
					part.Name = "Ice"
					part.Size = Vector3.new((x - first) * CELL, CELL, CELL)
					part.Position = field.Low + Vector3.new((first + x) / 2, y + 0.5, z + 0.5) * CELL
					part.Anchored = true
					part.CanTouch = false
					part.CastShadow = false
					part.Material = config.Look.Base
					part.Transparency = 1
					if look > 1 then
						part:SetAttribute("Look", look)
					end
					part.Parent = model
					table.insert(parts, part)
				end
				first, look = x, now
			end
		end
		rows[key] = if #parts > 0 then parts else nil :: any
	end
end

return ClearIce
