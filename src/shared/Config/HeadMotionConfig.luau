--!strict
-- How the camera of a cutscene moves: like the head of a person, not like a machine (client: HeadMotion). For every scene.
-- A scene says where to look; the head follows with some weight, goes a touch too far and settles, leans into a turn, and is never quite still.

local HeadMotionConfig = {}

-- How eagerly it follows, and how little it goes too far (1: not at all).
HeadMotionConfig.Turn = { Speed = 8.5, Damping = 0.72 }
HeadMotionConfig.Move = { Speed = 7, Damping = 0.82 }

-- Radians, for each radian a second that it turns; and the most.
HeadMotionConfig.Lean = { Each = 0.04, Most = 0.06 } -- to the side it turns to
HeadMotionConfig.Dip = { Each = 0.022, Most = 0.035 } -- down a little on the way

-- It never goes in a straight line: more wander the faster it goes (radians; studs).
HeadMotionConfig.Wander = { Still = 0.009, Moving = 0.02, Pace = 0.9 }
HeadMotionConfig.Sway = { Still = 0.03, Moving = 0.045, Pace = 0.7 }

HeadMotionConfig.Breath = { Rate = 1.45, Uneven = 0.35, Rise = 0.022 } -- radians a second, how irregular, studs

-- Further than this in one frame is a cut: nothing to follow.
HeadMotionConfig.Cut = { Degrees = 8, Studs = 1.5 }

return HeadMotionConfig
