# Changelog

The latest changes, newest first. Every session that changes the game or the plan adds a line here. Version numbers follow `0.MILESTONE.PATCH` until launch.

Types: **Added** · **Changed** · **Fixed** · **Removed** · **Design** (plan changes, no code)

---

## 0.2.3 · 2026-12-20 · Milestone 2: IceService
- **Added:** IceService and the `Remotes.MeltBlock` RemoteEvent. The server checks every hit (player ready, real ice block, owned tool, within range plus leeway, not faster than the tool's fire rate) and applies tool damage × Melt Power to the block's `Hp`.
- **Added:** Broken blocks are removed, the zone's `BlocksLeft` and `MeltPercent` (the shared melt bar) update, and `Stats.BlocksMelted` goes up. `OnBlockBroken` and `OnZoneMelted` hooks are ready for shard drops and the zone reset.
- **Changed:** ToolConfig gained `RangeLeeway` and `FireRateLeeway`.

## 0.2.2 · 2026-12-20 · Milestone 2: Zone 1 ice field
- **Added:** ZoneService builds Zone 1 (Frozen Shore) at server start: a 20×20 grid of anchored ice blocks in front of the spawn, each with `Hp`, `MaxHp` and `ZoneId` attributes. The zone folder carries `BlocksTotal`, `BlocksLeft` and `MeltPercent`.
- **Added:** An untouched copy of the field is kept in ServerStorage, and `ZoneService.Reset` refreezes the zone from it. Block HP scales with party size (party size is 1 until milestone 4).
- **Changed:** ZoneConfig gained `BlockGap`, `Origin` and `IceColor`.

## 0.2.1 · 2026-12-20 · Milestone 2: configs and save data
- **Added:** Config modules for Zone 1 (Frozen Shore), the Lighter and Blowtorch, the 5 shard types and the 6 upgrades, with helper functions for HP, damage, costs and values.
- **Added:** DataConfig (save template and timings) and DataService: one `User_` key per player with userIds, a session lock so two servers never overwrite each other, retries, a 2-minute autosave, saving on leave and on shutdown, and `OnPlayerReady` once data is loaded and the player is Connected.
- **Added:** In Studio without API access, players get an unsaved profile instead of being kicked.
- **Added:** A console line when every player is saved on shutdown. Real saves tested in Studio: save, rejoin and load all work.

## 0.1.0 · 2026-12-20 · Milestone 1: Setup ✅
- **Added:** Rokit and Rojo toolchain (`rokit.toml`), private GitHub repo, and the Lobby and Game places in one experience, both synced by Rojo.
- **Design:** Game design document written: zones, tools, vehicles, pets, events, monetization and tech plan.
- **Design:** Added a lobby with party pads (1 to 8, friends only, kick), and a shard inventory with auto-pickup, deposits and 6 upgrades.
- **Design:** Added 3 new tools (Solar Lens, Plasma Drill, Meteor Caller) and 10 new events.
- **Added:** Rojo project files for the Lobby and Game places, starter scripts, shared config.
- **Added:** Docs: ROADMAP, NOW (micro roadmap), CHANGELOG and CLAUDE.md.
