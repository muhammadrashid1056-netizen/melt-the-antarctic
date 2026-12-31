--!strict
-- Studio tool, not part of the game: the baby mammoth, sculpted whole (head, trunk and tusks too) with PetSkinBaker, and its shaggy coat.
-- Make(rarity, coat, golden) gives the mesh and, for the highest looks, the mesh of what glows.
local Baker = require(script.Parent.PetSkinBaker)

local Mammoth = {}
local V = Vector3.new

type Coat = { [string]: Color3 }

-- The joints, facing -Z, standing on y = 0.
local function pair(list: { [string]: Vector3 }, name: string, at: Vector3)
	local a, b = name:match("^(%a)(.*)$")
	list[`{a}L{b}`] = V(-at.X, at.Y, at.Z)
	list[`{a}R{b}`] = at
end
local J: { [string]: Vector3 } = {
	Chest = V(0, 1.8, -0.1), Body = V(0, 1.8, -0.1), Rear = V(0, 1.75, 0.5), Neck = V(0, 2.1, -0.72), Head = V(0, 2.3, -1.02), Jaw = V(0, 2.02, -1.2),
	EarL = V(-0.5, 2.62, -1.02), EarR = V(0.5, 2.62, -1.02),
	Tail1 = V(0, 2.02, 1.12), Tail2 = V(0, 1.72, 1.24), Tail3 = V(0, 1.42, 1.28),
	Trunk1 = V(0, 2.2, -1.56), Trunk2 = V(0, 1.86, -1.75), Trunk3 = V(0, 1.52, -1.83), Trunk4 = V(0, 1.2, -1.84), Trunk5 = V(0, 0.93, -1.88), Trunk6 = V(0, 0.74, -2.02),
}
pair(J, "F1", V(0.44, 1.5, -0.55))
pair(J, "F2", V(0.45, 0.94, -0.5))
pair(J, "F3", V(0.45, 0.46, -0.55))
pair(J, "F4", V(0.45, 0.17, -0.56))
pair(J, "B1", V(0.42, 1.45, 0.66))
pair(J, "B2", V(0.44, 0.92, 0.58))
pair(J, "B3", V(0.44, 0.45, 0.7))
pair(J, "B4", V(0.44, 0.17, 0.68))
Mammoth.Joints = J

-- By rarity: length of the fur, of the tusks, how far they curl, how thick they are.
local SIZES = {
	{ Fur = 0.26, Tusk = 0.42, Curl = 10, Thick = 0.075 },
	{ Fur = 0.34, Tusk = 0.85, Curl = 45, Thick = 0.1 },
	{ Fur = 0.45, Tusk = 1.55, Curl = 85, Thick = 0.13 },
	{ Fur = 0.5, Tusk = 2, Curl = 125, Thick = 0.145 },
	{ Fur = 0.52, Tusk = 2.15, Curl = 120, Thick = 0.155 },
}

local function soft(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

function Mammoth.Sculpt(): Baker.Form
	local shapes: { Baker.Shape } = {}
	local function ball(bone: string, paint: string, c: Vector3, h: Vector3, pitch: number?)
		table.insert(shapes, { Bone = bone, Paint = paint, C = c, H = h, Pitch = pitch })
	end
	local function limb(bone: string, paint: string, a: Vector3, b: Vector3, r1: number, r2: number)
		table.insert(shapes, { Bone = bone, Paint = paint, A = a, B = b, R1 = r1, R2 = r2 })
	end
	-- A high shoulder, a back that slopes down to the hips.
	ball("Chest", "Coat", V(0, 1.84, -0.42), V(0.66, 0.78, 0.62))
	ball("Body", "Coat", V(0, 1.72, 0.12), V(0.68, 0.7, 0.8))
	ball("Rear", "Coat", V(0, 1.62, 0.62), V(0.62, 0.66, 0.56))
	limb("Neck", "Coat", J.Neck, J.Head + V(0, 0.05, 0), 0.55, 0.47)
	-- The head: broad, with the high dome of a mammoth.
	ball("Head", "Coat", V(0, 2.52, -1.2), V(0.5, 0.52, 0.47))
	ball("Head", "Coat", V(0, 2.94, -1.12), V(0.33, 0.33, 0.33))
	ball("Head", "Face", V(0, 2.32, -1.45), V(0.34, 0.38, 0.27))
	ball("Jaw", "Face", V(0, 1.98, -1.36), V(0.17, 0.13, 0.24), 12)
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		limb("Head", "Face", V(0.2 * side, 2.2, -1.42), V(0.29 * side, 2.02, -1.6), 0.18, 0.135)
		ball(`Ear{s}`, "Ear", V(0.63 * side, 2.5, -0.95), V(0.1, 0.27, 0.21), -12)
		for _, f in { "F", "B" } do
			local function at(n: number): Vector3
				return J[`{f}{s}{n}`]
			end
			local r = if f == "F" then { 0.37, 0.29, 0.265 } else { 0.4, 0.3, 0.26 }
			limb(`{f}{s}1`, "Coat", at(1) - V(0.1 * side, 0, 0), at(2), r[1], r[2])
			limb(`{f}{s}2`, "Leg", at(2), at(3), r[2], r[3])
			limb(`{f}{s}3`, "Leg", at(3), at(4), r[3], 0.27)
			ball(`{f}{s}4`, "Leg", at(4) + V(0, -0.02, -0.03), V(0.3, 0.17, 0.31))
		end
	end
	local radii = { 0.27, 0.225, 0.19, 0.16, 0.135, 0.12, 0.115 }
	for i = 1, 6 do
		local to = if i < 6 then J[`Trunk{i + 1}`] else V(0, 0.68, -2.2)
		limb(`Trunk{i}`, "Trunk", J[`Trunk{i}`], to, radii[i], radii[i + 1])
	end
	limb("Tail1", "Coat", J.Tail1 - V(0, 0, 0.1), J.Tail2, 0.12, 0.085)
	limb("Tail2", "Coat", J.Tail2, J.Tail3, 0.085, 0.07)
	limb("Tail3", "Coat", J.Tail3, J.Tail3 - V(0, 0.12, 0), 0.07, 0.06)
	return Baker.Form(shapes, J, 0.055, 0.094)
end

-- A lock of fur: grows out of the skin, bends down with its own weight and lies on the coat, pointed at the end.
local function lock(form: Baker.Form, hit: Baker.Dot, way: Vector3, long: number, wide: number, from: Color3, to: Color3, hang: number, rise: number): Baker.Patch
	local points, normals, faces, colors = {}, {}, {}, {}
	local rings = 4
	local profile = { 0.7, 1, 0.75, 0.06 }
	local p = hit.At - hit.Normal * 0.03
	local d = (way.Unit + hit.Normal * rise).Unit
	for i = 1, rings do
		local t = (i - 1) / (rings - 1)
		if i > 1 then
			p += d * long / (rings - 1)
			d = (d + V(0, -hang, 0)).Unit
			local deep = form.Dist(p)
			local least = 0.025 + 0.03 * t
			if deep < least then
				p += form.Normal(p) * (least - deep)
			end
		end
		local n = form.Normal(p)
		local side = d:Cross(n)
		side = if side.Magnitude < 0.05 then d:Cross(V(1, 0, 0.3)).Unit else side.Unit
		local out = side:Cross(d).Unit
		if out:Dot(n) < 0 then
			out = -out
		end
		local w = wide * profile[i] / 2
		for _, c in { side * w, out * w * 0.55, -side * w, out * -w * 0.45 } do
			table.insert(points, p + c)
			table.insert(normals, (hit.Normal * 0.55 + out * 0.35 + c.Unit * 0.6).Unit)
			table.insert(colors, from:Lerp(to, t ^ 1.3))
		end
	end
	for i = 0, rings - 2 do
		for k = 0, 3 do
			local a, b, c, e = i * 4 + k + 1, i * 4 + (k + 1) % 4 + 1, i * 4 + 4 + (k + 1) % 4 + 1, i * 4 + 4 + k + 1
			table.insert(faces, { a, b, c })
			table.insert(faces, { a, c, e })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Root = hit.At, Solid = true }
end

-- A tusk: down and out, then up and in again. Which share of it, so that its end can be of another mesh.
local function tusk(side: number, start: Vector3, long: number, curl: number, thick: number, out: number, first: number, last: number, color: (number) -> Color3, extra: number): Baker.Patch
	local points, normals, faces, colors = {}, {}, {}, {}
	local steps, sides = 52, 8
	local p = start
	local count = 0
	for i = 0, steps do
		local t = i / steps
		local pitch = math.rad(-52 + (52 + curl) * t ^ 0.95)
		local yaw = math.rad(out + (-out - 38) * t)
		local d = V(side * math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
		if t >= first - 1e-4 and t <= last + 1e-4 then
			local a = d:Cross(V(side, 0.01, 0)).Unit
			local b = d:Cross(a).Unit
			local r = thick * (1 - 0.35 * t) * math.sqrt(math.max(1 - t ^ 5, 0.003)) + extra
			for k = 0, sides - 1 do
				local q = k / sides * math.pi * 2
				local n = a * math.cos(q) + b * math.sin(q)
				table.insert(points, p + n * r)
				table.insert(normals, (n + d * (if t > 0.9 then 0.8 else 0.05)).Unit)
				table.insert(colors, color(t))
			end
			count += 1
		end
		p += d * long / steps
	end
	for i = 0, count - 2 do
		for k = 0, sides - 1 do
			local j = (k + 1) % sides
			local o = i * sides + 1
			table.insert(faces, { o + k, o + j, o + sides + j })
			table.insert(faces, { o + k, o + sides + j, o + sides + k })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = "Head" }
end

function Mammoth.Make(form: Baker.Form, rarity: number, coat: Coat): (EditableMesh, EditableMesh?)
	local size = SIZES[rarity]
	local random = Random.new(23)
	local skin: { Baker.Patch }, glow: { Baker.Patch } = {}, {}
	local function mixed(color: Color3): Color3
		return color:Lerp(if random:NextNumber() < 0.5 then Color3.new(0, 0, 0) else Color3.new(1, 0.95, 0.85), random:NextNumber(0, 0.07))
	end
	local function hair(hit: Baker.Dot?, way: Vector3, long: number, wide: number, hang: number, rise: number, from: string?, to: string?, list: { Baker.Patch }?)
		if hit then
			local L = long * random:NextNumber(0.82, 1.18)
			table.insert(list or skin, lock(form, hit, way + V(random:NextNumber(-0.16, 0.16), 0, random:NextNumber(-0.16, 0.16)), L, wide * random:NextNumber(0.85, 1.15), mixed(coat[from or "Lock"]), mixed(coat[to or "LockTip"]), hang, rise))
		end
	end

	-- The coat: rows along the flanks from high on the back down to the belly, each over the next.
	local fur = size.Fur
	local rows = if rarity == 1 then { 78, 100 } elseif rarity == 2 then { 58, 80, 102 } else { 40, 60, 80, 102 }
	for side = -1, 1, 2 do
		for r, angle in rows do
			for k = 0, 11 do
				local z = -0.82 + k * 0.165 + (r % 2) * 0.08
				local a = math.rad(angle + random:NextNumber(-4, 4))
				local way = V(math.sin(a) * side, math.cos(a), 0)
				local hit = Baker.Hit(form, V(0, 1.74 - 0.08 * z, z) + way * 1.5, -way)
				if hit and hit.At.Y > 1 then
					local low = r == #rows
					local mossy = rarity == 4 and r <= 2
					hair(hit, V(side * 0.15, -1, 0.22), fur * (if low then 1.25 else 1), 0.2, 0.25, 0.25, if mossy then "Moss" else "Lock", if mossy then "MossTip" elseif rarity == 5 and low then "Smoulder" else "LockTip")
					if rarity == 5 and r >= 3 and k % 2 == 0 then
						hair(hit, V(side * 0.15, -1, 0.3), fur * 1.6, 0.13, 0.25, 0.06, "Ember", "Flame", glow)
					end
				end
			end
		end
		-- Trousers down to the knee.
		for _, leg in { J.FR2, J.BR2 } do
			for k = 0, 5 do
				local a = math.rad(-75 + k * 42)
				local way = V(math.cos(a) * side, 0, math.sin(a))
				local at = V(leg.X * side, leg.Y + 0.2, leg.Z)
				hair(Baker.Hit(form, at + way * 1, -way), V(way.X * 0.1, -1, way.Z * 0.1), fur * 0.85, 0.17, 0.2, 0.12, "Leg", "LockTip")
			end
		end
		-- Cheeks and throat.
		for k = 0, 3 do
			local at = V(0, 2.2, -1.3 + k * 0.15)
			local way = V(side, -0.25, 0).Unit
			hair(Baker.Hit(form, at + way * 1.3, -way), V(side * 0.1, -1, 0.35), fur * 0.85, 0.16, 0.2, 0.2)
		end
	end
	-- The beard under the chin and down the chest.
	for row = 0, 1 do
		for k = -2, 2 do
			-- From below, so that it grows on the chin and the throat, not on the trunk.
			hair(Baker.Hit(form, V(k * 0.11, 0.9, -1.4 + row * 0.24), V(0, 1, 0)), V(k * 0.1, -1, 0.12), fur * (1.15 - row * 0.15), 0.17, 0.2, 0.1)
		end
	end
	-- The forelock, and along the spine a crest: moss on the old one, fire on the highest.
	local crest = if rarity == 4 then { "Moss", "MossTip" } else { "Lock", "LockTip" }
	for k = 0, if rarity == 1 then 9 else 21 do
		local a = k * 2.4
		local r = 0.045 + 0.013 * k
		hair(Baker.Hit(form, V(math.cos(a) * r, 4, -1.12 + math.sin(a) * r), V(0, -1, 0)), V(math.cos(a) * 0.9, -0.1, math.sin(a) * 0.7 - 0.45), 0.14 + fur * 0.45, 0.15, 0.3, 0.3, crest[1], crest[2])
	end
	if rarity >= 2 then
		for k = 0, 15 do
			local z = -0.78 + k * 0.115
			for x = -1, 1 do
				local hit = Baker.Hit(form, V(x * 0.17, 4, z), V(0, -1, 0))
				hair(hit, V(x * 0.7, 0.2, 0.8), fur * 0.9, 0.18, 0.28, 0.35, crest[1], crest[2])
			end
		end
	end
	if rarity == 5 then
		-- The fire: tongues along the head and the spine, highest over the shoulders.
		for k = 0, 21 do
			local z = -1.3 + k * 0.105
			local tall = 0.42 + 0.42 * math.exp(-((z + 0.55) / 0.5) ^ 2)
			for x = -1, 1 do
				if x == 0 or k % 2 == 0 then
					local hit = Baker.Hit(form, V(x * 0.13, 4.2, z), V(0, -1, 0))
					hair(hit, V(x * 0.35, 1, 0.75 + random:NextNumber(-0.15, 0.2)), tall * (if x == 0 then 1 else 0.7), 0.19, -0.14, 0.2, "Ember", "Flame", glow)
				end
			end
		end
	end
	-- The tuft of the tail.
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local way = V(math.cos(a), 0, math.sin(a))
		local list = if rarity == 5 and k % 2 == 0 then glow else skin
		hair(Baker.Hit(form, V(0, 1.33, 1.28) + way * 0.5, -way), V(way.X * 0.3, -1, way.Z * 0.3), 0.2 + fur * 0.5, 0.13, 0.2, 0.15, if list == glow then "Ember" else "Lock", if list == glow then "Flame" else "LockTip", list)
	end
	-- Toenails.
	for name, at in J do
		if name:sub(3) == "4" then
			for k = -1, 1 do
				local a = math.rad(-90 + k * 38)
				local way = V(math.cos(a), 0, math.sin(a))
				local hit = Baker.Hit(form, V(at.X, 0.12, at.Z - 0.03) + way * 0.8, -way)
				if hit then
					table.insert(skin, Baker.Spot(form, hit, 0.075, 0.07, 0, "Nail", 0.018))
				end
			end
		end
	end

	-- Tusks: ivory, darker at the root.
	local function ivory(t: number): Color3
		return coat.TuskRoot:Lerp(coat.Tusk, soft(0, 0.3, t)):Lerp(coat.TuskTip, soft(if rarity == 5 then 0.3 else 0.7, if rarity == 5 then 0.62 else 1, t))
	end
	local function hot(t: number): Color3
		return coat.Ember:Lerp(coat.Flame, soft(0.66, 1, t))
	end
	for side = -1, 1, 2 do
		local start = V(0.27 * side, 2.08, -1.55)
		local split = if rarity == 5 then 16 / 26 else 1
		table.insert(skin, tusk(side, start, size.Tusk, size.Curl, size.Thick, 30, 0, split, ivory, 0))
		if rarity == 5 then
			table.insert(glow, tusk(side, start, size.Tusk, size.Curl, size.Thick, 30, split, 1, hot, 0))
			-- The second pair, wider and lower.
			local low = V(0.3 * side, 1.98, -1.4)
			table.insert(skin, tusk(side, low, 1.25, 70, 0.1, 62, 0, split, ivory, 0))
			table.insert(glow, tusk(side, low, 1.25, 70, 0.1, 62, split, 1, hot, 0))
		elseif rarity == 4 then
			-- Rings of light carved into them.
			for _, at in { 5, 6, 10, 14, 15, 19 } do
				table.insert(glow, tusk(side, start, size.Tusk, size.Curl, size.Thick, 30, at / 26, (at + 0.5) / 26, function()
					return coat.Mark
				end, 0.006))
			end
		end
	end
	if rarity == 4 then
		-- A spiral of light on each shoulder's side of the forehead, and small flowers in the moss.
		local hit = Baker.Hit(form, V(0, 2.66, -2.6), V(0, 0, 1))
		if hit then
			local path = {}
			for i = 0, 24 do
				local a, q = i / 24 * math.pi * 4.2, 0.17 * (0.1 + 0.9 * i / 24)
				table.insert(path, { math.cos(a) * q, math.sin(a) * q })
			end
			table.insert(glow, Baker.Line(form, hit, path, 0.036, "Mark", 0.012))
		end
	end

	local function paintAt(p: Vector3, n: Vector3, shares: { [string]: number }): Color3
		local sum, r, g, b = 0, 0, 0, 0
		for paint, w in shares do
			local c = coat[paint]
			if paint == "Trunk" then
				-- Fine folds, and lighter towards the end.
				c = c:Lerp(coat.Face, soft(1.3, 0.7, p.Y) * 0.6):Lerp(coat.Dark, (0.5 + 0.5 * math.sin(p.Y * 42)) * 0.14)
			elseif paint == "Leg" then
				c = c:Lerp(coat.Dark, soft(0.35, 0.05, p.Y) * 0.35)
			end
			sum += w
			r += c.R * w
			g += c.G * w
			b += c.B * w
		end
		local color = Color3.new(r / sum, g / sum, b / sum)
		local wavy = math.sin(p.Z * 11 + p.X * 4) * 0.05
		return color:Lerp(coat.Dark, soft(0.3, 0.9, -n.Y + wavy) * 0.6)
	end
	local mesh = Baker.Mesh(form, true, skin, paintAt, coat)
	return mesh, if #glow > 0 then Baker.Mesh(form, false, glow, paintAt, coat) else nil
end

return Mammoth
