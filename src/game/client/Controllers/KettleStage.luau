--!strict
-- KettleStage: the set of the opening (scene C1), all of it seen through your own eyes: a few filler pictures of what is to come, the
-- deck of the Kettle with Captain Juno, the ice sample you melt, fog, and the freezing wave. CutscenePlayer opens it, asks for the
-- picture of every frame (Step) and closes it. The ship and her sea are in the place (Workspace.KettleSea), for everyone aboard;
-- Juno, the ice, the light and the wave are on this client only. In the Free shots the player has the camera.
-- The models (ReplicatedStorage.KettleStage, in the place) are free ones, listed in CreditsConfig. Values: KettleConfig.
--
-- The wave: one smooth sheet of water (WaveSurface) along a curve that rises, leans over and curls.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local KettleConfig = require(ReplicatedStorage.Shared.Config.KettleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local AtmosphereController = require(script.Parent.AtmosphereController)
local ClearIceMesh = require(script.Parent.ClearIceMesh)
local HeadMotion = require(script.Parent.HeadMotion)
local HandRig = require(script.Parent.HandRig)
local IceBreakController = require(script.Parent.IceBreakController)
local SoundController = require(script.Parent.SoundController)
local ToolController = require(script.Parent.ToolController)
local ViewmodelController = require(script.Parent.ViewmodelController)
local WaveSurface = require(script.Parent.WaveSurface)

local KettleStage = {}

type View = { CFrame: CFrame, Lens: number, Cover: number, CoverColor: Color3 }
type Pose = { [string]: Vector3 } -- degrees, for each joint; Turn and At move the whole figure
type Ice = {
	Box: Part, -- what the tool hits, as big as the ice that is left
	Mesh: ClearIceMesh.ClearIceMesh?,
	Block: BasePart?, -- where meshes are not allowed: a plain block that shrinks
	Cells: { [Vector3]: number }, -- hits each one can still take
	Count: number,
	Most: number,
	Light: PointLight,
}
type Under = {
	Things: { [string]: Model },
	Bubbles: ParticleEmitter,
	Rush: ParticleEmitter,
	Spot: BasePart, -- round your eyes
	Lantern: PointLight?,
}
type Set = {
	Folder: Folder,
	Head: HeadMotion.HeadMotion,
	Sample: Folder,
	Cube: Ice,
	Hits: number,
	Walked: number, -- studs Juno has gone
	Juno: Model,
	Joints: { [string]: AnimationConstraint },
	Face: FaceControls?,
	Lift: number, -- from her soles to the middle of her root
	Pose: Pose,
	Wave: WaveSurface.WaveSurface?,
	Back: BasePart,
	Spray: { { Lip: Attachment, Foot: Attachment } },
	SprayPart: BasePart,
	Hand: HandRig.HandRig?,
	From: CFrame?, -- where the player stood and looked when the scene took over, seen from the ship
	Under: Under?,
	Smoke: ParticleEmitter,
	Lamps: { { Light: PointLight, Bright: number } },
	Mist: { ParticleEmitter },
	Spear: BasePart,
	Bolts: { BasePart },
	Signs: { SurfaceGui | BillboardGui }, -- of the gates between the zones: not in the picture
	Done: { [string]: boolean }, -- sounds and changes that happened in this shot
	Shake: number,
	Storm: number, -- how rough it is, on its way to KettleConfig.Storm
}

local FREE = { Deck = true, Sample = true, Rule = true, Mist = true, Fog = true }
local OUTSIDE = { Under = true, Heart = true, Giants = true, Spear = true, Strike = true } -- not aboard
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local SMOKE = "rbxassetid://10034873151" -- the picture book of the steam (docs/CREDITS.md)
local AWAY = CFrame.new(KettleConfig.Heart + Vector3.new(0, -500, 0))
local WAVE = KettleConfig.Wave
local DEEP = AWAY - Vector3.new(0, 3000, 0) -- the wave is so wide that it would stand in the room under the sea (KettleConfig.Under)

local set: Set? = nil
local ship = CFrame.new(KettleConfig.Heart) -- she points to -Z
local seaward = ship.LookVector -- where the wave comes from: ahead
local across = ship.RightVector
local random = Random.new(7)

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

local function lerp(a: number, b: number, way: number): number
	return a + (b - a) * way
end

local function low(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

-- Building ------------------------------------------------------------------------------------------------------------

local function fade(...: number): NumberSequence
	local points = {}
	local values = { ... }
	for index, value in values do
		table.insert(points, NumberSequenceKeypoint.new((index - 1) / (#values - 1), value))
	end
	return NumberSequence.new(points)
end

local function newSmoke(parent: Instance, name: string): ParticleEmitter
	local puff = Instance.new("ParticleEmitter")
	puff.Name = name
	puff.Texture = SMOKE
	puff.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	puff.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	puff.Rotation = NumberRange.new(-180, 180)
	puff.RotSpeed = NumberRange.new(-14, 14)
	puff.Enabled = false
	puff.Parent = parent
	return puff
end

local function newBlock(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.CFrame = AWAY
	part.Parent = parent
	return part
end

local function clean(part: BasePart)
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
end

-- The cube of ice on the crate. Its mesh comes a moment later (buildMesh).
local function buildCube(parent: Instance): Ice
	local config = KettleConfig.Sample
	local box = newBlock(parent, "Ice", Vector3.one * config.Edge, config.Glow, Enum.Material.Ice)
	box.CFrame = ship * CFrame.new(config.Place + Vector3.new(0, config.Edge / 2, 0))
	box.Transparency = 1
	box.CanQuery = true
	box:SetAttribute("Melts", true)
	local cells: { [Vector3]: number } = {}
	for x = 0, config.Cells - 1 do
		for y = 0, config.Cells - 1 do
			for z = 0, config.Cells - 1 do
				cells[Vector3.new(x, y, z)] = config.CellHits
			end
		end
	end
	local core = Instance.new("Attachment")
	core.WorldPosition = box.Position
	core.Parent = box
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = config.Glow, 1.5, 13
	light.Parent = core
	return { Box = box, Cells = cells, Count = config.Cells ^ 3, Most = config.Cells ^ 3, Light = light }
end

local function buildMesh(cube: Ice)
	local config = KettleConfig.Sample
	local count = config.Cells
	-- Made at the size of the ice in the zones, then shrunk. The lowest layer stays empty: the mesh has no underside otherwise.
	local half = Vector3.one * count * MeltConfig.Cell / 2
	local middle = Vector3.new(half.X, half.Y + MeltConfig.Cell, half.Z)
	local mesh = ClearIceMesh.new({ X = count, Y = count + 1, Z = count, Low = Vector3.zero }, function()
		return false
	end, function(at: Vector3): number
		local off = at - middle
		return math.max(math.abs(off.X) - half.X, math.abs(off.Y) - half.Y, math.abs(off.Z) - half.Z)
	end)
	if not cube.Box.Parent then
		return -- the scene is over
	end
	local at = cube.Box.CFrame
	if mesh then
		for cell in cube.Cells do
			mesh:Set(cell.X, cell.Y + 1, cell.Z, 1)
		end
		local small = config.Edge / count
		mesh.Part.Transparency = MeltConfig.ClearIce.Transparency
		mesh.Part.Size = Vector3.new(count, count + 1, count) * small
		mesh.Part.CFrame = ship * CFrame.new(config.Place + Vector3.new(0, (count - 1) * small / 2, 0))
		mesh.Part.Parent = cube.Box.Parent
		cube.Mesh = mesh
	else
		local block = newBlock(cube.Box.Parent :: Instance, "Block", cube.Box.Size, MeltConfig.ClearIce.High, Enum.Material.Ice)
		block.Transparency = 0.15
		block.CFrame = at
		cube.Block = block
	end
end

local function build(): Set
	local models = ReplicatedStorage:WaitForChild(KettleConfig.Folder)
	local weak = low()
	local folder = Instance.new("Folder")
	folder.Name = "KettleStage"

	-- The funnel smokes, and a few warm lamps burn on deck.
	local fixed = newBlock(folder, "Lamps", Vector3.one, WHITE, Enum.Material.SmoothPlastic)
	fixed.Transparency = 1
	fixed.CFrame = ship
	local top = Instance.new("Attachment")
	top.Position = KettleConfig.Funnel
	top.Parent = fixed
	local smoke = newSmoke(top, "Funnel")
	smoke.Color = ColorSequence.new(Color3.fromRGB(30, 30, 34), Color3.fromRGB(80, 82, 92))
	smoke.Size = fade(3, 11, 20)
	smoke.Transparency = fade(1, 0.5, 0.75, 1)
	smoke.Lifetime = NumberRange.new(5, 8)
	smoke.Speed = NumberRange.new(5, 8)
	smoke.SpreadAngle = Vector2.new(9, 9)
	smoke.Acceleration = Vector3.new(0, 1, 4)
	smoke.Rate = if weak then 4 else 9
	local lights = {}
	for _, lamp in KettleConfig.Lamps do
		local spot = Instance.new("Attachment")
		spot.Position = lamp[1]
		spot.Parent = fixed
		local light = Instance.new("PointLight")
		light.Color = KettleConfig.LampColor
		light.Brightness, light.Range = lamp[2], lamp[3]
		light.Shadows = lamp[4] and not weak
		light.Parent = spot
		table.insert(lights, { Light = light, Bright = lamp[2] })
	end

	local sample = Instance.new("Folder")
	sample.Name = "Sample"
	sample.Parent = folder
	local cube = buildCube(sample)

	local juno = models:FindFirstChild("Juno"):Clone() :: Model
	local humanoid = juno:FindFirstChildWhichIsA("Humanoid")
	if humanoid then
		humanoid.EvaluateStateMachine = false -- or it makes her solid again
	end
	juno.Parent = folder
	local joints: { [string]: AnimationConstraint } = {}
	for _, joint in juno:GetDescendants() do
		if joint:IsA("AnimationConstraint") then
			joints[joint.Name] = joint
		elseif joint:IsA("BasePart") then
			joint.CanCollide = false -- (Workspace.KettleSea.Walls.Juno stands in for her: the server walks the player, and she is only here)
		end
	end
	local rootPart = juno:FindFirstChild("HumanoidRootPart") :: BasePart
	local foot = juno:FindFirstChild("LeftFoot") :: BasePart
	local head = juno:FindFirstChild("Head") :: BasePart

	local bergs = models:FindFirstChild("Iceberg") :: Model
	for index, berg in KettleConfig.Icebergs do
		local copy = bergs:Clone()
		copy:ScaleTo(berg[3])
		local place = ship:PointToWorldSpace(Vector3.new(berg[1], 0, berg[2]))
		copy:PivotTo(CFrame.new(place.X, KettleConfig.Sea + copy:GetExtentsSize().Y * 0.28, place.Z) * CFrame.Angles(0, index * 1.9, 0))
		copy.Parent = folder
	end

	-- The wave.
	local wave = WaveSurface.new(weak, models:FindFirstChild("WaveSkin"), models:FindFirstChild("FoamSkin"))
	if wave then
		wave:Hide(DEEP)
		wave.Part.Parent = folder
	end
	local back = newBlock(folder, "Back", Vector3.one, WAVE.Body, Enum.Material.SmoothPlastic)
	local sprayPart = newBlock(folder, "Spray", Vector3.one, WHITE, Enum.Material.SmoothPlastic)
	sprayPart.Transparency = 1
	local spray = {}
	for _ = 1, if weak then 5 else 10 do
		local lip, base = Instance.new("Attachment"), Instance.new("Attachment")
		lip.Parent, base.Parent = sprayPart, sprayPart
		local blown = newSmoke(lip, "Blown")
		blown.Color = ColorSequence.new(Color3.fromRGB(214, 224, 234))
		blown.Size = fade(26, 64, 96)
		blown.Transparency = fade(1, 0.72, 0.88, 1)
		blown.Lifetime = NumberRange.new(1.6, 3)
		blown.Speed = NumberRange.new(14, 34)
		blown.SpreadAngle = Vector2.new(40, 40)
		blown.Acceleration = seaward * 26 + Vector3.new(0, -9, 0)
		blown.Rate = if weak then 6 else 14
		local boil = newSmoke(base, "Boil")
		boil.Color = ColorSequence.new(Color3.fromRGB(128, 144, 158))
		boil.Size = fade(18, 46, 60)
		boil.Transparency = fade(1, 0.6, 0.85, 1)
		boil.Lifetime = NumberRange.new(2, 3.5)
		boil.Speed = NumberRange.new(10, 24)
		boil.SpreadAngle = Vector2.new(60, 60)
		boil.Rate = if weak then 5 else 10
		-- Water that falls off the lip.
		local shed = newSmoke(lip, "Shed")
		shed.Color = ColorSequence.new(Color3.fromRGB(196, 212, 222))
		shed.Size = fade(9, 17, 24)
		shed.Transparency = fade(0.7, 0.5, 0.8, 1)
		shed.Lifetime = NumberRange.new(0.9, 1.7)
		shed.Speed = NumberRange.new(4, 16)
		shed.SpreadAngle = Vector2.new(180, 180)
		shed.Acceleration = Vector3.new(0, -70, 0)
		shed.Rate = if weak then 8 else 20
		table.insert(spray, { Lip = lip, Foot = base })
	end

	-- Banks of fog that roll over the water round the ship.
	local mist = {}
	for index = 1, if weak then 5 else 10 do
		local angle = index / (if weak then 5 else 10) * math.pi * 2
		local spot = Instance.new("Attachment")
		spot.Position = (ship.Position + Vector3.new(8.7 + math.cos(angle) * 95, -22, -105 + math.sin(angle) * 95)) - AWAY.Position
		spot.Parent = sprayPart
		local bank = newSmoke(spot, "Bank")
		bank.Color = ColorSequence.new(Color3.fromRGB(176, 190, 204))
		bank.LightInfluence = 0.6
		bank.Size = fade(34, 60, 80)
		bank.Transparency = fade(1, 0.62, 0.68, 1)
		bank.Lifetime = NumberRange.new(5, 8)
		bank.Speed = NumberRange.new(2, 5)
		bank.SpreadAngle = Vector2.new(80, 80)
		bank.Acceleration = Vector3.new(-math.cos(angle), 0.1, -math.sin(angle)) * 4
		bank.Rate = 3
		table.insert(mist, bank)
	end

	-- The filler: a spear of light, and lightning over the sky.
	local spear = newBlock(folder, "Spear", Vector3.new(1.1, 1.1, 26), Color3.fromRGB(255, 236, 190), Enum.Material.Neon)
	local tip, tail = Instance.new("Attachment"), Instance.new("Attachment")
	tip.Position, tail.Position = Vector3.new(0, 7, 20), Vector3.new(0, -7, 20)
	tip.Parent, tail.Parent = spear, spear
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = tip, tail
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 232, 178), Color3.fromRGB(190, 120, 255))
	trail.Transparency = fade(0.1, 0.5, 1)
	trail.WidthScale = fade(1, 0)
	trail.LightEmission, trail.LightInfluence = 1, 0
	trail.FaceCamera = true
	trail.Lifetime = 1.6
	trail.Parent = spear
	local shine = Instance.new("PointLight")
	shine.Color, shine.Brightness, shine.Range = Color3.fromRGB(255, 220, 160), 8, 60
	shine.Parent = spear
	local bolts = {}
	for _ = 1, 54 do
		table.insert(bolts, newBlock(folder, "Bolt", Vector3.one, Color3.fromRGB(226, 206, 255), Enum.Material.Neon))
	end

	local signs = {}
	local zones = workspace:FindFirstChild("Zones")
	for _, zone in if zones then zones:GetChildren() else {} do
		local wall = zone:FindFirstChild("IceWall")
		for _, sign in if wall then wall:GetDescendants() else {} do
			if (sign:IsA("SurfaceGui") or sign:IsA("BillboardGui")) and sign.Enabled then
				table.insert(signs, sign)
			end
		end
	end

	return {
		Folder = folder, Sample = sample, Cube = cube, Hits = 0, Walked = 0, Juno = juno, Joints = joints, Face = head:FindFirstChildOfClass("FaceControls"),
		Lift = rootPart.Position.Y - (foot.Position.Y - foot.Size.Y / 2), Pose = {},
		Wave = wave, Back = back, Spray = spray, SprayPart = sprayPart,
		Smoke = smoke, Lamps = lights, Mist = mist, Spear = spear, Bolts = bolts,
		Signs = signs, Shot = "", Clock = 0, Done = {}, Shake = 0, Storm = 0, Head = HeadMotion.new(),
	}
end

-- Juno ------------------------------------------------------------------------------------------------------------------

-- Turn.Y: 90 looks out to sea over the left rail, 0 to the bow. She never turns to you.
local LEAN: Pose = {
	Turn = Vector3.new(0, 90, 0), Root = Vector3.new(-6, 0, 0), Waist = Vector3.new(-22, 0, 0), Neck = Vector3.new(16, 0, 0),
	LeftShoulder = Vector3.new(46, 0, -4), LeftElbow = Vector3.new(58, 0, 0), RightShoulder = Vector3.new(42, 0, 4), RightElbow = Vector3.new(64, 0, 0),
	LeftHip = Vector3.new(12, 0, -2), RightHip = Vector3.new(-6, 0, 3), RightKnee = Vector3.new(-14, 0, 0), RightAnkle = Vector3.new(14, 0, 0),
}
local function with(base: Pose, changes: Pose): Pose
	local pose = table.clone(base)
	for name, value in changes do
		pose[name] = value
	end
	return pose
end
local STAND: Pose = {
	Turn = Vector3.new(0, 0, 0), Root = Vector3.zero, Waist = Vector3.new(2, 6, 0), Neck = Vector3.new(-2, 8, 0),
	LeftShoulder = Vector3.new(-26, 0, -16), LeftElbow = Vector3.new(24, 0, 0), RightShoulder = Vector3.new(14, 0, 12), RightElbow = Vector3.new(44, 0, 0),
	LeftHip = Vector3.new(3, 0, -4), RightHip = Vector3.new(-3, 0, 4),
}
local BRACE = with(STAND, { Waist = Vector3.new(12, 0, 0), Neck = Vector3.new(24, 0, 0), LeftShoulder = Vector3.new(34, 0, -22), LeftElbow = Vector3.new(30, 0, 0), RightShoulder = Vector3.new(-8, 0, 26), LeftHip = Vector3.new(-10, 0, -8), RightHip = Vector3.new(16, 0, 8), RightKnee = Vector3.new(-18, 0, 0) })
local POSES: { [string]: Pose } = {
	Deck = with(LEAN, { Neck = Vector3.new(14, 10, 0) }),
	Sample = with(LEAN, { Turn = Vector3.new(0, 80, 0), Waist = Vector3.new(-12, 0, 0), RightShoulder = Vector3.new(10, 0, 14), RightElbow = Vector3.new(30, 0, 0) }),
	Rule = STAND,
	Mist = with(STAND, { Neck = Vector3.new(4, 24, 0) }),
	Fog = with(STAND, { Neck = Vector3.new(4, 24, 0), RightShoulder = Vector3.new(40, 0, 8), RightElbow = Vector3.new(20, 0, 0) }),
	NotFog = with(STAND, { Waist = Vector3.new(-8, 0, 0), Neck = Vector3.new(12, 0, 0), LeftShoulder = Vector3.new(38, 0, -8), LeftElbow = Vector3.new(30, 0, 0), RightShoulder = Vector3.new(36, 0, 8), RightElbow = Vector3.new(34, 0, 0) }),
	Wall = BRACE,
	Hit = BRACE,
}

local WALK = KettleConfig.Walk
local walkLong = 0
for index = 2, #WALK do
	walkLong += (WALK[index] - WALK[index - 1]).Magnitude
end

-- Where she is after so many studs on her way to the bow, and which way she goes there.
local function wayToBow(gone: number): (Vector3, Vector3)
	for index = 2, #WALK do
		local from, to = WALK[index - 1], WALK[index]
		local long = (to - from).Magnitude
		if gone <= long or index == #WALK then
			return from:Lerp(to, math.clamp(gone / long, 0, 1)), to - from
		end
		gone -= long
	end
	return WALK[1], -Vector3.zAxis
end

local function stepJuno(now: Set, shot: string, dt: number, speaking: boolean, tense: number)
	local pose = POSES[shot] or LEAN
	-- She walks up to the bow while you melt. Should the scene go on before she is there, she is there.
	local goes = 0
	if shot == "Rule" or shot == "Mist" or shot == "Fog" then
		local left = walkLong - now.Walked
		goes = math.clamp(left / 2, 0, 1) * math.clamp(now.Walked / 3 + 0.25, 0, 1)
		now.Walked = math.min(now.Walked + KettleConfig.WalkSpeed * goes * dt, walkLong)
	elseif shot == "NotFog" or shot == "Wall" or shot == "Hit" then
		now.Walked = walkLong
	end
	local at, heading = wayToBow(now.Walked)
	if goes > 0.02 then
		pose = with(pose, { Turn = Vector3.new(0, math.deg(math.atan2(-heading.X, -heading.Z)), 0), Waist = Vector3.new(-3, 0, 0), Neck = Vector3.new(0, 38, 0), LeftShoulder = Vector3.zero, RightShoulder = Vector3.zero, LeftElbow = Vector3.new(22, 0, 0), RightElbow = Vector3.new(22, 0, 0), LeftHip = Vector3.zero, RightHip = Vector3.zero })
	end
	local quick = 1 - math.exp(-dt * 3.2)
	for name in pose do
		if not now.Pose[name] then
			now.Pose[name] = pose[name]
		end
	end
	for name, value in now.Pose do
		now.Pose[name] = value:Lerp(pose[name] or Vector3.zero, quick)
	end
	local stride = now.Walked * 1.15
	local t = now.Clock
	local breath = math.sin(t * 1.7)
	for name, joint in now.Joints do
		local turn = now.Pose[name] or Vector3.zero
		if name == "Waist" then
			turn += Vector3.new(breath * 1.1, math.sin(t * 0.5) * 2, 0)
		elseif name == "Neck" then
			local nod = if speaking then math.sin(t * 7.1) * 2.6 + math.sin(t * 4.3) * 2 else 0
			turn += Vector3.new(nod - breath * 0.8, math.noise(t * 0.4, 3) * 12, math.noise(t * 0.3, 8) * 5)
		elseif name == "LeftShoulder" or name == "RightShoulder" then
			local swing = math.sin(stride) * 20 * goes
			turn += Vector3.new(breath * 0.9 + (if speaking then math.sin(t * 2.3) * 1.6 else 0) + (if name == "LeftShoulder" then -swing else swing), 0, 0)
		elseif name == "LeftHip" or name == "RightHip" then
			turn += Vector3.new(math.sin(if name == "LeftHip" then stride else stride + math.pi) * 27 * goes, 0, 0)
		elseif name == "LeftKnee" or name == "RightKnee" then
			-- Bent while the leg swings forward.
			turn -= Vector3.new(math.max(math.cos(if name == "LeftKnee" then stride else stride + math.pi), 0) * 42 * goes + 4 * goes, 0, 0)
		end
		joint.Transform = CFrame.fromEulerAnglesYXZ(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
	end
	local turn = now.Pose.Turn
	local rootPart = now.Juno.PrimaryPart or now.Juno:FindFirstChild("HumanoidRootPart") :: BasePart
	for _, name in { "UpperTorso", "LowerTorso" } do
		local part = now.Juno:FindFirstChild(name) :: BasePart?
		if part and part.CanCollide then
			part.CanCollide = false -- (Roblox turns these two back on)
		end
	end
	rootPart.CFrame = ship * CFrame.new(at.X, at.Y + now.Lift + math.abs(math.cos(stride)) * 0.12 * goes, at.Z) * CFrame.Angles(0, math.rad(turn.Y), 0)
	local face = now.Face
	if face then
		local open = if speaking then math.clamp(math.abs(math.sin(t * 11)) * 0.32 + math.abs(math.sin(t * 6.7)) * 0.22, 0, 0.5) else 0
		face.JawDrop = lerp(face.JawDrop, math.max(open, tense * 0.35), 1 - math.exp(-dt * 24))
		local blink = if t % 3.7 < 0.13 then 1 else 0
		face.LeftEyeClosed, face.RightEyeClosed = blink, blink
		local smile = if shot == "Rule" or shot == "Wake" then 0.35 else 0 -- seen from the side at most
		face.LeftLipCornerPuller, face.RightLipCornerPuller = smile, smile
		face.LeftInnerBrowRaiser, face.RightInnerBrowRaiser = tense, tense
		face.LeftEyeUpperLidRaiser, face.RightEyeUpperLidRaiser = tense, tense
	end
end

-- The wave ----------------------------------------------------------------------------------------------------------------

-- A smooth line through the points of the profile: where it is at `s` (0 foot to 1 tip), and which way it goes there.
local function along(curl: number, s: number): (Vector2, Vector2)
	-- Through all three shapes in one bend, so the lip flies in a curve.
	local one, two, three = WAVE.Shapes[1], WAVE.Shapes[2], WAVE.Shapes[3]
	local i1, i2, i3 = (curl - 1) * (curl - 2) / 2, curl * (2 - curl), curl * (curl - 1) / 2
	local count = #one
	local x = math.clamp(s, 0, 0.9999) * (count - 1)
	local first = math.floor(x) + 1
	local u = x - math.floor(x)
	local function at(index: number): Vector2
		local i = math.clamp(index, 1, count)
		return Vector2.new(one[i][1] * i1 + two[i][1] * i2 + three[i][1] * i3, one[i][2] * i1 + two[i][2] * i2 + three[i][2] * i3)
	end
	local a, b, c, d = at(first - 1), at(first), at(first + 1), at(first + 2)
	local p = (b * 2 + (c - a) * u + (a * 2 - b * 5 + c * 4 - d) * u * u + (b * 3 - a - c * 3 + d) * u * u * u) * 0.5
	local v = ((c - a) + (a * 2 - b * 5 + c * 4 - d) * 2 * u + (b * 3 - a - c * 3 + d) * 3 * u * u) * 0.5
	return p, if v.Magnitude > 1e-4 then v.Unit else Vector2.yAxis
end

-- `distance`: from the ship to the wave. `height` in studs, `curl` 0 upright, 1 curling over, 2 down on the ship.
local function placeWave(now: Set, distance: number, height: number, curl: number)
	local ahead = -seaward
	local side = across
	local base = Vector3.new(ship.X, KettleConfig.Sea, ship.Z) + seaward * distance
	local function tall(column: number): number
		return height * (1 + 0.05 * math.noise(column * 5, now.Clock * 0.12) - 0.34 * (column * 2) ^ 4)
	end
	if now.Wave then
		now.Wave:Set(CFrame.fromMatrix(base, -side, Vector3.yAxis, ahead), now.Clock, function(s)
			return along(curl, s)
		end, function(x)
			return tall(x / WAVE.Width)
		end)
	end
	-- A dark body behind it, for what lies lower than its back.
	now.Back.Size = Vector3.new(height * 0.1, height * 0.62, WAVE.Width * 0.7)
	now.Back.CFrame = CFrame.fromMatrix(base - ahead * (height * 0.3) + Vector3.new(0, height * 0.3, 0), ahead, Vector3.yAxis)
	for index, pair in now.Spray do
		local column = (index - 0.5) / #now.Spray - 0.5
		local h = tall(column * WAVE.SprayWide / WAVE.Width)
		local point = along(curl, WAVE.Lip)
		local from = base + side * (column * WAVE.SprayWide)
		pair.Lip.WorldPosition = from + ahead * (point.X * h) + Vector3.new(0, point.Y * h, 0)
		pair.Foot.WorldPosition = from + ahead * (h * 0.45)
	end
end

-- Seconds from the end of a shot until the blow.
local AFTER = {}
do
	local left = 0
	local shots = StoryConfig.Scenes.C1.Shots
	local counting = false
	for index = #shots, 1, -1 do
		local id = shots[index].Id or ""
		counting = counting or id == "Hit"
		if counting then
			AFTER[id] = left
			left += shots[index].Seconds or 0
		end
		if id == "Fog" then
			break
		end
	end
end

-- The wave `left` seconds before the blow: one movement through all its shots.
local function bringWave(now: Set, left: number)
	local distance = WAVE.Near + WAVE.Speed * left - WAVE.Gains * left * left / 2
	local height = lerp(170, 272, ease(1 - (left - 2.6) / 8)) - 22 * math.clamp(1 - left / 2.6, 0, 1) ^ 2
	placeWave(now, distance, height, 2 * math.clamp(1 - left / WAVE.Curls, 0, 1) ^ WAVE.Falls)
end

local function hideWave(now: Set)
	if now.Wave then
		now.Wave:Hide(DEEP)
	end
	now.Back.CFrame = DEEP
end

local function setSpray(now: Set, on: boolean)
	for _, pair in now.Spray do
		for _, spot in { pair.Lip, pair.Foot } do
			for _, puff in spot:GetChildren() do
				if puff:IsA("ParticleEmitter") then
					puff.Enabled = on
				end
			end
		end
	end
end

-- Shots --------------------------------------------------------------------------------------------------------------------

local function once(now: Set, key: string, when: boolean, action: () -> ())
	if when and not now.Done[key] then
		now.Done[key] = true
		action()
	end
end

local function setMist(now: Set, on: boolean)
	for _, bank in now.Mist do
		bank.Enabled = on
	end
end

-- Lightning from where the spear struck, over the whole sky.
local function strike(now: Set, from: Vector3, look: Vector3)
	local right = look:Cross(Vector3.yAxis).Unit
	local up = right:Cross(look).Unit
	local arms = 9
	local steps = math.floor(#now.Bolts / arms)
	for arm = 1, arms do
		local angle = arm / arms * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local at = from
		for number = 1, steps do
			angle += random:NextNumber(-0.55, 0.55)
			local nextAt = at + (right * math.cos(angle) + up * math.sin(angle)) * random:NextNumber(55, 120) - look * 6
			local bolt = now.Bolts[(arm - 1) * steps + number]
			local thick = lerp(8, 1.6, number / steps)
			bolt.Size = Vector3.new(thick, thick, (nextAt - at).Magnitude + thick)
			bolt.CFrame = CFrame.lookAt((at + nextAt) / 2, nextAt)
			at = nextAt
		end
	end
end

local GIANTS = BeastConfig.Beasts[1].Frozen.Position:Lerp(BeastConfig.Beasts[2].Frozen.Position, 0.5)
local SKY_AT = Vector3.new(90, 400, 560) -- where the spear strikes

-- Getting up is work: a first push of `first` (of the whole way), a moment to gather yourself, and the rest.
local function pushes(x: number, first: number): number
	return first * ease(x / 0.42) + (1 - first) * ease((x - 0.48) / 0.52)
end

local function look(from: Vector3, at: Vector3, roll: number?): CFrame
	return CFrame.lookAt(from, at) * CFrame.Angles(0, 0, math.rad(roll or 0))
end

-- Where the camera will be when the player has it.
local function eyesOf(at: Vector3): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and (root.Position - ship.Position).Magnitude < 200 then
		-- As the camera script places it in first person: head high, half a stud back.
		local eyes = root.Position + Vector3.new(0, 1.5, 0)
		return eyes - (at - eyes).Unit * 0.5
	end
	return nil
end

-- Where your eyes are when you have found it: how far up, and aside.
local UP_AT, ASIDE = math.atan2(4.6, 19.51), math.atan2(0.6, 19.5)

-- On the way from one place to another, both seen from the ship, round the crate with the ice if it is in the way.
local function around(from: Vector3, to: Vector3, way: number): Vector3
	local flat = Vector3.new(1, 0, 1)
	local config = KettleConfig.Sample
	local path, off = (to - from) * flat, (config.Place - from) * flat
	local straight = from:Lerp(to, way)
	if path.Magnitude < 0.1 then
		return straight
	end
	local nearest = off:Dot(path) / path:Dot(path)
	if nearest <= 0.02 or nearest >= 0.98 then
		return straight
	end
	local gap = path * nearest - off
	local lacks = config.Clear - gap.Magnitude
	if lacks <= 0 then
		return straight
	end
	local side = if gap.Magnitude > 0.05 then gap.Unit else path.Unit:Cross(Vector3.yAxis)
	return straight + side * lacks * ease(if way < nearest then way / nearest else (1 - way) / (1 - nearest))
end

type Shot = (now: Set, into: number, way: number, lasts: number) -> (CFrame, number, number?, Color3?)
local SHOTS: { [string]: Shot } = {
	Heart = function(now)
		once(now, "sound", true, function()
			SoundController.Play("Heartbeat")
			AtmosphereController.SetStory(KettleConfig.Looks.Violet, 0)
		end)
		return CFrame.lookAt(GIANTS + Vector3.new(0, 7, -90), GIANTS), 60, 1, BLACK
	end,
	Giants = function(now, into, way)
		once(now, "sound", true, function()
			SoundController.Bed("DeepRumble", 1, 1)
			for _, sign in now.Signs do
				sign.Enabled = false
			end
		end)
		local from = GIANTS + Vector3.new(lerp(-10, 8, way), lerp(6, 10, way), lerp(-86, -66, way))
		return look(from, GIANTS + Vector3.new(0, 34, 0), lerp(-3, 2, way)), 68, 1 - ease(into / 0.8), BLACK
	end,
	Spear = function(now, into, way, lasts)
		once(now, "sound", true, function()
			SoundController.Play("SunCall")
		end)
		local start = Vector3.new(-120, 30, 130)
		local flown = (into / lasts) ^ 1.7
		local at = start:Lerp(SKY_AT, flown) + Vector3.new(0, math.sin(flown * math.pi) * 60, 0)
		local ahead = start:Lerp(SKY_AT, flown + 0.01) + Vector3.new(0, math.sin((flown + 0.01) * math.pi) * 60, 0)
		now.Spear.CFrame = CFrame.lookAt(at, ahead)
		now.Spear.Size = Vector3.new(lerp(3, 7, flown), lerp(3, 7, flown), lerp(60, 130, flown))
		return look(Vector3.new(-46, 16, 10), start:Lerp(at, 0.75) + Vector3.new(0, 20, 0), lerp(4, -3, way)), 70
	end,
	Strike = function(now, into)
		local from = Vector3.new(-46, 16, 10)
		once(now, "bolts", true, function()
			SoundController.Play("Snap")
			SoundController.Play("Crash")
			now.Spear.CFrame = AWAY
			strike(now, SKY_AT, (SKY_AT - from).Unit)
		end)
		local flash = math.clamp(1 - into / 0.16, 0, 1)
		local shake = Vector3.new(math.noise(into * 30, 1), math.noise(into * 30, 5), 0) * 6
		return look(from, SKY_AT + shake, 0), 74, if into < 0.16 then flash else 0, Color3.fromRGB(240, 226, 255)
	end,
	Black = function(now, into)
		once(now, "clear", true, function()
			for _, bolt in now.Bolts do
				bolt.CFrame = AWAY
			end
			SoundController.Stop("Heartbeat", 1.5)
			SoundController.Stop("DeepRumble", 1.5)
			AtmosphereController.SetStory(KettleConfig.Looks.Dawn, 0)
			now.Smoke.Enabled = true
		end)
		once(now, "sea", into > 1.6, function()
			SoundController.Bed("KettleBow", 1, 2.5)
			SoundController.Bed("SeaSwell", 1, 2.5)
			SoundController.Bed("SeaWind", 0.2, 3)
		end)
		return ship, 60, 1, BLACK
	end,
	Wake = function(now, into, _, lasts)
		once(now, "horn", true, function()
			SoundController.Play("EventStart")
		end)
		-- Slumped against the rail: two blinks at the sky. Your head comes up, she is straight across; you stand, and it is you.
		local open = math.clamp(math.max(ease(into / 0.6) * 0.6 * (1 - ease((into - 0.7) / 0.3)), ease((into - 1.5) / 0.9)), 0, 1)
		local rise, stand = pushes((into - 2.2) / 2.5, 0.35), pushes((into - lasts + 2.6) / 2.4, 0.4)
		local seat = ship * KettleConfig.Seat
		local hers = ship * (WALK[1] + Vector3.new(0, 4.6, 0))
		local ahead = CFrame.lookAt(seat, hers).Rotation
		local low_, up = CFrame.new(seat - Vector3.new(0, 0.9, 0)) * ahead * CFrame.Angles(math.rad(52), 0, math.rad(11)), CFrame.new(seat) * ahead
		local at = low_:Lerp(up, rise) * CFrame.Angles(math.sin(rise * math.pi) * -0.06, 0, 0)
		local eyes = eyesOf(hers)
		if eyes then
			at = at:Lerp(CFrame.lookAt(eyes, hers), stand) * CFrame.new(0.18 * math.sin(stand * math.pi), 0, 0) * CFrame.Angles(math.sin(stand * math.pi) * -0.11, 0, math.sin(stand * math.pi) * -0.05)
		end
		return at, ViewConfig.FieldOfView, 1 - open, BLACK -- the lens you keep: a change of it would feel like a push
	end,
	Rule = function(now, into)
		once(now, "haze", into > 1.5, function()
			AtmosphereController.SetStory(KettleConfig.Looks.Haze, 11)
			SoundController.Bed("SeaWind", 0.5, 10)
		end)
		return CFrame.identity, 0
	end,
	Mist = function(now, into)
		once(now, "fog", true, function()
			AtmosphereController.SetStory(KettleConfig.Looks.Fog, 7)
			SoundController.Bed("SeaWind", 1, 3)
			SoundController.Bed("DeepRumble", 0.8, 3)
			SoundController.Bed("SeaRumble", 0.5, 3)
			setMist(now, true)
		end)
		return CFrame.identity, 0
	end,
	Fog = function(now, into, _, lasts)
		once(now, "far", true, function()
			SoundController.Bed("SeaRumble", 1, 2, 1.06)
			SoundController.Bed("SeaWind", 0.7, 2) -- room for it
			SoundController.Bed("WaveRoar", 0.12, 4) -- far off, and nobody knows yet what it is
			SoundController.Bed("DeepRumble", 1, 3)
			SoundController.Bed("KettleBow", 0.3, 3)
		end)
		-- A sea breaks against the ship.
		once(now, "sea", into > 1.3, function()
			SoundController.Play("HullWave")
			now.Shake = 1.5
		end)
		-- It is on its way already, where the fog hides it.
		bringWave(now, lasts - into + AFTER.Fog)
		-- Your tool goes down before the scene takes the camera, so nothing vanishes then.
		once(now, "lower", into > lasts - 1, function()
			ViewmodelController.SetAway(true)
		end)
		return CFrame.identity, 0
	end,
	NotFog = function(now, into, _, lasts)
		once(now, "rumble", true, function()
			SoundController.Bed("SeaRumble", 0.8, 2)
			SoundController.Bed("WaveDeep", 0.6, 2.5)
			SoundController.Bed("WaveRoar", 0.4, lasts)
			SoundController.Bed("SeaWind", 0.5, 2) -- the wind drops: something stands before it
			SoundController.Bed("SeaSwell", 0.3, 2)
			setMist(now, true)
			AtmosphereController.SetStory(KettleConfig.Looks.Fog, 0)
		end)
		once(now, "loom", into > 0.5, function()
			setMist(now, false) -- the banks that drift in front; the air stays thick
			AtmosphereController.SetStory(KettleConfig.Looks.Loom, 2.6)
		end)
		-- It is there already, a darker patch in the fog.
		bringWave(now, lasts - into + AFTER.NotFog)
		-- From where you stand and look, in one slow movement: your head turns to the bow, you step forward, your eyes climb it.
		once(now, "from", true, function()
			local camera = workspace.CurrentCamera.CFrame
			now.From = if (camera.Position - ship.Position).Magnitude < 200 then ship:ToObjectSpace(camera) else look(KettleConfig.Lookout, KettleConfig.Lookout - Vector3.zAxis)
		end)
		local from = now.From :: CFrame
		local pitch, yaw = from:ToOrientation()
		local turn, climb = ease(into / (lasts * 0.8)), ease(into / lasts)
		local level = CFrame.fromOrientation(lerp(pitch, 0.02, turn) * (1 - climb) + UP_AT * climb, yaw + (ASIDE - yaw) * turn, 0)
		return ship * (CFrame.new(around(from.Position, KettleConfig.Lookout, climb)) * level), lerp(ViewConfig.FieldOfView, 70, climb)
	end,
	Wall = function(now, into, _, lasts)
		once(now, "wall", true, function()
			AtmosphereController.SetStory(KettleConfig.Looks.Wall, 3)
			SoundController.Bed("SeaRumble", 0.6, 2)
			SoundController.Bed("WaveDeep", 1, lasts, 1.2)
			SoundController.Bed("WaveRoar", 0.8, lasts, 1.15)
			SoundController.Bed("WaveFlood", 0.6, lasts)
			setSpray(now, true)
		end)
		bringWave(now, lasts - into + AFTER.Wall)
		-- Your head goes back to find its top, and your feet go back too.
		local up = ease(into / lasts)
		local eyes = KettleConfig.Lookout + Vector3.new(0, math.abs(math.sin(into * 5)) * 0.18 * up, up * 2.2)
		return ship * look(eyes, eyes + Vector3.new(-0.6, lerp(4.6, 10.5, up), -19.5), lerp(0, -5, up)), lerp(70, 76, up)
	end,
	Hit = function(now, into, _, lasts)
		once(now, "fall", into > 0.35, function()
			SoundController.Play("HullWave")
			SoundController.Bed("WaveDeep", 1.15, lasts - 0.6, 1.5)
			SoundController.Bed("WaveRoar", 1.1, lasts - 0.6, 1.5)
			SoundController.Bed("WaveFlood", 1, lasts - 0.6, 1.2)
			AtmosphereController.SetStory(KettleConfig.Looks.Over, lasts - 0.6)
			now.Shake = 1.2
		end)
		once(now, "breath", into > lasts - 0.38, function()
			for _, name in { "WaveRoar", "WaveDeep", "WaveFlood", "SeaRumble", "DeepRumble", "SeaWind", "SeaSwell" } do
				SoundController.Bed(name, 0.06, 0.34) -- it draws breath: the blow comes at the cut (Under)
			end
		end)
		-- It closes over the ship like a hand, and its lip comes down on you at the very end. The foot stays in front of the bow, so the deck is dry until the blow.
		bringWave(now, lasts - into)
		-- Down on your back, looking up.
		local fall = ease(into / 1.15)
		local up = ease(into / (lasts * 0.9))
		local eyes = (KettleConfig.Lookout + Vector3.new(0, 0, 2.2)):Lerp(KettleConfig.Fallen, fall)
		local lift = math.rad(lerp(28.3, 48, up))
		return ship * look(eyes, eyes + Vector3.new(-0.03, math.sin(lift), -math.cos(lift)) * 20, lerp(-5, 7, fall)), lerp(76, 88, up)
	end,
}

-- Under the sea, in a room far below: murky water all round, pale light from above, bubbles, and loose things from the deck.
local function buildUnder(now: Set): Under
	local config = KettleConfig.Under
	local weak = low()
	local room = Instance.new("Folder")
	room.Name = "Under"
	local half = config.Room / 2
	for _, way in { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis } do
		local wall = newBlock(room, "Wall", Vector3.new(config.Room + 8, config.Room + 8, 4), config.Water, Enum.Material.Neon)
		wall.CFrame = CFrame.lookAt(config.Place + way * half, config.Place, if way.Y == 0 then Vector3.yAxis else Vector3.zAxis)
	end
	local function emitter(part: BasePart, name: string): ParticleEmitter
		local puff = Instance.new("ParticleEmitter")
		puff.Name = name
		puff.Texture = config.Bubble
		puff.Color = ColorSequence.new(Color3.fromRGB(176, 222, 226))
		puff.LightInfluence = 0.4
		puff.Shape = Enum.ParticleEmitterShape.Sphere
		puff.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		puff.Rotation = NumberRange.new(0, 360)
		puff.Enabled = false
		puff.Parent = part
		return puff
	end
	local spot = newBlock(room, "Spot", Vector3.new(26, 20, 26), WHITE, Enum.Material.SmoothPlastic)
	spot.Transparency = 1
	spot.CFrame = CFrame.new(config.Place)
	local bubbles = emitter(spot, "Bubbles")
	bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.07, 0.05), NumberSequenceKeypoint.new(1, 0.13, 0.1) })
	bubbles.Transparency = fade(1, 0.1, 0.1, 1)
	bubbles.Lifetime = NumberRange.new(1, 2)
	bubbles.Speed = NumberRange.new(1, 5)
	bubbles.SpreadAngle = Vector2.new(180, 180)
	bubbles.Acceleration = Vector3.new(0, 9, 0)
	bubbles.Rate = if weak then 120 else 320
	-- A torrent of them, torn past you.
	local torrent = newBlock(room, "Torrent", Vector3.new(7, 7, 7), WHITE, Enum.Material.SmoothPlastic)
	torrent.Transparency = 1
	torrent.CFrame = CFrame.new(config.Place + Vector3.new(-3, -9, -6))
	local rush = emitter(torrent, "Rush")
	rush.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12, 0.08), NumberSequenceKeypoint.new(1, 0.34, 0.24) })
	rush.Transparency = fade(0.6, 0.15, 0.3, 1)
	rush.Lifetime = NumberRange.new(0.8, 1.5)
	rush.Speed = NumberRange.new(8, 22)
	rush.SpreadAngle = Vector2.new(28, 28)
	rush.Acceleration = Vector3.new(6, 12, 0)
	rush.Drag = 1
	rush.Rate = if weak then 90 else 260
	-- Silt and torn water.
	local murk = newSmoke(spot, "Murk")
	murk.Shape = Enum.ParticleEmitterShape.Box
	murk.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	murk.Color = ColorSequence.new(Color3.fromRGB(60, 128, 138), Color3.fromRGB(18, 60, 72))
	murk.LightInfluence = 0
	murk.LightEmission = 0.5
	murk.Size = fade(9, 14, 19)
	murk.Transparency = fade(1, 0.88, 0.92, 1)
	murk.ZOffset = -14 -- behind what floats about you
	murk.Lifetime = NumberRange.new(1.5, 3)
	murk.Speed = NumberRange.new(2, 7)
	murk.Rate = if weak then 5 else 10
	murk.Enabled = true
	-- The light of the day, far above.
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, half * 0.72, 0)
	top.Parent = spot
	local glow = newSmoke(top, "Glow")
	glow.Color = ColorSequence.new(Color3.fromRGB(120, 196, 200))
	glow.LightEmission, glow.LightInfluence = 1, 0 -- it only adds light
	glow.Size = fade(44, 56, 48)
	glow.Transparency = fade(1, 0.8, 0.8, 1)
	glow.Lifetime = NumberRange.new(1.5, 2.5)
	glow.Speed = NumberRange.new(2, 8)
	glow.SpreadAngle = Vector2.new(180, 180)
	glow.Rate = 6
	glow.Enabled = true

	local things: { [string]: Model } = {}
	local sea = workspace:FindFirstChild(KettleConfig.Place)
	local lanterns = sea and sea:FindFirstChild("Lanterns")
	local sources: { [string]: Instance? } = {
		Crate = sea and sea:FindFirstChild("Crate"), Drum = sea and sea:FindFirstChild("Drum"), Rope = sea and sea:FindFirstChild("Rope"),
		Lantern = lanterns and lanterns:FindFirstChild("Lantern"),
		Ice = ReplicatedStorage:FindFirstChild(KettleConfig.Folder) and ReplicatedStorage[KettleConfig.Folder]:FindFirstChild("Iceberg"),
	}
	local lamp: PointLight? = nil
	for name, source in sources do
		if not source or not source:IsA("Model") then
			continue -- not streamed in: the sea is emptier then
		end
		for number = 1, if name == "Lantern" then 1 else 2 do
			local copy = source:Clone()
			for _, part in copy:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					clean(part)
				elseif part:IsA("ParticleEmitter") or part:IsA("Light") or part:IsA("Fire") then
					part:Destroy() -- the flame is out
				end
			end
			if name == "Ice" then
				copy:ScaleTo(copy:GetScale() * 4 / math.max(copy:GetExtentsSize().X, 1))
			end
			copy:PivotTo(AWAY)
			copy.Parent = room
			if name == "Lantern" then
				local light = Instance.new("PointLight")
				light.Color, light.Range, light.Brightness = KettleConfig.LampColor, 14, 1.6
				light.Parent = copy:FindFirstChildWhichIsA("BasePart", true)
				lamp = light
			end
			things[name .. number] = copy
		end
	end
	room.Parent = now.Folder
	return { Things = things, Bubbles = bubbles, Rush = rush, Spot = spot, Lantern = lamp }
end

SHOTS.Under = function(now, into, _, lasts)
	local config = KettleConfig.Under
	once(now, "sink", true, function()
		hideWave(now)
		setSpray(now, false)
		for _, name in { "KettleBow", "SeaSwell", "SeaWind", "DeepRumble", "SeaRumble", "WaveDeep", "WaveRoar", "WaveFlood" } do
			SoundController.Stop(name, 0.08)
		end
		for _, name in { "BlowBoom", "BlowCrack", "BlowBlast", "WaveHit" } do
			SoundController.Play(name)
		end
		SoundController.Bed("Underwater", 1, 2.5)
		SoundController.Play("Heartbeat")
		AtmosphereController.SetStory(KettleConfig.Looks.Under, 0)
		now.Under = buildUnder(now)
		workspace:SetAttribute("UnderTheSea", true)
	end)
	local under = now.Under :: Under
	local shown, number = nil, 0
	for index, glimpse in config.Glimpses do
		if into >= glimpse.From - 0.5 and into < glimpse.Until then
			shown, number = glimpse, index
		end
	end
	once(now, "fade", into > lasts - 1.4, function()
		SoundController.Bed("Underwater", 0, 1.3)
		SoundController.Stop("Heartbeat", 1.2)
	end)
	if not shown then
		under.Bubbles.Enabled, under.Rush.Enabled = false, false
		return CFrame.new(config.Place), 70, 1, BLACK
	end
	-- The water is full of bubbles before the picture comes.
	once(now, "bubbles" .. number, true, function()
		under.Bubbles:Clear()
		under.Rush:Clear()
		under.Bubbles.Enabled, under.Rush.Enabled = true, true
		under.Rush.TimeScale = 0.5 + 0.5 * shown.Rush
	end)
	once(now, "burst" .. number, into > shown.From - 0.1, function()
		SoundController.Play("UnderBurst")
	end)
	local part = math.clamp((into - shown.From) / (shown.Until - shown.From), -0.4, 1)
	local function turned(way: number, roll: number): CFrame
		return CFrame.new(config.Place) * CFrame.fromOrientation(math.rad(lerp(shown.Pitch[1], shown.Pitch[2], way)), math.rad(lerp(shown.Yaw[1], shown.Yaw[2], way)), math.rad(roll))
	end
	local still = GuiService.ReducedMotionEnabled
	-- The whirl carries everything round you.
	local seen = turned(0.5, if still then 0 else shown.Swirl * (part - 0.5))
	local placed: { [string]: CFrame } = {}
	for index, thing in shown.Things do
		local t = now.Clock
		local drift = Vector3.new(math.noise(t * 1.3, index), math.noise(t * 1.1, index, 4), math.noise(t * 1.2, index, 8)) * 1.6
		local spin = thing.Spin * math.rad(part * (shown.Until - shown.From)) + Vector3.new(index, index * 2, index * 3)
		placed[thing.Name .. (if placed[thing.Name .. 1] then 2 else 1)] = seen * CFrame.new(thing.From:Lerp(thing.To, part) + drift) * CFrame.Angles(spin.X, spin.Y, spin.Z)
	end
	for name, model in under.Things do
		model:PivotTo(placed[name] or AWAY)
	end
	if under.Lantern then
		under.Lantern.Brightness = 1.6 * math.max(1 - 0.5 * part + math.noise(now.Clock * 9, 3) * 0.8, 0)
	end
	-- Thrown about: you never get hold of anything.
	local t = now.Clock
	local toss, throw = if still then 0 else config.Toss, if still then 0 else config.Throw
	local flung = Vector3.new(math.noise(t * 2.6, 41), math.noise(t * 2.4, 45), math.noise(t * 2.1, 49)) * throw * 2
	local eyes = turned(part, if still then shown.Roll[2] * 0.3 else lerp(shown.Roll[1], shown.Roll[2], part)) * CFrame.new(flung) * CFrame.Angles(math.noise(t * 3.4, 3) * toss, math.noise(t * 3.1, 7) * toss, math.noise(t * 2.8, 11) * toss)
	if shown.Hand then
		local hand = now.Hand or HandRig.new(now.Folder)
		now.Hand = hand
		if hand then
			-- It reaches for the light, and slips back.
			local reach = math.sin(math.clamp(part, 0, 1) * math.pi * 0.8)
			local place = Vector3.new(0.9 + math.noise(t * 3, 21) * 0.5, lerp(-1.3, 0.25, reach) + math.noise(t * 3.4, 25) * 0.4, -2)
			hand:Reach(eyes * CFrame.new(place) * CFrame.Angles(math.rad(-30 + math.noise(t * 3, 31) * 40), math.rad(-14), math.rad(195 + math.noise(t * 3, 35) * 30)), eyes * Vector3.new(1.7, -3.6, -0.9), eyes:VectorToWorldSpace(Vector3.new(0.4, -0.3, 1)))
		end
	end
	return eyes, 84, if into < shown.From then 1 else lerp(shown.Dim[1], shown.Dim[2], math.max(part, 0) ^ 2), BLACK
end

-- Your hand, held up against it. `into`: seconds since it began to rise. Made when it is needed: it wears what you wear then.
local function holdHand(now: Set, eyes: CFrame, into: number)
	if into < 0 then
		return
	end
	local hand = now.Hand or HandRig.new(now.Folder)
	now.Hand = hand
	if not hand then
		return
	end
	local config = KettleConfig.Shield
	local way = 1 - (1 - math.clamp(into / config.Raise, 0, 1)) ^ 3
	local t = now.Clock
	local shiver = Vector3.new(math.noise(t * 11, 1), math.noise(t * 12, 2), 0) * 0.05
	local place = config.From:Lerp(config.To, way) + shiver + Vector3.new(0, 0, 0.18 * ease((into - config.Raise) / 0.7))
	-- The palm to the wave, the fingers up and a little to the side.
	hand:Reach(eyes * CFrame.new(place) * CFrame.Angles(math.rad(lerp(-50, -8, way)), math.rad(-14), math.rad(180 + 20)), eyes * config.Shoulder, eyes:VectorToWorldSpace(Vector3.new(0.2, -0.3, 1)))
end

-- The ice sample --------------------------------------------------------------------------------------------------------------------

-- The middle of a cell, in world space.
local function placeOf(cell: Vector3): Vector3
	local config = KettleConfig.Sample
	local small = config.Edge / config.Cells
	return ship * (config.Place + Vector3.new((cell.X + 0.5) * small - config.Edge / 2, (cell.Y + 0.5) * small, (cell.Z + 0.5) * small - config.Edge / 2))
end

-- A hit of the player's tool warms the cells round the first one in its way. Until Juno asks, they only crack.
local function hitIce(_: BasePart, point: Vector3)
	local now = set
	if not now or now.Cube.Count == 0 then
		return
	end
	now.Hits += 1
	local config, cube = KettleConfig.Sample, now.Cube
	local small = config.Edge / config.Cells
	local way = (point - workspace.CurrentCamera.CFrame.Position).Unit
	local struck: Vector3? = nil
	local near = math.huge
	local beside: Vector3?, least = nil, math.huge -- if the flame goes through a hole: what is nearest to it
	for cell in cube.Cells do
		local off = placeOf(cell) - point
		local deep = off:Dot(way)
		local aside = (off - way * deep).Magnitude
		if aside < small * 0.9 and deep < near then
			struck, near = cell, deep
		end
		if aside < least then
			beside, least = cell, aside
		end
	end
	struck = struck or beside
	if not struck then
		return
	end
	local broke, last = 0, placeOf(struck)
	local lowest, highest = Vector3.one * math.huge, -Vector3.one * math.huge
	for cell, left in cube.Cells do
		local away = (cell - struck).Magnitude
		if away <= config.Radius then
			left -= 1 - 0.55 * away / config.Radius
			if now.Shot == "Deck" then
				left = math.max(left, 1)
			end
			cube.Cells[cell] = if left > 0 then left else nil
			if left <= 0 then
				broke += 1
				last = placeOf(cell)
			end
			if cube.Mesh then
				cube.Mesh:Set(cell.X, cell.Y + 1, cell.Z, if left <= 0 then 0 else math.clamp(math.ceil((1 - left / config.CellHits) * MeltConfig.CrackSteps + 0.01), 1, MeltConfig.CrackSteps))
			end
		end
		if left > 0 then
			lowest, highest = lowest:Min(cell), highest:Max(cell)
		end
	end
	if broke == 0 then
		return
	end
	cube.Count -= broke
	local share = cube.Count / cube.Most
	if share <= config.Rest then
		IceBreakController.Shatter((placeOf(lowest) + placeOf(highest)) / 2, 10)
		SoundController.Play("Snap", last)
		cube.Count = 0
		cube.Box:Destroy()
		if cube.Mesh then
			for cell in cube.Cells do
				cube.Mesh:Set(cell.X, cell.Y + 1, cell.Z, 0)
			end
		elseif cube.Block then
			cube.Block:Destroy()
		end
		return
	end
	if random:NextNumber() < 0.4 then
		IceBreakController.Shatter(last, 2)
	end
	local a, b = placeOf(lowest), placeOf(highest)
	cube.Box.Size = (b - a) + Vector3.one * small
	cube.Box.CFrame = CFrame.new((a + b) / 2)
	cube.Light.Brightness = 1.5 * share
	if cube.Block then
		cube.Block.Size = Vector3.one * config.Edge * share ^ (1 / 3)
		cube.Block.Position = ship * (config.Place + Vector3.new(0, cube.Block.Size.Y / 2, 0))
	end
end

-- Public ----------------------------------------------------------------------------------------------------------------------

function KettleStage.Open()
	KettleStage.Close()
	local new = build()
	set = new
	ToolController.SetLesson(new.Sample, hitIce)
	task.spawn(buildMesh, new.Cube)
end

-- What CutscenePlayer loads, and looks at behind the black, before the scene: the deck and the sea all round.
function KettleStage.Warm(): ({ Instance }, { CFrame })
	local now = set :: Set
	now.Folder.Parent = workspace
	local eyes = ship * KettleConfig.Seat
	local views = {}
	for _, way in { Vector3.new(-1, -0.1, 0), Vector3.new(0, 0, -1), Vector3.new(-0.3, 0.15, 1), Vector3.new(1, 0, -0.3) } do
		table.insert(views, CFrame.lookAlong(eyes, way))
	end
	local things: { Instance } = { now.Folder }
	local sea = workspace:FindFirstChild(KettleConfig.Place)
	if sea then
		table.insert(things, sea)
	end
	return things, views
end

-- Melting: you have begun with the ice. Melted: it is gone.
function KettleStage.IsReady(what: string): boolean
	local now = set
	return now == nil or (if what == "Melting" then now.Hits > 3 else now.Cube.Count == 0)
end

function KettleStage.Step(shot: string, into: number, lasts: number, dt: number, speaker: string?): View
	local now = set :: Set
	if not now.Folder.Parent then
		now.Folder.Parent = workspace -- the screen is black by now
	end
	now.Clock += dt
	if now.Shot ~= shot then
		now.Shot = shot
		now.Done = {}
	end
	now.Storm += ((KettleConfig.Storm[shot] or 0) - now.Storm) * (1 - math.exp(-dt * 0.9))
	local rough = now.Storm
	for index, lamp in now.Lamps do
		lamp.Light.Brightness = lamp.Bright * math.max(1 + math.noise(now.Clock * (2.3 + 5 * rough), index * 7) * (0.3 + 0.9 * rough) - 0.25 * rough, 0.1) -- flames
	end
	stepJuno(now, shot, dt, speaker == "Juno", if shot == "Mist" or shot == "Fog" then 0.4 elseif shot == "NotFog" then 0.6 elseif shot == "Wall" or shot == "Hit" then 1 else 0)
	if now.Cube.Mesh then
		now.Cube.Mesh:Update(0.004)
	end
	local way = ease(into / lasts)
	local picture = SHOTS[shot]
	local free = FREE[shot] == true
	local at, lens, cover, color = if free then CFrame.identity else ship, 60, if free then 0 else 1, BLACK
	if picture then
		local shownCover: number?, shownColor: Color3? = nil, nil
		at, lens, shownCover, shownColor = picture(now, into, way, lasts)
		cover, color = shownCover or 0, shownColor or BLACK
	end
	-- Held by hand, and shaken by what comes.
	now.Shake = math.max(now.Shake - dt * 0.7, 0)
	local still = GuiService.ReducedMotionEnabled
	local t, hard = now.Clock, if still then 0 else math.max(now.Shake, rough * (0.75 + 0.35 * math.noise(now.Clock * 0.9, 12)))
	local swell = if still then 0 else math.sin(t / KettleConfig.Swell.RollSeconds * math.pi * 2) * math.rad(KettleConfig.Swell.Roll) * (1 + 2 * rough)
	if free then
		now.Head:Reset()
		-- The player has the camera: it rolls with the sea, and trembles when it gets rough.
		return { CFrame = CFrame.Angles(math.noise(t * 9, 2) * 0.03 * hard, math.noise(t * 8, 6) * 0.024 * hard, swell + math.noise(t * 7, 4) * 0.026 * hard), Lens = 0, Cover = cover, CoverColor = color }
	end
	-- Your own body is not in the picture.
	local character = Players.LocalPlayer.Character
	for _, part in if character then character:GetDescendants() else {} do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
		end
	end
	-- It calms down before the camera is yours (Wake), so nothing stops dead.
	local calm = if shot == "Wake" then 1 - ease((into - lasts + 2) / 1.9) else 1
	local sway = CFrame.Angles(0, 0, if OUTSIDE[shot] then 0 else swell) * CFrame.Angles(math.noise(t * 0.4, 1) * 0.012 * calm + math.noise(t * 9, 2) * 0.018 * hard, math.noise(t * 0.35, 5) * 0.014 * calm + math.noise(t * 8, 6) * 0.018 * hard, math.noise(t * 0.3, 9) * 0.006 * calm + math.noise(t * 7, 4) * 0.012 * hard)
	if shot ~= "Under" and shot ~= "Strike" and picture then
		at = now.Head:Step(at, dt, calm) -- thrown about, it has no will of its own
	end
	if shot == "Hit" then
		holdHand(now, at * sway, into - lasts + KettleConfig.Shield.Before)
	end
	return { CFrame = at * sway, Lens = lens, Cover = cover, CoverColor = color }
end

function KettleStage.Close()
	local now = set
	if not now then
		return
	end
	set = nil
	workspace:SetAttribute("UnderTheSea", nil)
	ToolController.SetLesson(nil)
	ViewmodelController.SetAway(false)
	now.Folder:Destroy()
	for _, sign in now.Signs do
		sign.Enabled = true
	end
	for _, name in { "Heartbeat", "KettleBow", "SeaSwell", "SeaWind", "DeepRumble", "SeaRumble", "WaveDeep", "WaveRoar", "WaveFlood", "Underwater", "BlowBoom" } do
		SoundController.Stop(name, 0.8)
	end
	AtmosphereController.SetStory(nil, 0)
end

return KettleStage
