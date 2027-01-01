# Roadmap: Melt The Antarctic

The big picture: every milestone from setup to launch and beyond. Change this file only when a milestone's scope, order or status changes. Day-to-day work lives in `NOW.md`.

Full design: [Game design document](https://claude.ai/artifact/AftBCRTkUXAn7ZVNY96p1u)

**Status key:** ⬜ Not started · 🟨 In progress · ✅ Done · ⏸️ Paused

| # | Milestone | Status | Est. sessions |
|---|-----------|--------|---------------|
| 1 | Setup | ✅ | 1 |
| 2 | Core melt and inventory | ✅ | 3–4 |
| 3 | Upgrades and progression | ✅ | 2–3 |
| 4 | Lobby and parties | ✅ | 2–3 |
| 5 | Pets | ✅ | 2 |
| 6 | Zones 2–4, vehicles and tools | ✅ | 4–6 |
| 7 | Events | ✅ | 3–4 |
| 8 | Monetization, retention and polish | ⏸️ (tasks 1 to 14 done, playtest waits for 8b) | 3 |
| 8b | Map, terrain and melting overhaul | 🟨 | 26 |
| 8c | Story and cutscenes | 🟨 (S0a, S0b and playable C1 and C2 (without Pip) done: `PLAN_STORY.md`) | 24–30 |
| 9 | Launch | ⬜ | 1–2 |

---

## 1. Setup
Rokit, Rojo, Git, a GitHub repo, the Lobby and Game places in one experience, the folder layout, config modules and CLAUDE.md.
**Done when:** both places sync from the repo, and the first commit is on GitHub.

## 2. Core melt and inventory
Zone 1 ice blocks (with HP), the Lighter and Blowtorch, shard drops, auto-pickup within range, the backpack, the base deposit, Meltwater, the shared melt bar, save and load.
**Done when:** you can melt, collect, sell and rejoin without losing progress.

## 3. Upgrades and progression
The 6 player upgrades (Mining Yield, Melt Power, Backpack Size, Pickup Range, Move Speed, Deposit Slots), placeable deposits, tool levels, the shop UI, the gate to Zone 2, and refreeze (rebirth).
**Done when:** Zone 2 can be unlocked by normal play, and upgrades feel meaningful.

## 4. Lobby and parties
Party pads for 1 to 8 players, Open or Friends only, host kick, the countdown and Start button, teleport to a reserved server, reconnect, and Roblox Party grouping.
**Done when:** two friends can launch together into a private map.

## 5. Pets
Frozen eggs, the first 4 pets, equip slots, auto-melt, merging, and odds shown on every egg.

## 6. Zones 2–4, vehicles and tools
Frozen Forest, Ice Lakes and Glacier Fields (built from Creator Store models), plus zone hazards. The Bicycle, ATV, Snowplow and Steamroller. The Solar Lens, Flamethrower, Thermite grenades, Plasma Drill and Lava cannon.

## 7. Events
Creature thaw, Yeti abduction, ice-lake rescue, supply drop, Golden Glacier, Penguin Thief, Blizzard and Aurora Night.

## 8. Monetization, retention and polish
Game passes, developer products, PolicyService checks for paid eggs, daily rewards, quests, codes, the tutorial, Low Performance mode, mobile UI and sound, and the art and button style pass over every screen and placeholder model built in milestones 2–7.

## 8b. Map, terrain and melting overhaul
One connected journey upstream from a beach to a glacier, on Roblox terrain: break one huge ice structure per zone: two frozen giants, a castle with its village, a lake, a crystal cavern, a glacier mountain. Clearing a zone opens the next, zones stay thawed for an expedition, and prices are rebuilt for one clear per zone. Full plan and task list: `PLAN_OVERHAUL.md`.
**So far:** all five zones run on the new melting system, the weapons are rebuilt (ten, with four looks each), and pets melt on their own (dire wolf and arctic fox are real animals). **Still open:** the glacier's finale, the other five pets, vehicles, hazards and events in the new zones, phone checks.
**Done when:** all five zones run on the new melting system, a full expedition works solo and in a party, and the full playtest and phone check (F2, which replaces milestone 8's task 15) passes.

## 8c. Story and cutscenes
The locked story script (`docs/STORY.md`): 24 scenes from the cold open to the ending, the Ice Lake boss, the Old Wood and Hollow Way interludes, Pip as a companion, relics as story rewards, and the final boss (still a draft). Build order in 8 phases, S0 to S7: `docs/PLAN_STORY.md`. Started 2027-01-01 by the owner's choice, before 8b's vehicles and hazards; the glacier finale (I5d) is built as scene C21.
**Done when:** the whole story plays from the cold open to the credits, solo and in a party, on PC and phone.

## 9. Launch
A private test with friends, fixes, the public release, and registering the leaderboard store in Creator Hub.

---

## After launch (backlog)
- Zones 5–7: Ice Caves, Mountain Peaks, The Frozen Lab
- Fusion core and Meteor Caller
- Geyser eruption, Frozen shipwreck, Mammoth stampede, Avalanche, Frost Wyrm boss, Global Melt Goal
- Trading
- Christmas event (winter 2027): Evil Santa raid, Turkey to the rescue, Sleigh, Hot Cocoa Cannon
