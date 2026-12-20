--!strict
-- Game place: server entry point. Services get started from here in milestone 2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

print(`[{GameInfo.Name}] Game server started (v{GameInfo.Version}). Rojo sync works!`)
