--!strict
-- AxeIceController: the Ember Axe as it stands frozen between the two giants of Zone 1, glowing through its ice: what they froze
-- fighting over. In the story (scene C4) the giant that came free breaks the ice. Only a picture, on this client.
-- EmberStage builds the same thing for its scene (Build, Place) and hides this one meanwhile (SetAside). Values: EmberConfig.Lump.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeastConfig = require(ReplicatedStorage.Shared.Config.BeastConfig)
local EmberConfig = require(ReplicatedStorage.Shared.Config.EmberConfig)
local ToolModels = require(ReplicatedStorage.Shared.Util.ToolModels)
local BeastController = require(script.Parent.BeastController)
local IceBreakController = require(script.Parent.IceBreakController)
local IceShardModel = require(script.Parent.IceShardModel)
local SoundController = require(script.Parent.SoundController)

local AxeIceController = {}

type Crystal = { Part: BasePart, Size: Vector3, Turn: CFrame, At: Vector3 }
export type AxeIce = { Axe: Model, Glow: PointLight, Shell: { Crystal }, Base: Crystal }

local LUMP = EmberConfig.Lump
local LOOK_EVERY = 0.1 -- seconds

local player = Players.LocalPlayer
local aside = false

-- `turn`: which side it shows to the player.
function AxeIceController.GetAxe(at: Vector3, turn: CFrame): CFrame
	local lean = LUMP.Lean
	return CFrame.new(at) * turn * CFrame.new(LUMP.Axe) * CFrame.Angles(math.rad(lean.X), 0, math.rad(lean.Z)) * CFrame.Angles(0, math.rad(LUMP.Roll), 0)
end

-- `much`: 1 whole, 0 gone.
function AxeIceController.Place(ice: AxeIce, at: Vector3, turn: CFrame, much: number)
	local function put(crystal: Crystal, size: number, clear: number)
		crystal.Part.Size = crystal.Size * size
		crystal.Part.CFrame = CFrame.new(at) * turn * CFrame.new(crystal.At) * crystal.Turn
		crystal.Part.CFrame += Vector3.new(0, crystal.Size.Z * size * (0.48 - LUMP.Sunk), 0)
		crystal.Part.Transparency = clear
	end
	for _, crystal in ice.Shell do
		put(crystal, 0.85 + 0.15 * much, 1 - (1 - LUMP.Clear) * much)
	end
	put(ice.Base, 1, LUMP.BaseClear)
end

function AxeIceController.Build(parent: Instance): AxeIce
	local function crystal(spec: { Kind: number, High: number, At: Vector3, Turn: number }): Crystal
		local part, size, upright = IceShardModel.newCluster(spec.Kind)
		-- Not glass: behind glass the axe would be seen twice.
		part.Material, part.Color, part.CastShadow = Enum.Material.Ice, LUMP.Color, false
		part.Parent = parent
		return { Part = part, Size = size * spec.High, Turn = CFrame.Angles(0, math.rad(spec.Turn), 0) * upright, At = spec.At }
	end
	local axe = ToolModels.Build("EmberAxe", 1)
	for _, part in axe:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		end
	end
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Shadows = LUMP.Glow, LUMP.Range, LUMP.Bright, false
	glow.Parent = axe.PrimaryPart
	axe.Parent = parent
	local shell = {}
	for _, spec in LUMP.Shell do
		table.insert(shell, crystal(spec))
	end
	return { Axe = axe, Glow = glow, Shell = shell, Base = crystal(LUMP.Base) }
end

-- A scene shows its own.
function AxeIceController.SetAside(on: boolean)
	aside = on
end

function AxeIceController.Shatter(at: Vector3)
	SoundController.Play("BlockBreak", at)
	SoundController.Play("Shatter", at)
	for height = 1, 9, if player:GetAttribute("LowPerformance") == true then 4 else 1.5 do
		IceBreakController.Shatter(at + Vector3.new(0, height, 0), 4)
	end
end

function AxeIceController.Start()
	task.spawn(function()
		local zone = workspace:WaitForChild("Zones"):WaitForChild(`Zone{BeastConfig.Zone}`)
		local folder = Instance.new("Folder")
		folder.Name = "AxeIce"
		local at = BeastConfig.Lump
		local ice = AxeIceController.Build(folder)
		AxeIceController.Place(ice, at, CFrame.identity, 1)
		ice.Axe:PivotTo(AxeIceController.GetAxe(at, CFrame.identity))
		local solid = Instance.new("Part")
		solid.Name = "Solid"
		solid.Anchored, solid.CanQuery, solid.CanTouch, solid.Transparency, solid.CastShadow = true, false, false, 1, false
		solid.Size = LUMP.Solid
		solid.Position = at + Vector3.new(0, LUMP.Solid.Y / 2, 0)
		solid.Parent = folder
		local shown = true -- its ice is whole
		while true do
			-- Broken from the moment the giant stamped its foot, until the shore freezes again.
			local since, stomp = BeastController.GetSince(), BeastController.GetStomp()
			local whole = zone:GetAttribute("FinaleAt") == nil or not (since and stomp and since >= stomp)
			if shown and not whole and not aside and since and stomp and since < stomp + 1 then
				AxeIceController.Shatter(at)
			end
			shown = whole
			folder.Parent = if whole and not aside then workspace else nil
			task.wait(LOOK_EVERY)
		end
	end)
end

return AxeIceController
