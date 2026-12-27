--!strict
-- FinaleMomentsController: the big moments of an ice structure (FinaleConfig), on this client. Effects only:
--   Moments  at a few percentages the structure rumbles: the view shakes and crystals rain from its crest
--   Card     the result: time taken, your share of the broken ice, party size (remote ZoneResult)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local FinaleConfig = require(ReplicatedStorage.Shared.Config.FinaleConfig)
local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local CameraController = require(script.Parent.CameraController)
local IceBreakController = require(script.Parent.IceBreakController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local NotificationController = require(script.Parent.NotificationController)
local SoundController = require(script.Parent.SoundController)

local FinaleMomentsController = {}

local player = Players.LocalPlayer
local random = Random.new()

local HEAR_RANGE = 220 -- studs from the structure's middle: further away nothing shakes
local BLUE = Color3.fromRGB(150, 214, 255)

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.IgnoreWater = true

local function isLow(): boolean
	return player:GetAttribute("LowPerformance") == true
end

local function isNear(zoneId: number): boolean
	local origin = ZoneConfig.Get(zoneId).Origin
	return (workspace.CurrentCamera.CFrame.Position - origin).Magnitude < HEAR_RANGE
end

-- Rumbles ---------------------------------------------------------------------

local function rumble(zoneId: number, moment: FinaleConfig.Moment)
	if not isNear(zoneId) then
		return
	end
	NotificationController.Show(moment.Text, 3.5, Color3.fromRGB(40, 110, 180))
	CameraController.Shake(0.5 + moment.Percent / 100, 1.4)
	SoundController.Play("Rumble")
	local field = MeltConfig.Fields[zoneId]
	local lowX = if field.Rise then field.Rise.FromX else field.Corner.X -- the castle, not the village before it
	local wide = field.Corner.X + field.CellsX * MeltConfig.Cell - lowX
	local top = field.Corner.Y + field.CellsY * MeltConfig.Cell
	for _ = 1, if isLow() then 3 else FinaleConfig.MomentShards do
		-- From wherever the ice is highest at this spot, on the side that faces the beach.
		local x = lowX + random:NextNumber(0.08, 0.92) * wide
		local z = field.Corner.Z + random:NextNumber(0.1, 0.6) * field.CellsZ * MeltConfig.Cell
		-- In a cave, start under the roof.
		local from = if field.Basin and field.Basin.Cave then field.Corner.Y + (top - field.Corner.Y) * random:NextNumber(0.3, 0.75) else top + 10
		local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, field.Corner.Y - top - 6, 0), terrainOnly)
		if hit and hit.Position.Y > MeltConfig.GetFloor(field, hit.Position) + 6 then
			IceBreakController.Shatter(hit.Position + Vector3.new(0, 1, 0), 3)
			MeltEffectsController.Crack(hit.Position)
		end
		task.wait(0.09)
	end
end

local function watchMoments(zoneId: number, folder: Instance, moments: { FinaleConfig.Moment })
	local function read(): number
		local percent = folder:GetAttribute("MeltPercent")
		return if type(percent) == "number" then percent else 0
	end
	local last = read() -- someone who joins later doesn't get the earlier ones
	folder:GetAttributeChangedSignal("MeltPercent"):Connect(function()
		local now = read()
		for index = #moments, 1, -1 do
			local moment = moments[index]
			if last < moment.Percent and now >= moment.Percent then
				if folder:GetAttribute("FinaleAt") == nil then
					task.spawn(rumble, zoneId, moment)
				end
				break -- one at a time, also after a huge collapse
			end
		end
		last = now
	end)
end

-- Card ------------------------------------------------------------------------

local function text(parent: Instance, value: string, size: number, color: Color3, position: UDim2, extent: UDim2)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = UiStyleConfig.Font
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeColor3 = UiStyleConfig.Outline
	label.TextStrokeTransparency = 0.3
	label.Position = position
	label.Size = extent
	label.Parent = parent
end

local function showCard(zoneId: number, seconds: number, share: number, helpers: number)
	local gui = player:WaitForChild("PlayerGui")
	local old = gui:FindFirstChild("ZoneResult")
	if old then
		old:Destroy()
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ZoneResult"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 9
	screen.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.52)
	card.Size = UDim2.fromOffset(330, 124)
	card.BackgroundColor3 = UiStyleConfig.Navy
	card.BackgroundTransparency = 0.12
	card.Active = false
	card.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UiStyleConfig.PanelCorner)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiStyleConfig.GoldTop
	stroke.Thickness = UiStyleConfig.PanelStroke
	stroke.Parent = card

	text(card, `{ZoneConfig.Get(zoneId).Name} thawed!`, 26, UiStyleConfig.GoldTop, UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 30))
	local whole = math.floor(seconds + 0.5)
	local stats = {
		{ "Time", string.format("%d:%02d", whole // 60, whole % 60) },
		{ "Ice you broke", `{math.floor(share * 100 + 0.5)}%` },
	}
	if helpers > 1 then
		table.insert(stats, { "Party", `{helpers} players` })
	end
	for index, stat in stats do
		local width = 1 / #stats
		text(card, stat[2], 28, Color3.new(1, 1, 1), UDim2.new((index - 1) * width, 0, 0, 48), UDim2.new(width, 0, 0, 32))
		text(card, stat[1], 15, BLUE, UDim2.new((index - 1) * width, 0, 0, 84), UDim2.new(width, 0, 0, 20))
	end

	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = card
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(FinaleConfig.CardSeconds, function()
		local close = TweenService:Create(scale, TweenInfo.new(0.2), { Scale = 0 })
		close.Completed:Connect(function()
			screen:Destroy()
		end)
		close:Play()
	end)
end

function FinaleMomentsController.Start()
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local zones = workspace:WaitForChild("Zones")
	for zoneId, moments in FinaleConfig.Moments do
		task.spawn(function()
			watchMoments(zoneId, zones:WaitForChild(`Zone{zoneId}`), moments)
		end)
	end
	local result = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ZoneResult") :: RemoteEvent
	result.OnClientEvent:Connect(function(zoneId: number, seconds: number, share: number, helpers: number)
		task.wait(FinaleConfig.CardWait) -- after the first banner ...
		while CameraController.IsCutscene() do
			task.wait(0.2) -- ... and never over a cutscene
		end
		showCard(zoneId, seconds, share, helpers)
	end)
end

return FinaleMomentsController
