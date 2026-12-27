--!strict
-- FireEffects: fire, smoke and sparks that look real: moving pictures of burning gas (flipbooks), tinted from the white-hot
-- start to a dark end. The Flamethrower's stream (FireEffects.newStream) and the blasts of the heavy weapons
-- (FireEffects.Burst), and the plasma of the drill (Wrap, newGather). Settings are in ViewConfig.Fire. A helper module; nothing here in Low Performance.
-- The clear ice is drawn over see-through things right in front of it, so that they need a ZOffset (as the steam does).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)

local FireEffects = {}

type Look = WeaponLookConfig.Form
local FIRE = ViewConfig.Fire
local WHITE = Color3.new(1, 1, 1)
local SOOT = Color3.fromRGB(52, 46, 48)

-- Our own pictures, so that the first flame of each kind can be seen.
function FireEffects.Preload()
	task.spawn(function()
		local ids, labels = { FIRE.Tongue, FIRE.Billow, FIRE.Ring }, {}
		for _, pictures in FIRE.Paints do
			table.insert(ids, pictures.Tongue)
			table.insert(ids, pictures.Billow)
			if pictures.Edge then
				table.insert(ids, pictures.Edge)
			end
		end
		for _, id in ids do
			local label = Instance.new("ImageLabel")
			label.Image = id
			table.insert(labels, label)
		end
		game:GetService("ContentProvider"):PreloadAsync(labels)
		-- Particles have to be drawn once before their picture is there: a speck of each that you can't see.
		local point = Instance.new("Attachment")
		point.Name = "PaintSpeck"
		point.Parent = workspace.Terrain
		for _ = 1, 3 do
			local view = workspace.CurrentCamera.CFrame
			point.WorldPosition = view.Position + view.LookVector * 6
			for _, label in labels do
				local speck = Instance.new("ParticleEmitter")
				speck.Texture = label.Image
				speck.Enabled = false
				speck.Size, speck.Transparency = NumberSequence.new(0.05), NumberSequence.new(0.98)
				speck.Speed, speck.Lifetime = NumberRange.new(0), NumberRange.new(1)
				speck.LockedToPart = true
				speck.Parent = point
				speck:Emit(1)
			end
			task.wait(1.5)
		end
		point:Destroy()
	end)
end

local function isLow(): boolean
	return Players.LocalPlayer:GetAttribute("LowPerformance") == true
end

local function keys(...: { number }): NumberSequence
	local list = {}
	for _, key in { ... } do
		table.insert(list, NumberSequenceKeypoint.new(key[1], key[2], key[3] or 0))
	end
	return NumberSequence.new(list)
end

-- The zones' light turns pale orange into lemon yellow: warm colours get less green.
local function warm(color: Color3): Color3
	return if color.R > color.G and color.G > color.B then Color3.new(color.R, color.G * 0.84, color.B * 0.72) else color
end

-- Plasma glows by itself and leaves no soot: blue soot in front of blue ice is only a grey cloud.
local function isPlasma(look: Look): boolean
	return look.Plasma == true or (not look.Fire and look.Color.B > look.Color.R)
end

local function getGlow(look: Look): number
	return if isPlasma(look) then FIRE.PlasmaGlow else FIRE.Glow
end

-- White-hot, then the flame's colour, then its dark end.
local function burn(look: Look, hot: number): ColorSequence
	if isPlasma(look) then
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, look.Core),
			ColorSequenceKeypoint.new(hot, look.Core:Lerp(look.Color, 0.6)),
			ColorSequenceKeypoint.new(0.6, look.Color),
			ColorSequenceKeypoint.new(1, look.Color:Lerp(look.Tail, 0.6)),
		})
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, warm(look.Core):Lerp(WHITE, 0.15)),
		ColorSequenceKeypoint.new(hot * 0.6, warm(look.Core:Lerp(look.Color, 0.5))),
		ColorSequenceKeypoint.new(math.min(hot + 0.2, 0.7), warm(look.Color:Lerp(look.Tail, 0.35))),
		ColorSequenceKeypoint.new(1, warm(look.Tail):Lerp(SOOT, 0.45)),
	})
end

-- The two pictures of flames for a look, and how they are coloured.
local function getPictures(look: Look): (string, string)
	local billow = if look.Paint then FIRE.Paints[look.Paint].Billow else FIRE.Billow
	return if look.Fire then billow else FIRE.Puff, if look.Fire then billow else FIRE.Flame
end

local function paint(one: ParticleEmitter, look: Look, hot: number)
	if look.Fire then
		one.Color = ColorSequence.new(WHITE, if look.Paint then WHITE else Color3.fromRGB(255, 226, 200))
		one.LightEmission = if look.Paint then FIRE.CoolGlow else FIRE.PaintGlow
	else
		one.Color = burn(look, hot)
		one.LightEmission = getGlow(look)
	end
	one.Brightness = FIRE.Brightness
end

local function emitter(name: string, picture: string, parent: Attachment): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Name = name
	new.Enabled = false
	new.Texture = picture
	if picture == FIRE.Smoke then
		new.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	elseif picture ~= FIRE.Spark and picture ~= FIRE.Ring then
		new.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	end
	if new.FlipbookLayout ~= Enum.ParticleFlipbookLayout.None then
		new.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	new.LightInfluence = 0
	new.EmissionDirection = Enum.NormalId.Front
	new.Rotation = NumberRange.new(-180, 180)
	new.Parent = parent
	return new
end

local function spot(name: string): Attachment
	local point = Instance.new("Attachment")
	point.Name = name
	point.Parent = workspace.Terrain
	return point
end

local function sparks(parent: Attachment, look: Look, size: number, speed: number): ParticleEmitter
	local new = emitter("Sparks", FIRE.Spark, parent)
	new.Orientation = Enum.ParticleOrientation.VelocityParallel
	new.Rotation = NumberRange.new(0)
	new.Color = ColorSequence.new(warm(look.Core:Lerp(look.Color, 0.5)), warm(look.Color))
	new.LightEmission = 0.1
	size *= 0.6
	new.Size = keys({ 0, size, size * 0.5 }, { 1, 0 })
	new.Squash = NumberSequence.new(-2.3) -- below 0: long in the way it flies
	new.Speed = NumberRange.new(speed * 0.35, speed)
	new.Acceleration = Vector3.new(0, -45, 0)
	new.Drag = 1.5
	new.Lifetime = NumberRange.new(0.35, 0.9)
	return new
end

-- The stream -------------------------------------------------------------------------------------------------------------

FireEffects.Stream = {}
FireEffects.Stream.__index = FireEffects.Stream

-- Every emitter of the stream, by name.
local function build()
	local nozzle, middle, target = spot("FireNozzle"), spot("FireMiddle"), spot("FireTarget")
	local all = {
		Jet = emitter("Jet", FIRE.Puff, nozzle), -- thin, hard and white-hot; it stays narrow
		Lick = emitter("Lick", FIRE.Tongue, nozzle), -- long tongues that stream along it
		Thread = emitter("Thread", FIRE.Tongue, nozzle), -- thin ones that fray its edge
		Motes = sparks(middle, WeaponLookConfig.Fire, 0.11, 16), -- embers that rise off it
		Roll = emitter("Roll", FIRE.Billow, nozzle), -- where it widens
		Rise = emitter("Rise", FIRE.Tongue, middle), -- upright flames that lick up off it
		Crown = emitter("Crown", FIRE.Tongue, target), -- and off its end
		Drip = emitter("Drip", FIRE.Tongue, middle), -- burning fuel that falls out of it
		Smoke = emitter("Smoke", FIRE.Smoke, middle), -- dark, over its far half
		Splash = emitter("Splash", FIRE.Billow, target), -- on the ice
		Run = emitter("Run", FIRE.Tongue, target), -- and out over it
		Sparks = sparks(target, WeaponLookConfig.Fire, 0.2, 34),
	}
	return setmetatable({ _nozzle = nozzle, _middle = middle, _target = target, _all = all, _far = 0, _look = nil :: Look? }, FireEffects.Stream)
end

export type Stream = typeof(build())

function FireEffects.newStream(): Stream
	return build()
end

-- Sizes and lifetimes fit how far the target is, so that the fire always ends there.
local function fit(self: Stream, far: number, look: Look)
	local stream, all = FIRE.Stream, self._all
	local wide = stream.Wide * look.Size * math.clamp(far / stream.Range, 0.4, 1.1)
	local seconds = far / stream.Speed
	all.Jet.Color = ColorSequence.new(warm(look.Core):Lerp(WHITE, 0.55), warm(look.Core))
	all.Jet.Lifetime = NumberRange.new(math.max(seconds * 0.5, 0.06))
	if look.Jet then
		-- The hottest gas burns blue before it turns into fire: longer, and drawn over the rest.
		all.Jet.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, look.Jet:Lerp(WHITE, 0.55)),
			ColorSequenceKeypoint.new(0.35, look.Jet),
			ColorSequenceKeypoint.new(1, look.Jet),
		})
	end
	all.Jet.Size = keys({ 0, 0.3 }, { 0.5, wide * 0.07 }, { 1, wide * 0.2 })
	all.Lick.Size = keys({ 0, 0.5 }, { 0.35, wide * 0.24, wide * 0.05 }, { 1, wide * 0.72, wide * 0.16 })
	all.Thread.Size = keys({ 0, 0.2 }, { 0.4, wide * 0.13, wide * 0.05 }, { 1, wide * 0.2, wide * 0.07 })
	all.Thread.Lifetime = NumberRange.new(math.max(seconds * 0.6, 0.1), math.max(seconds * 1.1, 0.16))
	all.Motes.Rate = if far > 12 then 60 else 0
	all.Roll.Size = keys({ 0, 0.3 }, { 0.35, wide * 0.24 }, { 0.7, wide * 0.72, wide * 0.12 }, { 1, wide, wide * 0.2 })
	-- Seen along their length the tongues would look like fur: they are gone before the end, where the balls roll.
	all.Lick.Lifetime = NumberRange.new(math.max(seconds * 0.45, 0.09), math.max(seconds * 0.8, 0.13))
	for _, one in { all.Rise, all.Crown } do
		one.Size = keys({ 0, wide * 0.25 }, { 0.35, wide * 0.62, wide * 0.16 }, { 1, wide * 0.4 })
	end
	all.Rise.Rate = if far > 12 then 22 else 0
	all.Roll.Lifetime = NumberRange.new(math.max(seconds * 0.85, 0.1), math.max(seconds * 1.2, 0.15))
	all.Drip.Size = keys({ 0, wide * 0.1 }, { 0.3, wide * 0.18, wide * 0.05 }, { 1, 0 })
	all.Splash.Size = keys({ 0, wide * 0.4 }, { 0.4, wide * 0.95, wide * 0.2 }, { 1, wide * 1.25 })
	all.Run.Size = keys({ 0, wide * 0.2 }, { 0.4, wide * 0.5, wide * 0.12 }, { 1, wide * 0.32 })
	all.Smoke.Size = keys({ 0, wide * 0.4 }, { 1, wide * 1.6 })
	-- A short stream has no room for it.
	all.Drip.Rate = if far > 12 then 9 else 0
end

local function setUp(self: Stream, look: Look)
	local stream, all = FIRE.Stream, self._all
	-- Golden sparks out of blue fire.
	local grain = if look.Paint then WeaponLookConfig.Gold else look
	all.Sparks.Color = ColorSequence.new(warm(grain.Core), warm(grain.Color))
	all.Motes.Color = all.Sparks.Color
	all.Motes.SpreadAngle, all.Motes.Acceleration, all.Motes.ZOffset = Vector2.new(55, 55), Vector3.new(0, 26, 0), 2
	all.Motes.Squash, all.Motes.Lifetime = NumberSequence.new(-0.6), NumberRange.new(0.5, 1.2)
	local pictures = if look.Paint then FIRE.Paints[look.Paint] else FIRE
	for _, one in { all.Lick, all.Thread, all.Rise, all.Crown, all.Drip, all.Run } do
		one.Texture = pictures.Tongue
	end
	if look.Paint and FIRE.Paints[look.Paint].Edge then
		for _, one in { all.Lick, all.Thread, all.Rise, all.Crown, all.Run } do
			one.Texture = FIRE.Paints[look.Paint].Edge
		end
	end
	all.Roll.Texture, all.Splash.Texture = pictures.Billow, pictures.Billow
	for _, one in { all.Lick, all.Thread, all.Roll, all.Rise, all.Crown, all.Drip, all.Splash, all.Run } do
		paint(one, look, 0.3)
	end
	all.Jet.LightEmission, all.Jet.Brightness = FIRE.Glow, FIRE.Brightness
	all.Jet.Transparency = keys({ 0, 0 }, { 0.6, 0.15 }, { 1, 1 })
	all.Jet.SpreadAngle, all.Jet.Rate = Vector2.new(0.6, 0.6), 130
	all.Lick.SpreadAngle, all.Lick.Rate = Vector2.new(stream.Spread * 1.5, stream.Spread * 1.5), stream.Rate * (if look.Paint and FIRE.Paints[look.Paint].Edge then FIRE.EdgeShare else 1)
	all.Roll.SpreadAngle, all.Roll.Rate = Vector2.new(stream.Spread, stream.Spread), stream.Rate * 0.7
	all.Thread.SpreadAngle, all.Thread.Rate = Vector2.new(stream.Spread * 2, stream.Spread * 2), stream.Rate * 1.5
	all.Thread.Transparency, all.Thread.ZOffset = keys({ 0, 0.3 }, { 0.2, 0 }, { 0.7, 0.1 }, { 1, 1 }), 2.1
	for _, one in { all.Jet, all.Lick, all.Thread, all.Roll } do
		one.Speed = NumberRange.new(stream.Speed * 0.9, stream.Speed * 1.1)
	end
	-- The tongues lie along their way, long and thin.
	for _, one in { all.Lick, all.Thread, all.Drip, all.Run } do
		one.Orientation = Enum.ParticleOrientation.VelocityParallel
		one.Rotation = NumberRange.new(0)
		one.Squash = NumberSequence.new(-0.9)
	end
	all.Lick.Transparency = keys({ 0, 0.1 }, { 0.12, 0 }, { 0.6, 0.1 }, { 1, 0.9 })
	all.Roll.Transparency = keys({ 0, 0.6 }, { 0.3, 0.1 }, { 0.65, 0.15 }, { 1, 1 })
	for _, one in { all.Rise, all.Crown } do
		one.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		one.Rotation = NumberRange.new(-16, 16)
		one.Squash = NumberSequence.new(-0.35)
		one.Speed, one.SpreadAngle = NumberRange.new(12, 26), Vector2.new(20, 20)
		one.Acceleration, one.Lifetime = Vector3.new(0, 62, 0), NumberRange.new(0.3, 0.55)
		one.Transparency = keys({ 0, 0.6 }, { 0.2, 0.05 }, { 0.65, 0.2 }, { 1, 1 })
		one.Rate = 22
	end
	all.Roll.RotSpeed, all.Splash.RotSpeed = NumberRange.new(-110, 110), NumberRange.new(-110, 110)
	-- Fire rises.
	all.Lick.Acceleration, all.Roll.Acceleration = Vector3.new(0, 10, 0), Vector3.new(0, 7, 0)
	all.Drip.Speed, all.Drip.SpreadAngle = NumberRange.new(16, 30), Vector2.new(14, 14)
	all.Drip.Acceleration, all.Drip.Lifetime = Vector3.new(0, -52, 0), NumberRange.new(0.35, 0.65)
	all.Splash.Speed, all.Splash.SpreadAngle, all.Splash.Drag = NumberRange.new(5, 14), Vector2.new(80, 80), 3
	all.Splash.Lifetime, all.Splash.Rate = NumberRange.new(0.3, 0.6), stream.Rate * 0.45
	all.Splash.Acceleration = Vector3.new(0, 22, 0)
	all.Run.Speed, all.Run.SpreadAngle, all.Run.Drag = NumberRange.new(18, 36), Vector2.new(86, 86), 3.4
	all.Run.Lifetime, all.Run.Rate, all.Run.Acceleration = NumberRange.new(0.3, 0.6), stream.Rate * 0.6, Vector3.new(0, 30, 0)
	for _, one in { all.Splash, all.Run } do
		one.Transparency = keys({ 0, 0.3 }, { 0.12, 0 }, { 0.6, 0.1 }, { 1, 1 })
	end
	all.Smoke.Color = ColorSequence.new(Color3.fromRGB(64, 48, 44), Color3.fromRGB(40, 36, 38))
	all.Smoke.LightEmission = 0
	all.Smoke.Transparency = keys({ 0, 1 }, { 0.25, 0.5 }, { 0.6, 0.68 }, { 1, 1 })
	all.Smoke.Speed, all.Smoke.SpreadAngle = NumberRange.new(10, 20), Vector2.new(16, 16)
	all.Smoke.Acceleration, all.Smoke.Lifetime, all.Smoke.Rate = Vector3.new(0, 17, 0), NumberRange.new(0.9, 1.7), 13
	all.Sparks.Rate, all.Sparks.SpreadAngle = 90, Vector2.new(75, 75)
	all.Jet.ZOffset = if look.Jet then 1.5 else 1
	all.Rise.ZOffset, all.Crown.ZOffset = 1.1, 3
	all.Lick.ZOffset, all.Roll.ZOffset, all.Drip.ZOffset, all.Smoke.ZOffset = 1.2, 2, 1, 0.4
	all.Splash.ZOffset, all.Run.ZOffset, all.Sparks.ZOffset = 2, 2.2, 2
	if look.Paint and FIRE.Paints[look.Paint].Edge then
		all.Lick.ZOffset = 2.6 -- over the rolling fire, or that hides them
	end
end

-- Every frame. `normal`: of what the fire hits, nil if it ends in the air. Low Performance: the jet, the balls and the flames at
-- its end only, and fewer of them.
function FireEffects.Stream.Step(self: Stream, active: boolean, from: Vector3, to: Vector3, normal: Vector3?, look: Look)
	local way = to - from
	local far = math.max(way.Magnitude, 1)
	local all = self._all
	if active then
		if self._look ~= look then
			setUp(self, look)
		end
		if self._look ~= look or math.abs(far - self._far) > 1 then
			self._look, self._far = look, far
			fit(self, far, look)
		end
		self._nozzle.WorldCFrame = CFrame.lookAlong(from, way)
		self._middle.WorldCFrame = CFrame.lookAlong(from + way * 0.55, way)
		self._target.WorldCFrame = CFrame.lookAlong(to + (normal or Vector3.zero) * 0.5, normal or way)
	end
	local low = isLow()
	if active then
		all.Jet.Rate, all.Roll.Rate, all.Crown.Rate = if low then 50 else 130, FIRE.Stream.Rate * (if low then 0.4 else 0.7), if low then 9 else 22
	end
	for _, one in { all.Jet, all.Roll, all.Crown } do
		one.Enabled = active
	end
	for _, one in { all.Lick, all.Thread, all.Rise, all.Drip, all.Smoke, all.Sparks, all.Motes } do
		one.Enabled = active and not low
	end
	all.Splash.Enabled, all.Run.Enabled = active and not low and normal ~= nil, active and not low and normal ~= nil
end

function FireEffects.Stream.Destroy(self: Stream)
	self._nozzle:Destroy()
	self._middle:Destroy()
	self._target:Destroy()
end

-- Blasts -----------------------------------------------------------------------------------------------------------------

export type Burst = {
	Fire: number?, -- how many flames
	Smoke: number?,
	Sparks: number?,
	Size: number, -- studs across
	Speed: number, -- studs per second
	Spread: number, -- degrees to each side
	Seconds: number,
	Front: number?, -- studs it is drawn in front, over clear ice
}

-- Fire that bursts out of `place` along `way`, with smoke and sparks behind it.
function FireEffects.Burst(place: Vector3, way: Vector3, burst: Burst, look: Look)
	if isLow() then
		return
	end
	local point = spot("FireBurst")
	point.WorldCFrame = CFrame.lookAlong(place, if way.Magnitude > 0.01 then way else Vector3.yAxis)
	local size, seconds, front = burst.Size, burst.Seconds, burst.Front or 2
	local spread = Vector2.new(burst.Spread, burst.Spread)
	local count = burst.Fire or 0
	for index, picture in { getPictures(look) } do
		if count == 0 then
			break
		end
		local fire = emitter("Fire", picture, point)
		paint(fire, look, 0.22)
		fire.ZOffset = front
		fire.Size = keys({ 0, size * 0.22 }, { 0.25, size * 0.6, size * 0.2 }, { 1, size * 0.85, size * 0.25 })
		fire.Transparency = keys({ 0, 0 }, { 0.5, 0.08 }, { 1, 0.9 })
		fire.Speed = NumberRange.new(burst.Speed * 0.25, burst.Speed)
		fire.SpreadAngle, fire.Drag = spread, 5
		fire.RotSpeed = NumberRange.new(-120, 120)
		fire.Lifetime = NumberRange.new(seconds * 0.6, seconds)
		fire.Acceleration = Vector3.new(0, 8, 0)
		fire:Emit(math.ceil(count * 0.7) - (index - 1) * (count % 2))
	end
	if look.Fire and count > 0 then
		-- Thin tongues that shoot out of it: its edge is frayed, not round.
		local licks = emitter("Licks", if look.Paint then FIRE.Paints[look.Paint].Tongue else FIRE.Tongue, point)
		paint(licks, look, 0.22)
		licks.Orientation, licks.Rotation = Enum.ParticleOrientation.VelocityParallel, NumberRange.new(0)
		licks.Squash, licks.ZOffset = NumberSequence.new(-1.3), front + 0.2
		licks.Size = keys({ 0, size * 0.1 }, { 0.3, size * 0.34, size * 0.12 }, { 1, size * 0.16 })
		licks.Transparency = keys({ 0, 0 }, { 0.6, 0.1 }, { 1, 1 })
		licks.Speed, licks.SpreadAngle, licks.Drag = NumberRange.new(burst.Speed * 0.7, burst.Speed * 1.7), spread, 4
		licks.Lifetime = NumberRange.new(seconds * 0.5, seconds * 0.95)
		licks:Emit(count)
	end
	if burst.Smoke then
		local smoke = emitter("Smoke", FIRE.Smoke, point)
		local haze = if isPlasma(look) then look.Color else SOOT
		smoke.Color = ColorSequence.new(haze:Lerp(WHITE, 0.15), haze:Lerp(WHITE, 0.35))
		smoke.Size = keys({ 0, size * 0.4 }, { 1, size * 1.9, size * 0.3 })
		smoke.Transparency = keys({ 0, 1 }, { 0.15, 0.5 }, { 1, 1 })
		smoke.Speed, smoke.Drag, smoke.SpreadAngle = NumberRange.new(burst.Speed * 0.15, burst.Speed * 0.6), 4, spread
		smoke.Lifetime = NumberRange.new(0.7, 1.4)
		smoke.Acceleration, smoke.ZOffset = Vector3.new(0, 5, 0), front - 0.5
		smoke:Emit(if isPlasma(look) then math.ceil(burst.Smoke / 3) else burst.Smoke)
	end
	if burst.Sparks then
		local flying = sparks(point, if look.Paint then WeaponLookConfig.Gold else look, math.clamp(size * 0.05, 0.07, 0.4), burst.Speed * 1.8)
		flying.SpreadAngle, flying.ZOffset = spread * 1.2, front
		flying:Emit(math.ceil(burst.Sparks * 1.5))
		-- Embers as small as dust that hang in the air a little longer.
		local dust = sparks(point, if look.Paint then WeaponLookConfig.Gold else look, math.clamp(size * 0.03, 0.06, 0.2), burst.Speed)
		dust.SpreadAngle, dust.ZOffset, dust.Squash = spread * 1.3, front, NumberSequence.new(0)
		dust.Drag, dust.Acceleration, dust.Lifetime = 4, Vector3.new(0, -5, 0), NumberRange.new(0.6, 1.4)
		dust.Transparency = keys({ 0, 0 }, { 0.5, 0 }, { 0.62, 0.7 }, { 0.7, 0 }, { 0.82, 0.8 }, { 1, 1 })
		dust:Emit(burst.Sparks)
	end
	task.delay(math.max(seconds, 1.5), point.Destroy, point)
end

-- Fire that something leaves behind it in the air: burning exhaust, or plasma. Smoke only with `smoky`.
export type Tail = { Point: Attachment, Emitters: { ParticleEmitter } }
function FireEffects.newTail(size: number, look: Look, smoky: boolean): Tail
	local point = spot("FireTail")
	local first, second = getPictures(look)
	local flame, puff = emitter("Flame", first, point), emitter("Puff", second, point)
	for _, one in { flame, puff } do
		paint(one, look, 0.2)
		one.ZOffset = 1
		one.Size = keys({ 0, size * 0.8 }, { 0.4, size * 1.15, size * 0.25 }, { 1, size * 0.5 })
		one.Transparency = keys({ 0, 0 }, { 0.5, 0.15 }, { 1, 1 })
		one.Lifetime = NumberRange.new(0.12, 0.3)
		one.Speed, one.SpreadAngle = NumberRange.new(0, 5), Vector2.new(60, 60)
		one.RotSpeed = NumberRange.new(-200, 200)
		one.Rate = 95
	end
	local flying = sparks(point, look, size * 0.09, 14)
	flying.SpreadAngle, flying.Rate, flying.ZOffset = Vector2.new(180, 180), 110, 1
	local all = { flame, puff, flying }
	if smoky then
		local smoke = emitter("Smoke", FIRE.Smoke, point)
		smoke.Color = ColorSequence.new(SOOT:Lerp(WHITE, 0.4), SOOT:Lerp(WHITE, 0.6))
		smoke.Size = keys({ 0, size * 0.5 }, { 1, size * 1.9 })
		smoke.Transparency = keys({ 0, 1 }, { 0.15, 0.55 }, { 1, 1 })
		smoke.Lifetime, smoke.Speed, smoke.Rate, smoke.ZOffset = NumberRange.new(0.6, 1.1), NumberRange.new(0, 2), 70, 0.5
		table.insert(all, smoke)
	end
	for _, one in all do
		one.Enabled = not isLow()
	end
	return { Point = point, Emitters = all }
end

-- It is gone; what it left burns out.
function FireEffects.EndTail(tail: Tail)
	for _, one in tail.Emitters do
		one.Enabled = false
	end
	task.delay(1.2, tail.Point.Destroy, tail.Point)
end

-- A firework rocket goes off, softly: a short glow, a breath of smoke and a cloud of small round grains that drift out, twinkle
-- and sink. Nothing in it is stretched. `looks`: the colours of the grains. `count`: of all of them.
function FireEffects.Crackle(place: Vector3, radius: number, looks: { Look }, count: number)
	if isLow() then
		return
	end
	local point = spot("FireBurst")
	point.WorldPosition = place
	local first = looks[1]
	local glow = emitter("Glow", FIRE.Puff, point)
	glow.Color = ColorSequence.new(first.Core, first.Color)
	glow.LightEmission, glow.Brightness, glow.ZOffset = 0.3, 1.1, 2
	glow.Size = keys({ 0, radius * 0.3 }, { 0.4, radius * 0.5 }, { 1, radius * 0.55 })
	glow.Transparency = keys({ 0, 0.25 }, { 0.4, 0.45 }, { 1, 1 })
	glow.Speed, glow.Lifetime = NumberRange.new(0), NumberRange.new(0.2)
	glow:Emit(1)
	local smoke = emitter("Smoke", FIRE.Smoke, point)
	smoke.Color = ColorSequence.new(Color3.fromRGB(150, 146, 156), Color3.fromRGB(112, 112, 124))
	smoke.Size = keys({ 0, radius * 0.25 }, { 1, radius * 0.8, radius * 0.15 })
	smoke.Transparency = keys({ 0, 1 }, { 0.15, 0.72 }, { 1, 1 })
	smoke.Speed, smoke.Drag, smoke.SpreadAngle = NumberRange.new(radius * 0.2, radius * 0.7), 3, Vector2.new(180, 180)
	smoke.Lifetime, smoke.ZOffset = NumberRange.new(0.7, 1.2), 1.4
	smoke:Emit(5)
	for _, look in looks do
		local grains = sparks(point, look, math.clamp(radius * 0.045, 0.2, 0.5), radius)
		grains.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, look.Core), ColorSequenceKeypoint.new(0.2, look.Core:Lerp(look.Color, 0.7)), ColorSequenceKeypoint.new(0.7, look.Color), ColorSequenceKeypoint.new(1, look.Tail) })
		grains.LightEmission, grains.Brightness, grains.ZOffset = 0.1, 1.2, 2
		grains.Orientation, grains.Squash = Enum.ParticleOrientation.FacingCamera, NumberSequence.new(0)
		grains.Rotation = NumberRange.new(-180, 180)
		grains.Speed, grains.SpreadAngle = NumberRange.new(radius * 0.6, radius * 3.6), Vector2.new(180, 180)
		grains.Drag, grains.Acceleration, grains.Lifetime = 3.4, Vector3.new(0, -7, 0), NumberRange.new(0.6, 1.6)
		grains.Transparency = keys({ 0, 0 }, { 0.45, 0 }, { 0.54, 0.7 }, { 0.62, 0 }, { 0.72, 0.8 }, { 0.8, 0.1 }, { 1, 1 })
		grains:Emit(math.ceil(count / #looks))
	end
	task.delay(1.8, point.Destroy, point)
end

-- What a firework rocket trails: a long fountain of golden grains that glitter, fall and go out, and a thin thread of smoke.
-- `size`: studs across. Ends like a Tail. Turn its Point so that it looks where the rocket comes from.
function FireEffects.newSparkler(size: number, look: Look, other: Look, smoky: boolean): Tail
	local point = spot("Sparkler")
	local all = {}
	for index, one in { look, other } do
		local grains = sparks(point, one, size * (if index == 1 then 0.17 else 0.13), if index == 1 then 26 else 18)
		grains.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, one.Core), ColorSequenceKeypoint.new(0.25, one.Core:Lerp(one.Color, 0.7)), ColorSequenceKeypoint.new(1, one.Tail) })
		grains.LightEmission, grains.Brightness, grains.ZOffset = 0.3, 1.4, 1
		grains.SpreadAngle = if index == 1 then Vector2.new(13, 13) else Vector2.new(34, 34)
		grains.Drag, grains.Acceleration = 2.4, Vector3.new(0, -14, 0)
		grains.Squash = NumberSequence.new(if index == 1 then -2.4 else -0.4)
		grains.Lifetime = NumberRange.new(0.35, 1.05)
		-- They twinkle before they are gone.
		grains.Transparency = keys({ 0, 0 }, { 0.5, 0 }, { 0.6, 0.7 }, { 0.68, 0 }, { 0.78, 0.8 }, { 0.86, 0.1 }, { 1, 1 })
		grains.Rate = if index == 1 then 380 else 170
		table.insert(all, grains)
	end
	local glare = emitter("Glare", FIRE.Puff, point)
	glare.Color = ColorSequence.new(look.Core, look.Color)
	glare.LightEmission, glare.Brightness, glare.ZOffset = 0.4, 1.3, 1
	glare.Size = keys({ 0, size * 0.5 }, { 1, size * 0.1 })
	glare.Lifetime, glare.Speed, glare.Rate = NumberRange.new(0.05, 0.1), NumberRange.new(4, 8), 60
	table.insert(all, glare)
	if smoky then
		local smoke = emitter("Smoke", FIRE.Smoke, point)
		smoke.Color = ColorSequence.new(Color3.fromRGB(176, 170, 176), Color3.fromRGB(120, 118, 128))
		smoke.Size = keys({ 0, size * 0.25 }, { 1, size * 0.95 })
		smoke.Transparency = keys({ 0, 1 }, { 0.15, 0.68 }, { 1, 1 })
		smoke.Lifetime, smoke.Speed, smoke.Rate = NumberRange.new(0.6, 1), NumberRange.new(0, 1), 60
		table.insert(all, smoke)
	end
	for _, one in all do
		one.Enabled = not isLow()
	end
	return { Point = point, Emitters = all }
end

-- Plasma that lies round a turning drill and is torn off behind it. `body`: an invisible part of the drill's size.
export type Wrap = { Stop: (Wrap) -> () }
-- `slow`: it hardly turns yet.
function FireEffects.Wrap(body: BasePart, size: number, look: Look, slow: boolean?): Wrap
	local all: { ParticleEmitter } = {}
	local function add(picture: string, parent: Instance): ParticleEmitter
		local one = Instance.new("ParticleEmitter")
		one.Name = "DrillWrap"
		one.Texture = picture
		one.LightInfluence, one.ZOffset = 0, 1
		one.Parent = parent
		table.insert(all, one)
		return one
	end
	local function cloud(one: ParticleEmitter)
		one.FlipbookLayout, one.FlipbookMode = Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot
		one.Rotation = NumberRange.new(-180, 180)
		one.LightEmission, one.Brightness = FIRE.PlasmaGlow, FIRE.Brightness
	end
	local stern: Attachment? = nil
	if not isLow() then
		-- A thin skin of plasma that licks over it.
		local skin = add(FIRE.Flame, body)
		cloud(skin)
		skin.Shape, skin.ShapeStyle, skin.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Outward
		skin.RotSpeed = NumberRange.new(-240, 240)
		skin.Color = burn(look, 0.15)
		skin.Size = keys({ 0, size * 0.06 }, { 0.4, size * 0.15, size * 0.06 }, { 1, size * 0.05 })
		skin.Transparency = keys({ 0, 0.5 }, { 0.3, 0.3 }, { 1, 1 })
		skin.Speed, skin.Lifetime, skin.Drag, skin.Rate = NumberRange.new(0, size * 0.4), NumberRange.new(0.16, 0.36), 2, 130
		-- What you see from behind: a whirl with a bright heart where it is driven, and a plume that is torn off.
		local back = Instance.new("Attachment")
		back.Name = "Stern"
		back.CFrame = CFrame.new(0, 0, body.Size.Z * 0.5) * CFrame.Angles(0, math.pi, 0)
		back.Parent = body
		stern = back
		local whirl = add(FIRE.Wisp, back)
		cloud(whirl)
		whirl.LockedToPart = true
		whirl.RotSpeed = if slow then NumberRange.new(70, 130) else NumberRange.new(420, 620)
		whirl.Color = ColorSequence.new(look.Color, look.Tail)
		whirl.Size = keys({ 0, size * 0.5 }, { 0.5, size * 0.95, size * 0.1 }, { 1, size * 1.15 })
		whirl.Transparency = keys({ 0, 0.7 }, { 0.3, 0.1 }, { 1, 1 })
		whirl.Speed, whirl.Lifetime, whirl.Rate = NumberRange.new(0), NumberRange.new(0.3, 0.5), 26
		local heart = add(FIRE.Puff, back)
		cloud(heart)
		heart.LockedToPart, heart.ZOffset = true, 1.4
		heart.RotSpeed = if slow then NumberRange.new(50, 100) else NumberRange.new(300, 460)
		heart.Color = ColorSequence.new(look.Core, look.Color)
		heart.Size = keys({ 0, size * 0.2 }, { 0.5, size * 0.44, size * 0.06 }, { 1, size * 0.3 })
		heart.Transparency = keys({ 0, 0.4 }, { 0.3, 0 }, { 1, 1 })
		heart.Speed, heart.Lifetime, heart.Rate = NumberRange.new(0), NumberRange.new(0.12, 0.24), 40
		local plume = add(FIRE.Flame, back)
		cloud(plume)
		plume.RotSpeed = NumberRange.new(-200, 200)
		plume.Color = burn(look, 0.1)
		plume.Size = keys({ 0, size * 0.28 }, { 0.4, size * 0.34, size * 0.12 }, { 1, size * 0.06 })
		plume.Transparency = keys({ 0, 0.35 }, { 0.4, 0.3 }, { 1, 1 })
		plume.Speed, plume.SpreadAngle, plume.Lifetime, plume.Rate = NumberRange.new(size, size * 2.5), Vector2.new(9, 9), NumberRange.new(0.25, 0.5), 95
		local grains = add(FIRE.Spark, back)
		grains.Orientation = Enum.ParticleOrientation.VelocityParallel
		grains.Squash = NumberSequence.new(-2.4)
		grains.Color = ColorSequence.new(look.Core, look.Color)
		grains.LightEmission = 0.2
		grains.Size = keys({ 0, 0.045 + size * 0.008, 0.025 }, { 1, 0 })
		grains.Speed, grains.SpreadAngle = NumberRange.new(8 + size, 16 + size * 3), Vector2.new(48, 48)
		grains.Lifetime, grains.Drag, grains.Acceleration, grains.Rate = NumberRange.new(0.3, 0.7), 1.5, Vector3.new(0, -30, 0), 190
	end
	return {
		Stop = function()
			for _, one in all do
				one.Enabled = false
				task.delay(1, one.Destroy, one)
			end
			if stern then
				task.delay(1, stern.Destroy, stern)
			end
		end,
	}
end

-- Plasma that is drawn to one spot from all round, stronger and stronger, for as long as something is charged.
local GATHER = 2.1 -- studs from the spot it starts
export type Gather = { Set: (Gather, Vector3?, number, Look?) -> () }
function FireEffects.newGather(): Gather
	local ball = Instance.new("Part")
	ball.Name = "DrillGather"
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
	ball.Transparency = 1
	ball.Size = Vector3.one * GATHER * 2
	ball.Parent = workspace.Terrain
	local pulls: { ParticleEmitter } = {}
	for index, picture in { FIRE.Wisp, FIRE.Spark } do
		local pull = Instance.new("ParticleEmitter")
		pull.Texture = picture
		pull.Enabled = false
		pull.Shape, pull.ShapeStyle, pull.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
		pull.LockedToPart = true
		pull.LightInfluence, pull.ZOffset = 0, 1.5 -- over the drill, whose bit points away from you
		if index == 1 then
			pull.FlipbookLayout, pull.FlipbookMode = Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot
			pull.Rotation, pull.RotSpeed = NumberRange.new(-180, 180), NumberRange.new(160, 260)
			pull.Size = keys({ 0, 0.35 }, { 0.5, 0.95, 0.2 }, { 1, 0.3 })
			pull.Transparency = keys({ 0, 1 }, { 0.35, 0.15 }, { 1, 0.4 })
		else
			pull.Orientation = Enum.ParticleOrientation.VelocityParallel
			pull.Squash = NumberSequence.new(-2.4)
			pull.Size = NumberSequence.new(0.055)
			pull.Transparency = keys({ 0, 1 }, { 0.3, 0.1 }, { 1, 0 })
		end
		pull.Parent = ball
		pulls[index] = pull
	end
	local lamp = Instance.new("PointLight")
	lamp.Range, lamp.Shadows, lamp.Enabled = 9, false, false
	lamp.Parent = ball
	local shown: Look? = nil
	return {
		Set = function(_, place: Vector3?, charge: number, look: Look?)
			local on = place ~= nil and look ~= nil
			lamp.Enabled = on
			for _, pull in pulls do
				pull.Enabled = on
			end
			if not place or not look then
				return
			end
			ball.Position = place
			if shown ~= look then
				shown = look
				lamp.Color = look.Color
				for _, pull in pulls do
					pull.Color = ColorSequence.new(look.Color, look.Color:Lerp(look.Core, 0.5))
					pull.LightEmission = 0.25
				end
			end
			local seconds = 0.5 - 0.22 * charge
			for index, pull in pulls do
				pull.Rate = (if index == 1 then 18 else 30) + (if index == 1 then 56 else 90) * charge
				pull.Lifetime, pull.Speed = NumberRange.new(seconds), NumberRange.new(GATHER * 0.8 / seconds)
			end
			lamp.Brightness = 0.7 * charge
		end,
	}
end

-- Thin steam that curls up from something small in your hand that cools down. Turn it on with Enabled.
function FireEffects.newWisp(parent: Attachment): ParticleEmitter
	local wisp = emitter("Wisp", FIRE.Smoke, parent)
	wisp.Color = ColorSequence.new(Color3.fromRGB(206, 214, 224))
	wisp.Size = keys({ 0, 0.1 }, { 0.4, 0.32, 0.08 }, { 1, 0.7, 0.15 })
	wisp.Transparency = keys({ 0, 1 }, { 0.15, 0.74 }, { 0.6, 0.86 }, { 1, 1 })
	wisp.Speed, wisp.SpreadAngle = NumberRange.new(0.1, 0.4), Vector2.new(60, 60)
	wisp.Acceleration, wisp.Drag = Vector3.new(0, 1.8, 0), 0.8
	wisp.Lifetime, wisp.Rate, wisp.RotSpeed, wisp.ZOffset = NumberRange.new(0.7, 1.3), 13, NumberRange.new(-50, 50), 0.6
	return wisp
end

-- A shock wave that runs out from `place` over the surface with this `normal`, `radius` studs far.
local RING_SHARE = 0.82 -- of the picture's width that the ring itself is
function FireEffects.Shock(place: Vector3, normal: Vector3, radius: number, color: Color3, seconds: number)
	if isLow() then
		return
	end
	local point = spot("HitRing")
	point.WorldCFrame = CFrame.lookAlong(place, normal)
	local ring = emitter("Ring", FIRE.Ring, point)
	ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	ring.Speed, ring.Lifetime = NumberRange.new(0.05), NumberRange.new(seconds)
	ring.Color, ring.LightEmission, ring.Brightness, ring.ZOffset = ColorSequence.new(color), 0.1, 1.1, 1
	local wide = radius * 2 / RING_SHARE
	ring.Size = keys({ 0, wide * 0.15 }, { 0.2, wide * 0.56 }, { 0.45, wide * 0.84 }, { 1, wide })
	ring.Transparency = keys({ 0, 0.1 }, { 0.5, 0.2 }, { 1, 1 })
	ring.RotSpeed = NumberRange.new(-25, 25)
	ring:Emit(1)
	task.delay(seconds + 0.1, point.Destroy, point)
end

-- A flash of light that fades within `seconds`.
function FireEffects.Light(place: Vector3, look: Look, range: number, seconds: number)
	local point = spot("BlastLight")
	point.WorldPosition = place
	local lamp = Instance.new("PointLight")
	lamp.Color = look.Color
	lamp.Range = math.min(range, 55)
	-- Right in front of you it would turn the ice into a white sheet.
	local far = (place - workspace.CurrentCamera.CFrame.Position).Magnitude
	lamp.Brightness = (1 + look.Light * 1.6) * math.clamp(far / 45, 0.3, 1)
	lamp.Shadows = false
	lamp.Parent = point
	TweenService:Create(lamp, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	task.delay(seconds, point.Destroy, point)
end

return FireEffects
