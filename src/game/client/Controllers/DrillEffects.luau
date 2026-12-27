--!strict
-- DrillEffects: the Plasma Drill's shot (ToolConfig.Shot): a turning drill bit wrapped in plasma that bores along its arc down
-- to the ground, and swells up to the size of a tent when it is told to (DrillEffects.Grow). Only looks: ShotService breaks the ice.
-- Low Performance: the bit only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ViewConfig = require(Shared.Config.ViewConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ShotPath = require(Shared.Util.ShotPath)
local BoltEffects = require(script.Parent.BoltEffects)
local FireEffects = require(script.Parent.FireEffects)
local ToolSound = require(script.Parent.ToolSound)

local DrillEffects = {}

type Look = WeaponLookConfig.Form
local BLACK = Color3.new(0, 0, 0)
local IMPACT = ViewConfig.Impact
local CATCH_UP = 0.22 -- seconds after the impact frame until it is where it should be again
local GROWN_AT_ONCE = 0.7 -- of its size, while the picture stands still
local LONG = 1.75 -- its length, in widths
local SLOW_TURNS = 0.35 -- turns a second until you make it grow
local TURNS = 3.4 -- and from then on
local JOIN = 4 -- seconds until it has come over from the tool to the line you aimed along: so slowly that its way is one clean arc
local WIND = 1.1 -- turns a second of the ribbons then: any faster and their curves get corners
local FINS = 3 -- ribbons of plasma that wind round it
local HAIRS = 6 -- and threads as thin as hair
local LOOK_AHEAD = 0.4 -- seconds: the server breaks ice as it is touched or a moment early, so it is looked up before
local SINK = 0.55 -- seconds it goes on turning into the ground, smaller and smaller
local FLIGHT_REACH = 170 -- studs its sound is heard
local random = Random.new()

-- What the others in this module's name do: `crossed(place, from, size)`: into the ice or out of it. `grinding(place, from, size)`:
-- several times a second while there is ice in front of it. `grown(model, larger, place, way, size)`: at the very
-- moment you press: it is becoming `larger` times as big; the picture stands still for a moment. `ended(place, way, size, big)`: on the ground.
export type Told = {
	Crossed: (Vector3, Vector3, number) -> (),
	Grinding: (Vector3, Vector3, number) -> (),
	Grown: (Model, number, Vector3, Vector3, number) -> (),
	Ended: (Vector3, Vector3, number, boolean) -> (),
}
type Flight = { Owner: Player, Big: boolean, Grow: () -> () }
local flights: { Flight } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function plain(part: BasePart)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
end

-- Swells past its size and settles.
local function swell(way: number): number
	local x = math.clamp(way, 0, 1) - 1
	return 1 + 2.4 * x ^ 3 + 1.4 * x ^ 2
end

function DrillEffects.Launch(owner: Player, shot: ToolConfig.Shot, eye: Vector3, tip: Vector3, point: Vector3, look: Look, form: number, told: Told)
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local low = Players.LocalPlayer:GetAttribute("LowPerformance") == true
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local model = Instance.new("Model")
	model.Name = "PlasmaDrillShot"
	model.Parent = workspace.Terrain
	local bit: { BasePart }, shapes: { Vector3 } = {}, {}
	for index, name in { "DrillBit", "DrillGlow" } do
		local source = folder and folder:FindFirstChild(name)
		if source and source:IsA("BasePart") then
			local part = source:Clone()
			plain(part)
			part.Material = if index == 1 then Enum.Material.Metal else Enum.Material.Neon
			part.MaterialVariant = if index == 1 then "WeaponMetal" else ""
			part.Color = if index == 1 then Color3.fromRGB(58, 56, 66) else BLACK:Lerp(look.Color:Lerp(look.Core, 0.4), 0.86)
			part.Parent = model
			table.insert(bit, part)
			table.insert(shapes, Vector3.new(source.Size.X / 0.5, source.Size.Y / 0.5, LONG))
		end
	end
	-- An invisible body that the plasma sits on.
	local body = Instance.new("Part")
	body.Name = "DrillBody"
	body.Transparency = 1
	plain(body)
	body.Size = Vector3.new(shot.Size * 0.9, shot.Size * 0.9, shot.Size * LONG * 0.9)
	body.CFrame = CFrame.new(tip) -- first of all: its ribbons are drawn from wherever it was before
	body.Parent = workspace.Terrain
	local wrap = FireEffects.Wrap(body, shot.Size, look, true)
	local connection: RBXScriptConnection
	local flight: Flight
	local growAt: number? = nil
	local sunkAt: number? = nil
	local fins: { { Inner: Attachment, Outer: Attachment, Trail: Trail } } = {}
	for index = 1, if low then 0 else FINS + HAIRS do
		local inner, outer = Instance.new("Attachment"), Instance.new("Attachment")
		inner.Parent, outer.Parent = body, body
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = inner, outer
		trail.Color = ColorSequence.new(look.Edge or look.Core:Lerp(look.Color, 0.35), look.Tail)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.3), NumberSequenceKeypoint.new(1, 1) })
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Lifetime = 0.8 -- it is slow
		trail.LightEmission, trail.LightInfluence, trail.Brightness = 0.25, 0, 1.15
		trail.MinLength = 0.05
		trail.Parent = body
		fins[index] = { Inner = inner, Outer = outer, Trail = trail }
	end
	-- Its whine: low and slow at first, high once it has grown.
	local voice = Instance.new("Attachment")
	voice.Parent = body
	local whine = ToolSound.new(voice, FLIGHT_REACH)
	local light = Instance.new("PointLight")
	light.Color = look.Color
	light.Range = 18
	light.Brightness = 0.5 + look.Light * 0.6
	light.Shadows = false
	light.Enabled = not low
	light.Parent = body

	local velocity = ToolConfig.GetAimedVelocity(shot, eye, point)
	local start = shot.Muzzle / shot.Speed
	local aside = tip - ToolConfig.GetShotPlace(shot, eye, velocity, start)
	-- What you see: from the tool's tip, without a corner anywhere.
	local function getShown(seconds: number): Vector3
		return ToolConfig.GetShotPlace(shot, eye, velocity, seconds) + aside * math.max(1 - (seconds - start) / JOIN, 0) ^ 2
	end
	local wound = 0 -- how far the ribbons have turned
	local flown, turned = start, 0 -- flown: seconds along its arc, which pass faster once it has grown
	local age, grownAge = 0, 0
	local before = ToolConfig.GetShotPlace(shot, eye, velocity, start)
	local sunkAge = 0
	local contact: RaycastResult? = nil
	local nextGrind, nextArc = 0, 0

	local function getSize(): number
		if not growAt then
			return shot.Size * math.min(0.3 + age * 2, 1) -- it is slow: small while it is right in front of you
		end
		-- Most of it at once, then it stands still for the impact frame, then it bursts out past its full size.
		local since = age - grownAge
		local way = if since < IMPACT.Seconds then GROWN_AT_ONCE else GROWN_AT_ONCE + (1 - GROWN_AT_ONCE) * swell((since - IMPACT.Seconds) / shot.GrowSeconds)
		return shot.Size + (shot.GrowSize - shot.Size) * way
	end
	local function draw(at: Vector3, way: Vector3, size: number, dt: number)
		-- Slow until you press; it stands still in the impact frame, then it spins as a drill should.
		turned += dt * (if not growAt then SLOW_TURNS elseif age - grownAge >= IMPACT.Seconds then TURNS else 0) * math.pi * 2
		wound += dt * (if growAt then WIND else SLOW_TURNS * 1.25) * math.pi * 2
		local frame = CFrame.lookAlong(at, way)
		for index, part in bit do
			part.Size = shapes[index] * size
			part.CFrame = frame * CFrame.Angles(0, 0, -turned)
		end
		body.Size = Vector3.new(size * 0.9, size * 0.9, size * LONG * 0.9)
		body.CFrame = frame
		whine:Update("DrillFlight", sunkAt == nil, if growAt then 1 else 0)
		local stern = body:FindFirstChild("Stern")
		if stern and stern:IsA("Attachment") then
			stern.Position = Vector3.new(0, 0, size * LONG * 0.42)
		end
		for index, fin in fins do
			local hair = index - FINS
			local turn = -wound + (if hair > 0 then (hair + 0.37) / HAIRS else index / FINS) * math.pi * 2
			local out = Vector3.new(math.cos(turn), math.sin(turn), 0) * size
			if hair > 0 then
				-- Some close to it, some further out.
				local far = 0.47 + 0.06 * (hair % 3)
				fin.Inner.Position = out * far + Vector3.new(0, 0, size * 0.36)
				fin.Outer.Position = out * (far + 0.008) + Vector3.new(0, 0, size * 0.37)
			else
				fin.Inner.Position = out * 0.52 + Vector3.new(0, 0, size * 0.3)
				fin.Outer.Position = out * 0.565 + Vector3.new(0, 0, size * 0.42)
			end
		end
	end
	local function clear()
		connection:Disconnect()
		whine:Stop()
		wrap:Stop()
		model:Destroy()
		for _, fin in fins do
			fin.Trail.Enabled = false
		end
		light.Enabled = false
		task.delay(1.4, body.Destroy, body)
	end
	local function leave()
		local index = table.find(flights, flight)
		if index then
			table.remove(flights, index)
		end
	end
	flight = {
		Owner = owner,
		Big = false,
		Grow = function()
			if flight.Big or sunkAt then
				return
			end
			flight.Big = true
			local small = getSize()
			growAt, grownAge = flown, age
			-- Everything at once, in the frame you press.
			wrap:Stop()
			body.Size = Vector3.new(shot.GrowSize * 0.9, shot.GrowSize * 0.9, shot.GrowSize * LONG * 0.9)
			wrap = FireEffects.Wrap(body, shot.GrowSize, look)
			for _, fin in fins do
				fin.Trail.Lifetime = 0.4
			end
			light.Range = 50
			light.Brightness *= 1.6
			local size = getSize()
			told.Grown(model, size / small, model:GetPivot().Position, (velocity - Vector3.new(0, shot.Gravity * flown, 0)).Unit, shot.GrowSize)
		end,
	}
	table.insert(flights, flight)
	connection = RunService.PreRender:Connect(function(dt)
		age += dt
		flown += dt * (if growAt then shot.GrowSpeed else 1)
		local size = getSize()
		if sunkAt then
			-- On the ground: it turns itself in and is gone.
			local way = (age - sunkAge) / SINK
			if way >= 1 then
				clear()
				return
			end
			local down = (velocity - Vector3.new(0, shot.Gravity * sunkAt, 0)).Unit
			draw(before + down * size * 0.6 * way, down, math.max(size * (1 - way ^ 2), 0.05), dt)
			return
		end
		local at = ToolConfig.GetShotPlace(shot, eye, velocity, flown)
		local way = at - before
		if way.Magnitude < 1e-3 then
			return
		end
		local shown = getShown(flown)
		local heading = (getShown(flown + 0.05) - shown).Unit
		if growAt then
			-- It hung in the air for the impact frame and catches up.
			local since = age - grownAge
			local late = if since < IMPACT.Seconds then 1 else 1 - math.clamp((since - IMPACT.Seconds) / CATCH_UP, 0, 1) ^ 2
			if late > 0 then
				shown = shown:Lerp(getShown(growAt), late)
			end
		end
		draw(shown, heading, size, dt)
		local ground = ShotPath.FindGround(before, at)
		if ground then
			before, sunkAt, sunkAge = ground, flown, age
			leave()
			told.Ended(ground, way.Unit, size, flight.Big)
			return
		end
		-- Where it goes into the ice and out again.
		local touched = contact ~= nil and (at - contact.Position):Dot(way) >= 0
		if touched and contact then
			told.Crossed(contact.Position, contact.Position + contact.Normal * 4, size)
		end
		local out = workspace:Raycast(at, -way, rayParams)
		if out and MeltConfig.IsIceHit(out) then
			told.Crossed(out.Position, out.Position + out.Normal * 4, size)
		end
		if touched or not contact then
			local ahead = workspace:Raycast(if touched then at else before, way / math.max(dt, 1 / 240) * LOOK_AHEAD, rayParams)
			contact = if ahead and MeltConfig.IsIceHit(ahead) then ahead else nil
		end
		if contact and age >= nextGrind then
			nextGrind = age + (if growAt then 0.1 else 0.2)
			told.Grinding(at + way.Unit * size * LONG * 0.45, at, size)
		end
		if not low and (form >= 3 or flight.Big) and age >= nextArc then
			-- Small lightning that crawls over it, never the whole thing at once.
			nextArc = age + (if flight.Big then 0.08 else 0.12)
			local frame = CFrame.lookAlong(at, way)
			local turn, along = random:NextNumber(0, 6.28), random:NextNumber(-0.7, 0.6)
			local function rim(angle: number, far: number, z: number): Vector3
				return frame * (Vector3.new(math.cos(angle) * far, math.sin(angle) * far, z) * size)
			end
			BoltEffects.Strike(rim(turn, 0.45, along), rim(turn + random:NextNumber(0.6, 1.3), random:NextNumber(0.5, 0.72), along + random:NextNumber(-0.4, 0.5)), size * 0.009 + 0.02, look.Color, look.Core, 0.18)
		end
		before = at
		if flown >= shot.Seconds then
			leave()
			clear()
		end
	end)
end

-- Is there a drill of theirs in the air that has not grown yet?
function DrillEffects.CanGrow(owner: Player): boolean
	for _, flight in flights do
		if flight.Owner == owner and not flight.Big then
			return true
		end
	end
	return false
end

-- The newest one swells up.
function DrillEffects.Grow(owner: Player)
	for index = #flights, 1, -1 do
		if flights[index].Owner == owner and not flights[index].Big then
			flights[index].Grow()
			return
		end
	end
end

return DrillEffects
