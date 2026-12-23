--!strict
-- MeltField: one zone's snow and ice as terrain (server only). It holds the true amounts. One hit can only take a small
-- share of any spot, so melting needs the tool to stay on it. It knows nothing about players: IceService checks hits and
-- pays for them. Every remove function returns the HP taken, so payouts and percent always match what really went.
--
-- How it looks is up to a MeltPicture, which animates towards the true amounts. Clients draw their own on every frame
-- from the changes sent to them (TakeMessages, GetState). The server draws a few times a second, only for what stands on it: each write to
-- the terrain makes Roblox send a whole 64-stud chunk of it to everyone.

local MaterialService = game:GetService("MaterialService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MeltPicture = require(ReplicatedStorage.Shared.Util.MeltPicture)

local CELL = MeltConfig.Cell

type Dirty = { X0: number, X1: number, Z0: number, Z1: number } -- the columns of a chunk to write again

export type Removed = { Snow: number, Ice: number, Position: Vector3 } -- HP, and the middle of what went
-- Hp is what this hit may still take. Outer: outside the brush, only used by what the brush can't.
type Target = { IsIce: boolean, Index: number, X: number, Z: number, Weight: number, Hp: number, Power: number?, Outer: boolean? }

local MeltField = {}
MeltField.__index = MeltField

local function build(config: MeltConfig.Field)
	local columns = config.CellsX * config.CellsZ
	local cells = columns * config.CellsY
	local picture = MeltPicture.new(config)
	local self = setmetatable({
		Config = config,
		Low = config.Corner,
		High = config.Corner + Vector3.new(config.CellsX, config.CellsY, config.CellsZ) * CELL,
		HpTotal = 0,
		HpLeft = 0,
		CellsLeft = 0, -- snow columns and ice cells that still hold something
		Picture = picture,
		_depths = picture.Depths, -- shared: the picture follows these
		_startDepths = picture.StartDepths,
		_ice = picture.Ice,
		_startIce = picture.StartIce,
		_isIce = picture.IsIce, -- by column
		_fast = false, -- whether the change being handled is a plow or a blast
		_changed = {} :: { [number]: boolean }, -- by column: not sent yet, and whether it is fast
		_reset = false,
		_serial = 0, -- of the last message
		_writeIn = 0, -- seconds until the server draws again near somebody
		_farWriteIn = 0, -- ... and everywhere
		_snowHp = 0, -- HP of one stud of depth in one column
		_iceHp = 0, -- HP of one full cell
		_dirty = {} :: { [number]: Dirty }, -- by chunk
	}, MeltField)
	buffer.fill(self._depths, 0, 0, columns * 4)
	buffer.fill(self._ice, 0, 0, cells * 4)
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
	local dirty = self._dirty[key]
	if dirty then
		dirty.X0, dirty.X1 = math.min(dirty.X0, x), math.max(dirty.X1, x)
		dirty.Z0, dirty.Z1 = math.min(dirty.Z0, z), math.max(dirty.Z1, z)
	else
		self._dirty[key] = { X0 = x, X1 = x, Z0 = z, Z1 = z }
	end
end

-- The true amount of a column changed: from now on its picture moves there, here and on the clients.
local function startMoving(self: MeltField, index: number)
	self.Picture:Follow(index, self._fast)
	self._changed[index] = self._fast or self._changed[index] or false
end

-- The looks of snow and ice and of ground that was just uncovered: each step has its own terrain material slot.
local surfacesReady = false
local function setUpSurfaces()
	if surfacesReady then
		return
	end
	surfacesReady = true
	local terrain = workspace.Terrain
	for _, look in { MeltConfig.SnowLook, MeltConfig.IceLook } do
		local variant = MaterialService:FindFirstChild(look.Variant, true)
		local usable = variant ~= nil and variant:IsA("MaterialVariant") and variant.BaseMaterial == look.Base
		for step = 0, look.Steps - 1 do
			terrain:SetMaterialSlot(look.Slot + step, look.Base, if usable then look.Variant else "", look.From:Lerp(look.To, step / (look.Steps - 1)))
		end
	end
	for _, frost in MeltConfig.FrostGround do
		local color = terrain:GetMaterialColor(frost.Base)
		for step = 0, MeltConfig.FrostSteps - 1 do
			terrain:SetMaterialSlot(frost.Slot + step, frost.Base, "", MeltConfig.FrostColor:Lerp(color, (step + 1) / (MeltConfig.FrostSteps + 1)))
		end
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
				-- Long drifts, as if blown by the wind, on top of slow hills.
				local along, across = x * 0.92 + z * 0.39, z * 0.92 - x * 0.39
				local drift = 1 - math.abs(math.noise(along / 11, across / 4.2, 8.3)) * 2.4
				local wave = math.clamp((math.noise(x / 9, z / 9, 3.7) + 0.5) * 0.55 + math.clamp(drift, 0, 1) * 0.45, 0, 1)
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
			buffer.writeu8(self.Picture.Ground, index, ground.SolidMaterialIndex[x + 1][1][z + 1])
			for _, frost in MeltConfig.FrostGround do
				if frost.Base == ground.SolidMaterial[x + 1][1][z + 1] then
					buffer.writeu8(self.Picture.Frost, index, frost.Slot)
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
	self.Picture:Snap()
	table.clear(self._changed)
	self._reset = true
	self._writeIn = 0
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

local function isSomebodyNear(self: MeltField, dirty: Dirty): boolean
	local reach = MeltConfig.ServerNearStuds
	local low = self.Low + Vector3.new(dirty.X0 * CELL - reach, 0, dirty.Z0 * CELL - reach)
	local high = self.Low + Vector3.new((dirty.X1 + 1) * CELL + reach, 0, (dirty.Z1 + 1) * CELL + reach)
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character.PrimaryPart
		if root then
			local at = root.Position
			if at.X > low.X and at.X < high.X and at.Z > low.Z and at.Z < high.Z then
				return true
			end
		end
	end
	return false
end

-- Moves the picture on by `dt` seconds and now and then draws it.
function MeltField.Flush(self: MeltField, dt: number)
	local width = self.Config.CellsX
	if not self.Picture:IsStill() then
		self.Picture:Step(dt, function(index)
			markDirty(self, index % width, index // width)
		end)
	end
	self._writeIn -= dt
	self._farWriteIn -= dt
	if self._writeIn > 0 or next(self._dirty) == nil then
		return
	end
	self._writeIn = 1 / MeltConfig.ServerDrawsPerSecond
	local everywhere = self._farWriteIn <= 0
	if everywhere then
		self._farWriteIn = 1 / MeltConfig.ServerFarDrawsPerSecond
	end
	for key, dirty in self._dirty do
		if not everywhere and not isSomebodyNear(self, dirty) then
			continue
		end
		self._dirty[key] = nil
		local slots, fills = self.Picture:Draw(dirty.X0, dirty.X1, dirty.Z0, dirty.Z1)
		local region = self.Picture:GetRegion(dirty.X0, dirty.X1, dirty.Z0, dirty.Z1)
		workspace.Terrain:WriteVoxelChannels(region, CELL, { SolidMaterialIndex = slots, SolidOccupancy = fills } :: any)
	end
end

-- What changed since the last call, for every client (see MeltPicture.PackChanges).
function MeltField.TakeMessages(self: MeltField, zoneId: number): { buffer }
	local messages = {}
	local function add(kind: number, columns: { number })
		self._serial += 1
		table.insert(messages, self.Picture:PackChanges(zoneId, kind, self._serial, columns))
	end
	if self._reset then
		self._reset = false
		add(MeltPicture.Kinds.Reset, {})
	end
	if next(self._changed) ~= nil then
		local slow, fast = {}, {}
		for index, isFast in self._changed do
			table.insert(if isFast then fast else slow, index)
		end
		table.clear(self._changed)
		if #slow > 0 then
			add(MeltPicture.Kinds.Melt, slow)
		end
		if #fast > 0 then
			add(MeltPicture.Kinds.Fast, fast)
		end
	end
	return messages
end

-- For a client that starts to draw this zone.
function MeltField.GetState(self: MeltField): MeltPicture.State
	return self.Picture:GetState(self._serial)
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
	end
	buffer.writef32(amounts, target.Index * 4, after)
	startMoving(self, column(self, target.X, target.Z))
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

-- One tool or pet hit: spreads `damage` HP over the snow and ice in the stroke, most along its middle. No spot loses more
-- than `maxShare` (0 to 1) of its first amount, and the rim only the brush's Edge of that, so a bowl forms. HP that can't be
-- used goes to the neighbours, then to a wider ring (Spill), so a strong tool melts a bigger patch, not a spot at once.
-- `fast` for a blast.
function MeltField.Hit(self: MeltField, brush: MeltConfig.Brush, stroke: MeltConfig.Stroke, damage: number, maxShare: number, fast: boolean?): Removed
	self._fast = fast == true
	local config = self.Config
	local from, to = (stroke.From - self.Low) / CELL, (stroke.To - self.Low) / CELL
	local fromRadius, toRadius = stroke.FromRadius / CELL, stroke.ToRadius / CELL
	local spill, edge = brush.Spill or MeltConfig.SpillReach, brush.Edge or 0.5
	local snowPower, icePower = brush.SnowPower or 1, brush.IcePower or 1
	local way = to - from
	local flatWay = Vector3.new(way.X, 0, way.Z)
	local wayLength, flatLength = way:Dot(way), flatWay:Dot(flatWay)
	local targets: { Target } = {}
	-- `distance` is squared, in cells, from the stroke's middle line, where its radius is `radius`.
	local function add(isIce: boolean, index: number, x: number, z: number, distance: number, radius: number, amount: number, start: number, perUnit: number)
		local outer = distance >= radius ^ 2
		local weight = 1 - distance / (if outer then radius * spill else radius) ^ 2
		if weight > 0 and amount > 0 then
			local power = if isIce then icePower else snowPower
			local hp = math.min(start * math.min(maxShare * power, 1) * (edge + (1 - edge) * weight), amount) * perUnit
			table.insert(targets, { IsIce = isIce, Index = index, X = x, Z = z, Weight = weight, Hp = hp, Power = power, Outer = outer })
		end
	end
	local reach = math.max(fromRadius, toRadius) * spill
	local x0, x1 = cellRange(math.min(from.X, to.X) - reach, math.max(from.X, to.X) + reach, config.CellsX)
	local y0, y1 = cellRange(math.min(from.Y, to.Y) - reach, math.max(from.Y, to.Y) + reach, config.CellsY)
	local z0, z1 = cellRange(math.min(from.Z, to.Z) - reach, math.max(from.Z, to.Z) + reach, config.CellsZ)
	for z = z0, z1 do
		for x = x0, x1 do
			local index = column(self, x, z)
			if self._isIce[index] then
				for y = y0, y1 do
					local at4 = cell(self, x, y, z)
					local amount = buffer.readf32(self._ice, at4 * 4)
					if amount > 0 then
						local offset = Vector3.new(x + 0.5, y + 0.5, z + 0.5) - from
						local along = if wayLength > 0 then math.clamp(offset:Dot(way) / wayLength, 0, 1) else 0
						local aside = offset - way * along
						add(true, at4, x, z, aside:Dot(aside), fromRadius + (toRadius - fromRadius) * along, amount, buffer.readf32(self._startIce, at4 * 4), self._iceHp)
					end
				end
			else
				local depth = buffer.readf32(self._depths, index * 4)
				if depth > 0 then
					local offset = Vector3.new(x + 0.5 - from.X, 0, z + 0.5 - from.Z)
					local along = if flatLength > 0 then math.clamp(offset:Dot(flatWay) / flatLength, 0, 1) else 0
					local aside = offset - flatWay * along
					local radius = fromRadius + (toRadius - fromRadius) * along
					-- Snow far below the stroke is out of reach; under the surface all of it counts.
					if from.Y + way.Y * along - depth / CELL <= math.max(radius * spill, 1) then
						add(false, index, x, z, aside:Dot(aside), radius, depth, buffer.readf32(self._startDepths, index * 4), self._snowHp)
					end
				end
			end
		end
	end

	local removed: Removed = { Snow = 0, Ice = 0, Position = stroke.From }
	local sum, goneAll = Vector3.zero, 0
	local left = damage
	for round = 1, 5 do
		local outerToo = round > 3
		local weights = 0
		for _, target in targets do
			if target.Hp > 0 and (outerToo or not target.Outer) then
				weights += target.Weight
			end
		end
		if left <= damage * 0.001 then
			break
		end
		local budget = left
		for _, target in targets do
			if target.Hp > 0 and (outerToo or not target.Outer) then
				local power = target.Power or 1
				local wanted = math.min(budget * target.Weight / weights * power, target.Hp)
				local gone = take(self, target, wanted)
				left -= wanted / power
				goneAll += gone
				sum += Vector3.new(target.X + 0.5, 0, target.Z + 0.5) * gone
				if target.IsIce then
					removed.Ice += gone
				else
					removed.Snow += gone
				end
			end
		end
	end
	-- A long stroke drops its chunks where it melted most, not at your feet.
	if goneAll > 0 and wayLength > 0 then
		local middle = sum / goneAll
		removed.Position = self.Low + Vector3.new(middle.X * CELL, stroke.From.Y - self.Low.Y, middle.Z * CELL)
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
	self._fast = false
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
-- passes `test(position of the column's surface)`. A test may also answer with a number, 0 to 1: this much of the share.
function MeltField.RemoveShare(self: MeltField, center: Vector3, radius: number, snowShare: number, iceShare: number, test: (Vector3) -> boolean | number): Removed
	self._fast = true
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
			local answer = if surface then test(surface) else false
			local part = if type(answer) == "number" then answer elseif answer then 1 else 0
			if surface and part > 0 then
				local gone = 0
				local index = column(self, x, z)
				if self._isIce[index] then
					for y = 0, config.CellsY - 1 do
						local at4 = cell(self, x, y, z)
						local fill = buffer.readf32(self._ice, at4 * 4)
						local start = buffer.readf32(self._startIce, at4 * 4)
						if iceShare > 0 and fill > 0 then
							local hp = math.min(start * iceShare * part, fill) * self._iceHp
							gone += take(self, { IsIce = true, Index = at4, X = x, Z = z, Weight = 1, Hp = hp }, hp)
						end
					end
					removed.Ice += gone
				elseif snowShare > 0 then
					local depth = buffer.readf32(self._depths, index * 4)
					local start = buffer.readf32(self._startDepths, index * 4)
					local hp = math.min(start * snowShare * part, depth) * self._snowHp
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
	self._fast = false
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
						startMoving(self, index)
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

-- Height of the snow or ice you see at a position (world Y; the ground when bare or outside the field).
function MeltField.GetHeight(self: MeltField, position: Vector3): number
	local at = (position - self.Low) / CELL
	local x, z = math.floor(at.X), math.floor(at.Z)
	if x < 0 or x >= self.Config.CellsX or z < 0 or z >= self.Config.CellsZ then
		return self.Low.Y
	end
	local index = column(self, x, z)
	local height = buffer.readf32(self.Picture.ShownDepths, index * 4)
	if self._isIce[index] then
		for y = 0, self.Config.CellsY - 1 do
			local fill = buffer.readf32(self.Picture.ShownIce, cell(self, x, y, z) * 4)
			if fill > 0 then
				height = (y + fill) * CELL
			end
		end
	end
	return self.Low.Y + height
end

-- Share melted, 0 to 1. Exactly 1 only when nothing is left.
function MeltField.GetMelted(self: MeltField): number
	return if self.CellsLeft <= 0 then 1 else math.min(1 - self.HpLeft / self.HpTotal, 0.999)
end

return MeltField
