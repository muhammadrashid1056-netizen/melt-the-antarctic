--!strict
-- PipController: Pip, your companion. After scene C2 (AshoreStage hands him over, Adopt) he waits where he stands; go to him and pick
-- him up, and he hops on your left shoulder. In first person you don't see him there: nothing of him is drawn for you. The others see
-- him, and you do in third person and on a vehicle. The button by the grenades (P, or D-pad down) puts him down before you, and calls him
-- back from wherever he is. Only you see your own Pip on the ground.
-- The server keeps who has him and who carries him (PipService: attributes HasPip and PipRides, remote PipRide). Values: PipConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PipConfig = require(ReplicatedStorage.Shared.Config.PipConfig)
local CameraController = require(script.Parent.CameraController)
local HudLayout = require(script.Parent.HudLayout)
local PipRig = require(script.Parent.PipRig)
local SoundController = require(script.Parent.SoundController)

local PipController = {}

local CONFIG = PipConfig.Companion
local BUTTON = Color3.fromRGB(190, 62, 66) -- his scarf

-- Your own Pip on the ground, or on his way up or down.
type Own = {
	Rig: PipRig.PipRig,
	State: "Ground" | "Up" | "Down",
	Feet: CFrame, -- where he stands, or will
	From: CFrame,
	Since: number, -- seconds in this state
	Clock: number,
	Chirped: number,
	Looked: number, -- when the ground under him was last looked at
	Greeted: boolean,
	Sees: Vector3?, -- something else than you has his eye, until ...
	SeesUntil: number, -- ... this moment of his clock
}
type Rider = { Rig: PipRig.PipRig, Clock: number }

local player = Players.LocalPlayer
local own: Own? = nil
local riders: { [Player]: Rider } = {}
local inScene = false
local asking = false
local button: TextButton
local prompt: ProximityPrompt

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

local function newRig(size: number): PipRig.PipRig?
	local models = ReplicatedStorage:FindFirstChild("KettleStage")
	local source = models and models:FindFirstChild("Pip")
	if not source or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	model:ScaleTo(PipConfig.Scale * size)
	model.Name = "PipCompanion"
	model.Parent = workspace
	return PipRig.new(model)
end

local function rootOf(who: Player): BasePart?
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Where he sits on this player.
local function seatOf(who: Player): CFrame?
	local character = who.Character
	local chest = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if not chest or not chest:IsA("BasePart") then
		return nil
	end
	return chest.CFrame * CFrame.new(CONFIG.Shoulder * chest.Size) * CFrame.Angles(0, math.rad(CONFIG.Turn), 0)
end

local function groundUnder(place: Vector3, up: number): Vector3?
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local hit = workspace:Raycast(place + Vector3.new(0, up, 0), Vector3.new(0, -60, 0), params)
	return if hit then hit.Position else nil
end

-- A place on the ground before you, looking back at you; nearer if something is in the way.
local function placeBefore(offset: Vector3): CFrame?
	local root = rootOf(player)
	if not root then
		return nil
	end
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local flat = CFrame.lookAlong(root.Position, if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis)
	local goal = (flat * CFrame.new(offset)).Position
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local wall = workspace:Raycast(root.Position, goal - root.Position, params)
	if wall then
		goal = root.Position + (goal - root.Position).Unit * math.max(wall.Distance - 1, 0.5)
	end
	local ground = groundUnder(goal, 1) or root.Position - Vector3.new(0, 3, 0)
	local toYou = Vector3.new(root.Position.X - ground.X, 0, root.Position.Z - ground.Z)
	return CFrame.lookAlong(ground, if toYou.Magnitude > 0.01 then toYou.Unit else -look)
end

-- "Pick up" hangs over his head, so it doesn't cover him.
local function offer(rig: PipRig.PipRig)
	local body = rig.Model.PrimaryPart
	local place = body and body:FindFirstChild("PromptPlace")
	if body and not place then
		local new = Instance.new("Attachment")
		new.Name = "PromptPlace"
		new.Parent = body
		new.WorldPosition = body.Position + Vector3.new(0, CONFIG.Prompt, 0)
		place = new
	end
	prompt.Parent = place
end

local function setOwn(rig: PipRig.PipRig, state: "Ground" | "Up" | "Down", feet: CFrame, from: CFrame, clock: number)
	own = { Rig = rig, State = state, Feet = feet, From = from, Since = 0, Clock = clock, Chirped = -99, Looked = 0, Greeted = false, Sees = nil, SeesUntil = 0 }
	offer(rig)
end

local function clearOwn()
	prompt.Parent = nil
	if own then
		own.Rig.Model:Destroy()
		own = nil
	end
end

local function clearRider(who: Player)
	local rider = riders[who]
	riders[who] = nil
	if rider then
		rider.Rig.Model:Destroy()
	end
end

local function chirp(pip: Own)
	pip.Chirped = pip.Clock
	SoundController.Play("PipChirp")
end

-- Where he comes from or goes to: your shoulder, or beside your eyes when you can't see that.
local function atYou(): CFrame?
	if CameraController.IsFirstPerson() then
		local camera = workspace.CurrentCamera.CFrame
		return CFrame.new((camera * CFrame.new(CONFIG.Side)).Position) * CFrame.lookAlong(Vector3.zero, Vector3.new(camera.LookVector.X, 0, camera.LookVector.Z) + Vector3.new(0, 0, 1e-4))
	end
	return seatOf(player)
end

local function ask(rides: boolean)
	if asking then
		return
	end
	asking = true
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PipRide") :: RemoteFunction
		pcall(remote.InvokeServer, remote, rides)
		asking = false
	end)
end

-- What the server says, and what he is doing: he hops up, or down.
local function follow()
	local has, rides = player:GetAttribute("HasPip") == true, player:GetAttribute("PipRides") == true
	button.Visible = has
	button.Text = if rides then "Put Pip\ndown" else "Call\nPip"
	if inScene or not has then
		return
	end
	local pip = own
	if rides then
		if pip and pip.State ~= "Up" then
			pip.State, pip.Since, pip.From = "Up", 0, pip.Rig.Model:GetPivot()
			prompt.Parent = nil
			chirp(pip)
		end
	elseif not pip then
		-- From your shoulder; or you have come into the game, and he waits for you.
		local carried = riders[player] ~= nil
		local feet = placeBefore(if carried then Vector3.new(0, 0, -CONFIG.Down) else CONFIG.Near)
		local rig = if feet then newRig(1) else nil
		if rig and feet then
			clearRider(player)
			setOwn(rig, if carried then "Down" else "Ground", feet, if carried then atYou() or feet else feet, 0)
			if carried and own then
				chirp(own)
			end
		end
	elseif pip.State == "Up" then
		pip.State, pip.Since, pip.From = "Down", 0, pip.Rig.Model:GetPivot()
		offer(pip.Rig)
	end
end

local function stepOwn(pip: Own, dt: number)
	pip.Since += dt
	pip.Clock += dt
	local camera = workspace.CurrentCamera.CFrame
	local act: PipRig.Act = { Feet = pip.Feet, Look = camera.Position, Chirp = pip.Clock - pip.Chirped }
	if pip.State == "Ground" then
		if pip.Clock - pip.Looked > CONFIG.Step then
			pip.Looked = pip.Clock
			local ground = groundUnder(pip.Feet.Position, 1.2)
			if ground then
				pip.Feet = pip.Feet.Rotation + ground
			end
		end
		-- He turns to you, and asks to be picked up when you come. But first to what he has seen.
		local sees = if pip.Clock < pip.SeesUntil then pip.Sees else nil
		if sees then
			act.Look, act.Face = sees, "Surprised"
		end
		local to = Vector3.new(camera.Position.X - pip.Feet.X, 0, camera.Position.Z - pip.Feet.Z)
		local away = to.Magnitude
		if sees then
			local there = Vector3.new(sees.X - pip.Feet.X, 0, sees.Z - pip.Feet.Z)
			if there.Magnitude > 0.5 then
				act.Walk = math.clamp(math.acos(math.clamp(pip.Feet.LookVector:Dot(there.Unit), -1, 1)) * 2, 0, 1)
				pip.Feet = pip.Feet:Lerp(CFrame.lookAlong(pip.Feet.Position, there.Unit), 1 - math.exp(-5 * dt))
				act.Feet = pip.Feet
			end
		elseif away < CONFIG.Greets and away > 1 then
			local goal = CFrame.lookAlong(pip.Feet.Position, to.Unit)
			local off = math.acos(math.clamp(pip.Feet.LookVector:Dot(to.Unit), -1, 1))
			pip.Feet = pip.Feet:Lerp(goal, 1 - math.exp(-4 * dt))
			act.Feet = pip.Feet
			act.Walk = math.clamp(off * 2, 0, 1)
			if not pip.Greeted then
				pip.Greeted = true
				chirp(pip)
			end
			local beat = pip.Clock % 3.2
			local asks = ease(beat / 0.2) * (1 - ease((beat - 1.1) / 0.25))
			act.Face = if away < CONFIG.PickUp then "Pleading" elseif asks > 0.1 then "Happy" else nil
			act.Flap = asks * 0.8
			act.Jump = math.abs(math.sin(pip.Clock * 7)) * 0.14 * asks
		else
			act.Look = if away < 40 then camera.Position else nil
			if away > CONFIG.Greets * 1.5 then
				pip.Greeted = false
			end
		end
		pip.Rig.Model.Parent = workspace
	else
		local up = pip.State == "Up"
		local you = atYou()
		if not you then
			return
		end
		local way = math.clamp(pip.Since / CONFIG.Hops, 0, 1)
		local from, to = pip.From, pip.Feet
		if up then
			to = you
		end
		act.Feet = from:Lerp(to, if up then way * way * 0.5 + way * 0.5 else ease(way)) + Vector3.new(0, math.sin(way * math.pi) * CONFIG.High * (if up then 0.55 else 0.35), 0)
		act.Flap, act.Jump, act.Face = 1, 0.03, "Happy"
		if way >= 1 then
			if up then
				clearOwn()
				return
			end
			pip.State, pip.Since = "Ground", 0
			SoundController.Play("PipStep")
		end
	end
	pip.Rig:Update(pip.Clock, dt, act)
end

-- Everybody who carries theirs.
local function stepRiders(dt: number)
	local camera = workspace.CurrentCamera.CFrame.Position
	for _, who in Players:GetPlayers() do
		local seat = if who:GetAttribute("PipRides") == true and not inScene then seatOf(who) else nil
		local hidden = who == player and own ~= nil -- still on his way up
		local rider = riders[who]
		if not seat or hidden then
			if rider and who == player and not hidden and not inScene then
				rider.Rig.Model.Parent = nil -- you are between two characters; or he is about to hop down (follow)
			elseif rider then
				clearRider(who)
			end
			continue
		end
		if not rider then
			local rig = newRig(CONFIG.Size)
			if not rig then
				return
			end
			rider = { Rig = rig, Clock = math.random() * 50 }
			riders[who] = rider
		end
		-- Your own, in first person: not in the world at all, so nothing of him gets in your view.
		local shown = (seat.Position - camera).Magnitude < CONFIG.Shown and not (who == player and CameraController.IsFirstPerson())
		local model = rider.Rig.Model
		model.Parent = if shown then workspace else nil
		rider.Clock += dt
		if shown then
			local root = rootOf(who)
			local speed = if root then Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude else 0
			local quick = math.clamp((speed - 14) / 30, 0, 1)
			rider.Rig:Update(rider.Clock, dt, { Feet = seat, Sit = 1, Crouch = 0.4, Flap = quick * 0.35, Lean = quick * 10, Glad = if quick > 0.5 then 1 else 0, Look = seat * Vector3.new(0, 1, -20) })
		end
	end
end

-- He has seen something: a very quiet honk, and if he stands on the ground he turns there.
function PipController.Sees(place: Vector3, seconds: number, loudness: number)
	if player:GetAttribute("HasPip") ~= true or inScene then
		return
	end
	SoundController.Play("PipChirp", nil, loudness)
	local pip = own
	if pip and pip.State == "Ground" then
		pip.Sees, pip.SeesUntil, pip.Chirped = place, pip.Clock + seconds, pip.Clock
	end
end

-- A scene (C2, C3) is over: its Pip goes on as yours, from the very pose he is in.
function PipController.Adopt(rig: PipRig.PipRig, feet: CFrame, clock: number)
	clearOwn()
	inScene = false
	rig.Model.Parent = workspace
	setOwn(rig, "Ground", feet, feet, clock)
	if own then
		own.Greeted = true
		if player:GetAttribute("PipRides") == true then
			-- He was on your shoulder before the scene: up again.
			own.State = "Up"
			prompt.Parent = nil
			chirp(own)
		end
	end
end

local function buildButton()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PipButton"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 0
	gui.Parent = player:WaitForChild("PlayerGui")
	button = Instance.new("TextButton")
	button.Name = "Pip"
	HudLayout.PlaceLeft(button, 12 + 66 + 6, HudLayout.GrenadeRowY) -- beside the grenades
	button.Size = UDim2.fromOffset(66, 44)
	button.BackgroundColor3 = BUTTON
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 11
	button.TextWrapped = true
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
end

function PipController.Start()
	buildButton()
	prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickUpPip"
	prompt.ObjectText = "Pip"
	prompt.ActionText = "Pick up"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonB
	prompt.MaxActivationDistance = CONFIG.PickUp
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function()
		ask(true)
	end)

	local function toggle()
		if player:GetAttribute("HasPip") == true and not inScene then
			ask(player:GetAttribute("PipRides") ~= true)
		end
	end
	button.Activated:Connect(toggle)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	local context = Instance.new("InputContext")
	context.Name = "PipContext"
	local action = Instance.new("InputAction")
	action.Name = "TogglePip"
	action.Type = Enum.InputActionType.Bool
	for name, key in { KeyboardBinding = Enum.KeyCode.P, GamepadBinding = Enum.KeyCode.DPadDown } do
		local binding = Instance.new("InputBinding")
		binding.Name = name
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	context.Parent = inputs
	action.Pressed:Connect(toggle)

	-- In a scene only the scene's own Pip is there.
	local story = ReplicatedStorage:WaitForChild("StoryState", 60)
	local function scene()
		local name = if story then story:GetAttribute("Scene") else ""
		inScene = type(name) == "string" and name ~= ""
		if inScene then
			clearOwn()
			for who in table.clone(riders) do
				clearRider(who)
			end
		end
	end
	if story then
		story:GetAttributeChangedSignal("Scene"):Connect(scene)
	end
	scene()

	player:GetAttributeChangedSignal("HasPip"):Connect(follow)
	player:GetAttributeChangedSignal("PipRides"):Connect(follow)
	follow()
	Players.PlayerRemoving:Connect(clearRider)

	RunService:BindToRenderStep("Pip", Enum.RenderPriority.Camera.Value + 3, function(dt)
		if not own and not inScene and player:GetAttribute("HasPip") == true and player:GetAttribute("PipRides") ~= true then
			follow()
		end
		if own then
			stepOwn(own, dt)
		end
		stepRiders(dt)
	end)
end

return PipController
