# Handoff: planning the map, terrain and melting overhaul

Written 2026-12-23 so a fresh planning conversation (for example with Opus) can start without knowing our history.
Everything below is checked against the repo as of commit `0aa3812` (plus an uncommitted docs change).

## 0. Paste this to start the new conversation

> I am building a Roblox game called **Melt The Antarctic** (working title) with Claude Code. I need help PLANNING (not
> building yet) an overhaul of the **map and terrain** and the **mining/melting methods**. The attached handoff doc
> describes what exists today, how it is built, what depends on it and the rules I work under. After I played the game
> in Studio, the current ice-block field and the melt-it-with-a-beam feel are not what I want. First interview me about
> what I dislike and what I want it to feel like (ask a few questions at a time, offer 2 to 3 options with trade-offs),
> then produce a staged plan: design decisions, what changes in config and code, the order of work as session-sized
> tasks, the risks, and how we will playtest each stage. Keep it mobile friendly, Minimal content maturity, and
> compatible with parties of 1 to 8. Do not write the Luau code; I will give the plan to Claude Code.

Attach: this file, the design document (https://claude.ai/artifact/AftBCRTkUXAn7ZVNY96p1u) and, if you can, two or three
screenshots of the current map (see section 9). The reference screenshots I used for the UI are not needed for this.

## 1. The game in one paragraph
A Roblox progression simulator. Parties of 1 to 8 melt a frozen continent zone by zone: melt ice, collect shards, sell them
for Meltwater, upgrade tools, pets and vehicles, hatch pets from frozen eggs, and thaw frozen creatures. Four zones are
built (Frozen Shore, Frozen Forest, Ice Lakes, Glacier Fields), then a "Lobby" place (party pads) teleports a party into a
private "Game" place. Mobile first. Content maturity Minimal (Mild at most). The map and models are built in Roblox
Studio and saved to Roblox; the code lives in Git and Rojo syncs it.

## 2. Where the project stands
- Milestones 1 to 7 done (setup, core melt, upgrades, lobby and parties, pets, zones 2 to 4 with vehicles and tools,
  events). Milestone 8 (monetization, retention, polish) has tasks 1 to 14 done; task 15 (a real playtest and phone
  check, guide in `docs/PLAYTEST_M8.md`) was paused by me on purpose so we can first do this overhaul. Milestone 9 is launch.
- All commits are local, not pushed. The game has never been published. Pass and product ids are placeholders (0), so
  purchases are Studio test grants. Audio ids are empty (no sound yet). Nothing here is balanced against a real player yet.
- Built in milestone 8: Robux passes and boost products, paid eggs with odds, daily streak and playtime gifts, daily and
  weekly quests, codes, a tutorial, settings, leaderstats, sound system (empty ids), a mobile layout pass, one UI skin
  (navy panels, gold header, snow drips), a loading screen, a reorganised HUD and right-side offer tiles.

## 3. Tech and workflow facts the plan must respect
- Luau, Rojo. Two places: Lobby (`lobby.project.json`) and Game (`game.project.json`). `src/shared` goes to
  ReplicatedStorage.Shared, `src/game/server` to ServerScriptService, `src/game/client` to StarterPlayerScripts.
- The server is the authority for ice HP, drops, pickups, currency and purchases. Clients send intents and play effects.
- Config modules in `src/shared/Config` hold every tuning number (ZoneConfig, ToolConfig, VehicleConfig, PetConfig,
  EggOdds, UpgradeConfig, EventConfig, EconomyConfig, ...).
- Rules from CLAUDE.md: `--!strict` everywhere, Input Action System (not ContextActionService), Character Controller
  Library for movement (not Humanoid.WalkSpeed), Audio API (not Sound), keep part counts low, client-only effects,
  support a Low Performance mode, Server Authority is on.
- Claude Code never publishes the game. Scenery and models are Studio work (Creator Store free models today, credited in `docs/CREDITS.md`).
- One milestone task or system per session; the roadmap lives in `docs/ROADMAP.md` and `docs/NOW.md`.

## 4. How the map and terrain work today
- Each zone's ice field is generated at server start by `ZoneService` from `ZoneConfig`: a grid of anchored cube `Part`s
  (`BlockSize` 6 studs, gap 0.2), material Ice, tinted per zone, named `Ice_ix_iz`, in `Workspace.Zones.ZoneN.Ice`.
  An untouched copy is kept in `ServerStorage.ZoneTemplates.ZoneN` and cloned on every refreeze.
- Zone numbers (solo): Zone 1 Frozen Shore 20x20 blocks, 10 HP; Zone 2 Frozen Forest 16x16, 90 HP; Zone 3 Ice Lakes 14x14,
  800 HP; Zone 4 Glacier Fields 12x12, 7,200 HP. Sell multipliers 1 / 12 / 300 / 9,720. Gate prices 0 / 2,500 / 2.1M / 200M.
  Ice HP scales with party size by x(1 + 0.6 x (n - 1)).
- A share of each zone's blocks are soft "snow" (`SnowFraction`, 10% HP, 25% shards) that vehicles plow.
- The ground is the Studio baseplate with scenery around each field (Creator Store pines, ice pillars, igloo, snowman,
  etc., listed in `docs/CREDITS.md`). The fields sit in front of the spawn, with a gate prompt on the way to each later zone.
- Sky, lighting and atmosphere are tuned in Studio and by `AtmosphereController` (event weather such as Blizzard).
  `ZoneLookConfig` holds per-zone look values.
- At 100% melted a zone runs a creature thaw or a Yeti abduction, then refreezes (`ZoneEventService`, `RefreezeService`).
- Hazards: thin ice patches and chill rings (`HazardService`, `HazardConfig`); they slow you, never hurt.

## 5. How melting and mining work today
1. The player holds a button (mouse down or the touch Melt button) while aiming at ice. `ToolController` (client) sends
   `Remotes.MeltBlock(block)`; it draws the beam and effects (`MeltEffectsController`).
2. `IceService` (server) checks the hit: player ready, real ice, tool owned, within range, not faster than the tool's
   hits per second. It subtracts damage from the block's `Hp` attribute. At 0 the block breaks, drops shards
   (`ShardService`), updates the zone's `BlocksLeft` and `MeltPercent`, and fires callbacks (quests, pets, tutorial, events).
3. Damage = tool damage x tool level bonus (+15% a level, 10 levels) x the Melt Power upgrade x boosts x party scale.
4. Tools (`ToolConfig`): Lighter (1 dmg, free), Blowtorch (3, 750), Solar Lens (15, 8,000), Flamethrower (25, 150K, splash
   9 studs), Plasma Drill (260, 1B, pierce 14 studs), Lava Cannon (350, 10B, splash 16 studs), plus Thermite grenades
   (`GrenadeService`). Each has Range and HitsPerSecond.
5. Pets auto-melt nearby ice (`PetService`). Vehicles (`VehicleService`): Bicycle, ATV, Snowplow, Steamroller; faster travel,
   plow snow blocks. Shards are collected by walking near them (magnet radius upgrade, `ShardService`).
6. Upgrades (`UpgradeConfig`, `UpgradeService`): mining yield, melt power, backpack size, pickup range, move speed, deposit slots.
7. Economy: shards go in a backpack, are sold at deposits to become Meltwater, which buys upgrades, tools, vehicles,
   zone gates, eggs. Passes and boosts multiply parts of this (`MonetizationConfig`, `BoostService`).

## 6. What depends on the ice-block grid (the blast radius of changing it)
Changing terrain or melting touches all of these, so the plan must say how each is handled:
- `ZoneService` (build, template, reset), `RefreezeService`, `ZoneEventService`, `IceService` (hit checks, splash, pierce).
- Melt percent and the HUD melt bar (`HudController`), tutorial steps (`TutorialService`), quests (blocks melted).
- Events: Golden Glacier, Blizzard refreeze, Aurora crystals, Supply drop spots, Yeti cage (all choose or create blocks).
- Vehicles (snow blocks plowed), pets (find nearby ice), tools (splash and pierce use block centres), grenades.
- Eggs found "while melting" (1% a block), the leaderboard (`Blocks` stat), analytics funnel step "Melted first block".
- Zone balance (`docs/balance/model2.py`, `tune.py`) and party HP scaling.
- Performance: 400 + 256 + 196 + 144 = about 1,000 anchored parts today (low), and effects are client-side.

## 7. Known weak points (my notes, not yet a verdict from the owner)
- The terrain is a flat baseplate with grids of identical cubes, so zones look alike and there is no sense of a continent or of travelling.
- Melting is one repeated action (hold, wait for a number to hit 0). Tools change numbers more than the feel; there is no
  aiming skill, no digging, no terrain that changes shape as you melt.
- The four fields are small islands with gaps between; the scenery is a first pass from free models.
- Placeholder models for tools, vehicles, pets and eggs.
Ask me what I actually dislike; this list is what I (Claude Code) see in the code.

## 8. Questions the planner should settle with the owner
1. Mood and references: what should a zone look and feel like (one connected snowy continent, themed biomes, a tall mountain, caves)?
2. Terrain tech: Roblox terrain (voxel, can be carved) or parts or meshes? Carving terrain with a beam is the obvious "melting" fantasy but changes
   the server-authority, networking, refreeze and performance story a lot. What is the cost on phones?
3. Melting feel: keep a held beam, or move to swings, drills, area blasts, a heat meter, melting pools of water, a shrinking ice sheet?
4. Does the player melt a shape (an iceberg, a glacier wall, a lake surface) instead of a grid? What is "100% melted" then?
5. How do tools, pets, vehicles, events, parties and the economy keep working (or what is cut)?
6. How much art is generated in Studio (terrain tools, procedural models) versus free models versus custom assets I commission?
7. Scope and order: what can ship in a first playable slice (one zone) to judge the feel before redoing all four?
8. What must stay: the 4 zones and gates, pets, eggs, events, monetization, parties, the Lobby.

## 9. How to get screenshots and more detail for the planner
- In Studio press Play in the Game place, use the Debug button (bottom right, Studio only) then "Zone 1" to "Zone 4" to jump,
  and take screenshots (Windows: Win+Shift+S). The Debug panel also has "Melt power x10" and "Fill backpack".
- Full design document: https://claude.ai/artifact/AftBCRTkUXAn7ZVNY96p1u
- Repo docs: `docs/ROADMAP.md` (the big picture), `docs/NOW.md` (current tasks and the session log, newest first),
  `docs/CHANGELOG.md`, `CLAUDE.md` (the rules), `docs/PLAYTEST_M8.md`.

## 10. After planning
Bring the plan back to Claude Code. It should become: a new milestone (or milestone 8b) in `docs/ROADMAP.md` and its
tasks in `docs/NOW.md`, one task per session. The unfinished task 15 (real playtest and phone check) should be redone
after the overhaul, since the playtest results would be about terrain and melting that is about to change.
