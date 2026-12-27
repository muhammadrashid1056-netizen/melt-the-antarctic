--!strict
-- FireEffects: fire, smoke and sparks that look real: moving pictures of burning gas (flipbooks), tinted from the white-hot
-- start to a dark end. The Flamethrower's stream (FireEffects.newStream) and the blasts of the heavy weapons
-- (FireEffects.Burst). Settings are in ViewConfig.Fire. A helper module; nothing here in Low Performance.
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
	return look.Color.B > look.Color.R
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

local function emitter(name: string, picture: string, parent: Attachment): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Name = name
	new.Enabled = false
	new.Texture = picture
	if picture == FIRE.Smoke then
		new.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	elseif picture ~= FIRE.Spark then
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
	new.Size = keys({ 0, size, size * 0.4 }, { 1, 0 })
	new.Squash = NumberSequence.new(-1.8) -- below 0: long in the way it flies
	new.Speed = NumberRange.new(speed * 0.35, speed)
	new.Acceleration = Vector3.new(0, -45, 0)
	new.Drag = 1.5
	new.Lifetime = NumberRange.new(0.35, 0.9)
	return new
end

-- The stream -------------------------------------------------------------------------------------------------------------

FireEffects.Stream = {}
FireEffects.Stream.__index = FireEffects.Stream

local function build()
	local nozzle, target = spot("FireNozzle"), spot("FireTarget")
	-- A thin hard jet at the nozzle; two kinds of rolling flame; dark smoke at their end; and on the ice fire that runs out.
	return setmetatable({
		_nozzle = nozzle,
		_target = target,
		_jet = emitter("Jet", FIRE.Puff, nozzle),
		_roll = emitter("Roll", FIRE.Flame, nozzle),
		_lick = emitter("Lick", FIRE.Wisp, nozzle),
		_smoke = emitter("Smoke", FIRE.Smoke, target),
		_splash = emitter("Splash", FIRE.Flame, target),
		_run = emitter("Run", FIRE.Puff, target),
		_sparks = sparks(target, WeaponLookConfig.Fire, 0.16, 26),
		_far = 0,
		_look = nil :: Look?,
	}, FireEffects.Stream)
end

export type Stream = typeof(build())

function FireEffects.newStream(): Stream
	return build()
end

-- Sizes and lifetimes fit how far the target is, so that the fire always ends there.
local function fit(self: Stream, far: number, look: Look)
	local stream = FIRE.Stream
	local wide = stream.Wide * look.Size * math.clamp(far / stream.Range, 0.45, 1.1)
	local seconds = far / stream.Speed
	local colors = burn(look, 0.3)
	local jet, roll, lick, smoke, splash, run = self._jet, self._roll, self._lick, self._smoke, self._splash, self._run
	for _, one in { jet, roll, lick, splash, run } do
		one.Color = colors
		one.LightEmission = FIRE.Glow
		one.Brightness = FIRE.Brightness
		one.ZOffset = 1
	end
	jet.Color = ColorSequence.new(warm(look.Core):Lerp(WHITE, 0.4), warm(look.Core))
	jet.Lifetime = NumberRange.new(math.max(seconds * 0.45, 0.06))
	if look.Jet then
		-- The hottest gas burns blue before it turns into fire: longer, and drawn over the rest.
		jet.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, look.Jet:Lerp(WHITE, 0.55)),
			ColorSequenceKeypoint.new(0.35, look.Jet),
			ColorSequenceKeypoint.new(1, look.Jet),
		})
		jet.Lifetime = NumberRange.new(math.max(seconds * 0.6, 0.08))
	end
	jet.Size = keys({ 0, 0.34 }, { 1, wide * 0.34 })
	jet.Transparency = keys({ 0, 0 }, { 0.6, 0.2 }, { 1, 1 })
	jet.ZOffset = if look.Jet then 1.5 else 0
	for index, one in { roll, lick } do
		one.Size = keys({ 0, 0.42 }, { 0.3, wide * 0.42, wide * 0.08 }, { 1, wide * (if index == 1 then 1 else 0.8), wide * 0.2 })
		one.Transparency = keys({ 0, 0.05 }, { 0.15, 0 }, { 0.75, 0.12 }, { 1, 0.85 })
		one.Lifetime = NumberRange.new(math.max(seconds * 0.9, 0.09), math.max(seconds * 1.25, 0.14))
	end
	splash.Size = keys({ 0, wide * 0.45 }, { 0.4, wide * 1.05, wide * 0.2 }, { 1, wide * 1.3 })
	run.Size = keys({ 0, wide * 0.35 }, { 0.5, wide * 0.85, wide * 0.2 }, { 1, wide * 0.7 })
	for _, one in { splash, run } do
		one.Transparency = keys({ 0, 0.3 }, { 0.12, 0.05 }, { 0.6, 0.25 }, { 1, 1 })
	end
	smoke.Color = ColorSequence.new(SOOT:Lerp(look.Tail, 0.3), SOOT)
	smoke.Size = keys({ 0, wide * 0.5 }, { 1, wide * 1.7 })
end

local function setUp(self: Stream)
	local stream = FIRE.Stream
	self._jet.Rate, self._roll.Rate, self._lick.Rate = 110, stream.Rate, stream.Rate * 0.7
	self._splash.Rate, self._run.Rate, self._smoke.Rate, self._sparks.Rate = stream.Rate * 0.55, stream.Rate * 0.55, 7, 26
	for _, one in { self._jet, self._roll, self._lick } do
		one.Speed = NumberRange.new(stream.Speed * 0.92, stream.Speed * 1.08)
	end
	self._jet.SpreadAngle = Vector2.new(1.5, 1.5)
	self._roll.SpreadAngle = Vector2.new(stream.Spread, stream.Spread)
	self._lick.SpreadAngle = Vector2.new(stream.Spread * 1.6, stream.Spread * 1.6)
	for _, one in { self._roll, self._lick, self._splash, self._run } do
		one.RotSpeed = NumberRange.new(-150, 150)
	end
	-- Fire rises.
	self._roll.Acceleration, self._lick.Acceleration = Vector3.new(0, 7, 0), Vector3.new(0, 12, 0)
	self._splash.Speed, self._splash.SpreadAngle, self._splash.Drag = NumberRange.new(5, 13), Vector2.new(80, 80), 3
	self._run.Speed, self._run.SpreadAngle, self._run.Drag = NumberRange.new(14, 26), Vector2.new(88, 88), 4
	self._splash.Lifetime, self._run.Lifetime = NumberRange.new(0.3, 0.55), NumberRange.new(0.3, 0.6)
	self._splash.Acceleration, self._run.Acceleration = Vector3.new(0, 20, 0), Vector3.new(0, 26, 0)
	self._smoke.Transparency = keys({ 0, 1 }, { 0.25, 0.72 }, { 1, 1 })
	self._smoke.Speed, self._smoke.SpreadAngle = NumberRange.new(3, 6), Vector2.new(50, 50)
	self._smoke.Acceleration, self._smoke.Lifetime = Vector3.new(0, 9, 0), NumberRange.new(0.9, 1.5)
	self._splash.ZOffset, self._run.ZOffset, self._smoke.ZOffset, self._sparks.ZOffset = 2, 2, 2, 2
end

-- Every frame. `normal`: of what the fire hits, nil if it ends in the air.
function FireEffects.Stream.Step(self: Stream, active: boolean, from: Vector3, to: Vector3, normal: Vector3?, look: Look)
	local way = to - from
	local far = math.max(way.Magnitude, 1)
	if active then
		if self._look ~= look then
			setUp(self)
			self._sparks.Color = ColorSequence.new(warm(look.Core), warm(look.Color))
		end
		if self._look ~= look or math.abs(far - self._far) > 1 then
			self._look, self._far = look, far
			fit(self, far, look)
			self._splash.ZOffset, self._run.ZOffset = 2, 2
		end
		self._nozzle.WorldCFrame = CFrame.lookAlong(from, way)
		self._target.WorldCFrame = CFrame.lookAlong(to + (normal or Vector3.zero) * 0.5, normal or way)
	end
	self._jet.Enabled, self._roll.Enabled, self._lick.Enabled, self._smoke.Enabled = active, active, active, active
	local touches = active and normal ~= nil
	self._splash.Enabled, self._run.Enabled, self._sparks.Enabled = touches, touches, touches
end

function FireEffects.Stream.Destroy(self: Stream)
	self._nozzle:Destroy()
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
	for index, picture in { FIRE.Puff, FIRE.Flame } do
		if count == 0 then
			break
		end
		local fire = emitter("Fire", picture, point)
		fire.Color = burn(look, 0.22)
		fire.LightEmission, fire.Brightness, fire.ZOffset = getGlow(look), FIRE.Brightness, front
		fire.Size = keys({ 0, size * 0.3 }, { 0.25, size * 0.8, size * 0.15 }, { 1, size * 1.1, size * 0.2 })
		fire.Transparency = keys({ 0, 0 }, { 0.5, 0.08 }, { 1, 0.9 })
		fire.Speed = NumberRange.new(burst.Speed * 0.25, burst.Speed)
		fire.SpreadAngle, fire.Drag = spread, 5
		fire.RotSpeed = NumberRange.new(-120, 120)
		fire.Lifetime = NumberRange.new(seconds * 0.6, seconds)
		fire.Acceleration = Vector3.new(0, 8, 0)
		fire:Emit(math.ceil(count / 2) - (index - 1) * (count % 2))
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
		local flying = sparks(point, look, math.clamp(size * 0.05, 0.07, 0.4), burst.Speed * 1.8)
		flying.SpreadAngle, flying.ZOffset = spread * 1.2, front
		flying:Emit(burst.Sparks)
	end
	task.delay(math.max(seconds, 1.5), point.Destroy, point)
end

-- Fire that something leaves behind it in the air: burning exhaust, or plasma. Smoke only with `smoky`.
export type Tail = { Point: Attachment, Emitters: { ParticleEmitter } }
function FireEffects.newTail(size: number, look: Look, smoky: boolean): Tail
	local point = spot("FireTail")
	local flame, puff = emitter("Flame", FIRE.Flame, point), emitter("Puff", FIRE.Puff, point)
	for _, one in { flame, puff } do
		one.Color = burn(look, 0.2)
		one.LightEmission, one.Brightness, one.ZOffset = getGlow(look), FIRE.Brightness, 1
		one.Size = keys({ 0, size * 0.8 }, { 0.4, size * 1.15, size * 0.25 }, { 1, size * 0.5 })
		one.Transparency = keys({ 0, 0 }, { 0.5, 0.15 }, { 1, 1 })
		one.Lifetime = NumberRange.new(0.12, 0.3)
		one.Speed, one.SpreadAngle = NumberRange.new(0, 5), Vector2.new(60, 60)
		one.RotSpeed = NumberRange.new(-200, 200)
		one.Rate = 95
	end
	local flying = sparks(point, look, size * 0.09, 14)
	flying.SpreadAngle, flying.Rate, flying.ZOffset = Vector2.new(180, 180), 55, 1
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

-- A firework going off: hundreds of burning grains that shoot out to all sides, slow down in the air, fall and flicker out.
function FireEffects.Firework(place: Vector3, normal: Vector3, radius: number, look: Look, inside: Look, count: number)
	if isLow() then
		return
	end
	local point = spot("FireBurst")
	point.WorldCFrame = CFrame.lookAlong(place, normal)
	for index, paint in { look, inside } do
		local reach = radius * (if index == 1 then 1 else 0.6)
		local grains = sparks(point, paint, math.clamp(radius * 0.052, 0.28, 0.95), reach * 4.4)
		grains.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, paint.Core), ColorSequenceKeypoint.new(0.12, paint.Core:Lerp(paint.Color, 0.6)), ColorSequenceKeypoint.new(0.6, paint.Color), ColorSequenceKeypoint.new(1, paint.Tail) })
		grains.LightEmission, grains.Brightness = 0.1, 1.2
		grains.Speed = NumberRange.new(reach * 3.4, reach * 5)
		grains.Drag, grains.Acceleration = 3.6, Vector3.new(0, -13, 0)
		grains.Squash = NumberSequence.new(-2.6, -1)
		grains.SpreadAngle, grains.ZOffset = Vector2.new(100, 100), 2
		grains.Lifetime = NumberRange.new(0.7, 1.5)
		grains.Transparency = keys({ 0, 0 }, { 0.6, 0 }, { 0.7, 0.6 }, { 0.78, 0 }, { 0.86, 0.7 }, { 0.92, 0.1 }, { 1, 1 })
		grains:Emit(math.ceil(count * (if index == 1 then 0.65 else 0.35)))
	end
	FireEffects.Light(place + normal * 3, look, radius * 2, 0.5)
	task.delay(1.7, point.Destroy, point)
end

-- Plasma that is sucked into one spot from all round, before it goes off there.
function FireEffects.Collapse(place: Vector3, radius: number, seconds: number, look: Look)
	if isLow() then
		return
	end
	local ball = Instance.new("Part")
	ball.Name = "FireBurst"
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
	ball.Transparency = 1
	ball.Size = Vector3.one * radius * 2
	ball.Position = place
	ball.Parent = workspace.Terrain
	for index, picture in { FIRE.Flame, FIRE.Spark } do
		local pull = Instance.new("ParticleEmitter")
		pull.Enabled = false
		pull.Texture = picture
		if index == 1 then
			pull.FlipbookLayout, pull.FlipbookMode = Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot
			pull.Rotation = NumberRange.new(-180, 180)
		else
			pull.Orientation = Enum.ParticleOrientation.VelocityParallel
			pull.Squash = NumberSequence.new(-2.6)
		end
		pull.Shape, pull.ShapeStyle, pull.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
		pull.Color = ColorSequence.new(look.Color, look.Core)
		pull.LightEmission, pull.LightInfluence, pull.Brightness, pull.ZOffset = getGlow(look), 0, FIRE.Brightness, 2
		pull.Size = if index == 1 then keys({ 0, radius * 0.1 }, { 0.6, radius * 0.34 }, { 1, radius * 0.12 }) else NumberSequence.new(radius * 0.025)
		pull.Transparency = keys({ 0, 1 }, { 0.3, 0.1 }, { 1, 0 })
		pull.Lifetime, pull.Speed = NumberRange.new(seconds), NumberRange.new(radius / seconds)
		pull.Parent = ball
		pull:Emit(if index == 1 then 34 else 60)
	end
	task.delay(seconds + 0.2, ball.Destroy, ball)
end

-- A flash of light that fades within `seconds`.
function FireEffects.Light(place: Vector3, look: Look, range: number, seconds: number)
	local point = spot("BlastLight")
	point.WorldPosition = place
	local lamp = Instance.new("PointLight")
	lamp.Color = look.Color
	lamp.Range = math.min(range, 55)
	lamp.Brightness = 1 + look.Light * 1.6
	lamp.Shadows = false
	lamp.Parent = point
	TweenService:Create(lamp, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	task.delay(seconds, point.Destroy, point)
end

return FireEffects
