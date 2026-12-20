--!strict
-- Lobby place: server entry point. PartyService gets started from here in milestone 4.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

print(`[{GameInfo.Name}] Lobby server started (v{GameInfo.Version}). Rojo sync works!`)
