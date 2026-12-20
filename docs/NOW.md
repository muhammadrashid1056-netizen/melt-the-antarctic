# Now: the micro roadmap

What we're doing **right now** inside the current milestone, plus any sudden changes. Claude reads this at the start of every session and updates it at the end.

**Rules**
- Only one milestone is active at a time.
- A new idea or change mid-milestone goes in the **Change requests** list below. It doesn't get built straight away.
- At the start of a session, decide for each request: **Do now** (moves to Tasks), **Later** (moves to Parked or the backlog in `ROADMAP.md`), or **Drop**.
- When every task is ticked, mark the milestone ✅ in `ROADMAP.md`, add a `CHANGELOG.md` entry, and load the next milestone's tasks here.

---

## Active milestone: 3 · Upgrades and progression

**Done when:** Zone 2 can be unlocked by normal play, and upgrades feel meaningful.

### Tasks
- [x] Triage the Server Authority change request below: **Do now** (see the next task)
- [x] Movement for Move Speed: Server Authority is on (Workspace.AuthorityMode = Server) with the Character Controller Library; Move Speed upgrade drives ControllerManager.BaseMoveSpeed through a shared simulation
- [x] UpgradeService: buy the 6 upgrades with Meltwater (server-checked, saved). Mining Yield, Melt Power, Backpack Size and Pickup Range are applied. Move Speed applies in the movement task; Deposit Slots in Placeable deposits
- [x] Tool levels: level up an owned tool with Meltwater (LevelUpTool remote; damage already scales with level in IceService)
- [x] Shop UI: upgrades and tools, phone first, with prices and current values (placeholder looks; phone portrait and a real touch device still to check in the final mobile check)
- [ ] Placeable deposits: place extra deposits up to your Deposit Slots
- [ ] Zone 2 config and the gate: Zone 2 opens through normal play
- [ ] Refreeze (rebirth): reset progress for a permanent sell boost, with a confirm step
- [ ] Balance pass: time from a fresh save to unlocking Zone 2
- [ ] Playtest: fresh save to Zone 2, and a mobile check of the shop

### Change requests (inbox)
<!-- Add new ideas or changes here as: - YYYY-MM-DD · what · why -->
- 2026-12-20 · Consider Roblox Server Authority (Workspace.AuthorityMode = Server) · best practices recommend it against speed and fly hacks; it changes how movement and gameplay scripts are built, so decide before the Move Speed upgrade (milestone 3)

### Parked (not this milestone)
- 2026-12-21 · Art and button style pass for the whole game (HUD, banners, touch buttons, shop, placeholder models) · user's call: build every system with placeholder looks first, restyle everything together in milestone 8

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
- 2026-12-21 · Milestone 2 playtest passed: real mouse hold melted 3 blocks in 8s, collected 6 shards, sold for 6 Meltwater (HUD and banner matched), left (save: 6 Meltwater, 3 melted, 6 sold, lock released, userIds set), rejoined with 6 Meltwater. Save reset after. Only the mobile check is left.
- 2026-12-21 · Mobile check (iPhone 17 Pro landscape and portrait, Galaxy A06 landscape): touch shows the Melt button (and Swap once you own 2 tools); holding Melt melted a block and tapping Swap switched tools. Fixed: HUD text too small in landscape (scale floor 0.75 → 0.9, larger labels), and in portrait the melt bar overlapped the Meltwater panel (now stacks under it; banners move lower and wider). Studio device settings and the save put back after. **Milestone 2 done.**
- 2026-12-21 · Milestone 3 tasks loaded.
- 2026-12-21 · Server Authority request triaged: Do now, as its own movement task before Move Speed. UpgradeService built: BuyUpgrade remote, server-checked, saved at once, Upgrade_/Value_ attributes. Tested in Studio: poor, junk and wrong-type requests refused; two buys charged 30+36; level 3 kept after rejoin; Backpack capacity went 50 → 70 → 80 live (fixed: capacity attribute now refreshes). Tested with a temporary +100 Meltwater line (removed). Save reset after (a temporary reset line in UpgradeService, since Studio's edit mode can't reach the data store; removed): rejoin shows 0 Meltwater and all upgrades at level 0.
- 2026-12-21 · Server Authority turned on (user said yes; place saved to Roblox, not published). Character Controller Library confirmed active (ControllerManager on the character). Move Speed: MovementService (server) puts the speed on HumanoidRootPart attribute MoveSpeed; shared `MoveSpeedSimulation` (BindToSimulation, started on server and client) copies it to BaseMoveSpeed. Tested with real W key: attribute 40 → server speed 40.4 studs/s, client predicted base 40; respawn back to 16. Melting still works with Server Authority on (7 blocks melted by real mouse hold; StreamingEnabled is now true but the whole field was present on the client). Not tested: 2+ players with latency (needs Test > Clients and Servers), touch movement, and buying a Move Speed level end to end. Save reset after.
- 2026-12-21 · Tool levels: ToolService `LevelUpTool(toolId)` remote (owned tools only, max level 10, price from ToolConfig.GetLevelCost, saved at once, rate limited) and `ToolLevel_<Id>` attributes for the shop. Tested: junk, wrong type and unowned tool refused; Lighter 1→4 charged 50+60+72 (500 → 318); level 4 and 318 Meltwater kept after rejoin. Not tested: the max-level refusal and the in-game damage at a higher level (the damage formula was already in IceService). Temporary +500 Meltwater line removed; save reset after.
- 2026-12-21 · Shop UI: client ShopController. "Shop" button on the left edge (and the B key through an InputAction) opens a panel with Upgrades and Tools tabs; rows show level, current > next value and price (green when affordable, grey when not or at max); tools show Buy / Level up and Equip. Purchases use BuyUpgrade, BuyTool, LevelUpTool and EquipTool; a refusal shows as a banner. Panel is 92% of the screen up to 460×440 and the list scrolls. Tested in a 646×370 window with real mouse clicks: opened with B, bought Mining Yield and Melt Power levels (prices and values updated live), switched to Tools, bought the Blowtorch (it equipped), and pressing a shop button doesn't start melting. Not tested: portrait phone, real touch, gamepad. Temporary Meltwater grant and reset lines removed; save reset after.
- 2026-12-21 · Workspace.PlayerScriptsUseInputActionSystem is Enabled (done by the user). Decision: systems first with placeholder looks; the art and button style pass waits for milestone 8.
