# Melt The Antarctic

A Roblox progression simulator: melt a frozen continent, collect shards, upgrade, and thaw what's frozen inside.

## Docs
- [START_HERE.md](START_HERE.md): got a copy of this project? Set it up and build your own mode on it
- [docs/GAME_OVERVIEW.md](docs/GAME_OVERVIEW.md): the game, its current state and how the code is built
- `docs/ROADMAP.md`: the big-picture milestones
- `docs/NOW.md`: the current milestone's tasks and change requests (micro roadmap)
- `docs/CHANGELOG.md`: the latest changes
- `CLAUDE.md`: the project brief that Claude reads every session
- [Game design document](https://claude.ai/artifact/AftBCRTkUXAn7ZVNY96p1u)

## Working on it
1. Install the tools once: `rokit install` in this folder. Then run `rojo plugin install` if you don't have the Studio plugin yet.
2. Open the **Game** place in Studio and run `rojo serve game.project.json`. Then, in Studio, open the Rojo plugin and press **Connect**.
3. For the **Lobby** place, run `rojo serve lobby.project.json` (port 34873) and connect from that Studio window.
4. Edit code in `src/`. Build the map in Studio and save it to Roblox.
5. Commit often: `git add -A`, then `git commit -m "what changed"`, then `git push`.
