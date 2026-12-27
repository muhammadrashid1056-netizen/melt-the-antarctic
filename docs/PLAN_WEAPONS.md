# Weapon overhaul: proposal

Status: **the owner likes the lineup** (2026-12-27) and asked for cooldowns, overheating, a drill you can set off, an axe you throw and call back, and stronger forms. **Decided 2026-12-27: the Comet Wand replaces the Solar Lens, and the whole lineup is approved.** W1 is built; the owner still has to play it.
Rules that stay: comfort game, Minimal maturity (tools that melt ice, never people), mobile first, only free existing models, first person.

## What is wrong today
| Finding | Evidence |
|---|---|
| Levels of the Lava Cannon do nothing for a solo player. | With full Melt Power a level 1 shot carries 2,400 x 8 x 3.5 = 67,200 HP, but its crater holds about 42,000. The rest is lost. In a party of 4 the ice has 2.8 times the HP and levels do count. |
| Long gaps with nothing new. | About 14 minutes from Blowtorch to Solar Lens, 15 from Flamethrower to Plasma Drill, 17 from Plasma Drill to Lava Cannon. |
| Nothing to buy late. | The three upgrades are full by the end of Zone 2 and about 320 million is left over at the end. |
| Reach jumps about. | 7, 9, 12, 14, then 130, then 45 for the last weapon, against the tallest ice. |
| Four of six weapons work the same: hold it on the ice. | Lighter, Blowtorch and Flamethrower share one fire picture. |
| The models are 5 to 7 plain shapes each. | `src/shared/Util/ToolModels.luau` |

## Lineup, second version
Times are minutes from the start, solo, steady to slow player (`docs/balance/weapons.py`, a calculation, not a timed play). Sizes in studs. All numbers are start values.

| # | Weapon | How you use it | Limit | Hole and reach | Zone, price | Unlocked at |
|---|---|---|---|---|---|---|
| 1 | Lighter | Hold | none | radius 5, reach 8 | 1, free | 0 |
| 2 | Blowtorch | Hold; thin and deep | none | radius 3.5, 9 deep, reach 10 | 1, 130 | 2 to 3 |
| 3 | **Ember Axe** | Swing. From level 4: throw it, press again to call it back | swing 1 s | swing 9; flight path 6 wide, 40 far | 1, 900 | 11 to 14 |
| 4 | **Star Heart** (an orb in the open hand; replaces the Comet Wand and the Solar Lens) | Tap left: thrown straight, bursts at the spot. Hold right: it follows your aim, eating through the ice; let go: it bursts | flies up to 4 s, cooldown 2 s | tunnel 8, burst 12, reach 70 | 2, 8,000 | 16 to 21 |
| 5 | Flamethrower | Hold; sweeps wide | overheats | up to 13, reach 30 | 3, 150,000 | 27 to 34 |
| 6 | **Firework Launcher** | One straight rocket, 8 to 12 stars | cooldown 2.5 s | radius 12, stars 9, reach 60 | 3, 650,000 | 34 to 44 |
| 7 | Plasma Drill | Hold 2 s to charge, let go; press again in flight and it grows | charge 2 s, 4 s between shots | tunnel 6.5, grown 11; blast 10, grown 15; reach 120 | 4, 1.2 million | 43 to 55 |
| 8 | **Storm Coil** (since 0.8.94 the Storm Ring, see "Second round") | Lightning jumps to 3 more spots | cooldown 1.5 s | 4 x radius 7, jumps 20, reach 40 | 4, 5.5 million | 50 to 64 |
| 9 | Lava Cannon | Pours lava that melts its way | 1 s between shots | 14, its way 6.5, 8% wider with each look, reach 110 | 5, 200 million | 59 to 75 |
| 10 | **Sunfall Staff** | Stomp it, aim from above, a star falls | cooldown 45 s | 44 to 72, anywhere in the zone | 5, 600 million | 69 to 88 |
| + | Thermite | Extra throw | cooldown 8 s | crater 20 | 3, 90,000 | early in Zone 3 |

Whole run: about 77 to 97 minutes (today 75 to 93).

### Rules for the limits
- **Cooldown weapons hit harder per shot,** so the wait costs no melting speed. A shot can't take more ice than its hole holds, which is why the firework and the falling sun became bigger than in the first version.
- **You can switch weapons during a cooldown.** It goes on running, so a falling sun and the Lava Cannon work together.
- **Flamethrower heat:** full after 7 s of holding, cools in 3 s when you let go. If it fills up, it vents steam and is locked for 3 s. Letting go in time is always faster.
- **One ring round the aim point** shows cooldown or heat, for every weapon, so phones need no extra bar.
- **Plasma Drill:** hold for 2 s, let go and it bores in a slow arc down to the ground. Pressing the same button again in flight makes it as big as the Zone 1 tent, so it works on phones.
- **Axe** (was a hammer; owner, 2026-12-27): it flies in an arc and can be called back at any moment. The server moves it and checks what it hits, out and back. It comes back by itself after 4 s. The throw gets its own button on phones. Our own look, no comic brand.
- **Levels:** the second weapon of each zone gets cheaper levels, or players would leave the zone at level 2 or 3 and never see its stronger forms.

### Replacements for the Solar Lens
The Sun Cutter is dropped (owner, 2026-12-27): not practical on houses, the castle and tall ice. A line drawn over towers and gaps jumps between near and far.
Sizes checked against the castle's ice: this place in the lineup needs about 190 HP a second at level 1. Comet Wand can take 300, Ember Seeds 264, Climbing Fire only 137 unless two fires burn at once.

| Idea | How it plays | On houses and towers | On the flat lake | Against |
|---|---|---|---|---|
| **Comet Wand** (chosen by the owner) | Hold and steer a comet with your aim, let go to burst it | Fly it up a tower, through a window, out of the roof | Skims along or dives in | You can lose sight of it inside thick ice: a glow shows through |
| **Ember Seeds** | Shoot up to 5 glowing seeds that stick anywhere, press again and all pop, radius 9 each | Stick them round a tower or on each corner of a house | Lay a pattern | Setting it off is a bit like the Plasma Drill |
| **Climbing Fire** | Shoot the foot of something: fire runs up it by itself, about 45 high | Made for tall ice | Weak: nothing to climb, so it spreads sideways | Less control, and too weak without a second fire |

Players who bought the Solar Lens get the new weapon at the same level (same internal id).

### Stronger forms at levels 4, 7 and 10
| Weapon | Level 4 | Level 7 | Level 10 |
|---|---|---|---|
| Lighter | Taller flame | Golden flame, sparks | White flame with a small halo |
| Blowtorch | Sharper blue jet | Violet jet | White jet, glowing nozzle |
| Ember Axe | Magenta crystals, **throw and call back** | Molten crystals, throws further | White-blue star crystals |
| Star Heart | Stronger: more tendrils, burst 15% wider | Hold the left mouse button for 3 seconds: charged, lightning, burst 35% wider and twice as strong | Ultimate: deep blue with an aura, 25% wider, falling stars |
| Flamethrower | Brighter orange with embers | Hotter fire, **blue jet** at the nozzle | Hottest fire, violet jet, cools faster |
| Firework Launcher | 2 colours, two side rockets | Sparks crackle a second time, ring of four barrels | Rainbow finale, 11 stars, six barrels |
| Plasma Drill | Amber, second bottle | Jade, claws, lightning | White gold, turning crown, star burst on the ground |
| Storm Coil | Thicker lightning | 4 jumps | 5 jumps, arcs crawl over the weapon |
| Lava Cannon | Lava drips from the barrel | Shot leaves a smoke and ember trail | Crater glows and bubbles for a moment |
| Sunfall Staff | A second ring, on staff and star | Circling crystals, taller strands | Ivory, crown of rays, small sunrise over the zone |

Extra jumps and sparks share the weapon's normal power, so level 10 stays balanced. Flashes stay soft (no strobing), and Low Performance gets simpler versions.

## Better feel for all of them
1. **Weight:** each weapon gets its own raise, fire and rest movement. Big ones push the view back a little; off for players who asked for less motion.
2. **Three steps per hit:** glow on the ice, crack, then break, with a sound that matches the size.
3. **Own effect per weapon:** no shared flame picture. Every effect has a Low Performance version.
4. **Levels you can see:** the stronger forms above.
5. **Aim ring:** shows the size of the hole before you fire. Useful for the bombs and on phones.

## Free models found (Creator Store)
Judged by thumbnail and part count only; not yet seen up close or in the hand. Scripts in them get removed. None generated; branded ones left out.

| Weapon | First choice (asset id, creator) | Parts | Spare |
|---|---|---|---|
| Lighter | 6430010829, M1ngutu (used) | 12 | 1774032094 |
| Blowtorch | 124074500268120, MoIitor (used) | 1 | 14297660372 |
| Ember Axe | 114164136130143, jesperx (used), crystals 14195426107, brono0089 | 1 | none |
| Comet Wand | not searched yet | | 14133994532, tencho19, as the wand; 9117111564, small, as the comet |
| Flamethrower | 16946786560, buyonegetonefree | 13 | 14269151206 |
| Firework Launcher | rocket 91820724109858, Tnt_buckeye. No good launcher found yet | 11 | 12203645552 as the tube, recoloured |
| Plasma Drill | 12351059125, LascoGamer | 1 | none yet |
| Storm Coil | 137114779060585, Moderna6912 | 7 | none yet |
| Lava Cannon | 12849814706, ituzis | 3 | 1144663121 |
| Sunfall Staff | 18166773887, xherox20 | 32 | none |
| Falling sun | 9117111564, aurexhd | 2 | 106199902342046 |

## Ideas left out
- **Leaf blower or hair dryer that blows hot air:** funny, but the same as the Flamethrower.
- **Crossbow with dynamite, bazooka:** too much like real weapons for this game.
- **Mines or drones that melt by themselves:** pets already do that.

## Building it, one part per session
1. **W1 (built 2026-12-27):** models in the hand, new movement and effects, the ring, stronger forms; Lighter, Blowtorch, Ember Axe with throw and call back. Stop: the owner plays Zone 1.
2. **W2 (built 2026-12-27):** Zone 2's new weapon, Flamethrower with heat, Firework Launcher.
3. **W3 (built 2026-12-27):** Plasma Drill with blast, Storm Coil, Lava Cannon, Sunfall Staff, new prices, frame rate check of the 44 stud crater.

**How W1 is made:** real models are in `ReplicatedStorage.WeaponModels` (in the place, not in Git): grip at the pivot, pointing along -Z, attachment `Tip`. `ToolModels.Build(id, form)` clones and dresses them. Looks per form: `WeaponLookConfig`. A hole is 8% wider per form (`MeltConfig.RadiusPerForm`). Throwing: `ToolConfig.Throw`, `ThrowService`, `ThrowController`, `ToolThrow` (the arc, used by server and client). The arm: `HandRig` (`WeaponModels.Arm`), weight per weapon in `ViewConfig.Handling`. Flames: `FlameTongue` (solid drops, because the clear ice is drawn over everything see-through). The ring round the crosshair only hints at the hole size: close up, the real hole is wider than the screen.

Existing ids and saves stay valid; bought weapons and levels are kept.

## Second round (owner's feedback, 2026-12-27)
Every weapon gets a burst of its own. In this order, one part at a time:
1. **Star Heart (built):** see above. Special moves of all weapons go on the right mouse button (action `Special`).
2. **Heavy weapons (eighth version 2026-12-27, 0.8.93: own sounds, reloads, crosshairs, marks, vibration, flame from orange to blue; seventh version, 0.8.92: small rockets out of the firework, clean drill arc, whole arms, new parts for each look, blue fire for the Flamethrower, ink impact frames, finer effects, slower drill, striped rocket, arm moves; the user still has to try it):** much larger rolling flames for the Flamethrower, with push and shake; hard kick and muzzle blast for the Firework Launcher; a spinning, glowing drill bit for the Plasma Drill; a real chunk of lava in an arc with a wider hole for the Lava Cannon. A second hand under the barrel. **Second version the same day** after the user found it cartoon-like and light: real fire, a straight rocket with stars that melt, a flat hard drill shot, fluid lava that melts its way.
3. **Storm Ring instead of the Storm Coil (built 2026-12-27, 0.8.94; the user still has to try it):** it floats at the edge of the cavern (Zone 4) once half the ice there is gone, and is found by walking up to it. Worn round the wrist with any weapon; lightning jumps from your hits every 1.5 seconds. Levels raise range (16 to 27 studs), damage and jumps (3 to 5). Two upgrades of its own on top (0.8.95): Storm Reach (+20 studs) and Storm Chain (+5 jumps). Its lightning is always blue. The id in the save stays `StormCoil`. Numbers: `StormRingConfig`, `ToolConfig.Tools.StormCoil`.
4. **Sunfall Staff (built 2026-12-28):** a tall staff you stomp on the ground; the camera rises to a view of the zone from above, you move the circle and strike. Wait about 45 seconds.
