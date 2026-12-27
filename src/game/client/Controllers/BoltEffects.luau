--!strict
-- BoltEffects: lightning with sharp edges: a zigzag of thin solid rods that stands for a moment and thins away. It never
-- flickers. Solid, because the clear ice is drawn over everything see-through. A helper module.
-- Low Performance: fewer bends and no side branches.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BoltEffects = {}

local MOST = 220 -- rods at once
local PIECE = 1.5 -- studs between two bends

type Rod = { Part: Part, From: Vector3, To: Vector3, Width: number, Gone: number, Seconds: number }
local rods: { Rod } = {}
local running: RBXScriptConnection? = nil
local random = Random.new()

local function step(dt: number)
	for index = #rods, 1, -1 do
		local rod = rods[index]
		rod.Gone += dt
		local way = rod.Gone / rod.Seconds
		if way >= 1 then
			rod.Part:Destroy()
			table.remove(rods, index)
			continue
		end
		local wide = rod.Width * (1 - way ^ 3)
		rod.Part.Size = Vector3.new(wide, wide, rod.Part.Size.Z)
	end
	if #rods == 0 and running then
		running:Disconnect()
		running = nil
	end
end

local function addRod(from: Vector3, to: Vector3, width: number, color: Color3, seconds: number)
	local long = (to - from).Magnitude
	if long < 0.01 or #rods >= MOST then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Lightning"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.new(0, 0, 0):Lerp(color, 0.7) -- at full brightness the bloom blurs its edge
	part.Size = Vector3.new(width, width, long + width * 0.6)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
	part.Parent = workspace.Terrain
	table.insert(rods, { Part = part, From = from, To = to, Width = width, Gone = 0, Seconds = seconds })
	if not running then
		running = RunService.PreRender:Connect(step)
	end
end

local function zigzag(from: Vector3, to: Vector3, width: number, wild: number, color: Color3, seconds: number, count: number): { Vector3 }
	local way = to - from
	local frame = CFrame.lookAlong(from, way)
	local places = { from }
	-- Wide slow bends with small sharp ones on them.
	local seed = random:NextNumber(0, 100)
	for index = 1, count do
		local share = index / count
		local off = if index == count then 0 else wild * math.sin(share * math.pi) ^ 0.5
		local x = math.noise(share * 3.1, seed) * 1.7 + random:NextNumber(-0.42, 0.42)
		local y = math.noise(share * 3.1, seed + 50) * 1.7 + random:NextNumber(-0.42, 0.42)
		local place = from + way * share + (frame.RightVector * x + frame.UpVector * y) * off
		addRod(places[index], place, width * math.min(0.3 + share * 1.6, 1.15 - 0.4 * share), color, seconds)
		places[index + 1] = place
	end
	return places
end

-- `width`: studs.
function BoltEffects.Strike(from: Vector3, to: Vector3, width: number, color: Color3, core: Color3, seconds: number)
	local far = (to - from).Magnitude
	if far < 0.05 then
		return
	end
	local low = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local count = math.clamp(math.round(far / PIECE), 2, if low then 4 else 20)
	local places = zigzag(from, to, if low then width else width * 0.75, math.min(far * 0.09, 1.7), color:Lerp(core, 0.25), seconds, count)
	if low then
		return
	end
	-- Thin side branches.
	for index = 2, #places - 1, random:NextInteger(3, 4) do
		local out = random:NextUnitVector() * math.min(far * 0.17, 3.6) + (to - from).Unit * math.min(far * 0.12, 2.4)
		local twig = zigzag(places[index], places[index] + out, width * 0.36, math.min(far * 0.04, 0.5), color, seconds * 0.8, 3)
		-- And threads on those.
		zigzag(twig[3], twig[3] + (out.Unit + random:NextUnitVector() * 0.8) * out.Magnitude * 0.4, width * 0.18, 0.15, color, seconds * 0.65, 2)
	end
end

return BoltEffects
