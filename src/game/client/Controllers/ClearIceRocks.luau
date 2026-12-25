--!strict
-- ClearIceRocks: see-through ice for when ClearIceMesh can't be made (the experience's setting "Allow Mesh / Image APIs"
-- is off). A thin shell of ice rocks: one faceted rock, turned at random, for every cell of ice that touches the air.
-- They are of glass, and Roblox draws no glass behind glass, so however many there are you look through one layer only.
-- The rocks are ReplicatedStorage.IceRocks, saved with the place. Used just like ClearIceMesh.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ClearIceMesh = require(script.Parent.ClearIceMesh)

local ClearIceRocks = {}
ClearIceRocks.__index = ClearIceRocks

local CELL = MeltConfig.Cell
local OUT = { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis }

local function build(cells: ClearIceMesh.Cells, isHidden: (Vector3) -> boolean, templates: { MeshPart }, folder: Folder)
	return setmetatable({
		Part = folder,
		_cells = cells,
		_isHidden = isHidden, -- true for a spot nobody can see, inside the animal
		_templates = templates,
		_looks = {} :: { [Vector3]: number },
		_dirty = {} :: { [Vector3]: boolean },
		_rocks = {} :: { [Vector3]: MeshPart },
	}, ClearIceRocks)
end

export type ClearIceRocks = typeof(build((nil :: any) :: ClearIceMesh.Cells, (nil :: any) :: (Vector3) -> boolean, {}, (nil :: any) :: Folder))

function ClearIceRocks.new(cells: ClearIceMesh.Cells, isHidden: (Vector3) -> boolean): ClearIceRocks
	local templates = {}
	for _, rock in ReplicatedStorage:WaitForChild("IceRocks"):GetChildren() do
		if rock:IsA("MeshPart") then
			table.insert(templates, rock)
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClearIceRocks"
	return build(cells, isHidden, templates, folder)
end

function ClearIceRocks.Set(self: ClearIceRocks, x: number, y: number, z: number, look: number)
	local cell = Vector3.new(x, y, z)
	local now = if look > 0 then look else nil
	if self._looks[cell] == now then
		return
	end
	self._looks[cell] = now :: any
	self._dirty[cell] = true
	for _, out in OUT do
		self._dirty[cell + out] = true
	end
end

local function touchesAir(self: ClearIceRocks, cell: Vector3): boolean
	for _, out in OUT do
		local near = cell + out
		if near.Y >= 0 and not self._looks[near] and not self._isHidden(self._cells.Low + (cell + Vector3.one / 2 + out / 2) * CELL) then
			return true
		end
	end
	return false
end

-- Puts right what changed. Stops after `seconds`; returns true when all of it is done.
function ClearIceRocks.Update(self: ClearIceRocks, seconds: number): boolean
	local config = MeltConfig.ClearIce
	local stopAt = os.clock() + seconds
	local count = 0
	for cell in self._dirty do
		count += 1
		if count % 16 == 0 and os.clock() > stopAt then
			break
		end
		self._dirty[cell] = nil
		local look = self._looks[cell]
		local rock = self._rocks[cell]
		if not look or not touchesAir(self, cell) then
			if rock then
				rock:Destroy()
				self._rocks[cell] = nil
			end
			continue
		end
		if not rock then
			local random = Random.new((cell.X * 73 + cell.Y * 179 + cell.Z * 283) % 100003)
			rock = self._templates[random:NextInteger(1, #self._templates)]:Clone()
			local askew = random:NextUnitVector() * config.Jitter
			rock.CFrame = CFrame.new(self._cells.Low + (cell + Vector3.one / 2) * CELL + askew)
				* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
			rock.Size = Vector3.one * CELL * random:NextNumber(config.RockSize.Min, config.RockSize.Max)
			rock.Transparency = config.RockTransparency
			rock.Parent = self.Part
			self._rocks[cell] = rock
		end
		local cracked = (look - 1) / (MeltConfig.CrackSteps - 1)
		rock.Color = config.RockLow:Lerp(config.RockHigh, math.clamp(cell.Y / self._cells.Y, 0, 1)):Lerp(config.Cracked, cracked * 0.85)
	end
	return next(self._dirty) == nil
end

return ClearIceRocks
