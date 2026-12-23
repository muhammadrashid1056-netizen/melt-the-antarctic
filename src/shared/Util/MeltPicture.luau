--!strict
-- MeltPicture: what a zone's snow and ice look like while they melt. The server (MeltField) and every client
-- (MeltViewController) run the same picture: given the true amounts, each spot follows on a soft spring that settles in
-- about MeltConfig.SettleSeconds, its colour deepens in small steps, and uncovered ground fades in from frosty to dry.
--
-- Each column of cells is either snow (a depth in studs) or ice (a fill of 0 to 1 per cell).
--
-- Roblox draws a full cell's surface half a cell above its top. The map's ground is therefore half-filled cells just
-- below the field (surface at Corner.Y), and snow is drawn from that layer up: its surface is exactly at its depth.
-- Terrain is one smooth skin, so a bare column next to snow is pulled up at that side. Drawn as ground, the ground itself
-- would seem to bend. So a bare column that touches snow or ice is drawn as wet snow (the rim), and the ground beyond it
-- is flat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)

local CELL = MeltConfig.Cell
local AIR = 0
local RIM_SLOT = MeltConfig.SnowLook.Slot + MeltConfig.SnowLook.Steps - 1
-- An emptying spot aims a little below empty, so its last bit goes at a steady pace instead of lingering.
local BELOW_EMPTY_SNOW = 0.15 -- studs
local BELOW_EMPTY_ICE = 0.05 -- share of a cell

-- What a client needs to draw a zone it did not build. Amounts are packed: snow in 1/256 stud, ice in 1/255 cell.
export type State = { Serial: number, Ground: buffer, Frost: buffer, StartDepths: buffer, StartIce: buffer, Depths: buffer, Ice: buffer }

local MeltPicture = {}
MeltPicture.__index = MeltPicture

local function build(config: MeltConfig.Field)
	local columns = config.CellsX * config.CellsZ
	local cells = columns * config.CellsY
	return setmetatable({
		Config = config,
		IsIce = {} :: { [number]: boolean },
		Ground = buffer.create(columns), -- the slot under the snow (0, air, on a flat part)
		Frost = buffer.create(columns), -- the first slot of that ground's frosty looks, 0 for none
		StartDepths = buffer.create(columns * 4),
		StartIce = buffer.create(cells * 4),
		Depths = buffer.create(columns * 4), -- true amounts: where the picture goes
		Ice = buffer.create(cells * 4),
		ShownDepths = buffer.create(columns * 4), -- what is drawn, and what you stand on
		ShownIce = buffer.create(cells * 4),
		_depthSpeeds = buffer.create(columns * 4),
		_iceSpeeds = buffer.create(cells * 4),
		_moving = {} :: { [number]: number }, -- by column: how stiff its spring is
		_fading = {} :: { [number]: number }, -- by column: 1 just uncovered, 0 its own ground
		_covered = {} :: { [number]: boolean }, -- by column: still shows snow or ice
	}, MeltPicture)
end

export type MeltPicture = typeof(build((nil :: any) :: MeltConfig.Field))

function MeltPicture.new(config: MeltConfig.Field): MeltPicture
	return build(config)
end

local function cellAt(self: MeltPicture, index: number, y: number): number
	local width = self.Config.CellsX
	return ((index // width) * self.Config.CellsY + y) * width + index % width
end

local function isCovered(self: MeltPicture, index: number): boolean
	if not self.IsIce[index] then
		return buffer.readf32(self.ShownDepths, index * 4) > 0
	end
	for y = 0, self.Config.CellsY - 1 do
		if buffer.readf32(self.ShownIce, cellAt(self, index, y) * 4) > 0 then
			return true
		end
	end
	return false
end

-- Calls `visit` for a column and the up to 8 around it.
local function around(self: MeltPicture, index: number, visit: (number) -> ())
	local width, depth = self.Config.CellsX, self.Config.CellsZ
	local x, z = index % width, index // width
	for nearZ = math.max(z - 1, 0), math.min(z + 1, depth - 1) do
		for nearX = math.max(x - 1, 0), math.min(x + 1, width - 1) do
			visit(nearZ * width + nearX)
		end
	end
end

local function isRim(self: MeltPicture, index: number): boolean
	local width, depth = self.Config.CellsX, self.Config.CellsZ
	local x, z = index % width, index // width
	for nearZ = math.max(z - 1, 0), math.min(z + 1, depth - 1) do
		for nearX = math.max(x - 1, 0), math.min(x + 1, width - 1) do
			if self._covered[nearZ * width + nearX] then
				return true
			end
		end
	end
	return false
end

-- Shows the true amounts at once.
function MeltPicture.Snap(self: MeltPicture)
	buffer.copy(self.ShownDepths, 0, self.Depths)
	buffer.copy(self.ShownIce, 0, self.Ice)
	buffer.fill(self._depthSpeeds, 0, 0)
	buffer.fill(self._iceSpeeds, 0, 0)
	table.clear(self._moving)
	table.clear(self._fading)
	for index = 0, self.Config.CellsX * self.Config.CellsZ - 1 do
		self._covered[index] = isCovered(self, index)
	end
end

-- A column's true amount changed: its picture starts to follow. `fast` for plows and blasts.
function MeltPicture.Follow(self: MeltPicture, index: number, fast: boolean)
	-- A spring without overshoot is within 2% after about 5.8 / stiffness seconds.
	local stiffness = 5.8 / (if fast then MeltConfig.BlastSettleSeconds else MeltConfig.SettleSeconds)
	self._moving[index] = math.max(self._moving[index] or 0, stiffness)
end

-- Moves one shown amount on. Returns whether it is still on its way.
local function spring(shownBuffer: buffer, speedBuffer: buffer, at: number, amount: number, belowEmpty: number, close: number, stiffness: number, dt: number): boolean
	local shown, speed = buffer.readf32(shownBuffer, at), buffer.readf32(speedBuffer, at)
	if shown == amount and speed == 0 then
		return false
	end
	local goal = if amount <= 0 then -belowEmpty else amount
	local away = shown - goal
	local fade = math.exp(-stiffness * dt)
	local push = (speed + stiffness * away) * dt
	shown = goal + (away + push) * fade
	speed = (speed - stiffness * push) * fade
	local moving = true
	if amount <= 0 and shown <= 0 then
		shown, speed, moving = 0, 0, false
	elseif amount > 0 and math.abs(shown - amount) < close and math.abs(speed) < close * 4 then
		shown, speed, moving = amount, 0, false
	end
	buffer.writef32(shownBuffer, at, math.max(shown, 0))
	buffer.writef32(speedBuffer, at, speed)
	return moving
end

-- Moves the picture on by `dt` seconds and calls `changed` for every column that has to be drawn again.
function MeltPicture.Step(self: MeltPicture, dt: number, changed: (number) -> ())
	for index, left in self._fading do
		local now = left - dt / MeltConfig.FrostFadeSeconds
		if math.ceil(now * MeltConfig.FrostSteps) ~= math.ceil(left * MeltConfig.FrostSteps) then
			changed(index)
		end
		self._fading[index] = if now > 0 then now else nil
	end
	local flipped: { number } = {}
	for index, stiffness in self._moving do
		local moving = false
		if self.IsIce[index] then
			for y = 0, self.Config.CellsY - 1 do
				local at = cellAt(self, index, y) * 4
				moving = spring(self.ShownIce, self._iceSpeeds, at, buffer.readf32(self.Ice, at), BELOW_EMPTY_ICE, 0.004, stiffness, dt) or moving
			end
		else
			moving = spring(self.ShownDepths, self._depthSpeeds, index * 4, buffer.readf32(self.Depths, index * 4), BELOW_EMPTY_SNOW, 0.01, stiffness, dt)
		end
		if not moving then
			self._moving[index] = nil
		end
		changed(index)
		local covered = isCovered(self, index)
		if covered ~= self._covered[index] then
			self._covered[index] = covered
			table.insert(flipped, index)
		end
	end
	-- Around a column that became bare (or white again), others gain or lose their rim.
	for _, index in flipped do
		around(self, index, function(near)
			if not self._covered[near] then
				self._fading[near] = if isRim(self, near) then nil else 1
				changed(near)
			end
		end)
	end
end

function MeltPicture.IsStill(self: MeltPicture): boolean
	return next(self._moving) == nil and next(self._fading) == nil
end

-- The look of a spot with this share (0 to 1) of its first amount left.
local function slotOf(look: MeltConfig.Look, left: number): number
	return look.Slot + math.clamp(math.floor((1 - left) * look.Steps), 0, look.Steps - 1)
end

function MeltPicture.GetIceSlot(left: number): number
	return slotOf(MeltConfig.IceLook, left)
end

local function groundSlot(self: MeltPicture, index: number): number
	local ground = buffer.readu8(self.Ground, index)
	if ground == AIR then
		return AIR
	end
	if isRim(self, index) then
		return RIM_SLOT
	end
	local frost, left = buffer.readu8(self.Frost, index), self._fading[index]
	if left and frost > 0 then
		return frost + math.clamp(MeltConfig.FrostSteps - math.ceil(left * MeltConfig.FrostSteps), 0, MeltConfig.FrostSteps - 1)
	end
	return ground
end

-- The box of terrain for columns x0 to x1 and z0 to z1, one layer of ground included.
function MeltPicture.GetRegion(self: MeltPicture, x0: number, x1: number, z0: number, z1: number): Region3
	local corner = self.Config.Corner
	return Region3.new(corner + Vector3.new(x0, -1, z0) * CELL, corner + Vector3.new(x1 + 1, self.Config.CellsY, z1 + 1) * CELL)
end

-- The terrain for that box: material slots and fills by x, y, z.
function MeltPicture.Draw(self: MeltPicture, x0: number, x1: number, z0: number, z1: number): ({ { { number } } }, { { { number } } })
	local layers = self.Config.CellsY + 1 -- layer 1 is the ground just below the field
	local countZ = z1 - z0 + 1
	local slots, fills = {}, {}
	for x = 1, x1 - x0 + 1 do
		local slotsX, fillsX = table.create(layers), table.create(layers)
		for y = 1, layers do
			slotsX[y], fillsX[y] = table.create(countZ, AIR), table.create(countZ, 0)
		end
		for z = 1, countZ do
			local index = (z0 + z - 1) * self.Config.CellsX + x0 + x - 1
			local depth = if self.IsIce[index] then 0 else buffer.readf32(self.ShownDepths, index * 4)
			local ground = buffer.readu8(self.Ground, index)
			if depth > 0 then
				local slot = slotOf(MeltConfig.SnowLook, depth / math.max(buffer.readf32(self.StartDepths, index * 4), 0.01))
				-- On a flat part there is no terrain ground to rise from.
				local total = depth / CELL + (if ground == AIR then 1 else 0.5)
				for y = (if ground == AIR then 2 else 1), layers do
					local fill = math.clamp(total - (y - 1), 0, 1)
					if fill <= 0 then
						break
					end
					slotsX[y][z], fillsX[y][z] = slot, fill
				end
			elseif ground ~= AIR then
				slotsX[1][z], fillsX[1][z] = groundSlot(self, index), 0.5
			end
			if self.IsIce[index] then
				for y = 2, layers do
					local at = cellAt(self, index, y - 2) * 4
					local fill = buffer.readf32(self.ShownIce, at)
					if fill > 0 then
						slotsX[y][z] = slotOf(MeltConfig.IceLook, fill / math.max(buffer.readf32(self.StartIce, at), 0.01))
						fillsX[y][z] = fill
					end
				end
			end
		end
		slots[x], fills[x] = slotsX, fillsX
	end
	return slots, fills
end

local function packDepths(from: buffer, count: number): buffer
	local packed = buffer.create(count * 2)
	for index = 0, count - 1 do
		buffer.writeu16(packed, index * 2, math.floor(buffer.readf32(from, index * 4) * 256 + 0.5))
	end
	return packed
end

local function packIce(from: buffer, count: number): buffer
	local packed = buffer.create(count)
	for index = 0, count - 1 do
		buffer.writeu8(packed, index, math.floor(buffer.readf32(from, index * 4) * 255 + 0.5))
	end
	return packed
end

-- Server: everything a client needs to draw this zone from now on.
function MeltPicture.GetState(self: MeltPicture, serial: number): State
	local columns = self.Config.CellsX * self.Config.CellsZ
	local cells = columns * self.Config.CellsY
	return {
		Serial = serial,
		Ground = self.Ground,
		Frost = self.Frost,
		StartDepths = packDepths(self.StartDepths, columns),
		StartIce = packIce(self.StartIce, cells),
		Depths = packDepths(self.Depths, columns),
		Ice = packIce(self.Ice, cells),
	}
end

-- Client: takes over a state from the server, without animating.
function MeltPicture.SetState(self: MeltPicture, state: State)
	buffer.copy(self.Ground, 0, state.Ground)
	buffer.copy(self.Frost, 0, state.Frost)
	table.clear(self.IsIce)
	for index = 0, self.Config.CellsX * self.Config.CellsZ - 1 do
		buffer.writef32(self.StartDepths, index * 4, buffer.readu16(state.StartDepths, index * 2) / 256)
		buffer.writef32(self.Depths, index * 4, buffer.readu16(state.Depths, index * 2) / 256)
		for y = 0, self.Config.CellsY - 1 do
			local at = cellAt(self, index, y)
			local start = buffer.readu8(state.StartIce, at)
			if start > 0 then
				self.IsIce[index] = true
			end
			buffer.writef32(self.StartIce, at * 4, start / 255)
			buffer.writef32(self.Ice, at * 4, buffer.readu8(state.Ice, at) / 255)
		end
	end
	self:Snap()
end

-- Changes are sent as: zone (1 byte), kind (1), serial (4), then per column its number (2) and its amount: snow 2 bytes,
-- ice 1 byte per cell.
MeltPicture.HeaderSize = 6
MeltPicture.Kinds = { Melt = 0, Fast = 1, Reset = 2 }

-- Server: the given columns as one message.
function MeltPicture.PackChanges(self: MeltPicture, zoneId: number, kind: number, serial: number, columns: { number }): buffer
	local size = MeltPicture.HeaderSize
	for _, index in columns do
		size += 2 + (if self.IsIce[index] then self.Config.CellsY else 2)
	end
	local message = buffer.create(size)
	buffer.writeu8(message, 0, zoneId)
	buffer.writeu8(message, 1, kind)
	buffer.writeu32(message, 2, serial)
	local at = MeltPicture.HeaderSize
	for _, index in columns do
		buffer.writeu16(message, at, index)
		at += 2
		if self.IsIce[index] then
			for y = 0, self.Config.CellsY - 1 do
				buffer.writeu8(message, at, math.floor(buffer.readf32(self.Ice, cellAt(self, index, y) * 4) * 255 + 0.5))
				at += 1
			end
		else
			buffer.writeu16(message, at, math.floor(buffer.readf32(self.Depths, index * 4) * 256 + 0.5))
			at += 2
		end
	end
	return message
end

-- Client: takes the new amounts from a message and starts to follow them.
function MeltPicture.ApplyChanges(self: MeltPicture, message: buffer)
	local fast = buffer.readu8(message, 1) == MeltPicture.Kinds.Fast
	local at, size = MeltPicture.HeaderSize, buffer.len(message)
	while at < size do
		local index = buffer.readu16(message, at)
		at += 2
		if self.IsIce[index] then
			for y = 0, self.Config.CellsY - 1 do
				buffer.writef32(self.Ice, cellAt(self, index, y) * 4, buffer.readu8(message, at) / 255)
				at += 1
			end
		else
			buffer.writef32(self.Depths, index * 4, buffer.readu16(message, at) / 256)
			at += 2
		end
		self:Follow(index, fast)
	end
end

return MeltPicture
