--!strict
-- ToolHitEffects: what one hit of a tool looks like on an ice structure, following the tool's shape (MeltConfig.Brushes):
-- chips and steam, frost along a cone, shots that fly in an arc for the Plasma Drill and Lava Cannon. Used for your
-- own hits (ToolController) and for everyone else's (ToolPoseController). Only looks; the server breaks the ice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeltConfig = require(ReplicatedStorage.Shared.Config.MeltConfig)
local EffectsConfig = require(ReplicatedStorage.Shared.Config.EffectsConfig)
local ToolConfig = require(ReplicatedStorage.Shared.Config.ToolConfig)
local CrackController = require(script.Parent.CrackController)
local IceBreakController = require(script.Parent.IceBreakController)
local LobEffects = require(script.Parent.LobEffects)
local MeltEffectsController = require(script.Parent.MeltEffectsController)
local SoundController = require(script.Parent.SoundController)

local ToolHitEffects = {}

-- `owner`: whose tool it is. `eye`: where the player looks from. `tip`: the tool's tip. `terrain`: false on an ice block, which puffs by itself.
function ToolHitEffects.Show(owner: Player, toolId: string, eye: Vector3, tip: Vector3, point: Vector3, ice: boolean, terrain: boolean)
	local tool = ToolConfig.Tools[toolId]
	if not tool then
		return
	end
	local lob = tool.Lob
	if lob then
		SoundController.Play("LavaShot", tip)
		LobEffects.Throw(tip, point, ToolConfig.GetFlightSeconds(lob, eye, point), lob.Height, lob.Size, tool.FlameColor, function()
			LobEffects.Blast(point, MeltConfig.GetBrush(toolId).Radius * 0.8, tool.FlameColor)
			MeltEffectsController.Burst(point)
			SoundController.Play("Blast", point)
			CrackController.Hit(point, eye, true)
		end)
		return
	end
	local shot = tool.Shot
	if shot then
		SoundController.Play("PlasmaBolt", tip)
		LobEffects.Shoot(owner, shot, eye, tip, point, tool.FlameColor, function(place: Vector3, from: Vector3)
			-- Into the ice, or out of it on the other side.
			MeltEffectsController.Burst(place)
			IceBreakController.Chip(place, from, 6)
			CrackController.Hit(place, from, true)
			SoundController.Play("MeltHit", place)
		end, function(place: Vector3)
			LobEffects.Blast(place, MeltConfig.GetBrush(toolId).Radius, tool.FlameColor)
			MeltEffectsController.Burst(place)
		end)
		return
	end
	CrackController.Hit(point, eye)
	SoundController.Play("MeltHit", point)
	if not terrain then
		return
	end
	local brush = MeltConfig.GetBrush(toolId)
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
