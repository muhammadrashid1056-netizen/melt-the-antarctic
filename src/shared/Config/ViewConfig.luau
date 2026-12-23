--!strict
-- The camera, aiming help and the tool in your hand. First person is the main view; Settings (or V) offers third person.

local ViewConfig = {}

ViewConfig.FieldOfView = 78
ViewConfig.ThirdMinZoom = 8 -- studs; also stops an accidental zoom into first person
ViewConfig.ThirdMaxZoom = 40
ViewConfig.RideMinZoom = 14 -- riding always uses third person, so you can see the vehicle

-- First person: physics runs on its own clock, so the character moves unevenly from frame to frame, most of all while
-- you run and jump. A correction from the server also moves it in one frame. The camera glides at the character's speed
-- and catches up softly instead.
ViewConfig.StepSmoothing = 7 -- higher catches up faster
ViewConfig.StepMax = 8 -- studs: a bigger step is a teleport, which the camera follows at once. While you jump, a server correction can
-- throw the character back 3 to 4 studs for a single frame, so this must stay well above that

-- Holding Melt on a phone: dragging that same thumb turns the camera.
ViewConfig.TouchLookSpeed = 0.35 -- degrees per pixel

-- Aim help: melt lands only where the crosshair points, but snow this close to it also counts. It never picks a target
-- elsewhere around you.
ViewConfig.AssistRadius = 1 -- studs, mouse
ViewConfig.AssistRadiusThumb = 2 -- studs, touch and gamepad
ViewConfig.AimSmoothing = 22 -- higher follows the crosshair more tightly

-- The hand, in studs from the camera (X right, Y up, Z back), and its angles in degrees.
ViewConfig.RestOffset = Vector3.new(1.35, -1.4, -2.7)
ViewConfig.UseOffset = Vector3.new(0.95, -1.1, -3.5) -- the arm reaches forward
ViewConfig.HiddenOffset = Vector3.new(1.3, -3, -1.8) -- where a tool comes from when you swap
ViewConfig.ReachSpeed = 11
ViewConfig.StrokeSize = 0.12 -- studs: the small circles the hand makes while melting
ViewConfig.StrokeSpeed = 7
ViewConfig.KickSize = 0.14 -- studs back on each hit
ViewConfig.BobSize = 0.07
ViewConfig.SwaySize = 0.05

-- Other players' arms and flames are only animated this close to you.
ViewConfig.PoseRange = 120 -- studs
ViewConfig.PoseHold = 0.6 -- seconds an arm stays out after the last hit seen
ViewConfig.ShowMeltEvery = 0.18 -- seconds between the updates the server sends about one player's melting

return ViewConfig
