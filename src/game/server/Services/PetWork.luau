--!strict
-- PetWork: what each equipped pet is melting. Pets work on their own: each has a job, a spot of ice within PetConfig.Work.Range
-- of its owner. It goes there, strikes until the ice is gone (or it has been there long enough) and looks for the next spot from
-- where it stands. Where the owner walks meanwhile doesn't matter, until they are farther than Leash: then it comes back.
-- Only the server decides: it reckons how long the pet needs to get there and what each strike melts. Clients show it: the spot is
-- the attribute "Work" (Vector3) on the pet's entry in the owner's Pets folder (see PetsWorldController).
-- One that slides goes right through the ice at times (PetConfig.Slide): PetSlide(ownerUserId, petId, from, to, seconds, dip) to
-- all clients when it starts; dip: studs it sinks into the ice under it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local PetLookConfig = require(ReplicatedStorage.Shared.Config.PetLookConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local IceService = require(script.Parent.IceService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local PetWork = {}

export type Worker = { Id: number, Species: string, Rarity: number, Golden: boolean, Power: number, Entry: Instance? }

type Spot = { ZoneId: number, Point: Vector3, Block: BasePart?, Stand: Vector3 }

type Job = {
	Spot: Spot?,
	Stand: Vector3, -- where the pet is, as far as the server reckons
	NextHit: number,
	Until: number, -- then it takes another spot
	NextSearch: number,
	SlideUntil: number, -- it is on its way through the ice
	NextSlide: number, -- not before this
}

local jobs: { [Player]: { [number]: Job } } = {}
local random = Random.new()
local slid: RemoteEvent
local body = OverlapParams.new() -- the same, for what is around a spot
body.FilterType = Enum.RaycastFilterType.Exclude
body.RespectCanCollide = true
local walls = RaycastParams.new() -- everything solid but the characters
walls.FilterType = Enum.RaycastFilterType.Exclude
walls.RespectCanCollide = true
walls.IgnoreWater = true

local BOX = Vector3.new(3.5, 3.5, 3.5) -- ice within this of a spot belongs to it

-- The zone whose ice is at a point, if this player may melt it.
local function zoneAt(zones: { number }, point: Vector3): number?
	for _, zoneId in zones do
		local field = ZoneService.GetField(zoneId)
		if field and field:HasIceNear(point - BOX, point + BOX) then
			return zoneId
		end
	end
	return nil
end

local function isFree(point: Vector3, taken: { Vector3 }): boolean
	for _, other in taken do
		if (other - point).Magnitude < PetConfig.Work.Apart then
			return false
		end
	end
	return true
end

-- The best ice in a straight line from a place, so that the pet can walk there: near, but not always the nearest.
local function lookRound(from: Vector3, home: Vector3, zones: { number }, taken: { Vector3 }): Spot?
	local work = PetConfig.Work
	local best: Spot? = nil
	local bestScore = math.huge
	local turn = random:NextNumber(0, math.pi * 2)
	for i = 1, work.Looks do
		local angle = turn + i / work.Looks * math.pi * 2
		local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local hit = workspace:Raycast(from + Vector3.new(0, 1.6, 0), way * work.Sight, walls)
		if hit then
			local point = hit.Position + way * 1.5
			local score = hit.Distance + random:NextNumber(0, 14)
			if score < bestScore and (point - home).Magnitude <= work.Range and isFree(point, taken) then
				local zoneId = zoneAt(zones, point)
				if zoneId then
					best = { ZoneId = zoneId, Point = point, Stand = hit.Position - way * 3 - Vector3.new(0, 1.6, 0) }
					bestScore = score
				end
			end
		end
	end
	return best
end

local function findSpot(player: Player, home: Vector3, from: Vector3, taken: { Vector3 }): Spot?
	local work = PetConfig.Work
	local fields: { number } = {}
	local nearest: Spot? = nil
	local nearestDistance = math.huge
	for zoneId in ZoneConfig.Zones do
		if not ZoneAccessService.IsUnlocked(player, zoneId) or ZoneService.IsFinishing(zoneId) then
			continue
		end
		local min, max = ZoneService.GetFieldBounds(zoneId)
		local range = work.Range
		if home.X < min.X - range or home.X > max.X + range or home.Z < min.Z - range or home.Z > max.Z + range then
			continue
		end
		if ZoneService.GetField(zoneId) then
			table.insert(fields, zoneId)
		end
		local ice = ZoneService.GetIceFolder(zoneId)
		if ice then
			for _, block in ice:GetChildren() do
				if block:IsA("BasePart") and (block.Position - home).Magnitude <= range and isFree(block.Position, taken) then
					local distance = (block.Position - from).Magnitude
					if distance < nearestDistance then
						local flat = (from - block.Position) * Vector3.new(1, 0, 1)
						local side = if flat.Magnitude > 0.1 then flat.Unit else Vector3.xAxis
						nearest = { ZoneId = zoneId, Point = block.Position, Block = block, Stand = block.Position + side * (block.Size.X / 2 + 3) }
						nearestDistance = distance
					end
				end
			end
		end
	end
	if nearest and nearestDistance < work.BlockFirst then
		return nearest
	end
	if #fields > 0 then
		local feet = home - Vector3.new(0, 3, 0)
		local spot = lookRound(from, home, fields, taken) or lookRound(feet, home, fields, taken)
		if spot then
			return spot
		end
		-- Nothing at eye height (ice underfoot, as on the lake): any ice that shows, not far above or below.
		for _, zoneId in fields do
			local field = ZoneService.GetField(zoneId)
			for _ = 1, 4 do
				local point = field and field:PickOpen(home, work.Range * 0.6, work.Apart, taken, random)
				if point and math.abs(point.Y - feet.Y) <= work.Climb then
					local flat = (from - point) * Vector3.new(1, 0, 1)
					return { ZoneId = zoneId, Point = point, Stand = point + (if flat.Magnitude > 0.1 then flat.Unit * 3 else Vector3.zero) }
				end
			end
		end
	end
	return nearest
end

local function show(worker: Worker, point: Vector3?)
	local entry = worker.Entry
	if entry and entry:GetAttribute("Work") ~= point then
		entry:SetAttribute("Work", point)
	end
end

local function hasIce(spot: Spot): boolean
	if ZoneService.IsFinishing(spot.ZoneId) then
		return false
	end
	local block = spot.Block
	if block then
		return block.Parent ~= nil
	end
	local field = ZoneService.GetField(spot.ZoneId)
	return field ~= nil and field:HasIceNear(spot.Point - BOX, spot.Point + BOX)
end

local function getHole(worker: Worker): number
	return PetConfig.Get(worker.Species).Hole * PetLookConfig.GetScale(worker.Rarity, worker.Golden)
end

type Slide = { From: Vector3, To: Vector3, Lift: number, Dip: number, Ice: number } -- Lift: studs from its feet up to the middle of the hole. Ice: studs of ice in its way

-- Something solid that no pet melts: rock, a frozen animal, a stone wall.
local function isBarred(at: Vector3, clear: boolean): boolean
	for _, part in workspace:GetPartBoundsInRadius(at, 1.4, body) do
		local inClearIce = clear and part.Name ~= "Ice" -- Zone 1's own ice is blocks; what else is there is an animal
		if part ~= workspace.Terrain and part:GetAttribute("Melts") ~= true and (inClearIce or not MeltConfig.IsIce(at, part.Material)) then
			return true
		end
	end
	return false
end

-- The way through the ice in front of a pet, if there is a good one: in at this side and out at the other.
local function findSlide(spot: Spot, stand: Vector3, radius: number): Slide?
	local slide = PetConfig.Slide
	local field = ZoneService.GetField(spot.ZoneId)
	local way = (spot.Point - stand) * Vector3.new(1, 0, 1)
	if not field or way.Magnitude < 0.5 then
		return nil
	end
	way = way.Unit
	local half = Vector3.one
	local lift, most, groove = radius * 0.8, slide.Most, false
	local ahead = stand + Vector3.new(0, lift, 0)
	if not field:HasIceNear(ahead - half, ahead + way * 9 + half) and not field:HasIceNear(ahead - half + way * 9, ahead + half) then
		-- Ice only under its feet.
		groove, most, lift = true, slide.Groove, -radius * 0.2
		stand = Vector3.new(stand.X, field:GetHeight(stand), stand.Z)
	end
	local cave = field.Config.Basin ~= nil and field.Config.Basin.Cave == true -- GetGround would be its roof
	local grounded = field.Config.Basin ~= nil or field.Config.OnLand == true
	local first: number?, last, stop = nil, 0, most
	for gone = 0, most, 2 do
		local at = stand + way * gone + Vector3.new(0, lift, 0)
		local ground = if cave then field:GetHeight(at) elseif grounded then field:GetGround(at) else nil
		if (ground and ground > stand.Y + 2.5) or isBarred(at + way, spot.ZoneId == 1) then
			stop = gone - 2
			break
		end
		local below = Vector3.new(0, if groove then radius * 0.6 else 0, 0)
		if field:HasIceNear(at - half - below, at + half - below) then
			first = first or gone
			last = gone
		elseif first and gone - last >= slide.After then
			stop = gone
			break
		elseif not first and gone > 10 then
			return nil
		end
	end
	if not first or last - first < 3 or stop < first + 4 then
		return nil
	end
	local to = stand + way * stop
	if groove then
		to = stand + way * math.min(last, stop)
	elseif stop > last + 1 then
		-- Out in the open: on the ground there, or else it stays in its tunnel.
		local floor = workspace:Raycast(to + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), walls)
		to = if floor then Vector3.new(to.X, floor.Position.Y, to.Z) else stand + way * math.max(last - 2, first + 2)
	end
	return { From = stand, To = to, Lift = lift, Dip = if groove then radius else 0, Ice = last - first + 2 }
end

local function startSlide(player: Player, worker: Worker, job: Job, spot: Spot, slide: Slide, radius: number)
	local config = PetConfig.Slide
	local seconds = PetConfig.GetSlideSeconds((slide.To - slide.From).Magnitude + config.Back)
	local now = os.clock()
	job.SlideUntil = now + config.Wind + seconds
	job.NextSlide = job.SlideUntil + config.Rest
	job.Stand = slide.To
	slid:FireAllClients(player.UserId, worker.Id, slide.From, slide.To, seconds, slide.Dip)
	show(worker, slide.To)
	local up = Vector3.new(0, slide.Lift, 0)
	local start = slide.From - (slide.To - slide.From).Unit * config.Back
	local power = worker.Power * PetConfig.Work.StrikeEvery * config.Power
	task.spawn(function()
		local gone = 0
		local before = start
		while gone < 1 and player.Parent do
			local time = os.clock() - now - config.Wind + config.Early
			local share = PetConfig.GetSlideShare(time / seconds)
			if share > gone then
				local place = start:Lerp(slide.To, share)
				IceService.StrikePath(player, before + up, place + up, radius, power * (share - gone), false, true, radius)
				gone, before = share, place
			end
			task.wait(0.07)
		end
	end)
end

-- One step for a player's pets. Adds what they struck to `events` ({ownerUserId, petId, x, y, z}).
function PetWork.Step(player: Player, root: BasePart, workers: { Worker }, events: { { any } })
	local work = PetConfig.Work
	local now = os.clock()
	local home = root.Position
	local mine = jobs[player]
	if not mine then
		mine = {}
		jobs[player] = mine
	end

	local present: { [number]: boolean } = {}
	for _, worker in workers do
		present[worker.Id] = true
	end
	local taken: { Vector3 } = {}
	for id, job in mine do
		if not present[id] then
			mine[id] = nil
		elseif job.Spot then
			table.insert(taken, job.Spot.Point)
		end
	end

	local searched = false
	for _, worker in workers do
		local job = mine[worker.Id]
		if not job then
			local fresh: Job = { Spot = nil, Stand = home - Vector3.new(0, 3, 0), NextHit = 0, Until = 0, NextSearch = now + random:NextNumber(0.5, 2), SlideUntil = 0, NextSlide = 0 }
			mine[worker.Id] = fresh
			job = fresh
		end
		if job.SlideUntil > 0 then
			if now < job.SlideUntil then
				continue
			end
			-- Through: it looks for more from where it came out.
			job.SlideUntil = 0
			job.Spot = nil
			job.NextSearch = now + random:NextNumber(work.Pause.Min, work.Pause.Max)
		end
		local spot = job.Spot
		if spot and (spot.Point - home).Magnitude > work.Leash then
			show(worker, nil)
			job.Until = 0
		end
		if spot and ( now > job.Until or not hasIce(spot)) then
			job.Spot = nil
			spot = nil
			job.NextSearch = now + random:NextNumber(work.Pause.Min, work.Pause.Max) -- it stays there and looks round
		end
		if not spot then
			if now >= job.NextSearch and not searched then
				searched = true -- one search a step, so that eight pets don't all look at once
				if (job.Stand - home).Magnitude > work.Range then
					job.Stand = home - Vector3.new(0, 3, 0)
				end
				spot = findSpot(player, home, job.Stand, taken)
				if spot then
					local way = (spot.Stand - job.Stand).Magnitude
					job.Spot = spot
					job.Stand = spot.Stand
					job.NextHit = now + way / work.RunSpeed + work.Settle
					job.Until = job.NextHit + random:NextNumber(work.Stay.Min, work.Stay.Max)
					table.insert(taken, spot.Point)
				else
					job.Stand = home - Vector3.new(0, 3, 0)
					job.NextSearch = now + work.SearchEvery
				end
				show(worker, if spot then spot.Point else nil) -- with no ice about it goes back to its owner
			end
		elseif now >= job.NextHit then
			job.NextHit = math.max(job.NextHit + work.StrikeEvery, now + work.StrikeEvery * 0.5)
			local damage = worker.Power * work.StrikeEvery
			local block = spot.Block
			local radius = getHole(worker)
			if not block and now >= job.NextSlide and PetLookConfig.Species[worker.Species].Slides and random:NextNumber() < PetConfig.Slide.Chance then
				local slide = findSlide(spot, job.Stand, radius)
				if slide and IceService.CanBore(player, spot.ZoneId, slide.Ice, radius) then
					startSlide(player, worker, job, spot, slide, radius)
					continue
				end
			end
			local hit
			if block then
				hit = IceService.DamageBlock(player, block, damage)
			else
				hit = IceService.DamageField(player, spot.ZoneId, spot.Point, { Radius = radius, Power = 1 }, damage)
			end
			if not hit then
				job.Until = 0
			elseif #events < PetConfig.HitEventsPerTick then
				table.insert(events, { player.UserId, worker.Id, spot.Point.X, spot.Point.Y, spot.Point.Z })
			end
		end
	end
end

function PetWork.Start()
	slid = Remotes.Event("PetSlide")
	local function leaveOut()
		local out: { Instance } = {}
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(out, player.Character)
			end
		end
		walls.FilterDescendantsInstances = out
		body.FilterDescendantsInstances = out
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(leaveOut)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		jobs[player] = nil
	end)
	leaveOut()
end

return PetWork
