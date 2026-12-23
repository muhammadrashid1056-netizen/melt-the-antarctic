--!strict
-- MeltField: one zone's snow and ice as terrain (server only). It holds the true amounts; Terrain is only the picture
-- of them, written in batches by Flush. It knows nothing about players: IceService checks hits and pays for them.
--
-- Each column of cells is either snow (a depth in studs) or ice (a fill of 0 to 1 per cell). Every remove function
-- returns the HP taken from each, so payouts and percent always match what really went.
--
-- Roblox draws a full cell's surface half a cell above its top. The map's ground is therefore half-filled cells just
-- below the field (surface at Corner.Y), and snow is drawn from that layer up: its surface is exactly at its depth and
-- it thins out smoothly onto the ground, which gets its own material back once a column is bare.

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)

local CELL = MeltConfig.Cell
local AIR = 0 -- terrain material slots: 0 is always air
local SURFACES = MeltConfig.Surfaces

export type Removed = { Snow: number, Ice: number, Position: Vector3 } -- HP, and the middle of what went
type Target = { IsIce: boolean, Index: number, X: number, Z: number, Weight: number, Hp: number }

local MeltField = {}
MeltField.__index = MeltField

local function build(config: MeltConfig.Field)
	local columns = config.CellsX * config.CellsZ
	local cells = columns * config.CellsY
	local self = setmetatable({
		Config = config,
		Low = config.Corner,
		High = config.Corner + Vector3.new(config.CellsX, config.CellsY, config.CellsZ) * CELL,
		HpTotal = 0,
		HpLeft = 0,
		CellsLeft = 0, -- snow columns and ice cells that still hold something
		_depths = buffer.create(columns * 4),
		_startDepths = buffer.create(columns * 4),
		_ice = buffer.create(cells * 4),
		_startIce = buffer.create(cells * 4),
		_isIce = {} :: { [number]: boolean }, -- by column
		_ground = {} :: { number }, -- by column: the slot of what lies under the snow (0, air, on a flat part)
		_wetGround = {} :: { [number]: number }, -- the same when wet
		_wet = {} :: { [number]: boolean }, -- by column: just uncovered
		_drying = {} :: { { X: number, Z: number, At: number } }, -- wet columns, oldest first
		_snowHp = 0, -- HP of one stud of depth in one column
		_iceHp = 0, -- HP of one full cell
		_queue = {} :: { number },
		_queued = {} :: { [number]: boolean },
	}, MeltField)
	return self
end

export type MeltField = typeof(build((nil :: any) :: MeltConfig.Field))

local function column(self: MeltField, x: number, z: number): number
	return z * self.Config.CellsX + x
end

local function cell(self: MeltField, x: number, y: number, z: number): number
	return (z * self.Config.CellsY + y) * self.Config.CellsX + x
end

local function markDirty(self: MeltField, x: number, z: number)
	local size = MeltConfig.ChunkCells
	local key = (z // size) * 1000 + x // size
	if not self._queued[key] then
		self._queued[key] = true
		table.insert(self._queue, key)
	end
end

-- The look of snow, ice and wet ground: gives each its own terrain material slot.
local surfacesReady = false
local function setUpSurfaces()
	if surfacesReady then
		return
	end
	surfacesReady = true
	local function set(surface: MeltConfig.Surface)
		local variant = MaterialService:FindFirstChild(surface.Variant, true)
		local usable = surface.Variant ~= "" and variant ~= nil and variant:IsA("MaterialVariant") and variant.BaseMaterial == surface.Base
		workspace.Terrain:SetMaterialSlot(surface.Slot, surface.Base, if usable then surface.Variant else "", surface.Color)
	end
	for _, surface in SURFACES do
		set(surface)
	end
	for _, surface in MeltConfig.WetGround do
		set(surface)
	end
end

local function markWet(self: MeltField, index: number, x: number, z: number)
	if self._ground[index] ~= AIR and not self._wet[index] then
		self._wet[index] = true
		table.insert(self._drying, { X = x, Z = z, At = os.clock() + MeltConfig.WetSeconds })
	end
end

-- The untouched field, always the same for a zone.
function MeltField.new(config: MeltConfig.Field): MeltField
	setUpSurfaces()
	local self = build(config)
	local snowStuds, iceCells = 0, 0
	for z = 0, config.CellsZ - 1 do
		for x = 0, config.CellsX - 1 do
			local index = column(self, x, z)
			for _, mound in config.Mounds do
				local dx = (x + 0.5 - mound.X) / mound.Radius
				local dz = (z + 0.5 - mound.Z) / mound.Radius
				local flat = dx * dx + dz * dz
				if flat < 1 then
					self._isIce[index] = true
					local height = mound.Height * math.sqrt(1 - flat) + math.noise(x / 2.3, z / 2.3, 1.7) * 0.6
					for y = 0, config.CellsY - 1 do
						local fill = math.clamp(math.max(height, 0.6) - y, 0, 1)
						if fill < MeltConfig.IceSnapFill then
							fill = 0
						end
						local at = cell(self, x, y, z) * 4
						-- Domes may overlap: keep the taller one.
						if fill > buffer.readf32(self._startIce, at) then
							iceCells += fill - buffer.readf32(self._startIce, at)
							buffer.writef32(self._startIce, at, fill)
						end
					end
				end
			end
			if not self._isIce[index] then
				local wave = math.clamp(math.noise(x / 7, z / 7, 3.7) + 0.5, 0, 1)
				local depth = config.SnowMinDepth + (config.SnowMaxDepth - config.SnowMinDepth) * wave
				local edge = math.min(x, z, config.CellsX - 1 - x, config.CellsZ - 1 - z) + 1
				depth = math.max(depth * math.min(edge / (config.EdgeCells + 1), 1), 1)
				buffer.writef32(self._startDepths, index * 4, depth)
				snowStuds += depth
			end
		end
	end
	local below = Region3.new(self.Low - Vector3.new(0, CELL, 0), Vector3.new(self.High.X, self.Low.Y, self.High.Z))
	local ground = workspace.Terrain:ReadVoxelChannels(below, CELL, { "SolidMaterial", "SolidMaterialIndex" }) :: any
	for z = 0, config.CellsZ - 1 do
		for x = 0, config.CellsX - 1 do
			local index = column(self, x, z)
			local slot = ground.SolidMaterialIndex[x + 1][1][z + 1]
			self._ground[index] = slot
			self._wetGround[index] = slot
			for _, wet in MeltConfig.WetGround do
				if wet.Base == ground.SolidMaterial[x + 1][1][z + 1] then
					self._wetGround[index] = wet.Slot
				end
			end
		end
	end
	self._snowHp = 1 / math.max(snowStuds, 1e-6) -- scaled to HP in Refill
	self._iceHp = 1 / math.max(iceCells, 1e-6)
	return self
end

-- Fills the whole field again. hpScale is 1 for a solo player, more for a party.
function MeltField.Refill(self: MeltField, hpScale: number)
	local config = self.Config
	local oldTotal = self.HpTotal
	local iceShare = if #config.Mounds > 0 then config.IceHpShare else 0
	local total = config.Hp * hpScale
	-- _snowHp and _iceHp are 1 / (all snow or all ice) times the HP held by that material.
	if oldTotal == 0 then
		self._snowHp *= total * (1 - iceShare)
		self._iceHp *= total * iceShare
	else
		self._snowHp *= total / oldTotal
		self._iceHp *= total / oldTotal
	end
	buffer.copy(self._depths, 0, self._startDepths)
	buffer.copy(self._ice, 0, self._startIce)
	table.clear(self._wet)
	table.clear(self._drying)
	self.HpTotal, self.HpLeft, self.CellsLeft = total, total, 0
	for z = 0, config.CellsZ - 1 do
		for x = 0, config.CellsX - 1 do
			markDirty(self, x, z)
			if buffer.readf32(self._depths, column(self, x, z) * 4) > 0 then
				self.CellsLeft += 1
			end
			for y = 0, config.CellsY - 1 do
				if buffer.readf32(self._ice, cell(self, x, y, z) * 4) > 0 then
					self.CellsLeft += 1
				end
			end
		end
	end
end

local function writeChunk(self: MeltField, chunkX: number, chunkZ: number)
	local config = self.Config
	local size = MeltConfig.ChunkCells
	local x0, z0 = chunkX * size, chunkZ * size
	local countX = math.min(size, config.CellsX - x0)
	local countZ = math.min(size, config.CellsZ - z0)
	local materials, fills = table.create(countX), table.create(countX)
	for x = 1, countX do
		-- Layer 1 is the ground just below the field, layer 2 the field's lowest cells.
		local materialsX, fillsX = table.create(config.CellsY + 1), table.create(config.CellsY + 1)
		for y = 1, config.CellsY + 1 do
			local materialsY, fillsY = table.create(countZ), table.create(countZ)
			for z = 1, countZ do
				local cx, cz = x0 + x - 1, z0 + z - 1
				local index = column(self, cx, cz)
				local ground = if self._wet[index] then self._wetGround[index] else self._ground[index]
				local depth = if self._isIce[index] then 0 else buffer.readf32(self._depths, index * 4)
				local material, fill
				if self._isIce[index] and y > 1 then
					local at = cell(self, cx, y - 2, cz) * 4
					fill = buffer.readf32(self._ice, at)
					local cracked = fill < buffer.readf32(self._startIce, at) * MeltConfig.CrackAt
					material = if cracked then SURFACES.CrackedIce.Slot else SURFACES.Ice.Slot
				elseif ground == AIR then
					fill = if y > 1 then math.clamp(depth / CELL - (y - 2), 0, 1) else 0
					material = SURFACES.Snow.Slot
				else
					fill = math.clamp(depth / CELL + 0.5 - (y - 1), 0, 1)
					material = if depth > 0 then SURFACES.Snow.Slot else ground
				end
				materialsY[z] = if fill > 0 then material else AIR
				fillsY[z] = fill
			end
			materialsX[y], fillsX[y] = materialsY, fillsY
		end
		materials[x], fills[x] = materialsX, fillsX
	end
	local low = self.Low + Vector3.new(x0, 0, z0) * CELL
	local high = low + Vector3.new(countX, config.CellsY, countZ) * CELL
	workspace.Terrain:WriteVoxelChannels(Region3.new(low - Vector3.new(0, CELL, 0), high), CELL, { SolidMaterialIndex = materials, SolidOccupancy = fills } :: any)
end

-- Writes waiting changes to the terrain, oldest first, up to the cap. Returns how many chunks still wait.
function MeltField.Flush(self: MeltField): number
	local dry = 0
	for _, spot in self._drying do
		if spot.At > os.clock() then
			break
		end
		dry += 1
		self._wet[column(self, spot.X, spot.Z)] = nil
		markDirty(self, spot.X, spot.Z)
	end
	if dry > 0 then
		self._drying = table.move(self._drying, dry + 1, #self._drying, 1, {})
	end
	local count = math.min(#self._queue, MeltConfig.MaxChunksPerFlush)
	if count == 0 then
		return 0
	end
	local waiting = self._queue
	self._queue = table.move(waiting, count + 1, #waiting, 1, {})
	for index = 1, count do
		local key = waiting[index]
		self._queued[key] = nil
		writeChunk(self, key % 1000, key // 1000)
	end
	return #self._queue
end

-- Takes up to `hp` from one target and returns what really went (a thin rest snaps away and counts too).
local function take(self: MeltField, target: Target, hp: number): number
	local amounts = if target.IsIce then self._ice else self._depths
	local perUnit = if target.IsIce then self._iceHp else self._snowHp
	local snap = if target.IsIce then MeltConfig.IceSnapFill else MeltConfig.SnowSnapDepth
	local before = buffer.readf32(amounts, target.Index * 4)
	local after = before - hp / perUnit
	if after < snap then
		after = 0
		self.CellsLeft -= 1
		markWet(self, column(self, target.X, target.Z), target.X, target.Z)
	end
	buffer.writef32(amounts, target.Index * 4, after)
	markDirty(self, target.X, target.Z)
	local gone = (before - after) * perUnit
	target.Hp -= gone
	if after == 0 then
		target.Hp = 0
	end
	self.HpLeft = if self.CellsLeft <= 0 then 0 else math.max(self.HpLeft - gone, 0)
	return gone
end

local function cellRange(low: number, high: number, count: number): (number, number)
	return math.max(math.floor(low), 0), math.min(math.floor(high), count - 1)
end

-- One tool or pet hit: spreads `damage` HP over the snow and ice around `point`, most in the middle. HP that a thin
-- spot can't use goes to its neighbours, so a hit is only wasted when everything in reach is gone.
function MeltField.Hit(self: MeltField, point: Vector3, radius: number, damage: number): Removed
	local config = self.Config
	local at = (point - self.Low) / CELL
	local reach = radius / CELL
	local targets: { Target } = {}
	local x0, x1 = cellRange(at.X - reach, at.X + reach, config.CellsX)
	local y0, y1 = cellRange(at.Y - reach, at.Y + reach, config.CellsY)
	local z0, z1 = cellRange(at.Z - reach, at.Z + reach, config.CellsZ)
	for z = z0, z1 do
		for x = x0, x1 do
			local index = column(self, x, z)
			local flat = (x + 0.5 - at.X) ^ 2 + (z + 0.5 - at.Z) ^ 2
			if self._isIce[index] then
				for y = y0, y1 do
					local share = 1 - (flat + (y + 0.5 - at.Y) ^ 2) / reach ^ 2
					local at4 = cell(self, x, y, z)
					local fill = buffer.readf32(self._ice, at4 * 4)
					if share > 0 and fill > 0 then
						table.insert(targets, { IsIce = true, Index = at4, X = x, Z = z, Weight = share, Hp = fill * self._iceHp })
					end
				end
			else
				local share = 1 - flat / reach ^ 2
				local depth = buffer.readf32(self._depths, index * 4)
				if share > 0 and depth > 0 and math.abs(depth / CELL - at.Y) <= reach then
					table.insert(targets, { IsIce = false, Index = index, X = x, Z = z, Weight = share, Hp = depth * self._snowHp })
				end
			end
		end
	end

	local removed: Removed = { Snow = 0, Ice = 0, Position = point }
	local left = damage
	for _ = 1, 3 do
		local weights = 0
		for _, target in targets do
			if target.Hp > 0 then
				weights += target.Weight
			end
		end
		if weights <= 0 or left <= damage * 0.001 then
			break
		end
		local budget = left
		for _, target in targets do
			if target.Hp > 0 then
				local wanted = math.min(budget * target.Weight / weights, target.Hp)
				local gone = take(self, target, wanted)
				left -= wanted
				if target.IsIce then
					removed.Ice += gone
				else
					removed.Snow += gone
				end
			end
		end
	end
	return removed
end

-- Patches: groups of columns that still hold something and touch each other, as lists of column numbers.
function MeltField.GetPatches(self: MeltField): { { number } }
	local width, depth = self.Config.CellsX, self.Config.CellsZ
	local seen: { [number]: boolean } = {}
	local patches = {}
	for start = 0, width * depth - 1 do
		if not seen[start] and self:GetSurface(start) then
			seen[start] = true
			local patch = { start }
			local at = 1
			while at <= #patch do
				local index = patch[at]
				at += 1
				local x, z = index % width, index // width
				for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local nx, nz = x + step[1], z + step[2]
					local near = nz * width + nx
					if nx >= 0 and nx < width and nz >= 0 and nz < depth and not seen[near] and self:GetSurface(near) then
						seen[near] = true
						table.insert(patch, near)
					end
				end
			end
			table.insert(patches, patch)
		end
	end
	return patches
end

-- The top of what is left in a column (by number, see GetPatches), or nil when it is bare.
function MeltField.GetSurface(self: MeltField, index: number): Vector3?
	return self:_surface(index % self.Config.CellsX, index // self.Config.CellsX)
end

-- Takes a share (0 to 1) of a column's starting amount. Returns the snow HP and ice HP that went.
function MeltField.DrainColumn(self: MeltField, index: number, share: number): (number, number)
	local x, z = index % self.Config.CellsX, index // self.Config.CellsX
	if self._isIce[index] then
		local gone = 0
		for y = 0, self.Config.CellsY - 1 do
			local at = cell(self, x, y, z)
			local fill = buffer.readf32(self._ice, at * 4)
			if fill > 0 then
				local hp = math.min(buffer.readf32(self._startIce, at * 4) * share, fill) * self._iceHp
				gone += take(self, { IsIce = true, Index = at, X = x, Z = z, Weight = 1, Hp = hp }, hp)
			end
		end
		return 0, gone
	end
	local depth = buffer.readf32(self._depths, index * 4)
	if depth <= 0 then
		return 0, 0
	end
	local hp = math.min(buffer.readf32(self._startDepths, index * 4) * share, depth) * self._snowHp
	return take(self, { IsIce = false, Index = index, X = x, Z = z, Weight = 1, Hp = hp }, hp), 0
end

-- Plows and blasts: takes a share (0 to 1) of the starting amount from every column within `radius` of `center` that
-- passes `test(position of the column's surface)`.
function MeltField.RemoveShare(self: MeltField, center: Vector3, radius: number, snowShare: number, iceShare: number, test: (Vector3) -> boolean): Removed
	local config = self.Config
	local at = (center - self.Low) / CELL
	local reach = radius / CELL
	local removed: Removed = { Snow = 0, Ice = 0, Position = center }
	local sum, count = Vector3.zero, 0
	local x0, x1 = cellRange(at.X - reach, at.X + reach, config.CellsX)
	local z0, z1 = cellRange(at.Z - reach, at.Z + reach, config.CellsZ)
	for z = z0, z1 do
		for x = x0, x1 do
			local surface = self:_surface(x, z)
			if surface and test(surface) then
				local gone = 0
				local index = column(self, x, z)
				if self._isIce[index] then
					for y = 0, config.CellsY - 1 do
						local at4 = cell(self, x, y, z)
						local fill = buffer.readf32(self._ice, at4 * 4)
						local start = buffer.readf32(self._startIce, at4 * 4)
						if iceShare > 0 and fill > 0 then
							local hp = math.min(start * iceShare, fill) * self._iceHp
							gone += take(self, { IsIce = true, Index = at4, X = x, Z = z, Weight = 1, Hp = hp }, hp)
						end
					end
					removed.Ice += gone
				elseif snowShare > 0 then
					local depth = buffer.readf32(self._depths, index * 4)
					local start = buffer.readf32(self._startDepths, index * 4)
					local hp = math.min(start * snowShare, depth) * self._snowHp
					gone = take(self, { IsIce = false, Index = index, X = x, Z = z, Weight = 1, Hp = hp }, hp)
					removed.Snow += gone
				end
				if gone > 0 then
					sum += surface
					count += 1
				end
			end
		end
	end
	if count > 0 then
		removed.Position = sum / count
	end
	return removed
end

-- Snow drifts back over melted ground (Blizzard) until about `hp` HP has returned, in round patches. Columns within
-- 6 studs of a position in `avoid` stay clear. Returns the HP put back.
function MeltField.Refreeze(self: MeltField, hp: number, avoid: { Vector3 }): number
	local config = self.Config
	local rng = Random.new()
	local restored = 0
	for _ = 1, 40 do
		if restored >= hp then
			break
		end
		local middleX, middleZ = rng:NextInteger(0, config.CellsX - 1), rng:NextInteger(0, config.CellsZ - 1)
		for z = math.max(middleZ - 2, 0), math.min(middleZ + 2, config.CellsZ - 1) do
			for x = math.max(middleX - 2, 0), math.min(middleX + 2, config.CellsX - 1) do
				local index = column(self, x, z)
				local start = buffer.readf32(self._startDepths, index * 4)
				local depth = buffer.readf32(self._depths, index * 4)
				local inPatch = (x - middleX) ^ 2 + (z - middleZ) ^ 2 <= 5
				if restored < hp and inPatch and depth < start then
					local position = self.Low + Vector3.new(x + 0.5, 0, z + 0.5) * CELL
					local clear = true
					for _, other in avoid do
						if Vector3.new(other.X - position.X, 0, other.Z - position.Z).Magnitude < 6 then
							clear = false
							break
						end
					end
					if clear then
						if depth <= 0 then
							self.CellsLeft += 1
						end
						buffer.writef32(self._depths, index * 4, start)
						restored += (start - depth) * self._snowHp
						markDirty(self, x, z)
					end
				end
			end
		end
	end
	self.HpLeft = math.min(self.HpLeft + restored, self.HpTotal)
	return restored
end

-- The top of what is left in a column, or nil when it is bare.
function MeltField._surface(self: MeltField, x: number, z: number): Vector3?
	local config = self.Config
	local index = column(self, x, z)
	local height = 0
	if self._isIce[index] then
		for y = config.CellsY - 1, 0, -1 do
			local fill = buffer.readf32(self._ice, cell(self, x, y, z) * 4)
			if fill > 0 then
				height = (y + fill) * CELL
				break
			end
		end
	else
		height = buffer.readf32(self._depths, index * 4)
	end
	return if height > 0 then self.Low + Vector3.new((x + 0.5) * CELL, height, (z + 0.5) * CELL) else nil
end

-- Up to `limit` surface points within `range` studs of a position, nearest first.
function MeltField.FindNearest(self: MeltField, position: Vector3, range: number, limit: number): { Vector3 }
	local at = (position - self.Low) / CELL
	local reach = range / CELL
	local found: { Vector3 } = {}
	local x0, x1 = cellRange(at.X - reach, at.X + reach, self.Config.CellsX)
	local z0, z1 = cellRange(at.Z - reach, at.Z + reach, self.Config.CellsZ)
	for z = z0, z1 do
		for x = x0, x1 do
			local surface = self:_surface(x, z)
			if surface and (surface - position).Magnitude <= range then
				table.insert(found, surface)
			end
		end
	end
	table.sort(found, function(a, b)
		return (a - position).Magnitude < (b - position).Magnitude
	end)
	return table.move(found, 1, math.min(limit, #found), 1, {})
end

-- Height of the snow or ice at a position (world Y; the ground when bare or outside the field).
function MeltField.GetHeight(self: MeltField, position: Vector3): number
	local at = (position - self.Low) / CELL
	local x, z = math.floor(at.X), math.floor(at.Z)
	if x < 0 or x >= self.Config.CellsX or z < 0 or z >= self.Config.CellsZ then
		return self.Low.Y
	end
	local surface = self:_surface(x, z)
	return if surface then surface.Y else self.Low.Y
end

-- Share melted, 0 to 1. Exactly 1 only when nothing is left.
function MeltField.GetMelted(self: MeltField): number
	return if self.CellsLeft <= 0 then 1 else math.min(1 - self.HpLeft / self.HpTotal, 0.999)
end

return MeltField
