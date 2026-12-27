--!strict
-- ClearIceMesh: one see-through piece of ice as a mesh, made on this client from cells that are ice or not. Every face
-- between a cell of ice and an empty one becomes two triangles; their corners are pulled to where the ice thins out and
-- set a little askew, so it looks like cut ice and not like blocks. Only what changed is made again.
--
-- Needs "Allow Mesh / Image APIs" in the experience's settings. Without it `new` returns nil.

local AssetService = game:GetService("AssetService")

local MeltConfig = require(game:GetService("ReplicatedStorage").Shared.Config.MeltConfig)

local ClearIceMesh = {}
ClearIceMesh.__index = ClearIceMesh

local CELL = MeltConfig.Cell
local SHADES = 6 -- colours from the foot to the top
local FROSTS = 5 -- ... each from clear to white
local STEP = 1 / 30 -- seconds between two steps of ice that shrinks
local WARMS = 4 -- ... and each from cold to lit by the evening sky
local EDGES: { { Vector3 } } = {} -- the 12 edges of a cube, between corners
for a = 0, 1 do
	for b = 0, 1 do
		table.insert(EDGES, { Vector3.new(0, a, b), Vector3.new(1, a, b) })
		table.insert(EDGES, { Vector3.new(a, 0, b), Vector3.new(a, 1, b) })
		table.insert(EDGES, { Vector3.new(a, b, 0), Vector3.new(a, b, 1) })
	end
end
-- The six sides of a cell: the way out, and the four corners in order round it.
local SIDES: { { Out: Vector3, Corners: { Vector3 } } } = {}
for _, out in { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis } do
	local up = if math.abs(out.Y) > 0.5 then Vector3.xAxis else Vector3.yAxis
	local side = up:Cross(out)
	local corners = {}
	for _, spot in { -side - up, side - up, side + up, -side + up } do
		-- Cubes sit between cells: the cube at p touches the cells p and p + 1.
		table.insert(corners, (out + spot - Vector3.one) / 2)
	end
	table.insert(SIDES, { Out = out, Corners = corners })
end

export type Cells = { X: number, Y: number, Z: number, Low: Vector3 }

local function build(cells: Cells, mesh: EditableMesh, part: MeshPart, isHidden: (Vector3) -> boolean, getDistance: (Vector3) -> number)
	return setmetatable({
		Part = part,
		_mesh = mesh,
		_cells = cells,
		_middle = part.Position,
		_isHidden = isHidden, -- true for a spot nobody can see, inside the animal
		_getDistance = getDistance, -- studs from a spot to the surface of the untouched ice, negative in it
		_depths = {} :: { [Vector3]: number }, -- the same for the middles of cells, kept
		_looks = buffer.create(cells.X * cells.Y * cells.Z),
		_fills = buffer.create(cells.X * cells.Y * cells.Z * 4), -- how full each cell is drawn: follows its look, never in one jump
		_moving = {} :: { [number]: { Cell: Vector3, Goal: number } }, -- cells on their way there; Goal 0: broken, shrinks away
		_stepAt = 0,
		_dirty = {} :: { [Vector3]: boolean }, -- cells whose sides have to be made again
		_faces = {} :: { [Vector3]: { number } },
		_corners = {} :: { [Vector3]: number }, -- by cube
		_normals = {} :: { [Vector3]: { number } },
		_spare = {} :: { number }, -- normals to use again
		_shades = {} :: { { number } }, -- by look, then from the foot up, then from clear to frosted
	}, ClearIceMesh)
end

export type ClearIceMesh = typeof(build((nil :: any) :: Cells, (nil :: any) :: EditableMesh, (nil :: any) :: MeshPart, (nil :: any) :: (Vector3) -> boolean, (nil :: any) :: (Vector3) -> number))

function ClearIceMesh.new(cells: Cells, isHidden: (Vector3) -> boolean, getDistance: (Vector3) -> number): ClearIceMesh?
	local made, mesh, part = pcall(function(): (EditableMesh, MeshPart)
		local mesh = AssetService:CreateEditableMesh()
		-- Two tiny triangles in the far corners, so the part is as big as the whole box from the start.
		local half = Vector3.new(cells.X, cells.Y, cells.Z) * CELL / 2
		for _, corner in { -half, half } do
			local tiny = corner * 0.999
			mesh:AddTriangle(mesh:AddVertex(corner), mesh:AddVertex(tiny), mesh:AddVertex(Vector3.new(corner.X, tiny.Y, corner.Z)))
		end
		local new = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
		return mesh, new
	end)
	if not made then
		warn(`ClearIceMesh: no mesh ({mesh})`)
		return nil
	end
	part.Name = "ClearIceMesh"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Position = cells.Low + Vector3.new(cells.X, cells.Y, cells.Z) * CELL / 2
	part.Color = MeltConfig.ClearIce.Tint
	part.Material = MeltConfig.ClearIce.Material
	part.Reflectance = MeltConfig.ClearIce.Reflectance
	local self = build(cells, mesh, part, isHidden, getDistance)
	local look = MeltConfig.ClearIce
	for crack = 1, MeltConfig.CrackSteps do
		local shades = {}
		for shade = 0, SHADES - 1 do
			local color = look.Low:Lerp(look.High, shade / (SHADES - 1)):Lerp(look.Cracked, (crack - 1) / (MeltConfig.CrackSteps - 1) * 0.85)
			local foot = math.max(0, 1 - shade / look.FootShades)
			local cracked = (crack - 1) / (MeltConfig.CrackSteps - 1)
			local alpha = math.min(1, look.Alpha + (look.FootAlpha - look.Alpha) * foot + cracked * look.CrackAlpha)
			for frost = 0, FROSTS - 1 do
				local white = frost / (FROSTS - 1) * look.SnowMost
				local cold = color:Lerp(look.Snow, math.max(foot * 0.15, white))
				for warm = 0, WARMS - 1 do
					table.insert(shades, mesh:AddColor(cold:Lerp(look.Warm, warm / (WARMS - 1) * look.WarmMost), alpha + (look.SnowAlpha - alpha) * white))
				end
			end
		end
		table.insert(self._shades, shades)
	end
	return self
end

local function getFill(self: ClearIceMesh, x: number, y: number, z: number): number
	local cells = self._cells
	y = math.max(y, 0)
	if x < 0 or z < 0 or x >= cells.X or y >= cells.Y or z >= cells.Z then
		return 0
	end
	return buffer.readf32(self._fills, ((z * cells.Y + y) * cells.X + x) * 4)
end

local function getLook(self: ClearIceMesh, x: number, y: number, z: number): number
	local cells = self._cells
	if y < 0 then
		y = 0 -- it goes on into the ground
	end
	if x < 0 or z < 0 or x >= cells.X or y >= cells.Y or z >= cells.Z then
		return 0
	end
	return buffer.readu8(self._looks, (z * cells.Y + y) * cells.X + x)
end

local function markAround(self: ClearIceMesh, x: number, y: number, z: number)
	for dx = -1, 1 do
		for dy = -1, 1 do
			for dz = -1, 1 do
				self._dirty[Vector3.new(x + dx, y + dy, z + dz)] = true
			end
		end
	end
end

function ClearIceMesh.Set(self: ClearIceMesh, x: number, y: number, z: number, look: number)
	local cells = self._cells
	if x < 0 or x >= cells.X then
		return
	end
	local index = (z * cells.Y + y) * cells.X + x
	local before = buffer.readu8(self._looks, index)
	local moving = self._moving[index]
	if (if moving and moving.Goal == 0 then 0 else before) == look then
		return
	end
	local goal = if look > 0 then MeltConfig.CrackFill[look] else 0
	if before > 0 and (look == 0 or look >= before) then
		self._moving[index] = { Cell = Vector3.new(x, y, z), Goal = goal }
	else
		self._moving[index] = nil
		buffer.writef32(self._fills, index * 4, goal)
	end
	if look == 0 and before > 0 then
		return -- still drawn until it has shrunk away (glide)
	end
	buffer.writeu8(self._looks, index, look)
	markAround(self, x, y, z)
end

-- Worn cells sink in and broken ones shrink away, a small step at a time.
local function glide(self: ClearIceMesh)
	if next(self._moving) == nil then
		self._stepAt = 0
		return
	end
	local now = os.clock()
	if self._stepAt == 0 then
		self._stepAt = now
	end
	local dt = now - self._stepAt
	if dt < STEP then
		return
	end
	self._stepAt = now
	dt = math.min(dt, 0.1)
	for index, moving in self._moving do
		local fill = buffer.readf32(self._fills, index * 4)
		if moving.Goal > 0 then
			fill += (moving.Goal - fill) * (1 - math.exp(-dt / MeltConfig.SinkSeconds))
			if math.abs(moving.Goal - fill) < 0.01 then
				fill = moving.Goal
				self._moving[index] = nil
			end
		else
			fill -= dt / MeltConfig.VanishSeconds
			if fill <= 0.05 then
				fill = 0
				self._moving[index] = nil
				buffer.writeu8(self._looks, index, 0)
			end
		end
		buffer.writef32(self._fills, index * 4, fill)
		markAround(self, moving.Cell.X, moving.Cell.Y, moving.Cell.Z)
	end
end

-- How full a cell is, evened out with the ones around it.
local function fillOf(self: ClearIceMesh, x: number, y: number, z: number): number
	local around = getFill(self, x + 1, y, z) + getFill(self, x - 1, y, z) + getFill(self, x, y + 1, z) + getFill(self, x, y - 1, z) + getFill(self, x, y, z + 1) + getFill(self, x, y, z - 1)
	return getFill(self, x, y, z) * 0.45 + around / 6 * 0.55
end

local function depthOf(self: ClearIceMesh, cell: Vector3): number
	local depth = self._depths[cell]
	if not depth then
		depth = self._getDistance(self._cells.Low + (cell + Vector3.one / 2) * CELL)
		self._depths[cell] = depth
	end
	return depth
end

-- Where the ice's surface runs through a cube, in cells, and which way is out of the ice there.
local function cornerOf(self: ClearIceMesh, cube: Vector3): (Vector3, Vector3)
	local sum, count, out = Vector3.zero, 0, Vector3.zero
	for _, edge in EDGES do
		local a, b = cube + edge[1], cube + edge[2]
		local iceA, iceB = getLook(self, a.X, a.Y, a.Z) > 0, getLook(self, b.X, b.Y, b.Z) > 0
		if iceA ~= iceB then
			local fillA, fillB = fillOf(self, a.X, a.Y, a.Z), fillOf(self, b.X, b.Y, b.Z)
			local ice, air = if iceA then a else b, if iceA then b else a
			local depth = depthOf(self, air)
			local way
			if depth > 0 then
				-- There never was ice in the empty one: the surface lies where the shape has it, a bit deeper when cracked.
				local inside = math.max(-depthOf(self, ice), 0.4)
				way = math.clamp(inside / (inside + depth) - (1 - getFill(self, ice.X, ice.Y, ice.Z)), 0.03, 0.97)
				sum += ice:Lerp(air, way)
				out += (air - ice) * (inside + depth) / CELL
			else
				way = if math.abs(fillA - fillB) > 0.01 then math.clamp((fillA - 0.5) / (fillA - fillB), 0.05, 0.95) else 0.5
				sum += a:Lerp(b, way)
				out += (b - a) * (fillA - fillB)
			end
			count += 1
		end
	end
	local random = Random.new((cube.X * 73 + cube.Y * 179 + cube.Z * 283) % 100003)
	local askew = random:NextUnitVector() * MeltConfig.ClearIce.Jitter / CELL
	local place = (if count > 0 then sum / count else cube + Vector3.one / 2) + Vector3.one / 2 + askew
	return Vector3.new(place.X, if cube.Y < 0 then math.min(place.Y, -0.2) else place.Y, place.Z), out
end

-- Makes what changed again. Stops after `seconds`; returns true when all of it is done.
function ClearIceMesh.Update(self: ClearIceMesh, seconds: number): boolean
	glide(self)
	if next(self._dirty) == nil then
		return true
	end
	local mesh = self._mesh
	local cells = self._cells
	local stopAt = os.clock() + seconds
	local origin = cells.Low - self._middle
	-- The corners move with the cells around them, so they are looked up anew for every batch.
	local fresh: { [Vector3]: Vector3 } = {}
	local ways: { [Vector3]: Vector3 } = {}
	local function getCorner(cube: Vector3): (number, Vector3, Vector3)
		local place = fresh[cube]
		local id = self._corners[cube]
		if not place then
			local spot, out = cornerOf(self, cube)
			place = spot * CELL + origin
			fresh[cube] = place
			ways[cube] = out
			if id then
				mesh:SetPosition(id, place)
			else
				id = mesh:AddVertex(place)
				self._corners[cube] = id
			end
		end
		return id, place, ways[cube]
	end
	local count = 0
	for cell in self._dirty do
		count += 1
		if count % 16 == 0 and os.clock() > stopAt then
			break
		end
		self._dirty[cell] = nil
		local old = self._faces[cell]
		if old then
			for _, face in old do
				mesh:RemoveFace(face)
			end
			for _, normal in self._normals[cell] do
				table.insert(self._spare, normal)
			end
			self._faces[cell], self._normals[cell] = nil :: any, nil :: any
		end
		local look = getLook(self, cell.X, cell.Y, cell.Z)
		if look == 0 or cell.Y < 0 then
			continue
		end
		local faces, normals = {}, {}
		for _, side in SIDES do
			local near = cell + side.Out
			if getLook(self, near.X, near.Y, near.Z) > 0 or self._isHidden(cells.Low + (cell + Vector3.one / 2 + side.Out / 2) * CELL) then
				continue
			end
			local ids, places, outs = {}, {}, {}
			for at, corner in side.Corners do
				ids[at], places[at], outs[at] = getCorner(cell + corner)
			end
			for _, three in if (places[1] - places[3]).Magnitude < (places[2] - places[4]).Magnitude then { { 1, 2, 3 }, { 1, 3, 4 } } else { { 1, 2, 4 }, { 2, 3, 4 } } do
				local a, b, c = places[three[1]], places[three[2]], places[three[3]]
				local normal = (b - a):Cross(c - a)
				if normal.Magnitude < 0.01 then
					continue
				end
				local face = mesh:AddTriangle(ids[three[1]], ids[three[2]], ids[three[3]])
				-- Between a flat facet and a round surface.
				local flat = normal.Unit
				local faceNormals = {}
				for at, corner in three do
					local out = outs[corner]
					local way = if out.Magnitude > 0.01 then flat:Lerp(out.Unit, MeltConfig.ClearIce.Smooth) else flat
					way = if way.Magnitude > 0.01 then way.Unit else flat
					local normalId = table.remove(self._spare)
					if normalId then
						mesh:SetNormal(normalId, way)
					else
						normalId = mesh:AddNormal(way)
					end
					faceNormals[at] = normalId
					table.insert(normals, normalId)
				end
				mesh:SetFaceNormals(face, faceNormals)
				local colors = {}
				local slope = MeltConfig.ClearIce.SnowSlope
				for at, spot in { a, b, c } do
					local up = math.clamp((spot.Y - origin.Y) / (cells.Y * CELL), 0, 0.999)
					-- Frost where it faces up, in uneven patches.
					local out = outs[three[at]]
					local level = if out.Magnitude > 0.01 then out.Unit.Y else flat.Y
					local frost = math.clamp((level + math.noise(spot.X / 9, spot.Y / 9, spot.Z / 9) * 0.5 - slope.Min) / (slope.Max - slope.Min), 0, 1)
					-- Milky patches, drawn out along the layers it froze in.
					local size = MeltConfig.ClearIce.CloudSize
					local cloud = math.noise(spot.X / size, spot.Y / size * 2.2, spot.Z / size + 5) + math.noise(spot.X / 5, spot.Y / 3, spot.Z / 5) * 0.45
					frost = math.max(frost, math.clamp(cloud * 2 + 0.3, 0, 1) * MeltConfig.ClearIce.Clouds)
					-- The glow of the sky along the edges that look towards it, stronger higher up.
					local toGlow = (if out.Magnitude > 0.01 then out.Unit else flat):Dot(MeltConfig.ClearIce.WarmFrom)
					local warm = math.clamp((toGlow - 0.25) / 0.6, 0, 1) * (0.35 + up * 0.65)
					colors[at] = self._shades[look][(math.floor(up * SHADES) * FROSTS + math.round(frost * (FROSTS - 1))) * WARMS + math.round(warm * (WARMS - 1)) + 1]
				end
				mesh:SetFaceColors(face, colors)
				table.insert(faces, face)
			end
		end
		if #faces > 0 then
			self._faces[cell], self._normals[cell] = faces, normals
		end
	end
	return next(self._dirty) == nil
end

return ClearIceMesh
