# Phone test A1: can your phone handle live terrain?

This decides whether players can carve the glacier freely (`PLAN_OVERHAUL.md`, STOP 1). About 10 minutes, mostly waiting.
It is a separate small place. Your real Game and Lobby are not involved.

## 1. Put it on Roblox (once)
Only you can do this: Claude never publishes.
1. Open `build/TerrainTest.rbxl` in Studio. If it is missing, run `rojo build terraintest.project.json -o build/TerrainTest.rbxl` in the project folder.
2. Choose **File > Publish**. In **Game details**, name it something like "Terrain test" and click **Save**.
   - It must be a **new** game. Never pick Melt The Antarctic, or it could overwrite your real place.
   - Stop there. Don't go on to the release or audience questions. Until you release it, only you (and anyone you give Edit access) can open it.

## 2. Run it on your phone
1. Close other apps. Set the phone to normal brightness and turn off battery saver.
2. In the Roblox app, signed in as the same account, open your profile's creations or search for the game while signed in. If it doesn't show up, open its page from create.roblox.com in the phone's browser and press Play.
3. Walk up to the snow and hold **Melt**. Try both tools, on the snow and on the ice hill behind it.
4. Go back to where you can see the snow and the ice hill, then tap **Start test**. It takes about 5 minutes. Keep the app open and the field in view.
5. **Screenshot the result panel.**

## 3. What to send back
- The screenshot, and your phone's model.
- Yes or no: did sweeping and carving feel smooth in your hand?
- Yes or no: did you see thin sky-coloured slits flicker in the snow? (Seen briefly in Studio while melting.)
- Yes or no: did the phone get hot, or the app close?

If you can, repeat on the oldest phone you can borrow. Many players will have one.

## 4. How to read it
| Line | Pass | If it fails |
|---|---|---|
| Frame rate | 30 fps or more with 8 players | Try fewer writes a second, then the fallback |
| Melt delay | 0.25 s or less | Try more writes a second, or show the melt on the phone first |
| Memory | grows 50 MB or less in 3 minutes | Look for a leak, then the fallback |

"Slow frames" is the speed that 95% of frames beat. Far below the average means stutter, even when the test passes.
The fallback is in `PLAN_OVERHAUL.md` section 4: snow stays terrain, and the glacier becomes large breakable chunks.
