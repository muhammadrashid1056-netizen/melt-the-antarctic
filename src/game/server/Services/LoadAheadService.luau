--!strict
-- LoadAheadService: uses every moment in which the player is busy anyway to load what comes next (the rule in LoadAheadConfig).
-- It begins while they join, with every scene of the story, and with a zone's finale, before the way to the next zone opens.
-- The map is streamed in for them from here, one place after the other; then their device loads its meshes and pictures.
-- Remote LoadAhead(zoneId)  server -> client: this zone is there now (LoadAheadController)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LoadAheadConfig = require(ReplicatedStorage.Shared.Config.LoadAheadConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local DataService = require(script.Parent.DataService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local LoadAheadService = {}

local queues: { [Player]: { number } } = {} -- zones still to load; a player is in here while that goes on
local zoneOf: { [Player]: number } = {} -- where they were last, in a zone and not on a scene's own set
local remote: RemoteEvent

local function work(player: Player, queue: { number })
	while player.Parent do
		local zoneId = queue[1]
		if not zoneId then
			break
		end
		for _, place in LoadAheadConfig.Zones[zoneId].Around do
			pcall(player.RequestStreamAroundAsync, player, place, LoadAheadConfig.StreamSeconds)
		end
		if player.Parent then
			remote:FireClient(player, zoneId)
		end
		table.remove(queue, 1)
	end
	queues[player] = nil
end

-- Loads a zone for this player in the background.
function LoadAheadService.Zone(player: Player, zoneId: number)
	if not LoadAheadConfig.Zones[zoneId] or player.Parent ~= Players then
		return
	end
	local queue = queues[player]
	if not queue then
		local new = { zoneId }
		queues[player] = new
		task.spawn(work, player, new)
	elseif not table.find(queue, zoneId) then
		table.insert(queue, zoneId)
	end
end

-- Loads the zone the player is in, and the one after it.
function LoadAheadService.Next(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local nearest = ZoneConfig.Nearest(root.Position)
		if ZoneConfig.IsNear(nearest, root.Position) then
			zoneOf[player] = nearest
		end
	end
	local zoneId = zoneOf[player] or 1
	LoadAheadService.Zone(player, zoneId)
	LoadAheadService.Zone(player, zoneId + 1)
end

function LoadAheadService.Start()
	remote = Remotes.Event("LoadAhead")
	DataService.OnPlayerReady(function(player)
		LoadAheadService.Next(player)
	end)
	for zoneId in ZoneConfig.Zones do
		local folder = ZoneService.GetZoneFolder(zoneId)
		if folder then
			folder:GetAttributeChangedSignal("FinaleAt"):Connect(function()
				if folder:GetAttribute("FinaleAt") ~= nil then
					for _, player in Players:GetPlayers() do
						LoadAheadService.Zone(player, zoneId + 1)
					end
				end
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		zoneOf[player] = nil
	end)
end

return LoadAheadService
