--!strict
-- The true amount of snow and ice (server only), and the batched writes that copy it into Terrain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestConfig = require(ReplicatedStorage.TerrainTest.TestConfig)

local CELL = TestConfig.Cell
local SNOW = TestConfig.Snow
local ICE = TestConfig.Ice
local AIR = Enum.Material.Air
local terrain = workspace.Terrain

type Chunk = { Kind: string, X: number, Z: number }

local MeltField = {}

local depths = buffer.create(SNOW.CellsX * SNOW.CellsZ * 4) -- studs of snow in each column
local ice = buffer.create(ICE.CellsX * ICE.CellsY * ICE.CellsZ * 4) -- 0 to 1 for each cell
local spine: { [number]: boolean } = {} -- cells of rock
local startAmount = 0
local amount = 0

local queue: { Chunk } = {}
local queued: { [string]: boolean } = {}
local probeOn = false
local probeDirty = false

MeltField.CellsWritten = 0 -- running total, for the stats

local function snowIndex(x: number, z: number): number
	return (z * SNOW.CellsX + x) * 4
end

local function iceIndex(x: number, y: number, z: number): number
	return ((z * ICE.CellsY + y) * ICE.CellsX + x) * 4
end

local function markDirty(kind: string, x: number, z: number)
	local chunkX, chunkZ = x // TestConfig.ChunkCells, z // TestConfig.ChunkCells
	local key = `{kind}_{chunkX}_{chunkZ}`
	if not queued[key] then
		queued[key] = true
		table.insert(queue, { Kind = kind, X = chunkX, Z = chunkZ })
	end
end

local function getCell(kind: string, x: number, y: number, z: number): (Enum.Material, number)
	if kind == "Snow" then
		local fill = math.clamp((buffer.readf32(depths, snowIndex(x, z)) - y * CELL) / CELL, 0, 1)
		return if fill > 0 then Enum.Material.Snow else AIR, fill
	end
	local index = iceIndex(x, y, z)
	if spine[index] then
		return Enum.Material.Rock, 1
	end
	local fill = buffer.readf32(ice, index)
	return if fill > 0 then Enum.Material.Glacier else AIR, fill
end

local function writeChunk(chunk: Chunk)
	local field = if chunk.Kind == "Snow" then SNOW else ICE
	local size = TestConfig.ChunkCells
	local x0, z0 = chunk.X * size, chunk.Z * size
	local countX = math.min(size, field.CellsX - x0)
	local countZ = math.min(size, field.CellsZ - z0)
	local materials, fills = {}, {}
	for x = 1, countX do
		local materialsX, fillsX = {}, {}
		for y = 1, field.CellsY do
			local materialsY, fillsY = table.create(countZ), table.create(countZ)
			for z = 1, countZ do
				materialsY[z], fillsY[z] = getCell(chunk.Kind, x0 + x - 1, y - 1, z0 + z - 1)
			end
			materialsX[y], fillsX[y] = materialsY, fillsY
		end
		materials[x], fills[x] = materialsX, fillsX
	end
	local low = field.Corner + Vector3.new(x0, 0, z0) * CELL
	local high = low + Vector3.new(countX, field.CellsY, countZ) * CELL
	terrain:WriteVoxels(Region3.new(low, high), CELL, materials :: any, fills :: any)
	MeltField.CellsWritten += countX * field.CellsY * countZ
end

-- Writes the waiting changes, oldest first. Returns how many chunks are still waiting.
function MeltField.Flush(): number
	if probeDirty then
		probeDirty = false
		local low = TestConfig.ProbeCorner
		terrain:FillRegion(
			Region3.new(low, low + Vector3.one * CELL),
			CELL,
			if probeOn then Enum.Material.Glacier else AIR
		)
	end
	local count = math.min(#queue, TestConfig.MaxChunksPerFlush)
	for index = 1, count do
		local chunk = queue[index]
		queued[`{chunk.Kind}_{chunk.X}_{chunk.Z}`] = nil
		writeChunk(chunk)
	end
	if count > 0 then
		table.move(queue, count + 1, #queue + count, 1)
	end
	return #queue
end

function MeltField.ToggleProbe()
	probeOn = not probeOn
	probeDirty = true
end

function MeltField.GetMelted(): number
	return if startAmount > 0 then 1 - amount / startAmount else 0
end

-- Fills both fields again (also used at the start). The writes go through the normal queue.
function MeltField.Refill()
	amount = 0
	for z = 0, SNOW.CellsZ - 1 do
		for x = 0, SNOW.CellsX - 1 do
			local wave = math.clamp(math.noise(x / 7, z / 7, 3.7) + 0.5, 0, 1)
			local depth = SNOW.MinDepth + (SNOW.MaxDepth - SNOW.MinDepth) * wave
			buffer.writef32(depths, snowIndex(x, z), depth)
			amount += depth * CELL * CELL
			markDirty("Snow", x, z)
		end
	end
	for z = 0, ICE.CellsZ - 1 do
		for y = 0, ICE.CellsY - 1 do
			for x = 0, ICE.CellsX - 1 do
				local dx = (x + 0.5) / ICE.CellsX * 2 - 1
				local dy = (y + 0.5) / ICE.CellsY
				local dz = (z + 0.5) / ICE.CellsZ * 2 - 1
				local radius = math.sqrt(dx * dx + dy * dy + dz * dz)
				local index = iceIndex(x, y, z)
				local fill = 0
				if radius < ICE.SpineRadius then
					spine[index] = true
				else
					fill = math.clamp((0.95 + math.noise(x / 5, y / 5, z / 5) * 0.25 - radius) * 8, 0, 1)
				end
				buffer.writef32(ice, index, fill)
				amount += fill * CELL ^ 3
			end
			markDirty("Ice", 0, z)
		end
		for x = 0, ICE.CellsX - 1 do
			markDirty("Ice", x, z)
		end
	end
	startAmount = amount
end

-- One tool hit. Returns the amount removed, in cubic studs.
function MeltField.Hit(point: Vector3, tool: TestConfig.Tool): number
	local before = amount
	local radius = tool.Radius

	if tool.SnowPower > 0 then
		local at = (point - SNOW.Corner) / CELL
		local reach = radius / CELL
		for z = math.max(math.floor(at.Z - reach), 0), math.min(math.floor(at.Z + reach), SNOW.CellsZ - 1) do
			for x = math.max(math.floor(at.X - reach), 0), math.min(math.floor(at.X + reach), SNOW.CellsX - 1) do
				local share = 1 - ((x + 0.5 - at.X) ^ 2 + (z + 0.5 - at.Z) ^ 2) / reach ^ 2
				local index = snowIndex(x, z)
				local depth = buffer.readf32(depths, index)
				if share > 0 and depth > 0 then
					local left = depth - tool.SnowPower * share
					if left < 0.3 then
						left = 0
					end
					buffer.writef32(depths, index, left)
					amount -= (depth - left) * CELL * CELL
					markDirty("Snow", x, z)
				end
			end
		end
	end

	if tool.IcePower > 0 then
		local at = (point - ICE.Corner) / CELL
		local reach = radius / CELL
		for z = math.max(math.floor(at.Z - reach), 0), math.min(math.floor(at.Z + reach), ICE.CellsZ - 1) do
			for y = math.max(math.floor(at.Y - reach), 0), math.min(math.floor(at.Y + reach), ICE.CellsY - 1) do
				for x = math.max(math.floor(at.X - reach), 0), math.min(math.floor(at.X + reach), ICE.CellsX - 1) do
					local offset = Vector3.new(x + 0.5, y + 0.5, z + 0.5) - at
					local share = 1 - offset:Dot(offset) / reach ^ 2
					local index = iceIndex(x, y, z)
					local fill = buffer.readf32(ice, index)
					if share > 0 and fill > 0 then
						local left = fill - tool.IcePower * share
						if left < 0.08 then
							left = 0
						end
						buffer.writef32(ice, index, left)
						amount -= (fill - left) * CELL ^ 3
						markDirty("Ice", x, z)
					end
				end
			end
		end
	end
	return before - amount
end

-- For the fake players: the first ice met walking from the outside towards the middle, or nil.
function MeltField.FindIceSurface(angle: number, height: number): Vector3?
	local middle = ICE.Corner + Vector3.new(ICE.CellsX / 2, 0, ICE.CellsZ / 2) * CELL
	local outward = Vector3.new(math.cos(angle) * ICE.CellsX / 2, 0, math.sin(angle) * ICE.CellsZ / 2) * CELL
	for step = 20, 1, -1 do
		local point = middle + outward * (step / 20) + Vector3.new(0, height, 0)
		local cell = (point - ICE.Corner) / CELL
		local x, y, z = math.floor(cell.X), math.floor(cell.Y), math.floor(cell.Z)
		if x >= 0 and x < ICE.CellsX and y >= 0 and y < ICE.CellsY and z >= 0 and z < ICE.CellsZ then
			if buffer.readf32(ice, iceIndex(x, y, z)) > 0.2 then
				return point
			end
		end
	end
	return nil
end

function MeltField.GetSnowDepth(point: Vector3): number
	local cell = (point - SNOW.Corner) / CELL
	local x, z = math.floor(cell.X), math.floor(cell.Z)
	if x < 0 or x >= SNOW.CellsX or z < 0 or z >= SNOW.CellsZ then
		return 0
	end
	return buffer.readf32(depths, snowIndex(x, z))
end

return MeltField
