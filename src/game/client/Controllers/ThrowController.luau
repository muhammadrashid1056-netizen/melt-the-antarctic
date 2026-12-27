--!strict
-- ThrowController: draws thrown weapons (yours and everyone else's) and asks the server to throw or call back yours
-- (ThrowService). Your own throw shows at once; the server's answer then puts its end right. Only looks: the server breaks the ice.
-- A thrown weapon tumbles along its arc (Util/ToolThrow), sticks where it lands, and tumbles back to its owner's hand. You can
-- call it back at any moment. No two throws look the same: the tilt, the speed of the tumbling and the bow of the way back differ
-- a little. That is only drawn; what breaks follows the true way. Low Performance: no trail, sparks or light.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ShotPath = require(ReplicatedStorage.Shared.Util.ShotPath)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ToolModels = require(Shared.Util.ToolModels)
local ToolThrow = require(Shared.Util.ToolThrow)
local CameraController = require(script.Parent.CameraController)
local CrackController = require(script.Parent.CrackController)
local CrystalEffects = require(script.Parent.CrystalEffects)
local IceBreakController = require(script.Parent.IceBreakController)
local LobEffects = require(script.Parent.LobEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)
local ViewmodelController = require(script.Parent.ViewmodelController)

local ThrowController = {}

local player = Players.LocalPlayer

local SPIN = 15 -- radians per second in the air, more or less
local STUCK = math.rad(115) -- how far it has tumbled over when the blade sticks in the ground
local STUCK_VARY = math.rad(12)
local TILT = math.rad(20) -- it may tumble a little to one side
local BLEND = 0.13 -- seconds from the hand's hold to the tumbling
local LOOK_AHEAD = 0.25 -- seconds
local SETTLE = 0.45 -- the last share of the way back, in which the handle turns into the hand
local BOW = 2.4 -- studs to the side on the way back
local MIDDLE = 1.1 -- studs from the grip to the spot it tumbles around
local JOIN = 12 -- how fast it glides from the hand onto its arc
local IN_ICE_EVERY = 0.07 -- seconds between two puffs while it goes through ice
local ANSWER_SECONDS = 2 -- your throw is taken back if the server has not answered by then
local MAX_SECONDS = 14
local SWISH_EVERY = 0.3
local RING_EVERY = 0.5 -- seconds between two rings of one flight

type Flight = {
	Owner: Player,
	Tool: ToolConfig.Tool,
	Throw: ToolConfig.Throw,
	Model: Model,
	Form: number,
	State: string, -- "Out", "Wait" or "Back"
	Path: ToolThrow.Path,
	Time: number, -- seconds on the way there, or on the way back
	Back: ToolThrow.Back?,
	Contact: RaycastResult?, -- the ice it touches next
	Facing: Vector3, -- flat
	Aside: Vector3, -- from its arc: it leaves from the hand, not from the eye
	Place: Vector3,
	Held: CFrame, -- how the hand held it when it left, or how it stuck when it was called
	Side: number, -- -1 to 1: its own tilt and bow
	Spin: number,
	Stuck: number,
	StuckAt: number,
	Shown: CFrame,
	Started: number,
	Turned: number,
	Answered: boolean,
	NextPuff: number,
	NextSwish: number,
	NextRing: number,
}

local flights: { [Player]: Flight } = {}
local held = false -- your own is back in the hand, though the server may not have said so yet
local throwRemote: RemoteEvent

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

-- Where the owner's hand is.
local function getHand(owner: Player): Vector3?
	if owner == player and CameraController.IsFirstPerson() then
		return ViewmodelController.GetGrip().Position
	end
	local character = owner.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("HumanoidRootPart"))
	return if hand and hand:IsA("BasePart") then hand.Position else nil
end

local function buildModel(toolId: string, form: number, look: WeaponLookConfig.Form, place: Vector3): Model
	local model = ToolModels.Build(toolId, form)
	model.Name = "ThrownTool"
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
	local handle = model.PrimaryPart
	local tip = model:FindFirstChild("Tip", true)
	local top, low = model:FindFirstChild("EdgeTop", true), model:FindFirstChild("EdgeLow", true)
	if handle and tip and tip:IsA("Attachment") and not isLow() then
		if top and low and top:IsA("Attachment") and low:IsA("Attachment") then
			-- The edge draws a sharp ribbon.
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = top, low
			trail.Color = ColorSequence.new(look.Color:Lerp(look.Core, 0.3), look.Color)
			trail.Transparency = NumberSequence.new(0.55, 1)
			trail.WidthScale = NumberSequence.new(1, 0)
			trail.Lifetime = 0.14 + 0.04 * form
			trail.LightEmission = 0
			trail.LightInfluence = 0
			trail.Parent = handle
		end

		local light = Instance.new("PointLight")
		light.Color = look.Color
		light.Range = 10
		light.Brightness = look.Light * 0.35
		light.Shadows = false
		light.Parent = tip
	end
	model:PivotTo(CFrame.new(place))
	model.Parent = workspace.Terrain
	return model
end

local function finish(flight: Flight, caught: boolean)
	flights[flight.Owner] = nil
	held = if flight.Owner == player then caught else held
	for _, item in flight.Model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Transparency = 1
		elseif item:IsA("ParticleEmitter") or item:IsA("PointLight") then
			item.Enabled = false
		end
	end
	task.delay(0.5, function()
		flight.Model:Destroy() -- after its trail
	end)
	if caught then
		SoundController.Play("AxeCatch", flight.Place)
		if flight.Owner == player then
			ViewmodelController.SetEmpty(false) -- in the same frame, so it is never out of sight
			ViewmodelController.Catch()
			CameraController.Shake(0.11, 0.22)
		end
	end
end

-- It turns round, wherever it is now.
local function callBack(flight: Flight)
	if flight.State == "Back" then
		return
	end
	local hand = getHand(flight.Owner) or flight.Place
	local flying = if flight.State == "Out" then ToolThrow.GetVelocity(flight.Path, flight.Time) else nil
	flight.Place = flight.Shown * Vector3.new(0, MIDDLE, 0)
	flight.Back = ToolThrow.GetBack(flight.Throw, flight.Place, hand, flying)
	flight.State = "Back"
	flight.Time = 0
	flight.Held = flight.Shown
	flight.Side = -flight.Side
	flight.Contact = nil
end

local function launch(owner: Player, toolId: string, path: ToolThrow.Path): Flight?
	local tool = ToolConfig.Tools[toolId]
	local throw = tool and tool.Throw
	if not throw then
		return nil
	end
	local old = flights[owner]
	if old then
		finish(old, false)
	end
	if owner == player then
		held = false
	end
	local form = ToolConfig.GetPlayerForm(owner, toolId)
	local look = WeaponLookConfig.Get(toolId, form, tool.FlameColor)
	local hand = getHand(owner) or path.From
	local grip = if owner == player and CameraController.IsFirstPerson() then ViewmodelController.GetGrip() else CFrame.lookAlong(hand, path.Velocity)
	local side = (0.35 + math.random() * 0.65) * (if math.random() < 0.5 then -1 else 1)
	local flight: Flight = {
		Owner = owner,
		Tool = tool,
		Throw = throw,
		Model = buildModel(toolId, form, look, hand),
		Form = form,
		State = "Out",
		Path = path,
		Time = 0,
		Back = nil,
		Contact = nil,
		Facing = Vector3.new(path.Velocity.X, 0, path.Velocity.Z),
		Aside = hand - path.From,
		Place = hand,
		Held = grip,
		Side = side,
		Spin = SPIN * (0.85 + math.random() * 0.35),
		Stuck = STUCK + (math.random() * 2 - 1) * STUCK_VARY,
		StuckAt = 0,
		Shown = grip,
		Started = os.clock(),
		Turned = 0,
		Answered = owner ~= player,
		NextPuff = 0,
		NextSwish = 0,
		NextRing = 0,
	}
	flights[owner] = flight
	SoundController.Play("AxeSwing", hand)
	return flight
end

-- It goes into or through ice between two places.
local function strike(flight: Flight, before: Vector3, place: Vector3, now: number, dt: number)
	local way = place - before
	if way.Magnitude < 0.01 then
		return
	end
	-- The server breaks the ice as it is touched, or a moment early. So the next ice is looked up ahead of time.
	local hit: RaycastResult? = nil
	local next = flight.Contact
	if next and (place - next.Position):Dot(way) >= 0 then
		hit = next
		flight.Contact = nil
	end
	if not flight.Contact then
		local from = if hit then place else before
		local ahead = workspace:Raycast(from, way / math.max(dt, 1 / 240) * LOOK_AHEAD, rayParams)
		flight.Contact = if ahead and MeltConfig.IsIceHit(ahead) then ahead else nil
	end
	if hit then
		CrackController.Hit(hit.Position, before, true)
		IceBreakController.Chip(hit.Position, before, 4)
		MeltEffectsController.Burst(hit.Position)
		SoundController.Play("AxeHit", hit.Position)
		if now >= flight.NextRing then
			flight.NextRing = now + RING_EVERY
			local look = WeaponLookConfig.Get(flight.Tool.Id, flight.Form, flight.Tool.FlameColor)
			LobEffects.Ring(hit.Position, hit.Normal, 4 + flight.Form, look.Color, flight.Form)
			CrystalEffects.Star(hit.Position, hit.Normal, 2.4 + flight.Form * 0.5, look.Color, look.Core)
			CrystalEffects.Shards(hit.Position, hit.Normal, 5 + flight.Form, look.Color, look.Core)
		end
		if flight.Owner == player then
			CameraController.Shake(0.05, 0.15)
		end
	elseif now >= flight.NextPuff and MeltConfig.IsIce(place, Enum.Material.Air) then
		-- Inside the field's box; only where there really is ice right here.
		local back = workspace:Raycast(place, -way.Unit * 6, rayParams)
		if back and MeltConfig.IsIceHit(back) then
			flight.NextPuff = now + IN_ICE_EVERY
			MeltEffectsController.Crack(back.Position)
			IceBreakController.Chip(back.Position, before, 2)
		end
	end
end

local function move(flight: Flight, dt: number, now: number)
	local before = flight.Place
	flight.Time += dt
	flight.Aside *= math.exp(-JOIN * dt)
	if flight.State == "Out" then
		local path = flight.Path
		if flight.Time >= path.Seconds then
			flight.Time = path.Seconds
			flight.Aside = Vector3.zero
			flight.State = "Wait"
		end
		flight.Place = ToolThrow.GetPlace(path, flight.Time) + flight.Aside
		-- Tumbles head over handle, so that the blade is in front when it lands.
		flight.Turned = flight.Stuck - flight.Spin * (path.Seconds - flight.Time)
		strike(flight, before, flight.Place, now, dt)
		if flight.State == "Wait" then
			flight.StuckAt = now
			if ShotPath.IsIceNear(flight.Place, 4) then
				IceBreakController.Shatter(flight.Place - Vector3.yAxis * 0.5, 3)
			end
			local look = WeaponLookConfig.Get(flight.Tool.Id, flight.Form, flight.Tool.FlameColor)
			SoundController.Play("AxeHit", flight.Place)
			CrystalEffects.Star(flight.Place - Vector3.yAxis, Vector3.yAxis, 2 + flight.Form * 0.4, look.Color, look.Core)
			CrystalEffects.Shards(flight.Place - Vector3.yAxis, Vector3.yAxis, 6, look.Color, look.Core)
			if flight.Owner == player then
				CameraController.Shake(0.08, 0.2)
			end
		end
	elseif flight.State == "Back" then
		local hand = getHand(flight.Owner)
		local back = flight.Back
		if not back or not hand or (hand - flight.Place).Magnitude > 250 then
			finish(flight, false)
			return
		end
		if flight.Time >= back.Seconds then
			flight.Place = hand
			finish(flight, true)
			return
		end
		-- In first person it always comes in from where you look, a little from the right: never through your back.
		local front: Vector3? = nil
		if flight.Owner == player and CameraController.IsFirstPerson() then
			local camera = workspace.CurrentCamera.CFrame
			front = (camera.LookVector + camera.RightVector * 0.18 + camera.UpVector * 0.08).Unit
		end
		flight.Place = ToolThrow.GetBackPlace(back, hand, flight.Time, front)
		strike(flight, before, flight.Place, now, dt)
	end
	if flight.State ~= "Wait" and now >= flight.NextSwish then
		flight.NextSwish = now + SWISH_EVERY
		SoundController.Play("AxeSwing", flight.Place, 0.6)
	end
	local facing = if flight.Facing.Magnitude > 0.1 then CFrame.lookAlong(flight.Place, flight.Facing) else CFrame.new(flight.Place)
	local turned = flight.Turned
	if flight.State == "Wait" then
		-- The handle quivers after it struck.
		local since = now - flight.StuckAt
		turned += 0.17 * math.exp(-8 * since) * math.sin(since * 42)
	end
	local shown = facing * CFrame.Angles(0, 0, flight.Side * TILT) * CFrame.Angles(-turned, 0, 0) * CFrame.new(0, -MIDDLE, 0)
	if flight.State == "Out" then
		-- Out of the hold it had, without a jump.
		local way = math.min(flight.Time / BLEND, 1)
		shown = flight.Held.Rotation:Lerp(shown.Rotation, way * way * (3 - 2 * way)) + flight.Held.Position:Lerp(shown.Position, way)
	end
	local back = flight.Back
	if flight.State == "Back" and back then
		-- It tumbles a whole number of times and slows down, so that the handle turns right into the hand.
		local way = flight.Time / back.Seconds
		local hold = if flight.Owner == player and CameraController.IsFirstPerson() then ViewmodelController.GetGrip() else CFrame.lookAlong(flight.Place, -flight.Facing)
		local turns = math.max(math.round(back.Seconds * flight.Spin / (math.pi * 2)), 1)
		local rest = 1 - way
		local turning = hold.Rotation * CFrame.Angles(0, 0, flight.Side * TILT * rest) * CFrame.Angles(-turns * math.pi * 2 * rest ^ 1.6, 0, 0)
		local out = math.min(flight.Time / (BLEND * 1.5), 1)
		turning = flight.Held.Rotation:Lerp(turning, out * out * (3 - 2 * out))
		-- It turns round its middle, and at the end round the grip.
		local home = math.clamp((way - (1 - SETTLE)) / SETTLE, 0, 1)
		local middle = MIDDLE * (1 - home * home * (3 - 2 * home))
		local across = (hold.Position - back.From):Cross(Vector3.yAxis)
		local bow = if across.Magnitude > 0.1 then across.Unit * (flight.Side * math.min(BOW, across.Magnitude * 0.1) * math.sin(way * math.pi) ^ 2) else Vector3.zero
		shown = turning * CFrame.new(0, -middle, 0) + flight.Place + bow
		local trail = flight.Model:FindFirstChildWhichIsA("Trail", true)
		if trail and way > 0.82 then
			trail.Enabled = false -- not in your face
		end
	end
	flight.Shown = shown
	flight.Model:PivotTo(shown)
	if now - flight.Started > MAX_SECONDS or (not flight.Answered and now - flight.Started > ANSWER_SECONDS) then
		finish(flight, false)
	end
end

-- Your own throw ---------------------------------------------------------------------------------------------------------

function ThrowController.IsOut(toolId: string): boolean
	local flight = flights[player]
	return (flight ~= nil and flight.Tool.Id == toolId) or (not held and player:GetAttribute("ToolOut") == toolId)
end

-- On its way back to your hand.
function ThrowController.IsComing(): boolean
	local flight = flights[player]
	return flight ~= nil and flight.State == "Back"
end

-- 0 = just caught, 1 = ready again.
function ThrowController.GetReady(toolId: string): number
	local tool = ToolConfig.Tools[toolId]
	local throw = tool and tool.Throw
	local at = player:GetAttribute("ThrowReadyAt")
	if not throw or type(at) ~= "number" then
		return 1
	end
	return math.clamp(1 - (at - workspace:GetServerTimeNow()) / throw.Cooldown, 0, 1)
end

function ThrowController.CanThrow(toolId: string): boolean
	local tool = ToolConfig.Tools[toolId]
	local level = player:GetAttribute("ToolLevel_" .. toolId)
	return tool ~= nil and tool.Throw ~= nil and type(level) == "number" and level >= tool.Throw.FromLevel
end

-- Throws the weapon at `target`, or calls it back if it is out.
function ThrowController.Use(toolId: string, eye: Vector3, target: Vector3)
	local flight = flights[player]
	if flight then
		-- At any moment: the server gets the throw before the call, so there is no need to wait for its answer.
		if flight.State ~= "Back" then
			throwRemote:FireServer(nil)
			callBack(flight)
		end
		return
	end
	if not ThrowController.CanThrow(toolId) or player:GetAttribute("ToolOut") ~= nil or ThrowController.GetReady(toolId) < 1 then
		return
	end
	local throw = ToolConfig.Tools[toolId].Throw :: ToolConfig.Throw
	local form = ToolConfig.GetPlayerForm(player, toolId)
	launch(player, toolId, ToolThrow.GetPath(eye, target, throw, form))
	throwRemote:FireServer(target)
end

function ThrowController.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	throwRemote = remotes:WaitForChild("ThrowTool") :: RemoteEvent
	rayParams.FilterDescendantsInstances = { workspace:WaitForChild("Zones"), workspace.Terrain };
	(remotes:WaitForChild("ToolThrown") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, toolId: string, from: Vector3, velocity: Vector3, seconds: number)
		local tool = ToolConfig.Tools[toolId]
		if not owner or not tool or not tool.Throw then
			return
		end
		local path: ToolThrow.Path = { From = from, Velocity = velocity, Gravity = tool.Throw.Gravity, Seconds = seconds }
		local flight = flights[owner]
		if owner == player and flight then
			flight.Answered = true
			if flight.State == "Out" then
				-- The server's arc may start a little elsewhere: glide over to it.
				flight.Aside = flight.Place - ToolThrow.GetPlace(path, flight.Time)
				flight.Path = path
			end
		else
			launch(owner, toolId, path)
		end
	end);
	(remotes:WaitForChild("ToolCalled") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, place: Vector3?)
		local flight = owner and flights[owner]
		if not flight then
			return
		end
		if not place then
			if not flight.Answered then
				finish(flight, false) -- the server said no
			end
			return
		end
		callBack(flight)
	end)
	Players.PlayerRemoving:Connect(function(owner)
		local flight = flights[owner]
		if flight then
			finish(flight, false)
		end
	end)
	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for _, flight in flights do
			move(flight, dt, now)
		end
	end)
end

return ThrowController
