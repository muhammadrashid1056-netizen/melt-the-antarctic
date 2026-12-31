--!strict
-- Studio tool, not part of the game: the owl, sculpted whole with PetSkinBaker. It stands upright with its wings spread to the sides; every
-- flight feather has a bone of its own, so that PetRigs can fold them. Make(form, rarity, coat) gives the mesh and the mesh of what glows.
local Baker = require(script.Parent.PetSkinBaker)
local PetLookConfig = require(script.Parent.PetLookConfig)

local Owl = {}
local V = Vector3.new

type Coat = { [string]: Color3 }

local WING = PetLookConfig.Wing
local LONG = { 0.74, 0.84, 0.92, 1, 1.12, 1.24, 1.28, 1.22, 1.06 }

local J: { [string]: Vector3 } = {
	Chest = V(0, 1.1, 0), Body = V(0, 1.1, 0), Head = V(0, 1.6, 0.02),
	LegL1 = V(-0.2, 0.62, -0.02), LegR1 = V(0.2, 0.62, -0.02), LegL2 = V(-0.21, 0.16, -0.06), LegR2 = V(0.21, 0.16, -0.06),
}
for i = 1, 5 do
	J[`T{i}`] = V((i - 3) * 0.05, 0.62, 0.27)
end
for n = 1, 3 do
	for k = 1, 5 do
		local a = math.rad((n - 2) * 13)
		J[`Q{n}{k}`] = V((n - 2) * 0.09, 0.62, 0.29) + V(math.sin(a), -math.cos(a), 0) * 0.42 * (k - 1)
	end
end
for side = -1, 1, 2 do
	local at = V(0.4 * side, 1.46, 0.1)
	for i = 1, 9 do
		local s = if side < 0 then "L" else "R"
		J[`W{s}{i}`] = at
		-- Where the feather begins to bend.
		local down = math.rad(WING.Feather[i])
		J[`V{s}{i}`] = at + V(side * math.cos(down), -math.sin(down), 0) * LONG[i] * 0.42
		local lean = math.rad(WING.Lean[i])
		at += V(side * math.cos(lean), -math.sin(lean), 0) * WING.Step[i]
	end
end
Owl.Joints = J

local function soft(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

function Owl.Sculpt(): Baker.Form
	local shapes: { Baker.Shape } = {}
	local function ball(bone: string, paint: string, c: Vector3, h: Vector3, pitch: number?)
		table.insert(shapes, { Bone = bone, Paint = paint, C = c, H = h, Pitch = pitch })
	end
	local function limb(bone: string, paint: string, a: Vector3, b: Vector3, r1: number, r2: number)
		table.insert(shapes, { Bone = bone, Paint = paint, A = a, B = b, R1 = r1, R2 = r2 })
	end
	ball("Body", "Coat", V(0, 1.2, -0.03), V(0.49, 0.54, 0.45))
	ball("Body", "Coat", V(0, 0.88, 0.05), V(0.41, 0.46, 0.39))
	limb("Body", "Coat", V(0, 0.75, 0.14), V(0, 0.55, 0.26), 0.2, 0.1)
	ball("Body", "Coat", V(0, 1.58, -0.01), V(0.45, 0.3, 0.41))
	ball("Head", "Head", V(0, 1.93, -0.02), V(0.47, 0.38, 0.4))
	ball("Head", "Head", V(-0.17, 1.92, -0.22), V(0.24, 0.27, 0.19))
	ball("Head", "Head", V(0.17, 1.92, -0.22), V(0.24, 0.27, 0.19))
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		limb(`Leg{s}1`, "Leg", J[`Leg{s}1`], J[`Leg{s}2`], 0.2, 0.135)
		limb(`Leg{s}2`, "Leg", J[`Leg{s}2`], J[`Leg{s}2`] - V(0, 0.05, 0.02), 0.135, 0.12)
		-- The front edge of the wing.
		limb(`W{s}1`, "Wing", J[`W{s}1`] - V(0.12 * side, 0, 0), J[`W{s}1`], 0.13, 0.115)
		for i = 1, 8 do
			limb(`W{s}{i}`, "Wing", J[`W{s}{i}`], J[`W{s}{i + 1}`], 0.115 - (i - 1) * 0.008, 0.115 - i * 0.008)
		end
	end
	return Baker.Form(shapes, J, 0.045, 0.062)
end

-- A feather: a flat blade with a round end. Its colour by its length.
local ROUND = { 0.4, 0.85, 1, 1, 0.95, 0.75, 0.15 }
local SHARP = { 0.4, 0.85, 1, 0.9, 0.72, 0.45, 0.06 }
local function feather(bone: string?, root: Vector3, way: Vector3, up: Vector3, long: number, wide: number, thick: number, bow: number, shape: { number }, color: (number, number) -> Color3, smooth: Vector3?): Baker.Patch
	local points, normals, faces, colors = {}, {}, {}, {}
	local rings = #shape
	local d = way.Unit
	local p = root
	for i = 1, rings do
		local t = (i - 1) / (rings - 1)
		if i > 1 then
			p += d * long / (rings - 1)
			d = (d - up * bow / (rings - 1)).Unit
		end
		local side = d:Cross(up).Unit
		local out = side:Cross(d).Unit
		if out:Dot(up) < 0 then
			out = -out
		end
		local w = wide * shape[i] / 2
		local h = thick * math.max(shape[i], 0.3) / 2
		for k, c in { side * w, out * h, -side * w, out * -h } do
			table.insert(points, p + c)
			table.insert(normals, if smooth then (smooth + out * (if k == 4 then -0.3 else 0.15) + c.Unit * 0.12).Unit elseif k == 2 then out elseif k == 4 then -out else (c.Unit * 0.7 + out * 0.7).Unit)
			table.insert(colors, color(t, k))
		end
	end
	for i = 0, rings - 2 do
		for k = 0, 3 do
			local a, b, c, e = i * 4 + k + 1, i * 4 + (k + 1) % 4 + 1, i * 4 + 4 + (k + 1) % 4 + 1, i * 4 + 4 + k + 1
			table.insert(faces, { a, b, c })
			table.insert(faces, { a, c, e })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = bone, Root = root, Solid = true }
end

-- A toe with its claw, or the beak: a bent cone.
local function claw(bone: string, root: Vector3, way: Vector3, down: Vector3, long: number, thick: number, bend: number, from: Color3, to: Color3, change: number): Baker.Patch
	local points, normals, faces, colors = {}, {}, {}, {}
	local rings, sides = 6, 6
	local p, d = root, way.Unit
	for i = 0, rings - 1 do
		local t = i / (rings - 1)
		if i > 0 then
			p += d * long / (rings - 1)
			d = (d + down * bend / (rings - 1)).Unit
		end
		local a = d:Cross(if math.abs(d.X) > 0.8 then Vector3.zAxis else Vector3.xAxis).Unit
		local b = d:Cross(a).Unit
		local r = thick * (1 - t ^ 1.7 * 0.94)
		for k = 0, sides - 1 do
			local q = k / sides * math.pi * 2
			local n = a * math.cos(q) + b * math.sin(q)
			table.insert(points, p + n * r)
			table.insert(normals, n)
			table.insert(colors, if t < change then from else to)
		end
	end
	for i = 0, rings - 2 do
		for k = 0, sides - 1 do
			local j = (k + 1) % sides
			local o = i * sides + 1
			table.insert(faces, { o + k, o + j, o + sides + j })
			table.insert(faces, { o + k, o + sides + j, o + sides + k })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = bone }
end

function Owl.Make(form: Baker.Form, rarity: number, coat: Coat): (EditableMesh, EditableMesh?)
	local random = Random.new(31)
	local skin: { Baker.Patch }, glow: { Baker.Patch } = {}, {}
	local grand = rarity >= 4
	local size = ({ 0.86, 0.95, 1.05, 1.15, 1.38 })[rarity] -- of the wing's feathers
	local function mixed(color: Color3): Color3
		return color:Lerp(if random:NextNumber() < 0.5 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1), random:NextNumber(0, 0.05))
	end
	-- From a root colour over a middle to the tip, with bars across on the plainer owls.
	local function flight(barred: boolean): (number) -> Color3
		local a, b, c, bar = mixed(coat.Flight), mixed(coat.FlightMid), mixed(coat.FlightTip), coat.Bar
		local shift = random:NextInteger(0, 1)
		return function(t)
			local color = if t < 0.5 then a:Lerp(b, t * 2) else b:Lerp(c, t * 2 - 1)
			local ring = math.floor(t * 6 + 0.5)
			return if barred and (ring + shift) % 2 == 0 and ring > 0 and ring < 6 then color:Lerp(bar, 0.8) else color
		end
	end

	local back = Vector3.zAxis -- the upper side of a spread wing
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		for i = 1, 9 do
			local bone = `W{s}{i}`
			local at = J[bone]
			local lean = math.rad(WING.Feather[i])
			local way = V(side * math.cos(lean), -math.sin(lean), 0)
			local over = (9 - i) * 0.012
			-- Its root is on one bone, its end on another, so that it bends.
			local function bends(patch: Baker.Patch): Baker.Patch
				local pull = {}
				local rings = #patch.Points // 4
				for r = 1, rings do
					local w = soft(0.12, 0.7, (r - 1) / (rings - 1))
					for _ = 1, 4 do
						table.insert(pull, if w <= 0 then { [bone] = 1 } elseif w >= 1 then { [`V{s}{i}`] = 1 } else { [bone] = 1 - w, [`V{s}{i}`] = w })
					end
				end
				patch.Pull = pull
				return patch
			end
			table.insert(skin, bends(feather(bone, at + back * (over - 0.05) - way * 0.03, way, back, LONG[i] * size, 0.36, 0.03, 0.14, if i > 6 then SHARP else ROUND, flight(not grand))))
			if rarity == 5 then
				-- A fine line of light along its shaft, on both sides.
				for up = -1, 1, 2 do
					table.insert(glow, bends(feather(bone, at + back * (over - 0.05 + up * 0.017) + way * 0.2, way, back, LONG[i] * size * 0.78, 0.035, 0.016, 0.14, { 0.2, 0.7, 1, 1, 0.8, 0.5, 0.1 }, function()
						return coat.Shaft
					end)))
				end
			end
			-- Two rows over their roots, and one below.
			for row = 1, 2 do
				for k = 0, 1 do
					local along = at:Lerp(if i < 9 then J[`W{s}{i + 1}`] else at + way * 0.1, k * 0.5)
					local from, to = mixed(coat.Wing), mixed(if row == 1 then coat.Covert else coat.Wing)
					local bar = coat.Bar
					table.insert(skin, feather(bone, along + back * (over + 0.02 + row * 0.035) - V(0, -0.06, 0), way, back, (if row == 1 then 0.5 else 0.3) * (1 - i * 0.03) * size, 0.24, 0.04, 0.25, ROUND, function(t, across)
						if rarity == 5 then
							-- Small dark flecks near the body, fewer further out.
							return if across == 2 and t > 0.55 and t < 0.75 and (i + k + row) % 2 == 0 then to:Lerp(coat.Fleck, 0.85 - i * 0.05) else from:Lerp(to, t)
						end
						return if not grand and t > 0.6 and t < 0.8 then to:Lerp(bar, 0.7) else from:Lerp(to, t)
					end))
				end
			end
			table.insert(skin, feather(bone, at - back * 0.085 + V(0, 0.03, 0), way, -back, 0.48 * (1 - i * 0.03), 0.3, 0.03, 0.1, ROUND, function()
				return coat.Light
			end))
		end
	end

	-- The tail: a fan, and on the highest long plumes.
	for i = 1, 5 do
		local a = math.rad((i - 3) * WING.TailFan)
		table.insert(skin, feather(`T{i}`, J[`T{i}`] + back * (0.03 - math.abs(i - 3) * 0.014), V(math.sin(a), -math.cos(a), 0), back, 0.62 * size, 0.24, 0.03, 0.05, ROUND, flight(not grand)))
	end
	if grand then
		-- Made of overlapping pieces, one on each bone.
		local last = if rarity == 5 then 5 else 3
		for n = 1, 3 do
			local a = math.rad((n - 2) * 13)
			-- One long ribbon over all its bones, narrow at the root, widest near the end, pointed.
			local long = 0.42 * last + 0.3
			local rings = 5 + last * 3
			local shape = {}
			for r = 1, rings do
				local t = (r - 1) / (rings - 1)
				shape[r] = math.max((0.55 + 0.45 * math.sin(t * math.pi * 0.62)) * (1 - soft(0.72, 1, t)), 0.03)
			end
			local plume = feather(nil, J[`Q{n}1`] - back * 0.02, V(math.sin(a), -math.cos(a), 0), back, long, 0.27, 0.035, 0, shape, function(t)
				return coat.Plume:Lerp(coat.PlumeTip, soft(0.15, 0.95, t))
			end)
			local pull = {}
			for r = 1, rings do
				local at = (r - 1) / (rings - 1) * long / 0.42 + 0.5
				local k = math.clamp(math.floor(at), 1, last)
				local w = if k >= last then 0 else math.clamp(at - k, 0, 1)
				if at < 1 then
					w = 0
				end
				for _ = 1, 4 do
					table.insert(pull, if w > 0 then { [`Q{n}{k}`] = 1 - w, [`Q{n}{k + 1}`] = w } else { [`Q{n}{k}`] = 1 })
				end
			end
			plume.Pull = pull
			table.insert(skin, plume)
			if rarity == 5 then
				for up = -1, 1, 2 do
					local line = feather(nil, J[`Q{n}1`] - back * (0.02 - up * 0.019), V(math.sin(a), -math.cos(a), 0), back, long * 0.96, 0.04, 0.016, 0, shape, function()
						return coat.Shaft
					end)
					line.Pull = pull
					table.insert(glow, line)
				end
			end
		end
	end

	-- The down on its body: rows of small feathers, each over the next one below.
	local function hug(hit: Baker.Dot, long: number, wide: number, from: Color3, to: Color3, bar: Color3?)
		local n = hit.Normal
		local down = (V(0, -1, 0) - n * V(0, -1, 0):Dot(n)).Unit
		table.insert(skin, feather(nil, hit.At + n * 0.004, (down + n * 0.1 + n:Cross(down) * random:NextNumber(-0.16, 0.16)), n, long * random:NextNumber(0.9, 1.15), wide, 0.03, 0.2, { 0.6, 1, 0.85, 0.12 }, function(t, across)
			return if bar and rarity < 5 and across == 2 and t > 0.3 and t < 0.9 then bar else from:Lerp(to, t)
		end, n))
		if bar and rarity == 5 then
			-- A fine dark dash across its end instead of a whole dark feather.
			local over = n:Cross(down).Unit
			local wide2 = wide * random:NextNumber(0.42, 0.7)
			local dash = feather(nil, hit.At + down * long * 0.72 + n * 0.034 - over * wide2 / 2, over + down * random:NextNumber(-0.25, 0.25), n, wide2, 0.036, 0.02, 0.25, { 0.25, 1, 0.3 }, function()
				return bar
			end, n)
			dash.Root = hit.At
			table.insert(skin, dash)
		end
	end
	for row = 0, 8 do
		local y = 0.62 + row * 0.13
		for k = 0, 17 do
			local a = (k + (row % 2) * 0.5) / 18 * math.pi * 2
			local way = V(math.sin(a), 0, -math.cos(a))
			local hit = Baker.Hit(form, V(0, y, 0.02) + way * 1, -way)
			if hit and math.abs(hit.At.X) < 0.5 and hit.At.Y > 0.5 then
				local front = math.cos(a) > 0.15
				local bar = if row < 8 and (rarity <= 3 or (rarity == 4 and row % 2 == 0)) and front then coat.Fleck else nil
				if rarity == 5 and row < 8 and random:NextNumber() < (if front then 0.5 else 0.7) then
					bar = coat.Fleck
				end
				if rarity == 1 and random:NextNumber() < 0.45 then
					bar = nil
				end
				hug(hit, 0.26, 0.19, mixed(if front then coat.Light else coat.Back), mixed(if front then coat.Light else coat.Coat), bar)
			end
		end
	end
	-- The back of its head and its crown.
	for row = 0, 3 do
		for k = 0, 10 do
			local a = math.rad(-125 + (k + (row % 2) * 0.5) * 23)
			local e = math.rad(-8 + row * 24)
			local way = V(math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e))
			local hit = Baker.Hit(form, V(0, 1.93, 0) + way * 1, -way)
			if hit then
				hug(hit, 0.2, 0.18, mixed(coat.Coat), mixed(coat.Back), if (rarity == 2 and row < 3) or (rarity == 5 and row > 0 and random:NextNumber() < 0.65) then coat.Fleck else nil)
			end
		end
	end
	-- Brows, and on the higher ones ear tufts: an owl's look.
	for side = -1, 1, 2 do
		for k = 0, 2 do
			local root = V(side * (0.06 + k * 0.1), 2.06 + k * 0.045, -0.4 + k * 0.035)
			table.insert(skin, feather("Head", root, V(side, 0.42 + k * 0.12, 0.25), V(0, 0.55, -1), 0.24, 0.09, 0.05, -0.15, SHARP, function()
				return coat.Brow
			end))
		end
		if rarity >= 3 then
			local tall = ({ 0, 0, 0.36, 0.46, 0.3 })[rarity]
			for k = 0, 3 do
				table.insert(skin, feather("Head", V(side * (0.24 + k * 0.04), 2.16 - k * 0.02, -0.14 + k * 0.06), V(side * (0.45 + k * 0.2), 1, 0.15 + k * 0.2), V(side * 0.3, 0.2, -1), tall * (1 - k * 0.14), 0.18, 0.06, -0.2, SHARP, function(t)
					return coat.Coat:Lerp(coat.TuftTip, t)
				end))
			end
		end
	end
	table.insert(skin, claw("Head", V(0, 1.93, -0.36), V(0, -0.25, -1), V(0, -1, 0.25), 0.21, 0.068, 2.6, coat.Beak, coat.Beak, 1.1))
	for side = -1, 1, 2 do
		local bone = `Leg{if side < 0 then "L" else "R"}2`
		local foot = J[bone]
		for _, turn in { -32, 0, 32, 180 } do
			local a = math.rad(turn)
			table.insert(skin, claw(bone, V(foot.X, 0.085, foot.Z), V(math.sin(a), 0.12, -math.cos(a)), V(0, -1, 0), if turn == 180 then 0.2 else 0.29, 0.052, 0.75, coat.Toe, coat.Claw, 0.7))
		end
	end

	local function paintAt(p: Vector3, n: Vector3, shares: { [string]: number }): Color3
		local sum, r, g, b = 0, 0, 0, 0
		for paint, w in shares do
			local c = if paint == "Leg" then coat.Light else coat[paint] or coat.Coat
			if paint == "Coat" then
				c = coat.Back:Lerp(coat.Light, soft(-0.15, 0.35, -n.Z))
			elseif paint == "Head" then
				c = coat.Coat
				-- The two round discs round its eyes.
				local d = math.min((V(p.X, p.Y, 0) - V(0.185, 1.94, 0)).Magnitude, (V(p.X, p.Y, 0) - V(-0.185, 1.94, 0)).Magnitude)
				if p.Z < -0.12 then
					c = c:Lerp(coat.Rim, soft(0.31, 0.27, d)):Lerp(coat.Face, soft(0.26, 0.21, d)):Lerp(coat.Rim, soft(0.16, 0.12, d) * 0.6)
				end
			end
			sum += w
			r += c.R * w
			g += c.G * w
			b += c.B * w
		end
		return Color3.new(r / sum, g / sum, b / sum)
	end
	local mesh = Baker.Mesh(form, true, skin, paintAt, coat)
	return mesh, if #glow > 0 then Baker.Mesh(form, false, glow, paintAt, coat) else nil
end

return Owl
