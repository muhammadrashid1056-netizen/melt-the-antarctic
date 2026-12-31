--!strict
-- ThrowService: weapons you can throw and call back (ToolConfig.Throw, the Ember Axe from level 4).
-- The client only asks: ThrowTool(target) throws the equipped weapon towards a spot, ThrowTool(nil) calls it back. The server works
-- out the way, moves the weapon along it and breaks the ice it passes, both there and back.
--
-- It flies in an arc (Util/ToolThrow) and sticks where it lands. It can be called back at any moment, also in the air.
--
-- To clients: ToolThrown(player, toolId, from, velocity, seconds) and ToolCalled(player, place). A refused throw answers only the thrower with
-- ToolCalled(player, nil). Player attributes: ToolOut = the id of the weapon that is out of the hand (or nil), ThrowReadyAt = the
-- server time from which the next throw is allowed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
local ToolThrow = require(ReplicatedStorage.Shared.Util.ToolThrow)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local Remotes = require(script.Parent.Parent.Remotes)

local ThrowService = {}

local STEP = 0.1 -- seconds between two pieces of the way
local TOO_FAR = 250 -- studs: the player went somewhere else, it is back at once
local COOLDOWN_LEEWAY = 0.15 -- seconds, for network lag
local FRONT = 2.5 -- it spends its power up to this much faster than evenly, so ice early on the way breaks well

type Flight = { Called: boolean, Gone: boolean }
local flights: { [Player]: Flight } = {}
local readyAt: { [Player]: number } = {}
local lastAsked: { [Player]: number } = {}

local thrown: RemoteEvent
local called: RemoteEvent

local function getEye(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0) else nil
end

-- Breaks the ice on one piece of the way. Returns what is left of the power.
local function cut(player: Player, from: Vector3, to: Vector3, radius: number, left: number, remaining: number): number
	local share = math.min((to - from).Magnitude / math.max(remaining, 1) * FRONT, 1)
	return left - IceService.StrikePath(player, from, to, radius, left * share, nil, nil, radius * MeltConfig.Bore.Core)
end

local function fly(player: Player, flight: Flight, toolId: string, throw: ToolConfig.Throw, path: ToolThrow.Path, form: number)
	local radius = throw.Radius * (1 + MeltConfig.RadiusPerForm * (form - 1))
	-- There. Each piece is struck just before the weapon gets to it (IceService.GetLead), so the ice breaks as it touches it.
	local lead = IceService.GetLead(player, ToolThrow.GetPlace(path, path.Seconds))
	local swing = IceService.GetToolDamage(player, toolId)
	local left = swing * throw.Out
	local started = os.clock()
	local gone, place = 0, path.From
	local struck: { [BasePart]: boolean } = {}
	while gone < path.Seconds and not flight.Called and not flight.Gone do
		local early = gone - lead - (os.clock() - started)
		if early > 0 then
			task.wait(early)
			if flight.Called or flight.Gone then
				break
			end
		end
		local before = gone
		gone = math.min(gone + STEP, path.Seconds)
		local at = ToolThrow.GetPlace(path, gone)
		left = cut(player, place, at, radius, left, (path.Seconds - before) * ToolThrow.GetVelocity(path, before).Magnitude)
		IceService.StrikeEventBlocks(player, place, at, radius, swing * throw.Out, struck)
		place = at
	end
	-- It sticks there.
	while os.clock() - started < path.Seconds + throw.HangSeconds and not flight.Called and not flight.Gone do
		task.wait(STEP)
	end
	-- Where it really is by now.
	local flown = os.clock() - started
	place = ToolThrow.GetPlace(path, math.min(flown, path.Seconds))
	local flying = if flown < path.Seconds then ToolThrow.GetVelocity(path, flown) else nil
	if not flight.Called then
		lead = ToolConfig.ShowSeconds -- it comes by itself: the player's starts later than this one, not earlier
	end
	if not flight.Gone then
		called:FireAllClients(player, place)
	end
	-- And back, to wherever the player is now.
	left = swing * throw.Back
	table.clear(struck)
	started, gone = os.clock(), 0
	local eye = getEye(player)
	local back = ToolThrow.GetBack(throw, place, eye or place, flying)
	while eye and gone < back.Seconds and not flight.Gone do
		local early = gone - lead - (os.clock() - started)
		if early > 0 then
			task.wait(early)
		end
		eye = getEye(player)
		if not eye or (eye - place).Magnitude > TOO_FAR then
			break
		end
		gone = math.min(gone + STEP, back.Seconds)
		local at = ToolThrow.GetBackPlace(back, eye, gone)
		left = cut(player, place, at, radius, left, (eye - place).Magnitude)
		IceService.StrikeEventBlocks(player, place, at, radius, swing * throw.Back, struck)
		place = at
	end
	if eye and not flight.Gone then
		task.wait(math.max(back.Seconds - (os.clock() - started) - lead, 0))
	end
	if flights[player] == flight then
		flights[player] = nil
		local wait_ = ToolWait.Get(player, throw.Cooldown)
		readyAt[player] = os.clock() + wait_
		if player.Parent then
			player:SetAttribute("ThrowReadyAt", workspace:GetServerTimeNow() + wait_)
			player:SetAttribute("ToolOut", nil)
		end
	end
end

-- Returns false if the throw is not allowed.
local function tryThrow(player: Player, target: Vector3): boolean
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return false
	end
	local toolId = data.Tools.Equipped
	local tool, level = ToolConfig.Tools[toolId], data.Tools.Levels[toolId]
	local throw = tool and tool.Throw
	if not throw or not level or level < throw.FromLevel or os.clock() < (readyAt[player] or 0) - COOLDOWN_LEEWAY then
		return false
	end
	local eye = getEye(player)
	if not eye then
		return false
	end
	local path = ToolThrow.GetPath(eye, target, throw, ToolConfig.GetForm(level))
	local flight: Flight = { Called = false, Gone = false }
	flights[player] = flight
	player:SetAttribute("ToolOut", toolId)
	thrown:FireAllClients(player, toolId, path.From, path.Velocity, path.Seconds)
	task.spawn(fly, player, flight, toolId, throw, path, ToolConfig.GetForm(level))
	return true
end

local function onAsked(player: Player, target: unknown)
	local flight = flights[player]
	if target == nil then
		-- Costs nothing and may follow the throw at once, so it is never held back.
		if flight then
			flight.Called = true
		end
		return
	end
	local now = os.clock()
	if now - (lastAsked[player] or 0) < 0.1 then
		return
	end
	lastAsked[player] = now
	if typeof(target) ~= "Vector3" then
		return
	end
	local spot = target :: Vector3
	-- NaN and endless numbers fail this.
	if not (spot.Magnitude < 1e5) or flight or not tryThrow(player, spot) then
		called:FireClient(player, player, nil)
	end
end

function ThrowService.Start()
	thrown = Remotes.Event("ToolThrown")
	called = Remotes.Event("ToolCalled")
	Remotes.Event("ThrowTool").OnServerEvent:Connect(onAsked)
	Players.PlayerRemoving:Connect(function(player)
		local flight = flights[player]
		if flight then
			flight.Gone = true
		end
		flights[player], readyAt[player], lastAsked[player] = nil, nil, nil
	end)
end

return ThrowService
