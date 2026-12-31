--!strict
-- HazardService: the zone hazards of HazardConfig. All of them only chill (slow) a player for a few seconds.
--   Zone 2: falling icicles. Every Interval seconds a warning ring appears near each player in the zone; when it
--           lands, anyone still inside the ring is chilled.
--   Zone 3 / 4: thin-ice and crevasse patches on the ground around the field (built here, in Workspace.Hazards).
--           Standing on one for DwellSeconds chills you.
-- Server only for the logic. The warning ring and the falling icicle are drawn by HazardController (client).
-- Remote: IcicleWarning(position, warnSeconds, radius) RemoteEvent, server -> all clients.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HazardConfig = require(ReplicatedStorage.Shared.Config.HazardConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local MovementService = require(script.Parent.MovementService)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local HazardService = {}

type PatchInstance = { Zone: number, Position: Vector3, Config: HazardConfig.Patch }

local patches: { PatchInstance } = {}
local dwell: { [Player]: { [PatchInstance]: number } } = {}
local nextIcicle: { [Player]: number } = {}
local held = false -- a story scene is playing
local noticeRemote: RemoteEvent
local icicleRemote: RemoteEvent

-- Fixed spots round a field, away from the straight path from the gate (the front and back of the field).
local ANGLES = { 40, 90, 140, 220, 270, 320 }

local function zoneAt(position: Vector3): number?
	for zoneId in ZoneConfig.Zones do
		local min, max = ZoneService.GetFieldBounds(zoneId)
		local margin = HazardConfig.FieldMargin
		if position.X >= min.X - margin and position.X <= max.X + margin and position.Z >= min.Z - margin and position.Z <= max.Z + margin then
			return zoneId
		end
	end
	return nil
end

local function chill(player: Player, speed: number, seconds: number, message: string)
	if held then
		return -- an icicle that was on its way
	end
	MovementService.Slow(player, speed, seconds)
	noticeRemote:FireClient(player, message)
end

local function buildPatches()
	local folder = Instance.new("Folder")
	folder.Name = "Hazards"
	folder.Parent = workspace
	for zoneId, config in HazardConfig.PatchesByZone do
		local zone = ZoneConfig.Get(zoneId)
		local min, max = ZoneService.GetFieldBounds(zoneId)
		local halfX = (max.X - min.X) / 2 + 10
		local halfZ = (max.Z - min.Z) / 2 + 10
		for index = 1, math.min(config.Count, #ANGLES) do
			local angle = math.rad(ANGLES[index])
			local position = Vector3.new(zone.Origin.X + math.sin(angle) * halfX, zone.Origin.Y, zone.Origin.Z + math.cos(angle) * halfZ)
			local part = Instance.new("Part")
			part.Name = `{config.Kind}_{zoneId}_{index}`
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(0.3, config.Radius * 2, config.Radius * 2)
			part.CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if config.Kind == "Crevasse" then
				part.Material = Enum.Material.Slate
				part.Color = Color3.fromRGB(20, 30, 55)
			else
				part.Material = Enum.Material.Glass
				part.Color = Color3.fromRGB(170, 215, 245)
				part.Transparency = 0.35
			end
			part:SetAttribute("Hazard", config.Kind)
			part.Parent = folder
			table.insert(patches, { Zone = zoneId, Position = position, Config = config })
		end
	end
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function dropIcicle(zoneId: number, config: HazardConfig.Icicles, position: Vector3)
	icicleRemote:FireAllClients(position, config.WarnSeconds, config.Radius)
	task.delay(config.WarnSeconds, function()
		for _, other in Players:GetPlayers() do
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and zoneAt(root.Position) == zoneId and flatDistance(root.Position, position) <= config.Radius then
				chill(other, config.ChillSpeed, config.ChillSeconds, config.Message)
			end
		end
	end)
end

local function tick()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and player.Presence == Enum.PlayerPresence.Connected then
			local zoneId = zoneAt(root.Position)
			if zoneId then
				local icicles = HazardConfig.IciclesByZone[zoneId]
				if icicles and root.Position.X >= (icicles.FromX or -math.huge) then
					local due = nextIcicle[player]
					if not due then
						nextIcicle[player] = now + icicles.Interval
					elseif now >= due then
						nextIcicle[player] = now + icicles.Interval
						local angle = math.random() * math.pi * 2
						local distance = math.random() * icicles.NearRange
						local spot = root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
						local target = Vector3.new(spot.X, ZoneService.GetGroundHeight(zoneId, spot), spot.Z)
						dropIcicle(zoneId, icicles, target)
					end
				end
				local entries = dwell[player]
				if not entries then
					entries = {}
					dwell[player] = entries
				end
				for _, patch in patches do
					if patch.Zone == zoneId then
						if flatDistance(root.Position, patch.Position) <= patch.Config.Radius and root.Position.Y < patch.Position.Y + 6 then
							local since = entries[patch]
							if not since then
								entries[patch] = now
							elseif now - since >= patch.Config.DwellSeconds then
								entries[patch] = now + patch.Config.ChillSeconds -- no retrigger while chilled and climbing out
								chill(player, patch.Config.ChillSpeed, patch.Config.ChillSeconds, patch.Config.Message)
							end
						else
							entries[patch] = nil
						end
					end
				end
			else
				nextIcicle[player] = nil
				dwell[player] = nil
			end
		end
	end
end

-- While held nothing falls and nobody is chilled (StoryService). Afterwards every wait starts again.
function HazardService.SetHeld(on: boolean)
	held = on
	table.clear(nextIcicle)
	table.clear(dwell)
end

function HazardService.Start()
	noticeRemote = Remotes.Event("Notice")
	icicleRemote = Remotes.Event("IcicleWarning")
	buildPatches()
	Players.PlayerRemoving:Connect(function(player)
		nextIcicle[player] = nil
		dwell[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(HazardConfig.Tick)
			if not held then
				tick()
			end
		end
	end)
end

return HazardService
