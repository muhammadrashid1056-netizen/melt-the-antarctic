--!strict
-- Studio tool, not part of the game: the bodies that PetSkinBaker sculpts, on the joints of each model, and their patterns.
local Baker = require(script.Parent.PetSkinBaker)

local Forms = {}

type Limb = { number } -- radius at its start, at its end
type Body = {
	Blend: number,
	Cell: number,
	Middle: number, -- x of the animal's middle in the model
	Balls: { { any } }, -- bone, paint, centre (y, z), half size
	Neck: { Vector3 | number }, -- from, to, radii
	Skull: { Vector3 | number }, -- a stub that hides in the head
	Front: { Limb }, -- shoulder, forearm, wrist
	Hind: { Limb },
	HipOut: { number }, -- how far out the front and the hind legs start, and how high
	Tail: { number },
	Step: number,
}

local V = Vector3.new

Forms.Bodies = {
	BabySabertooth = {
		Blend = 0.05, Cell = 0.06, Middle = 0,
		Balls = { { "Chest", "Coat", 1.46, -0.5, V(0.35, 0.5, 0.5) }, { "Body", "Waist", 1.45, 0.1, V(0.35, 0.42, 0.62) }, { "Rear", "Rear", 1.5, 0.66, V(0.34, 0.4, 0.5) } },
		Neck = { V(0, 1.6, -0.7), V(0, 1.86, -1.36), 0.39, 0.3 }, Skull = { V(0, 1.88, -1.42), V(0, 1.92, -1.62), 0.27, 0.22 },
		Front = { { 0.27, 0.175 }, { 0.17, 0.135 }, { 0.135, 0.14 } }, Hind = { { 0.29, 0.18 }, { 0.175, 0.115 }, { 0.115, 0.125 } },
		HipOut = { 0.2, 0.05, 0.19, 0 },
		Tail = { 0.15, 0.17, 0.18, 0.19, 0.2, 0.205, 0.21, 0.21, 0.205, 0.195, 0.17, 0.12 }, Step = 0.2,
	},
	DireWolfPup = {
		Blend = 0.075, Cell = 0.082, Middle = -0.02,
		Balls = { { "Chest", "Coat", 1.9, -0.52, V(0.55, 0.7, 0.66) }, { "Chest", "Light", 1.88, -0.98, V(0.4, 0.52, 0.36) }, { "Body", "Coat", 1.92, 0.12, V(0.49, 0.53, 0.72) }, { "Rear", "Coat", 1.95, 0.68, V(0.49, 0.53, 0.58) } },
		Neck = { V(-0.02, 2.2, -0.88), V(-0.02, 2.62, -1.34), 0.56, 0.43 }, Skull = { V(-0.02, 2.66, -1.42), V(-0.02, 2.68, -1.62), 0.38, 0.3 },
		Front = { { 0.35, 0.225 }, { 0.215, 0.17 }, { 0.17, 0.17 } }, Hind = { { 0.38, 0.26 }, { 0.25, 0.165 }, { 0.16, 0.165 } },
		HipOut = { 0.38, 0, 0.4, 0 },
		Tail = { 0.2, 0.25, 0.3, 0.34, 0.37, 0.37, 0.33, 0.26, 0.15 }, Step = 0.3,
	},
	ArcticFox = {
		Blend = 0.055, Cell = 0.065, Middle = -0.02,
		Balls = { { "Chest", "Coat", 1.42, -0.38, V(0.4, 0.48, 0.48) }, { "Chest", "Light", 1.38, -0.7, V(0.27, 0.36, 0.28) }, { "Body", "Coat", 1.43, 0.1, V(0.375, 0.41, 0.58) }, { "Rear", "Coat", 1.45, 0.58, V(0.385, 0.42, 0.47) } },
		Neck = { V(-0.02, 1.62, -0.68), V(-0.02, 1.96, -1.06), 0.36, 0.28 }, Skull = { V(-0.02, 1.98, -1.1), V(-0.02, 1.97, -1.3), 0.26, 0.21 },
		Front = { { 0.22, 0.135 }, { 0.13, 0.095 }, { 0.095, 0.1 } }, Hind = { { 0.29, 0.175 }, { 0.16, 0.095 }, { 0.09, 0.1 } },
		HipOut = { 0.23, 0, 0.26, 0 },
		Tail = { 0.13, 0.18, 0.25, 0.32, 0.37, 0.39, 0.38, 0.33, 0.24, 0.12 }, Step = 0.3,
	},
} :: { [string]: Body }

function Forms.Sculpt(species: string, source: Model, tail: boolean): Baker.Form
	local body = Forms.Bodies[species]
	local function joint(name: string): Vector3
		return source:GetAttribute(`Pivot_{name}`) :: any
	end
	local joints: { [string]: Vector3 } = { Body = joint("Chest") }
	for _, name in { "Chest", "Rear", "Neck", "Head" } do
		joints[name] = joint(name)
	end
	local shapes: { Baker.Shape } = {}
	for _, ball in body.Balls do
		table.insert(shapes, { Bone = ball[1], Paint = ball[2], C = V(body.Middle, ball[3], ball[4]), H = ball[5] })
	end
	local neckPaint = if species == "BabySabertooth" then "Head" else "Coat"
	local neck, skull = body.Neck :: any, body.Skull :: any
	table.insert(shapes, { Bone = "Neck", Paint = neckPaint, A = neck[1], B = neck[2], R1 = neck[3], R2 = neck[4] })
	table.insert(shapes, { Bone = "Head", Paint = neckPaint, A = skull[1], B = skull[2], R1 = skull[3], R2 = skull[4] })
	for _, id in { "FL", "FR", "BL", "BR" } do
		local front = id:sub(1, 1) == "F"
		local side = if id:sub(2, 2) == "L" then -1 else 1
		local limbs = if front then body.Front else body.Hind
		local ends = { joint(`{id}1`), joint(`{id}2`), joint(`{id}3`), joint(`{id}4`) + V(0, 0.02, if front then -0.03 else -0.02) }
		local start = V(body.Middle + side * body.HipOut[if front then 1 else 3], ends[1].Y + body.HipOut[if front then 2 else 4], ends[1].Z)
		local paints = if front or species ~= "BabySabertooth" then { "Coat", "Leg", "Leg" } else { "Rear", "Leg", "Leg" }
		for i = 1, 3 do
			joints[`{id}{i}`] = ends[i]
			table.insert(shapes, { Bone = `{id}{i}`, Paint = paints[i], A = if i == 1 then start else ends[i], B = ends[i + 1], R1 = limbs[i][1], R2 = limbs[i][2] })
		end
	end
	if tail then
		local at = joint("Tail1")
		for i, r in body.Tail do
			local from = at + V(0, 0, (i - 1) * body.Step)
			joints[`P{i}`] = from
			local last = i == #body.Tail
			table.insert(shapes, { Bone = `P{i}`, Paint = "Tail", A = from, B = from + V(0, 0, body.Step * (if last then 0.7 else 1)), R1 = r, R2 = if last then r * 0.4 else body.Tail[i + 1] })
		end
	end
	return Baker.Form(shapes, joints, body.Blend, body.Cell)
end

local function soft(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- The colour of a spot on the skin: its parts' paints melted together, darker on the back, light below, the tail from root to tip.
function Forms.Paint(species: string, source: Model, coat: { [string]: Color3 }, tail: { Color3 }?): (Vector3, Vector3, { [string]: number }) -> Color3
	local body = Forms.Bodies[species]
	local root = source:GetAttribute("Pivot_Tail1") :: any
	local long = body.Step * #body.Tail
	local cat = species == "BabySabertooth"
	local colors = tail or { coat.Tail, coat.Coat, coat.Tip }
	return function(p, n, shares)
		local sum, r, g, b = 0, 0, 0, 0
		local ofTail = 0
		for paint, w in shares do
			local c = coat[paint]
			if paint == "Tail" then
				ofTail = w
				local t = math.clamp((p.Z - root.Z) / long, 0, 1)
				c = if t < 0.5 then colors[1]:Lerp(colors[2], t * 2) else colors[2]:Lerp(colors[3], t * 2 - 1)
				if cat then
					local ring = math.abs(((p.Z - root.Z) / 0.38 + 0.1 * n.Y) % 1 - 0.5)
					c = c:Lerp(coat.Band, if t > 0.2 then (1 - soft(0.1, 0.19, ring)) * soft(0.2, 0.3, t) else 0)
					c = c:Lerp(coat.Tip, soft(0.8, 0.86, t))
				else
					-- The tip begins in uneven tufts.
					local tuft = math.sin(math.atan2(n.X, n.Y) * 5) * 0.045
					c = colors[1]:Lerp(colors[2], soft(0.1, 0.5, t)):Lerp(colors[3], soft(0.66, 0.74, t + tuft))
				end
			end
			sum += w
			r += c.R * w
			g += c.G * w
			b += c.B * w
		end
		local color = Color3.new(r / sum, g / sum, b / sum)
		local legs = (shares.Leg or 0) / sum
		local on = (1 - ofTail / sum) * (1 - legs)
		-- Only along the spine, not on top of the shoulders and thighs.
		local spine = 1 - soft(0.4, 0.75, math.abs(p.X - body.Middle) / (body.Balls[1][5] :: any).X)
		local wavy = math.sin(p.Z * 9) * 0.05 + math.sin(p.Z * 21 + 1) * 0.03
		color = color:Lerp(coat.Back, soft(0.42, 0.72, n.Y + wavy) * on * spine * (if cat then 0.75 else 1))
		return color:Lerp(coat.Light, soft(0.45, 0.8, -n.Y + wavy) * on * 0.9)
	end
end

-- The snow leopard's pattern: patches in the paint Spot (painted) and Mark (they may glow).
local function leopard(form: Baker.Form, rarity: number): { Baker.Patch }
	local random = Random.new(17)
	local list: { Baker.Patch } = {}
	local lift = 0.008
	local function dot(hit: Baker.Dot, wide: number, long: number, paint: string)
		table.insert(list, Baker.Spot(form, hit, wide / 2, long / 2, random:NextNumber(-0.5, 0.5), paint, lift))
	end
	local function circle(hit: Baker.Dot, r: number, wide: number, paint: string, open: number)
		local path = {}
		local start = random:NextNumber(0, 6)
		local n = 12
		for i = 0, n - 1 do
			local a = start + (math.pi * 2 - open) * i / (if open > 0 then n - 1 else n)
			local q = r * (1 + 0.08 * math.sin(a * 3 + start))
			table.insert(path, { math.cos(a) * q * 0.9, math.sin(a) * q * 1.1 })
		end
		table.insert(list, Baker.Line(form, hit, path, wide, paint, lift, open == 0))
	end
	local function spiral(hit: Baker.Dot, r: number, wide: number)
		local path = {}
		for i = 0, 26 do
			local a, q = i / 26 * math.pi * 4.6, r * (0.1 + 0.9 * i / 26)
			table.insert(path, { math.cos(a) * q, math.sin(a) * q })
		end
		table.insert(list, Baker.Line(form, hit, path, wide, "Mark", lift))
	end
	local function round(side: number, y: number, z: number, angle: number): Baker.Dot?
		local a = math.rad(angle)
		local way = V(math.sin(a) * side, math.cos(a), 0)
		return Baker.Hit(form, V(0, y, z) + way * 1.4, -way)
	end
	local function beside(side: number, x: number, y: number, z: number, angle: number): Baker.Dot?
		local a = math.rad(angle)
		local way = V(side * math.cos(a), 0, math.sin(a))
		return Baker.Hit(form, V(side * x, y, z) + way * 0.8, -way)
	end
	for side = -1, 1, 2 do
		local row = 0
		for z = -1.12, 1, if rarity == 5 then 0.19 else 0.225 do
			row += 1
			local neck = z < -0.75
			for k = 0, 4 do
				local hit = round(side, if neck then 1.6 - (z + 0.75) * 0.35 else 1.45, z + random:NextNumber(-0.03, 0.03), 13 + k * 25 + (row % 2) * 13 + random:NextNumber(-4, 4))
				if not hit then
					continue
				end
				if rarity == 1 then
					if (row + k) % 2 == 0 then
						dot(hit, 0.07, 0.09, "Spot")
					end
				elseif rarity <= 3 then
					if neck or k == 0 or k == 4 then
						dot(hit, 0.08, 0.11, "Spot")
					else
						circle(hit, random:NextNumber(0.056, 0.07), 0.032, "Spot", random:NextNumber(0.4, 1))
						if k == 2 then
							dot(hit, 0.04, 0.045, "Spot")
						end
					end
				elseif rarity == 4 then
					if k == 0 or (neck and k % 2 == 0) then
						dot(hit, 0.055, 0.07, "Mark")
					end
				elseif k == 0 or (k + row) % 3 == 0 then
					dot(hit, 0.105, 0.135, "Mark")
				else
					dot(hit, 0.075, 0.1, "Spot")
				end
			end
		end
		if rarity == 4 then
			for _, g in { { -0.3, 52, 0.12 }, { 0.02, 72, 0.13 }, { 0.12, 38, 0.08 }, { 0.36, 60, 0.12 }, { 0.6, 36, 0.09 }, { -0.42, 88, 0.07 }, { 0.3, 96, 0.07 } } do
				local hit = round(side, 1.45, g[1], g[2])
				if hit then
					circle(hit, g[3], 0.034, "Mark", 0)
					dot(hit, g[3] * 0.75, g[3] * 0.75, "Mark")
				end
			end
		end
		for _, leg in { { 0.2, -0.67, 1.42, 0.2 }, { 0.19, 0.88, 1.42, 0.19 } } do
			if rarity == 4 then
				local hit = beside(side, leg[1], leg[3] - 0.12, leg[2], 0)
				if hit then
					spiral(hit, leg[4], 0.04)
				end
			end
			for i = 0, if rarity == 4 then 8 else 7 do
				for k = -1, 1 do
					local y = leg[3] - 0.03 - i * 0.135
					local hit = beside(side, leg[1], y, leg[2] + (if leg[2] > 0 and y < 0.85 then 0.12 else 0), k * 46 + (i % 2) * 22)
					if not hit or y < 0.42 then
						continue
					end
					local small = if y < 0.9 then 0.7 else 1
					if rarity == 1 then
						if i < 3 and k == 0 then
							dot(hit, 0.06, 0.08, "Spot")
						end
					elseif rarity <= 3 then
						if y > 0.95 and k == 0 then
							circle(hit, 0.055, 0.032, "Spot", 0.7)
						else
							dot(hit, 0.07 * small, 0.1 * small, "Spot")
						end
					elseif rarity == 4 then
						if y < 0.98 and (i + k) % 2 == 0 then
							dot(hit, 0.045, 0.06, "Mark")
						end
					else
						dot(hit, 0.085 * small, 0.11 * small, if (i + k) % 2 == 0 then "Mark" else "Spot")
					end
				end
			end
		end
	end
	if rarity >= 4 then
		-- Lights along the top of the tail.
		for i = 0, 8 do
			local hit = Baker.Hit(form, V(0, 2.6, 1.25 + i * 0.19), -Vector3.yAxis)
			if hit then
				dot(hit, 0.1 - i * 0.004, 0.11, "Mark")
			end
		end
	end
	return list
end

-- The high foxes' red marks: three flames on each shoulder and hip, one round each leg.
local function fox(form: Baker.Form): { Baker.Patch }
	local list: { Baker.Patch } = {}
	for side = -1, 1, 2 do
		for _, at in { { -0.42, 1 }, { 0.6, 1.1 } } do
			for k = -1, 1 do
				local hit = Baker.Hit(form, V(-0.02 + side * 1.4, 1.42 + k * 0.13, at[1] + k * 0.03), V(-side, 0, 0))
				if hit then
					local path = {}
					for i = 0, 12 do
						local t = i / 12
						-- u runs along the body's height here, v along its length; both depend on the side.
						table.insert(path, { (math.sin(t * 2.6) * 0.09 - 0.05) * side, (t - 0.35) * 0.4 * at[2] })
					end
					table.insert(list, Baker.Line(form, hit, path, 0.062 - math.abs(k) * 0.012, "Mark", 0.008))
				end
			end
		end
	end
	return list
end

-- The golden wolf's marks of light: a sun on each shoulder, flames on the hips, a ring round each leg, a line of diamonds down its back.
local function sun(form: Baker.Form): { Baker.Patch }
	local list: { Baker.Patch } = {}
	local lift = 0.014
	local function line(hit: Baker.Dot?, path: { { number } }, wide: number, closed: boolean?)
		if hit then
			table.insert(list, Baker.Line(form, hit, path, wide, "Mark", lift, closed))
		end
	end
	for side = -1, 1, 2 do
		local shoulder = Baker.Hit(form, V(side * 1.8, 1.98, -0.5), V(-side, 0, 0))
		local ring = {}
		for i = 0, 15 do
			local a = i / 16 * math.pi * 2
			table.insert(ring, { math.cos(a) * 0.13, math.sin(a) * 0.13 })
		end
		line(shoulder, ring, 0.045, true)
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			local path = {}
			for k = 0, 6 do
				local r = 0.19 + k / 6 * (if i % 2 == 0 then 0.17 else 0.1)
				local bend = a + k / 6 * 0.28
				table.insert(path, { math.cos(bend) * r, math.sin(bend) * r })
			end
			line(shoulder, path, 0.042)
		end
		for k = -1, 1 do
			local path = {}
			for i = 0, 12 do
				local t = i / 12
				table.insert(path, { (math.sin(t * 2.7) * 0.13 - 0.07) * side, (t - 0.4) * 0.56 })
			end
			line(Baker.Hit(form, V(side * 1.8, 2 + k * 0.17, 0.72 + k * 0.05), V(-side, 0, 0)), path, 0.07 - math.abs(k) * 0.014)
		end
	end
	for i = 0, 8 do
		local hit = Baker.Hit(form, V(-0.02, 4, -0.62 + i * 0.19), -Vector3.yAxis)
		if hit then
			local size = 0.075 + 0.045 * math.sin((i + 0.5) / 9 * math.pi)
			table.insert(list, Baker.Spot(form, hit, size * 0.62, size, 0, "Mark", lift))
		end
	end
	for _, leg in { "FL", "FR", "BL", "BR" } do
		local at = form.Joints[`{leg}3`]
		for k = 0, 1 do
			-- Short strokes that touch, so that they make one ring: a broad one and a fine one below it.
			for i = 0, 13 do
				local a = i / 14 * math.pi * 2
				local way = V(math.cos(a), 0, math.sin(a))
				local hit = Baker.Hit(form, V(at.X, at.Y + 0.1 + k * 0.1, at.Z) + way * 0.36, -way)
				if hit then
					-- Spot measures across the leg only where it faces forwards or back.
					local level = math.abs(hit.Normal.Z) > 0.9
					local long, high = 0.06, if k == 1 then 0.024 else 0.012
					table.insert(list, Baker.Spot(form, hit, if level then long else high, if level then high else long, 0, "Mark", lift))
				end
			end
		end
	end
	return list
end

function Forms.Pattern(species: string, form: Baker.Form, rarity: number, golden: boolean?): { Baker.Patch }
	if species == "DireWolfPup" and golden then
		return sun(form)
	elseif species == "BabySabertooth" then
		return leopard(form, rarity)
	elseif species == "ArcticFox" and rarity >= 4 then
		return fox(form)
	end
	return {}
end

return Forms
