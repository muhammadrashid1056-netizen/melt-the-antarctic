--!strict
-- StormRingService: the Storm Ring (StormRingConfig). Whoever wears it sends lightning on from what their weapon melts: at most once
-- every 1 / HitsPerSecond seconds (ToolConfig), from the spot that was hit to more open ice near by.
-- It is found, not bought: it lies in the cavern once enough of the ice there is gone.
--
-- To clients: RingStruck(player, spots): the first spot is the hit itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local StormRingConfig = require(ReplicatedStorage.Shared.Config.StormRingConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
local MeltField = require(script.Parent.Parent.MeltField)
local Remotes = require(script.Parent.Parent.Remotes)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local ToolService = require(script.Parent.ToolService)
local UpgradeService = require(script.Parent.UpgradeService)
local ZoneService = require(script.Parent.ZoneService)

local StormRingService = {}

local random = Random.new()
local struckAt: { [Player]: number } = {} -- os.clock
local ringStruck: RemoteEvent
local tool = ToolConfig.Get(StormRingConfig.Id)
local chain = tool.Chain :: ToolConfig.Chain

local function getLevel(player: Player): number?
	local data = DataService.IsReady(player) and DataService.GetData(player)
	return if data then data.Tools.Levels[StormRingConfig.Id] or 0 else nil
end

-- Open ice near the last spot, not too close to one it has hit.
local function getSpots(field: MeltField.MeltField?, place: Vector3, jumps: number, range: number, eye: Vector3): { Vector3 }
	local ahead = place - eye
	local spots = { place }
	for _ = 1, if field then jumps else 0 do
		local spot: Vector3? = nil
		local best = -math.huge
		for _ = 1, StormRingConfig.Picks do
			local pick = (field :: MeltField.MeltField):PickOpen(spots[#spots], range, chain.Apart, spots, random)
			local way = if pick then pick - eye else Vector3.zero
			local front = if way.Magnitude > 0.1 and ahead.Magnitude > 0.1 then way.Unit:Dot(ahead.Unit) else 0
			-- Anywhere in view is as good.
			front = math.min(front, 0.8) + random:NextNumber() * 0.05
			if pick and front > best then
				spot, best = pick, front
			end
		end
		if not spot then
			break
		end
		table.insert(spots, spot)
	end
	return spots
end

local function onHit(player: Player, place: Vector3, field: MeltField.MeltField?)
	local level = getLevel(player)
	local now = os.clock()
	if not level or level < 1 or now - (struckAt[player] or 0) < ToolWait.Get(player, 1 / tool.HitsPerSecond) then
		return
	end
	struckAt[player] = now
	local form = ToolConfig.GetForm(level)
	local brush = MeltConfig.GetBrush(tool.Id, form)
	local damage = IceService.GetToolDamage(player, tool.Id) * brush.Power
	local jumps, range = StormRingConfig.GetChain(form, UpgradeService.GetLevel(player, "StormReach"), UpgradeService.GetLevel(player, "StormChain"))
	local character = player.Character
	local spots = getSpots(field, place, jumps, range, if character then character:GetPivot().Position else place)
	-- Shared by the spots its form gives; those of the Storm Chain upgrade come on top.
	damage /= math.min(#spots, chain.Jumps[form] + 1)
	ringStruck:FireAllClients(player, spots)
	local struck: { [BasePart]: boolean } = {}
	for index, spot in spots do
		task.delay((index - 1) * chain.Step, function()
			if player.Parent then
				-- Quiet: its own lightning doesn't set off the next.
				IceService.StrikePath(player, spot, spot, brush.Radius, damage, true, true)
				IceService.StrikeEventBlocks(player, spot, spot, brush.Radius, damage, struck)
			end
		end)
	end
end

local function lookForFinders()
	local folder = ZoneService.GetZoneFolder(StormRingConfig.Zone)
	while folder do
		task.wait(StormRingConfig.CheckSeconds)
		if not StormRingConfig.IsOut(folder) then
			continue
		end
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - StormRingConfig.Place).Magnitude <= StormRingConfig.TakeRadius and getLevel(player) == 0 then
				ToolService.Grant(player, StormRingConfig.Id)
			end
		end
	end
end

function StormRingService.Start()
	ringStruck = Remotes.Event("RingStruck")
	IceService.OnToolHit(onHit)
	task.spawn(lookForFinders)
	Players.PlayerRemoving:Connect(function(player)
		struckAt[player] = nil
	end)
end

return StormRingService
