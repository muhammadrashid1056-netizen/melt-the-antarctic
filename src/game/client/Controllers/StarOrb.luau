--!strict
-- StarOrb: the Star Heart as you see it, in a hand, in flight and when it bursts: a glowing heart in a swirl of dark, glossy
-- goo with a glowing inside, and short tendrils that curl off it.
-- Its pieces are meshes made for it (WeaponModels.OrbShell, OrbStrands, OrbTendril), painted once per form (OrbPaint). A tendril
-- bends: its eight bones are laid along a curve every frame. All of it is solid, because the clear ice is drawn over everything
-- see-through; faint dark smoke is added on top.
-- A helper module, only looks. Low Performance: one layer and two tendrils, no glints, no smoke, no lightning.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)
local BoltEffects = require(script.Parent.BoltEffects)

local StarOrb = {}
StarOrb.__index = StarOrb

type Look = WeaponLookConfig.Form
local BLACK = Color3.new(0, 0, 0)
local UNPAINTED = Color3.fromRGB(16, 14, 34) -- seen only until the paint has loaded
local TAU = math.pi * 2
local BONES = 8
-- The aura of the strongest form: two drawn rings of wisps that turn against each other behind it.
local AURAS = { "rbxassetid://120360365405571", "rbxassetid://80267089873969" }
local AURA_FORM = 4
local AURA_SIZE = 3 -- times the orb
local SMOKE = "rbxassetid://10034873151" -- the picture book of the steam

-- A tendril on the orb; sizes as a share of the orb. Span: how far it runs round it (radians). Lift: how far it stands off.
-- Curl: above 2 it bends back in like a hook, below that its tip flicks outward. Wide: at its thickest.
type Curl = { Span: number, Lift: number, Curl: number, Wide: number, Tilt: number, Form: number }
local CURLS: { Curl } = {
	{ Span = 1.15, Lift = 0.27, Curl = 2.6, Wide = 0.27, Tilt = 0.25, Form = 1 },
	{ Span = 0.95, Lift = 0.24, Curl = 1.3, Wide = 0.23, Tilt = -0.35, Form = 1 },
	{ Span = 1.25, Lift = 0.22, Curl = 2.9, Wide = 0.21, Tilt = 0.5, Form = 1 },
	{ Span = 0.85, Lift = 0.29, Curl = 1.5, Wide = 0.25, Tilt = -0.15, Form = 1 },
	{ Span = 1.05, Lift = 0.3, Curl = 2.5, Wide = 0.22, Tilt = -0.5, Form = 2 },
	{ Span = 1.0, Lift = 0.34, Curl = 1.4, Wide = 0.24, Tilt = 0.4, Form = 4 },
}

type Piece = { Part: BasePart, Mesh: Vector3, Offset: Vector3, Shown: number }
type Tendril = { Part: BasePart, Mesh: Vector3, Bones: { Bone }, Shown: number }

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function setPlain(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Name = "OrbPart"
end

local function newBall(color: Color3): Part
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.Neon
	ball.Color = color
	setPlain(ball)
	return ball
end

local function getSource(name: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	return folder and folder:FindFirstChild(name)
end

local function newMesh(name: string, form: number): BasePart
	local source = getSource(name)
	local part: BasePart
	if source and source:IsA("MeshPart") then
		part = source:Clone()
		local paints = getSource("OrbPaint")
		local paint = paints and paints:FindFirstChild("Form" .. form)
		if paint then
			paint:Clone().Parent = part
		end
	else
		part = Instance.new("Part")
		part.Transparency = 1
	end
	part.Color = UNPAINTED
	setPlain(part)
	return part
end

local function newPiece(name: string, form: number): Piece
	local part = newMesh(name, form)
	return { Part = part, Mesh = part.Size, Offset = part.PivotOffset.Position, Shown = 1 }
end

local function newTendril(form: number): Tendril
	local part = newMesh("OrbTendril", form)
	local bones = {}
	for index = 1, BONES do
		local bone = part:FindFirstChild("B" .. index)
		if bone and bone:IsA("Bone") then
			bones[index] = bone
		end
	end
	return { Part = part, Mesh = part.Size, Bones = bones, Shown = 1 }
end

-- Resizing costs more than moving, so small changes wait.
local function setPiece(piece: Piece, frame: CFrame, size: number)
	if math.abs(piece.Shown - size) > size * 0.02 then
		piece.Shown = size
		piece.Part.Size = piece.Mesh * size
	end
	-- The mesh is not quite centred; its pivot is the orb's middle.
	piece.Part.CFrame = frame * CFrame.new(-piece.Offset * size)
end

-- Lays a tendril along eight `places`, seen from `middle`. `wide`: studs. `twist`: radians at the root and at the tip; below 0
-- you see its dark back, above 0 the glowing inside.
local places: { Vector3 } = table.create(BONES, Vector3.zero)
local function layTendril(tendril: Tendril, middle: Vector3, axis: Vector3, wide: number, rootTwist: number, tipTwist: number)
	if #tendril.Bones < BONES then
		return
	end
	local scale = math.max(wide / 0.72, 0.01)
	if math.abs(tendril.Shown - scale) > scale * 0.05 then
		tendril.Shown = scale
		tendril.Part.Size = Vector3.new(tendril.Mesh.X * scale, tendril.Mesh.Y, tendril.Mesh.Z * scale)
	end
	tendril.Part.CFrame = CFrame.new(middle)
	for index = 1, BONES do
		local here = places[index]
		local along = places[math.min(index + 1, BONES)] - places[math.max(index - 1, 1)]
		along = if along.Magnitude > 1e-4 then along.Unit else Vector3.yAxis
		local side = -axis - along * along:Dot(-axis)
		side = if side.Magnitude > 1e-3 then side.Unit else along:Cross(Vector3.xAxis).Unit
		local share = (index - 1) / (BONES - 1)
		local turn = rootTwist + (tipTwist - rootTwist) * share ^ 1.5
		tendril.Bones[index].CFrame = CFrame.fromMatrix(here - middle, side, along, side:Cross(along)) * CFrame.Angles(0, turn, 0)
	end
end

type Aura = { Gui: BillboardGui, Rings: { ImageLabel } }
local function newAura(count: number): Aura
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.Brightness = 1.7
	gui.AlwaysOnTop = false
	gui.MaxDistance = 400
	local rings = {}
	for index = 1, count do
		local ring = Instance.new("ImageLabel")
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(1, 1)
		ring.Image = AURAS[index]
		ring.ZIndex = 3 - index
		ring.Parent = gui
		rings[index] = ring
	end
	return { Gui = gui, Rings = rings }
end

local function newSmoke(look: Look): ParticleEmitter
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	smoke.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	smoke.Color = ColorSequence.new(look.Tail:Lerp(look.Color, 0.2), look.Tail)
	smoke.LightEmission = 0
	smoke.LightInfluence = 0
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.7), NumberSequenceKeypoint.new(1, 1) })
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(60, 150)
	smoke.SpreadAngle = Vector2.new(180, 180)
	return smoke
end

local function build(look: Look, form: number, simple: boolean?)
	local low = simple == true or isLow()
	local glows = {
		newBall(BLACK:Lerp(look.Core, 0.58)),
		newBall(BLACK:Lerp(look.Color:Lerp(look.Core, 0.55), 0.56)),
		newBall(BLACK:Lerp(look.Color:Lerp(look.Core, 0.15), 0.5)),
	}
	local shell = newPiece("OrbShell", form)
	local strands = if low then nil else newPiece("OrbStrands", form)
	local tendrils: { Tendril } = {}
	for index, curl in CURLS do
		if form >= curl.Form and not (low and index > 2) then
			tendrils[index] = newTendril(form)
		end
	end
	-- Glints that run round it.
	local glints: { BasePart } = {}
	for index = 1, if low then 0 else 3 + math.floor(form / 2) do
		local glint = newBall(BLACK:Lerp(look.Color:Lerp(look.Core, 0.3), 0.6))
		glint.Shape = Enum.PartType.Block
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = glint
		glints[index] = glint
	end
	local smoke = if low then nil else newSmoke(look)
	if smoke then
		smoke.Lifetime = NumberRange.new(0.5, 0.9)
		smoke.Rate = 5
		smoke.Speed = NumberRange.new(0.1, 0.5)
		smoke.Parent = glows[1]
	end
	local aura = if form >= AURA_FORM then newAura(if low then 1 else 2) else nil
	if aura then
		aura.Gui.Parent = glows[1]
	end
	local parts: { BasePart } = { shell.Part }
	if strands then
		table.insert(parts, strands.Part)
	end
	for _, ball in glows do
		table.insert(parts, ball)
	end
	for _, tendril in tendrils do
		table.insert(parts, tendril.Part)
	end
	for _, glint in glints do
		table.insert(parts, glint)
	end
	return setmetatable({
		_glows = glows,
		_shell = shell,
		_strands = strands,
		_tendrils = tendrils,
		_glints = glints,
		_parts = parts,
		_smoke = smoke,
		_smokeSize = 0,
		_aura = aura,
		_auraSize = 0,
		_look = look,
		_low = low,
		_on = false,
		_spin = math.random() * 20,
		_last = os.clock(),
		_arcAt = 0,
		_chargedAt = nil :: number?,
	}, StarOrb)
end

export type StarOrb = typeof(build(nil :: any, 1))

-- `simple`: with few parts, for the hands of other players.
function StarOrb.new(look: Look, form: number, simple: boolean?): StarOrb
	return build(look, form, simple)
end

function StarOrb.GetCore(self: StarOrb): BasePart
	return self._glows[1]
end

function StarOrb.SetOn(self: StarOrb, on: boolean)
	if self._on == on then
		return
	end
	self._on = on
	for _, part in self._parts do
		part.Parent = if on then workspace.Terrain else nil
	end
end

-- `flow`: where the tendrils are blown, in studs. `gather`: 0 to 1, how far it has drawn together. `charge`: 0 to 1; at 1 it
-- is charged.
export type Pose = { Flow: Vector3, Gather: number, Charge: number }

-- Call it every frame. `size`: studs across, without the tendrils.
function StarOrb.Set(self: StarOrb, at: Vector3, size: number, pose: Pose)
	local now = os.clock()
	local dt = math.min(now - self._last, 0.1)
	self._last = now
	local gather, charge, flow = pose.Gather, pose.Charge, pose.Flow
	local charged = charge >= 1
	if charged and not self._chargedAt then
		self._chargedAt = now
	elseif not charged then
		self._chargedAt = nil
	end
	-- The moment it is charged: it clenches, then swells past its new size.
	local since = if self._chargedAt then now - self._chargedAt else 10
	local jolt = if since < 0.7 then math.exp(-since * 6) * math.cos(since * 17) else 0
	size *= (1 + 0.08 * charge + (if charged then 0.12 * math.min(since / 0.15, 1) else 0)) * (1 - 0.25 * jolt)
	self._spin += dt * (1 + gather * 7 + charge * 1.6 + (if charged then 0.6 else 0))
	local spin = self._spin
	local camera = workspace.CurrentCamera.CFrame
	local toEye = camera.Position - at
	toEye = if toEye.Magnitude > 0.05 then toEye.Unit else Vector3.zAxis
	local rest = CFrame.lookAlong(Vector3.zero, -toEye, camera.UpVector)

	-- The heart beats softly.
	local beat = 1 + 0.05 * math.sin(now * 2.6) + 0.02 * math.sin(now * 7.1) + (if charged then 0.12 + 0.05 * math.sin(now * 19) else 0)
	local heart = size * 0.3 * beat * (1 + gather * 0.35)
	for index, ball in self._glows do
		ball.Size = Vector3.one * heart * (1 + (index - 1) * (0.15 + 0.02 * math.sin(now * 3.1 + index)))
		ball.Position = at - toEye * heart * 0.5 * (index - 1)
	end

	-- The swirl opens towards you; its two layers turn at their own speed.
	local tight = size * (1 - gather * 0.3)
	setPiece(self._shell, rest * CFrame.Angles(0.2 * math.sin(now * 0.7), 0.24 * math.cos(now * 0.55), -spin * 0.9) + at, tight)
	if self._strands then
		setPiece(self._strands, rest * CFrame.Angles(0.35 * math.cos(now * 0.6), 0.3 * math.sin(now * 0.8), -spin * 1.35) + at, tight)
	end

	for index, tendril in self._tendrils do
		local curl = CURLS[index]
		local plane = rest * CFrame.Angles(curl.Tilt, curl.Tilt * math.cos(index * 2.1 + now * 0.4), -spin * 0.9 + index * 2.4)
		-- It reaches out and is drawn in again, slowly.
		local reach = (0.85 + 0.3 * math.sin(now * 1.5 + index * 2.2)) * (1 - gather * 0.85) * (1 + 0.25 * charge)
		for bone = 1, BONES do
			local share = (bone - 1) / (BONES - 1)
			local turn = share * curl.Span * (0.85 + 0.15 * reach) + 0.14 * math.sin(now * 2.9 - share * 4 + index) * share
			local out = 0.41 * (1 - gather * 0.3) + curl.Lift * reach * math.sin(share * curl.Curl)
			local lean = 0.16 + 0.1 * math.sin(now * 2.2 - share * 3.5 + index * 1.7) * share
			places[bone] = at + plane * Vector3.new(math.cos(turn) * out, math.sin(turn) * out, lean) * size + flow * share ^ 1.6 * 0.6
		end
		layTendril(tendril, at, toEye, size * curl.Wide * (1 - gather * 0.4), -1.1, if curl.Curl > 2 then 0.9 else -0.2)
	end

	for index, glint in self._glints do
		-- They run close behind each other, on two rings.
		local turn = -spin * (1.5 + index % 2 * 0.5) + index * 0.42 + index % 2 * 2.6
		local ring = rest * CFrame.Angles(if index % 2 == 0 then 0.5 else -0.4, 0.3, 0)
		local out = size * (0.62 + 0.05 * math.sin(now * 2 + index)) * (1 - gather * 0.7)
		local along = ring * Vector3.new(math.sin(turn), -math.cos(turn), 0)
		local bright = 0.6 + 0.4 * math.sin(now * 3 + index * 1.9)
		glint.Size = Vector3.new(0.022, 0.022, 0.09) * size * bright
		glint.CFrame = CFrame.lookAlong(at + ring * Vector3.new(math.cos(turn) * out, math.sin(turn) * out, 0) + flow * 0.2, along)
	end

	local aura = self._aura
	if aura then
		-- It flares up while it is charged and is drawn in before the burst.
		local wide = size * AURA_SIZE * (1 + 0.15 * charge) * (1 - gather * 0.6)
		if math.abs(self._auraSize - wide) > wide * 0.02 then
			self._auraSize = wide
			aura.Gui.Size = UDim2.fromScale(wide, wide)
			aura.Gui.StudsOffset = Vector3.new(0, 0, -size * 0.55)
		end
		for index, ring in aura.Rings do
			local way = if index == 1 then 1 else -1
			ring.Rotation = math.deg(spin * (if index == 1 then 0.5 else 0.33)) * way % 360
			local breath = 0.94 + 0.06 * math.sin(now * 2.1 + index * 2.4)
			ring.Size = UDim2.fromScale(breath, breath)
			ring.ImageTransparency = (if index == 1 then 0.05 else 0.25) + 0.05 * math.sin(now * 2.7 + index * 1.8)
		end
	end

	local smoke = self._smoke
	if smoke then
		if math.abs(self._smokeSize - size) > size * 0.2 then
			self._smokeSize = size
			smoke.Size = NumberSequence.new(size * 0.35, size * 0.8)
		end
		smoke.Acceleration = flow * 2 + Vector3.new(0, size * 0.4, 0)
	end

	if charged and not self._low and now >= self._arcAt then
		self._arcAt = now + 0.16 + math.random() * 0.2
		local turn = math.random() * TAU
		local reach = turn + 0.9 + math.random() * 0.8
		local function rim(angle: number, far: number): Vector3
			return at + rest * Vector3.new(math.cos(angle) * far, math.sin(angle) * far, 0.3) * size
		end
		BoltEffects.Strike(rim(turn, 0.24), rim(reach, 0.58), size * 0.018, self._look.Color, self._look.Core, 0.14)
	end
end

function StarOrb.Destroy(self: StarOrb)
	for _, part in self._parts do
		part:Destroy()
	end
end

-- Its burst: a whirl. Tendrils are flung out of the heart, wind round it, show their glowing insides and are drawn out thin;
-- narrow ones race ahead of them, and dark smoke is left behind.
local WHIRL_SECONDS = 1

-- Loads the pieces and their paint, so that the first burst doesn't stutter.
function StarOrb.Preload()
	local list: { Instance } = {}
	for _, name in { "OrbShell", "OrbStrands", "OrbTendril" } do
		for form = 1, 4 do
			table.insert(list, newMesh(name, form))
		end
	end
	local aura = newAura(2)
	for _, ring in aura.Rings do
		table.insert(list, ring)
	end
	-- Paint is only made ready once it is in the world, which takes seconds: a speck of each stays there.
	for form = 1, 4 do
		local speck = newMesh("OrbShell", form)
		speck.Name = "OrbPaintSpeck"
		speck.Size = Vector3.one * 0.05
		speck.Position = Vector3.new(form, -60, 0)
		speck.Parent = workspace.Terrain
	end
	ContentProvider:PreloadAsync(list)
	table.insert(list, aura.Gui)
	for _, part in list do
		part:Destroy()
	end
end

-- `small`: a little one, for the falling stars.
function StarOrb.Burst(middle: Vector3, radius: number, look: Look, form: number, small: boolean?)
	if isLow() then
		return
	end
	-- A little towards you, or the ice around the hole would hide most of it.
	local near = workspace.CurrentCamera.CFrame.Position - middle
	local place = middle + (if near.Magnitude > 1 then near.Unit * math.min(radius * 0.45, near.Magnitude * 0.3) else Vector3.zero)
	local many = if small then 3 else 5 + math.floor(form / 2)
	local threads = if small then 0 else 2 + form
	type Arm = { Tendril: Tendril, To: number, Span: number, Wide: number, Speed: number, Tilt: number, Root: number, Tip: number }
	local arms: { Arm } = {}
	for index = 1, many + threads do
		local thread = index > many
		arms[index] = {
			Tendril = newTendril(form),
			To = if thread then 1.05 + math.random() * 0.25 else 0.75 + math.random() * 0.25,
			Span = if thread then 2.2 else 1.6 + math.random() * 0.6,
			Wide = if thread then 0.09 else 0.36 + math.random() * 0.12,
			Speed = if thread then 4.2 else 2.9 + math.random() * 0.6,
			Tilt = (math.random() - 0.5) * (if thread then 1.5 else 0.9),
			Root = if index % 2 == 0 then 0.3 else -0.9, -- every other one shows its glowing inside
			Tip = if index % 2 == 0 then 1.3 else 0.3,
		}
		arms[index].Tendril.Part.CFrame = CFrame.new(place)
	end
	local heart = newBall(BLACK:Lerp(look.Core, 0.55))
	local glow = newBall(BLACK:Lerp(look.Color, 0.45))
	heart.Size, glow.Size = Vector3.one * 0.05, Vector3.one * 0.05
	heart.Position, glow.Position = place, place
	local light: PointLight? = nil
	local smoke: ParticleEmitter? = nil
	if not small then
		local newLight = Instance.new("PointLight")
		newLight.Color = look.Color
		newLight.Range = math.min(radius * 1.8, 50)
		newLight.Brightness = 0
		newLight.Shadows = false
		newLight.Parent = heart
		light = newLight
		local puff = newSmoke(look)
		puff.Lifetime = NumberRange.new(0.7, 1.3)
		puff.Rate = 0
		puff.Speed = NumberRange.new(radius * 0.5, radius * 1.1)
		puff.Drag = 3
		puff.Size = NumberSequence.new(radius * 0.25, radius * 0.6)
		puff.Parent = heart
		smoke = puff
	end
	-- The aura blows out as a ring.
	local aura = if form >= AURA_FORM and not small then newAura(2) else nil
	if aura then
		aura.Gui.Parent = heart
	end
	heart.Parent, glow.Parent = workspace.Terrain, workspace.Terrain
	if smoke then
		smoke:Emit(12)
	end
	local gone, over, shown = 0, false, false
	local seconds = if small then WHIRL_SECONDS * 0.7 else WHIRL_SECONDS
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function(dt)
		gone += dt
		local way = gone / seconds
		if way >= 1 then
			if not over then
				over = true
				glow:Destroy()
				if aura then
					aura.Gui:Destroy()
				end
				for _, arm in arms do
					arm.Tendril.Part:Destroy()
				end
			end
			if gone > seconds + 0.6 then -- the smoke is gone too
				connection:Disconnect()
				heart:Destroy()
			end
			return
		end
		local toEye = workspace.CurrentCamera.CFrame.Position - place
		toEye = if toEye.Magnitude > 0.05 then toEye.Unit else Vector3.zAxis
		local rest = CFrame.lookAlong(Vector3.zero, -toEye, workspace.CurrentCamera.CFrame.UpVector)
		local open = 1 - (1 - way) ^ 3
		local swell = math.min(way / 0.12, 1) * (1 - math.clamp((way - 0.12) / 0.5, 0, 1)) ^ 1.6
		heart.Size = Vector3.one * math.max(radius * 0.38 * swell, 0.05)
		glow.Size = Vector3.one * math.max(radius * 0.54 * swell, 0.05)
		glow.Position = place - toEye * radius * 0.25 * swell
		if light then
			light.Brightness = (0.4 + look.Light * 0.8) * swell
		end
		if aura then
			local wide = radius * (0.6 + 2.6 * open)
			aura.Gui.Size = UDim2.fromScale(wide, wide)
			for index, ring in aura.Rings do
				ring.Rotation = (if index == 1 then -200 else 140) * open
				ring.ImageTransparency = 0.1 + 0.9 * math.clamp((way - 0.15) / 0.7, 0, 1)
			end
		end
		for number, arm in arms do
			local plane = rest * CFrame.Angles(arm.Tilt, arm.Tilt * math.cos(number * 2.1), 0)
			local base = number / (if number > many then threads else many) * TAU - arm.Speed * open
			for bone = 1, BONES do
				local share = (bone - 1) / (BONES - 1)
				-- The roots leave the middle too, later on: they float off as loose strands.
				local out = 0.06 + (arm.To - 0.06) * open * (share + (1 - share) * 0.75 * way ^ 1.5)
				local turn = base + share * arm.Span * (0.5 + 0.5 * open) + 0.16 * math.sin(gone * 9 - share * 5 + number * 2)
				places[bone] = place + plane * Vector3.new(math.cos(turn) * out, math.sin(turn) * out, 0.12 * math.sin(share * 4 + number)) * radius
			end
			layTendril(arm.Tendril, place, toEye, radius * arm.Wide * (1 - way) ^ 0.75, arm.Root, arm.Tip + way * 0.8)
		end
		if not shown then -- only now they are where they belong
			shown = true
			for _, arm in arms do
				arm.Tendril.Part.Parent = workspace.Terrain
			end
		end
	end)
end

return StarOrb
