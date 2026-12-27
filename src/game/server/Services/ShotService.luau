--!strict
-- ShotService: what weapons that fire something do on the server, after IceService has checked the shot (IceService.OnShot):
--   Lob     something that lands a moment later (Firework Launcher)
--   Spread  and it bursts into stars, each of which melts a hole of its own around it
--   Flow    a gush of lava that melts all along its arc, bursts on the spot and flows on (Lava Cannon)
--   Shot    flies on through the ice; can be set off on the way (Plasma Drill)
--   Chain   lightning that jumps on to more spots (Storm Coil)
--   Fall    something big that drops on the spot (Sunfall Staff)
--   Comet   steered by the player's aim until they let go (Star Heart)
-- Every strike comes IceService.GetLead before the thing itself is there, so that the ice breaks the moment it is touched.
--
-- To clients: ShotFired(player, toolId, eye, point, spots) for each shot; ShotStopped(player, place, blast) when a Shot got
-- stuck or was set off; CometMoved(player, place, velocity) many times a second, to the others; CometState(player, state, place)
-- with "Start", "Burst" or "No" (refused, only to its owner). From clients: Detonate(), CometCharge(on), Comet(true, target,
-- charged), CometSteer(target), Comet(false, place) to let it burst. Player attribute CometReadyAt: server time of the next one.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolComet = require(ReplicatedStorage.Shared.Util.ToolComet)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local Remotes = require(script.Parent.Parent.Remotes)

local ShotService = {}

local STEP = 0.1 -- seconds between two pieces of a way
local SHOT_STEP = 12 -- studs: a fast shot breaks its way in pieces this long
local FLOW_FROM = 7 -- studs from the shooter where lava starts to melt
local SHOT_EARLY = 4 -- studs before the spot aimed at, where a hole starts
local LEAST_BLAST = 0.5 -- share of the full blast when a shot has hardly any power left
local COOLDOWN_LEEWAY = 0.2 -- seconds, for network lag
local PLACE_LEEWAY = 14 -- studs a client may put its comet away from the server's when it bursts

local random = Random.new()
local fired: RemoteEvent
local stopped: RemoteEvent
local CHARGE_LEEWAY = 0.35 -- seconds, for network lag
local cometMoved: UnreliableRemoteEvent
local cometState: RemoteEvent

type Shot = IceService.Shot
type Bolt = { SetOff: boolean }
type Comet = { Target: Vector3, BurstAt: Vector3?, Done: boolean, Charged: boolean }

local bolts: { [Player]: Bolt } = {}
local comets: { [Player]: Comet } = {}
local cometReadyAt: { [Player]: number } = {}
local chargingFrom: { [Player]: number } = {} -- os.clock

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

-- Runs `strike` `seconds` after now, less the lead.
local function after(shot: Shot, seconds: number, place: Vector3, strike: () -> ())
	local wait_ = seconds - IceService.GetLead(shot.Player, place)
	if wait_ <= 0 then
		strike()
		return
	end
	task.delay(wait_, function()
		if shot.Player.Parent then
			strike()
		end
	end)
end

local function hitRound(shot: Shot, place: Vector3, radius: number, damage: number, near: boolean?)
	IceService.StrikePath(shot.Player, place, place, radius, damage, near)
end

-- Where the sparks of a firework land: on the ice around the spot, as seen from the shooter.
local function getSparks(shot: Shot, spread: ToolConfig.Spread): { Vector3 }
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local way = shot.Point - shot.Eye
	way = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	local frame = CFrame.lookAlong(shot.Point, way)
	local base = shot.Point - way * 5
	local count = spread.Sparks[shot.Form]
	local spots = { shot.Point }
	local turn = random:NextNumber(0, 6.28)
	for index = 1, count - 1 do
		local angle = turn + (index + random:NextNumber(-0.2, 0.2)) / (count - 1) * math.pi * 2
		local out = (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle)) * spread.Away * random:NextNumber(0.8, 1.1)
		local aim = shot.Point + out + way * 6
		local hit = workspace:Raycast(base, aim - base, rayParams)
		if not hit then
			-- Past an edge: it falls on to whatever comes behind.
			hit = workspace:Raycast(aim, way * 30 - Vector3.new(0, 22, 0), rayParams)
		end
		spots[index + 1] = if hit then hit.Position else shot.Point + out
	end
	return spots
end

-- Where lightning jumps on to: open ice near the last spot, not too close to one it has hit.
local function getJumps(shot: Shot, chain: ToolConfig.Chain): { Vector3 }
	local spots = { shot.Point }
	for _ = 1, chain.Jumps[shot.Form] do
		local last = spots[#spots]
		local free = {}
		for _, place in shot.Field:FindNearest(last, chain.Range, math.huge) do
			local clear = true
			for _, spot in spots do
				if (spot - place).Magnitude < chain.Apart then
					clear = false
					break
				end
			end
			if clear then
				table.insert(free, place)
			end
		end
		if #free == 0 then
			break
		end
		table.insert(spots, free[random:NextInteger(1, #free)])
	end
	return spots
end

-- A shot that flies on through the ice: breaks what it passes, step by step, until its power is used up, it reaches the
-- ground, its time is over or the player sets it off; then the power it has left goes into a blast.
local function fly(shot: Shot, flight: ToolConfig.Shot)
	local player, eye, point = shot.Player, shot.Eye, shot.Point
	local bolt: Bolt = { SetOff = false }
	bolts[player] = bolt
	local velocity = ToolConfig.GetShotVelocity(flight, eye, point)
	local lead = IceService.GetLead(player, point)
	local started = os.clock()
	local flown = math.max((point - eye).Magnitude - SHOT_EARLY, 0) / flight.Speed
	local before = ToolConfig.GetShotPlace(flight, eye, velocity, flown)
	local left = shot.Damage
	local first = true -- aimed at a crag: the ice that holds it
	local floor = shot.Field.Low.Y
	local piece = math.min(STEP, SHOT_STEP / flight.Speed)
	while flown < flight.Seconds and before.Y > floor and left >= shot.Damage * 0.01 and not bolt.SetOff do
		-- Looks often whether it is set off.
		local early = flown - lead - (os.clock() - started)
		while early > 0 and not bolt.SetOff do
			task.wait(math.min(early, 0.05))
			early = flown - lead - (os.clock() - started)
		end
		if not player.Parent then
			return
		end
		if bolt.SetOff then
			break
		end
		flown += piece
		local place = ToolConfig.GetShotPlace(flight, eye, velocity, flown)
		left -= IceService.StrikePath(player, before, place, shot.Radius, left, first)
		first = false
		before = place
	end
	if bolt.SetOff then
		-- The player's own shot is just as far now: it started earlier and the message took as long.
		local place = ToolConfig.GetShotPlace(flight, eye, velocity, math.min(os.clock() - started, flight.Seconds))
		local radius = flight.Blast * math.clamp((left / shot.Damage) ^ (1 / 3), LEAST_BLAST, 1)
		hitRound(shot, place, radius, left)
		stopped:FireAllClients(player, place, radius)
	elseif left < shot.Damage * 0.01 then
		-- The shot itself still has to get there.
		task.wait(math.max(flown - (os.clock() - started), 0))
		stopped:FireAllClients(player, before, nil)
	end
	if bolts[player] == bolt then
		bolts[player] = nil
	end
end

-- A gush of lava: it melts what is in its way, bursts on the spot, and flows on into the ice until it stops.
local function pour(shot: Shot, flow: ToolConfig.Flow)
	local player, eye, point = shot.Player, shot.Eye, shot.Point
	local velocity = ToolConfig.GetShotVelocity(flow, eye, point)
	local touchAt = ToolConfig.GetFlowSeconds(flow, eye, point)
	local endAt = touchAt + flow.Through
	local left = shot.Damage * flow.Share
	local radius = flow.Radius * shot.Radius / MeltConfig.GetBrush(shot.Tool.Id, 1).Radius
	local floor = shot.Field.Low.Y
	local from = FLOW_FROM / flow.Speed
	while from < endAt do
		local to = math.min(from + STEP, if from < touchAt then touchAt else endAt)
		local a, b = ToolConfig.GetShotPlace(flow, eye, velocity, from), ToolConfig.GetShotPlace(flow, eye, velocity, to)
		if a.Y < floor then
			break
		end
		after(shot, from, a, function()
			-- Not all at once, or thick ice at its start would take everything.
			left -= IceService.StrikePath(player, a, b, radius, left * 0.6)
		end)
		from = to
	end
	after(shot, touchAt, point, function()
		hitRound(shot, point, shot.Radius, shot.Damage * (1 - flow.Share), true)
	end)
	local last = ToolConfig.GetShotPlace(flow, eye, velocity, math.min(from, endAt))
	after(shot, endAt, last, function()
		hitRound(shot, last, flow.End * radius / flow.Radius, left)
	end)
end

local function onShot(shot: Shot)
	local tool = shot.Tool
	local spots: { Vector3 }? = nil
	local flight = if tool.Lob then ToolConfig.GetFlightSeconds(tool.Lob, shot.Eye, shot.Point) else 0
	local spread, chain, fall = tool.Spread, tool.Chain, tool.Fall
	if spread then
		spots = getSparks(shot, spread)
	elseif chain then
		spots = getJumps(shot, chain)
	end
	fired:FireAllClients(shot.Player, tool.Id, shot.Eye, shot.Point, spots)
	if spread and spots then
		for index, spot in spots do
			local middle = index == 1
			after(shot, flight + (if middle then 0 else ToolConfig.GetSparkSeconds(spread, index)), spot, function()
				hitRound(shot, spot, shot.Radius * (if middle then 1 else spread.Radius), shot.Damage * (if middle then spread.Middle else (1 - spread.Middle) / (#spots - 1)), true)
			end)
		end
	elseif chain and spots then
		-- The shooter's client waits for this message to draw the jumps, so there is no lead for them.
		for index, spot in spots do
			task.delay((index - 1) * chain.Step, function()
				if shot.Player.Parent then
					hitRound(shot, spot, shot.Radius, shot.Damage / #spots, index == 1)
				end
			end)
		end
	elseif fall then
		-- It melts its way in: a small hole first, then wider.
		for index, share in fall.Widths do
			after(shot, fall.Seconds + (index - 1) * fall.Sink / #fall.Widths, shot.Point, function()
				hitRound(shot, shot.Point, shot.Radius * share, shot.Damage / #fall.Widths, index == 1)
			end)
		end
	elseif tool.Flow then
		pour(shot, tool.Flow)
	elseif tool.Shot then
		task.spawn(fly, shot, tool.Shot)
	else
		after(shot, flight, shot.Point, function()
			hitRound(shot, shot.Point, shot.Radius, shot.Damage, true)
		end)
	end
end

-- The comet -------------------------------------------------------------------------------------------------------------

local function getEye(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0) else nil
end

local function isPlace(value: unknown): boolean
	-- NaN and endless numbers fail this.
	return typeof(value) == "Vector3" and (value :: Vector3).Magnitude < 1e5
end

local function guide(player: Player, comet: Comet, toolId: string, config: ToolConfig.Comet, eye: Vector3, form: number)
	local brush = MeltConfig.GetBrush(toolId, form)
	local damage = IceService.GetToolDamage(player, toolId) * brush.Power
	local state = ToolComet.new(eye, comet.Target)
	local struck: { [BasePart]: boolean } = {}
	local started = os.clock()
	local last = started
	local bank = 0 -- power it did not need yet
	local charged = comet.Charged
	local melt = damage * (if charged then config.ChargeMelt else 1)
	local longest = config.Seconds + ToolConfig.MostPing + 0.3
	while not comet.BurstAt and not comet.Done and os.clock() - started < longest do
		task.wait(STEP)
		local now = os.clock()
		local dt = now - last
		last = now
		eye = getEye(player)
		if not eye or player:GetAttribute("EquippedTool") ~= toolId then
			break
		end
		ToolComet.Step(config, state, ToolComet.Limit(config, eye, comet.Target), dt)
		bank = math.min(bank + melt * (1 - config.BurstShare) / config.Seconds * dt, melt * 0.25)
		local ahead = state.Place + state.Velocity * (IceService.GetLead(player, state.Place) + STEP)
		bank -= IceService.StrikePath(player, state.Place, ahead, brush.Radius, bank, true)
		IceService.StrikeEventBlocks(player, state.Place, ahead, brush.Radius, damage * (1 - config.BurstShare), struck)
		for _, other in Players:GetPlayers() do
			if other ~= player then
				cometMoved:FireClient(other, player, state.Place, state.Velocity)
			end
		end
	end
	local burstRadius = ToolComet.GetBurstRadius(config, form, charged)
	comets[player] = nil
	if not player.Parent then
		return
	end
	cometReadyAt[player] = os.clock() + config.Cooldown
	player:SetAttribute("CometReadyAt", workspace:GetServerTimeNow() + config.Cooldown)
	local place = state.Place
	local asked = comet.BurstAt
	if asked and (asked - place).Magnitude <= PLACE_LEEWAY then
		place = asked
	end
	cometState:FireAllClients(player, "Burst", place, charged)
	local power = damage * config.BurstShare * (if charged then config.ChargePower else 1) + bank
	local stars = if form >= #ToolConfig.FormLevels + 1 then ToolComet.GetStars(config, place) else {}
	IceService.StrikePath(player, place, place, burstRadius, power * (if #stars > 0 then 0.6 else 1), true)
	IceService.StrikeEventBlocks(player, place, place, burstRadius, damage * config.BurstShare, {})
	if #stars > 0 then
		task.wait(config.StarSeconds)
		for _, star in stars do
			IceService.StrikePath(player, star, star, config.StarRadius, power * 0.4 / #stars)
		end
	end
end

-- Which orb the player holds, and its form.
local function getOrb(player: Player): (ToolConfig.Tool?, number)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local toolId = data and data.Tools.Equipped
	local tool = toolId and ToolConfig.Tools[toolId]
	local level = data and toolId and data.Tools.Levels[toolId]
	if not tool or not tool.Comet or not level then
		return nil, 1
	end
	return tool, ToolConfig.GetForm(level)
end

-- The special button, held or let go before it was charged. Attribute OrbCharging: server time it began, for the others.
local function onCharge(player: Player, on: unknown)
	local tool, form = getOrb(player)
	local config = tool and tool.Comet
	if on == true and config and ToolComet.CanCharge(config, form) and not comets[player] and os.clock() >= (cometReadyAt[player] or 0) - COOLDOWN_LEEWAY then
		chargingFrom[player] = os.clock()
		player:SetAttribute("OrbCharging", workspace:GetServerTimeNow())
	else
		chargingFrom[player] = nil
		player:SetAttribute("OrbCharging", nil)
	end
end

local function onComet(player: Player, start: unknown, place: unknown, charged: unknown)
	if not isPlace(place) then
		return
	end
	local comet = comets[player]
	if start ~= true then
		if comet then
			comet.BurstAt = place :: Vector3
		end
		return
	end
	local tool, form = getOrb(player)
	local eye = getEye(player)
	if not tool or not tool.Comet or not eye or comet or os.clock() < (cometReadyAt[player] or 0) - COOLDOWN_LEEWAY then
		if not comet then
			cometState:FireClient(player, player, "No", nil)
		end
		return
	end
	local from = chargingFrom[player]
	local full = charged == true and from ~= nil and ToolComet.CanCharge(tool.Comet, form) and os.clock() - from >= tool.Comet.ChargeSeconds - CHARGE_LEEWAY
	chargingFrom[player] = nil
	player:SetAttribute("OrbCharging", nil)
	local new: Comet = { Target = place :: Vector3, BurstAt = nil, Done = false, Charged = full }
	comets[player] = new
	IceService.NoteHit(player)
	cometState:FireAllClients(player, "Start", eye, full)
	task.spawn(guide, player, new, tool.Id, tool.Comet, eye, form)
end

function ShotService.Start()
	fired = Remotes.Event("ShotFired")
	stopped = Remotes.Event("ShotStopped")
	cometMoved = Remotes.Unreliable("CometMoved")
	cometState = Remotes.Event("CometState")
	IceService.OnShot(onShot)
	Remotes.Event("Detonate").OnServerEvent:Connect(function(player)
		local bolt = bolts[player]
		if bolt then
			bolt.SetOff = true
		end
	end)
	Remotes.Event("Comet").OnServerEvent:Connect(onComet)
	Remotes.Event("CometCharge").OnServerEvent:Connect(onCharge)
	Remotes.Unreliable("CometSteer").OnServerEvent:Connect(function(player: Player, target: unknown)
		local comet = comets[player]
		if comet and isPlace(target) then
			comet.Target = target :: Vector3
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local comet = comets[player]
		if comet then
			comet.Done = true
		end
		bolts[player], comets[player], cometReadyAt[player], chargingFrom[player] = nil, nil, nil, nil
	end)
end

return ShotService
