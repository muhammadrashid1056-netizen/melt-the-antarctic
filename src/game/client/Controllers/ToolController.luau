--!strict
-- ToolController: input, aiming and the local melt effect for the player's own tool.
--
-- Input Action System (built here so it lives in Git):
--   ReplicatedStorage.Inputs.PlayContext
--     Melt        (hold)  Mouse left / ButtonR2 / on-screen Melt button
--     SwitchTool  (press) Q / ButtonY / on-screen Swap button
--     Special     right mouse button / ButtonL2 / on-screen button: the weapon's special move. Press: throws a weapon that can be
--                 thrown or calls it back, makes a flying drill grow. Hold: throws the Star Heart and
--                 steers it (Melt throws it straight, or charges it while held)
-- A weapon with a Swing starts to move when you press and hits a moment later, where you aim then.
-- Weapons with a Cooldown each have their own clock, shown as a ring round the crosshair; it goes on while you use another one.
-- The same ring shows the heat of a weapon that overheats. The Star Heart is held to steer (CometController). The Plasma
-- Drill is charged by holding and launched by letting go (stepDrill); a press while it flies makes it grow.
-- The Sunfall Staff is only pressed: SunfallController does the rest; Auto-Melt leaves it alone.
-- Auto-Melt pass (player attribute Pass_AutoMelt): the tool fires on its own while you aim. With a mouse, it fires
-- whenever the crosshair is on ice in range (no button held). With touch or a gamepad the Melt button becomes
-- a toggle: tap once to start melting, tap again to stop. The server still checks every hit.
-- Aim: where the crosshair points (CameraController.GetAimRay), whatever is there: every weapon works anywhere, also into the
-- sky; only ice melts. The tool never picks a target by itself. The arm, tool and flame are ViewmodelController (first person), ToolPoseController (third
-- person) and ToolFlame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local SunfallConfig = require(ReplicatedStorage.Shared.Config.SunfallConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ToolWait = require(ReplicatedStorage.Shared.Util.ToolWait)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local ToolComet = require(ReplicatedStorage.Shared.Util.ToolComet)
local ToolHeat = require(ReplicatedStorage.Shared.Util.ToolHeat)
local AimArc = require(script.Parent.AimArc)
local CameraController = require(script.Parent.CameraController)
local CometController = require(script.Parent.CometController)
local HapticController = require(script.Parent.HapticController)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local NotificationController = require(script.Parent.NotificationController)
local ThrowController = require(script.Parent.ThrowController)
local ShotController = require(script.Parent.ShotController)
local SoundController = require(script.Parent.SoundController)
local SunfallController = require(script.Parent.SunfallController)
local ToolFlame = require(script.Parent.ToolFlame)
local ToolHitEffects = require(script.Parent.ToolHitEffects)
local ToolPoseController = require(script.Parent.ToolPoseController)
local ViewmodelController = require(script.Parent.ViewmodelController)

local ToolController = {}

local player = Players.LocalPlayer

local remotes: Folder
local meltRemote: RemoteEvent
local meltPointRemote: RemoteEvent
local equipRemote: RemoteEvent
local chargeRemote: RemoteEvent

local melting = false
local autoToggled = false -- Auto-Melt on touch or gamepad: the Melt button toggles
local pressed = false -- since the last frame
local nextHitAt = 0
local readyAt: { [string]: number } = {} -- os.clock, by weapon with a cooldown
local castAskedAt = -10 -- os.clock: the Sunfall Staff was pressed
local hitDueAt: number? = nil -- a swing that is on its way down
local hitDueTool = ""
local struck: Aim? = nil -- what the swing that is going on will hit; the server knows already
local throwAsked = false
local specialHeld = false
local specialAt = 0 -- os.clock it was pressed
local TAP_SECONDS = 0.25 -- in third person the right mouse button also turns the camera: only a tap counts there
local throwDueAt: number? = nil -- the arm is drawn back; the weapon leaves the hand then
local told: { [string]: boolean } = {} -- how each special move works, once a session
local flame: ToolFlame.ToolFlame
local flameEnd = Vector3.zero
local heatState = ToolHeat.new()
local heatTool = "" -- the weapon that heatState is about
local RING_FROM = 0.9 -- seconds: shorter waits show no ring
local HOT, LOCKED = Color3.fromRGB(255, 176, 66), Color3.fromRGB(226, 84, 60)
local wasUsing = false
local wasMelting = false

local lesson: { Folder: Instance, OnHit: (BasePart, Vector3) -> () }? = nil -- SetLesson
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Include
aimParams.IgnoreWater = true

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getToolTip(): Attachment?
	local character = player.Character
	local model = character and character:FindFirstChild("EquippedTool")
	local tip = model and model:FindFirstChild("Tip", true)
	return if tip and tip:IsA("Attachment") then tip else nil
end

local function isIceBlock(part: Instance): boolean
	return part:IsA("BasePart") and part.Parent ~= nil and (part.Parent.Name == "Ice" or part:GetAttribute("EventBlock") == true) and part:GetAttribute("Hp") ~= nil
end

local function distanceToBlock(point: Vector3, block: BasePart): number
	local localPoint = block.CFrame:PointToObjectSpace(point)
	local half = block.Size / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

local function usingMouse(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

-- Block or Point: ice in reach, what melts. Spot: where a shot goes; Air: there is nothing there, so it flies on.
type Aim = { Part: Instance?, Block: BasePart?, Point: Vector3?, Spot: Vector3, Air: boolean, FlameEnd: Vector3, Normal: Vector3? }

-- What the crosshair points at. `keep`: the tool is already at work; the ice breaks away under it, so the spot may then be
-- slightly further off (within what the server allows).
local function findAim(root: BasePart, tool: ToolConfig.Tool, keep: boolean): Aim
	local range = tool.Range + (if keep then ToolConfig.KeepRange else 0)
	local ray = CameraController.GetAimRay()
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	local reachEnd = ray.Origin + ray.Direction * ((ray.Origin - root.Position).Magnitude + range)
	if not result then
		return { Spot = reachEnd, Air = true, FlameEnd = reachEnd }
	end
	local position = result.Position
	local block = if isIceBlock(result.Instance) then result.Instance :: BasePart else nil
	local far = if ToolConfig.IsShot(tool)
		then (position - root.Position).Magnitude
		elseif block then distanceToBlock(root.Position, block)
		else ToolConfig.GetReach(root.Position, position)
	if far > range then
		return { Spot = reachEnd, Air = true, FlameEnd = reachEnd }
	end
	return {
		Part = result.Instance,
		Block = block,
		Point = if not block and MeltConfig.IsIceHit(result) then position else nil,
		Spot = position,
		Air = false,
		FlameEnd = position,
		Normal = result.Normal,
	}
end

local function hasAutoMelt(): boolean
	return player:GetAttribute(MonetizationConfig.PassAttributePrefix .. "AutoMelt") == true
end

local function hideAll()
	flame:Hide()
	AimArc.Hide()
	HapticController.Hold(nil, 0)
	ViewmodelController.Hide()
	CameraController.SetAimState(false)
	CameraController.SetMeter(nil)
	CameraController.SetSteering(false)
	hitDueAt, struck = nil, nil
	throwDueAt = nil
	throwAsked = false
end

local function throwPrompt(): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch then "Tap Throw" elseif input == Enum.PreferredInput.Gamepad then "Press L2" else "Right-click"
end

local function orbPrompt(charges: boolean): string
	local input = UserInputService.PreferredInput
	local touch, pad = input == Enum.PreferredInput.Touch, input == Enum.PreferredInput.Gamepad
	local steer = if touch then "hold Steer" elseif pad then "hold L2" else "hold the right mouse button"
	return if charges then `Hold {if touch then "Melt" elseif pad then "R2" else "the left mouse button"} to charge the orb. Then tap to throw it or {steer} to steer it` else `Tap to throw the orb, {steer} to steer it`
end

local function ask(tool: ToolConfig.Tool, aim: Aim)
	local practice = lesson
	if practice then
		local part = aim.Part
		if aim.Point and part and part:IsA("BasePart") and part:IsDescendantOf(practice.Folder) then
			practice.OnHit(part, aim.Point)
		end
		return
	end
	if ToolConfig.IsShot(tool) then
		meltPointRemote:FireServer(aim.Spot, aim.Air)
	elseif aim.Block then
		meltRemote:FireServer(aim.Block)
	elseif aim.Point then
		meltPointRemote:FireServer(aim.Point)
	elseif not tool.Swing then
		meltPointRemote:FireServer(aim.FlameEnd, true) -- a flame in the air: so that the others see it
	end
end

-- One hit where the player aims now. `asked`: the server knows already.
local function hit(tool: ToolConfig.Tool, root: BasePart, tip: Vector3, aim: Aim, asked: boolean?)
	if not asked then
		ask(tool, aim)
	end
	local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
	if ToolConfig.IsShot(tool) or tool.Swing then
		HapticController.Play(tool.Id)
	end
	if ToolConfig.IsShot(tool) then
		CameraController.Pulse()
		ToolHitEffects.Show(player, tool.Id, eye, tip, aim.Spot, not aim.Air, true, aim.Air)
	elseif aim.Block or aim.Point then
		-- Shown at once, before the server's answer, which hides the network delay.
		CameraController.Pulse()
		ToolHitEffects.Show(player, tool.Id, eye, tip, aim.Point or aim.FlameEnd, true, aim.Point ~= nil)
	end
end

-- The Star Heart. Tap: throws it straight. Hold: charges it (from its charged form on). Charged, it stays in the hand
-- until the next tap throws it; let go too soon and the charge fades. The special
-- button throws it too, charged or not, and steers it for as long as it is held; it can also take over one that flies already.
-- The wrist flicks first, then it flies.
local orbLeavesAt: number? = nil
local chargeHeldAt: number? = nil -- os.clock: since when Melt is held with an orb in the hand
local CHARGE_AFTER = 0.18 -- seconds: a shorter press is a tap
local function stepComet(tool: ToolConfig.Tool, form: number, root: BasePart, tip: Vector3, justPressed: boolean, auto: boolean)
	local now = os.clock()
	local free = CameraController.IsMouseFree()
	local steer = specialHeld and not free
	local ready = CometController.GetReady() >= 1
	local eye = root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0)
	local ray = CameraController.GetAimRay()
	local seen = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
	local target = if seen then seen.Position else ray.Origin + ray.Direction * 200
	if CometController.IsOut() then
		chargeHeldAt, throwAsked = nil, false
		CometController.Steer(target, steer)
		return
	end
	if orbLeavesAt then
		throwAsked = false
		if now >= orbLeavesAt then
			orbLeavesAt = nil
			if CometController.Launch(eye, tip, target) then
				CometController.Steer(target, steer)
				CameraController.Pulse()
				HapticController.Play(tool.Id)
			end
		end
		return
	end
	local throw = false
	if throwAsked then
		if ready then
			throwAsked = false
			throw = true
		elseif not specialHeld then
			throwAsked = false -- a press before it is ready counts only while it is held
		end
	end
	if free or not ready then
		chargeHeldAt = nil
	elseif not ToolComet.CanCharge(tool.Comet :: ToolConfig.Comet, form) then
		throw = throw or melting or justPressed or auto
	elseif melting then
		if not chargeHeldAt and CometController.GetCharge() >= 1 then
			throw = true -- a new press with a charged one
		else
			chargeHeldAt = chargeHeldAt or now
		end
	else
		local tapped = if chargeHeldAt then now - chargeHeldAt < CHARGE_AFTER else justPressed
		-- Auto-Melt leaves a charged one alone.
		throw = throw or tapped or (auto and CometController.GetCharge() <= 0)
		chargeHeldAt = nil
	end
	if throw and ready and not free then
		chargeHeldAt = nil
		orbLeavesAt = now + ViewmodelController.FlickOrb()
	end
end

-- The Plasma Drill. Hold: it charges, which takes ToolConfig.Shot.ChargeSeconds; let go and it launches, wherever you aim. Let
-- go too soon and the charge fades. A press while one is on its way makes that one grow, and only that.
-- With Auto-Melt and a mouse it charges and launches by itself while you aim at ice.
local drillFrom: number? = nil -- os.clock it began to charge
local drillCharge = 0
local drillSpent = false -- this press made one grow: it doesn't charge the next
local function stepDrill(tool: ToolConfig.Tool, shot: ToolConfig.Shot, root: BasePart, tip: Vector3, aim: Aim, justPressed: boolean, auto: boolean, dt: number)
	local now = os.clock()
	local free = CameraController.IsMouseFree()
	if not free and (justPressed or throwAsked) and ShotController.Grow(tool) then
		ViewmodelController.Grow()
		drillSpent = justPressed
	end
	throwAsked = false
	if not melting then
		drillSpent = false
	end
	local held = (melting and not drillSpent) or (auto and not melting)
	local left = (readyAt[tool.Id] or 0) - now
	if free then
		held = false
		if drillFrom then
			drillFrom = nil
			chargeRemote:FireServer(false)
		end
	end
	if drillFrom then
		local before = drillCharge
		drillCharge = math.clamp((now - drillFrom) / shot.ChargeSeconds, 0, 1)
		if drillCharge >= 1 and before < 1 then
			ViewmodelController.ChargeOrb()
			CameraController.Pulse()
			CameraController.Shake(0.07, 0.25)
			SoundController.Play("DrillReady", tip)
			HapticController.Play("Ready")
		end
		if drillCharge >= 1 and (not held or (auto and not melting)) then
			drillFrom, drillCharge = nil, 0
			readyAt[tool.Id] = now + ToolWait.Get(player, 1 / tool.HitsPerSecond)
			ViewmodelController.Fire()
			hit(tool, root, tip, aim)
		elseif not held then
			drillFrom = nil
			chargeRemote:FireServer(false)
		end
	elseif held and left <= shot.ChargeSeconds then
		drillFrom, drillCharge = now, 0
		chargeRemote:FireServer(true)
	else
		drillCharge = math.max(drillCharge - dt * 3, 0)
	end
end

-- Heats up or cools down the weapon that overheats; it cools in your bag too.
local function stepHeat(tool: ToolConfig.Tool, form: number, firing: boolean, tip: Vector3, now: number, dt: number)
	if tool.Overheat then
		heatTool = tool.Id
	end
	local hot = ToolConfig.Tools[heatTool]
	local heat = hot and hot.Overheat
	if not heat then
		return
	end
	if ToolHeat.Step(heatState, heat, form, firing and tool == hot and not ToolWait.IsOff(player), now, dt) then
		SoundController.Play("Vent", tip)
		MeltEffectsController.Vent(tip)
	end
end

-- Runs every frame, straight after the camera moved.
local function step(dt: number)
	local justPressed = pressed
	pressed = false
	local auto = hasAutoMelt()
	if not auto then
		autoToggled = false
	end
	local toolId = player:GetAttribute("EquippedTool")
	local tool = type(toolId) == "string" and ToolConfig.Tools[toolId]
	local root = getRoot()
	if not tool or not root or CameraController.IsCutscene() then
		hideAll()
		return
	end

	local form = ToolConfig.GetPlayerForm(player, toolId :: string)
	local out = ThrowController.IsOut(toolId :: string)
	local canThrow = ThrowController.CanThrow(toolId :: string)
	if canThrow and not told[tool.Id] then
		told[tool.Id] = true
		NotificationController.Show(`{throwPrompt()} to throw the {tool.DisplayName}. Once more calls it back!`, 6)
	end
	if tool.Comet then
		local charges = ToolComet.CanCharge(tool.Comet, form)
		local key = tool.Id .. tostring(charges)
		if not told[key] then
			told[key] = true
			NotificationController.Show(orbPrompt(charges), 6)
		end
	end
	if tool.Shot and not told[tool.Id] then
		told[tool.Id] = true
		local input = UserInputService.PreferredInput
		local button = if input == Enum.PreferredInput.Touch then "Melt" elseif input == Enum.PreferredInput.Gamepad then "R2" else "the left mouse button"
		NotificationController.Show(`Hold {button} for {tool.Shot.ChargeSeconds} seconds, then let go to launch the drill. Press again while it flies to make it huge!`, 7)
	end
	CameraController.SetCrosshair(toolId :: string)
	CameraController.SetHoleSize(MeltConfig.GetBrush(toolId :: string, form).Radius)
	local ready = if canThrow then ThrowController.GetReady(toolId :: string) else 1
	local now = os.clock()
	local interval = if tool.Cooldown then ToolWait.Get(player, 1 / tool.HitsPerSecond) else 1 / tool.HitsPerSecond
	local locked = tool.Overheat ~= nil and ToolHeat.IsLocked(heatState, now)
	local loaded = true
	if out then
		CameraController.SetMeter(1, tool.FlameColor)
	elseif tool.Comet then
		ready = CometController.GetReady()
		if CometController.IsOut() then
			CameraController.SetMeter(if CometController.IsSteered() then CometController.GetLeft() else nil, tool.FlameColor)
		elseif CometController.GetCharge() > 0 then
			CameraController.SetMeter(CometController.GetCharge(), tool.FlameColor)
		else
			CameraController.SetMeter(if ready < 1 then ready else nil)
		end
	elseif tool.Overheat then
		CameraController.SetMeter(if heatState.Value > 0.02 then heatState.Value else nil, if locked or heatState.Value > 0.75 then LOCKED else HOT)
	elseif tool.Shot then
		local wait = tool.Shot.ChargeSeconds -- it can be charged for the last part of its wait
		local left = (readyAt[tool.Id] or 0) - now - wait
		loaded = left <= 0.1
		if drillCharge > 0 then
			CameraController.SetMeter(drillCharge, tool.FlameColor:Lerp(Color3.new(1, 1, 1), if drillCharge >= 1 then 0.55 else 0.25))
		else
			CameraController.SetMeter(if left > 0 then 1 - left / (interval - wait) else nil)
		end
	elseif tool.Cooldown then
		local left = (readyAt[tool.Id] or 0) - now
		loaded = left <= 0.25
		CameraController.SetMeter(if left > 0 and interval >= RING_FROM then 1 - left / interval else nil)
	else
		CameraController.SetMeter(if ready < 1 then ready else nil)
	end

	local aim = findAim(root, tool, wasMelting)
	local onTarget = aim.Block ~= nil or aim.Point ~= nil
	-- With Auto-Melt and a mouse the tool fires by itself, but only at what you point at.
	local using = not tool.Fall and not out and not throwDueAt and (melting or autoToggled or (auto and usingMouse() and onTarget)) and not CameraController.IsMouseFree() and not locked
	wasMelting = using and onTarget
	CameraController.SetAimState(onTarget)

	-- The flame glides after the crosshair instead of jumping.
	flameEnd = if using and wasUsing then flameEnd:Lerp(aim.FlameEnd, 1 - math.exp(-ViewConfig.AimSmoothing * dt)) else aim.FlameEnd
	wasUsing = using

	local charging = tool.Comet ~= nil and chargeHeldAt ~= nil and now - chargeHeldAt >= CHARGE_AFTER
	CometController.Charge(charging, dt)
	CameraController.SetSteering(tool.Comet ~= nil and CometController.IsSteered())
	if tool.Comet then
		ViewmodelController.SetOrb(CometController.GetPlace(), ready, CometController.GetCharge(), charging and CometController.GetCharge() > 0, CometController.IsSteered())
	else
		orbLeavesAt, chargeHeldAt = nil, nil
	end
	if not tool.Shot then
		drillCharge = 0
		if drillFrom then
			drillFrom = nil
			chargeRemote:FireServer(false)
		end
	end
	ViewmodelController.SetCharge(drillCharge)
	ViewmodelController.SetHeat(if tool.Overheat then heatState.Value else 0)
	local tip: Vector3
	if CameraController.IsFirstPerson() then
		tip = ViewmodelController.Update(dt, toolId :: string, using, flameEnd, form)
		ViewmodelController.SetEmpty(out, ThrowController.IsComing())
		ViewmodelController.SetLoaded(loaded)
	else
		ViewmodelController.Hide()
		local attachment = getToolTip()
		tip = if attachment then attachment.WorldPosition else root.Position
		if using or hitDueAt then
			ToolPoseController.SetAim(player, flameEnd, 0.15)
		end
	end
	stepHeat(tool, form, using, tip, now, dt)
	-- The drill sounds while it is charged.
	local working = if tool.Comet then CometController.IsOut() elseif tool.Shot then drillFrom ~= nil else using
	HapticController.Hold(if working then toolId :: string else nil, if tool.Overheat then heatState.Value else drillCharge)
	if tool.Shot and drillFrom and drillCharge > 0.12 then
		AimArc.Show(tool.Shot, root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0), aim.Spot, drillCharge, tool.FlameColor)
	else
		AimArc.Hide()
	end
	flame:Update(toolId :: string, tip, flameEnd, working, not out, if tool.Overheat then heatState.Value elseif tool.Shot then drillCharge else nil, form, if using then aim.Normal else nil)
	if tool.Comet then
		stepComet(tool, form, root, tip, justPressed, autoToggled or (auto and usingMouse() and onTarget))
		return
	end
	if tool.Shot then
		stepDrill(tool, tool.Shot, root, tip, aim, justPressed, auto and usingMouse() and onTarget, dt)
		return
	end

	if tool.Fall then
		throwAsked = false
		if justPressed and not CameraController.IsMouseFree() then
			castAskedAt = now
		end
		-- In the middle of a jump it waits until you are down.
		if now - castAskedAt < SunfallConfig.Stomp.AskSeconds and now >= (readyAt[tool.Id] or 0) and SunfallController.Begin(form, aim.Spot) then
			castAskedAt = -10
		end
		return
	end

	if throwDueAt and not canThrow then
		throwDueAt = nil -- swapped in the middle of it
	end
	-- Pressed again while the arm is still drawn back: it stays asked, and calls the weapon back as soon as it flies.
	if throwAsked and not throwDueAt then
		throwAsked = false
		if (canThrow or out) and not hitDueAt then
			if out then
				ThrowController.Use(toolId :: string, root.Position, root.Position) -- calls it back
			elseif ready >= 1 then
				throwDueAt = now + ViewConfig.ThrowWindup * ViewConfig.ThrowRelease
				ViewmodelController.Throw(ViewConfig.ThrowWindup)
				ToolPoseController.SetAim(player, flameEnd, 0.8)
				ToolPoseController.Strike(player, throwDueAt)
			end
			return
		end
	end
	if throwDueAt then
		if now >= throwDueAt then
			throwDueAt = nil
			nextHitAt = now + 0.3
			local ray = CameraController.GetAimRay()
			local seen = workspace:Raycast(ray.Origin, ray.Direction * 500, aimParams)
			ThrowController.Use(toolId :: string, root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0), if seen then seen.Position else ray.Origin + ray.Direction * 200)
			CameraController.Shake(0.07, 0.18)
		end
		return
	end
	if hitDueAt and (hitDueTool ~= toolId or out) then
		hitDueAt, struck = nil, nil
	end
	-- The server is told a ping early, so that the ice breaks when the blade lands and not later.
	if hitDueAt and not struck and onTarget and now >= hitDueAt - math.min(player:GetNetworkPing(), ToolConfig.MostPing) - ToolConfig.ShowSeconds then
		struck = aim
		ask(tool, aim)
	end
	if hitDueAt and now >= hitDueAt then
		hitDueAt = nil
		local seen = struck
		struck = nil
		if seen then
			hit(tool, root, tip, seen, true)
			ViewmodelController.Impact()
			CameraController.Shake(0.13 + 0.02 * form, 0.26)
		end
	end
	local swing = tool.Swing
	if not using or now < (if tool.Cooldown then readyAt[tool.Id] or 0 else nextHitAt) then
		return
	end
	if tool.Cooldown then
		readyAt[tool.Id] = now + interval
		ViewmodelController.Fire()
		hit(tool, root, tip, aim)
		return
	end
	-- Keeps the average rate exact although frames don't line up with it.
	nextHitAt = if now - nextHitAt < interval then nextHitAt + interval else now + interval
	if swing then
		hitDueAt, hitDueTool = now + swing.Windup, toolId :: string
		ViewmodelController.Swing(swing.Windup)
		ToolPoseController.Strike(player, now + swing.Windup)
		SoundController.Play("AxeSwing", tip)
		return
	end
	ViewmodelController.Kick()
	hit(tool, root, tip, aim)
end

-- The player's tools, in shop order (attributes ToolLevel_<Id>, 0 = not owned).
local function ownedTools(): { string }
	local ids = {}
	for toolId in ToolConfig.Tools do
		local level = player:GetAttribute("ToolLevel_" .. toolId)
		if type(level) == "number" and level > 0 and not ToolConfig.Tools[toolId].Worn then
			table.insert(ids, toolId)
		end
	end
	table.sort(ids, function(a, b)
		return ToolConfig.Tools[a].Order < ToolConfig.Tools[b].Order
	end)
	return ids
end

-- `step`: 1 the next weapon, -1 the one before.
local function switchTool(step: number)
	local current = player:GetAttribute("EquippedTool")
	if type(current) ~= "string" then
		return
	end
	local ids = ownedTools()
	if #ids < 2 or SunfallController.IsBusy() then
		return
	end
	local index = table.find(ids, current) or 0
	local nextId = ids[(index - 1 + step) % #ids + 1]
	equipRemote:FireServer(nextId)
end

-- On-screen buttons for touch. Shown only when the player is using touch.
local function buildTouchButtons(): (TextButton, TextButton, TextButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ToolButtons"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local function makeButton(name: string, text: string, size: number, position: UDim2): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.Text = text
		button.AnchorPoint = Vector2.new(1, 1)
		button.Size = UDim2.fromOffset(size, size)
		button.Position = position
		button.BackgroundColor3 = Color3.fromRGB(255, 140, 50)
		button.BackgroundTransparency = 0.15
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextScaled = true
		button.Font = Enum.Font.GothamBold
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = button
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.18, 0)
		padding.PaddingRight = UDim.new(0.18, 0)
		padding.Parent = button
		button.Parent = gui
		return button
	end

	-- Placed left of the jump button, within thumb reach.
	local melt = makeButton("MeltButton", "Melt", 90, UDim2.new(1, -150, 1, -40))
	local swap = makeButton("SwapButton", "Swap", 56, UDim2.new(1, -150, 1, -145))
	swap.BackgroundColor3 = Color3.fromRGB(80, 140, 220)
	local throw = makeButton("ThrowButton", "Throw", 56, UDim2.new(1, -215, 1, -145))
	throw.BackgroundColor3 = Color3.fromRGB(214, 84, 40)

	local function refresh()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		melt.Visible = touch
		swap.Visible = touch and #ownedTools() > 1
		local equipped = player:GetAttribute("EquippedTool")
		local tool = type(equipped) == "string" and ToolConfig.Tools[equipped] or nil
		local steers = tool ~= nil and tool.Comet ~= nil
		throw.Visible = touch and tool ~= nil and (steers or ThrowController.CanThrow(tool.Id))
		throw.Text = if steers then "Steer" elseif player:GetAttribute("ToolOut") ~= nil then "Call" else "Throw"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	player:GetAttributeChangedSignal("EquippedTool"):Connect(refresh)
	player:GetAttributeChangedSignal("ToolOut"):Connect(refresh)
	for toolId in ToolConfig.Tools do
		player:GetAttributeChangedSignal("ToolLevel_" .. toolId):Connect(refresh)
	end
	refresh()

	-- The thumb that holds Melt or Steer also turns the camera, so you can sweep while melting.
	local last: { [InputObject]: Vector3 } = {}
	for _, button in { melt, throw } do
		button.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				last[input] = input.Position
			end
		end)
	end
	UserInputService.InputChanged:Connect(function(input)
		local before = last[input]
		if before then
			local moved = input.Position - before
			last[input] = input.Position
			CameraController.AddLook(Vector2.new(moved.X, moved.Y))
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		last[input] = nil
	end)
	return melt, swap, throw
end

local function addBinding(action: InputAction, name: string, keyCode: Enum.KeyCode?, button: GuiButton?)
	local binding = Instance.new("InputBinding")
	binding.Name = name
	if keyCode then
		binding.KeyCode = keyCode
	end
	if button then
		binding.UIButton = button
	end
	binding.Parent = action
end

local function buildInputs(meltButton: TextButton, swapButton: TextButton, throwButton: TextButton)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage

	local context = Instance.new("InputContext")
	context.Name = "PlayContext"

	local melt = Instance.new("InputAction")
	melt.Name = "Melt"
	melt.Type = Enum.InputActionType.Bool
	addBinding(melt, "KeyboardBinding", Enum.KeyCode.MouseLeftButton, nil)
	addBinding(melt, "GamepadBinding", Enum.KeyCode.ButtonR2, nil)
	addBinding(melt, "TouchBinding", nil, meltButton)
	melt.Parent = context

	local switch = Instance.new("InputAction")
	switch.Name = "SwitchTool"
	switch.Type = Enum.InputActionType.Bool
	addBinding(switch, "KeyboardBinding", Enum.KeyCode.Q, nil)
	addBinding(switch, "GamepadBinding", Enum.KeyCode.ButtonY, nil)
	addBinding(switch, "TouchBinding", nil, swapButton)
	switch.Parent = context

	local throw = Instance.new("InputAction")
	throw.Name = "Special"
	throw.Type = Enum.InputActionType.Bool
	addBinding(throw, "MouseBinding", Enum.KeyCode.MouseRightButton, nil)
	addBinding(throw, "GamepadBinding", Enum.KeyCode.ButtonL2, nil)
	addBinding(throw, "TouchBinding", nil, throwButton)
	throw.Parent = context

	context.Parent = inputs

	melt.StateChanged:Connect(function(state: any)
		local equipped = ToolConfig.Tools[tostring(player:GetAttribute("EquippedTool"))]
		local comet = equipped and equipped.Comet
		if equipped and (equipped.Shot or equipped.Fall or (comet and ToolComet.CanCharge(comet, ToolConfig.GetPlayerForm(player, equipped.Id)))) then
			autoToggled = false -- holding it charges the orb or the drill
		elseif hasAutoMelt() and not usingMouse() then
			-- Auto-Melt on touch or gamepad: each press toggles melting on or off.
			if state == true then
				pressed = true
				autoToggled = not autoToggled
				NotificationController.Show(if autoToggled then "Auto-Melt on (tap Melt to stop)" else "Auto-Melt off", 2)
			end
			return
		end
		melting = state == true
		pressed = pressed or melting
	end)
	switch.Pressed:Connect(function()
		switchTool(1)
	end)
	throw.StateChanged:Connect(function(state: any)
		specialHeld = state == true
		local now = os.clock()
		local turnsView = usingMouse() and not CameraController.IsFirstPerson()
		if specialHeld then
			specialAt = now
			throwAsked = not turnsView and not CameraController.IsMouseFree()
		elseif turnsView and now - specialAt < TAP_SECONDS then
			throwAsked = true
		end
	end)
end

function ToolController.Start()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	meltRemote = remotes:WaitForChild("MeltBlock") :: RemoteEvent
	meltPointRemote = remotes:WaitForChild("MeltPoint") :: RemoteEvent
	equipRemote = remotes:WaitForChild("EquipTool") :: RemoteEvent
	chargeRemote = remotes:WaitForChild("CometCharge") :: RemoteEvent
	aimParams.FilterDescendantsInstances = { workspace:WaitForChild("Zones"), workspace.Terrain }
	flame = ToolFlame.new()
	CometController.OnLetGo = function()
		if ToolConfig.Tools[tostring(player:GetAttribute("EquippedTool"))].Comet then
			ViewmodelController.LetGoOrb()
		end
	end
	CometController.OnCharged = function()
		ViewmodelController.ChargeOrb()
		CameraController.Pulse()
		CameraController.Shake(0.05, 0.2)
	end
	CometController.OnBurst = function(place)
		if ToolConfig.Tools[tostring(player:GetAttribute("EquippedTool"))].Comet then
			ViewmodelController.BurstOrb(math.clamp(1.15 - (place - workspace.CurrentCamera.CFrame.Position).Magnitude / 90, 0.35, 1))
		end
	end

	SunfallController.OnStrike = function()
		readyAt[SunfallConfig.Id] = os.clock() + ToolWait.Get(player, 1 / ToolConfig.Get(SunfallConfig.Id).HitsPerSecond)
	end
	-- Switched off in the Debug panel: whatever still waits is ready at once.
	player:GetAttributeChangedSignal("NoCooldown"):Connect(function()
		if ToolWait.IsOff(player) then
			table.clear(readyAt)
			heatState = ToolHeat.new()
		end
	end)

	local meltButton, swapButton, throwButton = buildTouchButtons()
	buildInputs(meltButton, swapButton, throwButton)

	-- Stop melting when the character respawns.
	player.CharacterAdded:Connect(function()
		melting = false
		autoToggled = false
	end)

	RunService:BindToRenderStep("MeltTool", Enum.RenderPriority.Camera.Value + 2, step)
end

-- Ice of a story scene, on this client only: parts with the attribute Melts in `folder`. While it is set, hits go to `onHit` and
-- not to the server. nil ends it.
function ToolController.SetLesson(folder: Instance?, onHit: ((BasePart, Vector3) -> ())?)
	lesson = if folder and onHit then { Folder = folder, OnHit = onHit } else nil
	local targets: { Instance } = { workspace:WaitForChild("Zones"), workspace.Terrain }
	if folder then
		table.insert(targets, folder)
	end
	aimParams.FilterDescendantsInstances = targets
end

-- For the weapon bar.
function ToolController.Equip(toolId: string)
	if player:GetAttribute("EquippedTool") ~= toolId and not SunfallController.IsBusy() then
		equipRemote:FireServer(toolId)
	end
end

function ToolController.Switch(step: number)
	switchTool(step)
end

-- How far a weapon has recharged, 0 to 1; one that is locked by its heat counts as recharging too.
function ToolController.GetReady(toolId: string): number
	local tool = ToolConfig.Tools[toolId]
	if not tool then
		return 1
	elseif tool.Comet then
		return CometController.GetReady()
	elseif tool.Throw then
		return ThrowController.GetReady(toolId)
	elseif tool.Overheat then
		return if heatTool == toolId and ToolHeat.IsLocked(heatState, os.clock()) then 1 - heatState.Value else 1
	elseif tool.Cooldown then
		return math.clamp(1 - ((readyAt[toolId] or 0) - os.clock()) / ToolWait.Get(player, 1 / tool.HitsPerSecond), 0, 1)
	end
	return 1
end

-- For tests and other controllers.
function ToolController.IsMelting(): boolean
	return melting
end

return ToolController
