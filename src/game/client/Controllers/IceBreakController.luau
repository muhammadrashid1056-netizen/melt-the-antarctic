--!strict
-- IceBreakController: ice that breaks, on this client. The server says which cells of a structure broke or fell (remote
-- IceBroke, see MeltField.TakeBreaks): broken ones burst into pointed crystals, fallen ones come down as big crystals and
-- shatter on the ground. Only looks; the pieces are a fixed set of parts that is used again and again.
-- Low Performance: a few small pieces only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local IceShardModel = require(script.Parent.IceShardModel)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local IceBreakController = {}

local CELL = MeltConfig.Cell
local GRAVITY = 90 -- studs per second squared: a bit below normal, so big ice feels heavy and slow
local MAX_PIECES = 110
local MAX_PIECES_LOW = 14
local SHARDS_PER_MESSAGE = 14
local CHUNKS_PER_MESSAGE = 24
local FADE_TIME = 0.55 -- seconds at the end of a piece's life: it melts away
local GROW_TIME = 0.12 -- seconds until a big piece has its full size: it comes loose, it does not pop up
local CRUMBLE_TIME = 0.22 -- seconds a big piece takes to break down once it hit the ground
local CLEAR = 0.2 -- transparency of a piece
local SHOW_RANGE = 260 -- studs from the camera
local BIG_FALL = 12 -- cells that fall at once with a deep crack
local HUGE_FALL = 60 -- cells told at once from where the pieces are bigger: a mountain comes down
local AWAY = CFrame.new(0, -500, 0)

type Piece = { Part: BasePart, Speed: Vector3, Place: Vector3, Turn: CFrame, Axis: Vector3, Spin: number, Until: number, Floor: number, Chunk: boolean, Kind: number, Resting: boolean, Size: Vector3, Born: number, Fade: number }

local player = Players.LocalPlayer
local folder: Folder
local spare: { { BasePart } } = {} -- by kind of crystal
local pieces: { Piece } = {}
local random = Random.new()

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function add(chunk: boolean, position: Vector3, speed: Vector3, size: Vector3, color: Color3, floor: number, seconds: number, turn: CFrame?)
	if #pieces >= (if isLow() then MAX_PIECES_LOW else MAX_PIECES) then
		return
	end
	local kind = random:NextInteger(1, IceShardModel.Kinds)
	local part = table.remove(spare[kind])
	if not part then
		local new = IceShardModel.new(kind)
		new.CFrame = AWAY
		new.Parent = folder
		part = new
	end
	local ready = part :: BasePart
	ready.Size = if chunk then size * 0.4 else size
	ready.Color = color
	ready.Transparency = CLEAR
	table.insert(pieces, {
		Part = ready,
		Speed = speed,
		Place = position,
		Turn = turn or CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), random:NextNumber(0, 6)),
		Axis = random:NextUnitVector(),
		Spin = if turn then random:NextNumber(0, 0.5) elseif chunk then random:NextNumber(0.6, 2.2) else random:NextNumber(4, 12),
		Until = os.clock() + seconds,
		Floor = floor,
		Chunk = chunk,
		Kind = kind,
		Resting = false,
		Size = size,
		Born = os.clock(),
		Fade = FADE_TIME,
	})
end

local function addShard(position: Vector3, push: Vector3, color: Color3, floor: number)
	-- Mostly splinters, now and then a big one.
	local length = 0.8 + random:NextNumber() ^ 2.5 * 2.6
	local speed = random:NextUnitVector() * random:NextNumber(4, 13) + push + Vector3.new(0, random:NextNumber(5, 15), 0)
	add(false, position + random:NextUnitVector() * 1.4, speed, IceShardModel.GetSize(length, random:NextNumber(0.2, 0.36)), color, floor, random:NextNumber(1.1, 1.9))
end

-- A big crystal that falls down from where it is and shatters on the ground (an icicle).
function IceBreakController.Drop(position: Vector3, turn: CFrame, size: Vector3, color: Color3, floor: number)
	add(true, position, Vector3.zero, size, color, floor, 4, turn)
end

-- A burst of `count` shards in the colour of clear ice.
function IceBreakController.Shatter(position: Vector3, count: number)
	for _ = 1, count do
		addShard(position, Vector3.zero, Color3.fromRGB(226, 246, 255), position.Y - 3)
	end
end

-- A hole opens in a wall: splinters and lumps from all over it, most of them towards the `eye`.
function IceBreakController.Open(position: Vector3, size: number, eye: Vector3, floor: number)
	local low = isLow()
	local back = eye - position
	local push = if back.Magnitude > 0.5 then back.Unit * 7 else Vector3.zero
	local color = Color3.fromRGB(196, 222, 246)
	for _ = 1, if low then 2 else math.clamp(math.round(size * 1.5), 4, 20) do
		addShard(position + random:NextUnitVector() * size * 0.4, push, color, floor)
	end
	for _ = 1, if low then 0 else math.clamp(math.round(size / 3), 1, 6) do
		local lump = IceShardModel.GetSize(random:NextNumber(0.2, 0.42) * size, random:NextNumber(0.45, 0.7))
		add(false, position + random:NextUnitVector() * size * 0.3, push * random:NextNumber(0.4, 1) + random:NextUnitVector() * 3, lump, color, floor, random:NextNumber(1.3, 2.1))
	end
end

-- `count` big pieces that fly off along `push`: something burst through the ice.
function IceBreakController.Blast(position: Vector3, spread: Vector3, push: Vector3, count: number)
	for _ = 1, if isLow() then math.ceil(count / 4) else count do
		local spot = position + Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)) * spread
		local speed = push * random:NextNumber(0.35, 1) + random:NextUnitVector() * push.Magnitude * 0.35
		add(false, spot, speed, IceShardModel.GetSize(2 + random:NextNumber() ^ 2 * 7, random:NextNumber(0.3, 0.5)), Color3.fromRGB(214, 240, 255), 0, random:NextNumber(1.6, 2.6))
	end
end

-- The player's own hit, shown at once: a chip or two that fly back towards the `eye`.
function IceBreakController.Chip(position: Vector3, eye: Vector3, count: number)
	local back = eye - position
	local push = if back.Magnitude > 0.5 then back.Unit * 9 else Vector3.zero
	for _ = 1, count do
		add(false, position, push + random:NextUnitVector() * 6 + Vector3.new(0, 7, 0), IceShardModel.GetSize(random:NextNumber(0.4, 1.1), 0.24), Color3.fromRGB(230, 248, 255), -1, 0.8)
	end
end

local function onBroke(message: buffer)
	local config = MeltConfig.Fields[buffer.readu8(message, 0)]
	if not config then
		return
	end
	local fell = buffer.readu8(message, 1) == 1
	local count = (buffer.len(message) - 2) // 4
	local bands = config.Look.Bands
	local eye = workspace.CurrentCamera.CFrame.Position
	local low = isLow()
	local wanted = if fell then CHUNKS_PER_MESSAGE else SHARDS_PER_MESSAGE
	if low then
		wanted = 4
	end
	local step = math.max(count / wanted, 1)
	local bursts = 0
	local heard: Vector3? = nil
	local place = 0
	while place < count do
		local index = buffer.readu32(message, 2 + math.floor(place) * 4)
		place += step
		local x, rest = index % config.CellsX, index // config.CellsX
		local y, z = rest % config.CellsY, rest // config.CellsY
		local position = config.Corner + Vector3.new(x + 0.5, y + 0.5, z + 0.5) * CELL
		if (position - eye).Magnitude > SHOW_RANGE then
			continue
		end
		heard = heard or position
		local color = bands[math.clamp(math.floor(y / config.CellsY * #bands) + 1, 1, #bands)]:Lerp(Color3.new(1, 1, 1), 0.6)
		if fell then
			local big = if count > HUGE_FALL and not low then 2.2 else 1
			local size = IceShardModel.GetSize(random:NextNumber(4, 8) * big, random:NextNumber(0.32, 0.5))
			add(true, position, Vector3.new(random:NextNumber(-2, 2), 0, random:NextNumber(-5, 1)), size, color, MeltConfig.GetFloor(config, position), 4)
		else
			local shards = if low then 1 elseif count <= 3 then 6 elseif count <= 10 then 3 else 1
			for _ = 1, shards do
				addShard(position, Vector3.zero, color, MeltConfig.GetFloor(config, position))
			end
			if bursts < 3 then
				bursts += 1
				MeltEffectsController.Crack(position)
			end
		end
	end
	if heard then
		SoundController.Play("BlockBreak", heard)
		if fell and count > BIG_FALL then
			SoundController.Play("Snap", heard)
		end
	end
end

local function step(dt: number)
	if #pieces == 0 then
		return
	end
	local now = os.clock()
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	local landed: { Piece } = {}
	for at = #pieces, 1, -1 do
		local piece = pieces[at]
		piece.Speed -= Vector3.new(0, GRAVITY * dt, 0)
		piece.Place += piece.Speed * dt
		local place = piece.Place
		local done = now >= piece.Until
		if place.Y < piece.Floor + 0.4 then
			if piece.Chunk then
				-- Its splinters fly while it crumbles.
				table.insert(landed, piece)
				piece.Chunk = false
				piece.Resting = true
				piece.Place = Vector3.new(place.X, piece.Floor + 0.4, place.Z)
				piece.Speed = Vector3.zero
				piece.Spin = 0
				piece.Fade = CRUMBLE_TIME
				piece.Until = now + CRUMBLE_TIME
				done = false
			else
				-- A shard bounces a little, slides to rest and lies there.
				piece.Resting = piece.Speed.Y > -9
				piece.Place = Vector3.new(place.X, piece.Floor + 0.4, place.Z)
				piece.Speed = Vector3.new(piece.Speed.X * 0.5, if piece.Resting then 0 else math.abs(piece.Speed.Y) * 0.28, piece.Speed.Z * 0.5)
				piece.Spin = if piece.Resting then 0 else piece.Spin * 0.4
			end
		end
		table.insert(parts, piece.Part)
		if done then
			table.insert(places, AWAY)
			table.insert(spare[piece.Kind], piece.Part)
			pieces[at] = pieces[#pieces]
			table.remove(pieces)
		else
			local rest = piece.Until - now
			if rest < piece.Fade then
				local share = rest / piece.Fade
				piece.Part.Transparency = 1 - (1 - CLEAR) * share
				piece.Part.Size = piece.Size * (0.35 + 0.65 * share)
			elseif piece.Chunk then
				local share = math.min((now - piece.Born) / GROW_TIME, 1)
				if share < 1 or piece.Part.Size ~= piece.Size then
					piece.Part.Size = piece.Size * (0.4 + 0.6 * share)
				end
			end
			piece.Turn = CFrame.fromAxisAngle(piece.Axis, piece.Spin * dt) * piece.Turn
			table.insert(places, CFrame.new(piece.Place) * piece.Turn)
		end
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	if landed[1] then
		SoundController.Play(if #landed >= 3 then "Crash" else "BlockBreak", landed[1].Place, if #landed >= 3 then 0.6 else 1)
	end
	for number, piece in landed do
		for _ = 1, 3 do
			addShard(piece.Place, Vector3.new(piece.Speed.X, 0, piece.Speed.Z), piece.Part.Color, piece.Floor)
		end
		if number <= 3 then
			MeltEffectsController.Burst(piece.Place + Vector3.yAxis)
		end
	end
end

function IceBreakController.Start()
	for _ = 1, IceShardModel.Kinds do
		table.insert(spare, {})
	end
	folder = Instance.new("Folder")
	folder.Name = "IcePieces"
	folder.Parent = workspace
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("IceBroke") :: RemoteEvent
	remote.OnClientEvent:Connect(onBroke)
	RunService.PreRender:Connect(step)
end

return IceBreakController
