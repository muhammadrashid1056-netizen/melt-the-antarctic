# Plan: map, terrain and melting overhaul

Written 2026-12-23 from an interview with the owner. Planning only: nothing here is built yet.
Proposed as **Milestone 8b**, before the real playtest (Milestone 8, task 15) and launch (Milestone 9).

Numbers marked *(start value)* are first guesses to tune in playtests, not measurements.

---

## 1. What the owner wants

| Topic | Decision |
|---|---|
| Problems today | The map looks fake and flat. Zones and tools feel alike. |
| Fantasy | Uncover frozen things. |
| Mood | A **comfort game**. Never lots of small, separate things to clear. |
| Journey | One connected, mostly linear map. The next area is visible but locked. Each area has its own light, effects and events. |
| Zone 1 | A small beach with the sea behind it, leading to a snowy shore you **sweep clean**, with steam wherever you sweep. No grid. |
| Zone 2 | A frozen river winding through a forest. Melting it wakes the forest. It ends at a giant frozen tree. |
| Zone 3 | A big, beautiful ice lake with large ice structures to melt. |
| Zone 4 | (added 2026-12-24) A dark crystal cavern under the ice, entered from the far end of the lake's floor. |
| Zone 5 | (was Zone 4) One massive glacier in the centre that you can **carve freely**. |
| Finishing | At about 90%, the rest melts by itself in a finale. |
| Unlocking | Clearing a zone opens the next one. No gate price. |
| After clearing | Zones stay thawed for the whole expedition. |
| New expedition | The map is frozen again. You keep your pets and start with more money. Tools are bought again. |
| Difficulty | An easy and a hard mode, picked when making a party in the Lobby. |
| Art | Roblox terrain plus free Creator Store models. |

## 2. The big idea: walk upstream

The river joins the whole map. **The glacier feeds the lake, the lake feeds the river, and the river runs to the sea at the beach.** Players walk upstream to the source.

- The glacier's peak is visible from the beach, so the final goal is on screen from the first second.
- Each cleared zone sends more water down through the zones already thawed. Looking back shows what you did.
- The path is a gentle S-curve, not a straight line, so each zone is revealed around a bend.

```
SEA > beach camp > 1 Snowy Shore > 2 Forest River > great tree > 3 Ice Lake > 4 Great Glacier
      (spawn)      sweep snow      sweep + melt     (finale)     melt + crack   carve freely
```

## 3. How melting will work

> **Changed on 2026-12-24 (owner's request).** Sweeping snow is dropped: snow is normal scenery. Melting is now *destruction* of one big ice structure per zone: Zone 1 a giant frozen wave with a ship in it (since 2026-12-25: a mammoth and a polar bear, each in its own ice; the first one freed breaks the wall to Zone 2), Zone 2 an ice castle, Zone 3 the whole ice lake, Zone 4 the glacier mountain. Hits knock out visible pieces, ice that loses its support crashes down, and strong tools bore straight through. Where the text below says otherwise (sweeping, the snow and ice table, cut-off pieces that melt away), this note counts. The comfort rules, chunks as currency and the finale stay. The three later structures look slightly different from each other: see Stage I in section 8.

### Two materials, two feelings
- **Snow is swept.** It sinks smoothly under a wide stream and leaves steam and wet ground. Fast and relaxing.
- **Ice shrinks, then cracks.** It visibly thins under heat, then an irregular chunk pops off with a crunch and a burst of shards. This is the "mining" part.

| Zone | Snow | Ice | Large things to clear |
|---|---|---|---|
| 1 Snowy Shore | 90% | 10% | 1 snowfield, 1 frozen penguin colony |
| 2 Forest River | 40% | 60% | 1 river, 1 great tree |
| 3 Ice Lake | 15% | 85% | 1 lake sheet, 3 structures: a ship, an arch and an ice palace |
| 4 Great Glacier | 10% | 90% | 1 glacier with a mammoth herd in its core |

### Chunks are the currency (owner's request, 2026-12-23)
- Melted ice breaks off as visible chunks that tumble to the ground. You pick them up, and they are what you sell. They replace today's small shard drops.
- Sweeping snow drops a few small, soft clumps, so sweeping stays calm.
- To stay comfortable, nearby chunks fly to you (the Pickup Range upgrade still matters), and many small ones merge into fewer big ones.
- The server decides what drops and who collects it. The tumbling is only shown on each phone, with a cap on how many appear.

### Comfort rules (these apply to every zone)
1. No more than 4 separate meltable things in a zone.
2. Small leftover patches melt by themselves as you go, and still pay out.
3. At 90% *(start value)*, the rest melts in a 5 to 8 second finale. The party is paid for it.
4. If a player melts nothing for 10 seconds, a soft glow shows the nearest large patch.
5. Hazards only slow you. Nobody loses shards or progress.
6. Every zone can be finished with the previous zone's best tool, only slower. Nobody can get stuck by spending badly.

### Tools must feel different
Tools stop being "the same beam with bigger numbers". Each gets its own **shape**. Keep the existing internal ids so purchases and saves are unaffected.

| Tool today | New feel | Best at |
|---|---|---|
| Lighter (keeps its name, owner's choice) | Wide, short, shallow sweep | Snow |
| Blowtorch | Narrow, deeper, longer reach | Cracking ice |
| Solar Lens | Grows hotter while held on one spot | Large structures |
| Flamethrower | Wide cone | Snow and thin ice |
| Plasma Drill | Bores a long tunnel | The glacier |
| Lava Cannon | Lobs a shot that leaves a big crater | The glacier, from a distance |
| Thermite | Thrown crater on a cooldown | Everything |

Decided 2026-12-23: the owner wants the Lighter to stay a lighter, held in the hand in first person. The Steam Broom rename is dropped.

### Free carving in the glacier: the rules that make it safe
- A solid **rock spine** runs through the middle, with the mammoth herd visible deep inside.
- Roblox terrain doesn't fall when undercut. So any small piece cut off from the spine or ground melts away in a burst and pays out. A very large cut-off piece stays until shrunk, so nobody skips half the glacier.
- An **Unstuck** button, always available, lifts the player to the surface on a puff of steam.
- The glacier is about 60 studs high *(start value)*, so ordinary tools can reach most of it from ledges.

## 4. Technology

### Recommendation: Roblox terrain for all snow and ice

| Option | For | Against |
|---|---|---|
| **Terrain (recommended)** | Smooth, no visible grid, real carving, water included, one system for all zones | Detail is limited to 4-stud cells. Phone cost of constant edits is unproven. |
| Irregular chunks of parts or meshes | Predictable and safe on phones | No free carving. Snow can't sink smoothly. |
| Editable meshes | Smoothest surface | Most complex. Collision and syncing are harder. |

Checked in Roblox's docs on 2026-12-23: terrain cells are 4x4x4 studs, each cell can be partly full (this lets snow sink smoothly), and scripts can edit terrain while the game runs. **Not found:** any official figure for how much live editing a phone can handle. Task 1 measures it.

### How it stays fair and light
- The **server** holds the true amount of snow and ice in each cell. It checks range, tool and rate as today, then edits the terrain.
- Edits are grouped into about 10 updates a second *(start value)* with a cap per update, so 8 players don't flood phones.
- The **client** shows steam, drips, cracks and sound at once, which hides the network delay.
- "Percent melted" = amount removed / amount at the start. It is counted as ice is removed, never by rescanning the map.
- Snow and ice are generated from saved zone shapes, so a fresh expedition can always rebuild them.
- Low Performance mode: fewer steam puffs, no flying chunks, simpler water.

### Fallback if phones can't cope
Keep terrain for the sweepable snow (shallow and cheap). Build the glacier from large irregular chunks in layers with a few drill tunnels. Zones 1 to 3 keep the same design; only the glacier loses free carving.

## 5. Zone designs

**1. Snowy Shore** (target 8 to 10 minutes solo). Overcast (was bright afternoon; owner, 2026-12-24), gulls, gentle waves.
- Spawn on a small sandy beach with camp and deposit. The snow starts a few steps away, so sweeping begins within seconds.
- Sweeping uncovers sand, shells, grass, driftwood and a rowing boat.
- A **single frozen penguin** sits close to the start, to be found in the first minute.
- Finale: the colony breaks free and waddles to the sea, and the ice wall to the forest melts.

**2. Forest River** (12 to 15 minutes). Golden hour, long shadows, drifting snow.
- Sweep the banks and melt the frozen river. Each bend is a mini reveal: water flows, snow slides off that grove, birds and animals appear.
- The river guides you, so nobody asks where to go.
- Finale: the great tree is melted from its roots up, then blooms. The dire wolves wake here.
- Falling icicles stay as the light hazard.

**3. Ice Lake** (about 15 minutes). High noon, turquoise and glittering.
- Melt the lake sheet and three landmark structures: a frozen ship, an arch and an ice palace.
- Melted lake becomes **shallow water you can wade through**. Only marked thin-ice spots are deep and trigger the existing rescue.
- Finale: the ship floats and the sabertooths emerge.

**4. Great Glacier** (15 to 20 minutes). Violet twilight, glowing blue ice.
- Carve your own caves toward the mammoth shapes inside. A few hidden loot rooms are placed in advance.
- Finale: the core opens, the mammoths walk out, and water rushes down through every zone to the sea.

One expedition is about 50 to 60 minutes solo. The design says sessions run 10 to 20 minutes, so **progress must survive leaving** (section 6).

## 6. Expeditions, difficulty and economy

### What carries over

| Resets with a new expedition | Always kept |
|---|---|
| The map, Meltwater, tools and tool levels | Pets, eggs, vehicles, player upgrades, passes, streaks, quests |

- **Starting purse:** grows with how far you have ever got, enough to buy back a mid-level tool at once.
- **Continue (needed because of the long run):** the Lobby offers *Continue* or *New expedition*. Continue starts at the first uncleared zone with your money and tools. Earlier zones load thawed, and a half-finished zone starts over.
- **Mixed parties:** the host's expedition decides the starting zone. Members who are behind get a temporary purse and tool for that zone, without changing their own saved progress.
- **After the glacier:** the party can vote to refreeze the continent in place. This replaces today's personal Refreeze, and keeps its permanent +50% sell bonus. Ice gets tougher each time.

### Difficulty (picked by the host on the party pad)

| *(start values)* | Cosy (default) | Blizzard |
|---|---|---|
| Snow and ice toughness | x1 | x2 |
| Meltwater earned | x1 | x2.5 |
| Hazards and events | Gentle, normal rate | More frequent |
| Egg luck | x1 | x1.25 |

The Lobby's existing `Mode` setting means Open or Friends only, so difficulty needs its own setting.

### Prices must be rebuilt
At base yield, one clear today earns about 1,180 / 64,000 / 4.0M / 259M Meltwater in Zones 1 to 4. The next goals cost 2,500 / 2.1M / 200M / 1B, so they take about **2, 33, 50 and 4 clears**. That can't work when each zone is cleared once.
- Remove gate prices.
- Set tool, egg and vehicle prices from what **one clear** earns. Aim for one new tool and several upgrades per zone.
- Keep the first upgrade inside 2 minutes and a purchase every 2 to 3 minutes early on.

## 7. What happens to everything that uses ice blocks

| System | Change |
|---|---|
| Zone building, hit checks (`ZoneService`, `IceService`) | Replaced by one shared "melt field" system. A setting per zone picks old grid or new, so the game stays playable throughout. |
| Zone access (`ZoneAccessService`) | From "this player paid" to "this party cleared it". |
| Refreeze (`RefreezeService`) | Becomes the party's continent refreeze. |
| Shards | Paid per amount melted, in a few larger drops. |
| Pets | Work on the nearest patch near the owner, with a small shape. |
| Vehicles | Plow a wide strip of snow. Barely affect ice, as today. |
| Eggs, quests, leaderboard | "Blocks melted" becomes "amount melted", scaled so existing quest targets still feel right. |
| Tutorial | Sweep, find the penguin, sell, upgrade. |
| Analytics | "Unlocked Zone 2" becomes "Cleared Zone 1". |
| Creature thaw | Becomes each zone's finale. |
| Yeti | Once per expedition, at about 50% of Zone 3, because zones no longer repeat. |
| Blizzard | No longer undoes your work. It lays bonus powder that pays extra and vanishes when the storm ends. |
| Golden Glacier, Supply drop, Aurora crystals | Keep, but place on open spots in the active zone. |
| Thin ice, chill rings | Placed by hand per zone instead of by grid position. |
| Auto-Melt pass | Aims at the nearest patch, so it still works as sold. |
| Party scaling | Same toughness formula as today: x(1 + 0.6 x (players - 1)). |

**Config:** `ZoneConfig` (shape, depth, snow share, finish percent; grid size and gate price go), `ToolConfig` (shape, snow and ice strength), `EconomyConfig`, `EventConfig`, `HazardConfig`, `QuestConfig`, `TutorialConfig`, `PartyConfig` (difficulty), `ZoneLookConfig` (small tuning). New: `MeltConfig` and `ExpeditionConfig`.

## 8. Order of work

Each task fits one session. **Stop points** are where you decide whether to go on.

### Stage A: prove it (1 session)
- [x] **A1. Phone test of live terrain.** A Studio-only test area with a sweepable snow patch and a carvable ice wall, plus a fake 8-player load. Measure frame rate, network use and delay. No art.

> **STOP 1.** Pass on your phone: at least 30 fps with the 8-player load, melting seen within a quarter second, no growing memory use. Fail: use the fallback in section 4.
>
> **PASSED 2026-12-23** (Galaxy S24 Ultra, in the phone's browser): 58 fps, 0.19 s delay. Free carving stays. Still open: the Roblox app, a cheaper phone, and memory and network use, which the browser didn't report.

### Stage B: the first slice, Zone 1 only (5 sessions)
- [x] **B1. Melt field core:** amounts, server checks, percent, and payouts as chunks you pick up (section 3). Zone 1 switches to it; Zones 2 to 4 keep the grid.
- [x] **B2. Shore landscape:** beach, sea, camp, hidden ground under the snow, and the forest and glacier silhouettes in the distance.
- [x] **B3. Sweep feel and materials:** custom snow and ice textures (custom terrain materials), richer steam and melt effects, tumbling chunks, Steam Broom and Blowtorch shapes, wet ground, cracks, thumb-friendly aiming, Low Performance version. (done 2026-12-23, with first person view and a tool in the hand; the Lighter keeps its name by the owner's wish)
- [x] **B4. Finish and reveal:** leftover clean-up, glow hint, finale, penguins, the way to the forest opens. (done 2026-12-23)
- [x] **B5. Reconnect the basics for Zone 1:** pets, bicycle, eggs, tutorial, quests, melt bar, temporary prices. (done 2026-12-23)

> **STOP 2.** Play the slice (section 10). Change the feel here, while only one zone has to change. Don't start Stage C until sweeping is fun on its own.

### Stage I: ice destruction (owner's request, 2026-12-24; comes before C2)
- [x] **I1. The destruction system and the giant frozen wave in Zone 1.** (done 2026-12-24)
- [x] **I1b. Two frozen giants instead of the wave (owner's request).** (built 2026-12-25; waiting for the owner's approval)
- [ ] **I2. Zone 1 around the wave:** prices, tutorial steps, finale moments (done 2026-12-24); phone test by the user still open (`docs/PLAYTEST_I2.md`).
- [x] **I3. Ice castle in the forest (Zone 2):** pale polished walls, crisp trims, windows and flags that fall off. Since 2026-12-27 with a meltable village before it. (built 2026-12-24; the user still has to play it and approve the look)
- [x] **I4. The ice lake (Zone 3):** mined down; clear dark turquoise, white cracks, frosted top. (built 2026-12-24; the user still has to play it and approve the look)
- [x] **I4b. The crystal cavern (new Zone 4, "zone 3.5"):** a dark cave under the ice behind the lake, with a pool under a crevice to the night sky, a waterfall, ice pillars and glowing crystals. The glacier becomes Zone 5. (built 2026-12-24; the user still has to play it and approve the look)
- [ ] **I5. The glacier mountain (Zone 5), and the way up to it from the cavern:** old deep-blue layers, snowy crust, rock inside, glowing core.

#### I5 plan: the geyser and the final glacier (draft, 2026-12-24)
Chosen by the owner: a geyser under the crystal, **launch then glide**, **aurora night** (sunrise as the reward for winning). **The glacier's shape** (chosen 2026-12-24 with reference pictures): three sharp peaks with a glowing stream down the cleft, a canyon to walk through, a mirror lake in front. (Offered before: frozen eruption, gate of the north, twisted horn, split mountain with a giant inside; earlier: sleeping mammoth, ice crown, shattered peak). All numbers are start values.

1. **I5a. The geyser.** (done 2026-12-24, 0.8.45; as built it goes 130 studs up and pauses 0.5 seconds) The cavern's finale ends at the island: the ground shakes, the big crystal cracks, bursts, and a geyser stands in its place. It erupts about every 8 seconds, for good, so late players and a whole party can use it. Step in and it carries you up through the crevice (the opening is about 120 studs long and 40 wide) to about 200 studs above the ground. Time slows for about a second at the top, facing the glacier; then you glide down about 10 seconds and steer. Landing area: a snow plain in front of the glacier. The way back is a slide into the crevice pool.
   - The server starts the launch; the movement is predicted like `PitClimbSimulation`. Off the edge of the landing area you are set down safely. Reduced camera movement for players who switch it on.
   - Ends the closed way: replaces the Zone 5 wall (`FinaleConfig.Walls[5].Sealed`).
2. **I5b. The view.** (built 2026-12-24, second round with the longer closed canyon and third round with the shorter, rising valley and new rock and snow the same day; waiting for the owner's approval of the look) The glacier's shape, aurora sky, snow plain, moved mountains round it; no ice to break yet. The owner approves the look here, from the top of the geyser. Only existing free models and terrain.
3. **I5c. The ice to break.** (built 2026-12-24 as a stylized ice mountain with open ground all round it, on the owner's request; waiting for the owner's approval. Third round 2026-12-25: bigger, vivid, tools bore real holes, falls only bit by bit) Glacier field, HP and prices for about 15 to 20 minutes, a way to reach the high parts, rock core, falling pieces, 25/50/75% moments.
4. **I5d. The big finale:** the heart opens, meltwater runs down through every zone to the sea, sunrise, result card.

Risks: the view from 200 studs up shows the edges of the map and the most scenery at once (phone test after I5b); streaming must have the glacier loaded before the launch; ice cells (the cavern has about 5,800) limit how big the breakable part can be, so the outer mass is scenery.

### Stage C: the other systems (3 sessions)
- [x] **C1. All tools and Thermite** with their own shapes. (done 2026-12-24)
- [ ] **C2. Pets, all vehicles and hazards.**
- [ ] **C3. Events:** Blizzard, Yeti, Golden Glacier, Supply drop, Aurora, creature finales.

### Stage D: the journey (6 sessions)
- [ ] **D1. Forest landscape** and the connection from the shore.
- [ ] **D2. River and great tree:** bend-by-bend reveals and the finale.
- [ ] **D3. Lake landscape** and wading water.
- [ ] **D4. Lake structures,** thin ice and the finale.
- [ ] **D5. Glacier carving:** spine, cut-off pieces, Unstuck, loot rooms.
- [ ] **D6. Glacier landscape,** the finale and the water running to the sea.

> **STOP 3.** Walk the whole map on a phone, alone and with a friend.

### Stage E: expeditions and balance (4 sessions)
- [ ] **E1. Expedition rules:** what resets, starting purse, saving, Continue.
- [ ] **E2. Lobby:** Continue or New, Cosy or Blizzard, mixed-party rule.
- [ ] **E3. Continent refreeze** by party vote.
- [ ] **E4. Balance:** a new model for one clear per zone, then all prices.

### Stage F: finish (2 sessions)
- [ ] **F1. Clean-up:** remove the old grid, update texts, credits and the design document.
- [ ] **F2. Full playtest and phone check:** rewrite `PLAYTEST_M8.md`, replacing the paused task 15.

Total: about 21 sessions, plus fixes after each stop point.

## 9. Risks

| Risk | What we do |
|---|---|
| Live terrain is too heavy for phones | A1 tests it before anything depends on it. The fallback is ready. |
| Melting feels delayed | Effects play instantly on the client. A1 measures the delay. |
| Sweeping looks nice but gets dull | STOP 2 judges it alone. Fixes: faster sweep, more hidden finds, clearer reveals. |
| 4-stud cells look blobby near small objects | Keep frozen objects large. Melt ice off them in one final burst. |
| Glacier: lost players, bad camera in tunnels | Wide tool shapes, Unstuck, visible core glow, melting cut-off pieces. |
| Resetting money and tools annoys players who quit early | Continue saves the expedition. Only starting a new one resets it. |
| Free models clash in style | One small set per zone, recoloured to match. You approve screenshots. |
| The scope grows | New ideas go to Change requests. Each stop point can end the overhaul early. |

## 10. How to playtest

**Every task:** a quick check in Studio, plus one screenshot if it is visual.

**A1 and each STOP need a real phone.** Studio's device simulator checks layout, not speed. Playing on a phone will probably mean **you** publish the experience while it stays private. Claude Code never publishes. Task A1 should confirm the exact steps first.

**STOP 2, about 20 minutes:**
1. From a fresh save, play Zone 1 to the finale without help. Note the time to the first melt, first find and first upgrade. Targets: 10 seconds, 1 minute, 2 minutes.
2. Repeat on your phone, using one thumb to sweep.
3. Let someone aged roughly 9 to 15 try it. Say nothing, and watch where they hesitate.
4. Play once with a friend: does the snow match on both screens?
5. Score 1 to 5: sweeping feel, looks, "I wanted to finish", comfort. **Go on only if every score is 4 or 5.**

**STOP 3:** as above, plus: did you always know where to go, and did each zone feel different?
**Stage E:** one solo and one party expedition, one Continue after quitting midway, and one run in each difficulty.
**F2:** also test 8 players, or the closest you can get.

## 11. Assumptions to confirm

The owner didn't decide these. The plan uses the default unless told otherwise.

1. Player upgrades and vehicles are **kept** between expeditions, as today's Refreeze does.
2. Quitting midway is saved through **Continue**.
3. ~~The Lighter becomes the Steam Broom.~~ Dropped: it stays the Lighter.
4. Difficulty names are **Cosy** and **Blizzard**, both available from the start.
5. The Yeti appears once per expedition, in Zone 3.

## 12. First prompt for Claude Code

> Read `docs/PLAN_OVERHAUL.md`. Add it to `docs/ROADMAP.md` as Milestone 8b and load Stage A and Stage B into `docs/NOW.md`, with Milestone 8 task 15 paused until F2. Then do task A1 only. Check Roblox best practices first, change nothing outside the test area, and finish by telling me exactly how to run the test on my phone and what to write down.
