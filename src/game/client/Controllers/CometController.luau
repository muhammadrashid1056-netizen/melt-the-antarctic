--!strict
-- CometController: the Star Heart in flight, yours and everyone else's. Yours flies at once and follows your aim (Util/ToolComet,
-- the same sums as the server's); the others follow what the server sends. Only looks: ShotService breaks the ice.
-- Thrown with a tap it flies straight to the spot and bursts there; while the special button is held you steer it.
-- When you let go it draws together for as long as the message takes, and bursts as the ice breaks. Its glow and a thin outline show it inside thick ice.
-- Its look is StarOrb. Low Performance: no light.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ToolWait = require(Shared.Util.ToolWait)
local ShotPath = require(ReplicatedStorage.Shared.Util.ShotPath)
local ViewConfig = require(Shared.Config.ViewConfig)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ToolComet = require(Shared.Util.ToolComet)
local CameraController = require(script.Parent.CameraController)
local CrackController = require(script.Parent.CrackController)
local CrystalEffects = require(script.Parent.CrystalEffects)
local IceBreakController = require(script.Parent.IceBreakController)
local LobEffects = require(script.Parent.LobEffects)
local HapticController = require(script.Parent.HapticController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)
local StarOrb = require(script.Parent.StarOrb)
local ToolPoseController = require(script.Parent.ToolPoseController)

local CometController = {}

-- Yours: it draws together now, and it burst (ToolController moves the arm).
CometController.OnLetGo = nil :: (() -> ())?
CometController.OnBurst = nil :: ((Vector3) -> ())?
CometController.OnCharged = nil :: (() -> ())?

local player = Players.LocalPlayer

local TOOL = "SolarLens" -- the orb's id, from the tool it once replaced
local SIZE = 2.25 -- studs across
local HAND_SIZE = ViewConfig.Orb.Size -- when it leaves the hand
local STEER_EVERY = 1 / 20 -- seconds between two messages about your aim
local TAP = 0.3 -- seconds: let go sooner, and it flies on to the spot by itself
local STRAIGHT_LONGEST = 1.7 -- seconds it flies by itself
local NEAR = 3 -- studs from the spot that count as there
local TOUCH = 9 -- studs ahead that it already melts
local TOUCH_EVERY = 0.11
local ANSWER_SECONDS = 2

type Flight = {
	Owner: Player,
	Config: ToolConfig.Comet,
	Form: number,
	Look: WeaponLookConfig.Form,
	State: ToolComet.State,
	Target: Vector3,
	Aside: Vector3, -- it leaves from the hand, not from the eye
	Flown: number,
	Steered: boolean, -- it follows your aim; otherwise it flies straight to the target
	Charged: boolean,
	BurstIn: number?, -- seconds until it bursts
	Gather: number, -- seconds it draws together before that
	Orb: StarOrb.StarOrb,
	Seen: number, -- os.clock of the last news about someone else's
	NextSteer: number,
	NextTouch: number,
}

local flights: { [Player]: Flight } = {}
local readyAt = 0 -- os.clock
local chargeFrom: number? = nil -- os.clock: since when the one in your hand is being charged
local chargeShown = 0
local cometRemote: RemoteEvent
local chargeRemote: RemoteEvent
local steerRemote: UnreliableRemoteEvent

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function remove(flight: Flight)
	if flights[flight.Owner] == flight then
		flights[flight.Owner] = nil
	end
	flight.Orb:Destroy()
	flight.Owner:SetAttribute("OrbOut", nil) -- on this client only, for the orb in their hand
end

local function launch(owner: Player, eye: Vector3, tip: Vector3, target: Vector3, charged: boolean): Flight?
	local tool = ToolConfig.Tools[TOOL]
	local config = tool.Comet
	if not config then
		return nil
	end
	local old = flights[owner]
	if old then
		remove(old)
	end
	local form = ToolConfig.GetPlayerForm(owner, TOOL)
	local look = WeaponLookConfig.Get(TOOL, form, tool.FlameColor)
	local low = isLow()
	local orb = StarOrb.new(look, form)
	orb:SetOn(true)
	local core = orb:GetCore()
	if not low then
		local light = Instance.new("PointLight")
		light.Color = look.Color
		light.Range = 20
		light.Brightness = 0.4 + look.Light * 0.6
		light.Shadows = false
		light.Parent = core
	end
	if owner == player then
		-- Shows where it is behind ice and walls.
		local outline = Instance.new("Highlight")
		outline.FillTransparency = 1
		outline.OutlineColor = look.Color:Lerp(look.Core, 0.3)
		outline.OutlineTransparency = 0.45
		outline.Parent = core
	end
	owner:SetAttribute("OrbOut", true)
	local flight: Flight = {
		Owner = owner,
		Config = config,
		Form = form,
		Look = look,
		State = ToolComet.new(eye, target),
		Target = target,
		Aside = tip - eye,
		Flown = 0,
		Steered = false,
		Charged = charged,
		BurstIn = nil,
		Gather = 0.1,
		Orb = orb,
		Seen = os.clock(),
		NextSteer = 0,
		NextTouch = 0,
	}
	flights[owner] = flight
	SoundController.Play("CometLaunch", tip)
	return flight
end

local function burst(flight: Flight, place: Vector3, charged: boolean)
	local look, config = flight.Look, flight.Config
	remove(flight)
	local radius = ToolComet.GetBurstRadius(config, flight.Form, charged)
	StarOrb.Burst(place, radius, look, flight.Form)
	CrystalEffects.Drops(place, Vector3.yAxis, 12, 0.35 + radius * 0.03, look.Tail, look.Color) -- goo that is flung off
	if ShotPath.IsIceNear(place, radius * 1.2) then
		MeltEffectsController.Burst(place)
		IceBreakController.Shatter(place, 7)
	end
	SoundController.Play("CometBurst", place)
	if flight.Owner == player then
		CameraController.Shake(if charged then 0.2 else 0.1, if charged then 0.4 else 0.25)
		HapticController.Blast(0.4, 0.5)
		if CometController.OnBurst then
			CometController.OnBurst(place)
		end
	end
	if flight.Form >= 4 then
		-- Small stars fall down in a ring.
		for _, star in ToolComet.GetStars(config, place) do
			LobEffects.Throw(place, star, config.StarSeconds, { Model = "StarSeed", Size = 1.5, Height = 5, Look = look, Tail = 1.6 }, function()
				StarOrb.Burst(star, config.StarRadius * 1.2, look, flight.Form, true)
				if ShotPath.IsIceNear(star, config.StarRadius * 1.2) then
					MeltEffectsController.Crack(star)
				end
				SoundController.Play("SparkPop", star)
			end)
		end
	end
end

-- Draws together before it bursts.
local function startBurst(flight: Flight)
	if flight.BurstIn then
		return
	end
	local ping = math.min(player:GetNetworkPing(), ToolConfig.MostPing)
	flight.BurstIn = ping + ToolConfig.ShowSeconds + ToolConfig.CutSeconds
	flight.Gather = flight.BurstIn :: number
	readyAt = os.clock() + ToolWait.Get(player, flight.Config.Cooldown)
	cometRemote:FireServer(false, flight.State.Place)
	if CometController.OnLetGo then
		CometController.OnLetGo()
	end
end

local function draw(flight: Flight, _: number)
	local state = flight.State
	local left = flight.BurstIn
	local gather = if left then 1 - math.clamp(left / flight.Gather, 0, 1) else 0
	-- It grows out of the hand's size as it flies off.
	local grown = 1 - (1 - math.min(flight.Flown / 0.4, 1)) ^ 2
	local full = SIZE * (1 + 0.1 * (flight.Form - 1))
	local at = state.Place + flight.Aside * math.max(1 - flight.Flown / 0.35, 0)
	local speed = state.Velocity.Magnitude
	local flow = if speed > 1 then -state.Velocity.Unit * full * math.min(speed / 40, 1.1) else Vector3.new(0, full * 0.1, 0)
	flight.Orb:Set(at, HAND_SIZE + (full - HAND_SIZE) * grown, { Flow = flow * grown, Gather = gather, Charge = if flight.Charged then 1 else 0 })
end

-- Ice it is about to eat: cracks, chips and steam.
local function touch(flight: Flight, now: number)
	if now < flight.NextTouch or flight.State.Velocity.Magnitude < 0.5 then
		return
	end
	flight.NextTouch = now + TOUCH_EVERY
	local from = flight.State.Place
	local hit = workspace:Raycast(from, flight.State.Velocity.Unit * TOUCH, rayParams)
	if hit and MeltConfig.IsIceHit(hit) then
		CrackController.Hit(hit.Position, from)
		IceBreakController.Chip(hit.Position, from, 2)
		MeltEffectsController.Melt(hit.Position, true, 0.9)
		SoundController.Play("MeltHit", hit.Position)
	end
end

local function getEye(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0) else nil
end

local function stepOwn(flight: Flight, dt: number, now: number)
	local eye = getEye()
	if not eye or player:GetAttribute("EquippedTool") ~= TOOL then
		startBurst(flight)
	elseif not flight.BurstIn then
		ToolComet.Step(flight.Config, flight.State, ToolComet.Limit(flight.Config, eye, flight.Target), dt)
		if not flight.Steered then
			if flight.Flown >= STRAIGHT_LONGEST or (flight.State.Place - flight.Target).Magnitude < NEAR then
				startBurst(flight)
			end
		elseif flight.Flown >= flight.Config.Seconds then
			startBurst(flight)
		elseif now >= flight.NextSteer then
			flight.NextSteer = now + STEER_EVERY
			steerRemote:FireServer(flight.Target)
		end
	end
	local left = flight.BurstIn
	if left then
		left -= dt
		flight.BurstIn = left
		if left <= 0 then
			burst(flight, flight.State.Place, flight.Charged)
			return
		end
	end
	touch(flight, now)
	draw(flight, now)
end

-- For ToolController ----------------------------------------------------------------------------------------------------

function CometController.IsOut(): boolean
	return flights[player] ~= nil
end

-- Is it held and steered now?
function CometController.IsSteered(): boolean
	local flight = flights[player]
	return flight ~= nil and flight.Steered and not flight.BurstIn
end

function CometController.GetPlace(): Vector3?
	local flight = flights[player]
	return if flight then flight.State.Place else nil
end

-- 0 to 1, of the one that is out or else of the one in your hand; at 1 it is charged.
function CometController.GetCharge(): number
	local flight = flights[player]
	return if flight then (if flight.Charged then 1 else 0) else chargeShown
end

-- Every frame. `held`: charges the one in your hand. Once it is charged it stays so until it is thrown; let go sooner and it
-- fades again.
function CometController.Charge(held: boolean, dt: number)
	local config = ToolConfig.Tools[TOOL].Comet :: ToolConfig.Comet
	local usable = player:GetAttribute("EquippedTool") == TOOL and not flights[player] and CometController.GetReady() >= 1
	if chargeFrom then
		local before = chargeShown
		local charge = math.clamp((os.clock() - chargeFrom) / config.ChargeSeconds, 0, 1)
		if not usable or (not held and charge < 1) then
			chargeFrom = nil
			chargeRemote:FireServer(false)
			return
		end
		chargeShown = math.max(charge, math.min(before, 0.99))
		if charge >= 1 and before < 1 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			SoundController.Play("OrbCharged", if root and root:IsA("BasePart") then root.Position else Vector3.zero)
			if CometController.OnCharged then
				CometController.OnCharged()
			end
		end
	elseif held and usable and ToolComet.CanCharge(config, ToolConfig.GetPlayerForm(player, TOOL)) then
		chargeFrom = os.clock()
		chargeRemote:FireServer(true)
	else
		chargeShown = math.max(chargeShown - dt * 3, 0)
	end
end

-- 0 = it just burst, 1 = ready.
function CometController.GetReady(): number
	local config = ToolConfig.Tools[TOOL].Comet :: ToolConfig.Comet
	return math.clamp(1 - (readyAt - os.clock()) / ToolWait.Get(player, config.Cooldown), 0, 1)
end

function CometController.GetLeft(): number
	local flight = flights[player]
	return if flight then math.clamp(1 - flight.Flown / flight.Config.Seconds, 0, 1) else 0
end

function CometController.Launch(eye: Vector3, tip: Vector3, target: Vector3): boolean
	local charged = chargeFrom ~= nil and chargeShown >= 1
	if flights[player] or CometController.GetReady() < 1 or not launch(player, eye, tip, target, charged) then
		return false
	end
	chargeFrom, chargeShown = nil, 0 -- the server ends it too
	cometRemote:FireServer(true, target, charged)
	return true
end

-- Every frame while it is out: where you aim, and whether you steer. Taking over one that flies by itself works too; letting go
-- lets it burst.
function CometController.Steer(target: Vector3, held: boolean)
	local flight = flights[player]
	if not flight or flight.BurstIn then
		return
	end
	if held then
		flight.Steered = true
		flight.Target = target
	elseif flight.Steered then
		flight.Steered = false
		if flight.Flown > TAP then
			startBurst(flight)
		end
	end
end

function CometController.Start()
	task.spawn(StarOrb.Preload)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	cometRemote = remotes:WaitForChild("Comet") :: RemoteEvent
	chargeRemote = remotes:WaitForChild("CometCharge") :: RemoteEvent
	steerRemote = remotes:WaitForChild("CometSteer") :: UnreliableRemoteEvent
	rayParams.FilterDescendantsInstances = { workspace:WaitForChild("Zones"), workspace.Terrain };
	(remotes:WaitForChild("CometState") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, state: string, place: Vector3?, charged: boolean?)
		local flight = owner and flights[owner]
		if owner == player then
			if flight and state == "No" then
				remove(flight)
			elseif flight and state == "Burst" and not flight.BurstIn and place then
				burst(flight, place, charged == true) -- the server ended it
				readyAt = os.clock() + ToolWait.Get(player, flight.Config.Cooldown)
			end
		elseif owner and state == "Start" and place then
			launch(owner, place, place, place + Vector3.zAxis, charged == true)
		elseif flight and state == "Burst" then
			burst(flight, place or flight.State.Place, charged == true)
		end
	end);
	(remotes:WaitForChild("CometMoved") :: UnreliableRemoteEvent).OnClientEvent:Connect(function(owner: Player, place: Vector3, velocity: Vector3)
		local flight = owner and flights[owner]
		if flight and owner ~= player then
			flight.Target = place
			flight.State.Velocity = velocity
			flight.Seen = os.clock()
			ToolPoseController.SetAim(owner, place, 0.4)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner)
		local flight = flights[owner]
		if flight then
			remove(flight)
		end
	end)
	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for _, flight in flights do
			flight.Flown += dt
			if flight.Owner == player then
				stepOwn(flight, dt, now)
			elseif now - flight.Seen > ANSWER_SECONDS then
				remove(flight)
			else
				local state = flight.State
				flight.Target += state.Velocity * dt
				state.Place = state.Place:Lerp(flight.Target, 1 - math.exp(-12 * dt))
				touch(flight, now)
				draw(flight, now)
			end
		end
	end)
end

return CometController
