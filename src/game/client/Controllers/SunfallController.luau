--!strict
-- SunfallController: the Sunfall Staff in your own hands (SunfallConfig). You stomp it on the ground; the view rises over the zone;
-- you move the land under the circle and strike; the star falls; and you are back in your own eyes. Once you
-- have struck, Back takes you there at once, to see it land from the ground.
-- The server (SunfallService) holds the character still and decides everything that counts; this is camera, input and looks.
--
-- Input Action System: ReplicatedStorage.Inputs.SunfallContext, on only while you aim
--   Move    WASD, arrow keys, left stick
--   Strike  left mouse button, Space, ButtonR2, ButtonA, the Strike button
--   Back    right mouse button, X, ButtonB, ButtonL2, the Back button
-- The mouse moves the land directly, and so does a finger that drags. If time runs out, the star falls where the circle is.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local SunfallConfig = require(ReplicatedStorage.Shared.Config.SunfallConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)
local CameraController = require(script.Parent.CameraController)
local CrackController = require(script.Parent.CrackController)
local HapticController = require(script.Parent.HapticController)
local ShotController = require(script.Parent.ShotController)
local SoundController = require(script.Parent.SoundController)
local SunfallEffects = require(script.Parent.SunfallEffects)
local ToolPoseController = require(script.Parent.ToolPoseController)
local ViewmodelController = require(script.Parent.ViewmodelController)

local SunfallController = {}

SunfallController.OnStrike = nil :: (() -> ())? -- the wait begins (ToolController)

local STOMP, SKY = SunfallConfig.Stomp, SunfallConfig.Sky
local BIND = "SunfallCamera"
local player = Players.LocalPlayer
local tool = ToolConfig.Get(SunfallConfig.Id)
local fall = tool.Fall :: ToolConfig.Fall

type Phase = "Stomp" | "Rise" | "Aim" | "Fall" | "Back"
type Cast = {
	Phase: Phase,
	Since: number, -- seconds in this phase
	Form: number,
	Look: WeaponLookConfig.Form,
	Area: SunfallConfig.Area,
	Ahead: Vector3, -- flat: up on the screen
	Foot: Vector3, -- where the staff strikes
	Stomped: boolean,
	Eye: CFrame, -- your own view, before
	Lens: number,
	Target: Vector3, -- where the circle goes
	Shown: Vector3, -- where it is
	Height: number, -- of the land there, softly
	Drag: Vector2, -- pixels since the last frame
	Circle: SunfallEffects.Circle?,
	From: CFrame?, -- where the way back starts
	Struck: Vector3?,
	LandsAt: number, -- os.clock
	Radius: number, -- of the circle, softly: it grows when stars merge
	Count: number, -- stars that fall as one with yours
	Friend: boolean, -- your star would join someone else's here
	FromLens: number,
	Tilt: Vector2, -- radians the view is turned from the spot to the falling star: up, to the side
	ToStar: boolean, -- on the way back it still falls: you look up to it
	Hidden: { ScreenGui },
}
local cast: Cast? = nil
local remote: RemoteEvent
local context: InputContext
local move: InputAction
local gui: ScreenGui
local hint: TextLabel
local bar: Frame
local buttons: Frame
local pad: TextButton
local strikeButton: TextButton
local timeBack: Frame

local landParams = RaycastParams.new()
landParams.FilterType = Enum.RaycastFilterType.Include
landParams.IgnoreWater = true

-- Starts and ends softly.
local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * way * (way * (way * 6 - 15) + 10)
end

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function look(for_: { Instance }?)
	landParams.FilterDescendantsInstances = for_ or { workspace:FindFirstChild("Zones") or workspace.Terrain, workspace.Terrain }
end

local function landAt(x: number, z: number, area: SunfallConfig.Area): number
	local hit = workspace:Raycast(Vector3.new(x, area.Top, z), Vector3.new(0, -1000, 0), landParams)
	return if hit then math.max(hit.Position.Y, area.Ground - 70) else area.Ground
end

-- Not only the middle, or the view would jump over every spire.
local function meanLand(place: Vector3, radius: number, area: SunfallConfig.Area): number
	local sum = landAt(place.X, place.Z, area)
	for index = 1, 4 do
		local turn = index * math.pi / 2 + 0.6
		sum += landAt(place.X + math.cos(turn) * radius * 0.6, place.Z + math.sin(turn) * radius * 0.6, area)
	end
	return sum / 5
end

local function getSky(now: Cast): CFrame
	local pitch = math.rad(SKY.Pitch)
	local down = now.Ahead * math.cos(pitch) - Vector3.yAxis * math.sin(pitch)
	local far = SKY.Far
	if now.Area.Roof then
		far = math.clamp((now.Area.Roof - now.Height) / math.sin(pitch), SKY.LeastFar, far)
	end
	local focus = Vector3.new(now.Shown.X, now.Height, now.Shown.Z)
	local eye = focus - down * far
	local low, high = now.Area.EyeLow, now.Area.EyeHigh
	if low and high then
		eye = Vector3.new(math.clamp(eye.X, low.X, high.X), eye.Y, math.clamp(eye.Z, low.Y, high.Y))
	end
	return CFrame.lookAt(eye, focus, now.Ahead)
end

-- In a low cave the lens is wider.
local function getLens(now: Cast): number
	local lens = if now.Area.Roof then math.max(SKY.Lens, 76) else SKY.Lens
	-- Wide enough for the whole circle.
	local far = (getSky(now).Position - now.Shown).Magnitude
	return math.clamp(2 * math.deg(math.atan(now.Radius / SKY.Fit / math.max(far, 1))), lens, 100)
end

local function hideGuis(now: Cast)
	for _, other in player:WaitForChild("PlayerGui"):GetChildren() do
		if other:IsA("ScreenGui") and other.Enabled and other ~= gui and not other.Name:find("^Impact") then
			other.Enabled = false
			table.insert(now.Hidden, other)
		end
	end
end

local function setAiming(on: boolean)
	context.Enabled = on
	gui.Enabled = on
end

-- Ends it. `taken`: another scene has the camera now.
local function clear(taken: boolean?)
	local now = cast
	if not now then
		return
	end
	cast = nil
	RunService:UnbindFromRenderStep(BIND)
	setAiming(false)
	if now.Circle then
		now.Circle:Destroy()
	end
	for _, other in now.Hidden do
		other.Enabled = true
	end
	if now.Phase ~= "Stomp" and not taken then
		CameraController.SetCutscene(false)
	end
end

local function setPhase(now: Cast, phase: Phase)
	now.Phase, now.Since = phase, 0
end

local function goBack(now: Cast)
	setAiming(false)
	if now.Struck then
		remote:FireServer("Leave") -- you can walk again
	end
	now.ToStar = now.Struck ~= nil and os.clock() < now.LandsAt
	now.From, now.FromLens = workspace.CurrentCamera.CFrame, workspace.CurrentCamera.FieldOfView
	setPhase(now, "Back")
end

local function getHint(now: Cast): string
	local input = UserInputService.PreferredInput
	local touch, gamepad = input == Enum.PreferredInput.Touch, input == Enum.PreferredInput.Gamepad
	if now.Struck then
		local leave = if touch then "" elseif gamepad then "B: watch from the ground" else "Right-click: watch from the ground"
		return if now.Count > 1 then `{now.Count} stars fall as one!    {leave}` else leave
	elseif now.Friend then
		return if touch then "Strike now: your stars merge!" elseif gamepad then "R2 now: your stars merge!" else "Click now: your stars merge!"
	end
	return if touch then "Drag to move the circle" elseif gamepad then "Left stick: aim    R2: strike    B: back" else "Move the mouse to aim    Click: strike    Right-click: back"
end

local function cancel()
	local now = cast
	if now and (now.Phase == "Aim" or now.Phase == "Rise") then
		remote:FireServer("Cancel")
		goBack(now)
	elseif now and now.Phase == "Fall" then
		goBack(now)
	end
end

local function strike()
	local now = cast
	if not now or not (now.Phase == "Aim" or now.Phase == "Rise" and now.Since > SKY.RiseSeconds * SKY.Strikeable) then
		return
	end
	look()
	local spot = Vector3.new(now.Shown.X, landAt(now.Shown.X, now.Shown.Z, now.Area), now.Shown.Z)
	now.Struck, now.LandsAt = spot, os.clock() + fall.Seconds
	remote:FireServer("Strike", spot)
	hint.Text = getHint(now)
	strikeButton.Visible, timeBack.Visible, pad.Visible = false, false, false
	setPhase(now, "Fall")
	if SunfallController.OnStrike then
		SunfallController.OnStrike()
	end
	ShotController.Fire(player, tool, now.Eye.Position, now.Eye.Position, spot, false)
end

-- The staff strikes the ground.
local function stomp(now: Cast)
	now.Stomped = true
	local foot = now.Foot
	SunfallEffects.Stomp(foot, 34, now.Look, now.Form)
	CrackController.Hit(foot, foot + Vector3.new(0, 5, 0), true)
	SoundController.Play("StaffStomp", foot)
	-- Both are over before the camera leaves, or its way up would tremble.
	CameraController.Shake(0.3, 0.32)
	CameraController.Kick(-1.5)
	hideGuis(now)
end

local function rise(now: Cast)
	local camera = workspace.CurrentCamera
	now.Eye, now.Lens = camera.CFrame, camera.FieldOfView
	setPhase(now, "Rise")
	CameraController.SetCutscene(true, function()
		remote:FireServer("Cancel")
		clear(true)
	end, true)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	hint.Text = getHint(now)
	-- The words and the time come up softly.
	hint.TextTransparency, hint.TextStrokeTransparency, timeBack.BackgroundTransparency, bar.BackgroundTransparency = 1, 1, 1, 1
	local soft = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, false, SKY.RiseSeconds * 0.5)
	TweenService:Create(hint, soft, { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	TweenService:Create(timeBack, soft, { BackgroundTransparency = 0.35 }):Play()
	TweenService:Create(bar, soft, { BackgroundTransparency = 0 }):Play()
	buttons.Visible = touch
	pad.Visible = touch -- it would take the mouse's clicks
	bar.Size = UDim2.fromScale(1, 1)
	strikeButton.Visible, timeBack.Visible = true, true
	setAiming(true)
	now.Circle = SunfallEffects.newCircle(now.Look)
	local root = getRoot()
	if root and not GuiService.ReducedMotionEnabled then
		SunfallEffects.Launch(root.Position, now.Look, now.Form)
		SoundController.Play("StaffRise", root.Position)
		HapticController.Blast(0.35, 0.3)
	end
end

-- Moves the circle by what the player did in this frame.
local function steer(now: Cast, dt: number, radius: number)
	local camera = workspace.CurrentCamera
	local right = now.Ahead:Cross(Vector3.yAxis)
	local keys = move:GetState() :: any
	local by = if typeof(keys) == "Vector2" then keys else Vector2.zero
	if by.Magnitude > 1 then
		by = by.Unit
	end
	local go = (right * by.X + now.Ahead * by.Y) * SKY.Speed * dt
	-- One pixel is as far as it looks on the land.
	local far = (camera.CFrame.Position - now.Shown).Magnitude
	local pixel = 2 * far * math.tan(math.rad(camera.FieldOfView / 2)) / math.max(camera.ViewportSize.Y, 1) * SKY.Sense
	local mouse = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then UserInputService:GetMouseDelta() else Vector2.zero
	-- The mouse pushes the circle; a finger pulls the land.
	go += (right * (mouse.X - now.Drag.X) - now.Ahead * (mouse.Y - now.Drag.Y)) * pixel
	now.Drag = Vector2.zero
	now.Target = SunfallConfig.Clamp(now.Area, now.Target + go)
	now.Shown = now.Shown:Lerp(now.Target, 1 - math.exp(-SKY.Sway * dt))
	now.Height += (meanLand(now.Shown, radius, now.Area) - now.Height) * (1 - math.exp(-2.6 * dt))
end

-- `shown`: 0 to 1. It fades in as you leave your own head, and out as you come back.
local function showBody(shown: number)
	local character = player.Character
	for _, part in if character then character:GetDescendants() else {} do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1 - shown
		end
	end
end

local function step(dt: number)
	local now = cast
	if not now then
		return
	end
	local root = getRoot()
	if not root then
		clear()
		return
	end
	now.Since += dt
	if now.Phase == "Stomp" then
		if player:GetAttribute("EquippedTool") ~= tool.Id then
			remote:FireServer("Cancel")
			clear()
			return
		end
		if not now.Stomped and now.Since >= STOMP.Hit then
			stomp(now)
		end
		if now.Since >= STOMP.Hit + STOMP.Rise then
			if CameraController.IsCutscene() then
				remote:FireServer("Cancel")
				clear(true)
				return
			end
			rise(now)
		end
		return
	end
	look()
	local camera = workspace.CurrentCamera
	local radius = now.Radius
	local still = GuiService.ReducedMotionEnabled
	if now.Phase == "Rise" or now.Phase == "Aim" then
		steer(now, dt, radius)
		local friend = ShotController.FindStar(now.Shown) ~= nil
		if friend ~= now.Friend then
			now.Friend = friend
			hint.Text = getHint(now)
		end
		local circle = now.Circle
		if circle then
			local shown = if now.Phase == "Aim" then 1 else ease((now.Since / SKY.RiseSeconds - 0.4) / 0.6)
			circle:Set(Vector3.new(now.Shown.X, landAt(now.Shown.X, now.Shown.Z, now.Area), now.Shown.Z), radius, now.Area.Top, shown)
		end
	end
	local sky = getSky(now)
	if now.Phase == "Rise" then
		-- One movement from your eyes to the sky: back a little, so that you see yourself, and up. All of it follows the same
		-- soft curve. The height grows by shares, not by studs: that is what looks like an even zoom.
		local way = if still then 1 else ease(now.Since / SKY.RiseSeconds)
		local hump = if still then 0 else math.sin(way * math.pi) ^ 2
		local eye = now.Eye.Position
		local ground = now.Foot.Y
		local low, top = math.max(eye.Y - ground, 2), sky.Y - ground
		local even = low + (top - low) * way
		local high = if top > low then even + (low * (top / low) ^ way - even) * SKY.Even else even
		local flat = eye:Lerp(sky.Position, way) - now.Ahead * SKY.PullBack * hump
		local ahead = CFrame.lookAlong(Vector3.zero, now.Ahead)
		local from, to = ahead:VectorToObjectSpace(now.Eye.LookVector), ahead:VectorToObjectSpace(sky.LookVector)
		local pitch = math.asin(from.Y) + (math.asin(to.Y) - math.asin(from.Y)) * way
		local turned = ahead * CFrame.Angles(0, -math.atan2(from.X, -from.Z) * (1 - way), 0) * CFrame.Angles(pitch, 0, 0)
		camera.CFrame = CFrame.new(flat.X, ground + high, flat.Z) * turned:Lerp(sky.Rotation, way)
		camera.FieldOfView = math.min(now.Lens + (getLens(now) - now.Lens) * way + SKY.Stretch * hump, 112)
		if way >= 1 then
			setPhase(now, "Aim")
		end
	elseif now.Phase == "Aim" then
		camera.CFrame = sky
		camera.FieldOfView = getLens(now)
		bar.Size = UDim2.fromScale(math.clamp(1 - now.Since / SKY.AimSeconds, 0, 1), 1)
		if now.Since >= SKY.AimSeconds then
			strike()
		end
	elseif now.Phase == "Fall" then
		-- Yours may have flown into someone else's: then that one is where you look.
		local star = ShotController.GetStar(player)
		if star then
			now.Struck, now.LandsAt = star.Point, star.LandsAt
			now.Radius += (star.Radius - now.Radius) * (1 - math.exp(-3 * dt))
			if star.Count ~= now.Count then
				now.Count = star.Count
				hint.Text = getHint(now)
			end
			local off = (star.Point - now.Shown) * Vector3.new(1, 0, 1)
			if off.Magnitude > 0.05 then
				now.Shown += off * (1 - math.exp(-2.6 * dt))
				now.Height += (meanLand(now.Shown, now.Radius, now.Area) - now.Height) * (1 - math.exp(-2.6 * dt))
				sky = getSky(now)
			end
		end
		-- It leans in a little while the star comes down, and is thrown back when it lands.
		local after = os.clock() - now.LandsAt
		local lean = if still then 0 else ease(1 + after / fall.Seconds) * 9
		if after > 0 and not still then
			lean = 9 - 16 * (1 - math.exp(-after * 5))
		end
		-- The view tilts up to the star and comes down with it.
		local flat = CFrame.lookAlong(Vector3.zero, now.Ahead)
		local down = flat:VectorToObjectSpace(sky.LookVector)
		local tilt = Vector2.zero
		if star and not still then
			local to = flat:VectorToObjectSpace(star.Star.At - sky.Position).Unit
			local follow = ease(now.Since / 1.1) * SKY.Follow
			tilt = Vector2.new(math.asin(to.Y) - math.asin(down.Y), math.clamp(-math.atan2(to.X, math.max(-to.Z, 0.05)), -0.8, 0.8)) * follow
		end
		now.Tilt = now.Tilt:Lerp(tilt, 1 - math.exp(-9 * dt))
		local turned = flat * CFrame.Angles(0, now.Tilt.Y, 0) * flat:Inverse() * sky.Rotation * CFrame.Angles(now.Tilt.X, 0, 0)
		camera.CFrame = CFrame.new(sky.Position) * turned * CFrame.new(0, 0, -lean)
		camera.FieldOfView = math.min(getLens(now) + SKY.FollowLens * math.clamp(now.Tilt.X / 0.5, 0, 1), 100)
		if now.Circle then
			if after >= 0 then
				now.Circle:Destroy()
				now.Circle = nil
			else
				now.Circle:Set(Vector3.new(now.Shown.X, landAt(now.Shown.X, now.Shown.Z, now.Area), now.Shown.Z), now.Radius, now.Area.Top, 1)
			end
		end
		if after >= SKY.StaySeconds then
			goBack(now)
		end
	elseif now.Phase == "Back" then
		-- Into your own eyes again, turned to where it struck.
		local to = now.Struck and (now.Struck - now.Eye.Position) or now.Eye.LookVector
		if now.Struck and now.ToStar then
			-- Up to the star.
			local ahead = to * Vector3.new(1, 0, 1)
			ahead = if ahead.Magnitude > 0.5 then ahead.Unit else now.Ahead
			to += (SunfallEffects.GetStart(now.Struck, ahead, fall) - now.Struck) * 0.3
		end
		local flat = Vector3.new(to.X, 0, to.Z)
		local pitch = math.clamp(math.atan2(to.Y, math.max(flat.Magnitude, 1)), -0.35, 0.95)
		flat = if flat.Magnitude > 1 or not now.Struck then flat else now.Ahead
		local own = CFrame.lookAlong(root.Position + Vector3.new(0, ToolConfig.EyeHeight, 0), flat) * CFrame.Angles(pitch, 0, 0)
		local way = if still then 1 else ease(now.Since / SKY.BackSeconds)
		if now.Circle then
			local shown = 1 - ease(now.Since / 0.35)
			if shown <= 0 or still then
				now.Circle:Destroy()
				now.Circle = nil
			else
				now.Circle:Set(Vector3.new(now.Shown.X, landAt(now.Shown.X, now.Shown.Z, now.Area), now.Shown.Z), now.Radius, now.Area.Top, shown)
			end
		end
		local from = now.From or sky
		camera.CFrame = CFrame.new(from.Position:Lerp(own.Position, way)) * from.Rotation:Lerp(own.Rotation, way)
		camera.FieldOfView = now.FromLens + (now.Lens - now.FromLens) * way
		if now.Since >= SKY.BackSeconds or still then
			camera.CFrame = own
			clear()
			return
		end
	end
	showBody(ease(((camera.CFrame.Position - root.Position).Magnitude - 4) / 9))
end

function SunfallController.IsBusy(): boolean
	return cast ~= nil
end

-- Lifts the staff. `aim`: where you look. False if there is no ground under you.
function SunfallController.Begin(form: number, aim: Vector3): boolean
	local root = getRoot()
	if cast or not root or CameraController.IsCutscene() then
		return false
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance, workspace.CurrentCamera }
	params.RespectCanCollide = true
	local camera = workspace.CurrentCamera
	local ahead = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	ahead = if ahead.Magnitude > 0.05 then ahead.Unit else root.CFrame.LookVector
	local right = ahead:Cross(Vector3.yAxis)
	local under = workspace:Raycast(root.Position, Vector3.new(0, -STOMP.GroundReach, 0), params)
	if not under then
		return false
	end
	local before = workspace:Raycast(root.Position + ahead * 2.9 + right * 0.8, Vector3.new(0, -STOMP.GroundReach, 0), params)
	local area = SunfallConfig.GetArea(root.Position)
	local away = (aim - root.Position) * Vector3.new(1, 0, 1)
	if away.Magnitude > tool.Range * 0.95 then
		away = ahead * SKY.StartAway -- at the sky
	end
	local target = SunfallConfig.Clamp(area, root.Position + away)
	-- A friend's star is falling here: you start where yours joins it.
	for _, friend in Players:GetPlayers() do
		local star = ShotController.GetStar(friend)
		if friend ~= player and star and star.LandsAt - os.clock() > STOMP.Hit + STOMP.Rise + SKY.RiseSeconds + SunfallConfig.Party.Least and (SunfallConfig.Clamp(area, star.Point) - star.Point).Magnitude < 1 then
			target = star.Point
		end
	end
	look()
	cast = {
		Phase = "Stomp" :: Phase,
		Since = 0,
		Form = form,
		Look = WeaponLookConfig.Get(tool.Id, form, tool.FlameColor),
		Area = area,
		Ahead = ahead,
		Foot = if before then before.Position else under.Position + ahead * 2.9 + right * 0.8,
		Stomped = false,
		Eye = camera.CFrame,
		Lens = camera.FieldOfView,
		Target = target,
		Shown = target,
		Height = meanLand(target, 30, area),
		Drag = Vector2.zero,
		Circle = nil,
		From = nil,
		Struck = nil,
		LandsAt = 0,
		Radius = MeltConfig.GetBrush(tool.Id, form).Radius,
		Count = 1,
		Friend = false,
		FromLens = camera.FieldOfView,
		Tilt = Vector2.zero,
		ToStar = false,
		Hidden = {},
	}
	remote:FireServer("Begin")
	ViewmodelController.Fire()
	HapticController.Play(tool.Id)
	SoundController.Play("AxeSwing", root.Position)
	SunfallEffects.Rouse(cast.Foot, STOMP.Hit, cast.Look, form, ViewmodelController.GetTip)
	if CameraController.IsFirstPerson() then
		CameraController.TurnTo(ahead, math.rad(STOMP.Look), STOMP.Hit * 0.8)
	end
	ToolPoseController.SetAim(player, root.Position + ahead * 4, STOMP.Hit + 0.8)
	ToolPoseController.Strike(player, os.clock() + STOMP.Hit)
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, step)
	return true
end

local function newButton(name: string, text: string, size: number, place: UDim2, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name, button.Text = name, text
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position, button.Size = place, UDim2.fromOffset(size, size)
	button.BackgroundColor3, button.BackgroundTransparency = color, 0.1
	button.TextColor3, button.Font, button.TextSize = Color3.new(1, 1, 1), UiStyleConfig.Font, size * 0.24
	button.ZIndex = 3
	Instance.new("UICorner", button).CornerRadius = UDim.new(0.5, 0)
	button.Parent = buttons
	return button
end

local function buildGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "SunfallSky"
	gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.Enabled, gui.DisplayOrder = false, true, false, 5
	-- A finger anywhere on it pulls the land.
	pad = Instance.new("TextButton")
	pad.Name, pad.Text, pad.BackgroundTransparency, pad.Size, pad.AutoButtonColor = "Drag", "", 1, UDim2.fromScale(1, 1), false
	pad.Parent = gui
	local held: { [InputObject]: Vector3 } = {}
	pad.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			held[input] = input.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local last = held[input]
		if last then
			held[input] = input.Position
			if cast then
				cast.Drag += Vector2.new(input.Position.X - last.X, input.Position.Y - last.Y)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		held[input] = nil
	end)
	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint, hint.Position, hint.Size = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -34), UDim2.new(0.9, 0, 0, 24)
	hint.BackgroundTransparency = 1
	hint.Font, hint.TextSize, hint.TextColor3, hint.TextStrokeTransparency = UiStyleConfig.Font, 19, Color3.new(1, 1, 1), 0.4
	hint.ZIndex = 2
	hint.Parent = gui
	local back = Instance.new("Frame")
	timeBack = back
	back.Name = "Time"
	back.AnchorPoint, back.Position, back.Size = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -22), UDim2.fromOffset(190, 6)
	back.BackgroundColor3, back.BackgroundTransparency, back.BorderSizePixel = UiStyleConfig.NavyDark, 0.35, 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
	back.Parent = gui
	bar = Instance.new("Frame")
	bar.Name = "Left"
	bar.Size, bar.BorderSizePixel, bar.BackgroundColor3 = UDim2.fromScale(1, 1), 0, Color3.fromRGB(236, 214, 170)
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
	bar.Parent = back
	buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.Size, buttons.BackgroundTransparency, buttons.ZIndex = UDim2.fromScale(1, 1), 1, 3
	buttons.Active = false
	buttons.Parent = gui
	strikeButton = newButton("Strike", "Strike", 96, UDim2.new(1, -40, 1, -50), Color3.fromRGB(196, 132, 62))
	local backButton = newButton("Back", "Back", 62, UDim2.new(1, -150, 1, -50), UiStyleConfig.Navy)
	gui.Parent = player:WaitForChild("PlayerGui")
	return strikeButton, backButton
end

local function buildInputs(strikeButton: GuiButton, backButton: GuiButton)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	context = Instance.new("InputContext")
	context.Name, context.Enabled, context.Priority = "SunfallContext", false, 3000
	move = Instance.new("InputAction")
	move.Name, move.Type = "Move", Enum.InputActionType.Direction2D
	for _, keys in { { Enum.KeyCode.W, Enum.KeyCode.S, Enum.KeyCode.A, Enum.KeyCode.D }, { Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right } } do
		local binding = Instance.new("InputBinding")
		binding.Up, binding.Down, binding.Left, binding.Right = keys[1], keys[2], keys[3], keys[4]
		binding.Parent = move
	end
	local stick = Instance.new("InputBinding")
	stick.KeyCode = Enum.KeyCode.Thumbstick1
	stick.Parent = move
	move.Parent = context
	local function press(name: string, keys: { Enum.KeyCode }, button: GuiButton, pressed: () -> ())
		local action = Instance.new("InputAction")
		action.Name, action.Type = name, Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = action
		end
		local binding = Instance.new("InputBinding")
		binding.UIButton = button
		binding.Parent = action
		action.Parent = context
		action.Pressed:Connect(pressed)
	end
	press("Strike", { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.Space, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonA }, strikeButton, strike)
	press("Back", { Enum.KeyCode.MouseRightButton, Enum.KeyCode.X, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonL2 }, backButton, cancel)
	context.Parent = inputs
end

function SunfallController.Start()
	buildInputs(buildGui())
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SunCast") :: RemoteEvent
	remote.OnClientEvent:Connect(function(owner: Player, what: string)
		if not owner then
			return
		end
		if owner == player then
			local now = cast
			if now and what == "No" or now and what == "End" and not now.Struck and now.Phase ~= "Back" then
				if now.Phase == "Stomp" then
					clear()
				else
					goBack(now)
				end
			end
			return
		end
		if what ~= "Begin" then
			return
		end
		-- Someone else stomps.
		local character = owner.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		ToolPoseController.SetAim(owner, root.Position + root.CFrame.LookVector * 4, STOMP.Hit + 0.8)
		ToolPoseController.Strike(owner, os.clock() + STOMP.Hit)
		task.delay(STOMP.Hit, function()
			if root.Parent then
				local form = ToolConfig.GetPlayerForm(owner, tool.Id)
				local foot = root.Position + root.CFrame.LookVector * 2.4 - Vector3.new(0, 2.9, 0)
				SunfallEffects.Stomp(foot, 34, WeaponLookConfig.Get(tool.Id, form, tool.FlameColor), form)
				SoundController.Play("StaffStomp", foot, 0.7)
			end
		end)
	end)
	player.CharacterRemoving:Connect(function()
		clear()
	end)
end

return SunfallController
