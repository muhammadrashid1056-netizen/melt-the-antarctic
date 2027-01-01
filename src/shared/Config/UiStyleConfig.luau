--!strict
-- The look of the whole UI (art pass, milestone 8): "toy cartoon with a snow cap". Dark navy panels with a thick dark
-- outline, a golden header bar with a big white outlined title, chunky rounded buttons with a light-to-dark gradient,
-- round Fredoka lettering with a dark outline, and white snow drips along the top edge of panels. UiSkin applies it to every
-- control in PlayerGui, so older controllers did not each need rewriting. Colours and sizes live here.

local UiStyleConfig = {}

UiStyleConfig.Font = Enum.Font.FredokaOne

UiStyleConfig.Navy = Color3.fromRGB(26, 30, 62) -- panel body
UiStyleConfig.NavyDark = Color3.fromRGB(14, 17, 38)
UiStyleConfig.Outline = Color3.fromRGB(10, 12, 28) -- strokes around panels, buttons and lettering
UiStyleConfig.GoldTop = Color3.fromRGB(255, 226, 90)
UiStyleConfig.GoldBottom = Color3.fromRGB(246, 168, 22)
UiStyleConfig.Snow = Color3.fromRGB(240, 248, 255)
UiStyleConfig.SnowShade = Color3.fromRGB(176, 205, 232)
UiStyleConfig.CloseRed = Color3.fromRGB(224, 62, 72)

-- Old placeholder colours the controllers still use: panels are recoloured, so every panel matches.
UiStyleConfig.OldPanelColors = {
	Color3.fromRGB(20, 35, 55),
	Color3.fromRGB(25, 40, 60),
	Color3.fromRGB(18, 30, 48),
	Color3.fromRGB(20, 30, 50),
} :: { Color3 }

UiStyleConfig.HeaderHeight = 52
UiStyleConfig.OfferColumnOffsetY = 0 -- the right-side offer tiles' vertical offset from the screen's middle
UiStyleConfig.SubtitleShift = 16 -- studs a title's second line (and what is under it) moves down to clear the header
UiStyleConfig.PanelCorner = 14
UiStyleConfig.ButtonCorner = 10
UiStyleConfig.PanelStroke = 3
UiStyleConfig.ButtonStroke = 2
UiStyleConfig.SnowDrips = 9 -- drips along a panel's top edge (fewer when Low Performance is on)

-- Names of ScreenGuis the skin leaves alone (the Studio-only Debug panel, the crosshair, the weapon bar, the story scenes).
UiStyleConfig.SkipGuis = { "Debug", "DebugPanel", "View", "WeaponBar", "Story", "StoryBars", "StoryCurtain" } :: { string }

return UiStyleConfig
