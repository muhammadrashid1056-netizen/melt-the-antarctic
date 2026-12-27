--!strict
-- ToolWait: how long a weapon has to wait. Only in Studio, a tester may switch the waits off (Debug panel: "Weapons: no
-- cooldown"; the server sets the player attribute NoCooldown). Then nothing waits longer than LEAST and nothing overheats.

local RunService = game:GetService("RunService")

local ToolWait = {}

local LEAST = 0.3 -- seconds: a held button must not fire every frame

function ToolWait.IsOff(player: Player): boolean
	return RunService:IsStudio() and player:GetAttribute("NoCooldown") == true
end

function ToolWait.Get(player: Player, seconds: number): number
	return if ToolWait.IsOff(player) then math.min(seconds, LEAST) else seconds
end

return ToolWait
