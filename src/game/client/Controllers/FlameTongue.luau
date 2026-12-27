--!strict
-- FlameTongue: one tongue of fire with sharp edges: three drops with a round root and a sharp point (WeaponModels.Drop), one
-- in front of the other: the end colour, the flame's colour and its core. They are solid, not see-through: the clear ice of
-- the zones is drawn over everything see-through, and would hide a flame made of particles or beams. The drop is a saved
-- model, not a mesh built in code: the clear ice needs nearly all the memory there is for those.
-- A helper module of ToolFlame.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlameTongue = {}
FlameTongue.__index = FlameTongue

-- Wide and Long: share of the whole tongue. Front: how far it sits towards the camera, in widths, so that its whole outline
-- shows on the drop behind it. Dim: how bright it glows; at 1 the zone's bloom blurs its edge.
type Layer = { Wide: number, Long: number, Front: number, Dim: number }
local LAYERS: { Layer } = {
	{ Wide = 1, Long = 1, Front = 0, Dim = 0.8 },
	{ Wide = 0.68, Long = 0.7, Front = 0.38, Dim = 0.82 },
	{ Wide = 0.38, Long = 0.42, Front = 0.68, Dim = 0.82 },
}

local function build(plain: boolean)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild("Drop")
	local drops: { BasePart } = {}
	local middle = 0.5 -- how far its CFrame lies from the round end, as a share of its length: a cut part's isn't in the middle
	if source and source:IsA("BasePart") then
		middle = 0.5 - source.CFrame:ToObjectSpace(source.ExtentsCFrame).Y / source.Size.Y
		for index = 1, if plain then 1 else #LAYERS do
			local drop = source:Clone()
			drop.Name = "FlameDrop"
			drop.Anchored = true
			drop.CanCollide = false
			drop.CanQuery = false
			drop.CanTouch = false
			drop.CastShadow = false
			drops[index] = drop
		end
	end
	return setmetatable({ _drops = drops, _middle = middle, _on = false }, FlameTongue)
end

export type FlameTongue = typeof(build(true))

-- `plain`: only one drop, for small licks.
function FlameTongue.new(plain: boolean?): FlameTongue
	return build(plain == true)
end

function FlameTongue.SetColors(self: FlameTongue, core: Color3, color: Color3, tail: Color3)
	local colors = { tail, color, core:Lerp(color, 0.15) }
	for index, drop in self._drops do
		drop.Color = Color3.new(0, 0, 0):Lerp(colors[index], LAYERS[index].Dim)
	end
end

function FlameTongue.SetOn(self: FlameTongue, on: boolean)
	if self._on ~= on then
		self._on = on
		for _, drop in self._drops do
			drop.Parent = if on then workspace.Terrain else nil
		end
	end
end

-- `bend`: how far its point is blown aside. Call it every frame.
function FlameTongue.Set(self: FlameTongue, from: Vector3, to: Vector3, width: number, bend: Vector3)
	local way = to + bend - from
	if way.Magnitude < 0.02 then
		way = Vector3.new(0, 0.02, 0)
	end
	local long = way.Magnitude
	local look = CFrame.lookAlong(from, way)
	local eye = workspace.CurrentCamera.CFrame.Position - from
	local front = if eye.Magnitude > width then eye.Unit * width else Vector3.zero
	for index, drop in self._drops do
		local layer = LAYERS[index]
		local size = long * layer.Long
		drop.Size = Vector3.new(width * layer.Wide, size, width * layer.Wide)
		drop.CFrame = (look + front * layer.Front) * CFrame.new(0, 0, -size * self._middle - long * 0.02 * (index - 1)) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
end

function FlameTongue.Destroy(self: FlameTongue)
	for _, drop in self._drops do
		drop:Destroy()
	end
	table.clear(self._drops)
end

return FlameTongue
