--!strict
-- CastleLayout: every piece of the ice palace, worked out from CastleConfig (server only). Used by CastleShell, which
-- builds the pieces, and by IceShapes, which puts ice in the towers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CastleConfig = require(ReplicatedStorage.Shared.Config.CastleConfig)

export type Piece = {
	Kit: string, -- model in ServerStorage.CastleKit
	Slice: number?, -- one part of that model; all of them if nil
	At: CFrame, -- on the castle's plan: the foot of the model
	Scale: Vector3?, -- of the model
	Size: Vector3?, -- or the size the whole model gets
	Low: Vector3, -- the box around the ice that holds the piece, on the plan too
	High: Vector3,
	Tower: boolean,
	Below: number?, -- the piece this one stands on (its place in Pieces), in a tower
	Lantern: boolean,
}
-- One slice of a tower's ice.
export type Drum = { X: number, Z: number, Low: number, High: number, Radius: number }

local CastleLayout = {}

local MIDDLE = CastleConfig.Middle
local LEAST_RADIUS = 2.9 -- studs: thinner ice would fall between the cells

local function sides(side: number): { number }
	return if side == 0 then { MIDDLE } else { MIDDLE - side, MIDDLE + side }
end

local drums: { Drum } = {}
local pieces: { Piece } = {}

for _, tower in CastleConfig.Towers do
	for _, x in sides(tower.Side) do
		local foot = tower.Foot
		local below: number? = nil
		for number, stage in CastleConfig.Stages[tower.Kind] do
			if number == 2 then
				-- The spire starts behind the gables, which are the last slice of a base cut in four.
				below = if stage.Slices > 4 then #pieces - 1 else #pieces
				foot += CastleConfig.SpireFrom * tower.Scale
			end
			local tall = stage.Height * tower.Scale / stage.Slices
			for slice = 1, stage.Slices do
				local low, high = foot + (slice - 1) * tall, foot + slice * tall
				local radius = math.max(stage.Radii[slice] * tower.Scale, LEAST_RADIUS)
				table.insert(drums, { X = x, Z = tower.Z, Low = low, High = high, Radius = radius })
				table.insert(pieces, {
					Kit = stage.Kit,
					Slice = slice,
					At = CFrame.new(x, foot, tower.Z),
					Scale = Vector3.one * tower.Scale,
					Low = Vector3.new(x - radius, low, tower.Z - radius),
					High = Vector3.new(x + radius, high, tower.Z + radius),
					Tower = true,
					Below = below,
					Lantern = tower.Kind == "Belfry" and slice == 5,
				})
				below = #pieces
			end
		end
	end
end

local WALL_IN = 9 -- studs of ice behind a wall's face that hold it
local function addWall(kit: string, at: CFrame, size: Vector3)
	-- The kit's models face -Z. Pinnacles stand free above the ice.
	local a, b = at * Vector3.new(-size.X / 2, 0, -1), at * Vector3.new(size.X / 2, size.Y * 0.66, WALL_IN)
	table.insert(pieces, { Kit = kit, At = at, Size = size, Low = a:Min(b), High = a:Max(b), Tower = false, Lantern = false })
end

for _, row in CastleConfig.Rows do
	local width = (row.To - row.From) / row.Count
	local size = Vector3.new(width, row.Height, CastleConfig.BayDepth)
	for index = 1, row.Count do
		local along = row.From + (index - 0.5) * width
		if row.Facing == "Side" then
			addWall("Bay", CFrame.new(MIDDLE - row.Plane, row.Foot, along) * CFrame.Angles(0, math.pi / 2, 0), size)
			addWall("Bay", CFrame.new(MIDDLE + row.Plane, row.Foot, along) * CFrame.Angles(0, -math.pi / 2, 0), size)
		else
			local turn = if row.Facing == "Back" then CFrame.Angles(0, math.pi, 0) else CFrame.identity
			for _, x in sides(along) do
				addWall("Bay", CFrame.new(x, row.Foot, row.Plane) * turn, size)
			end
		end
	end
end
for _, arch in CastleConfig.Arches do
	addWall("Arch", CFrame.new(MIDDLE, arch.Foot, arch.Z), Vector3.new(arch.Width, arch.Height, CastleConfig.ArchDepth))
end

CastleLayout.Drums = drums
CastleLayout.Pieces = pieces

return CastleLayout
