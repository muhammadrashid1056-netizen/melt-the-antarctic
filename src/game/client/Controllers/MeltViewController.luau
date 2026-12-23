--!strict
-- MeltViewController: draws melting snow and ice on this client, a little on every frame. The server sends true amounts
-- (remote MeltAmounts); a MeltPicture animates them.
--
-- The server also draws the field, a few times a second, because the character has to stand on it there too. Every such
-- write makes Roblox send a whole 64-stud chunk of terrain again, which would show the server's slightly different snow
-- for a moment: a flicker. So wherever something moved a moment ago, this checks the terrain straight after the network
-- step of each frame and puts its own picture back before anything is drawn.
--
-- Low Performance: draws every second frame, and fewer tiles at a time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MeltPicture = require(ReplicatedStorage.Shared.Util.MeltPicture)

local MeltViewController = {}

local CELL = MeltConfig.Cell
local SIZE = 4 -- columns along a tile
local LINGER = 1.5 -- seconds a tile is guarded after its last change; by then the server has drawn the same
local SAME = 0.6 / 255 -- the terrain stores a fill in 255 steps
local MAX_TILES = 16 -- drawn per frame; the ones waiting longest go first
local MAX_TILES_LOW = 6

type Grid = { { { number } } }
type Tile = { X: number, Z: number, Until: number, DrawnAt: number, Dirty: boolean, Slots: Grid?, Fills: Grid? }
type View = { Picture: MeltPicture.MeltPicture, Serial: number, Tiles: { [number]: Tile }, Waiting: { buffer }?, Loading: boolean }

local player = Players.LocalPlayer
local views: { [number]: View } = {}

local function touch(view: View, index: number)
	local width = view.Picture.Config.CellsX
	local x, z = (index % width) // SIZE, (index // width) // SIZE
	local key = z * 1000 + x
	local tile = view.Tiles[key]
	if not tile then
		tile = { X = x, Z = z, Until = 0, DrawnAt = 0, Dirty = true }
		view.Tiles[key] = tile
	end
	tile.Dirty = true
	tile.Until = os.clock() + LINGER
end

local function regionOf(view: View, tile: Tile): (Region3, number, number, number, number)
	local config = view.Picture.Config
	local x0, z0 = tile.X * SIZE, tile.Z * SIZE
	local x1, z1 = math.min(x0 + SIZE, config.CellsX) - 1, math.min(z0 + SIZE, config.CellsZ) - 1
	return view.Picture:GetRegion(x0, x1, z0, z1), x0, x1, z0, z1
end

local function write(region: Region3, slots: Grid, fills: Grid)
	workspace.Terrain:WriteVoxelChannels(region, CELL, { SolidMaterialIndex = slots, SolidOccupancy = fills } :: any)
end

local function isSame(slots: Grid, fills: Grid, hereSlots: Grid, hereFills: Grid): boolean
	for x, slotsX in slots do
		for y, slotsY in slotsX do
			for z, slot in slotsY do
				if hereSlots[x][y][z] ~= slot or math.abs(hereFills[x][y][z] - fills[x][y][z]) > SAME then
					return false
				end
			end
		end
	end
	return true
end

-- Puts the picture back where the server's copy replaced it.
local function guard()
	for _, view in views do
		for _, tile in view.Tiles do
			local slots, fills = tile.Slots, tile.Fills
			if slots and fills then
				local region = regionOf(view, tile)
				local here = workspace.Terrain:ReadVoxelChannels(region, CELL, { "SolidMaterialIndex", "SolidOccupancy" }) :: any
				if not isSame(slots, fills, here.SolidMaterialIndex, here.SolidOccupancy) then
					write(region, slots, fills)
				end
			end
		end
	end
end

local function draw(view: View, limit: number)
	local now = os.clock()
	local dirty: { Tile } = {}
	for key, tile in view.Tiles do
		if tile.Dirty then
			table.insert(dirty, tile)
		elseif now > tile.Until then
			view.Tiles[key] = nil
		end
	end
	if #dirty > limit then
		table.sort(dirty, function(a, b)
			return a.DrawnAt < b.DrawnAt
		end)
	end
	for index = 1, math.min(#dirty, limit) do
		local tile = dirty[index]
		local region, x0, x1, z0, z1 = regionOf(view, tile)
		local slots, fills = view.Picture:Draw(x0, x1, z0, z1)
		write(region, slots, fills)
		tile.Slots, tile.Fills = slots, fills
		tile.Dirty, tile.DrawnAt = false, now
	end
end

-- Asks the server for the zone as it is now. Messages that arrive meanwhile wait.
local function load(zoneId: number, view: View)
	view.Waiting = view.Waiting or {}
	if view.Loading then
		return
	end
	view.Loading = true
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeltState") :: RemoteFunction
		local state: MeltPicture.State? = nil
		while not state do
			local ok, answer = pcall(function()
				return remote:InvokeServer(zoneId)
			end)
			if ok and answer then
				state = answer
			else
				task.wait(1.5)
			end
		end
		local ready = state :: MeltPicture.State
		table.clear(view.Tiles)
		view.Picture:SetState(ready)
		view.Serial = ready.Serial
		view.Loading = false
		local waiting = view.Waiting :: { buffer }
		view.Waiting = nil
		for _, message in waiting do
			if buffer.readu32(message, 2) > ready.Serial then
				MeltViewController._receive(message)
			end
		end
	end)
end

function MeltViewController._receive(message: buffer)
	local zoneId = buffer.readu8(message, 0)
	local view = views[zoneId]
	if not view then
		return
	end
	if buffer.readu8(message, 1) == MeltPicture.Kinds.Reset then
		load(zoneId, view)
	elseif view.Waiting then
		table.insert(view.Waiting, message)
	else
		view.Picture:ApplyChanges(message)
	end
end

function MeltViewController.Start()
	for zoneId, config in MeltConfig.Fields do
		views[zoneId] = { Picture = MeltPicture.new(config), Serial = 0, Tiles = {}, Loading = false }
	end
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeltAmounts") :: RemoteEvent
	remote.OnClientEvent:Connect(MeltViewController._receive)
	for zoneId, view in views do
		load(zoneId, view)
	end

	-- The first moment after the network step.
	RunService.PreAnimation:Connect(guard)

	-- First in the frame, so the aim and the camera see the same snow that is drawn.
	local skipped = 0
	RunService:BindToRenderStep("MeltView", Enum.RenderPriority.First.Value, function(dt)
		local low = player:GetAttribute("LowPerformance") == true
		skipped += dt
		if low and skipped < 1 / 40 then
			return
		end
		local time = math.min(skipped, 0.1)
		skipped = 0
		guard()
		for _, view in views do
			if not view.Waiting then
				if not view.Picture:IsStill() then
					view.Picture:Step(time, function(index)
						touch(view, index)
					end)
				end
				if next(view.Tiles) then
					draw(view, if low then MAX_TILES_LOW else MAX_TILES)
				end
			end
		end
	end)
end

return MeltViewController
