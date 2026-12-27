--!strict
-- SunfallService: the Sunfall Staff (SunfallConfig). While a player aims from above, their character stands still where it is; the
-- star itself is a shot like any other (IceService.Shoot, ShotService).
--
-- From clients: SunCast("Begin"), SunCast("Strike", place), SunCast("Cancel"), and SunCast("Leave") if they
-- don't watch the fall from above. The wait only starts with the strike.
-- To clients: SunCast(player, "Begin"), SunCast(player, "End"); only to its owner: SunCast(player, "No").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SunfallConfig = require(ReplicatedStorage.Shared.Config.SunfallConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local DataService = require(script.Parent.DataService)
local IceService = require(script.Parent.IceService)
local Remotes = require(script.Parent.Parent.Remotes)

local SunfallService = {}

local LEEWAY = 3 -- seconds, for network lag
local BEGIN_EVERY = 0.4 -- seconds between two tries

type Cast = { Began: number, Root: BasePart, Struck: boolean }
local casts: { [Player]: Cast } = {}
local triedAt: { [Player]: number } = {}
local remote: RemoteEvent
local tool = ToolConfig.Get(SunfallConfig.Id)
local fall = tool.Fall :: ToolConfig.Fall

local function finish(player: Player, cast: Cast)
	if casts[player] ~= cast then
		return
	end
	casts[player] = nil
	if cast.Root.Parent then
		cast.Root.Anchored = false
	end
	if player.Parent then
		remote:FireAllClients(player, "End")
	end
end

local function begin(player: Player)
	local now = os.clock()
	if casts[player] or now - (triedAt[player] or 0) < BEGIN_EVERY then
		return
	end
	triedAt[player] = now
	local data = DataService.IsReady(player) and DataService.GetData(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local able = root and root:IsA("BasePart") and not root.Anchored and humanoid and humanoid.Health > 0
	if not able or not data or data.Tools.Equipped ~= tool.Id or not IceService.CanShoot(player, tool) then
		remote:FireClient(player, player, "No")
		return
	end
	local cast: Cast = { Began = now, Root = root :: BasePart, Struck = false }
	casts[player] = cast
	cast.Root.Anchored = true
	remote:FireAllClients(player, "Begin")
	local stomp, sky = SunfallConfig.Stomp, SunfallConfig.Sky
	task.delay(stomp.Hit + stomp.Rise + sky.RiseSeconds + sky.AimSeconds + LEEWAY, function()
		if not cast.Struck then
			finish(player, cast)
		end
	end)
end

local function strike(player: Player, place: unknown)
	local cast = casts[player]
	-- Never trust remote arguments: NaN and endless numbers fail this.
	if not cast or cast.Struck or typeof(place) ~= "Vector3" or not ((place :: Vector3).Magnitude < 1e5) then
		return
	end
	if os.clock() - cast.Began < SunfallConfig.Stomp.Hit + SunfallConfig.Stomp.Rise then
		return
	end
	local area = SunfallConfig.GetArea(cast.Root.Position)
	local spot = SunfallConfig.Clamp(area, place :: Vector3)
	spot = Vector3.new(spot.X, math.clamp(spot.Y, area.Ground - 80, area.Top), spot.Z)
	cast.Struck = true
	if not IceService.Shoot(player, tool, spot) then
		finish(player, cast)
		return
	end
	task.delay(fall.Seconds + SunfallConfig.Sky.StaySeconds + SunfallConfig.Sky.BackSeconds * 0.8, finish, player, cast)
end

function SunfallService.Start()
	remote = Remotes.Event("SunCast")
	remote.OnServerEvent:Connect(function(player: Player, what: unknown, place: unknown)
		if what == "Begin" then
			begin(player)
		elseif what == "Strike" then
			strike(player, place)
		elseif what == "Cancel" then
			local cast = casts[player]
			if cast and not cast.Struck then
				finish(player, cast)
			end
		elseif what == "Leave" then
			local cast = casts[player]
			if cast and cast.Struck then
				finish(player, cast)
			end
		end
	end)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("EquippedTool"):Connect(function()
			local cast = casts[player]
			if cast and not cast.Struck then
				finish(player, cast)
			end
		end)
		player.CharacterRemoving:Connect(function()
			local cast = casts[player]
			if cast then
				finish(player, cast)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		casts[player], triedAt[player] = nil, nil
	end)
end

return SunfallService
