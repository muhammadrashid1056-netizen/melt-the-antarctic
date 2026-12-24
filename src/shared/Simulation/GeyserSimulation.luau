--!strict
-- Riding the geyser under Server Authority. Runs on BOTH the server and the client, like PitClimbSimulation.
--
-- Standing in the vent when it erupts lifts you to GeyserConfig.Top, holds you there a moment, and lets you glide down,
-- steering with the normal move controls. Falling into the crevice later is slowed down too.
-- State, on the HumanoidRootPart so it rolls back: GeyserPhase (see Phases) and GeyserSince (time() it began).
-- Inside the simulation: no yielding, no random, no cosmetics. GeyserController shows the effects from the attributes.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GeyserConfig = require(script.Parent.Parent.Config.GeyserConfig)

local GeyserSimulation = {}

GeyserSimulation.Phases = { None = 0, Rise = 1, Hang = 2, Glide = 3, Float = 4 }
local PHASES = GeyserSimulation.Phases
local FLAT = Vector3.new(1, 0, 1)
local STANDING = 4.3 -- studs from the middle of the root to the ground, a little more than when standing (avatars differ)

local function isOpen(): boolean
	local zones = Workspace:FindFirstChild("Zones")
	local folder = zones and zones:FindFirstChild(`Zone{GeyserConfig.Zone}`)
	return folder ~= nil and folder:GetAttribute("GeyserOpen") == true
end

local function inVent(position: Vector3): boolean
	local off = position - GeyserConfig.Vent
	return (off * FLAT).Magnitude < GeyserConfig.CatchRadius and off.Y > -GeyserConfig.CatchBelow and off.Y < GeyserConfig.CatchAbove
end

local function inCrevice(position: Vector3): boolean
	local low, high = GeyserConfig.CreviceLow, GeyserConfig.CreviceHigh
	return position.X > low.X and position.X < high.X and position.Y > low.Y and position.Y < high.Y and position.Z > low.Z and position.Z < high.Z
end

local function landed(character: Model, position: Vector3): boolean
	local params = RaycastParams.new() -- also hits water
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	return Workspace:Raycast(position, Vector3.new(0, -STANDING, 0), params) ~= nil
end

-- Steered speed over the ground, which never leads out of the landing area.
local function steer(current: Vector3, wanted: Vector3, position: Vector3, dt: number): Vector3
	local flat = current * FLAT
	flat += (wanted - flat) * math.min(dt * GeyserConfig.GlideTurn, 1)
	local middle, half = GeyserConfig.GetGlideLane(position.Z)
	local off = position.X - middle
	-- Outside the lane (it narrows and bends): drift back into it.
	local x = if off < -half then math.max(flat.X, math.min(-half - off, 1) * GeyserConfig.GlideSteer)
		elseif off > half then math.min(flat.X, -math.min(off - half, 1) * GeyserConfig.GlideSteer)
		else flat.X
	local z = if (position.Z < GeyserConfig.GlideFrom and flat.Z < 0) or (position.Z > GeyserConfig.GlideTo and flat.Z > 0) then 0 else flat.Z
	return Vector3.new(x, 0, z)
end

local function stepPlayer(character: Model, root: BasePart, open: boolean, dt: number)
	local now = time()
	local phase = root:GetAttribute("GeyserPhase")
	local since = root:GetAttribute("GeyserSince")
	if type(phase) ~= "number" or type(since) ~= "number" then
		phase, since = PHASES.None, 0
	end
	local phaseNow, sinceNow = phase :: number, since :: number
	local position, speed = root.Position, root.AssemblyLinearVelocity

	if phaseNow == PHASES.None then
		if open and inVent(position) and now % GeyserConfig.Every < GeyserConfig.CatchSeconds then
			phaseNow, sinceNow = PHASES.Rise, now
		elseif speed.Y < -GeyserConfig.FloatFrom and inCrevice(position) then
			phaseNow, sinceNow = PHASES.Float, now
		else
			return
		end
	end

	local elapsed = now - sinceNow
	local manager = character:FindFirstChildOfClass("ControllerManager")
	local way = if manager then manager.MovingDirection * FLAT else Vector3.zero
	local flat, up = Vector3.zero, 0
	if phaseNow == PHASES.Rise then
		local left = math.max(GeyserConfig.Top - position.Y, 0)
		up = math.min(GeyserConfig.RiseSpeed, math.sqrt(2 * GeyserConfig.RiseSlowing * left) + 3) * math.clamp(elapsed / 0.3, 0.3, 1)
		flat = (GeyserConfig.Vent - position) * FLAT * GeyserConfig.PullToMiddle
		if left < 1.5 or elapsed > 8 then
			phaseNow, sinceNow = PHASES.Hang, now
		end
	elseif phaseNow == PHASES.Hang then
		up = 2 - 4 * elapsed / GeyserConfig.HangSeconds
		if elapsed > GeyserConfig.HangSeconds then
			phaseNow, sinceNow = PHASES.Glide, now
		end
	elseif phaseNow == PHASES.Glide then
		up = -math.min(2 + elapsed * 8, GeyserConfig.GlideSpeed)
		flat = steer(speed, Vector3.new(0, 0, GeyserConfig.GlideDrift) + way * GeyserConfig.GlideSteer, position, dt)
	else
		up = math.max(-GeyserConfig.FloatSpeed, speed.Y)
		flat = steer(speed, way * GeyserConfig.FloatSteer, position, dt)
	end
	-- Standing still although it should be falling: something holds the player up that the ray missed, like an edge.
	local held = phaseNow >= PHASES.Glide and elapsed > 1 and math.abs(speed.Y) < 1
	if held or (phaseNow >= PHASES.Glide and landed(character, position)) or elapsed > GeyserConfig.LongestFlight then
		phaseNow, sinceNow = PHASES.None, now
	else
		-- Gravity takes its share of this step afterwards.
		root.AssemblyLinearVelocity = Vector3.new(flat.X, up + Workspace.Gravity * dt, flat.Z)
	end
	root:SetAttribute("GeyserPhase", phaseNow)
	root:SetAttribute("GeyserSince", sinceNow)
end

local function step(dt: number)
	local open = isOpen()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") and RunService:GetPredictionStatus(root) ~= Enum.PredictionStatus.None then
			stepPlayer(character, root, open, dt)
		end
	end
end

function GeyserSimulation.Start()
	RunService:BindToSimulation(step)
end

return GeyserSimulation
