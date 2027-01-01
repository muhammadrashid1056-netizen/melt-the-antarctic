--!strict
-- WaveSurface: the face of the great wave (KettleStage) as one smooth sheet of water, made on this client: a net of points laid
-- along the wave's curve again every frame, so nothing overlaps and no seams show. Broad swells run over it, the picture of
-- small ripples and foam (the SurfaceAppearance ReplicatedStorage.KettleStage.WaveSkin) climbs it: its dark parts are water, its white
-- lines foam, and the colour of each point says how bright they are there. The sheet goes on round the lip and down the back.
-- A helper module of KettleStage; it is not started by Main.client.
-- Needs "Allow Mesh / Image APIs" in the experience's settings, as ClearIceMesh does. Without it `new` returns nil.

local AssetService = game:GetService("AssetService")

local WAVE = require(game:GetService("ReplicatedStorage").Shared.Config.KettleConfig).Wave

local WaveSurface = {}
WaveSurface.__index = WaveSurface

type Point = { Vertex: number, UV: number, Color: number, X: number, Row: number }
type Crest = { Part: MeshPart, Mesh: EditableMesh, Points: { [number]: Point } } -- Points: by the number of the point of the wave under it

local function build(part: MeshPart, mesh: EditableMesh, points: { Point }, rows: number, crest: Crest)
	return setmetatable({ Part = part, _mesh = mesh, _points = points, _rows = rows, _crest = crest }, WaveSurface)
end

export type WaveSurface = typeof(build(nil :: any, nil :: any, nil :: any, 0, nil :: any))

-- `weak`: fewer points. `skin` of the water, `foam` of the crest.
function WaveSurface.new(weak: boolean, skin: Instance?, foam: Instance?): WaveSurface?
	local columns, rows = WAVE.Columns, WAVE.Rows
	if weak then
		columns, rows = columns // 2, rows * 2 // 3
	end
	-- A net from row `first` to row `last`.
	local function net(first: number, last: number): (EditableMesh, { Point })
		local points: { Point } = {}
		local mesh = AssetService:CreateEditableMesh()
		-- Two tiny triangles in the far corners, so the part has its full size from the start.
		for _, corner in { -WAVE.Box / 2, WAVE.Box / 2 } do
			local tiny = corner * 0.9999
			mesh:AddTriangle(mesh:AddVertex(corner), mesh:AddVertex(tiny), mesh:AddVertex(Vector3.new(corner.X, tiny.Y, corner.Z)))
		end
		for row = first, last do
			for column = 0, columns do
				local aside = column / columns * 2 - 1
				table.insert(points, {
					Vertex = mesh:AddVertex(Vector3.new(aside, row, 0)),
					UV = mesh:AddUV(Vector2.zero),
					Color = mesh:AddColor(WAVE.Deep, 1),
					X = math.sign(aside) * math.abs(aside) ^ 1.5 * WAVE.Width / 2, -- closer together in front of the ship
					Row = row,
				})
			end
		end
		for row = 0, last - first - 1 do
			for column = 1, columns do
				local a = row * (columns + 1) + column
				local b, c, d = a + 1, a + columns + 1, a + columns + 2
				for _, three in { { a, b, d }, { a, d, c } } do
					local p, q, r = points[three[1]], points[three[2]], points[three[3]]
					local face = mesh:AddTriangle(p.Vertex, q.Vertex, r.Vertex)
					mesh:SetFaceUVs(face, { p.UV, q.UV, r.UV })
					mesh:SetFaceColors(face, { p.Color, q.Color, r.Color })
				end
			end
		end
		return mesh, points
	end
	local function newPart(name: string, mesh: EditableMesh, look: Instance?): MeshPart
		local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Color = Color3.new(1, 1, 1)
		part.Material = Enum.Material.SmoothPlastic
		if look then
			look:Clone().Parent = part
		end
		return part
	end
	local made, result = pcall(function(): WaveSurface
		local mesh, points = net(0, rows)
		local part = newPart("Wave", mesh, skin)
		part.Reflectance = WAVE.Shine
		local first, last = math.floor(rows * WAVE.Crest[1]), math.ceil(rows * WAVE.Crest[2])
		local crestMesh, crestPoints = net(first, last)
		local crestPart = newPart("Crest", crestMesh, foam)
		crestPart.Transparency = 0.02 -- or its edges would be cut out hard
		crestPart.Parent = part
		local over: { [number]: Point } = {}
		for index, point in crestPoints do
			over[first * (columns + 1) + index] = point
		end
		return build(part, mesh, points, rows, { Part = crestPart, Mesh = crestMesh, Points = over })
	end)
	if not made then
		warn(`WaveSurface: no mesh ({result})`)
		return nil
	end
	return result
end

-- `at`: the foot of the wave, its Z towards the ship. `along`: where the curve is at 0 (foot) to 1 (tip) for a wave 1 high, forward
-- and up, and which way it goes there. `tall`: the height at a place from the middle, in studs.
function WaveSurface.Set(self: WaveSurface, at: CFrame, clock: number, along: (number) -> (Vector2, Vector2), tall: (number) -> number)
	local mesh, rows = self._mesh, self._rows
	local spots: { { At: Vector2, Out: Vector2, Up: number, Long: number } } = {}
	local long, last = 0, nil :: Vector2?
	for row = 0, rows do
		local s = row / rows
		local spot, way = along(s)
		if last then
			long += (spot - last).Magnitude
		end
		last = spot
		spots[row] = { At = spot, Out = Vector2.new(way.Y, -way.X), Up = s, Long = long }
	end
	local climb = clock * WAVE.Climb
	local crest = self._crest
	for index, point in self._points do
		local spot = spots[point.Row]
		local x, s = point.X, spot.Up
		local h = tall(x)
		local y = spot.Long * h
		-- Swells that climb the face, and long ribs the water is drawn up in.
		local broad = math.noise(x / 170, (y - climb) / 120, 3.7)
		local ribs = math.noise(x / 46, (y - climb) / 260, 8.1)
		local calm = math.min(s * 5, 1)
		local out = (broad * WAVE.Swells + ribs * WAVE.Ribs) * calm
		-- The lip is thick, lumpy and torn: tongues of water reach ahead of it.
		local lip = math.max(1 - math.abs(s - WAVE.Lip) / 0.17, 0)
		lip = lip * lip * (3 - 2 * lip)
		local fine = math.clamp(1.3 - math.abs(x) / 130, 0, 1) -- the points lie too far apart for it further out
		local tongues = math.noise(x / 52, clock * 0.5, 1.3) + fine * (0.5 * math.noise(x / 21, clock * 0.9, 4.1) + 0.15 * math.noise(x / 10, clock * 1.4, 7.7))
		local lumps = math.noise(x / 24, (y - climb) / 22, 9.4) + 0.5 * fine * math.noise(x / 13, (y - climb) / 14, 6.1)
		out += lip * (tongues * WAVE.Torn + lumps * WAVE.Lumps) + calm * lumps * WAVE.Lumps * 0.25
		local place = Vector3.new(x, spot.At.Y * h + spot.Out.Y * out, spot.At.X * h + spot.Out.X * out)
		mesh:SetPosition(point.Vertex, place)
		-- The picture is bent, or its repeats would show.
		local bent = Vector2.new(math.noise(x / 210, (y - climb) / 230, 15.1), math.noise(x / 190, (y - climb) / 250, 21.7)) * WAVE.Bent
		mesh:SetUV(point.UV, Vector2.new(x / WAVE.Tile.X, (climb - y) / WAVE.Tile.Y) + bent)
		local part = math.min(s / WAVE.Lip, 1) -- of the way up
		local color = if part < 0.5 then WAVE.Deep:Lerp(WAVE.Middle, part * 2) else WAVE.Middle:Lerp(WAVE.High, part * 2 - 1)
		-- Foam: whole at the lip, in streaks below it.
		local streak = math.noise(x / 21, (y - climb) / 190, 5.5) + 0.5 * math.noise(x / 9, (y - climb) / 90, 2.2)
		local white = lip * 1.25 - 0.3 + (streak + lumps) * 0.45
		local foam = math.clamp(white, 0, 1) + math.clamp((streak - 0.05) * 2, 0, 1) * (0.4 + 0.6 * part * part)
		color = color:Lerp(WAVE.Foam, math.min(foam, 1))
		-- Hollows lie in the dark.
		local lit = math.clamp(0.82 + broad * 0.9 + ribs * 0.35 + lumps * 0.3, 0.4, 1)
		mesh:SetColor(point.Color, Color3.new(color.R * lit, color.G * lit, color.B * lit))
		-- The foam on the lip: a sheet just over the water, seen through where it is not white.
		local over = crest.Points[index]
		if over then
			local lift = 1 + 3 * math.clamp(white, 0, 1)
			crest.Mesh:SetPosition(over.Vertex, place + Vector3.new(0, spot.Out.Y, spot.Out.X) * lift)
			crest.Mesh:SetUV(over.UV, Vector2.new(x, climb * 0.8 - y) / WAVE.FoamTile + bent)
			crest.Mesh:SetColor(over.Color, WAVE.Shade:Lerp(WAVE.Foam, math.clamp(0.5 + lumps * 1.2 + tongues * 0.4, 0, 1)))
			crest.Mesh:SetColorAlpha(over.Color, math.clamp(white * 1.1 + streak * 0.5 - 0.12, 0, 0.92) * math.min(lip * 4, 1))
		end
	end
	self.Part.CFrame = at
	crest.Part.CFrame = at
end

function WaveSurface.Hide(self: WaveSurface, away: CFrame)
	self.Part.CFrame = away
	self._crest.Part.CFrame = away
end

return WaveSurface
