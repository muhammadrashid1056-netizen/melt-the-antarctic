--!strict
-- ShotService: what weapons that fire something do on the server, after IceService has checked the shot (IceService.OnShot):
--   Lob     something that lands a moment later (Firework Launcher)
--   Spread  and it bursts into stars, each of which melts a hole of its own around it
--   Flow    a gush of lava that melts all along its arc, bursts on the spot and flows on (Lava Cannon)
--   Shot    charged first; bores through the ice in an arc and can be made to grow on the way (Plasma Drill)
--   Fall    a star that drops on the spot (Sunfall Staff, by way of SunfallService); one that is called down near another
--           flies into it, and both land as one bigger hit (SunfallConfig.Party)
--   Comet   steered by the player's aim until they let go (Star Heart)
-- Every strike comes IceService.GetLead before the thing itself is there, so that the ice breaks the moment it is touched.
--
-- Shots may go anywhere: with Air there is nothing at the point, and they fly on until they touch something.
--
-- To clients: ShotFired(player, toolId, eye, point, spots, air) for each shot; ShotGrew(player) when a drill swells up; CometMoved(player, place, velocity) many times a second, to the others; CometState(player, state, place)
-- StarsMerged(first, joiner, from, count, radius): the joiner's star flies into the first one's. CometState
-- with "Start", "Burst" or "No" (refused, only to its owner). From clients: GrowShot(), CometCharge(on) (orb and drill), Comet(true, target,
-- charged), CometSteer(target), Comet(false, place) to let it burst. Player attribute CometReadyAt: server time of the next one.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local SunfallConfig = require(ReplicatedStorage.Shared.Config.SunfallConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
local ShotPath = require(ReplicatedStorage.Shared.Util.ShotPath)
local ToolComet = require(ReplicatedStorage.Shared.Util.ToolComet)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local Remotes = require(script.Parent.Parent.Remotes)

local ShotService = {}

local STEP = 0.1 -- seconds between two pieces of a way
local SHOT_STEP = 3.2 -- studs of a drill's way that are melted at once
local SHOT_FROM = 7 -- studs from the shooter where the drill starts to bore
local SHOT_SHARE = 0.3 -- of the power it has left that a drill may use up in one piece of its way
local LONGEST_LOOK = 14 -- seconds of a drill's way that are searched for the first thing it touches
local LONGEST_FALL = 4 -- seconds that lava shot into the air may take to come down
local FLOW_FROM = 7 -- studs from the shooter where lava starts to melt
local COOLDOWN_LEEWAY = 0.2 -- seconds, for network lag
local PLACE_LEEWAY = 14 -- studs a client may put its comet away from the server's when it bursts

local random = Random.new()
local fired: RemoteEvent
local grew: RemoteEvent
local CHARGE_LEEWAY = 0.45 -- seconds, for network lag
local cometMoved: UnreliableRemoteEvent
local cometState: RemoteEvent
local merged: RemoteEvent

type Shot = IceService.Shot
type Bolt = { Grown: boolean }
type Comet = { Target: Vector3, BurstAt: Vector3?, Done: boolean, Charged: boolean }

type Star = { Shots: { Shot }, Point: Vector3, Reach: number, Radius: number, LandsAt: number } -- os.clock; the first shot is whose star it is
local stars: { Star } = {} -- still falling
local partners: { [Player]: boolean } = {} -- only for tests
local bolts: { [Player]: { Bolt } } = {} -- the oldest first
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
	IceService.StrikeEventBlocks(shot.Player, place, place, radius, shot.Damage, shot.Struck)
end

-- Where the small rockets of a firework land: anywhere on the ice around the spot, as seen from the shooter. In the air: all round it.
local function getSparks(shot: Shot, spread: ToolConfig.Spread): { Vector3 }
	rayParams.FilterDescendantsInstances = { workspace.Terrain, workspace:FindFirstChild("Zones") or workspace.Terrain }
	local way = shot.Point - shot.Eye
	way = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	-- Over the surface that it hit, turned a little towards the shooter: ice is rough.
	local surface = workspace:Raycast(shot.Point - way * 4, way * 8, rayParams)
	local into = if surface then (way * 0.5 - surface.Normal).Unit else way
	local frame = CFrame.lookAlong(shot.Point, into)
	local base = shot.Point - into * 12 -- so far out that bumps of the ice near by are not in the way
	local count = spread.Sparks[shot.Form]
	local spots = { shot.Point }
	for index = 1, count - 1 do
		local angle = random:NextNumber(0, math.pi * 2)
		local out = (frame.RightVector * math.cos(angle) + frame.UpVector * math.sin(angle)) * spread.Away * random:NextNumber(0.5, 1.25)
		local aim = shot.Point + out + into * 8
		local hit = workspace:Raycast(base, aim - base, rayParams)
		if not hit then
			-- Past an edge: it falls on to whatever comes behind.
			hit = workspace:Raycast(aim, into * 30 - Vector3.new(0, 22, 0), rayParams)
		end
		spots[index + 1] = if hit then hit.Position else shot.Point + random:NextUnitVector() * spread.Away * random:NextNumber(0.8, 1.35)
	end
	return spots
end

-- The plasma drill: it bores along its arc, step by step, until it reaches the ground, and bursts there with the power it has
-- left. Once the player makes it grow, the hole is as wide as the drill.
local function fly(shot: Shot, flight: ToolConfig.Shot)
	local player, eye, point = shot.Player, shot.Eye, shot.Point
	local bolt: Bolt = { Grown = false }
	local mine = bolts[player] or {}
	bolts[player] = mine
	table.insert(mine, bolt)
	local velocity = ToolConfig.GetAimedVelocity(flight, eye, point)
	local lead = IceService.GetLead(player, point)
	-- Its own clock, in seconds along the arc: it runs faster once it has grown.
	local clockAt, clock, pace = os.clock(), flight.Muzzle / flight.Speed, 1
	local touchAt, _, touches = ShotPath.FindLanding(flight, eye, velocity, 0, LONGEST_LOOK)
	touchAt = if touches then touchAt else math.huge
	local flown = math.min(SHOT_FROM / flight.Speed, touchAt * 0.8)
	local before = ToolConfig.GetShotPlace(flight, eye, velocity, flown)
	local wider = shot.Radius / MeltConfig.GetBrush(shot.Tool.Id, 1).Radius
	local left = shot.Damage
		while flown < flight.Seconds do
		local now = os.clock()
		clock += (now - clockAt) * pace
		clockAt = now
		pace = if bolt.Grown then flight.GrowSpeed else 1
		local early = (flown - clock) / pace - lead
		if early > 0 then
			task.wait(early)
		end
		if not player.Parent then
			break
		end
		local pieces = if bolt.Grown then 2 else 1 -- it is so fast then that it takes longer steps
		local nextAt = flown + pieces * SHOT_STEP / flight.Speed
		local place = ToolConfig.GetShotPlace(flight, eye, velocity, nextAt)
		local ground = ShotPath.FindGround(before, place)
		place = ground or place
		local radius = if bolt.Grown then flight.GrowRadius * wider else shot.Radius
		-- Never all of it at once: it has to get to the ground. Aimed at a crag: the ice that holds it.
		left -= IceService.StrikePath(player, before, place, radius, left * (1 - (1 - SHOT_SHARE) ^ pieces), flown <= touchAt and nextAt > touchAt, nil, radius * MeltConfig.Bore.Core)
		IceService.StrikeEventBlocks(player, before, place, radius, shot.Damage, shot.Struck)
		if ground then
			hitRound(shot, place, (if bolt.Grown then flight.GrowBlast else flight.Blast) * wider, left)
			break
		end
		flown, before = nextAt, place
	end
	local index = table.find(mine, bolt)
	if index then
		table.remove(mine, index)
	end
end

-- A gush of lava: it melts what is in its way, bursts on the spot, and flows on into the ice until it stops.
local function pour(shot: Shot, flow: ToolConfig.Flow)
	local player, eye, point = shot.Player, shot.Eye, shot.Point
	local velocity = ToolConfig.GetShotVelocity(flow, eye, point)
	local touchAt, touches = ToolConfig.GetFlowSeconds(flow, eye, point), true
	if shot.Air then
		touchAt, point, touches = ShotPath.FindLanding(flow, eye, velocity, FLOW_FROM / flow.Speed, LONGEST_FALL)
	end
	local endAt = touchAt + flow.Through
	local left = shot.Damage * flow.Share
	local radius = flow.Radius * shot.Radius / MeltConfig.GetBrush(shot.Tool.Id, 1).Radius
	local from = FLOW_FROM / flow.Speed
	while from < endAt do
		local to = math.min(from + STEP, if from < touchAt then touchAt else endAt)
		local a, b = ToolConfig.GetShotPlace(flow, eye, velocity, from), ToolConfig.GetShotPlace(flow, eye, velocity, to)
		after(shot, from, a, function()
			-- Not all at once, or thick ice at its start would take everything.
			left -= IceService.StrikePath(player, a, b, radius, left * 0.6, nil, nil, radius * MeltConfig.Bore.Core)
			IceService.StrikeEventBlocks(player, a, b, radius, shot.Damage, shot.Struck)
		end)
		from = to
	end
	if not touches then
		return
	end
	after(shot, touchAt, point, function()
		hitRound(shot, point, shot.Radius, shot.Damage * (1 - flow.Share), true)
	end)
	local last = ToolConfig.GetShotPlace(flow, eye, velocity, math.min(from, endAt))
	after(shot, endAt, last, function()
		hitRound(shot, last, flow.End * radius / flow.Radius, left)
	end)
end

-- A star near one that still falls joins it.
local function join(star: Star, shot: Shot)
	local party = SunfallConfig.Party
	table.insert(star.Shots, shot)
	local widest = 0
	for _, other in star.Shots do
		widest = math.max(widest, other.Radius)
	end
	star.Radius = widest * math.min(1 + party.Radius * (#star.Shots - 1), party.RadiusMost)
	merged:FireAllClients(star.Shots[1].Player, shot.Player, shot.Point, #star.Shots, star.Radius)
end

local function dropStar(shot: Shot, fall: ToolConfig.Fall)
	local party = SunfallConfig.Party
	local now = os.clock()
	for _, star in stars do
		if star.Shots[1].Player ~= shot.Player and star.LandsAt - now >= party.Least and SunfallConfig.IsNear(star.Point, star.Reach, shot.Point) then
			join(star, shot)
			return
		end
	end
	local star: Star = { Shots = { shot }, Point = shot.Point, Reach = shot.Radius, Radius = shot.Radius, LandsAt = now + fall.Seconds }
	table.insert(stars, star)
	local lead = IceService.GetLead(shot.Player, shot.Point)
	-- It melts its way in: a small hole first, then wider. Everyone whose star is in it strikes, one just after the other.
	for index, share in fall.Widths do
		task.delay(math.max(fall.Seconds + (index - 1) * fall.Sink / #fall.Widths - lead, 0), function()
			if index == 1 then
				local at = table.find(stars, star)
				if at then
					table.remove(stars, at)
				end
			end
			local foot = star.Point - Vector3.new(0, fall.Deep * index / #fall.Widths, 0)
			local power = if #star.Shots > 1 then party.Power else 1
			for _, mine in star.Shots do
				if mine.Player.Parent then
					IceService.StrikePath(mine.Player, star.Point, foot, star.Radius * share, mine.Damage * power / #fall.Widths, index == 1)
					IceService.StrikeEventBlocks(mine.Player, star.Point, foot, star.Radius * share, mine.Damage * power, mine.Struck)
				end
			end
		end)
	end
	if partners[shot.Player] then
		task.delay(1.2, function()
			local second = table.clone(shot)
			second.Struck = {}
			second.Point += Vector3.new(shot.Radius * 0.6, 0, shot.Radius * 0.3)
			join(star, second)
		end)
	end
end

-- For tests in Studio, alone: a second star follows each of yours and joins it. Returns whether that is on now.
function ShotService.TogglePartner(player: Player): boolean
	partners[player] = if partners[player] then nil else true
	return partners[player] == true
end

local function onShot(shot: Shot)
	local tool = shot.Tool
	if tool.Shot then
		-- It must have been charged; the server took the time itself.
		local from = chargingFrom[shot.Player]
		chargingFrom[shot.Player] = nil
		if not from or os.clock() - from < tool.Shot.ChargeSeconds - CHARGE_LEEWAY then
			return
		end
	end
	local spots: { Vector3 }? = nil
	local flight = if tool.Lob then ToolConfig.GetFlightSeconds(tool.Lob, shot.Eye, shot.Point) else 0
	local spread, fall = tool.Spread, tool.Fall
	if spread then
		spots = getSparks(shot, spread)
	end
	fired:FireAllClients(shot.Player, tool.Id, shot.Eye, shot.Point, spots, shot.Air)
	if spread and spots then
		for index, spot in spots do
			local middle = index == 1
			after(shot, flight + (if middle then 0 else ToolConfig.GetSparkSeconds(spread, index)), spot, function()
				hitRound(shot, spot, shot.Radius * (if middle then 1 else spread.Radius), shot.Damage * (if middle then spread.Middle else (1 - spread.Middle) / (#spots - 1)), true)
			end)
		end
	elseif fall then
		dropStar(shot, fall)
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
		bank -= IceService.StrikePath(player, state.Place, ahead, brush.Radius, bank, true, nil, brush.Radius * MeltConfig.Bore.Core)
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
	local wait_ = ToolWait.Get(player, config.Cooldown)
	cometReadyAt[player] = os.clock() + wait_
	player:SetAttribute("CometReadyAt", workspace:GetServerTimeNow() + wait_)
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

-- Which weapon the player holds, and its form.
local function getTool(player: Player): (ToolConfig.Tool?, number)
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local toolId = data and data.Tools.Equipped
	local tool = toolId and ToolConfig.Tools[toolId]
	local level = data and toolId and data.Tools.Levels[toolId]
	if not tool or not level then
		return nil, 1
	end
	return tool, ToolConfig.GetForm(level)
end

-- The special button, held or let go before it was charged. Attribute OrbCharging: server time it began, for the others.
local function onCharge(player: Player, on: unknown)
	local tool, form = getTool(player)
	local config = tool and tool.Comet
	if on == true and tool and tool.Shot then
		chargingFrom[player] = os.clock()
		return
	end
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
	local tool, form = getTool(player)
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
	grew = Remotes.Event("ShotGrew")
	cometMoved = Remotes.Unreliable("CometMoved")
	cometState = Remotes.Event("CometState")
	merged = Remotes.Event("StarsMerged")
	IceService.OnShot(onShot)
	Remotes.Event("GrowShot").OnServerEvent:Connect(function(player)
		-- The newest one, as on the client.
		local mine = bolts[player] or {}
		for index = #mine, 1, -1 do
			if not mine[index].Grown then
				mine[index].Grown = true
				grew:FireAllClients(player)
				return
			end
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
		bolts[player], comets[player], cometReadyAt[player], chargingFrom[player], partners[player] = nil, nil, nil, nil, nil
	end)
end

return ShotService
