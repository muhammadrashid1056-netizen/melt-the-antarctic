# Melt The Antarctic: overview

State of **2027-01-01**, version **0.8.143**. New here? Read [START_HERE.md](../START_HERE.md) first.

## The game in short
A progression simulator for 1 to 8 players, mobile first, suitable for all ages. You melt a frozen continent zone by zone, collect the shards that fall out, sell them for **Meltwater**, and buy better weapons, upgrades and vehicles. Along the way you find frozen eggs that hatch into pets, and things frozen in the ice.

**The loop:** melt ice → shards fly to you → sell them at the deposit → buy something stronger → melt the zone completely → its finale plays and the way to the next zone opens.

**The feel it aims for:** relaxed and satisfying. Calm colours, fine and crisp effects, ice that really breaks apart. Tools melt ice, never people. The default view is first person.

---

## The five zones

| # | Zone | What you melt | Special |
|---|---|---|---|
| 1 | Frozen Shore | see-through ice around two frozen giant animals | tutorial |
| 2 | Frozen Forest | an ice castle and the small town before it, piece by piece | dusk sky, siege look |
| 3 | Ice Lakes | a whole lake, mined downwards | curved ice spikes |
| 4 | Crystal Cavern | ice pillars and crystals in a dark cave | the Storm Ring is hidden here; a geyser carries you out |
| 5 | Glacier Fields | a meltable ice mountain | its big finale isn't built yet |

Zones open in order: finish one and the next opens. The ice's health grows with party size (`ZoneConfig.PartyHpScale`).

## Weapons
Ten levels each, and a new look at levels 4, 7 and 10.

| Weapon | Zone | Price (Meltwater) | In short |
|---|---|---|---|
| Lighter | 1 | free | the starter |
| Blowtorch | 1 | 130 | steady flame |
| Ember Axe | 1 | 900 | swing it; from level 4 throw it and call it back |
| Star Heart | 2 | 8,000 | a magic orb you charge and throw (its id in the code is `SolarLens`) |
| Flamethrower | 3 | 150,000 | wide flame that overheats |
| Firework Launcher | 3 | 650,000 | lobbed rockets that burst |
| Plasma Drill | 4 | 1,200,000 | bores through ice |
| Storm Ring | 4 | found, not bought | worn with any weapon; lightning jumps on from what you hit (id `StormCoil`) |
| Lava Cannon | 5 | 200,000,000 | heavy lava shots |
| Sunfall Staff | 5 | 600,000,000 | the view rises, and you call down a star. Friends' stars can merge with yours |

There are also **Thermite grenades** (key G).

## Everything else that works
- **Upgrades:** Mining Yield, Melt Power, Backpack Size, Pickup Range, Move Speed, Deposit Slots, and two for the Storm Ring.
- **Pets:** seven species, five rarities and Golden as the last one, 3 to 8 slots. Merging 5 of the same makes one of the next rarity. Equipped pets find ice near you and melt it on their own.
- **Eggs:** one kind per zone, found while melting, plus a premium egg. The odds are always shown.
- **Vehicles:** Bicycle, ATV, Snowplow, Steamroller.
- **Events:** creature thaw, Yeti abduction, fall through the ice, elf supply drop, Golden Glacier, Penguin Thief, Blizzard, Aurora Night.
- **Refreeze (rebirth):** start over for a permanent sell bonus.
- **Coming back:** tutorial, daily gifts, playtime gifts, daily and weekly quests, codes, a leaderboard.
- **Shop for Robux:** seven passes, three boosts and the premium egg are built, but no real ids are set (all 0).
- **Lobby** (its own place): party pads for 1 to 8, friends only, teleport together, reconnect, VIP lounge.
- **Settings:** sound, vibration, camera, Low Performance mode.

---

## What is finished and what isn't

**Done:** core melting, progression, lobby and parties, pets as a system, vehicles, events, monetization framework, all five zones, all weapons.

**In progress (milestone 8b, the big overhaul of map and melting):**
- **Pets as real animals:** the dire wolf, arctic fox, snow leopard (it replaced the sabertooth), mammoth, snow owl, gecko (it replaced the seal pup) and penguin are done: all seven.
- **The Pets menu and egg hatch** don't show the new animals yet.
- **Vehicles, hazards and events** still have to be adapted to the new zones.
- **The glacier's finale** (I5d) isn't built.

**Not tested properly yet:**
- a full play from a fresh save to the end, and whether the prices feel right
- several real players together
- phones other than one Galaxy S24 Ultra, and most of the newer weapons and pets on any phone
- the server under a full load (8 players with 8 pets each)

**After that:** a private test, then launch. See [ROADMAP.md](ROADMAP.md) for all milestones and later ideas (more zones, trading, a Christmas event).

### Latest changes
| Version | What |
|---|---|
| 0.8.126 | The opening: no jerk after waking, a faster wave without ice, a better looking ship, cutscenes in the debug menu |
| 0.8.127 | The opening: shorter before the wave, new sea, wind and wave sounds, shaking in the fog, a new last shot |
| 0.8.128 | The opening: real rumble and tsunami sounds, no song, a smooth wave, your hand held up against it |
| 0.8.139 | The cutscene camera moves like a person's head |
| 0.8.140 | Story scene C3: between the two giants, and the choice |
| 0.8.141 | C3 in 11 seconds; the pale shape shows while you melt; no frozen penguins in Zone 1 |
| 0.8.143 | C4, second version: the axe frozen between the giants, the other giant freezes over and is shattered, natural walking; Zone 1's cliffs as before |
| 0.8.142 | C4: the giant you free talks to you, gives you the Ember Axe and breaks the wall |
| 0.8.138 | The next zone loads while you watch a scene, join or see a finale; the wreck lies far out; Pip's mouth is solid |
| 0.8.137 | The Kettle lies broken in two and smoking off the shore; every cutscene loads behind black first; you move Pip off in one sweep |
| 0.8.136 | C2: the raised hand sinks sooner, a quicker turn to the radio; "Pick up" hangs over Pip |
| 0.8.135 | Pip on your shoulder: pick him up after C2, a button puts him down; a slower radio part; he is matte |
| 0.8.134 | Pip alive: a skeleton, drawn cartoon eyes with 15 expressions; he runs for the radio while you reach; the title goes over into the game without a fade |
| 0.8.133 | Washed Ashore in the owner's order, with Pip: he pecks you awake and pushes you the radio; the light of Zone 1, no violet flicker |
| 0.8.132 | Washed Ashore: waking on the beach, the radio, the two giants, the violet flicker and the title |
| 0.8.131 | The opening: no grey fade, a longer black before three glimpses under water, Juno's warning just before the blow |
| 0.8.130 | The opening: a tsunami that only gets faster, a massive thud on the cut, wilder glimpses under water |
| 0.8.129 | The opening: a rumble small speakers can play, a thick breaking crest that lands on you, glimpses under water |
| 0.8.125 | The opening again: a bigger ship, all at its front, an ice cube, a grey sky, and a wave that looms out of the fog |
| 0.8.124 | The opening is played in first person: wake on the Kettle, walk the deck, melt the ice sample, then the fog and the wave |
| 0.8.123 | The opening scene: a flash-forward, the icebreaker Kettle with Captain Juno, and the freezing tsunami |
| 0.8.122 | Player for the story scenes: camera, subtitles with voice blips, item cards, hold to skip (test scene only) |
| 0.8.121 | Story groundwork: all scenes as data and the service that starts them (nothing visible yet) |
| 0.8.120 | Zone 2's town: a winding main road, taller houses, a town wall with a hole broken through it |
| 0.8.119 | Zone 2 is a small town: eight streets, two squares, 29 buildings, many more things to break |
| 0.8.118 | One Golden form per pet as the last rarity, with an aura; merging climbs a rarity at a time |
| 0.8.117 | Round tunnels sized to the weapon or pet; the axe bores both ways; the penguin slides through ice and to you |
| 0.8.116 | Penguin: six looks, slides on its belly, four ways to hit the ice |
| 0.8.115 | Gecko instead of the seal pup: six looks, climbs up the ice |
| 0.8.114 | Snow owl: natural flying, pure white Mythic; bigger owls and mammoths |
| 0.8.113 | Snow owl: flies, folds its wings, six looks |
| 0.8.112 | Baby mammoth: shaggy coat, moving trunk, six looks |
| 0.8.111 | Wolf, fox and leopard have one smooth skin, no visible joints |
| 0.8.110 | The sabertooth became a snow leopard, six looks |
| 0.8.109 | Baby sabertooth: six looks, the Mythic with aurora stripes and a mane |
| 0.8.108 | Legendary and Mythic foxes can hatch from the Forest Egg, very rarely |
| 0.8.107 | Mythic nine-tailed fox and three-tailed Legendary fox, with flowing tails |
| 0.8.106 | Orange and white foxes of their own shape; pets come back at a calm trot |
| 0.8.105 | Pets roam on their own when there is no ice to melt |
| 0.8.104 | Dire wolf rebuilt, clear rarity steps for all pets, new movement |
| 0.8.102 | Arctic fox: five looks, golden, pounces on the ice |
| 0.8.101 | Pets find and melt ice on their own |
| 0.8.100 | Dire wolf: the first pet that is a real animal |
| 0.8.96 to 0.8.99 | Sunfall Staff, stars that merge, a no-cooldown switch for testing |
| 0.8.94 to 0.8.95 | Storm Ring, and the weapon bar at the bottom of the screen |
| 0.8.88 to 0.8.93 | Heavy weapons, own sounds, reloads, crosshairs, marks, vibration |

The full list is in [CHANGELOG.md](CHANGELOG.md).

---

## How the code is built

```
src/shared/          used by both places
  Config/            all numbers and settings: look here first
  Util/              small helpers
  Simulation/        movement that runs on server and client (speed, climbing, geyser)
src/game/server/     the Game place: Main starts every service in Services/
src/game/client/     the Game place: Main starts every controller in Controllers/
src/lobby/           the Lobby place
docs/balance/        Python scripts the prices were worked out with
```

- A **service** runs on the server and owns one subject. A **controller** runs on the player's device and shows it. Each file starts with a comment that explains what it does: read that first.
- Files ending in `.server.luau` are Scripts, `.client.luau` LocalScripts, and plain `.luau` ModuleScripts.
- Every file starts with `--!strict`.
- Remotes are made in code (`Remotes.Event("Name")`), not by hand. Each handler checks what it receives.

### Where to look

| You want to change | Look at |
|---|---|
| ice health, zones, sky | `ZoneConfig`, `MeltConfig`, `ZoneLookConfig` |
| weapons | `ToolConfig` (numbers), `WeaponLookConfig` and `WeaponMoves` (looks) |
| prices and selling | `EconomyConfig`, `UpgradeConfig`, `ShardConfig` |
| pets | `PetConfig` (strength), `PetLookConfig` (looks, movement), `EggOdds` |
| events | `EventConfig`, `Services/Events/` |
| vehicles, hazards | `VehicleConfig`, `HazardConfig` |
| screens and buttons | `UiStyleConfig`, `HudLayout`, `UiSkin` |
| what a save holds | `DataConfig` |

### How melting works
Each zone's ice is a `MeltField` ([MeltField.luau](../src/game/server/MeltField.luau)): a grid of small cells, each with its own health. The server **builds it when the game starts**, so in Studio you see only bare land until you press Play.

1. The client says where it aims. The server checks range, cooldown and weapon.
2. `IceService` takes health from the cells there. Ice that hangs loose falls down.
3. Broken ice pays shards, moves the zone's percentage, and can drop an egg.
4. At the end, `FinaleService` cleans up the leftovers and opens the next zone.

### What lives only in the place file
- `ReplicatedStorage`: `WeaponModels`, `PetModels`, `Beasts`, `IceRocks`, `IceShards`, `FarMountain`
- `ServerStorage`: `CastleKit`, `VillageKit`, `VillageKitWood`, `GlacierKit`, `MapTemplates`, `PineTemplates`. The code copies these when it builds the zones, so **don't rename or delete them**.
- `ServerStorage`: folders called `Old…` or `…Backup` are earlier versions kept to be safe.
- `Workspace.Scenery`, and the custom ice and snow materials in `MaterialService`

---

## Useful hooks for a new mode
These are on the server, and let you react without changing the existing code:

| To know when | Use |
|---|---|
| ice in a zone melted, and how much | `IceService.OnFieldMelted(function(player, melt) … end)`: `melt.ZoneId`, `melt.Position`, `melt.Share` |
| a piece's worth of ice broke | `IceService.OnBlockBroken(function(player, block) … end)` |
| a zone is completely melted | `IceService.OnZoneMelted(function(zoneId) … end)` |
| a player's save has loaded | `DataService.OnPlayerReady(function(player, data) … end)` |

| To do this | Use |
|---|---|
| melt ice yourself | `IceService.DamageField(player, zoneId, point, brush, damage)` |
| ask how much of a zone is gone | `ZoneService.GetField(zoneId):GetMelted()` |
| freeze a zone again | `ZoneService.Reset(zoneId)` |
| give money | `CurrencyService` (the only place Meltwater changes) |
| give a pet | `PetService.Grant(player, speciesId, rarity, golden)` (golden: always its one golden form) |
| add an event | a new file in `Services/Events/`; copy an existing one such as `SupplyDrop.luau` |
| save something new | add a field with a default to `DataConfig.Template`; old saves get it by themselves |
| add your own test buttons | `DebugService` (server) and `DebugController` (the panel) |

Mode ideas that fit what is already there: two teams racing to melt the same zone, a timed run with a leaderboard, survival where the ice grows back, or a pets-only mode.

---

## Traps we already fell into
- **Stop and start the playtest after changing code.** A running test keeps the old code.
- **Movement runs under Server Authority** (`Workspace.AuthorityMode`). Changing `Humanoid.WalkSpeed` by hand won't work well: use the `MoveSpeed` attribute (`MovementService`, `MoveSpeedSimulation`).
- **Parts of the map load late** (streaming is on). In client code use `WaitForChild`, never assume something is there.
- **See-through ice draws over other see-through things**, so glass or smoke behind it can disappear.
- **Bright neon and pure white glare** in the daylight zones. Navy blue turns violet in this light.
- **Many small parts are slow on phones.** Join them into one mesh or union, and make effects on the client only.
- **Some names in the code are old:** the Star Heart is `SolarLens`, the Storm Ring is `StormCoil`. Don't rename them, since saves use these ids.
- **Free models can carry scripts.** Delete every script inside one before you use it, and add the maker to the credits.
