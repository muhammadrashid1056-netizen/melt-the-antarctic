--!strict
-- CastleShell: the walls, towers and spires of the ice palace (server only). The ice itself, with its HP, is a MeltField;
-- this puts the models of CastleLayout around it. Each piece knows the cells that hold it: it cracks as they wear down, and
-- breaks off once enough are gone. The parts are only hidden, so a refrozen castle gets them back.
--   ShellBroke(parts, fell)  server -> client: a piece just broke (or fell, because what was under it went), for effects

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local CastleLayout = require(script.Parent.CastleLayout)
local MeltField = require(script.Parent.MeltField)
local Remotes = require(script.Parent.Remotes)

local CastleShell = {}
CastleShell.__index = CastleShell

type Piece = { Parts: { BasePart }, Colors: { Color3 }, Cells: { number }, Left: number, Steps: number, Worn: number, Broken: boolean, Tower: boolean, BreakAt: number, Above: { Piece } }

local function colorAt(up: number): Color3
	local colors = CastleConfig.Colors
	local at = math.clamp(up, 0, 0.999) * (#colors - 1) + 1
	return colors[at // 1]:Lerp(colors[at // 1 + 1], at % 1)
end

local function placePiece(kit: Instance, spec: CastleLayout.Piece, corner: Vector3, height: number, variant: string, parent: Instance): { BasePart }
	local model = kit:FindFirstChild(spec.Kit)
	if not model then
		return {}
	end
	local scale = spec.Scale or Vector3.one
	local size = spec.Size
	if size then
		scale = size / Vector3.new(model:GetAttribute("Width") :: any, model:GetAttribute("Height") :: any, model:GetAttribute("Depth") :: any)
	end
	local parts: { BasePart } = {}
	local function add(part: BasePart, at: CFrame)
		part.CFrame = CFrame.new(corner) * CastleConfig.Place * spec.At * at
		part.Anchored = true
		part.CanTouch = false
		part.Parent = parent
		table.insert(parts, part)
	end
	for _, source in model:GetChildren() do
		if source:IsA("BasePart") and (spec.Slice == nil or source.Name == tostring(spec.Slice)) then
			local part = source:Clone()
			-- The kit's parts are turned by quarters only, so a size can be stretched along the model's own axes.
			part.Size = source.Size * source.CFrame:VectorToObjectSpace(scale):Abs()
			add(part, CFrame.new(source.Position * scale) * source.CFrame.Rotation)
			part.Material = CastleConfig.Material
			part.MaterialVariant = variant
			part.Reflectance = CastleConfig.Reflectance
			part.Color = colorAt((part.Position.Y - corner.Y) / height)
			part.CastShadow = spec.Tower or part.Name == "Pillars"
		end
	end
	if spec.Lantern then
		local lantern = CastleConfig.Lantern
		local light = Instance.new("Part")
		light.Name = "Lantern"
		light.Shape = Enum.PartType.Cylinder
		light.Material = Enum.Material.Neon
		light.Color = CastleConfig.LanternColor
		light.CastShadow = false
		light.Size = Vector3.new(lantern.To - lantern.From, lantern.Width, lantern.Width) * scale
		add(light, CFrame.new(Vector3.new(0, (lantern.From + lantern.To) / 2, 0) * scale) * CFrame.Angles(0, 0, math.pi / 2))
	end
	return parts
end

function CastleShell.new(field: MeltField.MeltField, zoneFolder: Instance)
	local model = Instance.new("Model")
	model.Name = "Castle"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the landmark of the zone: always in sight
	local pieces: { Piece } = {}
	local piecesOf: { [number]: { Piece } } = {} -- by cell
	local kit = ServerStorage:FindFirstChild("CastleKit")
	if not kit then
		warn("[CastleShell] ServerStorage.CastleKit is missing: the castle is bare ice")
	end
	local found = MaterialService:FindFirstChild(CastleConfig.Variant, true)
	local variant = if found then CastleConfig.Variant else ""
	local height = field.High.Y - field.Low.Y
	local towers: { [number]: Piece } = {} -- by place in the layout
	if kit then
		for place, spec in CastleLayout.Pieces do
			local cells = field:GetCells(spec.Low, spec.High, CastleConfig.Place) -- pieces that overlap share theirs
			local parts = placePiece(kit, spec, field.Low, height, variant, model)
			local groups: { [number]: { BasePart } } = {} -- by the share that breaks them
			for _, part in parts do
				local isWindow = part.Name == "Tracery" or (part.Name == "Frame" and spec.Kit == "Bay")
				local breakAt = if spec.Tower then CastleConfig.TowerBreak elseif isWindow then CastleConfig.WindowBreak else CastleConfig.WallBreak
				groups[breakAt] = groups[breakAt] or {}
				table.insert(groups[breakAt], part)
			end
			for breakAt, group in groups do
				local colors = {}
				for _, part in group do
					table.insert(colors, part.Color)
				end
				local piece: Piece = { Parts = group, Colors = colors, Cells = cells, Left = #cells, Steps = 0, Worn = 0, Broken = false, Tower = spec.Tower, BreakAt = breakAt, Above = {} }
				for _, index in cells do
					local list = piecesOf[index] or {}
					piecesOf[index] = list
					table.insert(list, piece)
				end
				table.insert(pieces, piece)
				if spec.Tower then
					towers[place] = piece
					local below = spec.Below and towers[spec.Below]
					if below then
						table.insert(below.Above, piece)
					end
				end
			end
			if #cells == 0 then
				warn(`[CastleShell] no ice behind a {spec.Kit} at {spec.At.Position}`)
			end
		end
	end
	model.Parent = zoneFolder

	local self = setmetatable({
		_field = field,
		_pieces = pieces,
		_loose = {} :: { { Cells: { number }, Fell: boolean } }, -- ice that goes with a broken tower piece
		_remote = Remotes.Event("ShellBroke"),
	}, CastleShell)
	field.OnWorn = function(index: number, steps: number)
		for _, piece in piecesOf[index] or {} do
			self:_wear(piece, steps)
		end
	end
	field.OnGone = function(index: number, fallen: boolean)
		for _, piece in piecesOf[index] or {} do
			self:_lose(piece, fallen)
		end
	end
	return self
end

export type CastleShell = typeof(CastleShell.new((nil :: any) :: MeltField.MeltField, (nil :: any) :: Instance))

local function setShown(piece: Piece, shown: boolean)
	for number, part in piece.Parts do
		part.Transparency = if shown then 0 else 1
		part.CanCollide = shown
		part.CanQuery = shown
		part.Color = piece.Colors[number]
		if part.Name ~= "Lantern" then
			part.MaterialVariant = CastleConfig.Variant
		end
	end
end

-- Breaks a piece, and lets down whatever stood on it.
function CastleShell._break(self: any, piece: Piece, fell: boolean)
	if piece.Broken then
		return
	end
	piece.Broken = true
	self._remote:FireAllClients(piece.Parts, fell)
	setShown(piece, false)
	if piece.Tower then
		table.insert(self._loose, { Cells = piece.Cells, Fell = fell })
	end
	for _, above in piece.Above do
		self:_break(above, true)
	end
end

function CastleShell._lose(self: any, piece: Piece, fallen: boolean)
	if piece.Broken then
		return
	end
	piece.Left -= 1
	local gone = 1 - piece.Left / #piece.Cells
	if gone >= piece.BreakAt then
		self:_break(piece, fallen)
		return
	end
end

-- Cracks spread over a piece in stages while its ice wears down, well before it breaks.
function CastleShell._wear(self: any, piece: Piece, steps: number)
	if piece.Broken then
		return
	end
	piece.Steps += steps
	local share = piece.Steps / (#piece.Cells * MeltConfig.CrackSteps) / piece.BreakAt
	local worn = 0
	for stage, crack in CastleConfig.Cracks do
		if share >= crack.From then
			worn = stage
		end
	end
	if worn ~= piece.Worn then
		piece.Worn = worn
		for number, part in piece.Parts do
			if part.Name ~= "Lantern" then
				part.MaterialVariant = CastleConfig.Cracks[worn].Variant
				part.Color = piece.Colors[number]:Lerp(CastleConfig.Worn, worn / #CastleConfig.Cracks * 0.35)
			end
		end
	end
end

-- Takes the ice that went with broken towers out of the field. Returns what went, to be paid for.
function CastleShell.TakeLoose(self: CastleShell): { MeltField.Removed }
	local result = {}
	while #self._loose > 0 do
		local loose = table.remove(self._loose) :: { Cells: { number }, Fell: boolean }
		local removed = self._field:RemoveHidden(loose.Cells, loose.Fell)
		if removed.Hp > 0 then
			table.insert(result, removed)
		end
	end
	return result
end

-- A whole castle again (after the field's Refill).
function CastleShell.Restore(self: CastleShell)
	table.clear(self._loose)
	for _, piece in self._pieces do
		piece.Broken = false
		piece.Worn = 0
		piece.Steps = 0
		piece.Left = #piece.Cells
		setShown(piece, true)
	end
end

return CastleShell
