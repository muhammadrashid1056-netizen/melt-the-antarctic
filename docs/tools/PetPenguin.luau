--!strict
-- Studio tool, not part of the game: the penguin, sculpted whole (its eyes are separate parts) with PetSkinBaker, its flippers held out.
-- Bake(model, looks, list, store) makes the skins in the list { { rarity, golden } }; store = true keeps them in the owner's account.
local AssetService = game:GetService("AssetService")
local Baker = require(script.Parent.PetSkinBaker)

local Penguin = {}
local V = Vector3.new

type Coat = { [string]: Color3 }
type Pull = { [string]: number }

-- The joints, facing -Z, standing on y = 0. Fl: flippers, K: the mantle (three columns of four), Crest: the plumes over its eyes.
local J: { [string]: Vector3 } = {
	Body = V(0, 0.5, 0.04), Chest = V(0, 1.05, 0.02), Neck = V(0, 1.5, 0), Head = V(0, 1.82, -0.02), Jaw = V(0, 1.93, -0.28), Tail = V(0, 0.36, 0.4),
}
for side = -1, 1, 2 do
	local s = if side < 0 then "L" else "R"
	J[`Foot{s}`] = V(side * 0.21, 0.1, 0)
	J[`Fl{s}1`], J[`Fl{s}2`], J[`Fl{s}3`] = V(side * 0.4, 1.4, 0.02), V(side * 0.76, 1.4, 0.04), V(side * 1.08, 1.4, 0.06)
	J[`Crest{s}1`], J[`Crest{s}2`], J[`Crest{s}3`] = V(side * 0.16, 2.17, -0.19), V(side * 0.36, 2.24, 0.02), V(side * 0.54, 2.18, 0.26)
end
local ROWS = { 1.5, 1.15, 0.8, 0.45 }
local COLUMNS = { -50, 0, 50 } -- degrees from the middle of its back
for c, a in COLUMNS do
	for r, y in ROWS do
		J[`K{c}{r}`] = V(math.sin(math.rad(a)) * 0.46, y, math.cos(math.rad(a)) * 0.42 + 0.05)
	end
end
Penguin.Joints = J

local function soft(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

function Penguin.Sculpt(rarity: number): Baker.Form
	local shapes: { Baker.Shape } = {}
	local function ball(bone: string, paint: string, c: Vector3, h: Vector3, pitch: number?)
		table.insert(shapes, { Bone = bone, Paint = paint, C = c, H = h, Pitch = pitch })
	end
	local function limb(bone: string, paint: string, a: Vector3, b: Vector3, r1: number, r2: number)
		table.insert(shapes, { Bone = bone, Paint = paint, A = a, B = b, R1 = r1, R2 = r2 })
	end
	-- A small one is plump, an emperor broad in the chest.
	local plump = ({ 1.07, 1, 0.98, 1, 1 })[rarity]
	local proud = ({ 0.95, 0.98, 1, 1.05, 1.07 })[rarity]
	ball("Body", "Body", V(0, 0.76, 0.03), V(0.47 * plump, 0.56, 0.44 * plump))
	ball("Chest", "Body", V(0, 1.18, -0.02), V(0.42 * proud, 0.46, 0.38 * proud))
	limb("Neck", "Body", V(0, 1.42, 0), V(0, 1.8, -0.01), 0.31, 0.25)
	ball("Head", "Body", V(0, 2, -0.03), V(0.275, 0.265, 0.3))
	ball("Head", "Body", V(0, 1.96, -0.22), V(0.18, 0.16, 0.17))
	limb("Tail", "Tail", V(0, 0.4, 0.34), V(0, 0.2, 0.66), 0.15, 0.05)
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		ball("Body", "Body", V(side * 0.22, 0.42, 0), V(0.23, 0.26, 0.27))
		limb(`Foot{s}`, "Foot", V(side * 0.21, 0.24, 0), V(side * 0.21, 0.09, 0), 0.12, 0.085)
		-- Flat, broad in the middle, rounded at the end.
		limb(`Fl{s}1`, "Flipper", V(side * 0.3, 1.38, 0.01), V(side * 0.46, 1.4, 0.02), 0.13, 0.085)
		ball(`Fl{s}1`, "Flipper", V(side * 0.6, 1.4, 0.03), V(0.25, 0.062, 0.165))
		ball(`Fl{s}2`, "Flipper", V(side * 0.92, 1.4, 0.05), V(0.28, 0.054, 0.165))
		ball(`Fl{s}3`, "Flipper", V(side * 1.2, 1.4, 0.075), V(0.23, 0.046, 0.125))
	end
	return Baker.Form(shapes, J, 0.035, 0.05)
end

local ROUND = { 0.45, 0.9, 1, 0.9, 0.2 }
local LONG = { 0.35, 0.75, 1, 1, 0.9, 0.7, 0.12 }
local SPIKE = { 0.5, 1, 0.9, 0.6, 0.06 }

-- A feather through these spots: flat, up says which side is its upper one.
local function blade(path: { Vector3 }, up: Vector3, wide: number, thick: number, shape: { number }, color: (number, number) -> Color3, extra: { Bone: string?, Pull: { Pull }?, Root: Vector3?, Normal: Vector3? }): Baker.Patch
	local points, normals, faces, colors, pulls = {}, {}, {}, {}, {}
	for i, p in path do
		local way = (path[math.min(i + 1, #path)] - path[math.max(i - 1, 1)]).Unit
		local side = way:Cross(up).Unit
		local out = side:Cross(way).Unit
		if out:Dot(up) < 0 then
			out = -out
		end
		local w, h = wide * shape[i] / 2, thick * math.max(shape[i], 0.3) / 2
		for k, c in { side * w, out * h, -side * w, out * -h } do
			table.insert(points, p + c)
			table.insert(normals, if extra.Normal then (extra.Normal + out * (if k == 4 then -0.3 else 0.12) + c.Unit * 0.12).Unit elseif k == 2 then out elseif k == 4 then -out else (c.Unit * 0.6 + out * 0.8).Unit)
			table.insert(colors, color((i - 1) / (#path - 1), k))
			table.insert(pulls, if extra.Pull then extra.Pull[i] else {})
		end
	end
	for i = 0, #path - 2 do
		for k = 0, 3 do
			local a, b, c, e = i * 4 + k + 1, i * 4 + (k + 1) % 4 + 1, i * 4 + 4 + (k + 1) % 4 + 1, i * 4 + 4 + k + 1
			table.insert(faces, { a, b, c })
			table.insert(faces, { a, c, e })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = extra.Bone, Root = extra.Root, Pull = if extra.Pull then pulls else nil, Solid = true }
end

-- A round, bent tube through these spots.
local function tube(path: { Vector3 }, wide: { number }, high: { number }, sides: number, color: (number) -> Color3, bone: string): Baker.Patch
	local points, normals, faces, colors = {}, {}, {}, {}
	for i, p in path do
		local way = (path[math.min(i + 1, #path)] - path[math.max(i - 1, 1)]).Unit
		local side = way:Cross(V(0, 1, 0)).Unit
		local top = side:Cross(way).Unit
		for k = 0, sides - 1 do
			local a = k / sides * math.pi * 2
			table.insert(points, p + side * math.cos(a) * wide[i] + top * math.sin(a) * high[i])
			table.insert(normals, (side * math.cos(a) / wide[i] + top * math.sin(a) / high[i]).Unit)
			table.insert(colors, color((i - 1) / (#path - 1)))
		end
	end
	for i = 0, #path - 2 do
		for k = 0, sides - 1 do
			local a, b, c, e = i * sides + k + 1, i * sides + (k + 1) % sides + 1, (i + 1) * sides + (k + 1) % sides + 1, (i + 1) * sides + k + 1
			table.insert(faces, { a, b, c })
			table.insert(faces, { a, c, e })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = bone }
end

-- Which pieces of the mantle hold a spot: degrees from the middle of its back, and how high.
local function mantled(angle: number, y: number): Pull
	local pull: Pull = {}
	local c = math.clamp((angle + 50) / 50 + 1, 1, 3)
	local r = math.clamp((ROWS[1] - y) / 0.35 + 0.5, 1, 4)
	for i = math.floor(c), math.min(math.floor(c) + 1, 3) do
		for k = math.floor(r), math.min(math.floor(r) + 1, 4) do
			local w = (1 - math.abs(c - i)) * (1 - math.abs(r - k))
			if w > 0.001 then
				pull[`K{i}{k}`] = w
			end
		end
	end
	return pull
end

function Penguin.Make(form: Baker.Form, rarity: number, coat: Coat): (EditableMesh, EditableMesh?)
	local random = Random.new(70 + rarity)
	local skin: { Baker.Patch }, glow: { Baker.Patch } = {}, {}
	-- Where the dark back ends and the white front begins: degrees from the middle of its front.
	local function edge(y: number): number
		return 72 + 9 * math.sin((y - 0.5) * 3.4) - 26 * soft(1.25, 1.6, y)
	end
	local function around(p: Vector3): number
		return math.deg(math.atan2(math.abs(p.X), -(p.Z - 0.02)))
	end
	local function onBody(a: number, y: number): Baker.Dot?
		local way = V(math.sin(math.rad(a)), 0, -math.cos(math.rad(a)))
		return Baker.Hit(form, V(0, y, 0.02) + way * 1.1, -way)
	end

	-- Small close feathers on its back, each over the next one below.
	for row = 0, 8 do
		local y = 0.5 + row * 0.125
		for k = 0, 11 do
			local a = 180 + ((k + (row % 2) * 0.5) - 5.75) * 17
			local off = math.abs((a + 180) % 360 - 180)
			-- Not under the flippers.
			if off > edge(y) + 13 and not (y > 1.18 and off < 118) then
				local hit = onBody(a, y)
				if hit then
					local n = hit.Normal
					local down = (V(0, -1, 0) - n * V(0, -1, 0):Dot(n)).Unit
					local shade = random:NextNumber(-0.03, 0.03)
					local base = coat.Back:Lerp(if shade > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(shade))
					local path = {}
					for i = 0, 4 do
						path[i + 1] = hit.At + n * (0.006 + 0.004 * i) + down * 0.055 * i
					end
					table.insert(skin, blade(path, n, 0.17, 0.02, ROUND, function(t, across)
						return base:Lerp(coat.Sheen, if across == 2 then soft(0.5, 1, t) * 0.55 else soft(0.6, 1, t) * 0.8)
					end, { Root = hit.At, Normal = n }))
				end
			end
		end
	end

	-- The beak, its upper half with a hook, a stripe of colour on the lower one.
	table.insert(skin, tube({ V(0, 1.975, -0.26), V(0, 1.98, -0.38), V(0, 1.965, -0.5), V(0, 1.935, -0.6), V(0, 1.885, -0.665), V(0, 1.86, -0.672) }, { 0.095, 0.075, 0.055, 0.038, 0.02, 0.004 }, { 0.085, 0.065, 0.048, 0.036, 0.02, 0.004 }, 10, function(t)
		return coat.Beak:Lerp(coat.BeakTip, soft(0.55, 0.95, t))
	end, "Head"))
	table.insert(skin, tube({ V(0, 1.915, -0.24), V(0, 1.91, -0.38), V(0, 1.9, -0.5), V(0, 1.885, -0.6), V(0, 1.88, -0.625) }, { 0.075, 0.058, 0.042, 0.022, 0.004 }, { 0.05, 0.04, 0.03, 0.016, 0.004 }, 8, function(t)
		return coat.BeakStripe:Lerp(coat.BeakTip, soft(0.6, 1, t))
	end, "Jaw"))

	-- Webbed feet with three toes.
	for side = -1, 1, 2 do
		local bone = `Foot{if side < 0 then "L" else "R"}`
		local foot = V(side * 0.21, 0.045, 0.04)
		local ends = {}
		for k = -1, 1 do
			local a = math.rad(k * 27 + side * 9)
			local way = V(math.sin(a), 0, -math.cos(a))
			local long = 0.36 - math.abs(k) * 0.04
			table.insert(ends, foot + way * long * 0.84)
			table.insert(skin, tube({ foot + V(0, 0.035, 0.03), foot + way * long * 0.4 + V(0, 0.012, 0), foot + way * long * 0.82, foot + way * long, foot + way * (long + 0.07) - V(0, 0.022, 0) }, { 0.075, 0.05, 0.04, 0.026, 0.004 }, { 0.055, 0.042, 0.034, 0.024, 0.004 }, 8, function(t)
				return coat.Foot:Lerp(coat.Claw, soft(0.72, 0.8, t))
			end, bone))
		end
		for i = 1, 2 do
			local a, b = ends[i], ends[i + 1]
			local middle = foot:Lerp((a + b) / 2, 0.86)
			local flat = { foot, a, middle, b }
			local points, normals = {}, {}
			for up = -1, 1, 2 do
				for _, p in flat do
					table.insert(points, p + V(0, up * 0.012 - 0.008, 0))
					table.insert(normals, V(0, up, 0))
				end
			end
			local web = {}
			for _ = 1, 8 do
				table.insert(web, coat.Web)
			end
			table.insert(skin, { Points = points, Normals = normals, Faces = { { 1, 2, 3 }, { 1, 3, 4 }, { 5, 6, 7 }, { 5, 7, 8 } }, Paint = "", Colors = web, Bone = bone })
		end
	end

	-- Plumes over its eyes: a wild yellow crest, or long golden ones that sweep back like a crown.
	if rarity == 3 or rarity == 5 then
		for side = -1, 1, 2 do
			local s = if side < 0 then "L" else "R"
			local count = if rarity == 3 then 9 else 6
			for i = 0, count - 1 do
				local t = i / (count - 1)
				local start = V(side * (0.1 + 0.1 * t), 2.2 - 0.05 * t, -0.24 + 0.13 * t)
				local long = if rarity == 3 then 0.5 + 0.28 * t else 0.72 + 0.4 * math.sin(t * math.pi * 0.8)
				local way = if rarity == 3 then V(side * (0.4 + 0.75 * t), 0.72 - 0.7 * t, 0.62) else V(side * (0.2 + 0.3 * t), 0.72 - 0.42 * t, 0.85)
				local d = way.Unit
				local p = start
				local path, pull = { p }, { { [`Crest{s}1`] = 1 } :: Pull }
				for k = 2, 7 do
					p += d * long / 6
					d = (d + V(0, if rarity == 3 then -0.15 else -0.34 + 0.035 * k, 0.03)).Unit
					path[k] = p
					local at = (k - 1) / 6 * long / 0.29
					pull[k] = if at < 1 then { [`Crest{s}1`] = 1 - at, [`Crest{s}2`] = at } elseif at < 2 then { [`Crest{s}2`] = 2 - at, [`Crest{s}3`] = at - 1 } else { [`Crest{s}3`] = 1 }
				end
				table.insert(skin, blade(path, V(side * 0.35, 1, 0.1).Unit, if rarity == 3 then 0.085 else 0.15, 0.03, LONG, function(u)
					return coat.Crest:Lerp(coat.CrestTip, soft(0.35, 1, u))
				end, { Pull = pull }))
			end
		end
		if rarity == 3 then
			-- Short black spikes on its crown.
			for i = -2, 2 do
				for k = 0, 1 do
					local start = V(i * 0.06, 2.235 - math.abs(i) * 0.018, -0.08 + k * 0.1)
					local d = V(i * 0.16, 1, 0.5 + k * 0.2).Unit
					local path = {}
					for j = 0, 4 do
						path[j + 1] = start + d * j * 0.045 + V(0, 0, j * j * 0.004)
					end
					table.insert(skin, blade(path, V(0, 0.3, -1).Unit, 0.06, 0.035, SPIKE, function()
						return coat.Head
					end, { Bone = "Head" }))
				end
			end
		end
	end

	-- The mantle of an emperor: rows of long feathers from the shoulders, short and silver, or down to the ground, its hem alight.
	if rarity >= 4 then
		local rows = if rarity == 4 then { { 0.98, 0.42, 66 }, { 1.22, 0.42, 58 }, { 1.44, 0.4, 54 } } else { { 0.76, 0.66, 68 }, { 1.0, 0.66, 70 }, { 1.24, 0.62, 58 }, { 1.47, 0.56, 54 } }
		for r, row in rows do
			local count = if rarity == 4 then 10 else 12
			for k = 0, count - 1 do
				local a = (k / (count - 1) * 2 - 1) * row[3] + (if r % 2 == 0 then 4 else -4) * (if k == 0 or k == count - 1 then 0 else 1)
				local hit = onBody(180 - a, row[1])
				-- Never from a flipper.
				if hit and V(hit.At.X, 0, hit.At.Z).Magnitude < 0.5 then
					local out = V(math.sin(math.rad(a)), 0, math.cos(math.rad(a)))
					local long = row[2] * random:NextNumber(0.94, 1.06)
					local path, pull = {}, {}
					local p = hit.At + out * (0.015 + r * 0.012)
					local d = (V(0, -1, 0) + out * (if rarity == 5 then 0.3 else 0.22)).Unit
					for i = 1, 7 do
						if i > 1 then
							p += d * long / 6
							-- Lies on what is under it.
							local deep = form.Dist(p)
							local least = 0.03 + r * 0.013
							if deep < least and p.Y > 0.3 then
								p += out * (least - deep)
							end
						end
						path[i] = V(p.X, math.max(p.Y, 0.07 + 0.012 * r), p.Z)
						pull[i] = mantled(a, p.Y)
					end
					local wide = (if rarity == 5 then 0.29 else 0.25) * random:NextNumber(0.95, 1.05)
					local last = r == 1
					table.insert(skin, blade(path, out, wide, 0.03, LONG, function(t, across)
						local c = coat.Mantle:Lerp(coat.MantleTip, soft(0.45, 1, t) * (if last then 1 else 0.75))
						return if across == 2 then c:Lerp(coat.MantleTip, 0.12) else c
					end, { Pull = pull }))
					if rarity == 5 and (last or r == 2) then
						-- A fine line of light down its shaft, at the hem.
						local line = {}
						for i, q in path do
							line[i] = q + out * 0.021
						end
						table.insert(glow, blade(line, out, if last then 0.026 else 0.014, 0.014, { 0.02, 0.05, 0.2, 0.7, 1, 0.8, 0.1 }, function()
							return coat.Mark
						end, { Pull = pull }))
					end
				end
			end
		end
	end

	local function paintAt(p: Vector3, n: Vector3, shares: { [string]: number }): Color3
		local a = around(p)
		local line = edge(p.Y)
		local front = soft(line + 3.5, line - 3.5, a)
		local light = coat.Light:Lerp(coat.Chest, soft(1.0, 1.5, p.Y))
		local body = coat.Back:Lerp(light, front)
		if rarity >= 4 then
			body = body:Lerp(coat.Line, soft(8, 4, math.abs(a - line - 5)) * soft(0.3, 0.5, p.Y))
		end
		-- The head and the throat, each kind in its own way.
		local x, y, z = math.abs(p.X), p.Y, p.Z
		local head = coat.Head
		local from = 1.6
		if rarity == 1 then
			head = coat.Back:Lerp(coat.Light, soft(1.99, 1.93, y + z * 0.12) * soft(0.1, 0.02, z))
			from = 1.7
		elseif rarity == 2 then
			-- A white band over the crown from eye to eye.
			head = head:Lerp(coat.Light, soft(0.075, 0.045, math.abs(z + 0.06 - (y - 2.05) * 0.35)) * soft(2.03, 2.07, y))
			from = 1.52
		elseif rarity == 3 then
			from = 1.5
		else
			-- Glowing ears that run down into the chest.
			local ear = soft(0.17, 0.09, (V((z - 0.05) * 1.15, (y - 1.9) * 0.72, 0)).Magnitude) * soft(0.12, 0.17, x)
			local neck = soft(0.12, 0.05, math.abs(z - 0.02 + (1.86 - y) * 0.35)) * soft(1.95, 1.84, y) * soft(1.42, 1.56, y) * soft(0.1, 0.16, x)
			head = head:Lerp(coat.Ear, math.max(ear, neck))
			from = 1.64
			body = body:Lerp(coat.Ear, neck * 0.9)
		end
		local top = soft(from - 0.035, from + 0.035, y - (if rarity == 3 or rarity == 2 then 0 else soft(60, 130, a) * -0.12))
		body = body:Lerp(head, top)
		local sum, r, g, b = 0, 0, 0, 0
		for paint, w in shares do
			local c = body
			if paint == "Flipper" then
				-- Dark above, pale below with a dark front edge.
				local under = soft(0.1, -0.35, n.Y) * soft(0.4, 0.5, x)
				c = coat.Back:Lerp(coat.FlipperTip, soft(0.75, 1.35, x)):Lerp(coat.Light, math.max(under, soft(0.18, 0.2, z - 0.02) * soft(0.6, 0.7, x)))
				c = body:Lerp(c, soft(0.36, 0.46, x))
			elseif paint == "Foot" then
				c = body:Lerp(coat.Foot, soft(0.24, 0.17, y))
			elseif paint == "Tail" then
				c = coat.Back
			end
			sum += w
			r += c.R * w
			g += c.G * w
			b += c.B * w
		end
		-- Down is never quite even.
		local uneven = 1 + math.noise(p.X * 13, p.Y * 13, p.Z * 13) * 0.07
		return Color3.new(math.clamp(r / sum * uneven, 0, 1), math.clamp(g / sum * uneven, 0, 1), math.clamp(b / sum * uneven, 0, 1))
	end
	return Baker.Mesh(form, true, skin, paintAt, coat), if #glow > 0 then Baker.Mesh(form, false, glow, paintAt, coat) else nil
end

function Penguin.Eyes(form: Baker.Form, model: Model)
	for _, part in model:GetChildren() do
		if part.Name:find("^Eye") then
			part:Destroy()
		end
	end
	for side = -1, 1, 2 do
		local way = V(side * 0.86, 0.12, -0.5).Unit
		local hit = Baker.Hit(form, V(side * 0.1, 2.06, -0.16) + way * 0.8, -way)
		if not hit then
			continue
		end
		local face = CFrame.lookAt(hit.At, hit.At + way)
		local function ball(name: string, paint: string?, size: Vector3, at: Vector3, color: Color3, turn: number?): Part
			local part = Instance.new("Part")
			part.Name = name
			part.Size = size
			part.Color = color
			part.Material = Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.CastShadow = false
			part.CFrame = face * CFrame.new(at) * CFrame.Angles(0, 0, turn or 0)
			part:SetAttribute("Bone", "Head")
			if paint then
				part:SetAttribute("Paint", paint)
			end
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Sphere
			round.Parent = part
			part.Parent = model
			return part
		end
		ball("EyeRim", "Rim", V(0.185, 0.185, 0.1), V(0, 0, 0.02), Color3.new(1, 1, 1))
		ball("EyeColor", "Eye", V(0.155, 0.155, 0.1), V(0, 0, 0.007), Color3.new(1, 1, 1))
		ball("EyePupil", nil, V(0.092, 0.092, 0.06), V(0, 0, -0.018), Color3.fromRGB(10, 10, 12))
		ball("EyeShine", nil, V(0.026, 0.026, 0.014), V(side * -0.02, 0.028, -0.044), Color3.new(1, 1, 1))
		-- A straight brow, a little lower in front: it means business.
		ball("EyeLid", "Lid", V(0.205, 0.085, 0.12), V(0, 0.078, 0.024), Color3.new(1, 1, 1), side * 0.22).Material = Enum.Material.Plaster
	end
end

function Penguin.Bake(model: Model, species: any, list: { { any } }, store: boolean): string
	local said = {}
	for _, entry in list do
		local rarity, golden = entry[1], entry[2] == true
		local form = Penguin.Sculpt(rarity)
		Penguin.Eyes(form, model)
		local mesh, light = Penguin.Make(form, rarity, if golden then species.Golden else species.Looks[rarity].Coat)
		for i = 1, 2 do
			local one = if i == 1 then mesh else light
			if one then
				local name = `{if golden then "GoldenSkin" else "Skin"}{rarity}{if i == 2 then "Glow" else ""}`
				table.insert(said, `{name} {#one:GetFaces()} triangles`)
				if store then
					table.insert(said, Baker.Store(one, model, name, J, golden, rarity, rarity, i == 2))
				else
					local part = AssetService:CreateMeshPartAsync(Content.fromObject(one))
					part.Name = name
					part.Color = Color3.new(1, 1, 1)
					part.Material = Enum.Material.Plaster
					part.Anchored = true
					part.CFrame = CFrame.new(one:GetCenter())
					part:SetAttribute("Skin", if golden then "Golden" else "Look")
					part:SetAttribute("From", rarity)
					part:SetAttribute("To", rarity)
					if i == 2 then
						part:SetAttribute("Glows", true)
					end
					for joint, at in J do
						local bone = Instance.new("Bone")
						bone.Name = joint
						bone.CFrame = CFrame.new(at - one:GetCenter())
						bone.Parent = part
					end
					local old = model:FindFirstChild(name)
					if old then
						old:Destroy()
					end
					part.Parent = model
				end
			end
		end
		task.wait(0.3)
	end
	return table.concat(said, "\n")
end

return Penguin
