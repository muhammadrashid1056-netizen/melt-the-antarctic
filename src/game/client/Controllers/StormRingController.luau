--!strict
-- StormRingController: what the Storm Ring looks like (StormRingConfig): your own ring round the wrist in first person, the
-- lightning that jumps on from what a weapon hit (RingStruck), and the ring that waits to be found in the cavern. Only looks and
-- sound: StormRingService breaks the ice and decides who has found it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MeltConfig = require(Shared.Config.MeltConfig)
local StormRingConfig = require(Shared.Config.StormRingConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ToolWait = require(Shared.Util.ToolWait)
local WeaponLookConfig = require(Shared.Config.WeaponLookConfig)
local ToolModels = require(Shared.Util.ToolModels)
local BoltEffects = require(script.Parent.BoltEffects)
local CrystalEffects = require(script.Parent.CrystalEffects)
local HapticController = require(script.Parent.HapticController)
local IceBreakController = require(script.Parent.IceBreakController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local NotificationController = require(script.Parent.NotificationController)
local SoundController = require(script.Parent.SoundController)
local StormBolts = require(script.Parent.StormBolts)

local StormRingController = {}

local player = Players.LocalPlayer
local random = Random.new()
local ID = StormRingConfig.Id
local tool = ToolConfig.Get(ID)
local LEVEL = "ToolLevel_" .. ID

local worn: Model? = nil
local wornForm = 0
local glows: { { Part: BasePart, Color: Color3 } } = {}
local turn = 0
local struckAt = -10 -- os.clock

local waiting: Model? = nil -- in the cavern
local nextArc = 0
local told = false

local function getForm(owner: Player): number
	return ToolConfig.GetPlayerForm(owner, ID)
end

local function owns(): boolean
	local level = player:GetAttribute(LEVEL)
	return type(level) == "number" and level > 0
end

local function getLook(form: number): WeaponLookConfig.Form
	return WeaponLookConfig.Get(ID, form, tool.FlameColor)
end

local function build(form: number): Model?
	local model = ToolModels.BuildRing(form)
	if model then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
			end
		end
	end
	return model
end

-- The ring in first person. `wrist`: where the hand meets the arm, its Y along the arm; nil hides it. Runs every frame.
function StormRingController.Wear(wrist: CFrame?, dt: number)
	if not wrist or not owns() then
		if worn then
			worn.Parent = nil
		end
		return
	end
	local form = getForm(player)
	if not worn or wornForm ~= form then
		if worn then
			worn:Destroy()
		end
		worn, wornForm = build(form), form
		table.clear(glows)
		if worn then
			worn:ScaleTo(StormRingConfig.WornScale)
			for _, part in worn:GetDescendants() do
				if part:IsA("BasePart") and part.Name == "Core" then
					table.insert(glows, { Part = part, Color = part.Color })
				end
			end
		end
	end
	local model = worn
	if not model then
		return
	end
	local since = os.clock() - struckAt
	turn += dt * (StormRingConfig.Turn + StormRingConfig.StruckTurn * math.exp(-since * 3))
	model:PivotTo(wrist * CFrame.new(0, -StormRingConfig.Along, 0) * CFrame.Angles(StormRingConfig.Tilt, 0, 0) * CFrame.Angles(0, turn, 0))
	-- Dark after a strike, and it fills up again until the next one.
	local full = math.clamp(since / ToolWait.Get(player, 1 / tool.HitsPerSecond), 0, 1)
	local flash = math.exp(-since * 9)
	local core = getLook(form).Core
	for _, glow in glows do
		glow.Part.Color = Color3.new():Lerp(glow.Color, 0.3 + 0.7 * full * full):Lerp(core, flash * 0.6)
	end
	model.Parent = workspace.CurrentCamera
end

-- Small lightning that crawls round something, `size` studs wide.
local function crawl(place: CFrame, size: number, look: WeaponLookConfig.Form)
	local angle = random:NextNumber(0, math.pi * 2)
	local function rim(at: number, out: number): Vector3
		return place * Vector3.new(math.cos(at) * size * out, random:NextNumber(-0.25, 0.25) * size, math.sin(at) * size * out)
	end
	BoltEffects.Strike(rim(angle, 0.5), rim(angle + random:NextNumber(0.7, 1.5), 0.62), size * 0.026, look.Color, look.Core, 0.2)
end

-- One light that goes along with the lightning.
local light: PointLight? = nil
local flashedAt = -10
local function flash(place: Vector3, look: WeaponLookConfig.Form)
	local settings = StormRingConfig.Bolt.Light
	if not light then
		local at = Instance.new("Attachment")
		at.Name = "StormRingLight"
		at.Parent = workspace.Terrain
		local new = Instance.new("PointLight")
		new.Range = settings.Range
		new.Shadows = false
		new.Parent = at
		light = new
	end
	local lamp = light :: PointLight;
	(lamp.Parent :: Attachment).WorldPosition = place
	lamp.Color = look.Color
	flashedAt = os.clock()
end

local function stepLight()
	local lamp = light
	if lamp then
		local left = 1 - (os.clock() - flashedAt) / StormRingConfig.Bolt.Light.Seconds
		lamp.Enabled = left > 0
		if left > 0 then
			lamp.Brightness = StormRingConfig.Bolt.Light.Brightness * left
		end
	end
end

local function strike(owner: Player, spots: { Vector3 })
	local form = getForm(owner)
	local look = getLook(form)
	local chain = tool.Chain :: ToolConfig.Chain
	local radius = MeltConfig.GetBrush(ID, form).Radius
	if owner == player then
		struckAt = os.clock()
		HapticController.Play(ID)
		if worn and worn.Parent and player:GetAttribute("LowPerformance") ~= true then
			for _ = 1, 3 do
				crawl(worn:GetPivot(), 1, look)
			end
		end
	end
	local first = spots[1]
	if not first or (first - workspace.CurrentCamera.CFrame.Position).Magnitude > 400 then
		return
	end
	SoundController.Play("RingZap", first)
	local width = StormRingConfig.BoltWidth * (1 + 0.18 * (form - 1))
	local eye = workspace.CurrentCamera.CFrame.Position
	local bolt = StormRingConfig.Bolt
	local function getNormal(spot: Vector3): Vector3
		local way = eye - spot
		return if way.Magnitude > 0.1 then (way.Unit + Vector3.yAxis * 0.6).Unit else Vector3.yAxis
	end
	for index = 1, #spots do
		-- The ice breaks as a bolt lands on it; the first spot is what the weapon hit.
		local lands = ToolConfig.ShowSeconds + (index - 1) * chain.Step
		local spot, normal = spots[index], getNormal(spots[index])
		if index > 1 then
			task.delay(lands - chain.Step, function()
				StormBolts.Leap(spots[index - 1], spot, normal, form, look, width, chain.Step)
			end)
		end
		task.delay(lands, function()
			flash(spot + normal * 2, look)
			if index > 1 then
				CrystalEffects.Shards(spot, normal, 4, look.Color, look.Core, 1.3)
				MeltEffectsController.Burst(spot)
				IceBreakController.Shatter(spot, 3)
				SoundController.Play("ZapJump", spot)
			end
			if index == #spots and index > 1 then
				-- What is left goes off at the end.
				CrystalEffects.Star(spot, normal, radius * 0.9, look.Color, look.Core, 8)
				for _ = 1, bolt.Sparks[form] do
					local out = (random:NextUnitVector() + normal * 0.5).Unit * radius * random:NextNumber(0.8, 1.5)
					StormBolts.Leap(spot, spot + out, normal, 1, look, width * 0.6, 0.06)
				end
			end
			-- Once the hole is there: they run over what is left.
			task.wait(0.07)
			StormBolts.Crawl(spot, normal, bolt.Arcs[form] * (if index == #spots then 2 else 1), radius * (if index == #spots then 1.8 else 1.3), look, width)
		end)
	end
end

-- The ring in the cavern: large, slowly turning, with lightning crawling over it.
local function stepWaiting(folder: Instance)
	local open = StormRingConfig.IsOut(folder)
	local far = (workspace.CurrentCamera.CFrame.Position - StormRingConfig.Place).Magnitude
	if not open or owns() or far > StormRingConfig.SeenFrom then
		if waiting then
			waiting:Destroy()
			waiting = nil
		end
		return
	end
	local model = waiting
	if not model then
		model = build(4)
		if not model then
			return
		end
		model.Name = "StormRingToFind"
		model:ScaleTo(StormRingConfig.FoundScale)
		local light = Instance.new("PointLight")
		light.Color = getLook(1).Color
		light.Brightness = 1.4
		light.Range = 34
		light.Shadows = false
		light.Parent = model.PrimaryPart
		model.Parent = workspace
		waiting = model
	end
	if not told then
		told = true
		NotificationController.Show("Something crackles at the edge of the cavern. Follow the lightning!", 7, Color3.fromRGB(60, 110, 170))
	end
	local now = os.clock()
	local place = CFrame.new(StormRingConfig.Place + Vector3.new(0, math.sin(now * 1.3) * 0.5, 0)) * CFrame.Angles(math.rad(62), 0, 0) * CFrame.Angles(0, now * 0.6, 0);
	(model :: Model):PivotTo(place)
	if now >= nextArc then
		nextArc = now + random:NextNumber(StormRingConfig.ArcSeconds[1], StormRingConfig.ArcSeconds[2])
		crawl(place, StormRingConfig.FoundScale, getLook(1))
		if random:NextNumber() < 0.35 then
			-- Now and then a long one down to the ground or up into the dark, to be seen from afar.
			local out = Vector3.new(random:NextNumber(-7, 7), if random:NextNumber() < 0.5 then -5.5 else random:NextNumber(14, 26), random:NextNumber(-7, 7))
			BoltEffects.Strike(StormRingConfig.Place, StormRingConfig.Place + out, 0.16, getLook(1).Color, getLook(1).Core, 0.3)
			SoundController.Play("ZapJump", StormRingConfig.Place)
		end
	end
end

function StormRingController.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes");
	(remotes:WaitForChild("RingStruck") :: RemoteEvent).OnClientEvent:Connect(function(owner: Player, spots: { Vector3 })
		if owner then
			strike(owner, spots)
		end
	end)

	local had = owns()
	player:GetAttributeChangedSignal(LEVEL):Connect(function()
		local has = owns()
		if has and not had then
			struckAt = os.clock()
			NotificationController.Show(`You found the {tool.DisplayName}! Wear it with any weapon: lightning jumps on from what you hit.`, 8, Color3.fromRGB(60, 110, 170))
			SoundController.Play("Zap", workspace.CurrentCamera.CFrame.Position)
		end
		had = has
	end)

	task.spawn(function()
		local folder = workspace:WaitForChild("Zones"):WaitForChild(`Zone{StormRingConfig.Zone}`)
		RunService.PreRender:Connect(function()
			stepWaiting(folder)
			stepLight()
		end)
	end)
end

return StormRingController
