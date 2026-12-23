# Milestone 8 playtest guide (task 15)

Written for someone new to Roblox Studio. It folds in the deferred playtests from milestones 3, 4, 5 and 6 (see Parked in
NOW.md). Do the parts in order. For each numbered line tell Claude: pass, fail, or "looked odd" (and what you saw).
Parts 1 to 3 are solo and take about 40 minutes. Part 4 needs two players. Part 5 is the phone check.

Controls: WASD walk, hold the mouse on ice to melt, right mouse button turns the camera, **B** opens the shop.
Play = F5 (Home tab), Stop = Shift+F5. The red **Debug** button (bottom right) exists only in Studio.

## 0. Setup
1. Open the **Game** place (port 34872) and make sure Rojo says Connected (you restarted it, so it should).
2. Press **Play**. Pass if you see the new loading screen (night sky, iceberg, "Loading n%") for a moment, then the game.
3. Open Debug and click **RESET SAVE** so you start from a fresh save, then **Stop** and **Play** again.

## 1. Timed solo run: fresh save to the Zone 2 gate (milestone 3 plus the tutorial)
Do NOT use Debug in this part. Note the time when you start (a phone stopwatch is fine).
| # | Do | Pass if |
|---|---|---|
| 1 | Follow the tutorial panel (top right) | Steps advance: melt, sell, first upgrade, thaw the free egg. You can finish it in about 2 minutes |
| 2 | Keep melting, selling and buying upgrades, buy the Zone 2 gate (2,500) | Time it. The design wants **10 to 20 minutes**; tell Claude your time |
| 3 | Place a deposit and Pick up | The two buttons work and sit clear of each other |
| 4 | Tap a Shop tab or button while holding nothing | Melting does not start when a menu button is tapped |

## 2. Robux items, retention and new screens (use Debug here)
| # | Do | Pass if |
|---|---|---|
| 5 | Right side: tap **Boosts and packs** | Shop opens on the Store tab |
| 6 | Debug: **Grant all passes (test)**. Look at the right tiles | The **Offer** tile disappears once every pass is owned. Auto-Sell, Giant Backpack, Super Magnet, +3 pet slots, 2x Meltwater all take effect (backpack 100, sell value doubled) |
| 7 | Debug **Remove test passes**. Tap the **Offer** tile | A test purchase starts and shows a message |
| 8 | Shop Store tab: buy a 2x Melt boost (test) | A timer appears on the HUD and counts down |
| 9 | Premium egg: tap **See odds** | % odds show before anything is bought |
| 10 | **Rewards**: claim the daily gift, Debug **Next day**, claim again, Debug **Skip +5 min playtime** | Streak goes 1 then 2, playtime gift unlocks |
| 11 | **Quests**: Debug **Quest progress +**, claim | Reward arrives, red dot clears |
| 12 | **More** then **Codes**: type a code from `CodesConfig` | Reward once, a second try is refused |
| 13 | **More** then **Settings**: lower Music and Sound, switch Low Performance | Values stick after Stop and Play |
| 14 | Open **Pets**, **Quests**, **Rewards**, **Shop**, **More** then **Credits** | Each panel has the golden header, X works, nothing overlaps the menu bar |

## 3. Pets, zones, vehicles and tools (milestones 5 and 6)
| # | Do | Pass if |
|---|---|---|
| 15 | Thaw an egg at the Zone 1 Thaw Station with the real prompt (not Debug) | Odds panel, hatch animation, pet appears |
| 16 | Equip it, melt | The pet follows you and chips ice, drops shards |
| 17 | Get 5 of one pet (Debug **Fill backpack** and keep thawing, or play on), then merge | A Golden pet with a gold ring |
| 18 | Debug **Zone 2**: check the Thaw Station position and Zone 2 pets | Station reachable, Zone 2 pets can hatch |
| 19 | **Rides**: buy and ride the Bicycle, ATV (Zone 2), Snowplow (Zone 3), Steamroller (Zone 4) | Each one drives (the ATV and Snowplow were never driven yet) |
| 20 | Use each tool in Zone 3 and 4: Solar Lens, Flamethrower, Plasma Drill, Lava Cannon (Shop Tools tab), throw Thermite | Each melts blocks, the Solar Lens was never used yet |
| 21 | Real pace: with Debug **Melt power x10** off, how long does Zone 2 take? | Design says about 15 minutes a zone; tell Claude |
| 22 | Hazard rings and fall through ice in Zone 3 | You are slowed or caught, never hurt |

## 4. Two players (milestone 4 plus a team check)
1. Open the **Lobby** place. Test tab, **Clients and Servers**, 2 players, Start.
2. Both players: walk onto the same party pad.
3. Check: a full pad refuses a third; Friends only refuses a non-friend; host can kick; a kicked player cannot rejoin;
   host handover when the host leaves.
4. Start the party. Pass if both land in one private Game server (party of 2, ice HP scaled up).
5. In the Game: both melt the same block, both see each other's pets, ride a vehicle and throw Thermite.
6. Close one window, then press **Rejoin your party** in the Lobby. Pass if you return to the same server.
7. If you can, repeat with Studio's Party Simulator for the Roblox party items.

## 5. Phone check (Test tab, Device, then Play)
Use a phone, once in landscape (rotate in the device box) and once in portrait.
| # | Check | Pass if |
|---|---|---|
| 23 | Main screen | Menu bar fits, **Rides** and **More** pop-ups open, offer tiles do not sit under the Melt or jump buttons |
| 24 | Open Shop, Pets, Settings, Quests | Panel fits, the menu bar hides on a short landscape screen while a panel is open |
| 25 | Touch buttons | Melt, jump, Place deposit, Pick up, Throw all reachable and not overlapping |
| 26 | Tutorial panel and an event banner | Not covering the melt bar or the offers |
| 27 | Frame rate (Shift+F5 shows stats, or Ctrl+Shift+F7 microprofiler) | Studio is not a phone: just tell Claude the number, and try **Low Performance mode: On** |

Afterwards set Device back to **None**, Debug **RESET SAVE**, Stop.

## 6. Already known (do not report)
- The loading and teleport screens cannot be seen running the way players see them in Studio (needs a published game for the teleport screen).
- Audio ids are empty, so you hear nothing yet.
- Pass and product ids are 0, so purchases are Studio test grants.
- One asset `rbxassetid://81504106` logs "Request asset was not found" (not found in Workspace; probably inside a scenery model; harmless, Claude will chase it later).
