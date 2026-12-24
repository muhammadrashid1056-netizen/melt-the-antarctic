--!strict
-- Fall through the ice (Zone 3): a random player in the zone drops through thin ice. They are held in an ice shell and
-- cannot move; teammates melt the shell open with their tools (it is an event block, see IceService). The shell's HP is the
-- strongest teammate's melt damage for EventConfig.FallRescueSeconds. With nobody else in the zone it is the victim's
-- own shell to melt for FallSelfSeconds of their damage: a timed self-escape. A rescuer gets the Meltwater bonus.
-- If the event's timer runs out first, the victim slides back to camp at the spawn. Nobody is hurt or loses anything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostService = require(script.Parent.Parent.BoostService)
local DataService = require(script.Parent.Parent.DataService)
local IceService = require(script.Parent.Parent.IceService)
local MovementService = require(script.Parent.Parent.MovementService)
local ZoneAccessService = require(script.Parent.Parent.ZoneAccessService)
local ZoneService = require(script.Parent.Parent.ZoneService)
local EventTypes = require(script.Parent.EventTypes)
local EventConfig = require(ReplicatedStorage.Shared.Config.EventConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.UpgradeConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)

local FallThroughIce = {}


local shell: Part? = nil
local hole: Part? = nil
local victim: Player? = nil
local rescuer: Player? = nil
local leaving: RBXScriptConnection? = nil

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Players standing in the zone who are allowed to melt there (a locked zone's visitor could not melt the shell).
local function playersInZone(zoneId: number): { Player }
	local origin = ZoneConfig.Get(zoneId).Origin
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if player.Presence == Enum.PlayerPresence.Connected and DataService.IsReady(player) and root and ZoneAccessService.IsUnlocked(player, zoneId) then
			local offset = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
			if offset.Magnitude <= ZoneConfig.GetReach(zoneId) and ZoneConfig.IsAtLevel(zoneId, root.Position.Y) then
				table.insert(list, player)
			end
		end
	end
	return list
end

local function meltPerSecond(player: Player): number
	local data = DataService.IsReady(player) and DataService.GetData(player)
	if not data then
		return 0
	end
	local toolId = data.Tools.Equipped
	local level = data.Tools.Levels[toolId]
	local tool = ToolConfig.Tools[toolId]
	if not tool or not level then
		return 0
	end
	return ToolConfig.GetDamage(toolId, level)
		* tool.HitsPerSecond
		* UpgradeConfig.GetValue("MeltPower", data.Upgrades.MeltPower)
		* BoostService.GetMultiplier(player, "MeltPower")
end

local function eventFolder(zoneId: number): Folder?
	local zoneFolder = ZoneService.GetZoneFolder(zoneId)
	if not zoneFolder then
		return nil
	end
	local existing = zoneFolder:FindFirstChild("EventBlocks")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "EventBlocks"
	folder.Parent = zoneFolder
	return folder
end

local function cleanup()
	if leaving then
		leaving:Disconnect()
		leaving = nil
	end
	if shell then
		IceService.UnregisterEventBlock(shell)
		shell:Destroy()
		shell = nil
	end
	if hole then
		hole:Destroy()
		hole = nil
	end
end

function FallThroughIce.CanStart(zoneId: number): boolean
	return #playersInZone(zoneId) > 0
end

function FallThroughIce.Start(ctx: EventTypes.Context)
	cleanup()
	rescuer = nil
	local candidates = playersInZone(ctx.ZoneId)
	if #candidates == 0 then
		error("nobody in the zone")
	end
	local target = candidates[Random.new():NextInteger(1, #candidates)]
	victim = target
	local root = rootOf(target)
	if not root then
		error("victim has no character")
	end
	local folder = eventFolder(ctx.ZoneId)
	if not folder then
		error("no zone folder")
	end

	-- HP: a teammate's strength if there is a teammate, otherwise the victim's own.
	local helperDps = 0
	for _, player in candidates do
		if player ~= target then
			helperDps = math.max(helperDps, meltPerSecond(player))
		end
	end
	local alone = helperDps <= 0
	local maxHp = if alone then math.max(meltPerSecond(target), 1) * EventConfig.FallSelfSeconds else helperDps * EventConfig.FallRescueSeconds

	local size = EventConfig.FallShellSize
	local centre = root.Position + Vector3.new(0, 1, 0)

	local part = Instance.new("Part")
	part.Name = "IceShell"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Size = Vector3.one * size
	part.Position = centre
	part.Material = Enum.Material.Glass
	part.Color = Color3.fromRGB(150, 210, 245)
	part.Transparency = 0.45
	part.Reflectance = 0.25
	part.CastShadow = false
	part:SetAttribute("Hp", maxHp)
	part:SetAttribute("MaxHp", maxHp)
	part:SetAttribute("ZoneId", ctx.ZoneId)
	part:SetAttribute("EventBlock", true)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(190, 46)
	gui.StudsOffset = Vector3.new(0, size / 2 + 2, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 600
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 17
	label.TextColor3 = Color3.fromRGB(200, 240, 255)
	label.TextStrokeTransparency = 0.4
	label.Text = `{target.DisplayName} fell through!\nMelt the ice to free them`
	label.Parent = gui

	part.Parent = folder
	shell = part

	-- The hole they fell through: a dark disc on the ground under the shell.
	local disc = Instance.new("Part")
	disc.Name = "ThinIceHole"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Size = Vector3.new(0.4, size + 2, size + 2)
	disc.CFrame = CFrame.new(centre - Vector3.new(0, size / 2 - 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	disc.Material = Enum.Material.Glass
	disc.Color = Color3.fromRGB(20, 60, 110)
	disc.Transparency = 0.15
	disc.Parent = part
	hole = disc

	-- Held still until freed.
	MovementService.Slow(target, 0, ctx.Seconds + 2)

	IceService.RegisterEventBlock(part, ctx.ZoneId, function(player: Player, _dealt: number)
		local hp = part:GetAttribute("Hp")
		if type(hp) == "number" and hp <= 0.0001 and rescuer == nil then
			rescuer = player
			if player == target then
				ctx.Finish("Won", `{target.DisplayName} melted their own way out!`)
			else
				ctx.Finish("Won", `{player.DisplayName} freed {target.DisplayName}!`)
			end
		end
	end)

	leaving = Players.PlayerRemoving:Connect(function(player)
		if player == target then
			ctx.Finish("Ended", "")
		end
	end)

	ctx.SetSpot(centre + Vector3.new(0, size / 2, 0))
	for _, player in ctx.GetPlayers() do
		if player == target then
			ctx.Notice(player, if alone then "You fell through the thin ice! Melt your way out." else "You fell through the thin ice! Your team will melt you free.")
		else
			ctx.Notice(player, `{target.DisplayName} fell through the thin ice! Melt the ice shell to free them.`)
		end
	end
end

function FallThroughIce.Stop(ctx: EventTypes.Context, result: string)
	local owner = victim
	local freedBy = rescuer
	victim, rescuer = nil, nil
	cleanup()

	if owner and owner.Parent == Players then
		MovementService.ClearSlow(owner)
		if freedBy == nil then
			-- Timed out (or cancelled): wriggle free and slide back to camp.
			local character = owner.Character
			local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation")
			if character and spawn then
				character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
			end
			ctx.Notice(owner, "You wriggled free and slid back to camp.")
		end
	end
	if freedBy and owner and freedBy ~= owner and freedBy.Parent == Players then
		local amount = ctx.GiveMeltwater(freedBy, EventConfig.Get(ctx.EventId).RewardBlocks)
		ctx.Notice(freedBy, `Rescue bonus: +{amount} Meltwater!`)
		if owner.Parent == Players then
			ctx.Notice(owner, `{freedBy.DisplayName} freed you!`)
		end
	end
	local _ = result
end

return FallThroughIce
