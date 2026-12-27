--!strict
-- MeltGlideController: draws melting ice on this client, a little on every frame. The server draws the terrain too, but
-- Roblox passes that on only about 4 times a second, which looks like missing frames. So the server also says how worn each
-- cell is (remote IceWorn, see MeltField.TakeWorn), and here the cells sink in and shrink away towards that.
--
-- Whenever the server's own picture arrives it replaces this one, so every frame starts with looking at the terrain and
-- putting back what differs. A cell is let go a while after it came to rest; by then the server shows the same.
-- Low Performance: every second frame, and only close by.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)

local MeltGlideController = {}

local CELL = MeltConfig.Cell
local SIZE = 8 -- cells along a tile, in all three directions
local LINGER = 1.6 -- seconds a cell is held after it came to rest
local RANGE, RANGE_LOW = 260, 90 -- studs from the camera
local MAX_TILES, MAX_TILES_LOW = 28, 8 -- the nearest ones; the rest shows the server's picture
local SAME = 0.6 / 255 -- the terrain stores a fill in 255 steps
local GONE = 2 ^ 31

type Cell = { X: number, Y: number, Z: number, Shown: number, Goal: number, Slot: number, Ice: number, Gone: boolean, Still: number? } -- Ice: its slot while it was ice. Shown -1: not looked up yet
type Tile = { Low: Vector3, Region: Region3, Cells: { [number]: Cell }, Middle: Vector3 }

local player = Players.LocalPlayer
local tiles: { [number]: { [number]: Tile } } = {} -- by zone, then by place

local function receive(message: buffer)
	local zoneId = buffer.readu8(message, 0)
	local config = MeltConfig.Fields[zoneId]
	if not config then
		return
	end
	if buffer.len(message) == 1 then
		tiles[zoneId] = {}
		return
	end
	local mine = tiles[zoneId] or {}
	tiles[zoneId] = mine
	local eye = workspace.CurrentCamera.CFrame.Position
	local range = if player:GetAttribute("LowPerformance") == true then RANGE_LOW else RANGE
	for at = 1, buffer.len(message) - 6, 6 do
		local index = buffer.readu32(message, at)
		local gone = index >= GONE
		if gone then
			index -= GONE
		end
		local x, rest = index % config.CellsX, index // config.CellsX
		local y, z = rest % config.CellsY, rest // config.CellsY
		local tx, ty, tz = x // SIZE, y // SIZE, z // SIZE
		local key = (tz * 1000 + ty) * 1000 + tx
		local tile = mine[key]
		if not tile then
			local low = config.Corner + Vector3.new(tx, ty, tz) * SIZE * CELL
			local middle = low + Vector3.one * SIZE * CELL / 2
			if (middle - eye).Magnitude > range then
				continue
			end
			tile = { Low = low, Region = Region3.new(low, low + Vector3.one * SIZE * CELL), Cells = {}, Middle = middle }
			mine[key] = tile
		end
		local cell = tile.Cells[index]
		if not cell then
			cell = { X = x % SIZE + 1, Y = y % SIZE + 1, Z = z % SIZE + 1, Shown = -1, Goal = 0, Slot = 0, Ice = 0, Gone = false, Still = nil }
			tile.Cells[index] = cell
		end
		cell.Goal = buffer.readu8(message, at + 4) / 255
		cell.Slot = buffer.readu8(message, at + 5)
		cell.Gone = gone
		if not gone then
			cell.Ice = cell.Slot
		end
		cell.Still = nil
	end
end

-- Moves every cell of a tile on by `dt` seconds (0: only puts the picture back). Returns false once there is nothing to hold.
local function draw(tile: Tile, dt: number, now: number): boolean
	local here = workspace.Terrain:ReadVoxelChannels(tile.Region, CELL, { "SolidMaterialIndex", "SolidOccupancy" }) :: any
	local slots, fills = here.SolidMaterialIndex, here.SolidOccupancy
	local ease = 1 - math.exp(-dt / MeltConfig.SinkSeconds)
	local vanish = dt / MeltConfig.VanishSeconds
	local changed, holding = false, false
	for index, cell in tile.Cells do
		local slotRow, fillRow = slots[cell.X][cell.Y], fills[cell.X][cell.Y]
		local slot, fill = slotRow[cell.Z], fillRow[cell.Z]
		if cell.Shown < 0 then
			cell.Shown = fill
			cell.Ice = if cell.Ice == 0 then slot else cell.Ice
		end
		local still = cell.Still
		if still then
			if now - still > LINGER then
				tile.Cells[index] = nil
				continue
			end
		elseif dt > 0 then
			local off = cell.Goal - cell.Shown
			if cell.Gone and off < 0 then
				cell.Shown = math.max(cell.Shown - vanish, cell.Goal)
			else
				cell.Shown += off * ease
			end
			if math.abs(cell.Goal - cell.Shown) < 0.004 then
				cell.Shown = cell.Goal
				cell.Still = now
			end
		end
		holding = true
		-- The ice keeps its own look until it is all gone; only then the ground under it shows.
		local wanted = if cell.Gone and cell.Shown > cell.Goal then cell.Ice else cell.Slot
		if slot ~= wanted or math.abs(fill - cell.Shown) > SAME then
			slotRow[cell.Z], fillRow[cell.Z] = wanted, cell.Shown
			changed = true
		end
	end
	if changed then
		workspace.Terrain:WriteVoxelChannels(tile.Region, CELL, { SolidMaterialIndex = slots, SolidOccupancy = fills } :: any)
	end
	return holding
end

local function drawAll(dt: number)
	local now = os.clock()
	local eye = workspace.CurrentCamera.CFrame.Position
	local most = if player:GetAttribute("LowPerformance") == true then MAX_TILES_LOW else MAX_TILES
	local count = 0
	for _, mine in tiles do
		for key, tile in mine do
			if draw(tile, dt, now) then
				count += 1
			else
				mine[key] = nil
			end
		end
	end
	while count > most do
		-- Too much at once: the farthest is left to the server's picture.
		local farthest, from, away = nil :: number?, nil :: { [number]: Tile }?, -1
		for _, mine in tiles do
			for key, tile in mine do
				local distance = (tile.Middle - eye).Magnitude
				if distance > away then
					farthest, from, away = key, mine, distance
				end
			end
		end
		if from and farthest then
			from[farthest] = nil
		end
		count -= 1
	end
end

function MeltGlideController.Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("IceWorn") :: RemoteEvent
	remote.OnClientEvent:Connect(receive)
	-- The first moment after the network step.
	RunService.PreAnimation:Connect(function()
		drawAll(0)
	end)
	-- First in the frame, so the aim and the camera see the same ice that is drawn.
	local waited = 0
	RunService:BindToRenderStep("MeltGlide", Enum.RenderPriority.First.Value, function(dt)
		waited += dt
		if player:GetAttribute("LowPerformance") == true and waited < 1 / 40 then
			return
		end
		local time = math.min(waited, 0.1)
		waited = 0
		drawAll(time)
	end)
end

return MeltGlideController
