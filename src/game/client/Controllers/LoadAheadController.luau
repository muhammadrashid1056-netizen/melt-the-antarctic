--!strict
-- LoadAheadController: loads the meshes and pictures of a place the player isn't at yet, a few at a time (the rule in LoadAheadConfig).
-- LoadAheadService says which zone, once the map there is streamed in.
-- Player attribute LoadedAhead: the zones that are ready, as "1 2" (only to look at while testing).

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LoadAheadConfig = require(ReplicatedStorage.Shared.Config.LoadAheadConfig)

local LoadAheadController = {}

local player = Players.LocalPlayer
local known: { [string]: boolean } = {} -- each mesh and picture once
local ready: { [number]: boolean } = {}

local function collect(root: Instance?, into: { Instance })
	for _, thing in if root then root:GetDescendants() else {} do
		local key: string? = nil
		if thing:IsA("MeshPart") then
			-- Its surface is loaded along with it (scripts can't read which pictures that has).
			local surface = thing:FindFirstChildOfClass("SurfaceAppearance")
			key = thing.MeshId .. thing.TextureID .. (if surface then surface.Name else "")
		elseif thing:IsA("Decal") then
			key = thing.Texture
		elseif thing:IsA("ParticleEmitter") then
			key = thing.Texture
		end
		if key and key ~= "" and not known[key] then
			known[key] = true
			table.insert(into, thing)
		end
	end
end

local function load(things: { Instance })
	for from = 1, #things, LoadAheadConfig.Batch do
		pcall(ContentProvider.PreloadAsync, ContentProvider, table.move(things, from, math.min(from + LoadAheadConfig.Batch - 1, #things), 1, {}))
		task.wait(LoadAheadConfig.Pause)
	end
end

local function loadZone(zoneId: number)
	local place = LoadAheadConfig.Zones[zoneId]
	if not place then
		return
	end
	local things: { Instance } = {}
	local scenery = workspace:FindFirstChild("Scenery")
	for _, name in place.Scenery do
		collect(scenery and scenery:FindFirstChild(name), things)
	end
	local zones = workspace:FindFirstChild("Zones")
	collect(zones and zones:FindFirstChild(`Zone{zoneId}`), things)
	load(things)
	ready[zoneId] = true
	local names = {}
	for id in LoadAheadConfig.Zones do
		if ready[id] then
			table.insert(names, tostring(id))
		end
	end
	player:SetAttribute("LoadedAhead", table.concat(names, " "))
end

function LoadAheadController.Start()
	task.spawn(function()
		local things: { Instance } = {}
		for _, name in LoadAheadConfig.Shared do
			collect(ReplicatedStorage:WaitForChild(name, 10), things)
		end
		load(things)
	end)
	task.spawn(function() -- the server may not be there yet: nothing waits for this
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LoadAhead", 120)
		if remote and remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(loadZone)
		end
	end)
end

return LoadAheadController
