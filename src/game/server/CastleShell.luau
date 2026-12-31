--!strict
-- CastleShell: the walls, towers and spires of the ice palace (server only). The ice itself, with its HP, is a MeltField;
-- this puts the models of CastleLayout around it. ShellCutter bores a hole through the models wherever a cell of that ice
-- goes, so what is left stands. Each piece also knows the cells that hold it: it cracks as they wear down, and its last
-- crumbs break once nearly all are gone. The parts are only hidden, so a refrozen castle gets them back.
-- The houses of the village (VillageConfig) work the same way, but keep their own looks: they are a second model, Village.
--   ShellBroke(parts, fell)  server -> client: a piece just broke (or fell, because what was under it went), for effects

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local VillageConfig = require(ReplicatedStorage.Shared.Config.VillageConfig)
local CastleLayout = require(script.Parent.CastleLayout)
local MeltField = require(script.Parent.MeltField)
local Remotes = require(script.Parent.Remotes)
local ShellCutter = require(script.Parent.ShellCutter)
local VillageLayout = require(script.Parent.VillageLayout)

local CastleShell = {}
CastleShell.__index = CastleShell

type Look = { Color: Color3, Material: Enum.Material, Variant: string, Transparency: number, Solid: boolean } -- of a part while it is whole
type Piece = { Parts: { BasePart }, Looks: { Look }, Village: boolean, Cells: { number }, Left: number, Steps: number, Worn: number, Broken: boolean, Hidden: boolean, BreakAt: number, Fell: number, Bodies: { ShellCutter.Body } } -- Hidden: a tower or a small thing, its ice is not drawn

local function colorAt(up: number): Color3
	local colors = CastleConfig.Colors
	local at = math.clamp(up, 0, 0.999) * (#colors - 1) + 1
	return colors[at // 1]:Lerp(colors[at // 1 + 1], at % 1)
end

local function placePiece(kit: Instance, spec: CastleLayout.Piece, corner: Vector3, foot: number, height: number, variant: string, parent: Instance): ({ BasePart }, BasePart?)
	local model = kit:FindFirstChild(spec.Kit)
	if not model then
		return {}, nil
	end
	local scale = spec.Scale or Vector3.one
	local size = spec.Size
	if size then
		scale = size / Vector3.new(model:GetAttribute("Width") :: any, model:GetAttribute("Height") :: any, model:GetAttribute("Depth") :: any)
	end
	local parts: { BasePart } = {}
	local stand: BasePart? = nil -- looks like Frame and Pillars, but can be cut: takes their place at the first hole
	local function add(part: BasePart, at: CFrame)
		part.CFrame = CFrame.new(corner) * CastleConfig.Place * spec.At * at
		part.Anchored = true
		part.CanTouch = false
		if part.Name == "Stand" then
			stand = part
			return
		end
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
			part.Color = colorAt((part.Position.Y - foot) / height)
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
	return parts, stand
end

local function lookOf(part: BasePart): Look
	return { Color = part.Color, Material = part.Material, Variant = part.MaterialVariant, Transparency = part.Transparency, Solid = part.CanQuery }
end

-- The houses and small things before the castle. `add` takes each finished piece.
local function buildVillage(field: MeltField.MeltField, model: Instance, cutter: ShellCutter.ShellCutter, add: (Piece) -> ())
	local kits = ServerStorage:FindFirstChild("VillageKit")
	if not kits then
		warn("[CastleShell] ServerStorage.VillageKit is missing: the village is bare ice")
		return
	end
	local places = field:GetPlaces()
	local cellsOf = VillageLayout.SortCells(places)
	for number, spot in VillageLayout.Spots do
		local kit = kits:FindFirstChild(spot.Kit)
		if not kit then
			warn(`[CastleShell] no village model {spot.Kit}`)
			continue
		end
		local config = VillageConfig.Kits[spot.Kit]
		local bounds: { [string]: { Low: Vector3, High: Vector3 } } = {}
		local cells: { [string]: { number } } = {}
		for _, source in kit:GetChildren() do
			local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, part in source:GetChildren() do
				if part:IsA("BasePart") and (part.Name == "Window" or not VillageConfig.Details[part.Name]) then
					local frame, size = part.ExtentsCFrame, part.ExtentsSize / 2
					local half = frame.RightVector:Abs() * size.X + frame.UpVector:Abs() * size.Y + frame.LookVector:Abs() * size.Z
					low, high = low:Min(frame.Position - half), high:Max(frame.Position + half)
				end
			end
			bounds[source.Name] = { Low = low, High = high }
			cells[source.Name] = {}
		end
		for _, index in cellsOf[number] do
			-- By floor and side; a cell that no piece has goes to the nearest one.
			local at = spot.Frame:PointToObjectSpace(places[index]) / spot.Scale
			local best, bestOff = nil :: string?, math.huge
			for name, box in bounds do
				if config and config.Cells and config.Cells[name] then
					continue
				end
				local off = (at - at:Max(box.Low):Min(box.High)).Magnitude
				-- Roof halves reach down over the floor below: the lower piece has what both could have.
				if off < bestOff or off == bestOff and best and name < best then
					best, bestOff = name, off
				end
			end
			if best then
				table.insert(cells[best], index)
			end
		end
		for _, source in kit:GetChildren() do
			local parts: { BasePart }, looks: { Look } = {}, {}
			for _, original in source:GetChildren() do
				if original:IsA("BasePart") then
					local part = original:Clone()
					part.Size = original.Size * spot.Scale
					part.CFrame = spot.Frame * (original.CFrame.Rotation + original.Position * spot.Scale)
					if part.Name == "Window" then
						part.Color = VillageConfig.Glows[number % #VillageConfig.Glows + 1]
					end
					local dim = if part.Name == "Window" or part.Name == "Crystal" then VillageConfig.DimGlow else VillageConfig.Dim
					part.Color = Color3.new():Lerp(part.Color, dim)
					part.Anchored = true
					part.CanTouch = false
					part:SetAttribute("Melts", true) -- tools work on it (MeltConfig.IsIceHit)
					part.Parent = model
					table.insert(parts, part)
					table.insert(looks, lookOf(part))
				end
			end
			local name = source.Name
			local mine = cells[if config and config.Cells then config.Cells[name] or name else name]
			local floor = tonumber(string.sub(name, 1, 1)) or 1
			while #mine == 0 and floor > 1 do
				floor -= 1 -- a thin roof goes with the floor under it
				mine = cells[`{floor}{string.sub(name, 2)}`] or mine
			end
			if #mine == 0 then
				warn(`[CastleShell] no ice behind piece {name} of a {spot.Kit} at {spot.Frame.Position}`)
			end
			local isProp = config == nil
			local bodies: { ShellCutter.Body } = {}
			for _, part in if isProp then {} else parts do
				table.insert(bodies, cutter:Add({ part }, nil, VillageConfig.HoleSize, VillageConfig.Details[part.Name] == true))
			end
			add({ Parts = parts, Looks = looks, Village = true, Cells = mine, Left = #mine, Steps = 0, Worn = 0, Broken = false, Hidden = isProp, BreakAt = if isProp then VillageConfig.PropBreakAt else VillageConfig.BreakAt, Fell = 0, Bodies = bodies })
		end
	end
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
	local foot = field.Low + CastleConfig.Place.Position * Vector3.yAxis
	local height = field.High.Y - foot.Y
	local cutter = ShellCutter.new(field)
	local function add(piece: Piece)
		for _, index in piece.Cells do
			local list = piecesOf[index] or {}
			piecesOf[index] = list
			table.insert(list, piece)
		end
		table.insert(pieces, piece)
	end
	if kit then
		for _, spec in CastleLayout.Pieces do
			local cells = field:GetCells(spec.Low, spec.High, CastleConfig.Place) -- pieces that overlap share theirs
			local parts, stand = placePiece(kit, spec, field.Low, foot.Y, height, variant, model)
			local groups: { [number]: { BasePart } } = {} -- by the share that breaks them
			for _, part in parts do
				local isWindow = part.Name == "Tracery"
				local breakAt = if spec.Tower then CastleConfig.TowerBreak elseif isWindow then CastleConfig.WindowBreak else CastleConfig.WallBreak
				groups[breakAt] = groups[breakAt] or {}
				table.insert(groups[breakAt], part)
			end
			for breakAt, group in groups do
				local looks: { Look } = {}
				for _, part in group do
					table.insert(looks, lookOf(part))
				end
				local bodies: { ShellCutter.Body } = {}
				if spec.Tower then
					for _, part in group do
						table.insert(bodies, cutter:Add({ part }, nil, CastleConfig.HoleSize.Tower, part.Name == "Lantern"))
					end
				elseif breakAt == CastleConfig.WallBreak then
					table.insert(bodies, cutter:Add(group, stand, CastleConfig.HoleSize.Wall, false))
				else
					table.insert(bodies, cutter:Add(group, nil, CastleConfig.HoleSize.Wall, true))
				end
				add({ Parts = group, Looks = looks, Village = false, Cells = cells, Left = #cells, Steps = 0, Worn = 0, Broken = false, Hidden = spec.Tower, BreakAt = breakAt, Fell = 0, Bodies = bodies })
			end
			if #cells == 0 then
				warn(`[CastleShell] no ice behind a {spec.Kit} at {spec.At.Position}`)
			end
		end
	end
	model.Parent = zoneFolder
	task.wait()
	local village = Instance.new("Model")
	village.Name = "Village"
	village.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- few parts, and in sight from the gate
	buildVillage(field, village, cutter, add)
	village.Parent = zoneFolder

	local self = setmetatable({
		_field = field,
		_pieces = pieces,
		_cutter = cutter,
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
		cutter:Bore(index)
	end
	local carrying: { [Piece]: { At: number, Yes: boolean } } = {} -- asked for every cell: worked out a few times a second
	field.Bears = function(index: number): boolean
		for _, piece in piecesOf[index] or {} do
			if piece.Broken or #piece.Bodies == 0 then
				continue
			end
			local last = carrying[piece]
			if not last or os.clock() - last.At > 0.2 then
				last = { At = os.clock(), Yes = cutter:GetStanding(piece.Bodies) >= CastleConfig.WallCarries }
				carrying[piece] = last
			end
			if last.Yes then
				return true
			end
		end
		return false
	end
	field.OnHit = function(stroke: MeltConfig.Stroke, hp: number, through: boolean?)
		cutter:Strike(stroke, hp, through)
	end
	local opened = Remotes.Unreliable("ShellOpened")
	cutter.OnHole = function(at: Vector3, size: number)
		task.delay(ToolConfig.CutSeconds, function() -- with the hole, not before it
			opened:FireAllClients(at, size)
		end)
	end
	cutter.OnBurst = function(parts: { BasePart }, fell: boolean)
		self._remote:FireAllClients(parts, fell)
	end
	return self
end

export type CastleShell = typeof(CastleShell.new((nil :: any) :: MeltField.MeltField, (nil :: any) :: Instance))

local function setShown(piece: Piece, shown: boolean)
	for number, part in piece.Parts do
		local look = piece.Looks[number]
		part.Transparency = if shown then look.Transparency else 1
		part.CanCollide = shown and look.Solid
		part.CanQuery = shown and look.Solid
		part.Color = look.Color
		part.Material = look.Material
		part.MaterialVariant = look.Variant
		for _, picture in part:GetChildren() do
			if picture:IsA("Decal") then
				picture.Transparency = if shown then 0 else 1
			end
		end
	end
end

-- Breaks what is left of a piece.
function CastleShell._break(self: any, piece: Piece, fell: boolean)
	if piece.Broken then
		return
	end
	piece.Broken = true
	local parts = if #piece.Bodies > 0 then self._cutter:Close(piece.Bodies) else piece.Parts
	if #parts > 0 then
		self._remote:FireAllClients(parts, fell)
	end
	setShown(piece, false)
	if piece.Hidden then
		table.insert(self._loose, { Cells = piece.Cells, Fell = fell })
	end
end

function CastleShell._lose(self: any, piece: Piece, fallen: boolean)
	if piece.Broken then
		return
	end
	piece.Left -= 1
	piece.Fell += if fallen then 1 else 0
	if 1 - piece.Left / #piece.Cells >= piece.BreakAt then
		-- It comes down whole if much of its ice did, or else its last crumbs burst.
		self:_break(piece, piece.Fell / #piece.Cells > 0.3)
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
			local look = piece.Looks[number]
			if piece.Village then
				if not VillageConfig.Details[part.Name] then
					part.Material = CastleConfig.Material
					part.MaterialVariant = CastleConfig.Cracks[worn].Variant
					part.Color = look.Color:Lerp(Color3.new():Lerp(VillageConfig.Frost, VillageConfig.Dim), VillageConfig.FrostShare)
				end
			elseif part.Name ~= "Lantern" then
				part.MaterialVariant = CastleConfig.Cracks[worn].Variant
				part.Color = look.Color:Lerp(CastleConfig.Worn, worn / #CastleConfig.Cracks * 0.35)
			end
		end
		self._cutter:Match(piece.Bodies)
	end
end

-- Takes the ice that went with broken towers and small things out of the field. Returns what went, to be paid for.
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
	self._cutter:Restore()
	for _, piece in self._pieces do
		piece.Broken = false
		piece.Fell = 0
		piece.Worn = 0
		piece.Steps = 0
		piece.Left = #piece.Cells
		setShown(piece, true)
	end
end

return CastleShell
