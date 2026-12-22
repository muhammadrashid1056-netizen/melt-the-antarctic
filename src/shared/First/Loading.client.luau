--!strict
-- Loading screen for the Game and the Lobby: covers the screen from the first moment (this runs from ReplicatedFirst), shows
-- the percentage of assets loaded, and fades out when the game has loaded. The Roblox default screen is removed.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local LoadingGui = require(script.Parent:WaitForChild("LoadingGui"))

local MIN_SECONDS = 1.5 -- shown at least this long so it does not flash
local FADE_SECONDS = 0.6

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local gui, setStatus = LoadingGui.Build("Melt The Antarctic", "Loading 0%")
gui.Parent = player:WaitForChild("PlayerGui")

local started = os.clock()
local total = 1
while not game:IsLoaded() do
	local queue = ContentProvider.RequestQueueSize
	total = math.max(total, queue)
	local percent = if total > 0 then math.floor((1 - queue / total) * 100) else 0
	setStatus(`Loading {math.clamp(percent, 0, 99)}%`)
	task.wait(0.1)
end
setStatus("Loading 100%")
local remaining = MIN_SECONDS - (os.clock() - started)
if remaining > 0 then
	task.wait(remaining)
end

-- fade everything out, then remove
for _, descendant in gui:GetDescendants() do
	local info = TweenInfo.new(FADE_SECONDS)
	if descendant:IsA("Frame") then
		TweenService:Create(descendant, info, { BackgroundTransparency = 1 }):Play()
	elseif descendant:IsA("TextLabel") then
		TweenService:Create(descendant, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	elseif descendant:IsA("UIStroke") then
		TweenService:Create(descendant, info, { Transparency = 1 }):Play()
	end
end
task.wait(FADE_SECONDS + 0.1)
gui:Destroy()
