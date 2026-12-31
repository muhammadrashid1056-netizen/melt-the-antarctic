--!strict
--!native
-- MeltField: one zone's ice structure as terrain (server only): a castle, a lake, a glacier or two frozen giants. It is made of
-- cells of 4 studs. A hit wears down the cells nearest to where it lands; a worn cell cracks and then breaks out whole.
-- Cells that nothing holds up any more fall down (Settle).
--
-- It knows nothing about players: IceService checks hits and pays for them. Every function that removes ice returns the HP
-- taken, so payouts and percent always match what really went. The server draws the terrain, for collisions and for everyone
-- far away: Roblox passes it on only about 4 times a second. So clients also get every cell that wore down (TakeWorn) and
-- draw the frames in between themselves (MeltGlideController), and the cells that broke, for flying shards (TakeBreaks).

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local IceShapes = require(script.Parent.IceShapes)

local CELL = MeltConfig.Cell
local NEVER = 255 -- the support cost of a cell that hangs in the air

type Dirty = { X0: number, X1: number, Y0: number, Y1: number, Z0: number, Z1: number } -- the part of a chunk to draw again

-- A big structure is worked on in slices of this many seconds, so no frame stalls.
local SLICE = 0.004
local DRAW_SLICE = 0.005
local REST = 8 -- after looking for support, wait this many times as long as it took

export type Removed = { Hp: number, Position: Vector3 } -- Position: the middle of what went

local MeltField = {}
MeltField.__index = MeltField

local function build(config: MeltConfig.Field)
	local cells = config.CellsX * config.CellsY * config.CellsZ
	return setmetatable({
		Config = config,
		Low = config.Corner,
		High = config.Corner + Vector3.new(config.CellsX, config.CellsY, config.CellsZ) * CELL,
		HpTotal = 0,
		HpLeft = 0,
		CellsLeft = 0,
		Parts = {} :: { { Fills: number, Cells: number, HpTotal: number, HpLeft: number, CellsLeft: number } }, -- the two pieces, with Field.SplitX
		Unsettled = false, -- something broke since the last Settle
		OnWorn = nil :: ((index: number, steps: number) -> ())?, -- a cell cracked by this many of its CrackSteps (all that were left when it goes)
		OnRow = nil :: ((y: number, z: number) -> ())?, -- a row of cells along X looks different now (only with Field.Clear)
		OnHit = nil :: ((stroke: MeltConfig.Stroke, hp: number, through: boolean?) -> ())?, -- a tool or pet hit, what it was worth here, and whether it goes through (ShellCutter)
		Bears = nil :: ((index: number) -> boolean)?, -- whether a wall still stands where this ice is gone, and carries what is above (CastleShell)
		OnGone = nil :: ((index: number, fallen: boolean) -> ())?, -- called for every cell that goes (CastleShell)
		_hidden = buffer.create(cells), -- 1: not drawn, a model shows this ice
		_shock = buffer.create(cells), -- the least crack step a cell shows, because the ice next to it was hit
		_start = buffer.create(cells * 4), -- how full each cell is at first (0 to 1)
		_left = buffer.create(cells * 4), -- what is left of that; the cell looks whole until it is gone
		_band = buffer.create(cells), -- colour band
		_tough = buffer.create(cells * 4), -- HP of the cell compared with the others
		_support = buffer.create(cells), -- the support cost each cell starts with
		_groundSlot = buffer.create(if config.Basin or config.OnLand then cells else 0), -- the hollow the ice lies in: material and fill of each cell
		_groundFill = buffer.create(if config.Basin or config.OnLand then cells * 4 else 0),
		_cells = {} :: { number }, -- all cells that start with ice
		_fills = 0, -- all starting fills together, tough ones counted for more
		_hpPerFill = 0,
		_broken = {} :: { number }, -- not told to the clients yet
		_fallen = {} :: { number },
		_wet = false, -- there is water in the hollow
		_shown = buffer.create(cells * 4), -- how big each cell is drawn (0 to 1): follows what is left of it, never in one jump
		_moving = {} :: { [number]: boolean }, -- cells whose drawn size is on its way
		_worn = {} :: { [number]: boolean }, -- cells that look different now, not told to the clients yet
		_reset = false, -- it froze again: the clients must forget what they were drawing
		_glideAt = 0, -- os.clock of the last step of that
		_dirty = {} :: { [number]: Dirty }, -- by chunk
		_order = {} :: { number }, -- the same chunks, the one that waited longest first
		_loose = {} :: { number }, -- cells without support that still have to come down, the next one last
		_wave = 0, -- how many of them go at a time
		_round = 0, -- goes up with every Refill
		_searchAt = 0, -- os.clock: not before this
	}, MeltField)
end

export type MeltField = typeof(build((nil :: any) :: MeltConfig.Field))

-- Which of the two pieces a cell or a column (they count X the same way) belongs to.
function MeltField.GetPart(self: MeltField, index: number): number
	local split = self.Config.SplitX
	return if split and self.Low.X + (index % self.Config.CellsX + 0.5) * CELL > split then 2 else 1
end

local function cellAt(config: MeltConfig.Field, x: number, y: number, z: number): number
	return (z * config.CellsY + y) * config.CellsX + x
end

local function placeOf(config: MeltConfig.Field, index: number): (number, number, number)
	local rest = index // config.CellsX
	return index % config.CellsX, rest % config.CellsY, rest // config.CellsY
end

local function middleOf(self: MeltField, index: number): Vector3
	local x, y, z = placeOf(self.Config, index)
	return self.Low + Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL
end

local function markDirty(self: MeltField, index: number)
	local x, y, z = placeOf(self.Config, index)
	local size = MeltConfig.ChunkCells
	local key = (z // size) * 1000 + x // size
	local dirty = self._dirty[key]
	if dirty then
		dirty.X0, dirty.X1 = math.min(dirty.X0, x), math.max(dirty.X1, x)
		dirty.Y0, dirty.Y1 = math.min(dirty.Y0, y), math.max(dirty.Y1, y)
		dirty.Z0, dirty.Z1 = math.min(dirty.Z0, z), math.max(dirty.Z1, z)
	else
		self._dirty[key] = { X0 = x, X1 = x, Y0 = y, Y1 = y, Z0 = z, Z1 = z }
		table.insert(self._order, key)
	end
end

-- How cracked a cell looks, from the share that is left of it.
local function crackOf(share: number): number
	return math.clamp(math.floor((1 - share) * MeltConfig.CrackSteps), 0, MeltConfig.CrackSteps - 1)
end

-- Each colour band of a structure, whole and cracked, is one of the terrain's own material slots. The looks are saved with
-- the place, and a slot that is right already is left alone: every change makes all clients go over all their terrain,
-- which crashed clients that were still loading it. After changing a Look in MeltConfig, run ApplyLook in Studio and save.
-- Returns how many slots it changed.
function MeltField.ApplyLook(look: MeltConfig.Look): number
	local terrain = workspace.Terrain
	local function getVariant(name: string): string
		local variant = MaterialService:FindFirstChild(name, true)
		return if variant and variant:IsA("MaterialVariant") and variant.BaseMaterial == look.Base then name else ""
	end
	local variants = { getVariant(look.Variant) }
	for _, name in look.Cracks do
		table.insert(variants, getVariant(name))
	end
	local top = if look.TopVariant then getVariant(look.TopVariant) else variants[1]
	-- Two bands share their cracked slots: the last one counts.
	local wanted: { [number]: { Variant: string, Color: Color3 } } = {}
	for band, color in look.Bands do
		for crack = 0, if look.BorrowedCracks then 0 else MeltConfig.CrackSteps - 1 do
			local shade = color:Lerp(look.Cracked, crack / MeltConfig.CrackSteps * 0.8)
			wanted[MeltConfig.GetSlot(look, band, crack)] = { Variant = if crack == 0 and band == #look.Bands then top else variants[crack + 1] or "", Color = shade }
		end
	end
	local changed = 0
	for slot, new in wanted do
		local base, variant, color = terrain:GetMaterialSlot(slot)
		local off = math.max(math.abs(color.R - new.Color.R), math.abs(color.G - new.Color.G), math.abs(color.B - new.Color.B))
		if base ~= look.Base or variant ~= new.Variant or off > 1.5 / 255 then
			terrain:SetMaterialSlot(slot, look.Base, new.Variant, new.Color)
			changed += 1
		end
	end
	return changed
end

-- Support: ice resting on ice or ground stands for free. Every cell further out sideways, or hanging down, costs one more.
-- Fills `costs` with the cheapest cost of every cell. Takes several frames for a big structure.
local function findSupport(self: MeltField, costs: buffer)
	local config = self.Config
	local width, height, depth = config.CellsX, config.CellsY, config.CellsZ
	local layer = width * height -- one step in z
	local left = self._left
	local bears = self.Bears
	local function carries(index: number): boolean
		return buffer.readf32(left, index * 4) > 0 or bears ~= nil and buffer.readf32(self._start, index * 4) > 0 and bears(index)
	end
	local sliceEnd = os.clock() + SLICE
	local count = 0
	local spent = 0
	buffer.fill(costs, 0, NEVER)
	local current: { number } = {}
	for z = 0, depth - 1 do
		for x = 0, width - 1 do
			local index = z * layer + x
			if config.OnLand then
				-- Any ice in the ground, or right on top of it.
				for y = 0, height - 1 do
					if carries(index) and (y == 0 or buffer.readf32(self._groundFill, index * 4) > 0 or buffer.readf32(self._groundFill, (index - width) * 4) > 0) then
						buffer.writeu8(costs, index, 0)
						table.insert(current, index)
					end
					index += width
				end
				continue
			end
			if config.Basin then
				-- The lowest ice of a column lies on the floor of the hollow.
				local y = 0
				while y < height - 1 and buffer.readf32(self._start, index * 4) <= 0 do
					y += 1
					index += width
				end
			end
			local rests = true
			if config.Basin and config.Basin.Cave then
				-- ... unless there is air under it: then it hangs.
				local y = index % layer // width
				rests = y == 0 or buffer.readf32(self._groundFill, index * 4) > 0 or buffer.readf32(self._groundFill, (index - width) * 4) > 0
			end
			if rests and carries(index) then
				buffer.writeu8(costs, index, 0)
				table.insert(current, index)
			end
		end
	end
	local cost = 0
	while #current > 0 do
		local nextOnes: { number } = {}
		local function reach(index: number, price: number, list: { number })
			if buffer.readu8(costs, index) > price and carries(index) then
				buffer.writeu8(costs, index, price)
				table.insert(list, index)
			end
		end
		while #current > 0 do
			local index = table.remove(current) :: number
			count += 1
			if count % 512 == 0 and os.clock() > sliceEnd then
				spent += SLICE
				task.wait()
				sliceEnd = os.clock() + SLICE
			end
			if buffer.readu8(costs, index) == cost then
				local x, y, z = placeOf(config, index)
				if y < height - 1 then
					reach(index + width, cost, current)
				end
				if y > 0 then
					reach(index - width, cost + 1, nextOnes)
				end
				if x > 0 then
					reach(index - 1, cost + 1, nextOnes)
				end
				if x < width - 1 then
					reach(index + 1, cost + 1, nextOnes)
				end
				if z > 0 then
					reach(index - layer, cost + 1, nextOnes)
				end
				if z < depth - 1 then
					reach(index + layer, cost + 1, nextOnes)
				end
			end
		end
		current = nextOnes
		cost += 1
	end
	self._searchAt = os.clock() + spent * REST
end

-- Remembers the ground inside the field's box, so it can be drawn around and under the ice.
local function readGround(self: MeltField)
	local config = self.Config
	local ground = workspace.Terrain:ReadVoxelChannels(Region3.new(self.Low, self.High), CELL, { "SolidMaterialIndex", "SolidOccupancy" }) :: any
	for x = 0, config.CellsX - 1 do
		for y = 0, config.CellsY - 1 do
			local slots, fills = ground.SolidMaterialIndex[x + 1][y + 1], ground.SolidOccupancy[x + 1][y + 1]
			for z = 0, config.CellsZ - 1 do
				local index = cellAt(config, x, y, z)
				buffer.writeu8(self._groundSlot, index, slots[z + 1])
				buffer.writef32(self._groundFill, index * 4, fills[z + 1])
			end
		end
	end
end

-- The untouched structure, always the same for a zone.
function MeltField.new(config: MeltConfig.Field): MeltField
	local self = build(config)
	local shape = IceShapes.Get(config.Shape)
	local bands = #config.Look.Bands
	local samples = 3
	local tops: { [number]: number } = {} -- by x, for this row
	local empty: { [number]: number }, sureLow: { [number]: number }, sureHigh: { [number]: number } = {}, {}, {}
	if config.Basin or config.OnLand then
		readGround(self)
	end
	for z = 0, config.CellsZ - 1 do
		if shape.GetTop then
			if z % 2 == 0 then
				task.wait() -- a tall box: not all at once
			end
			for x = 0, config.CellsX - 1 do
				tops[x] = shape.GetTop((x + 0.5) * CELL, (z + 0.5) * CELL)
				if shape.GetSure then
					empty[x], sureLow[x], sureHigh[x] = shape.GetSure((x + 0.5) * CELL, (z + 0.5) * CELL)
				end
			end
		end
		for y = 0, config.CellsY - 1 do
			for x = 0, config.CellsX - 1 do
				if y * CELL >= (tops[x] or math.huge) or (y + 1) * CELL <= (empty[x] or 0) then
					continue
				end
				local sure = sureHigh[x] ~= nil and y * CELL >= sureLow[x] and (y + 1) * CELL <= sureHigh[x]
				local count = if sure then samples ^ 3 else 0
				for sample = 0, if sure then -1 else samples ^ 3 - 1 do
					local spot = Vector3.new(x + (sample % samples + 0.5) / samples, y + (sample // samples % samples + 0.5) / samples, z + (sample // samples ^ 2 + 0.5) / samples)
					if shape.IsSolid(spot * CELL) then
						count += 1
					end
				end
				local fill = count / samples ^ 3
				if fill >= MeltConfig.LeastFill then
					local index = cellAt(config, x, y, z)
					buffer.writef32(self._start, index * 4, fill)
					local band = shape.GetBand(Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL)
					local tough = if shape.GetToughness then shape.GetToughness(Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL) else 1
					buffer.writef32(self._tough, index * 4, tough)
					if shape.IsHidden and shape.IsHidden(Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL) then
						buffer.writeu8(self._hidden, index, 1)
					end
					buffer.writeu8(self._band, index, math.clamp(math.floor(band * bands), 0, bands - 1) + 1)
				end
			end
		end
	end
	if config.SplitX then
		for part = 1, 2 do
			self.Parts[part] = { Fills = 0, Cells = 0, HpTotal = 0, HpLeft = 0, CellsLeft = 0 }
		end
	end
	-- Bits of the shape that nothing holds up are left out.
	buffer.copy(self._left, 0, self._start)
	findSupport(self, self._support)
	for index = 0, config.CellsX * config.CellsY * config.CellsZ - 1 do
		local fill = buffer.readf32(self._start, index * 4)
		if fill > 0 then
			if buffer.readu8(self._support, index) == NEVER then
				buffer.writef32(self._start, index * 4, 0)
			else
				table.insert(self._cells, index)
				self._fills += fill * buffer.readf32(self._tough, index * 4)
				local part = self.Parts[self:GetPart(index)]
				if part then
					part.Fills += fill * buffer.readf32(self._tough, index * 4)
					part.Cells += 1
				end
			end
		end
	end
	return self
end

-- Makes the structure whole again. hpScale is 1 for a solo player, more for a party.
function MeltField.Refill(self: MeltField, hpScale: number)
	self:SetWater(0)
	self._round += 1
	table.clear(self._loose)
	buffer.copy(self._left, 0, self._start)
	buffer.fill(self._shock, 0, 0)
	self.HpTotal = self.Config.Hp * hpScale
	self.HpLeft = self.HpTotal
	self.CellsLeft = #self._cells
	self._hpPerFill = self.HpTotal / math.max(self._fills, 1e-6)
	for _, part in self.Parts do
		part.HpTotal = part.Fills * self._hpPerFill
		part.HpLeft = part.HpTotal
		part.CellsLeft = part.Cells
	end
	self.Unsettled = false
	table.clear(self._broken)
	table.clear(self._fallen)
	table.clear(self._moving)
	table.clear(self._worn)
	self._reset = true
	for _, index in self._cells do
		buffer.writef32(self._shown, index * 4, 1)
		markDirty(self, index)
	end
end

-- Lets the drawn size of worn and broken cells follow what is left of them: a worn one sinks in, a broken one shrinks away.
local function glide(self: MeltField)
	local now = os.clock()
	local dt = math.min(now - self._glideAt, 0.1)
	self._glideAt = now
	local ease = 1 - math.exp(-dt / MeltConfig.SinkSeconds)
	local vanish = dt / MeltConfig.VanishSeconds
	for index in self._moving do
		local shown = buffer.readf32(self._shown, index * 4)
		local left = buffer.readf32(self._left, index * 4)
		if left > 0 then
			local wanted = 1 - MeltConfig.SinkMost * (1 - left / buffer.readf32(self._start, index * 4))
			shown += (wanted - shown) * ease
			if math.abs(wanted - shown) < 0.006 then
				shown = wanted
				self._moving[index] = nil
			end
		else
			shown -= vanish
			if shown <= 0 then
				shown = 0
				self._moving[index] = nil
			end
		end
		buffer.writef32(self._shown, index * 4, shown)
		markDirty(self, index)
	end
end

-- Draws what changed. A lot at once is spread over several calls: each stops after `seconds`. Returns true when all of it
-- is drawn.
function MeltField.Flush(self: MeltField, seconds: number?): boolean
	local config = self.Config
	local basin = config.Basin ~= nil or config.OnLand == true
	local sliceEnd = os.clock() + (seconds or DRAW_SLICE)
	local rows: { [number]: boolean } = {}
	glide(self)
	local order = self._order
	local done = 0
	for _, key in order do
		if os.clock() > sliceEnd then
			break
		end
		done += 1
		local dirty = self._dirty[key]
		self._dirty[key] = nil
		if config.Clear then
			for y = dirty.Y0, dirty.Y1 do
				for z = dirty.Z0, dirty.Z1 do
					rows[z * config.CellsY + y] = true
				end
			end
			continue
		end
		local slots, fills = {}, {}
		for x = dirty.X0, dirty.X1 do
			local slotsX, fillsX = {}, {}
			for y = dirty.Y0, dirty.Y1 do
				local slotsY, fillsY = {}, {}
				for z = dirty.Z0, dirty.Z1 do
					local index = cellAt(config, x, y, z)
					local left = buffer.readf32(self._left, index * 4)
					local ground = if basin then buffer.readf32(self._groundFill, index * 4) else 0
					local shown = buffer.readf32(self._shown, index * 4)
					if shown > 0 and buffer.readu8(self._hidden, index) == 0 then
						local start = buffer.readf32(self._start, index * 4)
						local crack = math.max(crackOf(left / start), buffer.readu8(self._shock, index))
						table.insert(slotsY, MeltConfig.GetSlot(config.Look, buffer.readu8(self._band, index), crack))
						table.insert(fillsY, math.min(ground + start * shown, 1))
					else
						table.insert(slotsY, if basin then buffer.readu8(self._groundSlot, index) else 0)
						table.insert(fillsY, ground)
					end
				end
				table.insert(slotsX, slotsY)
				table.insert(fillsX, fillsY)
			end
			table.insert(slots, slotsX)
			table.insert(fills, fillsX)
		end
		local low = self.Low + Vector3.new(dirty.X0, dirty.Y0, dirty.Z0) * CELL
		local high = self.Low + Vector3.new(dirty.X1 + 1, dirty.Y1 + 1, dirty.Z1 + 1) * CELL
		workspace.Terrain:WriteVoxelChannels(Region3.new(low, high), CELL, { SolidMaterialIndex = slots, SolidOccupancy = fills } :: any)
	end
	if done > 0 then
		table.move(order, done + 1, #order + done, 1)
	end
	if self.OnRow then
		for row in rows do
			self.OnRow(row % config.CellsY, row // config.CellsY)
		end
	end
	return next(self._dirty) == nil
end

-- How a cell looks: 0 for none, 1 for whole ice, up to CrackSteps for badly cracked.
function MeltField.GetLook(self: MeltField, x: number, y: number, z: number): number
	local index = cellAt(self.Config, x, y, z)
	local left = buffer.readf32(self._left, index * 4)
	if left <= 0 then
		return 0
	end
	return math.max(crackOf(left / buffer.readf32(self._start, index * 4)), buffer.readu8(self._shock, index)) + 1
end

-- Water on the floor of an empty hollow, `depth` studs deep (at most one cell). Call it only when no ice is left, or with 0.
function MeltField.SetWater(self: MeltField, depth: number)
	local config = self.Config
	if not config.Basin or config.Basin.Cave or (depth <= 0 and not self._wet) then
		return
	end
	self._wet = depth > 0
	local shape = IceShapes.Get(config.Shape)
	local slots, fills, water = {}, {}, {}
	for x = 0, config.CellsX - 1 do
		local slotsZ, fillsZ, waterZ = {}, {}, {}
		for z = 0, config.CellsZ - 1 do
			local index = cellAt(config, x, 0, z)
			local ground = buffer.readf32(self._groundFill, index * 4)
			table.insert(slotsZ, buffer.readu8(self._groundSlot, index))
			table.insert(fillsZ, ground)
			-- Not in a tunnel that leads out of the hollow: there the shape itself has no floor this low.
			local own = if shape.GetGround then shape.GetGround((Vector3.new(x, 0, z) + Vector3.one / 2) * CELL) else 0
			table.insert(waterZ, if ground < 1 and own < CELL then math.clamp(depth / CELL, 0, 1) else 0)
		end
		table.insert(slots, { slotsZ })
		table.insert(fills, { fillsZ })
		table.insert(water, { waterZ })
	end
	local high = Vector3.new(self.High.X, self.Low.Y + CELL, self.High.Z)
	workspace.Terrain:WriteVoxelChannels(Region3.new(self.Low, high), CELL, { SolidMaterialIndex = slots, SolidOccupancy = fills, LiquidOccupancy = water } :: any)
end

-- How the cells that wore down since the last call should look now, for the clients' own drawing (MeltGlideController):
-- zone (1 byte), then for each cell its number (4 bytes, the highest bit set when it is gone), fill (1 byte, 255 is full) and
-- material slot (1 byte). A message with only the zone: forget everything, it froze again. Ice that nobody can see is left
-- out, and so is what is too much for one message: there the server's own drawing has to do.
function MeltField.TakeWorn(self: MeltField, zoneId: number): { buffer }
	local config = self.Config
	local messages = {}
	if self._reset then
		self._reset = false
		local message = buffer.create(1)
		buffer.writeu8(message, 0, zoneId)
		table.insert(messages, message)
	end
	if config.Clear then
		table.clear(self._worn) -- drawn by ClearIceController
	end
	if next(self._worn) == nil then
		return messages
	end
	local width, height, depth = config.CellsX, config.CellsY, config.CellsZ
	local layer = width * height
	local basin = config.Basin ~= nil or config.OnLand == true
	local message = buffer.create(1 + MeltConfig.MaxWornSent * 6)
	buffer.writeu8(message, 0, zoneId)
	local at = 1
	for index in self._worn do
		if at + 6 > buffer.len(message) then
			break
		end
		if buffer.readu8(self._hidden, index) == 1 then
			continue
		end
		local x, y, z = placeOf(config, index)
		local left = self._left
		local gone = buffer.readf32(left, index * 4) <= 0
		local seen = gone
			or x == 0 or y == 0 or z == 0 or x == width - 1 or y == height - 1 or z == depth - 1
			or buffer.readf32(left, (index + 1) * 4) <= 0
			or buffer.readf32(left, (index - 1) * 4) <= 0
			or buffer.readf32(left, (index + width) * 4) <= 0
			or buffer.readf32(left, (index - width) * 4) <= 0
			or buffer.readf32(left, (index + layer) * 4) <= 0
			or buffer.readf32(left, (index - layer) * 4) <= 0
		if not seen then
			continue
		end
		local fill = if basin then buffer.readf32(self._groundFill, index * 4) else 0
		local slot = if basin then buffer.readu8(self._groundSlot, index) else 0
		if not gone then
			local start = buffer.readf32(self._start, index * 4)
			local share = buffer.readf32(left, index * 4) / start
			fill = math.min(fill + start * (1 - MeltConfig.SinkMost * (1 - share)), 1)
			slot = MeltConfig.GetSlot(config.Look, buffer.readu8(self._band, index), math.max(crackOf(share), buffer.readu8(self._shock, index)))
		end
		buffer.writeu32(message, at, if gone then index + 2 ^ 31 else index)
		buffer.writeu8(message, at + 4, math.round(fill * 255))
		buffer.writeu8(message, at + 5, slot)
		at += 6
	end
	table.clear(self._worn)
	if at > 1 then
		local short = buffer.create(at)
		buffer.copy(short, 0, message, 0, at)
		table.insert(messages, short)
	end
	return messages
end

-- The cells that broke since the last call, for the clients' effects: zone (1 byte), kind (1: 0 broken by a hit, 1 fallen),
-- then each cell's number (4 bytes). A long list is thinned out.
function MeltField.TakeBreaks(self: MeltField, zoneId: number): { buffer }
	local messages = {}
	for kind, list in { [0] = self._broken, [1] = self._fallen } do
		if #list > 0 then
			local step = math.max(math.ceil(#list / MeltConfig.MaxBreaksSent), 1)
			local message = buffer.create(2 + #list // step * 4)
			buffer.writeu8(message, 0, zoneId)
			buffer.writeu8(message, 1, kind)
			for place = 1, #list // step do
				buffer.writeu32(message, place * 4 - 2, list[place * step])
			end
			table.insert(messages, message)
			table.clear(list)
		end
	end
	return messages
end

-- What a cell's ice is worth: HP for a full one.
local function hpPerFill(self: MeltField, index: number): number
	return self._hpPerFill * buffer.readf32(self._tough, index * 4)
end

-- Cracks spread into the ice around a cell that was hit: a little around a worn one, further and deeper around a hole.
-- Only looks: the cells keep their HP.
local function spreadCracks(self: MeltField, index: number, broke: boolean)
	local config = self.Config
	local x, y, z = placeOf(config, index)
	for dz = -1, 1 do
		for dy = -1, 1 do
			for dx = -1, 1 do
				local steps = math.abs(dx) + math.abs(dy) + math.abs(dz)
				local crack = if broke then (if steps == 1 then 2 else 1) elseif steps == 1 then 1 else 0
				local nx, ny, nz = x + dx, y + dy, z + dz
				if steps > 0 and crack > 0 and nx >= 0 and ny >= 0 and nz >= 0 and nx < config.CellsX and ny < config.CellsY and nz < config.CellsZ then
					local near = cellAt(config, nx, ny, nz)
					if broke and steps == 1 then
						self._worn[near] = true -- in sight from now on, and maybe worn already
					end
					if buffer.readf32(self._left, near * 4) > 0 and buffer.readu8(self._shock, near) < crack then
						buffer.writeu8(self._shock, near, crack)
						self._worn[near] = true
						markDirty(self, near)
					end
				end
			end
		end
	end
end

-- Takes up to `hp` from a cell and returns what really went.
local function take(self: MeltField, index: number, hp: number, fallen: boolean): number
	local before = buffer.readf32(self._left, index * 4)
	local start = buffer.readf32(self._start, index * 4)
	local perFill = hpPerFill(self, index)
	local after = before - hp / perFill
	if after < start * 0.04 then
		after = 0
	end
	local steps = (if after == 0 then MeltConfig.CrackSteps else crackOf(after / start)) - crackOf(before / start)
	if steps > 0 and self.OnWorn then
		self.OnWorn(index, steps)
	end
	if after == 0 then
		self.CellsLeft -= 1
		self.Unsettled = true
		table.insert(if fallen then self._fallen else self._broken, index)
		if self.OnGone then
			self.OnGone(index, fallen)
		end
	end
	buffer.writef32(self._left, index * 4, after)
	if not self.Config.Clear and buffer.readu8(self._hidden, index) == 0 then
		self._moving[index] = true
		self._worn[index] = true
	end
	if steps > 0 then
		markDirty(self, index)
		if not fallen then
			spreadCracks(self, index, after == 0)
		end
	end
	local gone = (before - after) * perFill
	self.HpLeft = if self.CellsLeft <= 0 then 0 else math.max(self.HpLeft - gone, 0)
	local part = self.Parts[self:GetPart(index)]
	if part then
		part.HpLeft -= gone
		part.CellsLeft -= if after == 0 and before > 0 then 1 else 0
	end
	return gone
end

type Target = { Index: number, Order: number, Keep: number, CoreKeep: number } -- Keep: how full the cell stays, at the edge of the hole

-- Share of a cell that a round hole leaves standing, from how far its middle is from the middle of the hole (both in cells).
local function keepOf(aside: number, radius: number): number
	local keep = math.clamp(aside - radius + 0.5 - MeltConfig.Swell, 0, 1)
	return if keep < MeltConfig.LeastFill then 0 else keep
end

local function cellRange(low: number, high: number, count: number): (number, number)
	return math.max(math.floor(low), 0), math.min(math.floor(high), count - 1)
end

-- Adds up what was removed and where.
local function newTally(): { Hp: number, Sum: Vector3 }
	return { Hp = 0, Sum = Vector3.zero }
end

local function finish(self: MeltField, tally: { Hp: number, Sum: Vector3 }, otherwise: Vector3): Removed
	return { Hp = tally.Hp, Position = if tally.Hp > 0 then tally.Sum / tally.Hp else otherwise }
end

-- One tool or pet hit: spends `damage` HP on the cells in the stroke, one after the other, nearest to the start and the
-- middle first. So a weak tool breaks out one chunk at a time, and a strong one the whole shape at once. The hole is as round and
-- as wide as the stroke: cells at its edge only lose the part that lies in it. Every cell has its own small head start, so holes
-- get ragged edges. `only`: nothing outside the stroke (see ShellReach).
-- `core`: for what flies through. A tunnel of this radius (studs) opens all along the way, and where `damage` is too weak for that,
-- up to `free` HP more go into it. Returns how much of that it took as well.
function MeltField.Hit(self: MeltField, stroke: MeltConfig.Stroke, damage: number, only: boolean?, core: number?, free: number?): (Removed, number)
	local config = self.Config
	local from, to = (stroke.From - self.Low) / CELL, (stroke.To - self.Low) / CELL
	local fromRadius, toRadius = stroke.FromRadius / CELL, stroke.ToRadius / CELL
	local way = to - from
	local wayLength = way:Dot(way)
	local reach = math.max(fromRadius, toRadius) + 0.5 + MeltConfig.Swell
	local x0, x1 = cellRange(math.min(from.X, to.X) - reach, math.max(from.X, to.X) + reach, config.CellsX)
	local y0, y1 = cellRange(math.min(from.Y, to.Y) - reach, math.max(from.Y, to.Y) + reach, config.CellsY)
	local z0, z1 = cellRange(math.min(from.Z, to.Z) - reach, math.max(from.Z, to.Z) + reach, config.CellsZ)
	local targets: { Target } = {}
	-- What flies through opens every cell on its line, so the tunnel never closes, however the line lies between the cells.
	local lined: { [number]: boolean } = {}
	if core then
		local steps = math.ceil(way.Magnitude * 4)
		for step = 0, steps do
			local spot = from + way * (if steps > 0 then step / steps else 0)
			local x, y, z = math.floor(spot.X), math.floor(spot.Y), math.floor(spot.Z)
			if x >= 0 and y >= 0 and z >= 0 and x < config.CellsX and y < config.CellsY and z < config.CellsZ then
				lined[cellAt(config, x, y, z)] = true
			end
		end
	end
	for z = z0, z1 do
		for y = y0, y1 do
			for x = x0, x1 do
				local index = cellAt(config, x, y, z)
				local left = buffer.readf32(self._left, index * 4)
				if left > 0 then
					local offset = Vector3.new(x + 0.5, y + 0.5, z + 0.5) - from
					local along = if wayLength > 0 then math.clamp(offset:Dot(way) / wayLength, 0, 1) else 0
					local aside = (offset - way * along).Magnitude
					local radius = fromRadius + (toRadius - fromRadius) * along
					local ragged = (index * 7919 % 97) / 97
					local start = buffer.readf32(self._start, index * 4)
					local keep = if lined[index] then 0 else keepOf(aside, radius - ragged * MeltConfig.Ragged) * start
					if left - keep > start * 0.02 then
						local coreKeep = if lined[index] then 0 elseif core then keepOf(aside, core / CELL) * start else start
						table.insert(targets, { Index = index, Order = aside / radius + ragged * 0.35 + along * math.sqrt(wayLength) * 0.8, Keep = keep, CoreKeep = math.max(coreKeep, keep) })
					end
				end
			end
		end
	end
	-- The ice right here is gone already, but a model around it still stands: the hit goes to the nearest ice that holds it.
	-- Looks close by first and then wider, so only a hit far from any ice searches a big space.
	local shellReach = if only then 0 else config.ShellReach or 0
	local wide = math.min(16, shellReach)
	while #targets == 0 and wide > 0 do
		local far = wide / CELL
		local fx0, fx1 = cellRange(from.X - far, from.X + far, config.CellsX)
		local fy0, fy1 = cellRange(from.Y - far, from.Y + far, config.CellsY)
		local fz0, fz1 = cellRange(from.Z - far, from.Z + far, config.CellsZ)
		for z = fz0, fz1 do
			for y = fy0, fy1 do
				for x = fx0, fx1 do
					local index = cellAt(config, x, y, z)
					if buffer.readf32(self._left, index * 4) > 0 then
						local away = (Vector3.new(x + 0.5, y + 0.5, z + 0.5) - from).Magnitude
						if away <= far then
							table.insert(targets, { Index = index, Order = away, Keep = 0, CoreKeep = 1 })
						end
					end
				end
			end
		end
		wide = if wide < shellReach then math.min(wide * 2, shellReach) else 0
	end
	table.sort(targets, function(a, b)
		return a.Order < b.Order
	end)
	local tally = newTally()
	local budget = damage
	if targets[1] then
		targets[1].Keep = 0 -- the middle always goes on, also when the rest of the hole has its shape
	end
	local gift = free or 0
	-- Down to `keep`; what is not in the budget comes out of the gift.
	local function wear(index: number, keep: number, gifted: boolean)
		local left = buffer.readf32(self._left, index * 4)
		local wanted = (left - keep) * hpPerFill(self, index)
		local power = budget + (if gifted then gift else 0)
		if left <= 0 or wanted <= 0 or power <= 0 then
			return
		end
		local gone = take(self, index, math.min(wanted, power), false)
		local own = math.min(gone, budget)
		budget -= own
		gift -= gone - own
		tally.Hp += gone
		tally.Sum += middleOf(self, index) * gone
	end
	if core then
		for _, target in targets do
			wear(target.Index, target.CoreKeep, true)
		end
	end
	for _, target in targets do
		if budget <= damage * 0.001 then
			break
		end
		wear(target.Index, target.Keep, false)
	end
	if self.OnHit then
		self.OnHit(stroke, if only then damage else tally.Hp, core ~= nil and gift > 0)
	end
	return finish(self, tally, stroke.From), (free or 0) - gift
end

-- The lowest layer of which too little still stands to carry what is above it (Field.LeastBase), or nil.
local function findWeakLayer(self: MeltField, costs: buffer): number?
	local config = self.Config
	local least = config.LeastBase
	if not least then
		return nil
	end
	local layer = config.CellsX * config.CellsY
	for y = 0, math.min(MeltConfig.BaseLayers, config.CellsY) - 1 do
		local first, now = 0, 0
		for z = 0, config.CellsZ - 1 do
			for index = z * layer + y * config.CellsX, z * layer + y * config.CellsX + config.CellsX - 1 do
				if buffer.readf32(self._start, index * 4) > 0 then
					first += 1
					if buffer.readf32(self._left, index * 4) > 0 and buffer.readu8(costs, index) < NEVER then
						now += 1
					end
				end
			end
		end
		if now < first * least then
			return y
		end
	end
	return nil
end

-- Fills _loose with the cells that lost their support, the next one to fall last, and sets how many go in each wave.
-- Takes several frames for a big structure.
local function findLoose(self: MeltField)
	local config = self.Config
	local loose = self._loose
	local round = self._round
	local costs = buffer.create(buffer.len(self._support))
	findSupport(self, costs)
	if round ~= self._round then
		return -- it froze again meanwhile
	end
	local width, height = config.CellsX, config.CellsY
	local slack = config.SupportSlack or MeltConfig.SupportSlack
	local weak = findWeakLayer(self, costs) or height
	local held = 0 -- loose cells that still hang on to something
	local crumbles = config.CrumbleCells ~= nil
	local buckets: { [number]: { number } } = {} -- by when they fall
	local highest = 0
	local sliceEnd = os.clock() + SLICE
	for count, index in self._cells do
		if count % 512 == 0 and os.clock() > sliceEnd then
			task.wait()
			if round ~= self._round then
				return
			end
			sliceEnd = os.clock() + SLICE
		end
		if buffer.readf32(self._left, index * 4) <= 0 then
			continue
		end
		local cost = buffer.readu8(costs, index)
		local y = index // width % height
		local free = cost == NEVER or y > weak
		if not free and cost <= buffer.readu8(self._support, index) + slack then
			continue
		end
		if not free then
			held += 1
		end
		if crumbles then
			-- From below, but uneven, so it breaks off in lumps and not in flat layers.
			local x, z = index % width, index // (width * height)
			local turn = math.max(math.floor((y + math.noise(x / 5, z / 5, y / 9) * 16 + index * 7919 % 97 / 97) * 2) + 40, 0)
			local bucket = buckets[turn]
			if not bucket then
				bucket = {}
				buckets[turn] = bucket
			end
			table.insert(bucket, index)
			highest = math.max(highest, turn)
		else
			table.insert(loose, index)
		end
	end
	for turn = highest, 0, -1 do
		local bucket = buckets[turn]
		if bucket then
			table.move(bucket, 1, #bucket, #loose + 1, loose)
		end
	end
	local seconds = (if held * 2 > #loose then config.CrumbleSeconds else config.CollapseSeconds) or math.huge
	self._wave = if config.CrumbleCells then math.max(config.CrumbleCells, math.ceil(#loose * MeltConfig.SettleSeconds / seconds)) else #loose
end

-- Drops what lost its support: all of it, or with CrumbleCells a wave at a time from below, bigger the more there is to
-- fall. Call it a few times a second while Unsettled. Returns what fell, in groups that lie apart. Takes several frames for
-- a big structure.
function MeltField.Settle(self: MeltField): { Removed }
	local loose = self._loose
	if #loose == 0 then
		if os.clock() < self._searchAt then
			return {}
		end
		self.Unsettled = false
		findLoose(self)
	end
	local round = self._round
	local sliceEnd = os.clock() + SLICE
	local groups: { [number]: { Hp: number, Sum: Vector3 } } = {}
	for count = 1, math.min(self._wave, #loose) do
		if count % 64 == 0 and self.Config.CrumbleCells and os.clock() > sliceEnd then
			task.wait()
			if round ~= self._round then
				return {}
			end
			sliceEnd = os.clock() + SLICE
		end
		local index = table.remove(loose) :: number
		if buffer.readf32(self._left, index * 4) > 0 then
			local gone = take(self, index, math.huge, true)
			local place = middleOf(self, index)
			local key = place.X // 20
			local group = groups[key] or newTally()
			groups[key] = group
			group.Hp += gone
			group.Sum += place * gone
		end
	end
	local result = {}
	for _, group in groups do
		table.insert(result, finish(self, group, self.Low))
	end
	return result
end

-- Blasts and vehicles: takes a share (0 to 1) of the starting ice from every cell within `radius` of `center`, as much as
-- `test(position of the cell's middle)` answers. True counts as 1.
function MeltField.RemoveShare(self: MeltField, center: Vector3, radius: number, test: (Vector3) -> boolean | number): Removed
	local config = self.Config
	local at = (center - self.Low) / CELL
	local reach = radius / CELL
	local x0, x1 = cellRange(at.X - reach, at.X + reach, config.CellsX)
	local y0, y1 = cellRange(at.Y - reach, at.Y + reach, config.CellsY)
	local z0, z1 = cellRange(at.Z - reach, at.Z + reach, config.CellsZ)
	local tally = newTally()
	for z = z0, z1 do
		for y = y0, y1 do
			for x = x0, x1 do
				local index = cellAt(config, x, y, z)
				if buffer.readf32(self._left, index * 4) > 0 then
					local place = middleOf(self, index)
					local answer = test(place)
					local share = if type(answer) == "number" then answer elseif answer then 1 else 0
					if share > 0 then
						local gone = take(self, index, buffer.readf32(self._start, index * 4) * share * hpPerFill(self, index), false)
						tally.Hp += gone
						tally.Sum += place * gone
					end
				end
			end
		end
	end
	return finish(self, tally, center)
end

-- The numbers of all cells that start with ice and have their middle in a box (studs from the field's corner).
function MeltField.GetCells(self: MeltField, low: Vector3, high: Vector3, turned: CFrame?): { number }
	local result = {}
	for _, index in self._cells do
		local place = middleOf(self, index) - self.Low
		if turned then
			place = turned:PointToObjectSpace(place)
		end
		if place.X >= low.X and place.X <= high.X and place.Y >= low.Y and place.Y <= high.Y and place.Z >= low.Z and place.Z <= high.Z then
			table.insert(result, index)
		end
	end
	return result
end

-- The middle of every cell that starts with ice (world), by cell number.
function MeltField.GetPlaces(self: MeltField): { [number]: Vector3 }
	local result = {}
	for _, index in self._cells do
		result[index] = middleOf(self, index)
	end
	return result
end

-- Takes what is left of the hidden ones among these cells: their model just broke.
function MeltField.RemoveHidden(self: MeltField, cells: { number }, fallen: boolean): Removed
	local tally = newTally()
	for _, index in cells do
		if buffer.readu8(self._hidden, index) == 1 and buffer.readf32(self._left, index * 4) > 0 then
			local gone = take(self, index, math.huge, fallen)
			tally.Hp += gone
			tally.Sum += middleOf(self, index) * gone
		end
	end
	return finish(self, tally, self.Low)
end

-- Columns, for the end of a zone (FinaleService) --------------------------------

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

-- A spot on the ice of a column (by number, see GetPatches), as low as possible so players can reach it. In a basin
-- players stand on the ice: there it is the top (not in a cave). Nil when bare.
function MeltField.GetSurface(self: MeltField, index: number): Vector3?
	local config = self.Config
	local x, z = index % config.CellsX, index // config.CellsX
	local first, last, step = 0, config.CellsY - 1, 1
	if config.Basin and not config.Basin.Cave then
		first, last, step = last, first, -1
	end
	for y = first, last, step do
		if buffer.readf32(self._left, cellAt(config, x, y, z) * 4) > 0 then
			return self.Low + Vector3.new(x + 0.5, y + 0.8, z + 0.5) * CELL
		end
	end
	return nil
end

-- Takes a share (0 to 1) of a column's starting ice. Returns the HP that went.
function MeltField.DrainColumn(self: MeltField, index: number, share: number): number
	local config = self.Config
	local x, z = index % config.CellsX, index // config.CellsX
	local gone = 0
	for y = 0, config.CellsY - 1 do
		local at = cellAt(config, x, y, z)
		if buffer.readf32(self._left, at * 4) > 0 then
			gone += take(self, at, buffer.readf32(self._start, at * 4) * share * hpPerFill(self, at), true)
		end
	end
	return gone
end

-- Looking around ----------------------------------------------------------------

local function isCellOpen(self: MeltField, x: number, y: number, z: number): boolean
	local config = self.Config
	if x < 0 or z < 0 or x >= config.CellsX or y >= config.CellsY or z >= config.CellsZ then
		return true
	end
	return y >= 0 and buffer.readf32(self._left, cellAt(config, x, y, z) * 4) <= 0
end

-- A random spot of ice you can see within `range` studs of a position, at least `apart` from each of `taken`. Tries at random
-- (from a random cell along an axis to where ice and air meet), so it costs little however far it looks.
function MeltField.PickOpen(self: MeltField, position: Vector3, range: number, apart: number, taken: { Vector3 }, random: Random): Vector3?
	local steps = math.ceil(range / CELL)
	for _ = 1, 40 do
		local at = (position + random:NextUnitVector() * range * random:NextNumber() ^ 0.4 - self.Low) / CELL
		local x, y, z = math.floor(at.X), math.floor(at.Y), math.floor(at.Z)
		local sign = if random:NextNumber() < 0.5 then -1 else 1
		local axis = random:NextInteger(1, 3)
		local dx, dy, dz = if axis == 1 then sign else 0, if axis == 2 then sign else 0, if axis == 3 then sign else 0
		local open = isCellOpen(self, x, y, z)
		for _ = 1, steps do
			local nx, ny, nz = x + dx, y + dy, z + dz
			local nextOpen = isCellOpen(self, nx, ny, nz)
			if nextOpen ~= open then
				if open then
					x, y, z = nx, ny, nz
				end
				-- Ice seen only from below doesn't count, as in FindNearest.
				if y >= 0 and not (axis == 2 and (if open then dy else -dy) > 0) then
					local place = self.Low + Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL
					local free = (place - position).Magnitude <= range
					for _, spot in taken do
						free = free and (spot - place).Magnitude >= apart
					end
					if free then
						return place
					end
				end
				break
			end
			x, y, z = nx, ny, nz
		end
	end
	return nil
end

-- Up to `limit` spots of ice you can see (not buried) within `range` studs of a position, nearest first.
function MeltField.FindNearest(self: MeltField, position: Vector3, range: number, limit: number): { Vector3 }
	local config = self.Config
	local at = (position - self.Low) / CELL
	local reach = range / CELL
	local x0, x1 = cellRange(at.X - reach, at.X + reach, config.CellsX)
	local y0, y1 = cellRange(at.Y - reach, at.Y + reach, config.CellsY)
	local z0, z1 = cellRange(at.Z - reach, at.Z + reach, config.CellsZ)
	local function isOpen(x: number, y: number, z: number): boolean
		return isCellOpen(self, x, y, z)
	end
	local found: { Vector3 } = {}
	for z = z0, z1 do
		for y = y0, y1 do
			for x = x0, x1 do
				if not isOpen(x, y, z) and (isOpen(x + 1, y, z) or isOpen(x - 1, y, z) or isOpen(x, y, z + 1) or isOpen(x, y, z - 1) or isOpen(x, y + 1, z)) then
					local place = self.Low + Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL
					if (place - position).Magnitude <= range then
						table.insert(found, place)
					end
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return (a - position).Magnitude < (b - position).Magnitude
	end)
	return table.move(found, 1, math.min(limit, #found), 1, {})
end

-- Height of the top of the ice at a position (world Y; the ground when bare or outside the field).
function MeltField.GetHeight(self: MeltField, position: Vector3): number
	local config = self.Config
	local at = (position - self.Low) / CELL
	local x, z = math.floor(at.X), math.floor(at.Z)
	if x >= 0 and x < config.CellsX and z >= 0 and z < config.CellsZ then
		if config.Basin and config.Basin.Cave then
			-- The floor: the first spot from below that is not full of rock.
			for y = 0, config.CellsY - 1 do
				local fill = buffer.readf32(self._groundFill, cellAt(config, x, y, z) * 4)
				if fill < 0.99 then
					return self.Low.Y + (y + fill + 0.5) * CELL
				end
			end
			return self.Low.Y
		end
		for y = config.CellsY - 1, 0, -1 do
			local index = cellAt(config, x, y, z)
			if buffer.readf32(self._left, index * 4) > 0 then
				return self.Low.Y + (y + buffer.readf32(self._start, index * 4)) * CELL
			end
			if (config.Basin or config.OnLand) and buffer.readf32(self._groundFill, index * 4) > 0 then
				return self.Low.Y + (y + buffer.readf32(self._groundFill, index * 4) + 0.5) * CELL -- terrain shows half a cell higher
			end
		end
	end
	return self.Low.Y
end

-- World Y of the bare ground at a position in a field on land, with or without ice on it. Nil where there is none in the box.
function MeltField.GetGround(self: MeltField, position: Vector3): number?
	local config = self.Config
	local at = (position - self.Low) / CELL
	local x, z = math.floor(at.X), math.floor(at.Z)
	if x < 0 or x >= config.CellsX or z < 0 or z >= config.CellsZ then
		return nil
	end
	for y = config.CellsY - 1, 0, -1 do
		local fill = buffer.readf32(self._groundFill, cellAt(config, x, y, z) * 4)
		if fill > 0 then
			return self.Low.Y + (y + fill + 0.5) * CELL
		end
	end
	return nil
end

-- True while there is ice in the column at a position.
function MeltField.HasIce(self: MeltField, position: Vector3): boolean
	local at = (position - self.Low) / CELL
	local x, z = math.floor(at.X), math.floor(at.Z)
	return x >= 0 and x < self.Config.CellsX and z >= 0 and z < self.Config.CellsZ and self:GetSurface(z * self.Config.CellsX + x) ~= nil
end

-- Share (0 to 1) of the ice that is left in a box, counted in cells. 0 for a box that never had any.
function MeltField.GetShareLeft(self: MeltField, low: Vector3, high: Vector3): number
	local config = self.Config
	local from, to = (low - self.Low) / CELL, (high - self.Low) / CELL
	local x0, x1 = cellRange(from.X, to.X, config.CellsX)
	local y0, y1 = cellRange(from.Y, to.Y, config.CellsY)
	local z0, z1 = cellRange(from.Z, to.Z, config.CellsZ)
	local all, left = 0, 0
	for z = z0, z1 do
		for y = y0, y1 do
			for x = x0, x1 do
				local index = cellAt(config, x, y, z)
				if buffer.readf32(self._start, index * 4) > 0 then
					all += 1
					if buffer.readf32(self._left, index * 4) > 0 then
						left += 1
					end
				end
			end
		end
	end
	return if all > 0 then left / all else 0
end

-- True while there is ice in a box (world). `first`: whether there was any at the start.
function MeltField.HasIceNear(self: MeltField, low: Vector3, high: Vector3, first: boolean?): boolean
	local fills = if first then self._start else self._left
	local config = self.Config
	local from, to = (low - self.Low) / CELL, (high - self.Low) / CELL
	local x0, x1 = cellRange(from.X, to.X, config.CellsX)
	local y0, y1 = cellRange(from.Y, to.Y, config.CellsY)
	local z0, z1 = cellRange(from.Z, to.Z, config.CellsZ)
	for z = z0, z1 do
		for y = y0, y1 do
			for x = x0, x1 do
				if buffer.readf32(fills, cellAt(config, x, y, z) * 4) > 0 then
					return true
				end
			end
		end
	end
	return false
end

-- Share of one of the two pieces destroyed.
function MeltField.GetPartMelted(self: MeltField, index: number): number
	local part = self.Parts[index]
	return if part.CellsLeft <= 0 then 1 else math.clamp(1 - part.HpLeft / part.HpTotal, 0, 0.999)
end

-- Share destroyed, 0 to 1. Exactly 1 only when nothing is left. Of two pieces, the one that is furthest.
function MeltField.GetMelted(self: MeltField): number
	if #self.Parts > 0 then
		return math.max(self:GetPartMelted(1), self:GetPartMelted(2))
	end
	return if self.CellsLeft <= 0 then 1 else math.min(1 - self.HpLeft / self.HpTotal, 0.999)
end

return MeltField
