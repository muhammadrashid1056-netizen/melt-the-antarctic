--!strict
-- Studio tool, not part of the game: the gecko, sculpted whole (its eyes are separate parts) with PetSkinBaker. Its id is SealPup, for saves.
-- Bake(model, looks, list, store) makes the skins in the list { { rarity, golden } }; store = true keeps them in the owner's account.
local AssetService = game:GetService("AssetService")
local Baker = require(script.Parent.PetSkinBaker)

local Gecko = {}
local V = Vector3.new

type Coat = { [string]: Color3 }
type Pull = { [string]: number }

-- The joints, facing -Z, standing on y = 0.
local J: { [string]: Vector3 } = {
	Body = V(0, 0.62, 0.1), Chest = V(0, 0.64, -0.3), Rear = V(0, 0.62, 0.5), Neck = V(0, 0.7, -0.72), Head = V(0, 0.82, -0.98), Jaw = V(0, 0.79, -1.02),
	Tongue1 = V(0, 0.8, -1.3), Tongue2 = V(0, 0.8, -1.5), FrillL = V(-0.3, 0.84, -0.98), FrillR = V(0.3, 0.84, -0.98),
}
local TAIL = { V(0, 0.6, 0.95), V(0, 0.53, 1.27), V(0, 0.45, 1.59), V(0, 0.37, 1.91), V(0, 0.31, 2.23), V(0, 0.27, 2.53), V(0, 0.26, 2.81), V(0, 0.28, 3.06) }
for i = 1, 7 do
	J[`Tail{i}`] = TAIL[i]
end
for side = -1, 1, 2 do
	local s = if side < 0 then "L" else "R"
	J[`F{s}1`], J[`F{s}2`], J[`F{s}3`] = V(side * 0.3, 0.6, -0.48), V(side * 0.68, 0.67, -0.4), V(side * 0.84, 0.13, -0.62)
	J[`B{s}1`], J[`B{s}2`], J[`B{s}3`] = V(side * 0.27, 0.58, 0.62), V(side * 0.68, 0.69, 0.48), V(side * 0.84, 0.13, 0.76)
end
Gecko.Joints = J

-- How thick its tail is at each joint, by rarity: plain, fat (a leopard gecko's), slim.
local TAILS = {
	{ 0.24, 0.22, 0.2, 0.17, 0.13, 0.09, 0.06, 0.035 },
	{ 0.21, 0.25, 0.29, 0.28, 0.23, 0.16, 0.09, 0.035 },
	{ 0.24, 0.2, 0.17, 0.14, 0.11, 0.08, 0.055, 0.03 },
	{ 0.24, 0.21, 0.18, 0.15, 0.12, 0.09, 0.06, 0.03 },
	{ 0.24, 0.2, 0.17, 0.14, 0.11, 0.08, 0.055, 0.03 },
}

local function soft(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

function Gecko.Sculpt(rarity: number): Baker.Form
	local shapes: { Baker.Shape } = {}
	local function ball(bone: string, paint: string, c: Vector3, h: Vector3, pitch: number?)
		table.insert(shapes, { Bone = bone, Paint = paint, C = c, H = h, Pitch = pitch })
	end
	local function limb(bone: string, paint: string, a: Vector3, b: Vector3, r1: number, r2: number)
		table.insert(shapes, { Bone = bone, Paint = paint, A = a, B = b, R1 = r1, R2 = r2 })
	end
	ball("Chest", "Coat", V(0, 0.63, -0.42), V(0.36, 0.3, 0.42))
	ball("Body", "Coat", V(0, 0.6, 0.08), V(0.39, 0.3, 0.52))
	ball("Rear", "Coat", V(0, 0.6, 0.56), V(0.32, 0.27, 0.42))
	limb("Neck", "Coat", J.Neck, J.Head, 0.25, 0.25)
	-- The head: a broad wedge with a blunt nose and high eyes.
	ball("Head", "Head", V(0, 0.92, -1.16), V(0.39, 0.25, 0.36))
	ball("Head", "Head", V(0, 0.9, -1.5), V(0.27, 0.165, 0.32), -6)
	ball("Jaw", "Head", V(0, 0.79, -1.36), V(0.3, 0.12, 0.4), -4)
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		ball("Head", "Head", V(side * 0.27, 1.03, -1.24), V(0.15, 0.16, 0.18))
		ball("Head", "Head", V(side * 0.27, 0.84, -1.06), V(0.13, 0.13, 0.16))
		for _, f in { "F", "B" } do
			local a, b, c = J[`{f}{s}1`], J[`{f}{s}2`], J[`{f}{s}3`]
			local r = if f == "F" then { 0.17, 0.115, 0.08 } else { 0.21, 0.135, 0.085 }
			limb(`{f}{s}1`, "Leg", a - V(side * 0.08, 0, 0), b, r[1], r[2])
			limb(`{f}{s}2`, "Leg", b, c, r[2], r[3])
			ball(`{f}{s}3`, "Leg", c + V(side * 0.02, -0.04, if f == "F" then -0.03 else 0), V(0.12, 0.07, 0.12))
		end
	end
	local radii = TAILS[rarity]
	for i = 1, 7 do
		limb(`Tail{i}`, "Tail", TAIL[i], TAIL[i + 1], radii[i], radii[i + 1])
	end
	return Baker.Form(shapes, J, 0.04, 0.056)
end

-- Which bones hold a spot on its middle line, by how far back it is.
local CHAIN = { { "Head", -1.02 }, { "Neck", -0.78 }, { "Chest", -0.34 }, { "Body", 0.12 }, { "Rear", 0.6 }, { "Tail1", 1.11 }, { "Tail2", 1.43 }, { "Tail3", 1.75 }, { "Tail4", 2.07 }, { "Tail5", 2.38 }, { "Tail6", 2.67 }, { "Tail7", 2.93 } }
local function chain(z: number): Pull
	for i = 1, #CHAIN - 1 do
		local a, b = CHAIN[i], CHAIN[i + 1]
		if z <= b[2] :: any then
			local t = soft(a[2] :: any, b[2] :: any, z)
			return if t <= 0 then { [a[1] :: any] = 1 } elseif t >= 1 then { [b[1] :: any] = 1 } else { [a[1] :: any] = 1 - t, [b[1] :: any] = t }
		end
	end
	return { Tail7 = 1 }
end

-- A round, bent tube through these spots: wide and high at each, up says what is high.
local function tube(path: { Vector3 }, wide: { number }, high: { number }, up: Vector3, sides: number, color: (number) -> Color3, bone: string?, pull: { Pull }?): Baker.Patch
	local points, normals, faces, colors, pulls = {}, {}, {}, {}, {}
	for i, p in path do
		local way = (path[math.min(i + 1, #path)] - path[math.max(i - 1, 1)]).Unit
		local side = way:Cross(up).Unit
		local top = side:Cross(way).Unit
		for k = 0, sides - 1 do
			local a = k / sides * math.pi * 2
			local x, y = math.cos(a), math.sin(a)
			table.insert(points, p + side * x * wide[i] + top * y * high[i])
			table.insert(normals, (side * x / wide[i] + top * y / high[i]).Unit)
			table.insert(colors, color((i - 1) / (#path - 1)))
			table.insert(pulls, if pull then pull[i] else {})
		end
	end
	for i = 0, #path - 2 do
		for k = 0, sides - 1 do
			local a, b, c, e = i * sides + k + 1, i * sides + (k + 1) % sides + 1, (i + 1) * sides + (k + 1) % sides + 1, (i + 1) * sides + k + 1
			table.insert(faces, { a, b, c })
			table.insert(faces, { a, c, e })
		end
	end
	return { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Bone = bone, Pull = if pull then pulls else nil }
end

type Ray = { Base: Vector3, Way: Vector3, Long: number, Pull: Pull }

-- A fin: thin skin between rays, its edge lower between them (dip: 1 is straight). Ribs of light go along the rays into glow.
local function fin(rays: { Ray }, dip: number, from: Color3, to: Color3, skin: { Baker.Patch }, glow: { Baker.Patch }?, rib: Color3?)
	local columns: { Ray } = {}
	for i, ray in rays do
		table.insert(columns, ray)
		local next = rays[i + 1]
		if next then
			table.insert(columns, { Base = (ray.Base + next.Base) / 2, Way = (ray.Way + next.Way).Unit, Long = (ray.Long + next.Long) / 2 * dip, Pull = next.Pull })
		end
	end
	for face = -1, 1, 2 do
		local points, normals, faces, colors, pulls = {}, {}, {}, {}, {}
		for i, column in columns do
			local across = columns[math.min(i + 1, #columns)].Base - columns[math.max(i - 1, 1)].Base
			local out = across:Cross(column.Way).Unit * face
			for row = 0, 3 do
				local t = row / 3
				table.insert(points, column.Base + column.Way * column.Long * t + out * 0.016 * (1 - t * 0.9))
				table.insert(normals, out)
				table.insert(colors, from:Lerp(to, t))
				table.insert(pulls, column.Pull)
			end
		end
		for i = 0, #columns - 2 do
			for row = 1, 3 do
				local a, b, c, e = i * 4 + row, i * 4 + row + 1, i * 4 + 5 + row, i * 4 + 4 + row
				table.insert(faces, { a, b, c })
				table.insert(faces, { a, c, e })
			end
		end
		table.insert(skin, { Points = points, Normals = normals, Faces = faces, Paint = "", Colors = colors, Pull = pulls })
	end
	for i, ray in rays do
		if ray.Long > 0.07 then
			local side = if math.abs(ray.Way.Z) > 0.8 then V(0, 1, 0) else V(0, 0, 1)
			local path = { ray.Base, ray.Base + ray.Way * ray.Long * 0.5, ray.Base + ray.Way * ray.Long * 1.03 }
			table.insert(glow or skin, tube(path, { 0.022, 0.019, 0.004 }, { 0.022, 0.019, 0.004 }, side, 4, function()
				return rib or from
			end, nil, { ray.Pull, ray.Pull, ray.Pull }))
		end
	end
end

function Gecko.Make(form: Baker.Form, rarity: number, coat: Coat): (EditableMesh, EditableMesh?)
	local random = Random.new(40 + rarity)
	local skin: { Baker.Patch }, glow: { Baker.Patch } = {}, {}
	local grand = rarity >= 4

	-- Where its skin is: round the body at z, a degrees from the top.
	local function onBody(z: number, a: number): Baker.Dot?
		local y = if z < 0.95 then 0.62 else 0.6 - (z - 0.95) * 0.17
		local way = V(math.sin(math.rad(a)), math.cos(math.rad(a)), 0)
		return Baker.Hit(form, V(0, y, z) + way * 1, -way)
	end
	local function onHead(a: number, up: number): Baker.Dot?
		local e = math.rad(up)
		local way = V(math.sin(math.rad(a)) * math.cos(e), math.sin(e), -math.cos(math.rad(a)) * math.cos(e))
		return Baker.Hit(form, V(0, 0.9, -1.24) + way * 1.2, -way)
	end
	local function spot(hit: Baker.Dot?, wide: number, long: number, paint: string, into: { Baker.Patch }?)
		if hit then
			table.insert(into or skin, Baker.Spot(form, hit, wide, long, random:NextNumber(-0.5, 0.5), paint, 0.007))
		end
	end

	-- Its smile, nostrils and ears.
	local lips: { Vector3 }, normals: { Vector3 }, faces: { { number } } = {}, {}, {}
	local steps = 34
	for i = 0, steps do
		local a = -128 + 256 * i / steps
		local way = V(math.sin(math.rad(a)), 0, -math.cos(math.rad(a)))
		local hit = Baker.Hit(form, V(0, 0.825 + 0.075 * (math.abs(a) / 128) ^ 3, -1.3) + way * 1.2, -way)
		if hit then
			local w = 0.014 * math.min(1, (steps / 2 - math.abs(i - steps / 2)) / 3 + 0.15)
			for k = -1, 1, 2 do
				table.insert(lips, hit.At + hit.Normal * 0.006 + V(0, k * w, 0))
				table.insert(normals, hit.Normal)
			end
		end
	end
	for i = 0, #lips // 2 - 2 do
		table.insert(faces, { i * 2 + 1, i * 2 + 2, i * 2 + 4 })
		table.insert(faces, { i * 2 + 1, i * 2 + 4, i * 2 + 3 })
	end
	table.insert(skin, { Points = lips, Normals = normals, Faces = faces, Paint = "Mouth" })
	for side = -1, 1, 2 do
		spot(Baker.Hit(form, V(side * 0.1, 0.95, -2.2), V(0, 0, 1)), 0.022, 0.016, "Mouth")
		if rarity < 5 then
			spot(Baker.Hit(form, V(side * 1.2, 0.86, -0.93), V(-side, 0, 0)), 0.026, 0.045, "Mouth")
		end
	end
	-- Its tongue waits inside the head.
	table.insert(skin, tube({ V(0, 0.8, -1.2), V(0, 0.8, -1.34), V(0, 0.8, -1.46), V(0, 0.8, -1.58), V(0, 0.8, -1.64) }, { 0.05, 0.06, 0.065, 0.07, 0.02 }, { 0.022, 0.022, 0.022, 0.02, 0.008 }, V(0, 1, 0), 6, function()
		return coat.Tongue
	end, nil, { { Tongue1 = 1 }, { Tongue1 = 1 }, { Tongue1 = 0.5, Tongue2 = 0.5 }, { Tongue2 = 1 }, { Tongue2 = 1 } }))

	-- Five toes on each foot, with round pads.
	for side = -1, 1, 2 do
		local s = if side < 0 then "L" else "R"
		for _, f in { "F", "B" } do
			local bone = `{f}{s}3`
			local foot = J[bone] + V(side * 0.02, -0.075, if f == "F" then -0.03 else 0)
			for k = -2, 2 do
				local a = math.rad((if f == "F" then 22 else 58) + k * 36)
				local way = V(side * math.sin(a), 0, -math.cos(a))
				local long = 0.27 - math.abs(k) * 0.025
				local path = { foot + way * 0.05 + V(0, 0.025, 0), foot + way * long * 0.5 + V(0, 0.022, 0), foot + way * long * 0.78, foot + way * long, foot + way * (long + 0.035), foot + way * (long + 0.05) }
				table.insert(skin, tube(path, { 0.042, 0.03, 0.044, 0.06, 0.045, 0.012 }, { 0.04, 0.028, 0.024, 0.024, 0.018, 0.006 }, V(0, 1, 0), 8, function(t)
					return coat.Toe:Lerp(coat.Pad, soft(0.4, 0.8, t))
				end, bone))
			end
		end
	end

	-- Markings.
	if rarity == 1 then
		-- Pale freckles.
		for _ = 1, 46 do
			local r = random:NextNumber(0.018, 0.034)
			spot(onBody(random:NextNumber(-0.7, 1.9), random:NextNumber(-85, 85)), r, r * 1.2, "Spot")
		end
	elseif rarity == 2 then
		-- A leopard gecko: dark spots, close together, small ones on the head.
		for row = 0, 11 do
			for k = -3, 3 do
				if (row + k) % 2 == 0 then
					local r = random:NextNumber(0.036, 0.06)
					spot(onBody(-0.72 + row * 0.145 + random:NextNumber(-0.04, 0.04), k * 27 + random:NextNumber(-7, 7)), r, r * random:NextNumber(1, 1.4), "Spot")
				end
			end
		end
		for _ = 1, 26 do
			local r = random:NextNumber(0.018, 0.034)
			spot(onHead(random:NextNumber(-150, 150), random:NextNumber(28, 80)), r, r, "Spot")
		end
		for side = -1, 1, 2 do
			for _, f in { "F", "B" } do
				local a, b = J[`{f}{if side < 0 then "L" else "R"}1`], J[`{f}{if side < 0 then "L" else "R"}2`]
				for k = 1, 4 do
					local p = a:Lerp(b, 0.25 + k * 0.17) + V(0, 0, random:NextNumber(-0.05, 0.05))
					spot(Baker.Hit(form, p + V(0, 0.6, 0), V(0, -1, 0)), 0.028, 0.034, "Spot")
				end
			end
		end
	elseif rarity == 3 then
		-- A day gecko: three red marks on the head, red drops down its back.
		for _, at in { { 0, 62, 0.055, 0.09 }, { -38, 66, 0.03, 0.05 }, { 38, 66, 0.03, 0.05 }, { 0, 38, 0.03, 0.06 } } do
			spot(onHead(at[1], at[2]), at[3], at[4], "Spot")
		end
		for i = 0, 8 do
			local r = 0.062 - i * 0.003
			spot(onBody(-0.5 + i * 0.2, if i % 2 == 0 then 0 else 7), r * 0.8, r * 1.5, "Spot")
			for side = -1, 1, 2 do
				if i < 7 then
					spot(onBody(-0.42 + i * 0.2, side * 32), 0.026, 0.036, "Spot")
				end
			end
		end
	elseif rarity == 4 then
		-- Rows of light down its sides, between the dark stripes.
		for side = -1, 1, 2 do
			for i = 0, 15 do
				local r = 0.036 - math.abs(i - 5) * 0.0017
				spot(onBody(-0.72 + i * 0.17, side * 33), r * 0.8, r * 1.25, "Mark", glow)
			end
		end
	else
		-- Drops of light in a row down each side and round its brow.
		for side = -1, 1, 2 do
			for i = 0, 17 do
				local r = 0.04 - math.abs(i - 6) * 0.0018
				spot(onBody(-0.72 + i * 0.16, side * (50 + 5 * math.sin(i * 1.1))), r * 0.75, r * 1.3, "Mark", glow)
				if i % 2 == 0 and i < 14 then
					spot(onBody(-0.64 + i * 0.16, side * 78), 0.017, 0.02, "Mark", glow)
				end
			end
			for i = 0, 3 do
				spot(onHead(side * (18 + i * 5), 40 + i * 12), 0.02, 0.026, "Mark", glow)
			end
		end
	end

	-- A crest of soft spines, or a sail from its brow to the end of a tail like a leaf, and a frill.
	if grand then
		local rays: { Ray } = {}
		local count = if rarity == 4 then 30 else 25
		for i = 0, count - 1 do
			local t = i / (count - 1)
			local z = -1.12 + (if rarity == 4 then 3.2 else 4.1) * t
			local hit = Baker.Hit(form, V(0, 1.8, z), V(0, -1, 0))
			if hit then
				local long = if rarity == 4
					then 0.06 + 0.12 * math.sin(math.min(t * 1.5, 1) * math.pi) + 0.05 * (1 - t)
					else (0.1 + 0.33 * soft(0, 0.28, t)) * (1 - 0.62 * soft(0.36, 0.62, t)) + 0.1 * soft(0.62, 0.82, t) * (1 - soft(0.86, 1, t))
				table.insert(rays, { Base = hit.At - V(0, 0.03, 0), Way = V(0, 1, 0.45 + 0.3 * t).Unit, Long = long + 0.03, Pull = chain(z) })
			end
		end
		fin(rays, if rarity == 4 then 0.4 else 0.84, coat.Crest, coat.CrestTip, skin, if rarity == 5 then glow else nil, if rarity == 5 then coat.Mark else coat.CrestTip)
	end
	if rarity == 5 then
		for side = -1, 1, 2 do
			local leaf: { Ray } = {}
			for i = 0, 11 do
				local t = i / 11
				local z = 1.62 + 1.4 * t
				local k = math.clamp((z - TAIL[1].Z) / 0.302 + 1, 1, 7.99)
				local at = TAIL[math.floor(k)]:Lerp(TAIL[math.floor(k) + 1], k % 1)
				table.insert(leaf, { Base = at, Way = V(side, 0.12, 0.75 + t * 0.9).Unit, Long = 0.14 + 0.42 * math.sin(math.min(0.12 + t * 0.95, 1) * math.pi) ^ 0.8, Pull = chain(z) })
			end
			fin(leaf, 0.88, coat.Crest, coat.CrestTip, skin, glow, coat.Mark)
			-- The frill: a fan behind its cheek.
			local bone = if side < 0 then "FrillL" else "FrillR"
			local fan: { Ray } = {}
			for i = 0, 6 do
				local a = math.rad(72 - i * 21)
				table.insert(fan, {
					Base = J[bone] + V(side * -0.03, math.sin(a) * 0.12, math.cos(a) * 0.04),
					Way = V(side * 0.75, math.sin(a) * 0.95, 0.42 + math.cos(a) * 0.45).Unit,
					Long = 0.5 - math.abs(i - 2.5) * 0.05,
					Pull = { [bone] = 1 },
				})
			end
			fin(fan, 0.86, coat.Crest, coat.CrestTip, skin, glow, coat.Mark)
		end
	end

	-- Its colours: dark above, light below, and what each kind has.
	local function paintAt(p: Vector3, n: Vector3, shares: { [string]: number }): Color3
		local above, below = soft(0.25, 0.85, n.Y), soft(0.05, -0.55, n.Y)
		local sum, r, g, b = 0, 0, 0, 0
		for paint, w in shares do
			local c = coat.Coat:Lerp(coat.Back, above)
			if paint == "Head" then
				c = coat.Head:Lerp(coat.Back, above * 0.6)
			elseif paint == "Leg" then
				c = coat.Leg:Lerp(coat.Toe, soft(0.55, 0.12, p.Y))
			elseif paint == "Tail" then
				c = coat.Coat:Lerp(coat.Back, above):Lerp(coat.Tail, soft(1, 2.6, p.Z))
			end
			if paint ~= "Leg" then
				if rarity == 1 then
					-- Soft bands.
					local band = soft(0.35, 0.85, math.sin((p.Z + 0.75) * 7.2 + math.abs(p.X) * 2.5))
					c = c:Lerp(coat.Band, band * (1 - below) * (if p.Z < -0.85 then 0 else 0.75))
				elseif rarity == 2 then
					-- A ringed tail, two pale bands on the body.
					if p.Z > 0.95 then
						c = c:Lerp(coat.Band, soft(-0.15, 0.25, math.sin((p.Z - 0.95) * 11)))
					end
				elseif rarity == 3 then
					-- A dark line through the eye, blue at the end of the tail (coat.Tail).
					c = c:Lerp(coat.Band, soft(0.06, 0.02, math.abs(p.Y - 0.98)) * soft(0.1, 0.2, math.abs(p.X)) * soft(-0.62, -0.8, p.Z) * 0.6)
				elseif rarity == 4 then
					-- Dark stripes from the nose over the eyes down the sides.
					local a = math.deg(math.atan2(math.abs(p.X), p.Y - (if p.Z < 0.95 then 0.62 else 0.6 - (p.Z - 0.95) * 0.17)))
					if p.Z > -0.9 then
						c = c:Lerp(coat.Band, soft(12, 5, math.abs(a - 58 + 4 * math.sin(p.Z * 5))))
					else
						c = c:Lerp(coat.Band, soft(0.07, 0.03, math.abs(p.Y - 0.98)) * soft(0.12, 0.22, math.abs(p.X)))
					end
				end
				c = c:Lerp(coat.Light, below)
			else
				c = c:Lerp(coat.Light, below * 0.5)
				if rarity == 1 or rarity == 2 then
					c = c:Lerp(coat.Band, soft(0.5, 0.9, math.sin(p.Y * 22)) * 0.35 * (1 - below))
				end
			end
			sum += w
			r += c.R * w
			g += c.G * w
			b += c.B * w
		end
		return Color3.new(r / sum, g / sum, b / sum)
	end
	return Baker.Mesh(form, true, skin, paintAt, coat), if #glow > 0 then Baker.Mesh(form, false, glow, paintAt, coat) else nil
end

-- Big eyes with an upright pupil, under a brow.
function Gecko.Eyes(form: Baker.Form, model: Model)
	for _, part in model:GetChildren() do
		if part.Name:find("^Eye") then
			part:Destroy()
		end
	end
	for side = -1, 1, 2 do
		local way = V(side * 0.86, 0.2, -0.47).Unit
		local hit = Baker.Hit(form, V(side * 0.27, 1.02, -1.27) + way * 0.8, -way)
		if not hit then
			continue
		end
		local face = CFrame.lookAt(hit.At, hit.At + way)
		local function ball(name: string, paint: string?, size: Vector3, at: Vector3, color: Color3): Part
			local part = Instance.new("Part")
			part.Name = name
			part.Size = size
			part.Color = color
			part.Material = Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.CastShadow = false
			part.CFrame = face * CFrame.new(at)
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
		ball("EyeRim", nil, V(0.3, 0.3, 0.2), V(0, 0, 0.045), Color3.fromRGB(22, 22, 22))
		ball("EyeColor", "Eye", V(0.26, 0.26, 0.2), V(0, 0, 0.018), Color3.new(1, 1, 1))
		ball("EyePupil", nil, V(0.075, 0.2, 0.12), V(0, 0, -0.03), Color3.fromRGB(10, 12, 12))
		ball("EyeShine", nil, V(0.042, 0.042, 0.02), V(side * -0.03, 0.05, -0.078), Color3.new(1, 1, 1))
		ball("EyeLid", "Lid", V(0.31, 0.15, 0.25), V(0, 0.105, 0.065), Color3.new(1, 1, 1)).Material = Enum.Material.Plaster
	end
end

function Gecko.Bake(model: Model, species: any, list: { { any } }, store: boolean): string
	local said = {}
	for _, entry in list do
		local rarity, golden = entry[1], entry[2] == true
		local form = Gecko.Sculpt(rarity)
		Gecko.Eyes(form, model)
		local mesh, light = Gecko.Make(form, rarity, if golden then species.Golden else species.Looks[rarity].Coat)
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

return Gecko
