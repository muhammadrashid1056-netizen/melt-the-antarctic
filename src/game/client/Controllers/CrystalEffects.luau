--!strict
-- CrystalEffects: what weapons leave where they hit: a star of spikes or flames that shoots out and is gone at once, and
-- small crystals or drops of fire that jump off and fall. Real little models with sharp edges (WeaponModels.Shard and Drop),
-- no blurry pictures.
-- Only looks, on this client. A helper module. Low Performance: nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CrystalEffects = {}

local MOST = 150 -- pieces at once
local GRAVITY = Vector3.new(0, -70, 0)

type Piece = { Part: BasePart, Size: Vector3, Seconds: number, Gone: number, Place: Vector3, Speed: Vector3, Turn: CFrame, Spin: Vector3, Spike: boolean, Middle: number }
local pieces: { Piece } = {}
local running: RBXScriptConnection? = nil

local function step(dt: number)
	for index = #pieces, 1, -1 do
		local piece = pieces[index]
		piece.Gone += dt
		local way = piece.Gone / piece.Seconds
		if way >= 1 then
			piece.Part:Destroy()
			table.remove(pieces, index)
			continue
		end
		if piece.Spike then
			-- Shoots out fast, then thins away.
			local length = piece.Size.Y * (1 - (1 - way) ^ 4)
			local thin = 1 - way * way
			piece.Part.Size = Vector3.new(piece.Size.X * thin, length, piece.Size.Z * thin)
			piece.Part.CFrame = CFrame.new(piece.Place) * piece.Turn * CFrame.new(0, length * (piece.Middle + way * 0.7), 0)
		else
			piece.Speed += GRAVITY * dt
			piece.Place += piece.Speed * dt
			local spin = piece.Spin * dt
			piece.Turn *= CFrame.Angles(spin.X, spin.Y, spin.Z)
			piece.Part.Size = piece.Size * math.min((1 - way) * 3, 1)
			piece.Part.CFrame = CFrame.new(piece.Place) * piece.Turn
		end
	end
	if #pieces == 0 and running then
		running:Disconnect()
		running = nil
	end
end

local function add(size: Vector3, color: Color3, seconds: number, place: Vector3, turn: CFrame, speed: Vector3?, kind: string?)
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(kind or "Shard")
	if not source or not source:IsA("BasePart") or #pieces >= MOST then
		return
	end
	local part = source:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local middle = 0.5
	if part:IsA("PartOperation") then
		part.Material = Enum.Material.Neon -- fire: a little dimmed, or the bloom blurs its edge
		color = Color3.new(0, 0, 0):Lerp(color, if size.Y > 8 then 0.64 else 0.78)
		middle = 0.5 - source.CFrame:ToObjectSpace(source.ExtentsCFrame).Y / source.Size.Y -- a cut part's place isn't its middle
	else
		part.Material = Enum.Material.SmoothPlastic
	end
	part.Reflectance = 0
	part.Color = color
	part.Size = size * 0.05
	part.CFrame = CFrame.new(place)
	part.Parent = workspace.Terrain
	table.insert(pieces, {
		Part = part,
		Size = size,
		Seconds = seconds,
		Gone = 0,
		Place = place,
		Speed = speed or Vector3.zero,
		Turn = turn,
		Spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30,
		Spike = speed == nil,
		Middle = middle,
	})
	if not running then
		running = RunService.PreRender:Connect(step)
	end
end

local function low(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

-- Turns +Y to somewhere within `spread` radians of `normal`.
local function around(normal: Vector3, spread: number): CFrame
	local base = CFrame.lookAlong(Vector3.zero, normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	return base * CFrame.Angles(0, math.random() * math.pi * 2, 0) * CFrame.Angles(spread, 0, 0)
end

-- A star of light spikes, `size` studs long.
function CrystalEffects.Star(place: Vector3, normal: Vector3, size: number, color: Color3, core: Color3, count: number?)
	if low() then
		return
	end
	for index = 1, math.ceil((count or 5) * 1.7) do
		local long = size * (0.35 + math.random() * 0.45)
		local thin = size * (0.018 + math.random() * 0.024)
		add(Vector3.new(thin, long, thin), if index % 3 == 0 then color:Lerp(core, 0.5) else color, 0.16 + math.random() * 0.08, place, around(normal, 0.75 + math.random() * 0.6))
	end
end

-- A burst of flames, up to `size` studs long: wide outer ones and small hot ones in the middle.
function CrystalEffects.Flames(place: Vector3, normal: Vector3, size: number, color: Color3, core: Color3, tail: Color3)
	if low() then
		return
	end
	for index = 1, 13 do
		local inner = index > 9
		local long = size * (if inner then 0.4 + math.random() * 0.2 else 0.6 + math.random() * 0.45)
		local spread = if inner then math.random() * 0.6 else 0.25 + math.random() * 1.15
		add(Vector3.new(size * 0.2, long, size * 0.2), if inner then core:Lerp(color, 0.3) elseif index % 2 == 0 then color else color:Lerp(tail, 0.65), 0.24 + math.random() * 0.16, place, around(normal, spread), nil, "Drop")
	end
end

-- Drops of fire that fly off and fall, `size` studs wide.
function CrystalEffects.Drops(place: Vector3, normal: Vector3, count: number, size: number, color: Color3, tail: Color3)
	if low() then
		return
	end
	for index = 1, count do
		local turn = around(normal, math.random() * 1.1)
		local wide = size * (0.6 + math.random() * 0.6)
		add(Vector3.new(wide, wide * 1.9, wide), if index % 2 == 0 then color else color:Lerp(tail, 0.5), 0.45 + math.random() * 0.4, place, turn, if count == 1 then turn.UpVector * 4 else turn.UpVector * (14 + math.random() * 18), "Drop")
	end
end

-- Little crystals that fly off and fall. `scale`: 1 is the axe's.
function CrystalEffects.Shards(place: Vector3, normal: Vector3, count: number, color: Color3, core: Color3, scale: number?)
	if low() then
		return
	end
	for index = 1, math.ceil(count * 1.5) do
		local turn = around(normal, math.random() * 1.1)
		local size = (0.06 + math.random() ^ 2 * 0.15) * (scale or 1)
		add(Vector3.new(size, size * 2.6, size), if index % 3 == 0 then color:Lerp(core, 0.5) else color, 0.5 + math.random() * 0.35, place, turn, turn.UpVector * (12 + math.random() * 16))
	end
end

return CrystalEffects
