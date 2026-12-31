--!strict
-- ShellCutter: bores holes through the models of the ice palace and the village (server only). When a cell of ice goes, every
-- model close to it loses a rough block of itself there (GeometryService:SubtractAsync), and the rest stands.
-- The parts themselves are only hidden: cut copies stand in for them, so a refrozen castle gets them back whole.
--   Add     a body: parts that are cut as one. Fine: too delicate to cut, it bursts when a hole gets to it.
--   Bore    a cell of ice went (by number)
--   Strike  a tool hit this spot: it wears through by itself, because the ice can lie well behind a wall
--   Close   takes bodies away for good; returns what was still standing of them, for effects
--   Match   the parts changed their looks: so do their copies
-- Holes are collected and cut a few times a second, a few bodies at a time.

local Debris = game:GetService("Debris")
local GeometryService = game:GetService("GeometryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MeltField = require(script.Parent.MeltField)

local CELL = MeltConfig.Cell
local GRID = 16 -- studs: bodies are looked up by where they are
local MARGIN = 5 -- studs around a body where a hole can still touch it
local REST = 0.05 -- seconds between two rounds of cutting
local AT_ONCE = 5 -- cuts running side by side
local MOST_HOLES = 14 -- in one cut: above this, holes close together become one bigger hole
local LEAST_SIZE = 3 -- studs: anything smaller bursts instead of being cut
local LEFTOVER = 7 -- studs: a body bursts when all the ice it had this close is gone
local LOOSE = 6 -- studs: a loose bit of a cut part is held by ice this close, or it is gone
local MOST_FALLING = 4 -- loose bits of one cut that come down in one piece; more of them just burst
local SPOT = 4 -- studs: hits this close together wear down the same spot
local SWAP = 0.07 -- seconds the old part stays in sight, until every client has the new one

type Hole = { At: Vector3, Size: number, Way: Vector3? } -- Way: a hole of a tool, bored in this direction
export type Body = {
	Parts: { BasePart },
	Stand: BasePart?, -- cut instead of the parts
	Size: number, -- of a hole
	Fine: boolean,
	Low: Vector3,
	High: Vector3,
	Now: { BasePart }?, -- the cut copies; nil while whole
	Holes: { Hole },
	Whole: number?, -- its mass at the first cut
	HadIce: boolean,
	Waiting: boolean,
	Closed: boolean,
}

local ShellCutter = {}
ShellCutter.__index = ShellCutter

local random = Random.new()

local function boxOf(part: BasePart): (Vector3, Vector3)
	local frame, size = part.ExtentsCFrame, part.ExtentsSize / 2
	local half = frame.RightVector:Abs() * size.X + frame.UpVector:Abs() * size.Y + frame.LookVector:Abs() * size.Z
	return frame.Position - half, frame.Position + half
end

local function keyOf(x: number, y: number, z: number): number
	return (x + 500) * 1000000 + (y + 500) * 1000 + z + 500
end

function ShellCutter.new(field: MeltField.MeltField)
	return setmetatable({
		_field = field,
		_places = field:GetPlaces(),
		_bodies = {} :: { Body },
		_near = {} :: { [number]: { Body } }, -- by grid cell
		_queue = {} :: { Body },
		_spots = {} :: { [Vector3]: number }, -- HP spent on each spot that was hit
		_running = false,
		_round = 0, -- goes up with every Restore
		OnHole = nil :: ((at: Vector3, size: number) -> ())?, -- a hole opens, or a small bit is gone: for effects
		OnBurst = nil :: ((parts: { BasePart }, fell: boolean) -> ())?,
	}, ShellCutter)
end

export type ShellCutter = typeof(ShellCutter.new((nil :: any) :: MeltField.MeltField))

function ShellCutter.Add(self: ShellCutter, parts: { BasePart }, stand: BasePart?, size: number, fine: boolean): Body
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in parts do
		local a, b = boxOf(part)
		low, high = low:Min(a), high:Max(b)
	end
	local span = high - low
	local small = math.max(span.X, span.Y, span.Z) < LEAST_SIZE
	local body: Body = { Parts = parts, Stand = stand, Size = size, Fine = fine or small, Low = low, High = high, Now = nil, Holes = {}, HadIce = self._field:HasIceNear(low - Vector3.one * LEFTOVER, high + Vector3.one * LEFTOVER, true), Waiting = false, Closed = false }
	table.insert(self._bodies, body)
	local from, to = (low - Vector3.one * MARGIN) // GRID, (high + Vector3.one * MARGIN) // GRID
	for x = from.X, to.X do
		for y = from.Y, to.Y do
			for z = from.Z, to.Z do
				local key = keyOf(x, y, z)
				self._near[key] = self._near[key] or {}
				table.insert(self._near[key], body)
			end
		end
	end
	return body
end

local function hide(part: BasePart)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
end

local function standing(body: Body): { BasePart }
	return body.Now or body.Parts
end

-- What a body still shows disappears. The clients get the parts for their effects, so copies go a little later.
local function clear(body: Body)
	for _, part in standing(body) do
		hide(part)
		if not table.find(body.Parts, part) then
			Debris:AddItem(part, 3)
		end
	end
	body.Now = {}
end

function ShellCutter.Close(_self: ShellCutter, bodies: { Body }): { BasePart }
	local parts: { BasePart } = {}
	for _, body in bodies do
		if not body.Closed then
			body.Closed = true
			table.move(standing(body), 1, #standing(body), #parts + 1, parts)
			clear(body)
		end
		table.clear(body.Holes)
	end
	return parts
end

local function burst(self: ShellCutter, body: Body)
	local parts = self:Close({ body })
	if #parts > 0 and self.OnBurst then
		self.OnBurst(parts, false)
	end
end

local function copyLooks(from: BasePart, to: BasePart)
	to.Name = from.Name
	to.Material = from.Material
	to.MaterialVariant = from.MaterialVariant
	to.Color = from.Color
	to.Reflectance = from.Reflectance
	to.CastShadow = from.CastShadow
	if to:IsA("PartOperation") then
		to.UsePartColor = true
	end
	if from:GetAttribute("Melts") then
		to:SetAttribute("Melts", true)
	end
end

function ShellCutter.Match(_self: ShellCutter, bodies: { Body })
	for _, body in bodies do
		if body.Now and not body.Closed then
			for _, part in body.Now do
				copyLooks(body.Parts[1], part)
			end
		end
	end
end

-- Many holes at once (a blast, or ice that fell): those in the same corner become one.
local function joinHoles(holes: { Hole }): { Hole }
	if #holes <= MOST_HOLES then
		return holes
	end
	local step = 0
	while true do
		local groups: { [Vector3]: { Sum: Vector3, Count: number, Size: number } } = {}
		local count = 0
		local grain = CELL * 2 ^ step
		for _, hole in holes do
			local key = hole.At // grain
			local group = groups[key]
			if not group then
				group = { Sum = Vector3.zero, Count = 0, Size = 0 }
				groups[key] = group
				count += 1
			end
			group.Sum += hole.At
			group.Size = math.max(group.Size, hole.Size)
			group.Count += 1
		end
		if count <= MOST_HOLES or step >= 4 then
			local result = {}
			for _, group in groups do
				table.insert(result, { At = group.Sum / group.Count, Size = group.Size + (grain - CELL) * math.min(group.Count / (grain / CELL) ^ 2, 1) })
			end
			return result
		end
		step += 1
	end
end

local function massOf(parts: { BasePart }): number
	local mass = 0
	for _, part in parts do
		mass += part.Mass
	end
	return mass
end

-- The share of these bodies that still stands, by their size.
function ShellCutter.GetStanding(_self: ShellCutter, bodies: { Body }): number
	local all, now = 0, 0
	for _, body in bodies do
		if body.Fine then
			continue
		end
		local span = body.High - body.Low
		local size = span.X * span.Y * span.Z
		all += size
		if body.Closed then
			continue
		end
		local whole = body.Whole
		now += if body.Now and whole and whole > 0 then size * math.min(massOf(body.Now) / whole, 1) else size
	end
	return if all > 0 then now / all else 0
end

local function cut(self: ShellCutter, body: Body)
	local round = self._round
	local holes = body.Holes
	body.Holes = {}
	body.Waiting = false
	if body.Closed or #holes == 0 then
		return
	end
	if body.Fine then
		burst(self, body)
		return
	end
	local blocks: { BasePart } = {}
	for _, hole in joinHoles(holes) do
		-- Turned at random: the edges look broken, not drilled.
		if hole.Way then
			-- Two square rods, one turned against the other: an uneven star, clean through the wall.
			local frame = CFrame.lookAlong(hole.At, hole.Way) * CFrame.Angles(0, 0, random:NextNumber(0, 1.57))
			for turn = 0, 1 do
				local block = Instance.new("Part")
				block.Size = Vector3.new(random:NextNumber(0.75, 1), random:NextNumber(0.75, 1), CastleConfig.Strike.Deep * (1 - turn * 0.15)) * hole.Size
				block.CFrame = frame * CFrame.Angles(random:NextNumber(-0.2, 0.2), random:NextNumber(-0.2, 0.2), turn * random:NextNumber(0.6, 0.95))
				table.insert(blocks, block)
			end
			continue
		end
		-- Two uneven ones make a ragged edge.
		for _ = 1, if #holes <= 6 then 2 else 1 do
			local block = Instance.new("Part")
			block.Size = Vector3.new(random:NextNumber(0.7, 1.1), random:NextNumber(0.7, 1.1), random:NextNumber(0.85, 1.1)) * hole.Size
			block.CFrame = CFrame.new(hole.At + random:NextUnitVector() * hole.Size * 0.12) * CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
			table.insert(blocks, block)
		end
	end
	local first = body.Now == nil
	local old = standing(body)
	local sources = if first and body.Stand then { body.Stand } else old
	local new: { BasePart } = {}
	local loose: { BasePart } = {}
	local parent = body.Parts[1].Parent
	for _, source in sources do
		local touched: { BasePart } = {}
		local low, high = boxOf(source)
		for _, block in blocks do
			local reach = block.Size.Magnitude * 0.5
			if (block.Position - block.Position:Max(low):Min(high)).Magnitude < reach then
				table.insert(touched, block)
			end
		end
		if #touched == 0 and not (first and body.Stand) then
			table.insert(new, source)
			continue
		end
		local ok, results = pcall(function()
			if #touched == 0 then
				return { source:Clone() }
			end
			return GeometryService:SubtractAsync(source, touched, { CollisionFidelity = Enum.CollisionFidelity.Default, SplitApart = true })
		end)
		if round ~= self._round or body.Closed then
			return
		end
		if not ok then
			continue -- it cannot be cut any further: the rest of it bursts
		end
		local all, biggest = 0, 0
		for _, result in results do
			local mass = (result :: BasePart).Mass
			all += mass
			biggest = math.max(biggest, mass)
		end
		for _, result in results do
			local part = result :: BasePart
			local a, b = boxOf(part)
			local size = b - a
			-- A bit that came loose stays only if there is ice near it.
			local main = part.Mass == biggest and biggest > all * 0.5
			local held = main or self._field:HasIceNear(a - Vector3.one * LOOSE, b + Vector3.one * LOOSE)
			if held and math.max(size.X, size.Y, size.Z) > 1.2 then
				copyLooks(body.Parts[1], part)
				part.Anchored = true
				part.CanTouch = false
				table.insert(new, part)
			elseif not held and #loose < MOST_FALLING and math.max(size.X, size.Y, size.Z) > 2.5 then
				copyLooks(body.Parts[1], part)
				part.Anchored = true
				part.CanTouch = false
				table.insert(loose, part)
			elseif not held and self.OnHole then
				self.OnHole((a + b) / 2, math.min(size.Magnitude * 0.6, 6))
			end
		end
	end
	for _, part in loose do
		-- The clients let a copy of it fall.
		hide(part)
		part.Parent = parent
		Debris:AddItem(part, 3)
		if self.OnBurst then
			self.OnBurst({ part }, true)
		end
	end
	for _, part in new do
		part.Parent = parent
	end
	body.Now = new
	body.Whole = body.Whole or massOf(new)
	self._field.Unsettled = true -- the wall may not carry any more
	if body.HadIce and not self._field:HasIceNear(body.Low - Vector3.one * LEFTOVER, body.High + Vector3.one * LEFTOVER) then
		burst(self, body)
	end
	for _, part in old do
		if not table.find(new, part) then
			part.CanCollide = false
			part.CanQuery = false
			task.delay(SWAP, function()
				if round == self._round then
					part.Transparency = 1
					if not first then
						part:Destroy()
					end
				end
			end)
		end
	end
end

local function work(self: ShellCutter)
	while #self._queue > 0 do
		local list = self._queue
		self._queue = {}
		local at = 0
		local open = 0
		local function lane()
			while at < #list do
				at += 1
				cut(self, list[at])
			end
			open -= 1
		end
		for _ = 1, math.min(AT_ONCE, #list) do
			open += 1
			task.spawn(lane)
		end
		repeat
			task.wait(REST)
		until open == 0
	end
	self._running = false
end

local function addHole(self: ShellCutter, body: Body, hole: Hole)
	table.insert(body.Holes, hole)
	if not body.Waiting then
		body.Waiting = true
		table.insert(self._queue, body)
	end
end

local function start(self: ShellCutter)
	if #self._queue > 0 and not self._running then
		self._running = true
		task.defer(work, self)
	end
end

function ShellCutter.Bore(self: ShellCutter, index: number)
	local at = self._places[index]
	local key = at // GRID
	for _, body in self._near[keyOf(key.X, key.Y, key.Z)] or {} do
		local away = (at - at:Max(body.Low):Min(body.High)).Magnitude
		if not body.Closed and away < math.min(body.Size * 0.55, MARGIN) then
			addHole(self, body, { At = at, Size = body.Size })
		end
	end
	start(self)
end

-- `through`: something flew through here; its hole is open at once.
function ShellCutter.Strike(self: ShellCutter, stroke: MeltConfig.Stroke, hp: number, through: boolean?)
	local config = CastleConfig.Strike
	if through then
		hp = math.max(hp, config.Stages[#config.Stages].Hp)
	end
	local spot = stroke.From // SPOT
	local before = self._spots[spot] or 0
	local spent = before + hp
	self._spots[spot] = spent
	local share = 0
	for _, stage in config.Stages do
		if before < stage.Hp and spent >= stage.Hp then
			share = stage.Size
		end
	end
	if share == 0 then
		return
	end
	local way = stroke.To - stroke.From
	local pointed = stroke.Way or way
	local bored = if pointed.Magnitude > 0.5 then pointed.Unit else nil
	local steps = math.min(math.ceil(way.Magnitude / 6), 12)
	for step = 0, steps do
		local along = if steps > 0 then step / steps else 0
		local radius = stroke.FromRadius + (stroke.ToRadius - stroke.FromRadius) * along
		local hole = { At = stroke.From + way * along, Size = math.clamp(radius * 2 * config.Share, config.Least, config.Most) * share, Way = bored }
		local opened = false
		local reach = Vector3.one * math.max(hole.Size * 0.55 - MARGIN, 0)
		local from, to = (hole.At - reach) // GRID, (hole.At + reach) // GRID
		local seen: { [Body]: boolean } = {}
		for x = from.X, to.X do
			for y = from.Y, to.Y do
				for z = from.Z, to.Z do
					for _, body in self._near[keyOf(x, y, z)] or {} do
						if not seen[body] and not body.Closed and (hole.At - hole.At:Max(body.Low):Min(body.High)).Magnitude < hole.Size * 0.5 then
							seen[body] = true
							opened = true
							addHole(self, body, hole)
						end
					end
				end
			end
		end
		if opened and self.OnHole then
			self.OnHole(hole.At, hole.Size)
		end
	end
	start(self)
end

-- Everything whole again. The parts themselves are shown by CastleShell.
function ShellCutter.Restore(self: ShellCutter)
	self._round += 1
	table.clear(self._spots)
	for _, body in self._bodies do
		for _, part in body.Now or {} do
			if not table.find(body.Parts, part) then
				part:Destroy()
			end
		end
		body.Now = nil
		body.Whole = nil
		body.Closed = false
		table.clear(body.Holes)
	end
end

return ShellCutter
