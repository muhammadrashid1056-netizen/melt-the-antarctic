--!strict
-- Studio tool, not part of the game: sculpts one smooth skin for a pet from simple shapes (balls and limbs, melted together), with bones and
-- blended colours. The head, ears and paws of the model stay as they are. Run it from the command bar (see docs/tools/README.md).
local AssetService = game:GetService("AssetService")

local Baker = {}

-- A ball { Bone, Paint, C, H, Pitch } or a limb { Bone, Paint, A, B, R1, R2 }.
export type Shape = { Bone: string, Paint: string, C: Vector3?, H: Vector3?, Pitch: number?, A: Vector3?, B: Vector3?, R1: number?, R2: number? }
export type Dot = { At: Vector3, Normal: Vector3 }
export type Form = { Shapes: { Shape }, Blend: number, Cell: number, Joints: { [string]: Vector3 }, Far: (p: Vector3) -> { number }, Dist: (p: Vector3) -> number, Normal: (p: Vector3) -> Vector3, Points: { Vector3 }, Normals: { Vector3 }, Faces: { { number } } }

function Baker.Form(shapes: { Shape }, joints: { [string]: Vector3 }, blend: number, cell: number): Form
	local tests: { (Vector3) -> number } = {}
	local low, high = Vector3.one * 1e9, Vector3.one * -1e9
	for _, shape in shapes do
		if shape.C and shape.H then
			local c, h = shape.C, shape.H
			local turn = CFrame.Angles(math.rad(shape.Pitch or 0), 0, 0):Inverse()
			table.insert(tests, function(p)
				local q = turn * (p - c)
				local near = (q / h).Magnitude
				local slope = (q / (h * h)).Magnitude
				return if slope < 1e-4 then -math.min(h.X, h.Y, h.Z) else near * (near - 1) / slope
			end)
			local reach = Vector3.one * math.max(h.Y, h.Z)
			low, high = low:Min(c - Vector3.new(h.X, reach.Y, reach.Z)), high:Max(c + Vector3.new(h.X, reach.Y, reach.Z))
		else
			local a, b, r1, r2 = shape.A :: Vector3, shape.B :: Vector3, shape.R1 :: number, shape.R2 :: number
			local way = b - a
			local long = way:Dot(way)
			table.insert(tests, function(p)
				local t = math.clamp((p - a):Dot(way) / long, 0, 1)
				return (p - a - way * t).Magnitude - (r1 + (r2 - r1) * t)
			end)
			local r = Vector3.one * math.max(r1, r2)
			low, high = low:Min(a - r):Min(b - r), high:Max(a + r):Max(b + r)
		end
	end
	local function far(p: Vector3): { number }
		local list = table.create(#tests)
		for i, test in tests do
			list[i] = test(p)
		end
		return list
	end
	local function dist(p: Vector3): number
		local sum = 0
		for _, test in tests do
			local d = test(p)
			if d < blend * 9 then
				sum += math.exp(-d / blend)
			end
		end
		return if sum > 0 then -blend * math.log(sum) else blend * 9
	end
	local e = 0.012
	local function normal(p: Vector3): Vector3
		return Vector3.new(
			dist(p + Vector3.new(e, 0, 0)) - dist(p - Vector3.new(e, 0, 0)),
			dist(p + Vector3.new(0, e, 0)) - dist(p - Vector3.new(0, e, 0)),
			dist(p + Vector3.new(0, 0, e)) - dist(p - Vector3.new(0, 0, e))
		).Unit
	end

	-- One point in every cell that the surface goes through, then a face over every edge that it cuts.
	low -= Vector3.one * (blend * 2 + cell)
	high += Vector3.one * (blend * 2 + cell)
	local nx, ny, nz = math.ceil((high.X - low.X) / cell), math.ceil((high.Y - low.Y) / cell), math.ceil((high.Z - low.Z) / cell)
	local function id(x: number, y: number, z: number): number
		return x + (nx + 1) * (y + (ny + 1) * z)
	end
	local value: { [number]: number } = {}
	for z = 0, nz do
		for y = 0, ny do
			for x = 0, nx do
				value[id(x, y, z)] = dist(low + Vector3.new(x, y, z) * cell)
			end
		end
		if z % 6 == 0 then
			task.wait()
		end
	end
	local points: { Vector3 }, normals: { Vector3 }, faces: { { number } } = {}, {}, {}
	local own: { [number]: number } = {}
	for z = 0, nz - 1 do
		for y = 0, ny - 1 do
			for x = 0, nx - 1 do
				local sum, count = Vector3.zero, 0
				for axis = 1, 3 do
					for u = 0, 1 do
						for v = 0, 1 do
							local a = if axis == 1 then Vector3.new(0, u, v) elseif axis == 2 then Vector3.new(u, 0, v) else Vector3.new(u, v, 0)
							local b = a + (if axis == 1 then Vector3.xAxis elseif axis == 2 then Vector3.yAxis else Vector3.zAxis)
							local da, db = value[id(x + a.X, y + a.Y, z + a.Z)], value[id(x + b.X, y + b.Y, z + b.Z)]
							if (da < 0) ~= (db < 0) then
								sum += a + (b - a) * (da / (da - db))
								count += 1
							end
						end
					end
				end
				if count > 0 then
					local p = low + (Vector3.new(x, y, z) + sum / count) * cell
					for _ = 1, 2 do
						p -= normal(p) * dist(p)
					end
					table.insert(points, p)
					table.insert(normals, normal(p))
					own[id(x, y, z)] = #points
				end
			end
		end
	end
	local function face(a: number?, b: number?, c: number?, d: number?)
		if not (a and b and c and d) then
			return
		end
		local flat = (points[b] - points[a]):Cross(points[c] - points[a]) + (points[c] - points[a]):Cross(points[d] - points[a])
		local out = normals[a] + normals[b] + normals[c] + normals[d]
		if flat:Dot(out) < 0 then
			b, d = d, b
		end
		table.insert(faces, { a, b :: number, c } :: { number })
		table.insert(faces, { a, c, d :: number } :: { number })
	end
	for z = 1, nz - 1 do
		for y = 1, ny - 1 do
			for x = 1, nx - 1 do
				local here = value[id(x, y, z)] < 0
				if here ~= (value[id(x + 1, y, z)] < 0) then
					face(own[id(x, y - 1, z - 1)], own[id(x, y, z - 1)], own[id(x, y, z)], own[id(x, y - 1, z)])
				end
				if here ~= (value[id(x, y + 1, z)] < 0) then
					face(own[id(x - 1, y, z - 1)], own[id(x, y, z - 1)], own[id(x, y, z)], own[id(x - 1, y, z)])
				end
				if here ~= (value[id(x, y, z + 1)] < 0) then
					face(own[id(x - 1, y - 1, z)], own[id(x, y - 1, z)], own[id(x, y, z)], own[id(x - 1, y, z)])
				end
			end
		end
	end
	return { Shapes = shapes, Blend = blend, Cell = cell, Joints = joints, Far = far, Dist = dist, Normal = normal, Points = points, Normals = normals, Faces = faces }
end

-- Where a line from outside first meets the skin.
function Baker.Hit(form: Form, from: Vector3, way: Vector3): Dot?
	local p = from
	way = way.Unit
	for _ = 1, 90 do
		local d = form.Dist(p)
		if d < 0.002 then
			return { At = p, Normal = form.Normal(p) }
		end
		p += way * math.max(d * 0.7, 0.003)
		if (p - from).Magnitude > 4 then
			return nil
		end
	end
	return nil
end

local function onto(form: Form, p: Vector3, lift: number): (Vector3, Vector3)
	for _ = 1, 3 do
		p -= form.Normal(p) * form.Dist(p)
	end
	local n = form.Normal(p)
	return p + n * lift, n
end

export type Patch = { Points: { Vector3 }, Normals: { Vector3 }, Faces: { { number } }, Paint: string, Colors: { Color3 }?, Bone: string?, Root: Vector3?, Solid: boolean?, Pull: { { [string]: number } }? }

-- Pull: each point's own bones and weights. Colors: one for each point instead of Paint. Bone: hangs on this bone alone. Root: moves with this spot of the skin. Solid: each face looks
-- away from the middle of its lock, not the way of its (softened) normals.
-- A flat spot on the skin: an uneven oval, wide by long, turned by angle.
function Baker.Spot(form: Form, hit: Dot, wide: number, long: number, angle: number, paint: string, lift: number): Patch
	local u = hit.Normal:Cross(if math.abs(hit.Normal.Z) > 0.9 then Vector3.yAxis else Vector3.zAxis).Unit
	local v = hit.Normal:Cross(u).Unit
	local points: { Vector3 }, normals: { Vector3 }, faces: { { number } } = {}, {}, {}
	local p, n = onto(form, hit.At, lift)
	points[1], normals[1] = p, n
	local sides = 9
	for ring = 1, 2 do
		for i = 0, sides - 1 do
			local a = i / sides * math.pi * 2
			local r = ring / 2 * (1 + 0.13 * math.sin(a * 2 + angle * 5) + 0.09 * math.sin(a * 3 + angle * 3))
			local x, y = math.cos(a) * wide * r, math.sin(a) * long * r
			local q, m = onto(form, hit.At + u * (x * math.cos(angle) - y * math.sin(angle)) + v * (x * math.sin(angle) + y * math.cos(angle)), if ring == 2 then lift * 0.3 else lift)
			table.insert(points, q)
			table.insert(normals, m)
		end
	end
	for i = 0, sides - 1 do
		local j = (i + 1) % sides
		table.insert(faces, { 1, 2 + i, 2 + j })
		table.insert(faces, { 2 + i, 2 + sides + i, 2 + sides + j })
		table.insert(faces, { 2 + i, 2 + sides + j, 2 + j })
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = paint }
end

-- A painted line on the skin through these places (across, along; from the spot), pointed at both ends unless closed.
function Baker.Line(form: Form, hit: Dot, path: { { number } }, wide: number, paint: string, lift: number, closed: boolean?): Patch
	local u = hit.Normal:Cross(if math.abs(hit.Normal.Z) > 0.9 then Vector3.yAxis else Vector3.zAxis).Unit
	local v = hit.Normal:Cross(u).Unit
	local mid: { Vector3 }, up: { Vector3 } = {}, {}
	for i, at in path do
		mid[i], up[i] = onto(form, hit.At + u * at[1] + v * at[2], lift)
	end
	local points: { Vector3 }, normals: { Vector3 }, faces: { { number } } = {}, {}, {}
	local n = #path
	for i = 1, n do
		local way = mid[if closed then i % n + 1 else math.min(i + 1, n)] - mid[if closed then (i - 2) % n + 1 else math.max(i - 1, 1)]
		local side = up[i]:Cross(way).Unit
		local w = wide / 2 * (if closed then 1 else math.max(math.sin((i - 0.5) / n * math.pi) ^ 0.6, 0.15))
		for s = -1, 1 do
			local p, m = onto(form, mid[i] + side * w * s, if s == 0 then lift else lift * 0.4)
			table.insert(points, p)
			table.insert(normals, m)
		end
	end
	for i = 1, if closed then n else n - 1 do
		local a, b = (i - 1) * 3, (i % n) * 3
		for s = 1, 2 do
			table.insert(faces, { a + s, a + s + 1, b + s + 1 })
			table.insert(faces, { a + s, b + s + 1, b + s })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = paint }
end

-- The finished mesh. paintAt gives the colour of a spot on the skin; the skin is left out if there are only patches.
function Baker.Mesh(form: Form, skin: boolean, patches: { Patch }, paintAt: (p: Vector3, n: Vector3, shares: { [string]: number }) -> Color3, coat: { [string]: Color3 }): EditableMesh
	local mesh = AssetService:CreateEditableMesh()
	local bones: { [string]: number } = {}
	local names: { string } = {}
	for name in form.Joints do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		bones[name] = mesh:AddBone({ Name = name, CFrame = CFrame.new(form.Joints[name]), Virtual = false })
	end
	local function shares(p: Vector3, soft: number, by: string): { [string]: number }
		local list = form.Far(p)
		local near = math.huge
		for _, d in list do
			near = math.min(near, d)
		end
		local all: { [string]: number } = {}
		for i, d in list do
			local w = math.exp(-(d - near) / soft)
			if w > 0.004 then
				local key = (form.Shapes[i] :: any)[by]
				all[key] = (all[key] or 0) + w
			end
		end
		return all
	end
	local function add(points: { Vector3 }, normals: { Vector3 }, faces: { { number } }, colorAt: (number) -> Color3, patch: Patch?)
		local ids = mesh:BatchAdd(Enum.MeshAttribute.Vertex, points) :: { number }
		local list = table.create(#faces)
		for i, f in faces do
			-- The front faces the way of the normals.
			local a, b, c = points[f[1]], points[f[2]], points[f[3]]
			local out = normals[f[1]] + normals[f[2]] + normals[f[3]]
			if patch and patch.Solid then
				-- Two rings of four points: away from their middle.
				local ring = (math.min(f[1], f[2], f[3]) - 1) // 4 * 4
				local mid = Vector3.zero
				for k = 1, 8 do
					mid += points[ring + k] / 8
				end
				out = (a + b + c) / 3 - mid
			end
			local flip = (b - a):Cross(c - a):Dot(out) < 0
			list[i] = if flip then { ids[f[1]], ids[f[3]], ids[f[2]] } else { ids[f[1]], ids[f[2]], ids[f[3]] }
		end
		mesh:BatchAdd(Enum.MeshAttribute.Face, list)
		for i, v in ids do
			for _, n in mesh:GetVertexNormals(v) do
				mesh:SetNormal(n, normals[i])
			end
			local color = colorAt(i)
			for _, c in mesh:GetVertexColors(v) do
				mesh:SetColor(c, color)
			end
			local pull: { { any } } = {}
			local at = if patch and patch.Root then patch.Root else points[i]
			for bone, w in if patch and patch.Pull then patch.Pull[i] elseif patch and patch.Bone then { [patch.Bone] = 1 } else shares(at, form.Blend * 1.25, "Bone") do
				table.insert(pull, { bone, w })
			end
			table.sort(pull, function(x, y)
				return x[2] > y[2]
			end)
			local total, use, weights = 0, {}, {}
			for k = 1, math.min(#pull, 4) do
				total += pull[k][2]
			end
			for k = 1, math.min(#pull, 4) do
				use[k] = bones[pull[k][1]]
				weights[k] = pull[k][2] / total
			end
			mesh:SetVertexBones(v, use)
			mesh:SetVertexBoneWeights(v, weights)
			if i % 600 == 0 then
				task.wait()
			end
		end
	end
	if skin then
		add(form.Points, form.Normals, form.Faces, function(i)
			return paintAt(form.Points[i], form.Normals[i], shares(form.Points[i], form.Blend * 1.6, "Paint"))
		end)
	end
	for _, patch in patches do
		add(patch.Points, patch.Normals, patch.Faces, function(i)
			return if patch.Colors then patch.Colors[i] else coat[patch.Paint]
		end, patch)
	end
	return mesh
end

-- Stores a mesh in the owner's account and puts it into the pet's model as a part with bones, instead of the one with the same name.
-- One at a time, and never in play: every mesh that is open takes a lot of memory.
function Baker.Store(mesh: EditableMesh, model: Model, name: string, joints: { [string]: Vector3 }, golden: boolean, from: number, to: number, glows: boolean): string
	local center = mesh:GetCenter()
	local content: Content? = nil
	for _ = 1, 4 do
		local ok, result = pcall(function()
			return (AssetService :: any):CreatePlatformContentAsync(mesh, Enum.AssetType.Mesh, { Name = `PetSkin {model.Name} {name}`, Description = "Pet body" })
		end)
		if ok then
			content = result
			break
		elseif type(result) == "table" and result.RetryAfter then
			task.wait(result.RetryAfter + 1)
		else
			mesh:Destroy()
			error(if type(result) == "table" then `{result.Code} {result.Reason} {result.Message}` else tostring(result))
		end
	end
	mesh:Destroy()
	assert(content, "not stored: too many requests")
	local part: MeshPart? = nil
	for _ = 1, 8 do
		local ok, result = pcall(function()
			return AssetService:CreateMeshPartAsync(content :: Content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Automatic })
		end)
		if ok then
			part = result
			break
		end
		task.wait(3)
	end
	assert(part, `stored as {(content :: Content).Uri}, but it doesn't load yet`)
	part.Name = name
	part.Color = Color3.new(1, 1, 1)
	part.Material = Enum.Material.Plaster
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = CFrame.new(center)
	part:SetAttribute("Skin", if golden then "Golden" else "Look")
	part:SetAttribute("From", from)
	part:SetAttribute("To", to)
	part:SetAttribute("Stored", true)
	if glows then
		part:SetAttribute("Glows", true)
	end
	for joint, at in joints do
		local bone = Instance.new("Bone")
		bone.Name = joint
		bone.CFrame = CFrame.new(at - center)
		bone.Parent = part
	end
	local old = model:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	part.Parent = model
	return `{name} {(content :: Content).Uri}`
end

return Baker
