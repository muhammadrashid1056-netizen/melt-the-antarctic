# Milestone 7 playtest guide (events)

Written for someone new to Roblox Studio. Do the parts in order. Tell Claude what you saw for each line
(pass, fail, or "looked odd") and it will fix things and tick the task in NOW.md.

## 0. Setup (once)
1. Open the **Game** place in Studio (placeId 102475549987287, the one on port 34872).
2. Make sure Rojo is connected: Plugins tab, Rojo, it should say **Connected** (it has been syncing code all along).
   If you changed nothing and Studio is already open, it is connected.
3. Click **Play** (Home tab, the green triangle; keyboard F5). You spawn in the game. **Stop** is the red square (Shift+F5).
4. You will see a red **Debug** button at the bottom-right. Click it to open the Debug panel. It exists only in Studio.

Controls: WASD to walk, hold the mouse button on ice to melt, the camera turns with the right mouse button.

## 1. Solo tests (one player)
For each event: click **Zone N** if it says so, then the event button. Watch the right-side event panel (name, goal,
countdown), the banner text at the top, and a marker over the target. Click **Cancel event** between tests, and use
**Melt power x10** first so melting is quick.

| # | Button(s) | What to do | Pass if |
|---|---|---|---|
| 1 | Zone 1, **Golden Glacier** | Melt the big gold block beside the field | Panel shows a countdown, block shrinks, you get a Meltwater banner |
| 2 | **Supply drop** | Break the falling crate | A prize message (boost / egg / shards) |
| 3 | **Fill backpack**, **Penguin thief** | Chase the penguin that runs round the field and touch it | You get your shards back plus a bonus; if you stand still it returns them when the timer ends |
| 4 | **Blizzard** | Look around, walk to an orange beacon | White-out look and snow; near a beacon shard yield doubles; beacons vanish at the end |
| 5 | **Aurora Night** | Look up, break a glowing crystal | Night sky with green ribbons, crystal gives shards |
| 6 | Zone 3, **Fall through ice** | Do nothing, then melt the shell | You are stuck inside an ice shell; melting frees you and you can walk again |
| 7 | Zone 1, **Leave 1 block**, melt it | Melt the last block | "Fully melted" banner, then a **Yeti** event (cage) or a **creature** event |
| 8 | Zone 1 again after **Refreeze this zone** | Repeat step 7 | The other of the two zone events (they alternate) |
| 9 | Zone 2, **Creature thaw** | Walk into a wolf | You slow down for a few seconds, no damage; melting a wolf makes it run off |
| 10 | Zone 4, **Yeti abduction** and **Creature thaw** | Same as above | Both work in Zone 4 |

Also try: start an event, wait for the full timer without doing anything, and check it ends cleanly (no leftover blocks).

When finished click **RESET SAVE** (this puts your test save back to Zone 1, 0 Meltwater, empty backpack).

## 2. Two-player tests (Yeti rescue and lake rescue)
1. Stop the game. Open the **Test** tab, find **Clients and Servers**, set the number of players to **2**, press **Start**.
   Studio opens a server and two player windows.
2. In **both** windows click Debug then **Zone 3** (the lake) so both are in the same zone.
3. **Lake rescue:** in window 1 click **Fall through ice (Z3)**. One of the two players is picked at random. The *other*
   window melts the shell. Pass if the freed player can walk, the rescuer gets a "Rescue bonus" message.
4. **Yeti rescue:** both windows click **Zone 1**. In window 1 click **Melt power x10** and melt some blocks (you must
   break more blocks than player 2 so you are the top melter). Then click **Leave 1 block** and melt it in window 1.
   If the Yeti is picked, the top melter is caged; window 2 melts the cage open. Pass if the caged player is held
   still, the cage opens, both get a boost and the freed player has a gold crown. If the creature thaw comes up instead,
   click **Refreeze this zone** and repeat so you see the Yeti too.
5. **Creature thaw with two players:** pass if both players' damage is paid (each gets a Meltwater message).

## 3. Phone check
1. Stop the game. In the **Test** tab choose **Device** (or the little phone icon above the viewport) and pick a phone,
   for example *iPhone*. Click Play.
2. Start an event (Debug button still works by touch). Pass if the event panel does not cover the top banners, the
   marker is readable, and the Debug panel fits on screen.
3. Turn the device back to **None** afterwards.

## 4. After testing
Tell Claude the result for each numbered line (and anything that looked wrong). Anything that fails gets fixed, and
the milestone 7 playtest task is ticked once the list passes.
