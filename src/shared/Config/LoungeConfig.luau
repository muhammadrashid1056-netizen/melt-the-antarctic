--!strict
-- The VIP lounge in the Lobby (built by code at start, placeholder looks; the art pass is milestone 8 task 14).
-- A room behind the spawn with its doorway facing the spawn. A glass door blocks everyone who does not own the VIP pass:
-- the door is in a collision group that VIP players' characters pass through (so non-VIPs walk into glass).

local LoungeConfig = {}

LoungeConfig.Center = Vector3.new(0, 0, -75) -- centre of the floor
LoungeConfig.Size = Vector3.new(40, 14, 36) -- width (x), wall height (y), depth (z)
LoungeConfig.DoorWidth = 10
LoungeConfig.WallThickness = 2

LoungeConfig.VipGroup = "VIP" -- collision group of VIP characters
LoungeConfig.DoorGroup = "VIPDoor"

LoungeConfig.FloorColor = Color3.fromRGB(170, 150, 90)
LoungeConfig.WallColor = Color3.fromRGB(70, 90, 130)
LoungeConfig.DoorColor = Color3.fromRGB(255, 215, 120)
LoungeConfig.SignText = "VIP LOUNGE"

return LoungeConfig
