# CLAUDE.md: project brief for Claude

## The game
**Melt The Antarctic** (working title) is a Roblox progression simulator. Parties of 1 to 8 melt a frozen continent zone by zone, collect shards, sell them for Meltwater, upgrade their tools, pets and vehicles, and thaw out frozen creatures.
Full design: https://claude.ai/artifact/AftBCRTkUXAn7ZVNY96p1u. Content maturity: Minimal (Mild at most). Mobile first.

## Every session
1. **Start:** read `docs/NOW.md`, then the relevant milestone in `docs/ROADMAP.md`. Triage any items in NOW's Change requests with the user before building.
2. **Scope:** one milestone task, or one system, per session. Ask before going beyond it.
3. **End:** tick the tasks in NOW.md, add a session-log line, add a CHANGELOG.md entry, update the ROADMAP status if it changed, then suggest a commit message (or commit if asked).
4. **Usage:** avoid long automated playtest loops and video capture. Take a screenshot only to check something specific.

## Project layout
- Two places in one experience: **Lobby** (`lobby.project.json`, port 34873) and **Game** (`game.project.json`, port 34872).
- `src/shared` → ReplicatedStorage.Shared (configs and modules used by both places)
- `src/game/server`, `src/game/client`: the Game place's scripts
- `src/lobby/server`, `src/lobby/client`: the Lobby place's scripts
- The map and models are built in Studio and saved to Roblox, not kept in Git. Code lives in Git, synced by Rojo.
- File names: `*.server.luau` is a Script, `*.client.luau` is a LocalScript, `*.luau` is a ModuleScript.

## Code rules
- `--!strict` at the top of every file. Keep tuning numbers in config modules under `src/shared/Config`, not hard-coded.
- The server is the authority on everything: ice HP, drops, pickups (with a distance check), currency, purchases. Clients only send intents and play effects.
- Check Roblox best practices through the Studio MCP (`get_best_practices`) before building a system. In particular:
  - Start gameplay when `player.Presence == Enum.PlayerPresence.Connected`, not on PlayerAdded.
  - DataStore keys are `"User_" .. player.UserId`, with `{player.UserId}` passed as userIds.
  - Use the Input Action System (InputContext/InputAction), not ContextActionService.
  - Use the Character Controller Library for movement and speed, not Humanoid.WalkSpeed.
  - Use the Audio API (AudioPlayer/AudioEmitter), not Sound.
  - Paid eggs: check PolicyService `ArePaidRandomItemsRestricted` and show % odds before purchase.
  - Party teleport: one `TeleportService:TeleportAsync` call with a ReservedServerId. Use Player.PartyId and SocialService.
- Performance: keep part counts low, use client-only effects, and support a Low Performance mode.

## Never
- Publish the game. Saving is fine; publishing is the user's call.
- Commit secrets or API keys.
- Edit outside this project, or in a place other than the one the task is about.
