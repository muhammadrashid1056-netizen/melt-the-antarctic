--!strict
-- TutorialService: works out which tutorial step a new player is on (from saved stats, so no extra tracking), guarantees the
-- first found egg, and logs the first-session funnel to Roblox analytics. It starts per player at OnPlayerReady, which is
-- after Presence is Connected (CLAUDE.md), so a pre-roll ad never eats the first seconds.
--   Replicated on Player.TutorialData: Step (1 to 7; 0 = finished or skipped). Remote SkipTutorial().
-- Funnel (AnalyticsService onboarding funnel, one per player, logged on the server only):
--   1 Joined, 2 Melted first block, 3 Sold shards, 4 First upgrade, 5 Hatched first pet, 6 Cleared Zone 1.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Config.TutorialConfig)
local DataService = require(script.Parent.DataService)
local EggService = require(script.Parent.EggService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData

local TutorialService = {}

local loggedSteps: { [Player]: { [number]: boolean } } = {}
local noticeRemote: RemoteEvent

local function upgradeCount(data: PlayerData): number
	local total = 0
	for _, level in data.Upgrades do
		total += level
	end
	return total
end

-- Which tutorial step is next: the first one not yet shown done by the saved stats.
local function currentStep(data: PlayerData): number
	if data.Tutorial.Skipped then
		return 0
	end
	if data.Stats.BlocksMelted < 1 then
		return 1
	end
	local upgraded = upgradeCount(data) >= 1
	-- Players from before this step (or who went ahead) are not sent back to it.
	if not data.Tutorial.PenguinFound and not upgraded and data.Stats.EggsHatched < 1 then
		return 2
	end
	if data.Stats.ShardsSold < 1 then
		return 3
	end
	if not upgraded then
		return 4
	end
	if data.Stats.EggsHatched < 1 then
		return 5
	end
	-- The last two are goals for the rest of the first zone.
	if (data.HighestZone or 1) < 2 then
		return if data.Tutorial.ShipDown then 7 else 6
	end
	return 0
end

local function logStep(player: Player, step: number, name: string)
	local done = loggedSteps[player]
	if not done or done[step] then
		return
	end
	done[step] = true
	local ok, err = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
	if not ok then
		warn(`[TutorialService] funnel step {step} not logged: {err}`)
	end
end

local function funnel(player: Player, data: PlayerData)
	logStep(player, 1, "Joined")
	if data.Stats.BlocksMelted >= 1 then
		logStep(player, 2, "Melted first block")
	end
	if data.Stats.ShardsSold >= 1 then
		logStep(player, 3, "Sold shards")
	end
	if upgradeCount(data) >= 1 then
		logStep(player, 4, "First upgrade")
	end
	if data.Stats.EggsHatched >= 1 then
		logStep(player, 5, "Hatched first pet")
	end
	if (data.HighestZone or 1) >= 2 then
		logStep(player, 6, "Cleared Zone 1")
	end
end

local function tick(player: Player)
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if not data then
		return
	end
	local shore = ZoneService.GetZoneFolder(1)
	if not data.Tutorial.PenguinFound and shore and shore:GetAttribute("PenguinFree") then
		data.Tutorial.PenguinFound = true
	end
	local melted = shore and shore:GetAttribute("MeltPercent")
	if not data.Tutorial.ShipDown and type(melted) == "number" and melted >= TutorialConfig.SidePercent then
		data.Tutorial.ShipDown = true
	end
	-- The first found egg is guaranteed, so every new player gets to hatch a pet in the first minutes.
	if not data.Tutorial.EggGiven and (data.Tutorial.PenguinFound or data.Stats.BlocksMelted >= TutorialConfig.EggAfterBlocks) and data.Stats.EggsHatched < 1 then
		data.Tutorial.EggGiven = true
		if EggService.GiveEgg(player, "FrozenEgg", 1) > 0 then
			noticeRemote:FireClient(player, if data.Tutorial.PenguinFound then "The penguin was guarding a frozen egg. It's yours!" else "You found a frozen egg in the ice!")
		end
	end
	local step = currentStep(data)
	if player:FindFirstChild("TutorialData") then
		(player.TutorialData :: Folder):SetAttribute("Step", step)
	end
	funnel(player, data)
end

local function onSkip(player: Player)
	local data = if DataService.IsReady(player) then DataService.GetData(player) else nil
	if data then
		data.Tutorial.Skipped = true
		tick(player)
	end
end

-- Studio only (DebugService): start the tutorial again.
function TutorialService.DebugReset(player: Player)
	local data = DataService.GetData(player)
	if data then
		data.Tutorial = { EggGiven = false, Skipped = false, PenguinFound = false, ShipDown = false }
	end
	loggedSteps[player] = {}
end

function TutorialService.Start()
	noticeRemote = Remotes.Event("Notice")
	Remotes.Event("SkipTutorial").OnServerEvent:Connect(onSkip)
	DataService.OnPlayerReady(function(player: Player)
		loggedSteps[player] = {}
		local folder = Instance.new("Folder")
		folder.Name = "TutorialData"
		folder.Parent = player
		tick(player)
		task.spawn(function()
			while player.Parent == Players do
				task.wait(TutorialConfig.PollSeconds)
				tick(player)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		loggedSteps[player] = nil
	end)
end

return TutorialService
