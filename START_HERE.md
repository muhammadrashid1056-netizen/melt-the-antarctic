# Start here

You have a full copy of **Melt The Antarctic**, a Roblox game about melting a frozen continent. It is yours to build a new mode on. Nothing you do in it can reach the original game, as long as you follow step 5.

## What you have

| What | Where it is | What it holds |
|---|---|---|
| **The place file** | the `.rbxl` file | the map, the models (weapons, pets, creatures, castle, village), the materials, and a copy of the scripts |
| **The project folder** | this folder | all the code, the settings and the notes |

You need both. The models are **not** in this folder, and the folder is where you change the code.

Read these in order:
1. This page: getting it running.
2. [docs/GAME_OVERVIEW.md](docs/GAME_OVERVIEW.md): what the game is, how the code is built, what is finished and what isn't.
3. [docs/NOW.md](docs/NOW.md) and [docs/CHANGELOG.md](docs/CHANGELOG.md): details, when you need them.

---

## Getting it running

### 1. Install the tools
- **Roblox Studio**
- **Git**, and an editor such as VS Code
- **Rokit** (https://github.com/rojo-rbx/rokit). It installs Rojo, the tool that copies the code from this folder into Studio.

Then open a terminal in this folder and run these one at a time:

```powershell
rokit install
```

```powershell
rojo plugin install
```

### 2. Make the game yours
1. Open the `.rbxl` file in Studio.
2. Choose **File → Publish to Roblox As…** and create a **new** game. Keep it private for now.

### 3. Turn on two settings
In Studio, open the game's settings and look under **Security**:
- **Enable Studio Access to API Services**: without it, test progress isn't saved. The game still runs.
- **Allow Mesh / Image APIs**: needed for the smooth see-through ice. Without it the ice is drawn as simpler rocks.

Menu names can differ a little between Studio versions.

### 4. Connect the code
In this folder, run:

```powershell
rojo serve game.project.json
```

In Studio, open the **Rojo** plugin and press **Connect**. From now on, every file you save here appears in Studio.

- If Rojo says the place is locked by someone else, delete `ServerStorage.__Rojo_SessionLock` and connect again. It came along with the copy.
- **Edit code here, not in Studio.** Rojo overwrites the scripts in Studio with the files in this folder.
- **Build the map and models in Studio, and save there.** They are not in this folder.

### 5. Point the place IDs at your own game (important)
Open [src/shared/Config/GameInfo.luau](src/shared/Config/GameInfo.luau). `PlaceIds` still holds the numbers of the **original** game. Replace them with yours, or a Lobby of yours would try to send players to the original.

If you only use the Game place and no Lobby, set both to `0`. You can find a place's number in its web address, or by typing `print(game.PlaceId)` in Studio's Command Bar.

### 6. Keep your own history
Put this folder in your **own** GitHub repository. If you got it as a zip:

```powershell
git init
```

```powershell
git add -A
```

```powershell
git commit -m "Start of my mode"
```

If you cloned it instead, change where it pushes to your own repository before you push anything.

### 7. Press Play
You start on the Frozen Shore with a Lighter. Things to know while testing:

| Key | Does |
|---|---|
| Left mouse | melt |
| Right mouse | throw or call back (Ember Axe from level 4) |
| 1 to 9, Q | choose a weapon |
| G | throw Thermite |
| V | first or third person |
| M | free the mouse, to click the buttons |
| B | shop |

The red **Debug** button (bottom right, only in Studio) saves you hours: go to any zone, get all tools at any level, start any event, see each pet's looks, remove cooldowns. **RESET SAVE** in it wipes your test progress.

**What you'll see in the console that is harmless:** "Infinite yield possible" for `Announce` and `Notice`, `AnalyticsService` lines, and "81504106 … asset was not found".

---

## What may not work in your copy

- **Our own pictures** (the dusk sky, the violet flame, the lightning glow, the castle and village ice) belong to the original owner's account. If they are missing, ask the owner to give your game permission to use them in the Creator Hub, or swap in your own. The ids are in `ZoneLookConfig`, `EffectsConfig`, and the materials `PalaceIce`, `PalaceCore` and `CrackedIce`.
- **The Lobby** is a separate place. If you didn't get a Lobby file, you only have its code (`src/lobby`), not its map. You don't need it: the Game place runs on its own.
- **Game passes and products** aren't set up in the original either. All ids in `MonetizationConfig` are 0, and the Debug panel can grant them for testing.
- **Player progress** isn't shared. Your game has its own saves.

---

## Making your mode

Three good ways to begin, easiest first.

**A. Change the numbers.** Almost everything is in `src/shared/Config`: ice health, prices, weapon power, event timing, pet strength. You can get quite far, for example a timed "melt it all" race, without new systems.

**B. Add your mode to the Game place.** Best for most modes, since you keep all zones, weapons and pets:
1. Put your numbers in `src/shared/Config/ModeConfig.luau`.
2. Put the rules in `src/game/server/Services/ModeService.luau`, with a `Start()` function.
3. Start it in [src/game/server/Main.server.luau](src/game/server/Main.server.luau), after the services it uses and before `DataService.Start()`.
4. Put the screen part in `src/game/client/Controllers/ModeController.luau`, and start it in [src/game/client/Main.client.luau](src/game/client/Main.client.luau).

**C. Add a separate place with only the parts you want.** Copy `game.project.json` to `mode.project.json`, give it another `servePort` (34874 is free), and point it at your own folders. Keep `src/shared` as it is, so the weapons and settings stay the same.

The part "Useful hooks for a new mode" in [docs/GAME_OVERVIEW.md](docs/GAME_OVERVIEW.md) shows where to attach your rules.

### If you use Claude Code
Open it in this folder. It reads [CLAUDE.md](CLAUDE.md) by itself, which holds the project's rules. Two things to do first:
- Change CLAUDE.md so it describes **your** mode, or it will keep working on the original plan.
- The design document linked there may not open for you. `docs/GAME_OVERVIEW.md` replaces it.

A good first message: *"Read START_HERE.md and docs/GAME_OVERVIEW.md. I want to build this mode: … Suggest a small first version."*

---

## House rules worth keeping
- **The server decides everything that matters** (damage, money, drops, purchases). The client only asks and shows effects. Breaking this lets people cheat.
- **Test on a phone early.** The game is meant to be mobile first.
- **Credit the free models.** They are listed in [docs/CREDITS.md](docs/CREDITS.md) and shown in the game through `CreditsConfig`. Keep both, and add what you use.
- **Never put passwords or API keys in the code.**
- **Agree with the owner** on what you may publish and what happens with any earnings before you make your version public.
