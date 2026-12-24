--!strict
-- MountainShell: what stands on and in the ice mountain of Zone 5 (server only). The mountain itself is a MeltField; this puts
-- the crags, glowing crystals and the stream of ServerStorage.GlacierKit.IceMountain on it. Each piece belongs to the ice
-- around its foot: it cracks as that wears down and drops once enough is gone.
-- The lake in front shows the mountain: under the water hang upside-down copies of the ridges it was shaped after, and each
-- goes when most of the ice there is gone.
-- Same functions as CastleShell. The parts are only hidden, so a refrozen mountain gets them back.
--   ShellBroke(parts, fell, ground, middle, zoneId)  server -> client, for effects

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MountainConfig = require(ReplicatedStorage.Shared.Config.MountainConfig)
local MeltField = require(script.Parent.MeltField)
local Remotes = require(script.Parent.Remotes)

local MountainShell = {}
MountainShell.__index = MountainShell

type Piece = {
	Part: BasePart?, -- a crag's ice: the part that cracks
	Color: Color3,
	Extras: { BasePart }, -- everything else that goes with it
	Site: Vector3, -- its foot, from the mountain's foot
	Reach: number, -- studs around its foot: the ice that holds it
	Cells: number,
	Left: number,
	Steps: number,
	Worn: number,
	Broken: boolean,
	BreakAt: number,
	Quiet: boolean, -- goes without effects (a reflection)
}

local function newPiece(site: Vector3, reach: number, breakAt: number, quiet: boolean): Piece
	return { Part = nil, Color = Color3.new(1, 1, 1), Extras = {}, Site = site, Reach = reach, Cells = 0, Left = 0, Steps = 0, Worn = 0, Broken = false, BreakAt = breakAt, Quiet = quiet }
end

-- Turns a ridge into its own reflection: upside down under the lake, shining by itself, because no light gets there.
local function mirror(part: BasePart)
	local tint = MountainConfig.MirrorTint
	part.Name = "Mirror"
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.new(part.Color.R * tint.R, part.Color.G * tint.G, part.Color.B * tint.B)
	local middle = Vector3.new(part.Position.X, MountainConfig.WaterLevel, part.Position.Z)
	part.CFrame = CFrame.new(middle) * CFrame.Angles(0, 0, math.pi) * CFrame.new(-middle) * part.CFrame
end

function MountainShell.new(field: MeltField.MeltField, zoneFolder: Instance)
	local kit = ServerStorage:FindFirstChild("GlacierKit")
	local source = kit and kit:FindFirstChild("IceMountain")
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	else
		warn("[MountainShell] ServerStorage.GlacierKit.IceMountain is missing: the mountain is bare ice")
		model = Instance.new("Model")
	end
	model.Name = "Mountain"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the landmark of the zone: always in sight

	local pieces: { Piece } = {}
	local ridges: { Piece } = {} -- of the reflection
	local widths: { number } = {}
	local numbered: { [number]: Piece } = {}
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local isRidge = part.Name == "Ice" or part.Name == "Frost" or part.Name == "Snow"
		if isRidge and not part:GetAttribute("Mirrored") then
			part:Destroy()
			continue
		end
		local site = part:GetAttribute("Site") :: Vector3
		local number = part:GetAttribute("Piece") :: number?
		local piece = number and numbered[number]
		if not piece then
			if isRidge then
				piece = newPiece(site, 0, MountainConfig.MirrorBreakAt, true)
				table.insert(ridges, piece :: Piece)
				table.insert(widths, part.Size.X)
			elseif part.Name == "Heart" then
				number = 0
				piece = numbered[0] or newPiece(site, MountainConfig.HeartReach, MountainConfig.HeartBreakAt, false)
			else
				piece = newPiece(site, MountainConfig.Reach, MountainConfig.BreakAt, part.Name == "Stream")
			end
			if number then
				numbered[number] = piece :: Piece
			end
			if not table.find(pieces, piece :: Piece) then
				table.insert(pieces, piece :: Piece)
			end
		end
		local known = piece :: Piece
		if isRidge then
			mirror(part)
		end
		if part.Name == "Crag" then
			known.Part = part
			known.Color = part.Color
		else
			table.insert(known.Extras, part)
		end
	end

	-- The ice each piece needs: near its foot, or for a reflection everything closest to that ridge.
	local ridgeOf: { [number]: Piece } = {}
	local heldBy: { [number]: { Piece } } = {}
	local count = 0
	for index, place in field:GetPlaces() do
		count += 1
		if count % 8000 == 0 then
			task.wait()
		end
		local at = place - MountainConfig.Foot
		local best, bestDistance: number = nil :: Piece?, math.huge
		for number, piece in ridges do
			local distance = (piece.Site - at).Magnitude / widths[number]
			if distance < bestDistance then
				best, bestDistance = piece, distance
			end
		end
		if best then
			ridgeOf[index] = best
			best.Cells += 1
		end
		for _, piece in pieces do
			if piece.Reach > 0 and (piece.Site - at).Magnitude < piece.Reach then
				local list = heldBy[index] or {}
				heldBy[index] = list
				table.insert(list, piece)
				piece.Cells += 1
			end
		end
	end
	model.Parent = zoneFolder

	local self = setmetatable({
		_field = field,
		_pieces = pieces,
		_remote = Remotes.Event("ShellBroke"),
	}, MountainShell)
	field.OnWorn = function(index: number, steps: number)
		for _, piece in heldBy[index] or {} do
			self:_wear(piece, steps)
		end
	end
	local function loseCell(piece: Piece, fallen: boolean)
		piece.Left -= 1
		if not piece.Broken and 1 - piece.Left / piece.Cells >= piece.BreakAt then
			self:_break(piece, fallen)
		end
	end
	field.OnGone = function(index: number, fallen: boolean)
		local ridge = ridgeOf[index]
		if ridge then
			loseCell(ridge, fallen)
		end
		for _, piece in heldBy[index] or {} do
			loseCell(piece, fallen)
		end
	end
	return self
end

export type MountainShell = typeof(MountainShell.new((nil :: any) :: MeltField.MeltField, (nil :: any) :: Instance))

local function setShown(piece: Piece, shown: boolean)
	local part = piece.Part
	if part then
		part.Transparency = if shown then 0 else 1
		part.CanCollide = shown
		part.CanQuery = shown
		part.Color = piece.Color
		part.Material = MountainConfig.Material
		part.MaterialVariant = ""
	end
	for _, extra in piece.Extras do
		if extra.Name == "Stream" then
			for _, beam in extra:GetChildren() do
				if beam:IsA("Beam") then
					beam.Enabled = shown
				end
			end
		else
			extra.Transparency = if not shown then 1 else extra:GetAttribute("Clear") or 0
		end
		local light = extra:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = shown
		end
	end
end

function MountainShell._break(self: any, piece: Piece, fell: boolean)
	piece.Broken = true
	if not piece.Quiet then
		local parts: { BasePart } = {}
		if piece.Part then
			table.insert(parts, piece.Part)
		end
		for _, extra in piece.Extras do
			table.insert(parts, extra)
		end
		self._remote:FireAllClients(parts, fell, MountainConfig.Foot.Y, MountainConfig.Foot, MountainConfig.ZoneId)
	end
	setShown(piece, false)
end

-- Cracks spread over a piece in stages while its ice wears down, well before it breaks.
function MountainShell._wear(_self: any, piece: Piece, steps: number)
	piece.Steps += steps
	local part = piece.Part
	if piece.Broken or not part then
		return
	end
	local share = piece.Steps / (piece.Cells * MeltConfig.CrackSteps) / piece.BreakAt
	local worn = 0
	for stage, crack in MountainConfig.Cracks do
		if share >= crack.From then
			worn = stage
		end
	end
	if worn > piece.Worn then
		piece.Worn = worn
		part.Material = MountainConfig.CrackedMaterial
		part.MaterialVariant = MountainConfig.Cracks[worn].Variant
		part.Color = piece.Color:Lerp(MountainConfig.Worn, worn / #MountainConfig.Cracks * 0.35)
	end
end

-- Broken pieces leave their ice standing, so nothing goes with them (see CastleShell).
function MountainShell.TakeLoose(_self: any): { MeltField.Removed }
	return {}
end

-- A whole mountain again (after the field's Refill).
function MountainShell.Restore(self: any)
	for _, piece in self._pieces do
		piece.Broken = false
		piece.Worn = 0
		piece.Steps = 0
		piece.Left = piece.Cells
		setShown(piece, true)
	end
end

return MountainShell
