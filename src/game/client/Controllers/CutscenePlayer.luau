--!strict
-- CutscenePlayer: shows a scene of StoryConfig when StoryService starts one (remote StoryPlay) and tells it when this player is
-- through (StoryDone). The camera goes from marker to marker (Workspace.StoryMarkers, see StoryConfig), with black bars, subtitles
-- that type out with a blip for each word, item cards and text on the screen. Holding the skip button ends it for this player only.
-- Everything follows one clock, so a slow frame never puts words and pictures out of step.
-- In Studio a shot that has no marker yet shows its note, so a scene can be read before it is built.
-- Input Action System: ReplicatedStorage.Inputs.StoryContext, action Skip (E, B on a gamepad, or the button);
-- StoryAskContext, action Answer (left mouse button, A, or the button), only while a shot asks for something (Shot.Ask).
-- A scene with a Stage (C1 to C3) brings its own set and light and moves the camera itself: see Stages, KettleStage, AshoreStage and GiantsStage.
-- A scene is also time to load what comes next: LoadAheadService does that (the rule is in LoadAheadConfig). So a scene's own things
-- are there when it begins. In the black before it the camera looks at its views once, and it waits only for what is still missing
-- (stepLoading). A Stage names its things and views in Warm.
-- In Studio the workspace attribute StoryTime (seconds) holds a scene at that moment, to look at a picture.
-- Not in here: a scene you walk about in (Playable: C0, C12). Until those are built they play like any other.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local StoryConfig = require(ReplicatedStorage.Shared.Config.StoryConfig)
local UiStyleConfig = require(ReplicatedStorage.Shared.Config.UiStyleConfig)
local CameraController = require(script.Parent.CameraController)
local SoundController = require(script.Parent.SoundController)
local ToolPicture = require(script.Parent.ToolPicture)
local AshoreStage = require(script.Parent.AshoreStage)
local EmberStage = require(script.Parent.EmberStage)
local GiantsStage = require(script.Parent.GiantsStage)
local HeadMotion = require(script.Parent.HeadMotion)
local KettleStage = require(script.Parent.KettleStage)

local CutscenePlayer = {}

-- What a stage shows now. Cover: a colour over the whole picture, 0 (none) to 1.
export type View = { CFrame: CFrame, Lens: number, Cover: number, CoverColor: Color3 }
export type Stage = {
	Open: (index: number?) -> (), -- builds the set, out of sight; index: which player of the party this is
	Step: (shot: string, into: number, lasts: number, dt: number, speaker: string?) -> View,
	Close: () -> (),
	Warm: (() -> ({ Instance }, { CFrame }))?, -- what to load, and the views to look at behind the black; after Open
	IsReady: ((what: string) -> boolean)?, -- for Shot.Wait
	Since: (() -> number?)?, -- seconds the scene is on already: it goes along with something of the game
	IsSoft: (() -> boolean)?, -- after Open: it goes on from what the player sees, so there is no black before it
}
local Stages: { [string]: Stage } = { Kettle = KettleStage, Ashore = AshoreStage, Giants = GiantsStage, Ember = EmberStage }

local BIND = "StoryCutscene"
local WHITE = Color3.new(1, 1, 1)
local HANDS = { View = true, ToolButtons = true, TouchGui = true } -- what the player needs on the screen while they walk about in a scene

type Words = { From: number, Until: number, Line: StoryConfig.Line, Text: string, Letters: number, Starts: { number } } -- Starts: letters that begin a word
type Take = { From: number, Until: number, Shot: StoryConfig.Shot, Start: BasePart?, End: BasePart? }
type Playing = {
	Token: number,
	Scene: StoryConfig.Scene,
	Takes: { Take },
	Words: { Words },
	Length: number,
	Began: number,
	SkipFrom: number,
	Before: CFrame, -- the player's own view
	Lens: number,
	Shown: { CFrame: CFrame, Lens: number }, -- what the camera has now
	Came: { CFrame: CFrame, Lens: number }, -- what it had when the shot began
	Take: number,
	Word: number,
	Blips: number,
	Hidden: { ScreenGui },
	Prompts: boolean,
	Stage: Stage?,
	Free: boolean, -- the player has the camera (Shot.Free)
	HoldLook: CFrame?, -- which way the player looks in the first moment they have the camera: locking the mouse makes it jump
	HoldUntil: number,
	Loose: boolean, -- the server has let go of the player, out of sight (Shot.Loosen)
	Drift: Vector3?, -- studs from the player's eyes to where the scene had them: fades away while they have the camera
	Waited: number, -- seconds this shot waits already (Shot.Wait, Shot.Ask)
	Answered: boolean, -- Shot.Ask
	Loading: { Since: number, Views: { CFrame }, Frame: number, Left: number }?,
	Ready: boolean, -- loaded: the clock runs
	Soft: boolean, -- it began in the player's own view
	Head: HeadMotion.HeadMotion, -- for scenes of markers; a Stage has its own
}

local player = Players.LocalPlayer
local playing: Playing? = nil
local holding = false
local held = 0 -- seconds the skip button is down
local followed = false -- the screen is black for a scene that follows (Scene.Follow)

local doneRemote: RemoteEvent
local stepRemote: RemoteEvent
local finish: (taken: boolean?) -> ()
local context: InputContext
local askContext: InputContext
local screen: ScreenGui
local barScreen: ScreenGui
local curtain: ScreenGui? = nil
local bars: { Frame } = {}
local dark: Frame
local subtitle: Frame
local nameLabel: TextLabel
local lineLabel: TextLabel
local title: TextLabel
local titleScale: UIScale
local note: TextLabel
local card: Frame
local cardScale: UIScale
local cardPicture: ViewportFrame
local cardTitle: TextLabel
local cardText: TextLabel
local loads: TextLabel
local skip: TextButton
local skipFill: Frame
local skipLabel: TextLabel
local ask: TextButton
local askLabel: TextLabel

local function ease(x: number): number
	local way = math.clamp(x, 0, 1)
	return way * way * (3 - 2 * way)
end

-- Screen ------------------------------------------------------------------------

local function newLabel(name: string, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = UiStyleConfig.Font
	label.TextColor3 = WHITE
	label.TextStrokeColor3 = UiStyleConfig.Outline
	label.TextStrokeTransparency = 0.3
	label.TextWrapped = true
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Size = UDim2.new(1, 0, 0, 0)
	label.Parent = parent
	return label
end

local function newScreen(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function round(parent: Instance, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

local function stack(parent: Instance, gap: number)
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, gap)
	list.Parent = parent
end

local function buildScreen()
	-- Black over the whole display, also behind a phone's notch; everything to read or press keeps clear of that.
	barScreen = newScreen("StoryBars", 60, Enum.ScreenInsets.None)
	screen = newScreen("Story", 61, Enum.ScreenInsets.DeviceSafeInsets)
	for index = 0, 1 do
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.AnchorPoint = Vector2.new(0, index)
		bar.Position = UDim2.fromScale(0, index)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.ZIndex = 2
		bar.Parent = barScreen
		table.insert(bars, bar)
	end
	dark = Instance.new("Frame")
	dark.Name = "Dark"
	dark.Size = UDim2.fromScale(1, 1)
	dark.BackgroundColor3 = Color3.new(0, 0, 0)
	dark.BorderSizePixel = 0
	dark.Parent = barScreen
	loads = newLabel("Loads", barScreen)
	loads.Text = "Loading..."
	loads.TextSize = 20
	loads.TextStrokeTransparency = 1
	loads.AnchorPoint = Vector2.new(0.5, 1)
	loads.Position = UDim2.fromScale(0.5, 0.94)
	loads.ZIndex = dark.ZIndex + 1
	loads.Visible = false

	-- A dark strip that fades out to its sides, so words can be read on snow.
	subtitle = Instance.new("Frame")
	subtitle.Name = "Subtitle"
	subtitle.AnchorPoint = Vector2.new(0.5, 1)
	subtitle.AutomaticSize = Enum.AutomaticSize.Y
	subtitle.BackgroundColor3 = UiStyleConfig.NavyDark
	subtitle.BackgroundTransparency = 0
	subtitle.BorderSizePixel = 0
	subtitle.Parent = screen
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.35),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = subtitle
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 9)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0.06, 0), UDim.new(0.06, 0)
	pad.Parent = subtitle
	stack(subtitle, 1)
	nameLabel = newLabel("Speaker", subtitle)
	nameLabel.LayoutOrder = 1
	lineLabel = newLabel("Line", subtitle)
	lineLabel.LayoutOrder = 2
	lineLabel.RichText = true

	title = newLabel("Title", screen)
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.42)
	title.Size = UDim2.fromScale(0.86, 0)
	titleScale = Instance.new("UIScale")
	titleScale.Parent = title

	note = newLabel("Note", screen)
	note.Font = Enum.Font.Code
	note.AnchorPoint = Vector2.new(0.5, 0)
	note.Size = UDim2.fromScale(0.6, 0)
	note.TextSize = 14

	card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.4)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = UiStyleConfig.Navy
	card.BackgroundTransparency = 0.08
	card.Parent = screen
	round(card, UDim.new(0, UiStyleConfig.PanelCorner))
	local edge = Instance.new("UIStroke")
	edge.Thickness = UiStyleConfig.ButtonStroke
	edge.Color = UiStyleConfig.GoldBottom
	edge.Parent = card
	local inside = Instance.new("UIPadding")
	inside.PaddingTop, inside.PaddingBottom = UDim.new(0, 8), UDim.new(0, 12)
	inside.PaddingLeft, inside.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	inside.Parent = card
	stack(card, 2)
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card
	cardPicture = Instance.new("ViewportFrame")
	cardPicture.Name = "Picture"
	cardPicture.BackgroundTransparency = 1
	cardPicture.Ambient = Color3.fromRGB(150, 156, 172)
	cardPicture.LightColor = Color3.fromRGB(255, 250, 240)
	cardPicture.LightDirection = Vector3.new(1, -1.6, 0.8)
	cardPicture.LayoutOrder = 1
	cardPicture.Parent = card
	cardTitle = newLabel("Title", card)
	cardTitle.TextColor3 = UiStyleConfig.GoldTop
	cardTitle.LayoutOrder = 2
	cardText = newLabel("Text", card)
	cardText.TextColor3 = UiStyleConfig.SnowShade
	cardText.LayoutOrder = 3

	skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Size = UDim2.fromOffset(148, 44)
	skip.BackgroundColor3 = UiStyleConfig.Navy
	skip.BackgroundTransparency = 0.25
	skip.AutoButtonColor = false
	skip.ClipsDescendants = true
	skip.Text = ""
	skip.Parent = screen
	round(skip, UDim.new(0, UiStyleConfig.ButtonCorner))
	skipFill = Instance.new("Frame")
	skipFill.Name = "Fill"
	skipFill.BackgroundColor3 = UiStyleConfig.GoldBottom
	skipFill.BorderSizePixel = 0
	skipFill.Size = UDim2.fromScale(0, 1)
	skipFill.Parent = skip
	round(skipFill, UDim.new(0, UiStyleConfig.ButtonCorner))
	skipLabel = newLabel("Label", skip)
	skipLabel.AutomaticSize = Enum.AutomaticSize.None
	skipLabel.Size = UDim2.fromScale(1, 1)
	skipLabel.TextSize = 18
	skipLabel.ZIndex = 2

	ask = Instance.new("TextButton")
	ask.Name = "Ask"
	ask.AnchorPoint = Vector2.new(0.5, 1)
	ask.BackgroundColor3 = UiStyleConfig.Navy
	ask.BackgroundTransparency = 0.1
	ask.Text = ""
	ask.Visible = false
	ask.Parent = screen
	round(ask, UDim.new(0, UiStyleConfig.ButtonCorner))
	local rim = Instance.new("UIStroke")
	rim.Thickness = UiStyleConfig.ButtonStroke
	rim.Color = UiStyleConfig.GoldBottom
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = ask
	askLabel = newLabel("Label", ask)
	askLabel.AutomaticSize = Enum.AutomaticSize.None
	askLabel.Size = UDim2.fromScale(1, 1)
end

-- Sizes for this display: a phone lying down, one standing up, or a monitor.
local function layout()
	local size = barScreen.AbsoluteSize
	local short = math.min(size.X, size.Y)
	local text = math.clamp(math.round(short * 0.047), 18, 32)
	local bar = math.round(size.Y * (if size.X > size.Y then 0.1 else 0.13))
	lineLabel.TextSize, nameLabel.TextSize = text, math.round(text * 0.8)
	title.TextSize = math.clamp(math.round(short * 0.11), 34, 84)
	cardTitle.TextSize, cardText.TextSize = math.round(text * 1.3), math.round(text * 0.85)
	cardPicture.Size = UDim2.fromOffset(short * 0.3, short * 0.24)
	card.Size = UDim2.fromOffset(math.clamp(short * 0.7, 240, 420), 0)
	local wide = if size.X > size.Y then 0.74 else 0.98
	if playing and playing.Free and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		wide = 0.34 -- between the thumbs
	end
	subtitle.Size = UDim2.fromOffset(math.min(size.X * wide, 980), 0)
	subtitle.Position = UDim2.new(0.5, 0, 1, -bar - 8)
	skip.Position = UDim2.new(1, -14, 0, bar + 8)
	note.Position = UDim2.new(0.5, 0, 0, bar + 6)
	askLabel.TextSize = text
	ask.Size = UDim2.fromOffset(text * 12, math.max(text * 2.2, 48))
	ask.Position = UDim2.new(0.5, 0, 1, -bar - 18)
	for _, frame in bars do
		frame.Size = UDim2.new(1, 0, 0, bar)
	end
end

local function nameSkip()
	local input = UserInputService.PreferredInput
	skipLabel.Text = if input == Enum.PreferredInput.KeyboardAndMouse then "Hold E to skip" elseif input == Enum.PreferredInput.Gamepad then "Hold B to skip" else "Hold to skip"
end

-- A scene as one clock ------------------------------------------------------------

local function lettersOf(text: string): string
	return (string.gsub(text, "</?i>", ""))
end

local function findMarker(name: string): BasePart?
	local markers = workspace:FindFirstChild(StoryConfig.MarkerFolder)
	local marker = markers and markers:FindFirstChild(name)
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function plan(sceneId: string, giant: StoryConfig.Giant): ({ Take }, { Words }, number)
	local seconds, total = StoryConfig.GetTimings(sceneId, giant)
	local takes: { Take } = {}
	local words: { Words } = {}
	local at = 0
	for index, shot in StoryConfig.GetShots(sceneId, giant) do
		local name = StoryConfig.GetMarker(sceneId, index)
		table.insert(takes, { From = at, Until = at + seconds[index], Shot = shot, Start = findMarker(name), End = findMarker(name .. "_End") })
		local from = at
		for _, line in shot.Lines or {} do
			from = if line.At then at + line.At else from
			for _, piece in StoryConfig.Split(line.Text) do
				local plain = lettersOf(piece)
				local starts = {}
				local letters = 0
				local blank = true
				for _, code in utf8.codes(plain) do
					letters += 1
					if blank and code ~= 32 then
						table.insert(starts, letters)
					end
					blank = code == 32
				end
				local lasts = math.min(StoryConfig.GetPieceSeconds(piece), line.Lasts or math.huge)
				table.insert(words, { From = from, Until = from + lasts, Line = line, Text = piece, Letters = letters, Starts = starts })
				from += lasts
			end
			from += if line.Beat then StoryConfig.BeatSeconds else 0
		end
		at += seconds[index]
	end
	return takes, words, total
end

-- An <i> that a cut left open would show as plain text.
local function whole(text: string): string
	local opens, closes = select(2, string.gsub(text, "<i>", "")), select(2, string.gsub(text, "</i>", ""))
	return string.rep("<i>", closes - opens) .. text .. string.rep("</i>", opens - closes)
end

-- Playing ---------------------------------------------------------------------------

local function slideBars(shown: boolean)
	for index, bar in bars do
		local away = UDim2.new(0, 0, index - 1, (index * 2 - 3) * bar.Size.Y.Offset)
		TweenService:Create(bar, TweenInfo.new(StoryConfig.FadeSeconds), { Position = if shown then UDim2.fromScale(0, index - 1) else away }):Play()
	end
end

-- The player looks and walks themself, or the scene does it for them.
local function setFree(now: Playing, free: boolean)
	if now.Free == free then
		return
	end
	now.Free = free
	for _, other in now.Hidden do
		if HANDS[other.Name] and other.Parent then
			other.Enabled = free
		end
	end
	if free then
		now.HoldLook = CFrame.lookAlong(Vector3.zero, workspace.CurrentCamera.CFrame.LookVector)
		now.HoldUntil = os.clock() + StoryConfig.HoldLookSeconds
		now.Drift = nil
		CameraController.SetCutscene(false)
	else
		CameraController.SetCutscene(true, function()
			finish(true)
		end)
	end
	CameraController.SetHint(not free)
	layout()
	slideBars(not free)
	stepRemote:FireServer(now.Token, if free then "Walk" else "Hold")
end

local function showTake(now: Playing, index: number)
	now.Take = index
	now.Waited, now.Loose, now.Answered = 0, false, false
	if now.Takes[index].Shot.Board then
		stepRemote:FireServer(now.Token, "Board")
	end
	setFree(now, now.Takes[index].Shot.Free == true)
	now.Came = now.Shown
	local take = now.Takes[index]
	local shot = take.Shot
	title.Text = shot.Screen or ""
	title.Visible = shot.Screen ~= nil
	local long = shot.Screen ~= nil and #shot.Screen > StoryConfig.LongScreen
	titleScale.Scale = if shot.Free then 0.5 elseif long then 0.62 else 1 -- a hint while you play, above the crosshair
	title.Position = UDim2.fromScale(0.5, if shot.Free then 0.2 elseif long then 0.72 else 0.42) -- a sentence: lower, clear of the picture
	ask.Visible = shot.Ask ~= nil
	askLabel.Text = shot.Ask or ""
	askContext.Enabled = shot.Ask ~= nil
	note.Visible = RunService:IsStudio() and take.Start == nil and now.Stage == nil
	note.Text = `{StoryConfig.GetMarker(now.Scene.Id, index)}: {shot.Note}`
	local item = shot.Card
	card.Visible = item ~= nil
	if item then
		cardTitle.Text, cardText.Text = item.Title, item.Text
		cardText.Visible = item.Text ~= ""
		cardPicture.Visible = item.Tool ~= nil
		if item.Tool then
			ToolPicture.Draw(cardPicture, item.Tool, 1)
		end
		local size = barScreen.AbsoluteSize
		card.Position = UDim2.fromScale(if item.Aside and size.X > size.Y then 0.25 else 0.5, 0.4)
		cardScale.Scale = 0.7
		TweenService:Create(cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

local function showWords(now: Playing, index: number)
	now.Word = index
	now.Blips = 0
	local words = now.Words[index]
	local line = words.Line
	local speaker = StoryConfig.Speakers[line.Who]
	local radio = line.Who == "Juno" and now.Scene.Radio and not now.Takes[now.Take].Shot.InPerson
	nameLabel.Text = if radio then `{speaker.Name}  ·  radio` else speaker.Name
	nameLabel.TextColor3 = speaker.Color
	lineLabel.TextColor3 = if line.As then StoryConfig.Borrowed else WHITE
	lineLabel.Text = whole(words.Text)
end

local function stepWords(now: Playing, t: number)
	local nextWords = now.Words[now.Word + 1]
	while nextWords and t >= nextWords.From do
		showWords(now, now.Word + 1)
		nextWords = now.Words[now.Word + 1]
	end
	local words = now.Words[now.Word]
	subtitle.Visible = words ~= nil and t < words.Until
	if not words or not subtitle.Visible then
		return
	end
	local typed = math.floor((t - words.From) / StoryConfig.TypeSeconds) + 1
	lineLabel.MaxVisibleGraphemes = if typed >= words.Letters then -1 else typed
	local spoken = words.Starts[now.Blips + 1]
	if spoken and typed >= spoken then
		while words.Starts[now.Blips + 1] and typed >= words.Starts[now.Blips + 1] do
			now.Blips += 1
		end
		SoundController.Play(StoryConfig.Speakers[words.Line.Who].Blip)
	end
end

local function lensOf(marker: BasePart): number
	local lens = marker:GetAttribute("Lens")
	return if type(lens) == "number" then lens else StoryConfig.Lens
end

local function stepCamera(now: Playing, t: number, dt: number)
	local take = now.Takes[now.Take]
	local start = take.Start
	local at, lens = now.Came.CFrame, now.Came.Lens
	if start then
		at, lens = start.CFrame, lensOf(start)
		local stop = take.End
		if stop then
			local way = ease((t - take.From) / (take.Until - take.From))
			at, lens = at:Lerp(stop.CFrame, way), lens + (lensOf(stop) - lens) * way
		end
		local glide = start:GetAttribute("Glide")
		if type(glide) == "number" and glide > 0 and now.Take > 1 then
			local way = ease((t - take.From) / glide)
			at, lens = now.Came.CFrame:Lerp(at, way), now.Came.Lens + (lens - now.Came.Lens) * way
		end
	end
	now.Shown = { CFrame = at, Lens = lens }
	local camera = workspace.CurrentCamera
	camera.CFrame = if start then now.Head:Step(at, dt) else at
	camera.FieldOfView = lens
end

-- Who is saying something at this moment, letter by letter.
local function speakerAt(now: Playing, t: number): string?
	local words = now.Words[now.Word]
	return if words and t < math.min(words.Until, words.From + words.Letters * StoryConfig.TypeSeconds) then words.Line.Who else nil
end

local function stepStage(now: Playing, stage: Stage, t: number, dt: number): View
	local take = now.Takes[now.Take]
	local view = stage.Step(take.Shot.Id or "", t - take.From, take.Until - take.From, dt, speakerAt(now, t))
	local camera = workspace.CurrentCamera
	if now.Free then
		if now.HoldLook and os.clock() < now.HoldUntil then
			camera.CFrame = now.HoldLook + camera.CFrame.Position
		end
		-- From the scene's eyes into the player's own without a step. (The camera script moves it a few frames later.)
		local drift = if now.Drift then now.Drift * math.exp(-dt / StoryConfig.DriftSeconds) else now.Shown.CFrame.Position - camera.CFrame.Position
		if now.Drift or drift.Magnitude > StoryConfig.DriftLeast then
			now.Drift = if drift.Magnitude > StoryConfig.DriftMost then Vector3.zero else drift
			camera.CFrame += now.Drift :: Vector3
		end
		camera.CFrame *= view.CFrame -- the swell: only a little roll
		return view
	end
	now.Shown = { CFrame = view.CFrame, Lens = view.Lens }
	camera.CFrame, camera.FieldOfView = view.CFrame, view.Lens
	return view
end

-- `taken`: another scene has the camera now.
function finish(taken: boolean?)
	local now = playing
	if not now then
		return
	end
	playing = nil
	CameraController.SetHint(true)
	holding, held = false, 0
	context.Enabled, askContext.Enabled = false, false
	RunService:UnbindFromRenderStep(BIND)
	loads.Visible = false
	screen.Enabled = false
	cardPicture:ClearAllChildren()
	if now.Stage then
		now.Stage.Close()
	end
	dark.BackgroundColor3 = Color3.new(0, 0, 0)
	doneRemote:FireServer(now.Token)
	for _, other in now.Hidden do
		if other.Parent then
			other.Enabled = true
		end
	end
	ProximityPromptService.Enabled = now.Prompts
	local deck = now.Scene.Deck
	local soft = now.Free and deck == nil -- the player has the camera already: nothing to hide
	dark.BackgroundTransparency = if taken or soft then 1 else 0
	local function reveal()
		TweenService:Create(dark, TweenInfo.new(StoryConfig.FadeSeconds), { BackgroundTransparency = 1 }):Play()
		slideBars(false)
		task.delay(StoryConfig.FadeSeconds, function()
			if not playing then
				barScreen.Enabled = false
			end
		end)
	end
	if deck then
		followed = now.Scene.Follow == true and not taken
		-- Black until the server has brought you back.
		task.spawn(function()
			local until_ = os.clock() + 4
			while not playing and os.clock() < until_ do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and (root.Position - deck[1]).Magnitude > 1000 then
					break
				end
				task.wait()
			end
			if playing then
				return
			end
			task.wait(0.5)
			local follows = os.clock() + (if now.Scene.Follow then StoryConfig.FollowSeconds else 0)
			while not playing and os.clock() < follows do
				task.wait()
			end
			if not playing then
				followed = false
				workspace.CurrentCamera.CFrame = now.Before.Rotation + workspace.CurrentCamera.CFrame.Position
				reveal()
			end
		end)
	end
	if not taken and not soft then
		-- Out of the dark, back in the player's own eyes, looking where they looked.
		workspace.CurrentCamera.CFrame = now.Before
		CameraController.SetCutscene(false)
		workspace.CurrentCamera.FieldOfView = now.Lens
	end
	if not deck then
		reveal()
	end
end

-- Behind the black: loads what the scene needs and looks at its views, round and round. True when it may begin.
local function stepLoading(now: Playing): boolean
	local loading = now.Loading
	if not loading then
		local things: { Instance }, views: { CFrame } = {}, {}
		if now.Stage and now.Stage.Warm then
			local ok, first, second = pcall(now.Stage.Warm)
			if ok then
				things, views = first, second
			else
				warn(`CutscenePlayer: {now.Scene.Id} could not warm up: {first}`)
			end
		end
		for _, take in now.Takes do
			for _, marker in { take.Start, take.End } do
				table.insert(views, (marker :: BasePart).CFrame)
			end
		end
		local new = { Since = os.clock(), Views = views, Frame = 0, Left = 1 }
		now.Loading = new
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, things)
			new.Left = 0
		end)
		return false
	end
	local past = os.clock() - loading.Since
	loading.Frame += 1
	local seen = #loading.Views == 0 or loading.Frame > #loading.Views * StoryConfig.LoadFrames
	if #loading.Views > 0 then
		local camera = workspace.CurrentCamera
		camera.CFrame = loading.Views[loading.Frame // StoryConfig.LoadFrames % #loading.Views + 1]
		camera.FieldOfView = StoryConfig.Lens
	end
	loads.Visible = past > StoryConfig.LoadHint
	loads.TextTransparency = 0.45 + 0.3 * math.sin(past * 3)
	local here = player:GetAttribute("StoryLoaded")
	return past >= StoryConfig.LoadMost or (seen and loading.Left == 0 and here == now.Token and past >= StoryConfig.LoadLeast)
end

local function sinceOf(stage: Stage?): number
	return if stage and stage.Since then stage.Since() or 0 else 0
end

local function step(dt: number)
	local now = playing
	if not now then
		return
	end
	local fade = StoryConfig.FadeSeconds
	local t = os.clock() - now.Began - fade
	if not now.Ready then
		dark.BackgroundTransparency = math.clamp(-t / fade, 0, 1) -- the player's own view goes dark first
		if t < 0 then
			return
		end
		now.Ready = stepLoading(now)
		now.Began = os.clock() - fade - sinceOf(now.Stage) -- the scene's clock starts when it is loaded
		if not now.Ready then
			return
		end
		loads.Visible = false
		t = sinceOf(now.Stage)
	end
	local frozen = if RunService:IsStudio() then workspace:GetAttribute("StoryTime") else nil
	if type(frozen) == "number" then
		t = frozen
		if now.Take > 0 and t < now.Takes[now.Take].From then
			now.Take, now.Word = 0, 0
		end
	end
	if t >= now.Length then
		finish()
		return
	end
	local current = now.Takes[now.Take]
	local wait = if current then current.Shot.Wait or current.Shot.Ask else nil
	if current and wait and t >= current.Until and type(frozen) ~= "number" then
		local stage = now.Stage
		local ready = now.Answered
		if not current.Shot.Ask then
			ready = stage == nil or stage.IsReady == nil or stage.IsReady(wait)
		end
		if now.Waited < (current.Shot.WaitMost or 0) and not ready then
			local late = t - current.Until + 0.001
			now.Waited += late
			now.Began += late -- the clock stands still
			t = current.Until - 0.001
		end
	end
	while now.Take == 0 or t >= now.Takes[now.Take].Until and now.Takes[now.Take + 1] do
		showTake(now, now.Take + 1)
	end
	local take = now.Takes[now.Take]
	if take.Shot.Loosen and not now.Loose and t >= take.Until - take.Shot.Loosen then
		now.Loose = true
		stepRemote:FireServer(now.Token, "Loosen")
	end
	stepWords(now, t)
	-- A stage ends on its last picture: a cut, not a fade.
	local shown = math.min(if now.Soft then 1 else t / fade, if now.Stage then 1 else (now.Length - t) / fade, 1)
	if now.Stage then
		-- A fault in a set must never keep anyone in the scene.
		local ok, result = pcall(stepStage, now, now.Stage, t, dt)
		if not ok then
			warn(`CutscenePlayer: {now.Scene.Id} stopped: {result}`)
			finish()
			return
		end
		local view = result :: View
		dark.BackgroundColor3 = if shown < 1 then Color3.new(0, 0, 0) else view.CoverColor
		shown = math.min(shown, 1 - view.Cover)
	else
		stepCamera(now, t, dt)
	end
	dark.BackgroundTransparency = shown
	screen.Enabled = true
	local into, left = t - take.From, if take.Shot.Wait then math.huge else take.Until - t
	title.TextTransparency = 1 - math.clamp(math.min(into / 0.6, left / 0.5), 0, 1)
	title.TextStrokeTransparency = 0.35 + 0.65 * title.TextTransparency
	if card.Visible and into > StoryConfig.CardSeconds then
		card.Visible = false
	end

	skip.Visible = t >= now.SkipFrom
	held = if holding and skip.Visible then held + dt else math.max(held - dt * 3, 0)
	skipFill.Size = UDim2.fromScale(math.min(held / StoryConfig.HoldSeconds, 1), 1)
	if held >= StoryConfig.HoldSeconds then
		finish()
	end
end

-- Black from the first moment in the game, so nobody sees the shore before a scene that opens the story. It lifts when the
-- server says there is none (StorySoon = false), and in any case after CurtainSeconds.
local function liftCurtain()
	local old = curtain
	if not old then
		return
	end
	curtain = nil
	local black = old:FindFirstChildOfClass("Frame") :: Frame
	local lift = TweenService:Create(black, TweenInfo.new(StoryConfig.FadeSeconds), { BackgroundTransparency = 1 })
	lift.Completed:Once(function()
		old:Destroy()
	end)
	lift:Play()
end

function CutscenePlayer.LowerCurtain()
	local new = newScreen("StoryCurtain", 59, Enum.ScreenInsets.None)
	curtain = new
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Parent = new
	new.Enabled = true
	local function check()
		if player:GetAttribute("StorySoon") == false then
			liftCurtain()
		end
	end
	player:GetAttributeChangedSignal("StorySoon"):Connect(check)
	check()
	task.delay(StoryConfig.CurtainSeconds, liftCurtain)
end

local function play(sceneId: string, giant: StoryConfig.Giant, token: number, first: boolean, index: number?)
	finish(true) -- of a scene that is still on
	local black = curtain ~= nil or followed
	followed = false
	if curtain then
		curtain:Destroy()
		curtain = nil
	end
	local scene = StoryConfig.Scenes[sceneId]
	local takes, words, length = plan(sceneId, giant)
	local stage = if scene.Stage then Stages[scene.Stage] else nil
	if stage then
		stage.Open(index)
	end
	local soft = not black and stage ~= nil and stage.IsSoft ~= nil and stage.IsSoft()
	CameraController.SetCutscene(true, function()
		finish(true)
	end)
	local camera = workspace.CurrentCamera
	local own = { CFrame = camera.CFrame, Lens = camera.FieldOfView }
	local hidden: { ScreenGui } = {}
	for _, other in player:WaitForChild("PlayerGui"):GetChildren() do
		if other:IsA("ScreenGui") and other.Enabled and other ~= screen and other ~= barScreen then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	playing = {
		Token = token,
		Scene = scene,
		Takes = takes,
		Words = words,
		Length = length,
		Began = os.clock() - (if black or soft then StoryConfig.FadeSeconds else 0) - (if soft then sinceOf(stage) else 0),
		SkipFrom = if first then scene.SkipAfter or 0 else 0,
		Before = own.CFrame,
		Lens = own.Lens,
		Shown = own,
		Came = own,
		Take = 0,
		Word = 0,
		Blips = 0,
		Hidden = hidden,
		Prompts = ProximityPromptService.Enabled,
		Stage = stage,
		Free = false,
		Waited = 0,
		HoldUntil = 0,
		Loose = false,
		Answered = false,
		Loading = nil,
		Ready = soft,
		Soft = soft,
		Head = HeadMotion.new(),
	}
	ProximityPromptService.Enabled = false
	holding, held = false, 0
	layout()
	nameSkip()
	subtitle.Visible, title.Visible, card.Visible, note.Visible, skip.Visible, ask.Visible = false, false, false, false, false, false
	screen.Enabled = false
	barScreen.Enabled = true
	dark.BackgroundTransparency = if black then 0 else 1
	for index, bar in bars do
		bar.Position = UDim2.new(0, 0, index - 1, (index * 2 - 3) * bar.Size.Y.Offset)
		TweenService:Create(bar, TweenInfo.new(StoryConfig.FadeSeconds), { Position = UDim2.fromScale(0, index - 1) }):Play()
	end
	context.Enabled = true
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 2, step)
end

local function buildInputs()
	local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
	inputs.Name = "Inputs"
	inputs.Parent = ReplicatedStorage
	context = Instance.new("InputContext")
	context.Name = "StoryContext"
	context.Priority = 3000
	context.Sink = true -- E and B do nothing else meanwhile
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "Skip"
	action.Type = Enum.InputActionType.Bool
	for name, key in { Keyboard = Enum.KeyCode.E, Gamepad = Enum.KeyCode.ButtonB } do
		local binding = Instance.new("InputBinding")
		binding.Name = name
		binding.KeyCode = key
		binding.Parent = action
	end
	local touch = Instance.new("InputBinding")
	touch.Name = "Button"
	touch.UIButton = skip
	touch.Parent = action
	action.Parent = context
	context.Parent = inputs
	action.StateChanged:Connect(function(state: any)
		holding = state == true
	end)

	askContext = Instance.new("InputContext")
	askContext.Name = "StoryAskContext"
	askContext.Priority = 3001
	askContext.Enabled = false
	local answer = Instance.new("InputAction")
	answer.Name = "Answer"
	answer.Type = Enum.InputActionType.Bool
	for name, key in { Mouse = Enum.KeyCode.MouseLeftButton, Gamepad = Enum.KeyCode.ButtonA } do
		local binding = Instance.new("InputBinding")
		binding.Name = name
		binding.KeyCode = key
		binding.Parent = answer
	end
	local press = Instance.new("InputBinding")
	press.Name = "Button"
	press.UIButton = ask
	press.Parent = answer
	answer.Parent = askContext
	askContext.Parent = inputs
	answer.StateChanged:Connect(function(state: any)
		if state == true and playing then
			playing.Answered = true
		end
	end)
end

function CutscenePlayer.Start()
	buildScreen()
	buildInputs()
	barScreen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(nameSkip)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	doneRemote = remotes:WaitForChild("StoryDone") :: RemoteEvent
	stepRemote = remotes:WaitForChild("StoryStep") :: RemoteEvent
	;(remotes:WaitForChild("StoryEnd") :: RemoteEvent).OnClientEvent:Connect(function(token: number)
		if playing and playing.Token == token then
			finish() -- the server gave up waiting
		end
	end)
	;(remotes:WaitForChild("StoryPlay") :: RemoteEvent).OnClientEvent:Connect(play)
end

return CutscenePlayer
