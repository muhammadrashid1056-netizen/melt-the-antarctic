--!strict
-- How melting looks: cracks that spread from where you aim (CrackController) and steam (MeltEffectsController).
-- Also the glowing steps in the cavern (FootglowController).
-- The crack stages of the ice itself are material variants: MeltConfig (Look.Cracks), CastleConfig.Cracks and BlockCracks.

export type SteamKind = {
	Weight: number, -- how often it is picked, compared with the others
	Size: number, -- studs across at the end
	Speed: NumberRange,
	Lifetime: NumberRange,
	Spread: number, -- degrees
	Rise: number, -- studs per second squared
	Drag: number,
	Clear: number, -- transparency at its thickest
}

export type FootglowLook = {
	Texture: string, -- our own pictures
	Color: Color3,
	FromSize: number, -- studs across
	ToSize: number,
	Seconds: number,
	Clear: number, -- transparency at its brightest
}

local EffectsConfig = {}

EffectsConfig.Cracks = {
	Arms = 7,
	ArmsLow = 4, -- Low Performance: fewer, and no branches
	Steps = 6, -- bends in an arm
	StepLength = 0.65, -- studs
	MaxJump = 1.1, -- studs: an arm ends at a deeper edge than this
	Width = 0.085, -- studs, at the middle; arms end in a point
	Color = Color3.fromRGB(244, 251, 255),
	StartGrowth = 0.2, -- share that shows at the first hit
	GrowSeconds = 2.2, -- of steady melting until it is full
	JoinRadius = 2.8, -- a hit this close to a crack makes it grow; further away starts a new one
	Max = 6,
	MaxLow = 2,
	Linger = 6, -- seconds after the last hit
	Fade = 1.2,
	CheckSeconds = 0.25, -- how often cracks look whether their ice is still there
	ShowRange = 140, -- studs from the camera
}

-- The grid of blocks (Zones 3 and 4): cracked from this share melted on.
EffectsConfig.BlockCracks = { { From = 0.2, Variant = "BlockCracked1" }, { From = 0.6, Variant = "BlockCracked2" } }

-- Steam: every puff is one of these kinds, with its own size, speed, lean and shade.
EffectsConfig.SteamKinds = {
	{ Weight = 3, Size = 4.4, Speed = NumberRange.new(2.4, 4.6), Lifetime = NumberRange.new(1.1, 2), Spread = 18, Rise = 1.5, Drag = 0.9, Clear = 0.34 }, -- a plume
	{ Weight = 2, Size = 2.6, Speed = NumberRange.new(5, 9), Lifetime = NumberRange.new(0.7, 1.3), Spread = 8, Rise = 2.4, Drag = 1.6, Clear = 0.38 }, -- a quick thin wisp
	{ Weight = 2, Size = 6.6, Speed = NumberRange.new(0.8, 2), Lifetime = NumberRange.new(1.8, 3), Spread = 40, Rise = 0.7, Drag = 0.7, Clear = 0.46 }, -- a slow, wide cloud
	{ Weight = 1, Size = 3.4, Speed = NumberRange.new(4, 8), Lifetime = NumberRange.new(0.8, 1.5), Spread = 75, Rise = 0.4, Drag = 2.6, Clear = 0.38 }, -- a puff to the sides
} :: { SteamKind }
EffectsConfig.SteamPoints = 14 -- each is made with its own random look
EffectsConfig.SteamVary = 0.35 -- sizes and speeds differ by up to this share
EffectsConfig.SteamForward = 1.8 -- studs a puff starts in front of the ice
EffectsConfig.SteamLean = 22 -- degrees a puff may lean over
EffectsConfig.HissChance = 0.07 -- per hit: a jet of steam shoots out
EffectsConfig.SteamByTool = { Lighter = 0.7, Blowtorch = 0.9, SolarLens = 1, Flamethrower = 0.8, PlasmaDrill = 1.3 } :: { [string]: number }

-- The mirror lake's light movement (MirrorLakeController). How strong the ripples are is set in the place, on the lake's pictures.
EffectsConfig.MirrorLake = {
	Range = 420, -- studs from the camera to the lake
	Drift = { Vector2.new(0.9, 1.5), Vector2.new(-1.3, 0.7) }, -- studs per second across the water, per ripple picture
	SwayDegrees = 0.35, -- how far the reflection bends
	SwaySpeed = 0.8,
}

-- Steps that glow in the cavern (FootglowController).
EffectsConfig.Footglow = {
	FromZ = 925, -- the cavern: this far along the map ...
	ToZ = 1200,
	BelowY = -40, -- ... and this deep
	Lake = { FromZ = 1256, ToZ = 1410, BelowY = 74 }, -- the mirror lake in front of the glacier: rings on its water
	Stride = 2.6, -- studs between two steps
	FootApart = 0.55, -- studs to the left and right
	MaxAbove = 4.6, -- studs from the ground to the middle of the body; more is a jump
	Lift = 0.12, -- studs above the ground
	Points = 16, -- steps that can glow at once; the oldest is used again
	ShowRange = 90, -- studs from the camera
	Moss = { Texture = "rbxassetid://115817147205755", Color = Color3.fromRGB(110, 236, 190), FromSize = 1.4, ToSize = 4.4, Seconds = 2.6, Clear = 0.25 } :: FootglowLook,
	Water = { Texture = "rbxassetid://84068295801647", Color = Color3.fromRGB(150, 236, 255), FromSize = 0.4, ToSize = 2.1, Seconds = 1.3, Clear = 0.76 } :: FootglowLook,
	Ice = { Texture = "rbxassetid://115817147205755", Color = Color3.fromRGB(176, 156, 255), FromSize = 1, ToSize = 3.2, Seconds = 1.9, Clear = 0.45 } :: FootglowLook, -- fainter
	IceMaterials = { [Enum.Material.Glacier] = true, [Enum.Material.Ice] = true, [Enum.Material.Snow] = true } :: { [Enum.Material]: boolean }, -- snow glimmers like ice
	Dust = 3, -- specks that rise from the moss
	DustColor = Color3.fromRGB(190, 255, 225),
	LightRange = 9,
	LightBrightness = 0.55,
	LightSeconds = 1.8,
}

-- The lanterns of the village in Zone 2 (FireController). They light up as you come near.
export type FireLook = { Height: number, Size: number, Rate: number, LightRange: number }
EffectsConfig.Fires = {
	Kinds = { -- by the name of the part. Height: where the flame starts, in heights of the part above its middle
		Lamp = { Height = -0.3, Size = 1.5, Rate = 22, LightRange = 34 },
	} :: { [string]: FireLook },
	LightAt = 46, -- studs from you
	OutAt = 120,
	CheckSeconds = 0.35, -- also the pause between two that catch fire
	Flare = 2.4, -- how much brighter it is as it catches
	Settle = 2.6,
	Brightness = 0.65,
	FlamePicture = "rbxassetid://80939714726790", -- our own, white: the usual fire picture is orange already
	FlameColor = ColorSequence.new(Color3.fromRGB(150, 64, 255), Color3.fromRGB(96, 30, 235)),
	CoreColor = ColorSequence.new(Color3.fromRGB(255, 220, 255), Color3.fromRGB(206, 110, 255)),
	EmberColor = Color3.fromRGB(222, 164, 255),
	LightColor = Color3.fromRGB(170, 96, 255),
}

-- Little stars that hang and twinkle in the air of the village and around the castle (CityStarsController).
EffectsConfig.CityStars = {
	Low = Vector3.new(-150, -10, 262), -- the camera is in this box
	High = Vector3.new(330, 170, 480),
	Box = Vector3.new(110, 34, 110), -- where they appear, ahead of the camera
	Ahead = 34,
	Above = 11, -- studs from the camera to the middle of the box
	Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 226, 255), Color3.fromRGB(196, 160, 255) },
	Rate = 6, -- a second, of each colour
	Size = 0.26,
	BigRate = 0.5, -- bright ones with long rays, white
	BigSize = 0.8,
	Seconds = NumberRange.new(5, 9),
	Clear = 0.35, -- how see-through they are at their brightest
	Brightness = 1.3,
	LowShare = 0.35, -- in Low Performance mode
}

-- Out on the lake or down in its hollow, but not in the tunnel that leads out of it.
function EffectsConfig.IsOverLake(position: Vector3): boolean
	return position.Y > -24 or position.Z < 776
end

-- Far-off lightning over the lake of Zone 3 (StormController). Keep it subtle: slow, dim and seldom.
EffectsConfig.Storm = {
	Zone = 3,
	WaitMin = 9, -- seconds between two
	WaitMax = 22,
	Spread = 55, -- degrees to the left and right of where you look
	RiseMin = 27, -- degrees above the horizon: over the ice walls
	RiseMax = 42,
	Distance = 900,
	GlowPicture = "rbxassetid://131931772728472", -- our own
	GlowSize = Vector2.new(840, 480),
	GlowColor = Color3.fromRGB(214, 206, 255),
	GlowBrightness = 1.6,
	GlowAlpha = 0.78,
	ScreenLift = 0.03, -- how much brighter everything gets with it
	BoltChance = 0.4,
	BoltLength = 420,
	BoltWidth = 5,
	BoltColor = Color3.fromRGB(236, 228, 255),
	BoltAlpha = 0.85,
	ThunderMin = 1.4,
	ThunderMax = 3.4,
}

-- Mist that drifts low over the lake of Zone 3 (LakeMistController).
EffectsConfig.LakeMist = {
	Zone = 3,
	Middle = Vector3.new(132, 5, 700), -- of the lake
	Reach = 150, -- studs from there: the farthest it follows you
	Ahead = 120, -- none right in front of you: there you would see where a bank cuts the ice
	Box = Vector3.new(260, 5, 260),
	Rate = 8, -- banks per second
	LowShare = 0.3,
	Seconds = 14,
	Size = 50,
	Clear = 0.66, -- how see-through one bank is
	Color = Color3.fromRGB(236, 214, 232),
	Wind = Vector3.new(0.35, 0.02, -0.15),
}

return EffectsConfig
