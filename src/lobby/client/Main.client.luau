--!strict
-- Lobby place: client entry point. Lobby UI gets started from here in milestone 4.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

print(`[{GameInfo.Name}] Lobby client started.`)
