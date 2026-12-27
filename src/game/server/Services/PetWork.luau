--!strict
-- PetWork: what each equipped pet is melting. Pets work on their own: each has a job, a spot of ice within PetConfig.Work.Range
-- of its owner. It goes there, strikes until the ice is gone (or it has been there long enough) and looks for the next spot from
-- where it stands. Where the owner walks meanwhile doesn't matter, until they are farther than Leash: then it comes back.
-- Only the server decides: it reckons how long the pet needs to get there and what each strike melts. Clients show it: the spot is
-- the attribute "Work" (Vector3) on the pet's entry in the owner's Pets folder (see PetsWorldController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local IceService = require(script.Parent.IceService)
local ZoneAccessService = require(script.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.ZoneService)

local PetWork = {}

export type Worker = { Id: number, Power: number, Entry: Instance? }

type Spot = { ZoneId: number, Point: Vector3, Block: BasePart?, Stand: Vector3 }

type Job = {
	Spot: Spot?,
	Stand: Vector3, -- where the pet is, as far as the server reckons
	NextHit: number,
	Until: number, -- then it takes another spot
	NextSearch: number,
}

local jobs: { [Player]: { [number]: Job } } = {}
local random = Random.new()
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
			local fresh: Job = { Spot = nil, Stand = home - Vector3.new(0, 3, 0), NextHit = 0, Until = 0, NextSearch = now + random:NextNumber(0.5, 2) }
			mine[worker.Id] = fresh
			job = fresh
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
			local hit
			if block then
				hit = IceService.DamageBlock(player, block, damage)
			else
				hit = IceService.DamageField(player, spot.ZoneId, spot.Point, MeltConfig.PetBrush, damage)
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
	local function leaveOut()
		local out: { Instance } = {}
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(out, player.Character)
			end
		end
		walls.FilterDescendantsInstances = out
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
