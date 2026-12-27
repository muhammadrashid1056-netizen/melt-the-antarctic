--!strict
-- ToolHitEffects: what one hit of a tool looks like on an ice structure, following the tool's shape (MeltConfig.Brushes):
-- chips and steam, frost along a cone; weapons that fire something go to ShotController. Used for your
-- own hits (ToolController) and for everyone else's (ToolPoseController). Only looks; the server breaks the ice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local ViewConfig = require(ReplicatedStorage.Shared.Config.ViewConfig)
local WeaponLookConfig = require(ReplicatedStorage.Shared.Config.WeaponLookConfig)
local CrackController = require(script.Parent.CrackController)
local CrystalEffects = require(script.Parent.CrystalEffects)
local IceBreakController = require(script.Parent.IceBreakController)
local LobEffects = require(script.Parent.LobEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local ShotController = require(script.Parent.ShotController)
local SoundController = require(script.Parent.SoundController)

local ToolHitEffects = {}

-- `owner`: whose tool it is. `eye`: where the player looks from. `tip`: the tool's tip. `terrain`: false on an ice block, which puffs by itself.
-- `air`: a shot at nothing: it flies on.
function ToolHitEffects.Show(owner: Player, toolId: string, eye: Vector3, tip: Vector3, point: Vector3, ice: boolean, terrain: boolean, air: boolean?)
	local tool = ToolConfig.Tools[toolId]
	if not tool then
		return
	end
	if ToolConfig.IsShot(tool) then
		ShotController.Fire(owner, tool, eye, tip, point, air == true)
		return
	end
	local form = ToolConfig.GetPlayerForm(owner, toolId)
	if tool.Swing then
		-- One heavy hit: it cracks at once, a small star and crystals jump off, a thin ring runs
		-- out over the ice, and a few crumbs come along when the blade is pulled out.
		local look = WeaponLookConfig.Get(toolId, form, tool.FlameColor)
		local back = eye - point
		local normal = if back.Magnitude > 0.1 then back.Unit else Vector3.yAxis
		CrackController.Hit(point, eye, true)
		SoundController.Play("AxeHit", point)
		CrystalEffects.Star(point, normal, 2.2 + form * 0.5, look.Color, look.Core)
		CrystalEffects.Shards(point, normal, 5 + form * 2, look.Color, look.Core)
		LobEffects.Ring(point, normal, 3.5 + form * 0.9, look.Color, form)
		IceBreakController.Chip(point, eye, 5 + form)
		task.delay(ViewConfig.SwingHold + 0.05, function()
			IceBreakController.Chip(point, eye, 2)
			MeltEffectsController.Crack(point)
		end)
		if terrain then
			IceBreakController.Shatter(point + normal, 3 + form)
			MeltEffectsController.Burst(point)
		end
		return
	end
	CrackController.Hit(point, eye)
	SoundController.Play("MeltHit", point)
	if not terrain then
		return
	end
	local brush = MeltConfig.GetBrush(toolId, form)
	local steam = EffectsConfig.SteamByTool[toolId] or 1
	IceBreakController.Chip(point, eye, 1)
	if not brush.Length then
		MeltEffectsController.Melt(point, ice, steam)
		return
	end
	local stroke = MeltConfig.GetStroke(brush, eye, point)
	if brush.EndRadius then
		-- Two puffs somewhere in the cone, more towards its wide end.
		local way = stroke.To - stroke.From
		for _ = 1, 2 do
			local along = math.sqrt(math.random())
			local radius = stroke.FromRadius + (stroke.ToRadius - stroke.FromRadius) * along
			MeltEffectsController.Melt(stroke.From + way * along + Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * radius, true, steam)
		end
		return
	end
	MeltEffectsController.Bore(point, eye, ice, steam)
end

return ToolHitEffects
