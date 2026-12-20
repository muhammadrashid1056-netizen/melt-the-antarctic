# Now: the micro roadmap

What we're doing **right now** inside the current milestone, plus any sudden changes. Claude reads this at the start of every session and updates it at the end.

**Rules**
- Only one milestone is active at a time.
- A new idea or change mid-milestone goes in the **Change requests** list below. It doesn't get built straight away.
- At the start of a session, decide for each request: **Do now** (moves to Tasks), **Later** (moves to Parked or the backlog in `ROADMAP.md`), or **Drop**.
- When every task is ticked, mark the milestone ✅ in `ROADMAP.md`, add a `CHANGELOG.md` entry, and load the next milestone's tasks here.

---

## Active milestone: 2 · Core melt and inventory

**Done when:** you can melt Zone 1 ice, collect shards, sell them at the base deposit and rejoin without losing progress.

### Tasks
- [x] Open this folder in Claude Code and confirm it reads CLAUDE.md
- [x] Config modules: ZoneConfig (Zone 1), ToolConfig (Lighter, Blowtorch), ShardConfig, UpgradeConfig (start values)
- [x] DataService: load and save per player (`User_` .. UserId), autosave, save on leave, starts on Presence Connected
- [x] Zone 1 ice field: a grid of ice blocks with HP attributes, plus a template so the zone can reset
- [x] IceService: the server applies melt damage (checking range and fire rate), breaks blocks and updates the shared melt bar
- [x] ToolService plus the client tool: Lighter and Blowtorch with aim, input (Input Action System) and melt effects
- [x] Shard drops and auto-pickup within Pickup Range (the server checks, the client plays the flying effect)
- [x] InventoryService: backpack size, and a "Backpack full" message
- [x] DepositService: the base deposit sells shards for Meltwater
- [x] Basic HUD: Meltwater, backpack fill, zone melt %
- [x] Zone reset at 100% (placeholder for the zone event)
- [ ] Playtest: melt, collect, sell, leave, rejoin, and check the save
- [ ] Mobile check in Studio's device emulator

### Change requests (inbox)
<!-- Add new ideas or changes here as: - YYYY-MM-DD · what · why -->
- 2026-12-20 · Consider Roblox Server Authority (Workspace.AuthorityMode = Server) · best practices recommend it against speed and fly hacks; it changes how movement and gameplay scripts are built, so decide before the Move Speed upgrade (milestone 3)

### Parked (not this milestone)
- _(none yet)_

### Session log
- 2026-12-20 · Planning done (game design document). Project scaffold created.
- 2026-12-20 · Milestone 1 done: Rokit, Rojo, Git and GitHub set up. Lobby and Game places created, and both sync from the repo.
- 2026-12-20 · Milestone 2 started: ZoneConfig, ToolConfig, ShardConfig, UpgradeConfig, DataConfig and DataService (session lock, autosave, Presence-gated ready). Loads in Studio with the unsaved fallback; turn on Studio API access to test real saves.
- 2026-12-20 · Studio API access on. Tested a real save: changed data, stopped (saved on shutdown and on leave, lock released, userIds set), rejoined and got it back. Test values reset. Cross-server locking is untested, because every Studio server uses the same "Studio" id; test it with the party teleport in milestone 4.
- 2026-12-20 · Zone 1 ice field: ZoneService builds a 20×20 grid (400 blocks, 10 HP) from ZoneConfig at server start, keeps a template in ServerStorage and resets from it. Tested build and reset in a playtest. Tip: Rojo can miss a second quick edit to the same file, so check Studio has the change before playtesting.
- 2026-12-20 · IceService: MeltBlock remote with server checks (ready, real ice, owned tool, range, fire rate), damage = tool × Melt Power, breaks blocks, updates BlocksLeft/MeltPercent, counts BlocksMelted, and has OnBlockBroken/OnZoneMelted hooks for shards and the reset. Tested from the client: damage, burst limit, range, junk arguments and breaking all work.
- 2026-12-20 · ToolService + client tool: EquipTool/BuyTool remotes, placeholder tool models in the right hand, Input Action System PlayContext (Melt: mouse/R2/touch button; SwitchTool: Q/Y/touch button), cursor or nearest-block aim, flame beam, fade/steam/break effects for everyone. Tested with real mouse and keyboard input: Lighter about 1 block per 2.5s, Blowtorch 6 blocks in 4s, buying and Q switching work. Save reset after. Touch buttons untested until the mobile check. Ask: set Workspace.PlayerScriptsUseInputActionSystem to Enabled (scripts can't).
- 2026-12-20 · Shard drops and pickup: ShardService keeps drops as server data (2 Ice shards per Zone 1 block at start), any player collects within their Pickup Range if the backpack has room, partial pickup when nearly full, despawn after 60s. Clients draw drops and the flying effect (ShardController). Backpack basics added to InventoryService. Tested: out-of-range drops wait, walking in collects them, a full backpack (50/50) leaves the rest on the ground. Save reset after.
- 2026-12-20 · Backpack full message: client NotificationController (timed and pinned banners, top centre, phone-sized) and BackpackController, which pins "Backpack full!" while BackpackCount ≥ BackpackCapacity. Tested: banner shows at 50/50 and goes away when emptied. Save reset after.
- 2026-12-20 · DepositService: base deposit pad beside the spawn sells the whole backpack when you stand on it (server checks 4×/s, 1s cooldown), price = shard value × zone multiplier × refreeze boost. New CurrencyService owns Meltwater and the Meltwater attribute; ToolService buys through it. Tested: melt → collect → sell (+2), full backpack sold on the pad (+50), Meltwater kept after rejoin, Blowtorch refused at 52 and bought at 802. Fixed the placeholder deposit coming out rotated 90°. Save reset after.
- 2026-12-21 · Basic HUD: HudController shows Meltwater (short numbers, pops on gain) and the backpack bar (orange near full, red when full) top-left, and the zone melt bar top-centre; scales with screen height. Notifications moved below the melt bar. Shared Format util for numbers. Tested on desktop with 1.23K Meltwater, 42/50 backpack, 5% melted. Phone layout is checked in the mobile task.
- 2026-12-21 · Zone reset: ZoneEventService announces the melt to everyone (Announce remote, purple banner), waits ResetDelay (10s), clears drops, refreezes from the template and lifts anyone inside the field on top of the ice. Tested by breaking the last block through the melt remote: 100% → banner → 400 blocks back at 0%, player on top (not stuck), 0 drops. Save reset after.
