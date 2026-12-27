--!strict
-- The weapon bar at the bottom of the screen (WeaponBarController). Sizes in pixels.

local WeaponBarConfig = {}

WeaponBarConfig.Slot = 52
WeaponBarConfig.SmallSlot = 46 -- on screens lower than SmallBelow
WeaponBarConfig.SmallBelow = 500
WeaponBarConfig.LeastSlot = 44 -- they shrink this far to fit beside the menu; then the bar scrolls
WeaponBarConfig.Gap = 5
WeaponBarConfig.Pad = 4 -- round the slots, for the outline of the chosen one
WeaponBarConfig.LeastSlots = 3 -- with less room beside the menu than this, the bar goes above it
WeaponBarConfig.NameSeconds = 2 -- the name of the weapon you change to stays this long
WeaponBarConfig.Refresh = 0.05 -- seconds between two looks at what is still recharging

WeaponBarConfig.Back = Color3.fromRGB(26, 30, 62)
WeaponBarConfig.BackChosen = Color3.fromRGB(52, 74, 128)
WeaponBarConfig.Clear = 0.25
WeaponBarConfig.Outline = Color3.fromRGB(10, 12, 28)
WeaponBarConfig.Chosen = Color3.fromRGB(255, 205, 80)
WeaponBarConfig.Wait = Color3.fromRGB(8, 10, 24)
WeaponBarConfig.Locked = Color3.fromRGB(92, 106, 156) -- the shape of a weapon you don't have yet

-- The pictures: the weapon's own model, seen from here.
WeaponBarConfig.View = Vector3.new(-1, 0.42, -0.35) -- from the side, a little from the front and above
WeaponBarConfig.FieldOfView = 20
WeaponBarConfig.Roll = 38 -- degrees: long weapons lie across the slot
WeaponBarConfig.Fill = 1 -- of the slot
WeaponBarConfig.Upright = { Lighter = true, StormCoil = true, SolarLens = true } :: { [string]: boolean }

return WeaponBarConfig
