--!strict
-- GeyserService: wakes the geyser once the cavern (Zone 4) is thawed. The ground shakes, the big crystal in the middle
-- bursts, and a geyser stands in its place until a Refreeze. Riding it: GeyserSimulation. Tuning: GeyserConfig.
-- Zone folder attributes: GeyserAt (server time the crystal bursts; clients shake and crack from GeyserConfig.QuakeSeconds
-- before it), GeyserOpen (the geyser erupts and takes people along).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GeyserConfig = require(ReplicatedStorage.Shared.Config.GeyserConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Config.ZoneConfig)
local GeyserSimulation = require(ReplicatedStorage.Shared.Simulation.GeyserSimulation)
local ZoneService = require(script.Parent.ZoneService)
local Remotes = require(script.Parent.Parent.Remotes)

local GeyserService = {}

local crystals: { Model } = {} -- the whole ones, kept while the geyser is open
local stumps: { Model } = {}
local version = 0 -- a Refreeze stops an older wake-up
local announceRemote: RemoteEvent

local function cavern(): Instance?
	local scenery = workspace:FindFirstChild("Scenery")
	return scenery and scenery:FindFirstChild("Cavern")
end

-- The whole crystals go, and broken stumps of them lean outwards around the vent.
local function burst()
	local home = cavern()
	if not home or #crystals > 0 then
		return
	end
	for _, model in home:GetChildren() do
		if model:IsA("Model") and model.Name == "Crystal" then
			local off = (model:GetPivot().Position - GeyserConfig.Vent) * Vector3.new(1, 0, 1)
			if off.Magnitude < GeyserConfig.CrystalReach then
				table.insert(crystals, model)
			end
		end
	end
	for index, model in crystals do
		local stump = model:Clone()
		for _, piece in stump:GetDescendants() do
			if piece:IsA("Light") or piece:IsA("ParticleEmitter") then
				piece:Destroy()
			elseif piece:IsA("BasePart") then
				piece.CanCollide = false
			end
		end
		stump.Name = "CrystalStump"
		stump:ScaleTo(stump:GetScale() * GeyserConfig.StumpScale)
		local turn = CFrame.Angles(0, index / #crystals * math.pi * 2 + 0.5, 0)
		local rise = stump:GetExtentsSize().Y * 0.36
		stump:PivotTo(CFrame.new(GeyserConfig.Vent) * turn * CFrame.new(0, rise - 1.6, -GeyserConfig.StumpRing) * CFrame.Angles(math.rad(-24), index * 1.3, 0))
		stump.Parent = home
		table.insert(stumps, stump)
		model.Parent = ServerStorage
	end
end

local function restore()
	for _, stump in stumps do
		stump:Destroy()
	end
	table.clear(stumps)
	local home = cavern()
	for _, model in crystals do
		model.Parent = home
	end
	table.clear(crystals)
end

local function wake(folder: Instance)
	version += 1
	local mine = version
	local at = workspace:GetServerTimeNow() + GeyserConfig.WakeAfter + GeyserConfig.QuakeSeconds
	folder:SetAttribute("GeyserAt", at)
	task.wait(GeyserConfig.WakeAfter)
	if version ~= mine then
		return
	end
	announceRemote:FireAllClients("Something stirs under the great crystal...", GeyserConfig.QuakeSeconds, "Celebrate")
	task.wait(GeyserConfig.QuakeSeconds)
	if version ~= mine then
		return
	end
	burst()
	folder:SetAttribute("GeyserOpen", true)
	task.wait(1.5)
	if version == mine then
		announceRemote:FireAllClients(`A geyser! Step into it to fly up to {ZoneConfig.Get(GeyserConfig.Zone + 1).Name}.`, 7, "Celebrate")
	end
end

function GeyserService.Start()
	announceRemote = Remotes.Event("Announce")
	GeyserSimulation.Start()
	local folder = ZoneService.GetZoneFolder(GeyserConfig.Zone)
	if not folder then
		return
	end
	folder:GetAttributeChangedSignal("Thawed"):Connect(function()
		if folder:GetAttribute("Thawed") == true then
			task.spawn(wake, folder)
		else
			version += 1
			folder:SetAttribute("GeyserOpen", nil)
			folder:SetAttribute("GeyserAt", nil)
			restore()
		end
	end)
end

return GeyserService
