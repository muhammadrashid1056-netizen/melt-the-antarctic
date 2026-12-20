--!strict
-- Game place: client entry point. Controllers get started from here in milestone 2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameInfo = require(ReplicatedStorage.Shared.Config.GameInfo)

print(`[{GameInfo.Name}] Game client started.`)
