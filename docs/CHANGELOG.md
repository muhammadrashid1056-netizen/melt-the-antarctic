# Changelog

The latest changes, newest first. Every session that changes the game or the plan adds a line here. Version numbers follow `0.MILESTONE.PATCH` until launch.

Types: **Added** · **Changed** · **Fixed** · **Removed** · **Design** (plan changes, no code)

---

## 0.8.143 · 2027-01-01 · Milestone 8c: C4, second version
- **Added:** the Ember Axe stands frozen in a crystal between the two giants from the start: what they froze fighting over. In C4 the giant stamps its foot, the ice falls off, and you walk up and take it.
- **Changed:** in C4 you look over at the other giant as frost and crystals creep up it; about two seconds later yours runs right through it and it bursts into ice. Its ice is gone then and pays nothing.
- **Changed:** the giant you freed walks back in a bow, shakes off the frost, tries its legs and strolls nearer while it talks. Then it runs round past you and straight through the wall.
- **Changed:** the side cliffs of Zone 1 are back to broad snow, grey-blue rock and a few whole frozen falls; the gate wall is paler. Same shapes as before.
- **Fixed:** the bear's paws hovered above the snow.

## 0.8.142 · 2027-01-01 · Milestone 8c: C4, "The Ember Axe"
- **Added:** scene C4 for both giants. The one you free bursts out of its ice, talks to you, and you take the Ember Axe out of a lump of its ice; then it breaks the wall, and you play on with the axe in your hand. 34 s with Borrin, 38 s with Ysolde, all through your own eyes.
- **Changed:** the giant's finale waits while it talks, and goes on at once when everyone has skipped. Its old camera flight only plays when nobody needs the scene.
- **Design:** the pale-blue flash in the giant's eye, and Pip stepping back at it, are cut from C4 by the owner.

## 0.8.141 · 2027-01-01 · Milestone 8c: a short C3, no frozen penguins
- **Changed:** C3 "Two Giants" takes 11 seconds: you walk in between the giants, Juno hears their hearts, and the choice is yours. The giants no longer speak and their ice no longer cracks in it.
- **Added:** half way to Zone 1's checkpoint (45%) something pale drifts once through the ice you look at while you melt; Pip honks quietly and looks there.
- **Removed:** the frozen penguins of Zone 1, their march to the sea, and the tutorial step to free one. New players find their first egg after melting 40 blocks.

## 0.8.140 · 2027-01-01 · Milestone 8c: C3, "Two Giants"
- **Added:** scene C3. As you come near the giants you walk in between them, without a cut; Juno hears their hearts; a crack runs over the mammoth's ice and Borrin speaks, one over the bear's and Ysolde does; you kneel down to Pip, who has seen something pale in the ice; then the choice is yours.
- **Added:** at least 12 seconds of play between a scene and one that starts at a place.
- **Changed:** a long text on the screen in a scene is smaller and stands lower, clear of the picture.

## 0.8.139 · 2027-01-01 · Milestone 8c: the camera moves like a person's head
- **Changed:** in every cutscene the camera follows with some weight, goes a touch too far and settles, leans into turns, breathes, and is never quite still (`HeadMotion`, `HeadMotionConfig`). Exactly on the spot when it becomes the player's.
- **Changed:** C1 and C2: you wake, sit up and stand in two pushes, leaning to the side you push from; your head turns to the giants before your body does; you look at the wreck for a while instead of sweeping past it.
- **Fixed:** the view jerked within one frame at each of Pip's pecks.

## 0.8.138 · 2027-01-01 · Milestone 8c: loading ahead, and the wreck far out
- **Added:** whenever the player is busy anyway (joining, a cutscene, a zone's finale, a Refreeze), the game loads the next place: the zone they are in and the one after it.
- **Changed:** cutscenes don't wait in black for two seconds any more; they start as soon as their things are there, which they normally are.
- **Changed:** the broken Kettle lies about twice as far out, and in C2 you first see it as you get up with the radio.
- **Fixed:** you could look through Pip's open mouth and out of his back.

## 0.8.137 · 2027-01-01 · Milestone 8c: the wreck, and loading before every scene
- **Added:** what is left of the Kettle off the shore of Zone 1: broken in two, both torn ends up, smoke from the funnel and the break, a faint glow inside, crates and a drum afloat. It replaces the sailing ship (14 parts instead of 252).
- **Added:** every cutscene starts from black and only once it is loaded (`CutscenePlayer`, `StoryConfig.Load...`): places streamed in, things loaded, every view looked at behind the black; 2 to 7 seconds, "Loading..." after 2.5.
- **Changed:** in C2 your hand moves Pip off your chest in one sweep; he braces, hops off, and your eyes follow him.
- **Removed:** the hidden little picture of Pip that kept his colours loaded; the loading does that now.

## 0.8.136 · 2027-01-01 · Milestone 8c: C2 timing, Pip's prompt
- **Changed:** in C2 your raised hand sinks as soon as Pip has jumped back (1.4 s sooner), and you turn to the radio 1.5 s sooner and faster.
- **Changed:** "Pick up" hangs over Pip's head instead of on him, and he is put down a little further ahead, clear of the weapon bar.

## 0.8.135 · 2027-01-01 · Milestone 8c: Pip on your shoulder
- **Added:** once you have seen C2, Pip is your companion (`PipService`, `PipController`, `PipConfig.Companion`). Pick him up (E) and he hops on your left shoulder. You don't see him there in first person; others do, and you in third person. The red button (P, D-pad down) puts him down before you, or calls him back. Saved as `Story.PipRides`.
- **Changed:** Pip waits for you at the end of C2; he no longer runs off behind the rock.
- **Changed:** the radio part of C2 is slower: you listen, turn your head a little, then all the way, reach out slowly and strain twice; taking the radio and rolling back is slower too.
- **Changed:** Pip is matte instead of shiny, and the dark lines on his white parts are gone (new import).

## 0.8.134 · 2027-01-01 · Milestone 8c: Pip alive
- **Changed:** Pip has a skeleton (49 bones, `tools/pip/rig_pip.py`) and is animated by code (`PipRig`, `PipConfig`): beak and tongue, feet, flippers, head, tail and tuft. His eyes are flat drawings, one for each expression (`PipConfig.Faces`, 15 of them), with blush, tears, sweat and an anger mark; no eyelids.
- **Changed:** in C2 he hops on your chest and pecks you face to face, runs to the radio while you still reach for it, and is livelier in every shot.
- **Changed:** nothing gets dark at the end of C2: the title stands over the giants and the game goes on from that picture. Pip runs on and is taken away behind a rock, out of sight.
- **Fixed:** your arm no longer goes into the snow as you reach for the radio and take it.

## 0.8.133 · 2027-01-01 · Milestone 8c: Washed Ashore, the owner's order, and Pip
- **Added:** Pip, a small penguin in a red scarf (free model "Cute Pinguin", see `CREDITS.md`; `ReplicatedStorage.KettleStage.Pip`). He pecks you awake, waddles round your head, pushes the radio to you, sits with you by the sea, and runs ahead to the giants. He is moved by code (`AshoreConfig.Pip`).
- **Changed:** C2 begins on your back, looking at the sky. You shield yourself from Pip with a hand, hear the radio, look to your side and reach for it, too far; Pip pushes it over, and you answer on your back. While Juno talks you slowly sit up and stand; her last line, over the sea, ends before you turn to the giants.
- **Removed:** the violet flicker of the sky, for now, and the grey light: C2 has the sky and light of Zone 1 from its first frame to its last.
- **Fixed:** a line with `Lasts` also makes its shot shorter, so no gap is left after it (`StoryConfig.GetLineSeconds`).

## 0.8.132 · 2027-01-01 · Milestone 8c: Washed Ashore (C2, first version)
- **Added:** scene C2, straight after the opening, all first person (`AshoreStage`, `AshoreConfig`): you wake with your cheek in the snow, find the ship's radio half buried, pick it up, hear that Juno is alive, get to your feet, turn round to the two giants in the ice while the far glacier glows once, see the sky flicker violet, and get the title card. Dialogue as written in `STORY.md`.
- **Added:** a shot can ask for something (`Ask` in `StoryConfig`): a button, also the left mouse button or A. After 6 seconds the scene goes on by itself.
- **Added:** a scene can follow another without a break (`Follow`, `FollowSeconds`): the screen stays black between C1 and C2. A scene whose last shot is `Free` ends without a cut.
- **Added:** sounds of the shore and the radio (`ShoreSwell`, `ShoreWind`, `RadioStatic`, `RadioGrip`, `VioletBreath`) and a free radio model (`CREDITS.md`).

## 0.8.131 · 2027-01-01 · Milestone 8c: the opening, eighth round of the owner's notes
- **Removed:** the grey fade when the scene takes over from you in the fog. What it hid now happens by itself: your tool goes down first, the wave is on its way behind the fog already, Juno moves into her pose, and the camera goes round the crate with the ice.
- **Changed:** two and a half seconds of black after the blow, then three glimpses under water, was four (`KettleConfig.Under`; the shot is 7.5 seconds).
- **Changed:** "...That's not fog." comes 1.5 seconds into its shot. "Recruit! Get down! Take cover!" is Juno's last line now, 3 seconds before the blow; "Hold on to something!" took its old place, as the sea breaks against the ship. Lines in `StoryConfig` can have a time of their own (`At`, `Lasts`).

## 0.8.130 · 2027-01-01 · Milestone 8c: the opening, seventh round of the owner's notes
- **Changed:** the tsunami comes in one movement over its three shots and only ever gets faster; its top no longer rushes in the last second. It reaches your eyes on the last frame before the cut (`KettleConfig.Wave` Near, Speed, Gains, Curls, Falls; `bringWave` in `KettleStage`).
- **Changed:** the blow is a massive thud of four layers on the very cut, rolling on into the black (`BlowBoom`, `BlowCrack`, `BlowBlast`, `WaveHit`). The storm holds its breath for a third of a second before it.
- **Changed:** the scene takes over from exactly where you stand and look and turns your head to the bow in one slow movement, 0.6 seconds longer, with no jump of place or lens. You are knocked down more gently.
- **Changed:** under water: four shorter glimpses (under a second each, was 1.1 to 1.5), you are thrown and spun about, and everything whirls past closer and faster (`KettleConfig.Under`). Reduced motion keeps it calm.

## 0.8.129 · 2027-01-01 · Milestone 8c: the opening, sixth round of the owner's notes
- **Changed:** another rumble in the fog (`SeaRumble`), played higher and lifted between 130 and 700 Hz, where laptops and phones are loud. Looped sounds can have a `Tone` (an equalizer) in `SoundConfig`. The wind steps back a little for it.
- **Changed:** the top of the tsunami is thick: it rolls round a lumpy, torn lip with its own layer of falling foam, and comes down on you exactly at the cut (`KettleConfig.Wave.Shapes`, `WaveSurface`).
- **Changed:** finer water on the wave: lace of foam, strands drawn upwards, darker hollows, water shed from the lip. The pictures (`WaveSkin`, `FoamSkin`, the bubble) were worked out by a small script of our own and uploaded to the owner's account; the store had none that fit.
- **Added:** about 8 seconds after the blow (shot `Under`): black with three glimpses under water, loose things from the deck tumbling about you (`KettleConfig.Under`). No snow falls there.

## 0.8.128 · 2027-01-01 · Milestone 8c: the opening, fifth round of the owner's notes
- **Removed:** the music that began in the fog. The sound "Cold Wind Howling" was a song.
- **Changed:** a loud, rolling rumble when the sea gets unstable in the fog, in tones that small speakers can play too (`SeaRumble`). The tsunami has its own sound in three layers, its weight, its water and its breaking crest, which get louder and higher as it nears.
- **Added:** all game sound goes through a limiter, so many loud sounds at once don't distort (`SoundController`).
- **Changed:** the wave is one smooth sheet of water instead of overlapping pieces, so its creases are gone: broad swells, ripples that climb it, white streaks from a ragged lip (`WaveSurface`, values in `KettleConfig.Wave`).
- **Added:** at the last moment you hold up your hand against it, in your own skin and sleeve (`KettleConfig.Shield`). The last shot is 0.4 seconds longer for it.

## 0.8.127 · 2027-01-01 · Milestone 8c: the opening, fourth round of the owner's notes
- **Changed:** less waiting before the wave. Fog to the end of the scene takes 18 seconds, was 30, and Juno goes on 4 seconds after her last line if you leave the ice, was up to 40. The haze starts earlier, so the fog still comes gradually.
- **Changed:** the sounds of the opening. New: long waves at sea, wind that howls with the fog, a sea that breaks against the hull, and a deep roar of water that grows until the wave is there. They go on without gaps (`SoundConfig` field `Loop`, `SoundController.Bed`).
- **Removed:** the two animal roars, the avalanche thump and the squealing hull from the fog.
- **Added:** the fog is felt: the view trembles and rolls, more and more, and the lanterns gutter (`KettleConfig.Storm`). Milder in the last shots; none with reduced motion.
- **Changed:** the last shot is through your eyes: you look up for the top of the wave, it knocks you on your back, and it closes over you behind Juno. Darker, with a pale strip of sky over the lip.
- **Fixed:** the foot of the wave ran through the ship. The deck stays dry until the cut to black.

## 0.8.126 · 2027-01-01 · Milestone 8c: the opening, third round of the owner's notes
- **Fixed:** the jerk when you start walking after waking up. You stood inside an invisible wall and were pushed out of it. You are now set on your feet before the scene lets go, the view slides into your own, and a key that is already held brings you up to speed in 0.7 seconds (`StoryConfig.Drift...`, `FirstSteps`, shot field `Loosen`).
- **Changed:** the wave comes twice as fast: 10 seconds from "That's not fog" to black, was 21.
- **Removed:** the ice and frost on the crest of the wave. It is dark water to the top.
- **Changed:** the Kettle is another ship, a tug with a round cabin, with worn paint, a plank deck, a wooden rail, lanterns with flickering light and lit portholes. Lamps and funnel are in `KettleConfig`.
- **Fixed:** you could climb onto Juno; now you stop beside her. Her hair no longer shows through her cap. On a phone her lines no longer run under the Melt button.
- **Added:** debug menu, "Watch a cutscene": a button for every finished scene. New ones appear by themselves once they are `Ready` in `StoryConfig`.

## 0.8.125 · 2027-01-01 · Milestone 8c: the opening, second round of the owner's notes
- **Changed:** the Kettle is 1.4 times bigger. You wake against the right rail at the front, Juno stands straight across at the left rail (21 studs away), and SAMPLE 7 is up front too.
- **Changed:** waking goes over into playing without a cut: the scene ends exactly in the player's own view.
- **Fixed:** the view swung to the left when control was handed over (locking the mouse made it jump). It is held still for a quarter of a second (`StoryConfig.HoldLookSeconds`).
- **Changed:** the sample is a cube of the game's own clear ice (`ClearIceMesh`) that melts where the flame points.
- **Changed:** a grey overcast sky without the red horizon. The fog comes in over about 35 seconds, first on the far sea, and stays for the wave, which is taller, darker and looms out of it. Also in Low Performance mode.
- **Changed:** scenes with a stage end with a hard cut on their last picture, here the blow of the wave. Before, they faded out while it was still coming.

## 0.8.124 · 2027-01-01 · Milestone 8c: the opening is played, all of it through your own eyes
- **Changed:** you wake on a cargo hatch, sit up and stand, opposite Juno at the rail. She never turns to you. Then you walk about the front of the ship while she explains the mission.
- **Added:** SAMPLE 7, a block of ice on a crate by the other rail: the first melt with the Lighter. Meanwhile Juno walks up to the bow. Without melting the story goes on after 40 seconds.
- **Changed:** fog takes the deck, Juno calls you to take cover, and the camera stands on the foredeck: the wave looms in the fog, rises and hits. Cut to black, then the beach. No more shots from outside, no capsizing, no water from below.
- **Changed:** the Kettle is another ship with an open deck and a real bow. She lies 6,000 studs out at sea (`Workspace.KettleSea`), so no land is in sight. Darker light: a stormy dawn, and a wave of dark water.
- **Added:** scenes can hand the player the camera and the tool (`Free`), wait for something (`Wait`), and take the party to a place of their own and back (`Deck`, remote `StoryStep`). `ToolController.SetLesson`: practice ice on the player's own screen, worth nothing.

## 0.8.123 · 2027-01-01 · Milestone 8c: the opening aboard the Kettle (C1, first version)
- **Added:** the opening scene, 76 seconds: a filler flash-forward in violet (the giants, a spear of light, lightning), black, then the icebreaker Kettle at dawn with Captain Juno at the rail, the fog, the freezing tsunami, the ship rolling over, and the dark water. It starts by itself for a player who hasn't seen it. All models are free ones from the store (`CREDITS.md`).
- **Added:** `KettleStage` (the set, on the player's own screen only) and `KettleConfig` (places, light, the wave). `CutscenePlayer` can play scenes with a stage of their own; if a stage fails, the scene ends instead of holding the player.
- **Added:** the screen is black from the first moment in the game until the opening starts, or until it is clear that there is none (`StorySoon`).
- **Added:** sounds: heartbeat, bow wave, surf, rumble, groaning hull, bubbles. Studio only: the workspace attribute `StoryTime` holds a scene at a second.
- **Not in yet:** walking about on deck, the SAMPLE 7 crate and Pip (their lines are kept in `StoryConfig`, marked `Later`), and waking on the beach (C2).

## 0.8.122 · 2027-01-01 · Milestone 8c: the player for the story's scenes (S0b)
- **Added:** `CutscenePlayer`: camera from marker to marker (`Workspace.StoryMarkers`), black bars, subtitles that type out with the speaker's name and colour, item cards with the weapon's picture, text on the screen, fades. Sized for monitors and phones, also upright.
- **Added:** hold to skip for 0.8 seconds: E, B on a gamepad, or the button. C1 only after 5 seconds the first time.
- **Added:** a voice blip for each word: Borrin hums, Ysolde chirps, Juno crackles, the Rime chimes, Aurelia rings (`SoundConfig`, Pro Sound Effects clips). The Rime's words in a borrowed voice are faintly violet.
- **Added:** whoever watches stands still, and their paid or won boosts last that much longer (`BoostService.Extend`).
- **Added:** a test scene with all of it: Debug panel, Story, "the test scene". It never plays by itself.
- **Changed:** the weapon pictures of the weapon bar come from `ToolPicture`, which the item cards use too.

## 0.8.121 · 2027-01-01 · Milestone 8c: the story's scenes as data, and the service that starts them (S0a)
- **Added:** `StoryConfig`: all 24 scenes of `STORY.md` with shots, lines, speakers, item cards, triggers, lengths and the Borrin and Ysolde versions. Long lines are split to at most 15 words. The boss fights and radio lines are not in it.
- **Added:** `StoryService`: starts a scene for the whole party at its trigger (joining, entering a zone, a place or marker, melted percent, first giant freed, zone finished, after another scene, by hand), one after the other. Each player finishes or skips alone; whoever never answers is waited for 12 seconds at most.
- **Added:** the save keeps the freed giant, the scenes seen and the relics (`Story` in `DataConfig`). A Refreeze starts the story again; which scenes were ever seen stays.
- **Changed:** while a scene plays no event starts (a running one is ended) and no hazard chills anyone.
- **Added:** Debug panel, section Story: where are we, test the next scene, skip.
- Nothing to see in the game yet: every scene waits for its `Ready` until it is built, and the player for them comes in S0b.

## 0.8.120 · 2027-01-01 · Milestone 8b: Zone 2's town with a winding main road, taller houses and a broken town wall
- **Changed:** one winding Main Road from the gate over the market square to the bridge, crooked lanes off it (Crooked Lane, Cliff Lane, Cut Lane, South Court, Moat Lane, Mill Lane) and Lake Street up to Zone 3. No more straight rows.
- **Changed:** every house has its own size (`Scale` in `VillageConfig.Places`), mostly 1.1 to 1.4 where all were 0.88, so they are about 15 to 55 % bigger. 18 bigger houses instead of 29.
- **Added:** a town wall on the right, 54 studs high with four round towers of 72, and a ragged hole in it with rubble, spiked barricades and ballistas. Players can walk through; two catapults stand outside. All of it breaks like the houses (kits Rampart, Bastion, Breach, Rubble, Boulder, Catapult, Ballista, Spikes in `ServerStorage.VillageKit`).
- **Changed:** Zone 2 reaches 64 studs further left (castle, hill, trench and bridge moved) and 48 further right. The other zones are where they were.
- **Changed:** the zone's HP stays 62000; the town and its wall have about 30 % of it (`VillageConfig.Tough` 2.1 to 1.1): balance later.
- **Changed:** the last shot of the giant's scene looks over the roofs at the castle (`BeastConfig.CastleFrom`); the taller houses hid it.
- **Changed:** `docs/tools/town_layout.py` finds places for the houses along the roads by itself and can draw a map.
- **Fixed:** the credits in the game now list the small things of 0.8.119 too.

## 0.8.119 · 2027-01-01 · Milestone 8b: Zone 2's village is a small town
- **Changed:** Zone 2 reaches 128 studs further to the left. The castle with its hill, trench and bridge moved there; the town fills the ground between. The other zones, the gate from Zone 1 and the gap to the lake are where they were.
- **Added:** eight streets instead of one path: Gate Street, Palace Avenue, South Lane, Well Street, Cross Street, North Lane, Lake Street, and Mill Lane and Cottage Lane on the right. A second square with a fountain before the bridge, and a small court with a well.
- **Changed:** 29 buildings instead of 13, 113 small things instead of 23. All of them break. The zone's HP stays 62000, the town now has about 15400 of it (was 5900) and the castle less: balance later.
- **Added:** eight new small things in `ServerStorage.VillageKit`: Fountain, Bench, Cart, Snowman, Logs, Sign, Pine, Fence (CREDITS.md).
- **Added:** `docs/tools/town_layout.py` works out `VillageConfig.Places` and keeps things off the streets, off each other and out of the freed giant's way.
- **Changed:** Lake Street climbs to the ice wall of Zone 3, which now has its sign.
- **Fixed:** the ground of the town and castle always counts as Zone 2 (`Area` in ZoneConfig, `ZoneConfig.IsNear`); the castle's far side was nearer to the middle of Zone 3.

## 0.8.118 · 2027-01-01 · Milestone 8b: one Golden form, the last rarity, with an aura
- **Changed:** Golden is one last rarity over Mythic with one form per animal (always the highest shape, a bit bigger: `PetLookConfig.GoldenScale`), no longer a coat that any rarity can wear. It melts at 2x the species' highest rarity (`PetConfig.GetPower`). Golden pets of a lower rarity in old saves become that form.
- **Changed:** merging climbs: 5 of the same pet and rarity make one of the next rarity, 5 of the species' highest make the Golden one (`PetConfig.GetMerged`). The Pets menu says what a merge makes and shows Golden as the rarity.
- **Changed:** new golden coats for all seven: warm gold with cream and deep gold, their markings glow. New skins baked, the golden skins of the lower rarities removed from the place.
- **Added:** an aura round every golden pet (`PetLookConfig.Aura`, `buildAura` in PetRigs): warm light, a soft shine, two fine gold ribbons that run round it, small rising motes. In Low Performance mode only the soft shine is left.
- **Changed:** the golden dire wolf has no spikes and no hard mane (`GoldenSmooth`). A glowing sun on each shoulder, flames on its hips, rings round its legs, a line of diamonds down its back.
- **Changed:** the Debug buttons go through five rarities, Golden, all of them, none.

## 0.8.117 · 2026-12-31 · Milestone 8b: clean tunnels, and the penguin slides through the ice
- **Changed:** holes are round and as wide as the weapon, projectile or pet. Cells at the edge only lose the part that lies in the hole, instead of whole 4-stud cells or nothing (`MeltField.Hit`; `MeltConfig.Swell`, `Ragged`, `SinkMost`).
- **Added:** what flies through ice bores a tunnel all along its way, even where it is too weak for that ice: axe, plasma drill, lava, comet, penguin (`core` in `IceService.StrikePath`). `MeltConfig.Bore` limits how much of that is free per player; when little is left the tunnel gets narrower. The free part pays like other melted ice.
- **Fixed:** the thrown axe breaks its way back too, in a tunnel of its own if you have moved. Its hole grows with its form. The last wall on the way out of a structure counts as well.
- **Changed:** Lighter hole 5 to 3.5 studs, Blowtorch 3.5 to 3, thrown axe 4.5 to 5.
- **Changed:** pets' holes follow their size and rarity (`PetConfig` `Hole` × `PetLookConfig.RarityScale`), from fox and gecko up to the mammoth. `MeltConfig.PetBrush` is gone.
- **Added:** the penguin slides right through the ice and out on the other side (`PetConfig.Slide`, `PetWork`, new remote `PetSlide`): the server picks the way, every client shows the same slide. Over flat ice it cuts a groove. Rock and frozen animals stop it. This replaces the slide that bounced off.
- **Added:** when you are far away the penguin comes to you on its belly, faster than other pets run, and glides to a stop.

## 0.8.116 · 2026-12-31 · Milestone 8b: the penguin, the last pet that was a ball
- **Added:** the penguin has its real look, sculpted whole. Six looks: little blue penguin, gentoo, rockhopper (yellow crest, red eyes), emperor (golden ears, short silver mantle), the emperor of them all (ruby mantle with a lit hem, long golden plumes), Golden.
- **Added:** four ways to go at the ice, never the same twice in a row (`PetLookConfig.Moves`): slap left and right, three quick pecks, a whirl with both flippers out, a run-up and a belly slide into the ice with a puff of snow. How it looks only: the damage is the same.
- **Added:** waddles with its head level, slides on its belly when it is in a hurry and glides to a stop (`Slides`, `PetLookConfig.Slide`, `posePenguin` in PetRigs). Flaps, preens, calls, shakes, lies down to rest.
- **Added:** it aims at the ice that is really left and follows it as it melts.
- **Changed:** `PetRigs.Strike` returns the time of every hit, not just one.
- **Added:** Debug button "Penguin: next look (lent)". **Tools:** `docs/tools/PetPenguin.luau`.

## 0.8.115 · 2026-12-31 · Milestone 8b: the gecko takes the seal pup's place, and climbs
- **Changed:** the seal pup is now a gecko. Its id stays `SealPup`, so saves and eggs are untouched: every seal pup becomes a gecko.
- **Added:** six looks, sculpted whole: sage, lemon leopard gecko with a fat ringed tail, day gecko (green, red marks), electric blue with an orange belly, stripes and a small crest, the jewel (pearl to emerald, a lit sail, a frill, a tail like a leaf), Golden.
- **Added:** crawling (`Crawls`, `poseGecko` in PetRigs): feet hold on while the spine winds and the wave runs on through the tail. Rears up and slaps the ice, licks its eye, does push-ups, waves its tail, lies flat to rest.
- **Added:** it climbs up the ice it melts where the wall is high and even enough (`PetLookConfig.Climb`, `wallAhead` in PetsWorldController), follows it as it melts and comes down.
- **Added:** Debug button "Gecko: next look (lent)". **Tools:** `docs/tools/PetGecko.luau`.

## 0.8.114 · 2026-12-31 · Milestone 8b: the snow owl flies naturally, white Mythic, bigger owls and mammoths
- **Changed:** the Mythic snow owl is pure white with fine dark dashes and blue eyes, its feathers turning to ice blue with a line of light along each, threads of light on its wings and a faint trail (after the owner's two pictures).
- **Changed:** flying reworked. The beat runs along the wing as a wave, the wing draws in at the wrist on the way up, every flight feather bends (bones `VL1`-`VR9`). It beats a few times and glides, leans into its turns, comes down on the way to its spot, flares and lands. All of it follows soft springs (`follow` in PetRigs), and it has momentum (`FlyMomentum`, `FlySwing`, `FlyBrake` in `PetLookConfig.Walk`).
- **Changed:** softer down on all owls, no neck gap, thicker legs. Owls 40% bigger (0.8 to 1.12), mammoths 13% (0.95 to 1.07).
- **Added:** a pet that flies stays lower where there is something over it (not checked in the cavern yet).

## 0.8.113 · 2026-12-31 · Milestone 8b: the snow owl, the first pet that flies
- **Added:** the snow owl has its real look instead of the ball, sculpted whole with layered feathers. Six looks: oat, snow white with black bars, petrol with ear tufts, dawn (white to rose, three plumes), the southern lights (dark, wings and long plumes shine from green to pink), Golden.
- **Added:** flying (`Flies`, `PetLookConfig.Wing`, `poseBird` in PetRigs): beats its wings, glides when it is fast, hovers at the ice and strikes with its claws, lands to rest and folds its wings feather by feather. Turns its head far round, stretches its wings, shakes.
- **Added:** Debug button "Snow owl: next look (lent)".
- **Fixed:** joints of a pet can come from the skin's bones: a model can't keep as many attributes as the owl needs, and lost those of one wing.
- **Tools:** `docs/tools/PetOwl.luau`; the baker can blend one feather over several bones (`Pull`).

## 0.8.112 · 2026-12-31 · Milestone 8b: the baby mammoth
- **Added:** the mammoth has its real look instead of the ball: sculpted whole (body, head, trunk, tusks in one skin) on the proportions of the chosen store model, with hanging locks of fur. Six looks: dusty calf, cocoa, dark with straw-coloured fur ends and big tusks, the old one of the forest (moss, rings of light in its tusks), the hearth (fire along its spine, four tusks, embers), Golden.
- **Added:** a trunk with six joints: swings, feels over the ground, goes up when it trumpets or rears. A heavy animal trots faster instead of galloping (`Gallop`), and nods less (`Nod`).
- **Added:** Debug button "Baby mammoth: next look (lent)".
- **Tools:** `docs/tools/PetMammoth.luau`; `Baker.Store` stores a skin and puts it into the model.

## 0.8.111 · 2026-12-31 · Milestone 8b: pets with one smooth skin (on the owner's request)
- **Changed:** the wolf, fox and snow leopard have one sculpted body each, from neck to tail tip, that bends with the skeleton: no gaps, steps or creases at the neck, shoulders and hips. Colours melt into each other (darker back, light belly, socks, tail tip). Heads, ears and paws are the same as before. 27 skins (one per look, own meshes in the owner's account); how: `docs/tools/README.md`.
- **Changed:** soft tails instead of the faceted blocks (wolf; fox up to Epic); flat patterns instead of raised spots; clean Plaster instead of stained Concrete.
- **Changed:** Legendary snow leopard: one pearl white from head to hips. The head model has a tan tint of its own, now cancelled out.
- **Removed:** the ice on the wolf's and fox's tails, small fur tufts at elbows and thighs.
- **Fixed:** one paw pad of the leopard hung on the wrong foot.

## 0.8.110 · 2026-12-31 · Milestone 8b: the big cat is a snow leopard (on the owner's request, after their pictures)
- **Changed:** the baby sabertooth became the snow leopard (the id `BabySabertooth` stays, for saves and eggs): mouth closed, long thick ringed tail. Common dusty with freckles; Rare ivory with dark rosettes; Epic ice blue and black with burning blue eyes and small sparks; Legendary blue to white with glowing rings and spirals, a tail that turns lilac; Mythic sapphire with glowing spots and ribbons of light; Golden. The sabertooth is kept: `docs/parked/sabertooth_looks.md` and `ServerStorage.OldPetModels.BabySabertooth_1`.
- **Added:** Debug button "Snow leopard: next look (lent)".
- **Added:** ribbons of light (`Wisps`), sparks (paint `Bolt`), a curl per species for long tails (`Tails.Curl`), tail pieces of more than one part.

## 0.8.109 · 2026-12-31 · Milestone 8b: the baby sabertooth (on the owner's request)
- **Locked:** the five rarity levels plus Golden, and their sizes, for every animal (`PetLookConfig`). Which levels eggs give is balancing and comes later.
- **Added:** the baby sabertooth is a real animal (`ReplicatedStorage.PetModels.BabySabertooth`, from the free model 9180834316 by ZillasouR, its scripts and decals removed, made shorter with a bigger head and paws). Common oat; Rare tan with brown stripes and a few crystals; Epic gold with black stripes and a collar of ice; Legendary white tiger with ice fangs and a short mane; Mythic dark, with glowing aurora stripes, long ice fangs, a great layered mane and a flowing tail; Golden.
- **Added:** glowing marks (`MarksGlow`), a mist and light colour per look (`Glow`), a mane in three parts that moves with the neck.

## 0.8.108 · 2026-12-31 · Milestone 8b: the two fox spirits in the Forest Egg (on the owner's request)
- **Changed:** the Forest Egg can hatch a Legendary fox (2%, three tails) and a Mythic fox (0.5%, nine tails). The Rare fox goes from 40% to 37.5%; the rest stays. The Premium egg is unchanged.

## 0.8.107 · 2026-12-31 · Milestone 8b: the nine-tailed fox (on the owner's request, after two pictures)
- **Changed:** the Mythic fox is a nine-tailed fox: pearl white, deep red markings, nine long tails that turn blue towards curled tips. The Legendary fox has three tails, white to orange, and orange-red markings. A Golden fox has the tails of its rarity, in gold. Neither has the ice on back, ruff and tail any more.
- **Added:** `Look.Tails` in `PetLookConfig` (count, fan, length, width, colours). Each tail is a chain of ten soft pieces (`Plume1` to `Plume10` in the model); `PetRigs` runs a wave through each, spreads the fan at rest and closes it at a run, and keeps the tails above the ground.
- **Note:** pieces cut out of a mesh turn into boxes in play, so tails and markings are made of plain parts only.

## 0.8.106 · 2026-12-31 · Milestone 8b: orange foxes, calmer pets (on the owner's request)
- **Changed:** the Arctic Fox no longer looks like a small wolf: bigger ears, white mask and chest, dark socks, a tail as big as its body (`ReplicatedStorage.PetModels.ArcticFox`). Looks: Common sand, Rare apricot, Epic bright orange, Legendary snow white with an orange back, Mythic night coat with three orange tails and icy tips, Golden. Ice grows on the tail from Rare on.
- **Changed:** pets come back at a trot when you go too far: about 9 studs per second, a bit slower than you while you run, faster only from 60 studs on (`PetLookConfig.Walk` MinTop, TopFactor, HurryFrom, Hurry).

## 0.8.105 · 2026-12-31 · Milestone 8b: pets with a life of their own (on the owner's request)
- **Fixed:** pets shivered for a few seconds after running or when sitting down (breathing and wagging jumped whenever their pace changed; they run on smoothly now).
- **Fixed:** when a pet shakes, the shake runs from the head to the tail and the paws stay put. Legs also turn to the side at the hip, so they no longer move stiffly with the chest.
- **Changed:** pets no longer keep a place beside you or in front of your camera. With no ice to melt they roam within about 26 studs, rest, sit, look at you or visit each other, and come running only when you are 34 to 46 studs away (`PetLookConfig.Roam`, `PetsWorldController`). The ball pets do the same and hop on the ground instead of floating.
- **Fixed (calculation only):** `docs/balance/weapons.py` counted both giants of Zone 1; one is enough. Solo, about 75 to 95 minutes for all zones.

## 0.8.104 · 2026-12-31 · Milestone 8b: better wolves, clear rarity steps (on the owner's request)
- **Changed:** the Dire Wolf is rebuilt from its own parts: broad chest, thick neck, bigger head and paws, stronger legs, dark saddle, slanted brows, fur tufts. About a fifth bigger (Common 8 %, Mythic a third). The old models are in `ServerStorage.OldPetModels`.
- **Changed:** every pet type climbs the same ladder (`PetLookConfig.RarityScale`, `Looks`): each rarity is clearly bigger, with its own coat and more ice. Common none, Rare a few crystals, Epic a mane, Legendary long ice, horns, glowing eyes and a little mist, Mythic ice from head to tail, mist and light. Ball pets take the same sizes. The Legendary fox is steel-blue.
- **Changed:** new movement in `PetRigs`: each paw stands still on the ground while the body goes over it; walk, trot and gallop, leaning into turns, a tail that follows. Pets rear up and slam both front paws on the ice (`PetLookConfig.Strike`, `Gait`); foxes still pounce. Stronger pets leave more strokes.
- **Added:** wolves howl, shake and sniff when they have nothing to do; foxes shake and sniff.

## 0.8.103 · 2026-12-28 · Docs for sharing a copy (on the owner's request)
- **Added:** `START_HERE.md` (setting up a copy and starting a new mode) and `docs/GAME_OVERVIEW.md` (the game, its state, the code, hooks for a new mode).
- **Changed:** README, ROADMAP (five zones, what is left of 8b) and the status in NOW are up to date. No game code changed.

## 0.8.102 · 2026-12-28 · Milestone 8b: the arctic fox (on the owner's request)
- **Added:** the Arctic Fox is an animal: the wolf's parts reshaped (slim body, short thin legs, pointed face with cheek fur, big ears, a tail a third fuller), kept in the place as `ReplicatedStorage.PetModels.ArcticFox`. Its ice sits on the tail. Looks by rarity: grey-blue summer coat; white with a few tail crystals; full crystal tail and ruff; a small ice crown and blue eyes; night teal with glowing eyes, ice on the back and cold mist; golden with dark legs.
- **Added:** foxes pounce on the ice: crouch, leap, dive nose first (`PetLookConfig` `Pounce`). Each species now has its own way of sitting and carrying its tail.
- **Added:** Debug button "Arctic fox: next look (lent)".

## 0.8.101 · 2026-12-28 · Milestone 8b: pets work on their own (on the owner's request)
- **Changed:** equipped pets no longer melt only what is next to you. Each goes to its own spot of ice within 70 studs, strikes every 1.1 seconds until it is gone, and takes the next, wherever you walk or look. Farther than 110 studs they come back; with no ice about they stay with you. HP per second is unchanged (`PetConfig.Work`, new `PetWork` on the server).
- **Changed:** pets with a model run round what is in their way (`PetsWorldController`). The ball pets fly to their ice too.
- **Changed:** the Debug button "Dire wolf: next look (lent)" now lends wolves that really melt. They are in no save.

## 0.8.100 · 2026-12-28 · Milestone 8b: the first real pet, the dire wolf (on the owner's request)
- **Added:** the Dire Wolf Pup is an animal instead of a ball: a free model by iiWxlfieCxteii with 27 joints and our own ice crystals (`ReplicatedStorage.PetModels.DireWolfPup`, kept in the place). Five looks by rarity (plain coat; a few crystals; a full mane of ice; ice horns and frosted legs; dark coat, glowing eyes, crystals on the hips and cold mist), and a golden one with amber crystals (`PetLookConfig`).
- **Added:** `PetRigs` (client): walk, run, breathing, looking round, ear flicks, tail, panting after a run, sitting after 7 seconds of rest. All worked out from the pet's speed; no animation files.
- **Changed:** pets with a model run on the ground beside their owner, turn, stop and start softly, and pick a free place where ice or a wall is in the way (`PetsWorldController`, `PetLookConfig.Walk`). The other species are still balls.
- **Changed:** a wolf turns to the ice it melts, swipes with a paw and leaves three thin warm strokes, instead of the orange line.
- **Added:** Debug button "Dire wolf: next look (lent)": every rarity, golden, all together, then none. Doesn't touch the save. Studio only.

## 0.8.99 · 2026-12-28 · Milestone 8b: smoother stomp and rise, no-cooldown switch (on the owner's request)
- **Removed:** the impact frame of the Sunfall Staff's stomp. The landing keeps its own.
- **Changed:** the stomp shakes and kicks the view less and is over before the camera leaves; the staff sinks out of the picture first.
- **Changed:** the camera's rise is one even movement of 1.45 seconds (was 0.92), without the sink, the twist and the wide lens. It swings back a little so that you see yourself, and your character fades in (`SunfallConfig.Sky.Even`, `PullBack`, `Stretch`).
- **Added:** Debug button "Weapons: no cooldown (again: off)": weapons, throws and Thermite wait 0.3 seconds at most, and nothing overheats. Studio only (`Util/ToolWait`).

## 0.8.98 · 2026-12-28 · Milestone 8b: Sunfall Staff, new star, soft movements, party stars (on the owner's request)
- **Changed:** the falling star is a new model: a dark, sharp 20-pointed star with a gold and a pale one burning inside it that turn the other way, long thin rays and circling shards. More of it with each look. Free meshes by snow87534 (`WeaponModels.StarGreat`, `StarSmall`; see CREDITS).
- **Changed:** everything starts and ends softly: the staff is raised, drops faster and faster, bounces a little and settles (`WeaponMoves` keys can `Fall`); the camera's rise (0.92 seconds) and way back (0.85); the drawn star, spikes, strands, words and circle.
- **Added:** seen from above, the view tilts up to the star and follows it down (`SunfallConfig.Sky.Follow`).
- **Added:** party stars: a star called down near one that still falls flies into it, and they land as one: 20 % wider for each star that joins (at most 40 %), and everyone in it does 25 % more damage (`SunfallConfig.Party`, `ShotService`, remote `StarsMerged`). While you aim near a friend's star, the hint tells you.
- **Added:** Debug button "Sunfall: a second star joins yours", to see it alone.

## 0.8.97 · 2026-12-28 · Milestone 8b: Sunfall Staff, second version (on the owner's request)
- **Changed:** the stomp: light runs out of the ground into the raised staff, then an eight-pointed star is drawn on the ground round it, and spikes of ground shoot up in three rings (`SunfallEffects.Rouse`, `Stomp`).
- **Changed:** the rise takes 0.7 seconds instead of 1.15: you sink a little, then shoot up, turning, with the lens wide open, while strands race up round you.
- **Changed:** the star strikes wider at levels 4, 7 and 10: 44, 52, 61 and 72 studs (`Brush.Radii`). The other levels only add damage. The view from above opens so that the circle fits.
- **Changed:** the star falls for 4 seconds instead of 1.5, is bigger, and comes from the side. Strokes run in over the land meanwhile, and a ring closes in the last moment.
- **Added:** once you have struck, right-click (or X, B, Back) takes you back to your own eyes at once, turned up to the star, and you can move again.
- **Changed:** strokes close to the camera stay thin (`SunfallConfig.Finest`).

## 0.8.96 · 2026-12-28 · Milestone 8b: the Sunfall Staff (on the owner's request)
- **Changed:** the **Sunfall Staff** is a big staff now, from an existing free model ("wand" by xherox20), with a star of our own between its claws. Looks: plain dark steel; from level 4 a second ring; from level 7 dark crystals that circle it; at level 10 ivory with a crown of rays.
- **Added:** you stomp it on the ground, strands of light wind up into the sky, and the camera rises to a view of the zone from above. Move the circle (mouse, WASD, stick, or drag with a finger; it is as wide as the hole and shows through crags), then strike. Right-click, X, B or Back returns without spending anything. After 15 seconds the star falls by itself. Your character stands still meanwhile (`SunfallConfig`, `SunfallService`, `SunfallController`, `SunfallEffects`).
- **Added:** the star falls with turning rings and streaming strands; on landing, strokes race out over the land, strands wind up, and white cracks run into the ice.
- **Added:** impact frames: one for the stomp, two in a row on the same paper for the landing (`ImpactFrame.Show` takes a number of pictures).
- **Changed:** wait 45 seconds instead of 6, with 7.5 times the power per strike (same power per second). It bores 44 studs straight down, so the ice low in its circle melts too.
- **Changed:** `CameraController.SetCutscene` can keep the mouse locked, and hands over when another scene begins.
- **Removed:** the old falling sun and the old staff's place in the game (model kept in `ServerStorage.OldWeaponModels`).

## 0.8.95 · 2026-12-27 · Milestone 8b: Storm Ring lightning and upgrades (on the owner's request)
- **Changed:** the ring's lightning (`StormBolts`, new): bolts leap in an arch and run ahead of themselves, with a pale blue core, darker blue strands winding round it and branches; thin arcs run out over the ice where they land, small bolts spring from the last spot, and a soft blue light goes along. Blue at every level; no more gold at level 10.
- **Added:** two upgrades for who has the ring, under it in the shop: **Storm Reach** (10 levels, +2 studs per jump each, from 400K) and **Storm Chain** (5 levels, +1 jump each, from 1.5M). At most 10 jumps of up to 47 studs. The extra jumps do full damage. `UpgradeConfig` has `Needs`, `Unit` and `CostGrowth` for this.
- **Changed:** the lightning prefers ice in front of the player (`StormRingConfig.Picks`), and finding spots costs little however far it looks (`MeltField.PickOpen`).
- **Added:** Debug panel: "Storm Ring upgrades: max / none".

## 0.8.94 · 2026-12-27 · Milestone 8b: Storm Ring and weapon bar (on the owner's request)
- **Added:** the **Storm Ring** in place of the Storm Coil: worn round the wrist with any weapon. Every 1.5 seconds, lightning jumps on from what you hit to 3 to 5 more spots (`StormRingService`, `StormRingController`, `StormRingConfig`). Four looks: steel band, second band, floating shards, golden crown of spikes. Its model `WeaponModels.StormRing` is made of plain cut shapes.
- **Added:** the ring is found, not bought: it floats at the edge of the crystal cavern once half the ice there is melted. Lightning shows the way.
- **Added:** a **weapon bar** at the bottom of the screen (`WeaponBarController`, `WeaponBarConfig`): a picture of each weapon with its level, dark shapes for the ones you don't have, a slot that fills up while its weapon recharges, and a round slot for the ring. Tap a slot, press 1 to 9, or use the D-pad left and right. On narrow screens it scrolls, or goes above the menu buttons.
- **Changed:** `ToolConfig.Worn` tools can't be equipped or bought; the shop shows where the ring is hidden, and levels it up once found.
- **Changed:** the Debug button sits above the weapon bar. New in the panel: "Find the Storm Ring (lent)".
- **Removed:** the Storm Coil as a weapon (model kept in `ServerStorage.OldWeaponModels`). Its level in a save counts for the ring.

## 0.8.93 · 2026-12-27 · Milestone 8b: weapon polish: own sounds, reloads, crosshairs, marks, vibration (on the owner's request)
- **Fixed:** the stretched lines across the sky when a firework goes off: the line behind each rocket was tied to a point hundreds of studs away (`LobEffects.Throw`). The drill's ribbons started at the map's origin for the same reason.
- **Changed:** the firework's rocket only cracks open softly, with drifting grains (`FireEffects.Crackle`). Its small rockets fly about 1.7 times as far, are larger, and each has its own colour, with its trail and sparks.
- **Changed:** the Plasma Drill spins at its old speed (3.4 turns a second) and flies 15 times as fast after the click (was 10): about 190 studs a second.
- **Changed:** the Flamethrower goes from orange over a blue heart and blue with orange tongues to all blue. No violet; level 10's parts are blue.
- **Added:** own sounds for the Firework Launcher, the Plasma Drill (whines higher as it charges, and in flight) and the Lava Cannon.
- **Added:** the left hand reloads: it pushes in the next rocket, or swaps the drill's bottle (`WeaponMoves.Reloads`; parts with the attribute `Carry` in `WeaponModels`).
- **Added:** a crosshair for each weapon (`ViewConfig.Crosshairs`), and a dotted line that shows where a charged drill will fly (`AimArc`).
- **Added:** barrels glow after shots and steam as they cool; frost creeps over a weapon at rest (`ViewConfig.React`).
- **Added:** marks on the ice that go dark, freeze over and are gone after 3.4 to 5 seconds (`MarkEffects`, `ViewConfig.Marks`).
- **Added:** phones and controllers vibrate, differently for each weapon (`HapticController`, `HapticConfig`), with a switch in the settings.

## 0.8.92 · 2026-12-27 · Milestone 8b: whole arms, small rockets, a clean drill arc (on the owner's request)
- **Fixed:** the thin elbow and the gap in the arm on heavy weapons (`HandRig`): the arm meshes are cut round at the elbow and were stretched, so the upper arm is turned over and its flat end covers the joint; the arm is nearly straight. The left hand sits on the barrel of the Firework Launcher now.
- **Changed:** the Firework Launcher's rocket blows up in fire and sparks, without the big firework flower, and throws 6, 10, 14 or 20 small rockets (levels 0, 4, 7, 10) out to random sides. They bend round to random spots on the ice around it, or burst in the air. The total power is the same (`ToolConfig` Spread, `ShotService.getSparks`).
- **Changed:** the Plasma Drill leaves exactly where you aim and only sinks from there (`ToolConfig.GetAimedVelocity`; gravity 1.6 to 0.5), so far away it lands below the crosshair. Grown, it flies ten times as fast as before the click (was five) and spins twice as fast (6.8 turns a second).

## 0.8.91 · 2026-12-27 · Milestone 8b: ink impact frames, finer weapon effects, no ice pieces without ice (on the owner's request)
- **Changed:** `ImpactFrame` is only black and white now: hundreds of fine strokes, combed black masses, pencil bundles, jagged shells and a flare (eight own drawings), put together in seven ways (`ViewConfig.Impact.Kinds`), turned and mirrored at random. The drill, your arms with the weapon and the lightning are ink shapes in it.
- **Changed:** the Plasma Drill turns slowly (0.35 turns a second) until you click, then spins at full speed (3.4). Its ribbons are thinner, with six hair-thin threads.
- **Changed:** finer effects: lightning with more bends and twigs, smaller and more sparks, dust that glitters, frayed flames, more and smaller drops of lava, a firework burst of 900 threads, shock rings of fine strokes (`FireEffects.Shock`). Flashes close to you are dimmer.
- **Fixed:** blasts threw pieces of ice where there was none. Firework, lava, drill, staff, orb, Thermite and a thrown axe ask `ShotPath.IsIceNear` first.
- **Removed:** the blue flames over the lava of the level 10 Lava Cannon.

## 0.8.90 · 2026-12-27 · Milestone 8b: weapons that change shape with their level, blue fire, arm moves (on the owner's request)
- **Added:** every weapon except the Star Heart gets new parts at levels 4, 7 and 10, and its own colours for each look (`WeaponLookConfig.Parts`; parts carry the attributes `From` and `Upto`, `ToolModels` removes what a look doesn't have). Shapes built by ourselves: `WeaponModels.KitShapes`.
- **Added:** blue flames for the Flamethrower at level 7, violet and white at level 10, blue flames over the lava of the level 10 Lava Cannon. Own painted pictures (`ViewConfig.Fire.Paints`).
- **Added:** `WeaponMoves`: arm movements for each weapon: kickback, start and stop of a stream, loading, drawing, overheating, making the drill grow, tricks at rest. Some only with certain looks, never the same twice in a row.
- **Changed:** Plasma Drill: launch speed 32 to 12.8 (0.4 times); grown it flies at 64 as before. New colours: coral, amber, jade, white gold with turquoise. Several drills in the air: the newest one grows, on the server too.
- **Changed:** `ImpactFrame`: black and white with a little of the drill's colours, 0.07 s instead of 0.1 s, four own drawings in black or white ink, turned another way every time. All other effects now start in the same frame, not after it.
- **Changed:** Firework Launcher: a striped rocket with a red cone, the same in the muzzle and in flight, with a burning trail and a shower of sparks; bursts of hundreds of thin threads. Rocket speed 150 to 78, so that you can see it fly.

## 0.8.89 · 2026-12-27 · Milestone 8b: heavy weapons, fourth version: impact frame, clean metal, gauge, arms (on the owner's request)
- **Changed:** Plasma Drill: launch speed 46 to 32 (0.7 times); once grown it moves twice as fast as at launch along the same arc (`GrowSpeed`). New colours: coral with a cream heart and plum shadows, more golden with each form. Dark steel bit, thinner ribbons, a plasma whirl and plume at the back.
- **Added:** `ImpactFrame`: when you make your drill grow, the picture stands still for 0.1 s: dark and grey, the drill as a bright shape, drawn lines. Then shock rings, lightning and a wider view. Not with reduced motion.
- **Fixed:** the drill could fly on below the floor inside ice it had not melted. It now ends at the floor (`ShotPath.FindGround`).
- **Changed:** all weapon metal but the axe uses a new clean brushed metal of our own (`WeaponMetal`), in steel, graphite and pale brass. No more copper and brown, which looked like rust.
- **Changed:** Lava Cannon: the hole goes on steaming and hissing for 3.4 s, lava runs into the ice round it and glows out. The barrel drips every 8 to 12 seconds (was 0.5 to 1.3).
- **Changed:** the firework rocket is a paper rocket with bands, fins and a stick on a glittering spark trail; its stars are sparkling balls instead of burning chunks.
- **Added:** a round gauge on the Flamethrower whose needle shows how close it is to overheating; the drill's shows its charge.
- **Fixed:** arms keep their length and width and bend at the elbow, instead of stretching or looking thin (`HandRig`, `ViewConfig.Arm`).

## 0.8.88 · 2026-12-27 · Milestone 8b: heavy weapons, third version: shoot anywhere, charged giant drill, real lava, new models (on the owner's request)
- **Changed:** every weapon fires at any time and anywhere: sky, ground, too far away. The "Get closer" label is gone. Auto-Melt still works only on ice. Cooldowns and heat stay.
- **Changed:** Plasma Drill: hold the fire button for 2 seconds to charge, let go to launch (let go early and nothing happens). The drill flies slowly (46 studs a second) in an arc and bores on until it reaches the ground. Press again in flight and it grows from 3.6 to 16 studs wide, with a wider tunnel and blast. New `DrillEffects`, `Util/ShotPath`, remotes `GrowShot` and `ShotGrew`; the server times the charge.
- **Changed:** Lava Cannon: new painted lava (dark crust over a glowing melt) that burns and smokes in flight. Smaller radius: 14 (was 24), its way 6.5 (was 11).
- **Changed:** Flamethrower: painted flames, about twice as big, reach 30 (was 18), burning drips, flames that lick up, dark smoke.
- **Added:** new models of our own for the three: a long flamethrower with riveted box, hose and tanks on the back; a long lava cannon held by a handle on top; a drill with a rear handle, plasma bottle, gauge and large bit. `ViewConfig.Shoulders`: where the arms come from.
- Low Performance: the Flamethrower now shows a lighter stream of real fire instead of a plain beam; the drill has no plasma round it.

## 0.8.87 · 2026-12-27 · Milestone 8b: heavy weapons, second version: real fire, fluid lava, more weight (on the owner's request)
- **Changed:** Flamethrower: real-looking fire (moving pictures of burning gas, `FireEffects`) instead of drawn balls: a hard jet, rolling flames, fire that runs out over the ice, sparks and smoke. Its third and fourth look keep warm fire with a blue, then violet jet at the nozzle: blue fire can't be seen in front of blue ice.
- **Changed:** Firework Launcher: the rocket flies straight (speed 74 to 150, almost no arc) with burning exhaust and smoke. More stars (8, 8, 9 and 12 with the middle one), further apart, one after the other, and each melts a hole of its own. Stars that miss an edge fall on to the ice behind.
- **Changed:** Plasma Drill: nearly straight and faster (120 to 160), wider tunnel (radius 7 to 8.5) and blast (14 to 18). The first hit throws out big pieces of ice; the blast shoots back out of the tunnel. New model of our own: worn dark steel, copper rings, a glowing cell. Its plasma stays violet in every look.
- **Changed:** Lava Cannon: pours a gush of thick, fluid lava that melts everything along its arc (radius 11), bursts on the spot and flows on into the ice (new `ToolConfig.Flow`). Strings of lava fly off, stick to the ice and run down. The crater where it bursts is a little smaller (26 to 24) because its way melts too.
- **Changed:** stronger kick in two steps, slower and looser handling, more shake, a deeper thump. The Firework Launcher is worn steel with brass bands.
- Tuning is in `ViewConfig.Fire`, `ViewConfig.Lava`, `ViewConfig.Recoil` and `ToolConfig`. Removed: `FlameRolls`, `HeavyEffects`. Low Performance: no fire bursts, fewer lava blobs.

## 0.8.86 · 2026-12-27 · Milestone 8b: heavy weapons that feel heavy (on the owner's request)
- **Added:** a second hand holds the Flamethrower, Firework Launcher, Plasma Drill and Lava Cannon under the barrel, and works them between shots: it fetches a rocket, turns the drill bit, pulls the slide. Shots kick the view up and back (off with reduced motion) and leave a muzzle blast.
- **Changed:** Flamethrower: balls of fire roll out of the nozzle, grow and burst out over the ice; the weapon pushes back and trembles. Blue and violet flames are lighter, so they show against the ice.
- **Changed:** Firework Launcher: its burst is a firework of streaks, then small stars that pop.
- **Changed:** Plasma Drill: it shoots a spinning, glowing drill bit that leaves a corkscrew of plasma; its burst whirls out, is sucked back in and pops.
- **Changed:** Lava Cannon: a cracked, glowing lump of lava flies in an arc and splashes up with tumbling lumps; a pool of lava stays on the ground, cools to dark stone and sinks away. Its hole is wider (radius 22 to 26).
- Low Performance shows only the lava pool of the new bursts. All new shapes and paint are our own (`WeaponModels`: `LavaChunk`, `LavaPool`, `FlameRoll`, `DrillBit`, `DrillGlow`).

## 0.8.85 · 2026-12-27 · Milestone 8b: a charged Star Heart waits in the hand (on the owner's request)
- **Changed:** letting go after charging no longer throws the orb: it stays charged in the hand until the next left tap throws it or the right button steers it. Let go before it is full and the charge fades, without a throw. Auto-Melt leaves a charged orb alone.

## 0.8.84 · 2026-12-27 · Milestone 8b: Star Heart: smaller, darker inside, a blue ultimate with an aura, buttons switched (on the owner's request)
- **Changed:** the orb is about 15% smaller in the hand and in flight, and grows by a fifth when charged. The glowing insides of its folds are darker in every form; the dark outside and the heart are not.
- **Changed:** the ultimate form is deep blue instead of gold, with an aura: two drawn rings of swirling wisps that turn against each other behind it, flare up while it is charged and blow out as a ring in the burst.
- **Changed:** buttons. Tap left: throws it straight to the spot, where it bursts. Hold left (from level 7): charges it, letting go throws it. Hold right: throws and steers it, or takes over one that flies already or one you just charged; letting go lets it burst. On touch the extra button is called Steer.
- **Fixed:** the paint of a form showed up seconds late the first time.

## 0.8.83 · 2026-12-27 · Milestone 8b: the Star Heart sculpted and painted, special moves on the right mouse button (on the owner's request)
- **Changed:** the orb is made of sculpted, painted pieces now: a two-layered swirl of dark, glossy folds with a glowing lining, and 4 to 6 short tendrils that curl and bend (meshes `OrbShell`, `OrbStrands`, `OrbTendril`, one painting per form in `OrbPaint`, all in `WeaponModels`). The burst is made of the same tendrils. About 14 parts instead of up to 144, 6 in Low Performance.
- **Changed:** it floats above the hand, is smaller (0.78 studs) and darker, the ultimate one most of all; charged it grows by about a quarter.
- **Changed:** the right mouse button (L2, or a button on touch) is for special moves: it throws the Ember Axe and calls it back (F no longer does), sets off a flying Plasma Drill shot, and charges the Star Heart.
- **Changed:** charging happens in the hand (from level 7): hold for 3 seconds, the left hand winds it up; it stays charged until it is thrown. Burst 35% wider and twice as strong, 25% more melting on the way. The server times the charge itself. Every flight lasts up to 4 seconds again.
- In third person the right mouse button also turns the camera, so only a short click throws the axe there.

## 0.8.82 · 2026-12-27 · Milestone 8b: the Star Heart as living shadow, a real charge, a calm view while steering (on the owner's request)
- **Changed:** the orb is now swirling, gooey shadow round a glowing heart: thick arms that flow, let go of drops and stick to your palm with a strand. Its burst is a whirl of the same goo with bright threads and dark smoke.
- **Changed:** charging (from level 7): keep holding for 3 seconds. The orb clenches and swells, lightning crawls over it, your left hand comes up too; its burst is 35% wider and 25% stronger. It can fly for 6 seconds instead of 4 in those forms. The ring round the crosshair fills while it charges.
- **Changed:** while you steer, the view stays near where you threw it: your turning moves the crosshair (up to 30 degrees sideways, 19 up and down), the view takes only 16% of it. Beyond that the view follows.
- **Added:** varied hands: 4 throws, 4 ways to steer, 3 ways to let go, 3 reactions to the blast, and 5 tricks while it waits (`OrbMoves`).

## 0.8.81 · 2026-12-27 · Milestone 8b: the Star Heart replaces the Comet Wand (on the owner's request)
- **Changed:** weapon 4 is now an orb you carry over your open palm: a glowing heart with dark ribbons that curl around it. A flick of the wrist throws it, the raised arm leans into every turn while you steer, the hand clenches when you let go, and the burst throws it back. A new orb grows in the palm while you wait. Bought levels stay.
- **Added:** its own burst: the ribbons uncurl like a flower and thin away.
- **Changed:** levels 4, 7 and 10 are a stronger orb (burst 15% wider), a charged one with small lightning (its burst grows by up to 30% the longer it flies) and the ultimate one in black and gold (25% wider, charged, falling stars).
- **Technical:** `StarOrb`, `OrbHand`, `ViewConfig.Orb`; the ribbons are our own shapes in `WeaponModels` (`OrbRibbon`, `OrbRibbonThin`, `OrbHook`, `StarSeed`).

## 0.8.80 · 2026-12-27 · Milestone 8b: all ten weapons (W2 and W3 of the weapon plan, on the owner's request)
- **Fixed:** cracks no longer hang in the air around the well, the stalls and other models: their hit shapes now follow what you see. Pieces that are cut out of houses during play keep a rougher shape, because the exact one takes about 7 times as long and would make the walls break late.
- **Added:** the **Comet Wand** (replaces the Solar Lens, bought levels stay): hold to steer a comet through the ice, let go to burst it.
- **Added:** the **Firework Launcher**, the **Storm Coil** (lightning that jumps on) and the **Sunfall Staff** (calls down a small sun, crater of 44 studs).
- **Changed:** the **Flamethrower** overheats after 7 seconds of holding and is then locked for 3. The **Plasma Drill**'s shot goes off at a second press. The **Lava Cannon** throws a real lava bomb.
- **Changed:** weapons with a wait each have their own clock, shown as a ring round the crosshair; it runs on while you use another one.
- **Changed:** all seven have new models from free Creator Store assets, recoil, idle movements, sounds and four looks (levels 1, 4, 7, 10). Rockets, bombs and Thermite are real little models with sharp flames instead of glowing balls.
- **Changed:** prices and power follow `docs/balance/weapons.py`: about 77 minutes for all zones played steadily alone.
- **Technical:** new `ShotService`, `ShotController`, `CometController`, `BoltEffects` and `ToolComet`; `ToolHeat` rewritten.

## 0.8.79 · 2026-12-27 · Milestone 8b: a steadier lighter, finer cracks, calmer shards (on the owner's request)
- **Changed:** the Lighter is held almost still when you look round quickly, and its small flame bends much less. No tool jerks any more when the aim jumps from near to far ice.
- **Changed:** cracks are thinner everywhere: the lines that spread from a hit are less than half as wide and a bit shorter, and the cracks in the worn ice of all zones are redrawn with fine lines.
- **Changed:** shards on the ground are a calm ice blue with a weak light; their sparkles are gone.
- **Fixed:** cracks no longer hang in the air around thin things like the village lamps.

## 0.8.78 · 2026-12-27 · Milestone 8b: ice breaks on contact, the axe lands in the hand, calmer colours (on the owner's request)
- **Fixed:** ice, castle walls and houses now break the moment the axe, a plasma shot or a lobbed shot touches them. The server strikes just ahead of the projectile, by the player's ping plus the time the break needs to show. Damage is unchanged. Swings of the axe are sent a ping early for the same reason.
- **Fixed:** a called axe comes back in one line from in front of you, slows its tumbling and lands with the handle in the hand. It no longer flies past you or disappears before the catch.
- **Changed:** the Ember Axe looks less like plastic: blades of worn, scratched steel with a bright honed edge, crystals with facets and veins, gold bands and rivets.
- **Changed:** the Lighter at level 4 is golden instead of red. The Blowtorch at level 7 has a darker, quieter purple.
- **Changed:** the Lighter moves much less when you walk and look round, and its idle movements are smaller.

## 0.8.77 · 2026-12-27 · Milestone 8b: a Roblox arm, weapons with weight, calmer light (on the owner's request)
- **Changed:** the hand in first person is a blocky Roblox arm in your avatar's skin colour, with its shirt as the sleeve.
- **Changed:** weapons have weight. They lag behind when you look round, dip when you land and swing past before they settle; the axe most of all.
- **Changed:** no movement is the same twice. The axe has four swings that take turns, lifts slowly, strikes fast and bites into the ice. Weapons at rest are shifted in the hand now and then.
- **Changed:** throwing the axe starts with a wind-up. Each flight tumbles a little differently, the axe quivers where it sticks, swings back in a bow and pulls your arm along when you catch it.
- **Changed:** flames, crystals, trails and lights are less bright.
- **Removed:** the white sparkles around the weapons. Most were star-shaped glints on the snow close by; those now only show further away. Melt drops, splinters and snowflakes are no longer star-shaped.
- **Added:** small flames lick over what a flame hits, the flame lights the tool softly, the Blowtorch's nozzle heats up and cools down, and crumbs fall when the axe is pulled out.

## 0.8.76 · 2026-12-27 · Milestone 8b: an axe instead of the hammer, a real hand, sharp effects (on the owner's request)
- **Changed:** the Ember Hammer is now the **Ember Axe**: engraved steel with amethyst blades, brass and an amber gem. Its crystals turn magenta, molten and white-blue at levels 4, 7 and 10.
- **Changed:** thrown, the axe tumbles along a real arc and sticks where it lands. You can call it back at any moment, also in mid-air: it turns round and curves back to your hand.
- **Changed:** a real gloved hand holds the weapons. Its fingers close around each grip, open when the axe is thrown and reach out for it when it comes back.
- **Changed:** new, better models for the Lighter and the Blowtorch.
- **Changed:** flames are sharp shapes instead of blurry puffs: a drop-shaped flame on the Lighter, blue jets with orange ends on the Blowtorch. The clear ice no longer hides them. The Flamethrower has the new flames too.
- **Added:** hits of the axe throw out a star of light and small crystals; its edge draws a clean arc of light.

## 0.8.75 · 2026-12-27 · Milestone 8b: weapon overhaul, part 1: Zone 1's weapons (on the owner's request)
- **Added:** the **Ember Hammer** (Zone 1, 900 Meltwater): one heavy swing a second that cracks a wide dent. From level 4 you can throw it (F, L2 or the Throw button) and call it back; it breaks the ice in its way both times.
- **Changed:** the Lighter and the Blowtorch have real models, new flames and sparks. The Lighter reaches 8 studs, the Blowtorch 10, with a narrower and deeper hole.
- **Added:** weapons look stronger at levels 4, 7 and 10, and their holes get 8% wider each time. The shop says what comes next.
- **Added:** the crosshair's ring is wider for weapons with a wider hole, and a second ring fills while the hammer gets ready to be thrown again.
- **Fixed:** the shop's "Melts per second" now counts what really melts, so weapons compare fairly.
- **Design:** the Comet Wand will replace the Solar Lens. The lineup of ten weapons is approved (`docs/PLAN_WEAPONS.md`).

## 0.8.74 · 2026-12-27 · Milestone 8b: smooth melting, a lake twice as deep, spikes turned towards the entrance (on the owner's request)
- **Changed:** melting ice moves on every frame. Worn ice sinks in gradually and broken ice shrinks away instead of popping out, in every zone. Falling pieces come loose, crumble and melt away softly.
- **Changed:** the lake in Zone 3 is about twice as deep (62 studs). It holds the same amount of work. The tunnel to the cavern starts at its new floor.
- **Changed:** the ice wall around the lake is turned: the entrance is in the middle between two spikes, and the spike across the lake points straight at you. There are six spikes instead of five, so their feet still touch. The sell pad and the Lake Egg moved a little.
- **Changed:** the stars in the town are fewer, smaller, softer and twinkle more slowly.

## 0.8.73 · 2026-12-27 · Milestone 8b: faster, fuller destruction in Zone 2, dimmer houses (on the owner's request)
- **Changed:** a wall opens on the first touch and the hole grows in steps, instead of popping open after a wait. Holes follow the way the tool points and go through all layers of a wall.
- **Added:** splinters, lumps of ice and frost fly out of every hole. Pieces of wall that are cut off fall down and shatter instead of vanishing.
- **Changed:** the houses and the windmill are filled with ice right up to their walls, so a hole shows solid cracked ice. The village takes about as much work as before.
- **Changed:** the houses are about a quarter darker, and so are their windows and crystals. The castle is as bright as before.

## 0.8.72 · 2026-12-27 · Milestone 8b: bore through the castle and the houses, a darker Zone 2, stars in the air (on the owner's request)
- **Changed:** tools bore real holes through the castle and the village, like in the ice mountain. The rest stays up; a part only comes down when almost nothing carries it any more. Bigger tools make bigger holes.
- **Changed:** Zone 2 is much darker, before and after the thaw. The castle and the houses glow softly by themselves, so they stand out with the windows, crystals and lanterns.
- **Added:** little white, cyan and violet stars drift and twinkle in the air of the village and around the castle. Fewer in Low Performance mode.
- Stalls, barrels, crates, lanterns, the well and the castle's fine window lattices still break whole.

## 0.8.71 · 2026-12-27 · Milestone 8b: polished ice, a darker sky, a lower cliff in Zone 2 (on the owner's request)
- **Changed:** new ice textures for the castle, the village and the ice inside them: polished blocks with frosted edges, facets and small bubbles, and new cracks. The tints are paler, so the texture shows.
- **Changed:** Zone 2's sky is much darker, before and after the thaw. The stars are as bright as before.
- **Changed:** the tall cliff on the left between Zones 1 and 2 is about 64 studs high instead of 140, like the walls beside it. The tips of the castle's towers now show above it from Zone 1's beach.
- **Changed:** the ridge behind the village has frozen falls instead of small angular patches of ice.

## 0.8.70 · 2026-12-27 · Milestone 8b: the village turns to ice (on the owner's request)
- **Changed:** the whole village is made of the castle's frosted ice: pale walls, deeper blue beams and roofs, darker violet-blue doors. The houses are 12% smaller (`VillageConfig.Scale`).
- **Added:** glowing leaded windows in cyan, violet or sea green, small castle spires on the roofs, icicles under the eaves, and glowing crystals that sparkle beside the houses, on roofs, stalls, crates and in the well.
- **Changed:** all details break off with the part of the house they sit on. The smaller houses take as long to melt as before.
- Crystals shine and sparkle only close to you, and not at all in Low Performance mode.

## 0.8.69 · 2026-12-27 · Milestone 8b: a frozen village before the castle (on the owner's request)
- **Changed:** Zone 2 is wider. The castle stands on the left, turned a full quarter: its gate and ice bridge face the village.
- **Added:** a cobble path from Zone 1's gate to a village square, where it turns left to the bridge and the castle.
- **Added:** a village along the path: 11 houses, a hall, a windmill, a well, market stalls, barrels, crates and lanterns, all existing free models. The lanterns light up violet when someone comes near.
- **Added:** everything in the village melts like the castle. Walls turn to cracked ice, half a house breaks off with the floors above it, and the ice inside is left to melt. It pays out and counts for the zone.
- **Removed:** the siege camp with all its weapons, and the buried animals.
- **Changed:** Zone 2 has 62000 HP and 2590 shards (was 55000 and 2300): the castle is as tough as before, the village comes on top.
- **Changed:** Zone 1's cutscene ends on the castle over the roofs of the village. Icicles only fall at the castle.
- **Fixed:** small things that stand alone no longer count as leftovers, which melt by themselves.

## 0.8.68 · 2026-12-26 · Milestone 8b: the bridge points at the gate, a castle ending, matte ice, no more crash at the start (on the owner's request)
- **Changed:** the castle stands about 70 studs closer to Zone 1's gate and is turned 54 degrees, so its ice bridge points straight at the gate. Hill, trench and camp moved with it.
- **Changed:** Zone 1's cutscene ends on the castle, down the line of its bridge, instead of on the mountain.
- **Changed:** two animals lie buried in the old battlefield instead of seven, half in the snow on their sides.
- **Changed:** the giants' ice is matte, without hard glints: deep blue at the foot, pale at the top, a little evening light on its upper edges.
- **Fixed:** the hole in the way to the castle, left over from the former trench.
- **Fixed:** the lake's meltwater no longer fills the start of the tunnel.
- **Fixed:** Studio crashed at the start of about every third playtest. The server rewrote the terrain's material slots each time while clients were still loading the terrain. The looks are now saved with the place and only written when they differ.
- **Changed:** the glacier's ice is drawn once Zone 4 is thawed or someone gets near it, and the other zones' ice a little per frame. Less to load at the start.

## 0.8.67 · 2026-12-26 · Milestone 8b: the castle in the corner, a short tunnel, natural ice, a towering mountain (on the owner's request)
- **Changed:** the castle is turned 45 degrees and its back fills the far left corner of Zone 2. Its hill, trench, bridge and the old battlefield moved with it, and the zone reaches further left.
- **Changed:** the tunnel to the cavern starts in the right corner of the lake's floor and runs almost straight: about 120 studs instead of about 215 to the same spot. The old one is filled in.
- **Changed:** the ice round the two giants looks natural: broken faces and layers, milky patches, streaks, snow on top, greyer blue.
- **Changed:** the ice mountain seen from Zones 1 to 3 is about 60% larger (`MountainConfig.Far.Scale`). The real one is the same.
- **Removed:** the milky way in Zone 2's sky. The stars stay.

## 0.8.66 · 2026-12-26 · Milestone 8b: open land around Zone 2, sharper dusk, fog on the lake (on the owner's request)
- **Changed:** the land beside Zone 2 is open and rolls out to the horizon again; the terraced cliffs and frozen falls of 0.8.65 are gone. Only the tall cliff beside the gate stays: it hides the castle from Zone 1.
- **Added:** landmarks in the distance. On the right a great ice arch, a frozen breaking wave, stone pillars with snow caps, a frozen pond and a crown of ice blades; on the left a twisted ice tower, a crown of ice and more pillars.
- **Changed:** Zone 2's sky is painted again: small sharp stars, a detailed milky way, and the rose gold only close to the horizon.
- **Fixed:** the ice mountain vanished at the lake. Its light copy now stays in sight in Zones 1 to 3; the real one takes over from Zone 4.
- **Added:** fog on the lake: more haze in the distance and low banks of mist (`LakeMistController`), far fewer in Low Performance mode.
- **Fixed:** the thunder was cut off. Whole rolls now swell and die away, and a new one never restarts one that still sounds (`Fade` in `SoundConfig`).

## 0.8.65 · 2026-12-26 · Milestone 8b: the mountain in sight, a starry dusk, fires and far lightning (on the owner's request)
- **Added:** the ice mountain of Zone 5 is in sight from your first step in Zone 1, between the two giants. It is a light copy (`FarMountainController`, `ReplicatedStorage.FarMountain`) that makes way for the real one in the passage to the lake.
- **Changed:** the castle stands 92 studs further left, behind a tall cliff beside the gate, so you don't see it from the spawn. Its hill, trench, bridge and the old battlefield moved with it.
- **Changed:** the way to the lake is a narrower, deep ice passage straight behind the castle (about 34 studs wide, was 44). The lake itself did not move.
- **Changed:** the freed giant walks on to the far right of Zone 2, so the entrance is open. The end of its cutscene looks at the mountain.
- **Changed:** Zone 2 has its own painted sky: a dark violet night with thousands of stars and a horizon of rose gold, pink and purple.
- **Changed:** the land around Zone 2 has terraced cliffs, frozen falls, leaning blades of ice and an ice arch.
- **Added:** the torches and campfires in Zone 2 flare up in purple when you come near (`FireController`), with four more torches along the way.
- **Added:** far-off lightning in the clouds over the lake, now and then a thin bolt behind the walls, and quiet thunder (`StormController`). Slow and dim; no flash or bolts with Reduced Motion.
- **Removed:** a pair of trees and small plants that ended up inside the new cliff.

## 0.8.64 · 2026-12-26 · Milestone 8b: a winding way through Zones 2 and 3 (on the owner's request)
- **Changed:** Zone 2 is a tapered shape. Its right side slants in towards the castle, so there is no empty corner. Snow banks rise behind the invisible barriers.
- **Changed:** the castle stands in the far left corner, turned 30 degrees to face you as you come in (`CastleConfig.Place`). Its hill, trench and ice bridge turned with it. An ice wall ties its back to the lake's ring.
- **Changed:** the whole lake (Zone 3) moved 132 studs left and 32 closer. Its look is the same.
- **Changed:** the tunnel from the lake to the cavern bends back to the middle, with three more crystals. Zones 1, 4 and 5 did not move.
- **Changed:** the old battlefield is laid out along the new trench, and the freed giant rests on the right, off the path.
- **Changed:** events in Zone 2 use the open part of the new clearing.
- **Fixed:** the debug button "almost melt" put you under the ground at the lake.

## 0.8.63 · 2026-12-26 · Milestone 8b: a shorter Zone 2 (on the owner's request)
- **Changed:** the ground between Zone 1's ice wall and the bridge is 94 studs long (was 158). All of Zone 1 moved 64 studs towards the castle; the castle and everything behind it stayed.
- **Changed:** the old camp is closer together, with two tents and two torches less, and the invisible barrier beside it is closer in.
- **Changed:** events in Zone 2 use a smaller clearing. The freed giant rests nearer the bridge, and its cutscene fits the shorter way.

## 0.8.62 · 2026-12-26 · Milestone 8b: the siege was years ago (on the owner's request)
- **Changed:** the castle is about a fifth taller and wider (`CastleConfig.Grow`). Its health is the same. The hill and the trench at its sides moved out with it.
- **Changed:** the siege camp is an old battlefield: trebuchets, barricades, tents, banners and carts are sunken, crooked, faded and snowed in. One watchtower has fallen over. The fires and torches are out.
- **Added:** three small mammoths and four small polar bears, half buried in the snow and the trench (the free models of Zone 1).

## 0.8.61 · 2026-12-26 · Milestone 8b: Zone 2 becomes a cold siege (on the owner's request)
- **Changed:** the castle stands on a rocky hill, 16 studs higher than the rest of Zone 2. Behind it the way slopes down to the lake.
- **Added:** a trench around the castle on its three open sides, an ice bridge over it to the gate, and four snow ramps out of the trench.
- **Added:** a siege camp from free models: three trebuchets with ice to throw, barricades, two watchtowers, tents, a command tent, campfires, torches, banners, carts and crates.
- **Removed:** the cliffs and frozen falls at the sides of Zone 2. Now open snow, frozen pools and standing ice, behind an invisible barrier. Some rock stays beside the lake's wall and Zone 1.
- **Changed:** the sell pad and egg stand of Zone 2 are nearer the bridge. Events happen in the clearing between the camps.
- **Fixed:** ice chunks and falling icicles find the real ground, so they also land right on the hill and in the trench.

## 0.8.60 · 2026-12-26 · Milestone 8b: the castle blocks the way to the lake (on the owner's request)
- **Changed:** the ice castle stands 112 studs further back, its back against the lake's ice wall, right in front of the way in. The gap behind it is closed with ice as high as the wall, which melts away once the castle is down. Zone 3 itself is unchanged.
- **Changed:** Zone 2 keeps only ten big trees and a few small ones, all near its entrance.
- **Changed:** events in Zone 2 happen in the clearing in front of the castle.

## 0.8.59 · 2026-12-26 · Milestone 8b: final polish of Zone 1
- **Changed:** the cliffs on both sides look like real snowy cliffs: snow lies on the ledges and in drifts at the foot, the rock shows in broad soft layers, and the frozen waterfalls stand out. Before, dark, white and cyan patches made a checkerboard. Their shape is the same.
- **Changed:** the ice wall to Zone 2 rises to meet the cliffs at both ends, in uneven layers with frost along its crest. The wall to Zone 3 has the same new layers.
- **Changed:** only the rim of the sell pad glows (in every zone); its middle is a calm dark green instead of a bright disc.

## 0.8.58 · 2026-12-26 · Milestone 8b: a living trunk, a more fluid bear (on the owner's feedback)
- **Added:** the mammoth's trunk is never quite still: it swings slowly from side to side, its tip curls in and out, and a wave runs down it.
- **Changed:** the bear's movements run into each other: longer, softer changes between them, bones that speed up and slow down gently, head, ears and tail that follow a little after the body, a neck that swings on when the body stops. While it stands it shifts its weight from side to side, and it lifts a paw for a small step instead of sliding it.

## 0.8.57 · 2026-12-26 · Milestone 8b: giants with weight, feet on the ground, a real swim (on the owner's feedback)
- **Fixed:** no paw or foot goes through the ground any more: each finds the ground under it, also on the slope of the shore and on the sea bed, and stays there when the animal turns or looks round. In the forest both giants walked 2 studs too deep. The mammoth's trunk curls up before it touches the snow, and the bear sits on the snow instead of in it.
- **Changed:** the giants wade into the sea step by step and only swim once the water is deep enough to carry them. The sea has a deep channel along their way out (it was 9 studs deep, too shallow for them).
- **Changed:** weight: the bear falls from its lunge as fast as gravity pulls it, lands on one front paw and then the other, and its body sinks between its legs and comes up again. Both sink a little at every step, and the mammoth drops from its hind legs faster and faster.
- **Fixed:** the mammoth jerked as it stepped into the water. Three small rocks lay in the giants' way and moved aside.

## 0.8.56 · 2026-12-25 · Milestone 8b: the bear lands on its paws, clean transitions, more solid ice (on the owner's feedback)
- **Changed:** breaking out, the bear finishes the lunge it was frozen in and comes down on all four paws. It no longer stands on its hind legs first.
- **Changed:** every movement of the bear now begins the way the one before it ends, with real in-between steps from the same free model (setting off, turning round, first step). The mammoth's movements are blended longer, and it turns with its feet on the ground.
- **Changed:** the cutscene glides out of your own eyes into the first shots, swings from the run to the palace in one move, and fades to black for a moment before you are back.
- **Changed:** the ice is milkier and more solid, and each animal stands in a broad block of it. About 3,000 blocks instead of 2,200, with the same total HP and shards.
- **Fixed:** the second giant jerked as it set off, and the bear bobbed too much while swimming.

## 0.8.55 · 2026-12-25 · Milestone 8b: the first giant moves into Zone 2, closer and clearer ice (on the owner's feedback)
- **Changed:** the first giant charges right through the ice wall without stopping, runs up the forest path, turns round and settles in front of the ice palace: the bear sits down, the mammoth stands. It stays there, and players bump into it.
- **Changed:** the second giant is the one that leaves by sea, in its own way: it shakes the ice off, looks at the hole in the wall and at you, strolls to the water and stops there. The mammoth sprays water, the bear bends down to it. Then it swims off.
- **Changed:** the bear moves at the pace of a heavy animal. It stays up on its hind legs to stare at the mammoth, comes down on its paws, growls at you with its head low, and goes through the wall shoulder first. New movements from the same free model.
- **Changed:** the ice lies close round each animal and follows its shape (`BeastIce`), is real glass with frost on top, and has crystals at its foot that break with it. The ice is about half as many blocks as before, with the same total HP and shards.
- **Changed:** the cutscene ends with the giant running past you and the palace behind it (18.6 seconds).

## 0.8.54 · 2026-12-25 · Milestone 8b: slower, more cinematic giants and a heavier hit (on the owner's feedback)
- **Changed:** the freed giant takes its time: about 3 seconds looking at the other one, then almost 4 looking at you (was about 2 together). The head turns softly, the back follows a little later, and the camera glides and slowly closes in.
- **Changed:** in the ice the giants no longer shake. At a checkpoint they lean slowly against the ice and give up again; in between the head and trunk drift gently.
- **Changed:** calmer breathing and looking about, and no jump in the pose when the ice bursts.
- **Changed:** the charge is faster and the hit much harder: a blink of slow motion, one soft flash, a strong shake, a camera thrown back, and big pieces of ice flying past it. No flash or lens kick for players who asked their device for less motion.
- **Changed:** the cutscene is 23.7 seconds long (was 18.6).

## 0.8.53 · 2026-12-25 · Milestone 8b: the new polar bear, still giants that wake up, a faster cutscene (on the owner's feedback)
- **Changed:** the polar bear is a new, much more detailed model with its own ready-made animations ("Realistic Animated Bear 3D Model" by WildMesh 3D, CC BY 4.0, picked by the owner). Fur recolored to white. In the ice it rears up in the middle of a blow.
- **Fixed:** the mammoth's hind knees bent the wrong way. They now bend like an elephant's, and it no longer gallops but runs with a long, fast, rolling walk.
- **Changed:** the giants stand completely still in the ice. At 25, 50 and 75% of their own ice they throw themselves against it, and from then on they stir a little more each time.
- **Changed:** the cutscene is quicker: free after 1 second (was 3), on its feet after 2, a look at the other giant, a look at you, and through the wall at 5.6 seconds (was 9.2). It ends after 18.6 seconds (was 23).
- **Changed:** the sky over Zone 1 stays the same after the thaw, only a little calmer with a hint of the forest's rose. It changes after the cutscene, not during it.
- **Changed:** the old rowing boat moved out of the mammoth's way. The credits panel can show a licence note.

## 0.8.52 · 2026-12-25 · Milestone 8b: a cinematic Zone 1, livelier giants (on the owner's feedback)
- **Changed:** Zone 1 has its own sky and light: a dark storm that has torn open in fiery orange behind the giants and the castle, blue shade, long shadows, light snowfall. When the zone thaws, the storm gives way to a wide teal sky with a low golden sun over the sea, during the cutscene.
- **Changed:** the giants' ice is deep blue, rounder and less busy, with snow on top, a frosted foot and a cold light inside that fades as it melts.
- **Changed:** a darker sea that mirrors the sky, with bigger waves. Each zone can now have its own water. The shore has a finer snow texture.
- **Changed:** the giants move with weight: trunk, tail, ears, fur and neck swing after the body, toes roll, legs give way on landing, back and shoulders work more in the gallop. They breathe and look about, also in the ice, where they sometimes shiver.
- **Changed:** the cutscene camera sways slightly, as if held by hand.

## 0.8.51 · 2026-12-25 · Milestone 8b: giants inside see-through ice, a better cutscene, Zone 1 polished (on the owner's feedback)
- **Changed:** the mammoth and the polar bear are now completely enclosed in ice, and you can see them through it. The ice cracks white and breaks off as before.
- **Changed:** new free models with a real skeleton for both. They walk, gallop, rear, roar, paw the ground and swim with feet that stay on the ground (our own movement code: other creators' animations don't load in this game). The bear's fur was recolored to white.
- **Changed:** the cutscene is new, 23 seconds with about eight camera shots: the giant breaks out, roars, charges through the wall, turns round, walks past the camp and swims out to sea. The second giant walks to the sea too. Both are gone once they are far out.
- **Changed:** no sand any more. The shore is snow that runs into a shelf of blue ice. Shells, driftwood and flowers are gone, and so are the grass patches under the giants.
- **Changed:** new free models: tent, igloo, a three-masted ship frozen in off the shore, snowy rocks, ice floes. The two snowmen are gone.
- **Changed:** softer light with less heavy blue. Clearer sea without the visible edge in it.
- **Changed:** the result card waits until a cutscene is over.

## 0.8.50 · 2026-12-25 · Milestone 8b: two frozen giants in Zone 1 instead of the wave (owner's request)
- **Changed:** the frozen wave is gone. A woolly mammoth and a rearing polar bear, as tall as the forest's pines, stand face to face as if about to fight, each in its own piece of ice. Free models only.
- **Added:** the giant you free first opens the way. In a cutscene of about 12 seconds (with a Skip button) it shakes off the ice, roars, backs up and smashes the ice wall to the forest. Then it stays beside the way.
- **Added:** the other giant stays frozen. Its ice can still be melted for shards, and then it comes free too.
- **Changed:** the zone's percentage is that of the giant furthest along. Each piece has about half of the zone's new 6,000 HP, about as much as the whole wave had.
- **Changed:** tutorial, messages and penguins fit the giants. The ship is now a wreck on the beach. The ground between the giants is snow.
- **Removed:** the ship's fall and the meltwater surge at the end of Zone 1.

## 0.8.49 · 2026-12-25 · Milestone 8b: the ice mountain, and you can bore through it (I5c, on the owner's feedback)
- **Changed:** the big mountain of the Glacier Fields is now made of ice: one broad, rugged massif with sharp summits, long ridges, snow on the ridges and a glowing stream down the cleft, as in the owner's reference picture. It is about 400 studs wide and 380 tall, with soft ledges, some crags and crystal clusters. Vivid but not glaring colors from deep blue over turquoise to white. Free models only. The side mountains look as they were, but stand further out and are a bit taller.
- **Added:** the mountain is real ice all the way through. Every tool carves holes into it, and you can bore tunnels deep into it. It is solid, with big glowing crystals frozen in its middle. It has messages at 25, 50 and 75%, a finale, and thaws for good.
- **Changed:** cutting the foot no longer brings the mountain down at once. Only ice that has really lost its hold falls: a little falls bit by bit, a lot falls faster. With the whole base gone, or only thin stumps left, the mountain comes down in about 9 seconds.
- **Added (debug menu):** "Cut the ice's base away".
- **Changed:** the Plasma Drill fires a shot that flies in an arc, bores through the ice on its way and falls back down (range 130 studs). The Lava Cannon reaches 45 studs and its crater is 26 studs instead of 14. This holds in every zone.
- **Added:** a flat snowy space all the way round the mountain, closed off by the same peaks as the valley. The icy terraces are gone.
- **Changed:** the lake reflects the new mountain with real models, so the reflection breaks together with it.
- **Changed (balance, start values):** the mountain has 20 million HP, about 20 minutes for a solo player by the model in `docs/balance/glacier.py`, less with the ice that falls by itself. The Lava Cannon costs 250 million instead of 10 billion and does 2,400 damage instead of 1,050. Event rewards in Zone 5 follow the new income.
- **Changed:** Low Performance mode leaves out the reflection of the ice mountain, the frost layer on the cliffs, and the stream's light.
- **Fixed:** the server builds the crystal cavern faster at the start (2.4 instead of 8.5 seconds).

## 0.8.48 · 2026-12-24 · Milestone 8b: a shorter, rising valley and better rock and snow (I5b, on the owner's feedback)
- **Changed:** the mountain stands 280 studs closer to the crevice, so the walk from the crevice to its foot is about half as long.
- **Changed:** the mountain, the lake, the shard pad and the Thaw Station are 60 studs higher. The valley climbs from the crevice up to the lake at the mountain's foot.
- **Changed:** new surfaces on the mountain and the side peaks: rough dark rock, frosted patches and bright snow instead of flat colors. Free materials only.
- **Changed:** the side mountains and peaks are taller, with a second, higher row behind them.
- **Changed:** the reflection in the lake shows the mountain's new look.
- **Fixed:** events in Zone 5 (penguin, Yeti, supply drop and others) now take place on the raised ground.

## 0.8.47 · 2026-12-24 · Milestone 8b: a longer, closed canyon to the glacier (I5b, on the owner's feedback)
- **Changed:** the canyon now starts at the crevice on top of the cavern. Cliffs close it at the back and on both sides, and a long gentle slope leads down to the old canyon floor.
- **Added:** slim peaks and clusters of glowing ice crystals lean in over both sides of the path. Free models only.
- **Added:** very light ripples drift over the mirror lake, and the reflection sways a little. Both stand still in Low Performance mode.
- **Changed:** the place to sell shards and the Thaw Station of the Glacier Fields are now at the foot of the mountain, behind the lake.
- **Changed:** the glide from the geyser stays inside the canyon.
- **Removed:** the old ice blocks of the Glacier Fields, so there is nothing to melt there until the glacier's own ice comes (I5c). Its crevasses, which sat around the blocks, are gone too.

## 0.8.46 · 2026-12-24 · Milestone 8b: the glacier, its canyon and the mirror lake (I5b)
- **Added:** the glacier, a mountain with three sharp peaks of dark blue rock and snow. A glowing stream runs down the cleft and falls over four icy terraces. It replaces the old mountain in the background and can be seen from the first beach. Free models only.
- **Added:** a snowy canyon between dark cliffs leads from the landing plain to the glacier.
- **Added:** a small mirror lake in front of it shows the peaks, the stream, the moon and the stars upside down. You can walk on it, and every step makes a glowing ring.
- **Changed:** the night sky's lower half is now a mirror image of the upper half, for the lake.

## 0.8.45 · 2026-12-24 · Milestone 8b: the geyser out of the cavern (I5a)
- **The geyser:** about 15 seconds after the cavern is thawed the ground shakes, the big crystal cracks and bursts, and a geyser takes its place, with broken crystals around it. It erupts every 8 seconds, for the whole party and for players who join later. A Refreeze brings the crystal back.
- **Launch, then glide:** the geyser carries you through the crevice to about 130 studs up, you hang there for half a second with the glacier in front of you, then float down and steer where you land. "Reduce motion" on the device switches off the turning and widening of the view.
- **Zone 5 is open:** thawing the cavern unlocks it. A snow plain to land on, a snow slope back up to the crevice, and a slow fall back into the cavern if you jump in.
- **Aurora night** over Zone 5 instead of the violet twilight, with the same painted sky you see from the cavern.
- The game now knows whether you are in the cavern or above it (sky, music, events).
- Water rings under your feet are about a third as wide, fainter and shorter.

## 0.8.44 · 2026-12-24 · Milestone 8b: glowing steps in the cavern, plan for the way to the glacier
- **Added:** moss in the cavern lights up under every step, ice and snow glimmer faintly, and water answers with a glowing ring. You see it for other players too.
- **Design:** a geyser under the big crystal launches players up to the glacier, under an aurora night sky (`PLAN_OVERHAUL.md`, I5).

## 0.8.43 · 2026-12-24 · Milestone 8b: smoother water, a real night sky and softer light in the cavern
- **Changed:** the small falls over the steps are curved sheets of water that hang from the real edge and split around the rocks. They look right from every side. White foam and a low, thin mist where they land replace the big puffs.
- **Changed:** the waterfall is one full curtain in two drops with ragged sides, fine streaks, spray and foam. After the thaw it runs fuller instead of wider.
- **Changed:** the crevice opens to the real sky with a newly painted night: a crescent moon, a big star and a soft nebula, no longer stretched. From the balcony you can see the glacier's peak through it.
- **Changed:** softer mushrooms, lotuses, crystals and pool light.

## 0.8.42 · 2026-12-24 · Milestone 8b: the cavern becomes a high vault with a pool under the night sky
- **Changed:** the cavern's roof is about one and a half times as high. From the balcony it opens up into a vault that comes down to meet every ice pillar.
- **Added:** a crevice in the roof over the middle shows the night sky with a big star and a crescent moon. Moonlight and glittering dust fall through it. The window in the far wall is gone.
- **Added:** a big pool in the middle with glowing lotus flowers, and an island with a giant crystal inside an ice blossom you can melt.
- **Changed:** the steps are lower and start further back, behind the pool. Glowing mushrooms grow on their mossy sides.
- **Changed:** the waterfall always flows now, in two drops from an opening high in the far wall, and gets wider once the cavern is thawed. The ice to melt is the pillars, tall spires, the frozen edges of the steps and the blossom.

## 0.8.41 · 2026-12-24 · Milestone 8b: the cavern gets pools, a window to the night sky and an open middle
- **Changed:** the frozen waterfall hangs on the far wall now instead of in the middle, and the ice pillars stand along the sides. The middle of the cave is open.
- **Added:** four pools step down from the waterfall, with turquoise water running from one to the next, mossy edges, ferns, and ice frozen over their sides.
- **Added:** a window above the waterfall shows a violet night sky with a big star and a crescent moon. When the cavern is thawed, the water pours from its edge.
- **Added:** sparkles under the roof and in the air, more and thinner icicles in pale ice, large violet and blue crystals with a golden glow at their feet.
- **Fixed:** the gap under the ramp that led out of the map. The ramp is solid down to the floor.

## 0.8.40 · 2026-12-24 · Milestone 8b: the crystal cavern (new Zone 4)
- **Added:** a new zone between the lake and the glacier: a dark cave deep under the ice, lit by purple, pink and turquoise crystals. Its entrance is in the far end of the lake's floor, so you uncover it by melting the lake.
- **Added:** in the cave a giant frozen waterfall pours from the roof, hollow and lit from inside, with a forest of ice pillars around it. Cut through a pillar's foot and it comes down.
- **Added:** when the cavern is thawed, the waterfall runs again into a pool.
- **Added:** the Cavern Egg (400K), with Seal Pups and Baby Sabertooths.
- **Changed:** the glacier is Zone 5 now and lies further back. It stays closed: there is no way up from the cavern yet. The Lava Cannon, Steamroller, Glacier Egg and Baby Mammoth moved along with it.
- **Changed:** the Plasma Drill belongs to the cavern and costs 1.2M (was 1B).
- **Changed:** no random events in the cavern: they need the open sky.

## 0.8.39 · 2026-12-24 · Milestone 8b: huge ice spikes, Zone 4 closed off for now
- **Changed:** the five ice spikes at the lake are taller, and their feet are so wide that each runs into the next.
- **Changed:** the way from the lake to Zone 4 is closed for now: the ice cliffs run on without a gap. Thawing the lake does not open Zone 4, and the banner no longer says so.

## 0.8.38 · 2026-12-24 · Milestone 8b: the ice lake (I4)
- **Added:** Zone 3 is one big frozen lake you mine down and destroy, 30 studs deep: dark clear ice with white cracks, frosted ridges, and turquoise where you cut into it.
- **Added:** ice walls about as high as the trees stand around the lake, with a small gap to walk in through. Five huge ice spikes, thick at the wall and sharp at the tip, curve in over the lake.
- **Added:** Zone 3 has a cloudy sunset: a low sun ahead of you that glints on the ice under a glowing overcast sky. After the thaw the clouds open a little.
- **Added:** walk against the wall of a pit and you climb out of it.
- **Added:** when the lake is thawed, shallow melt water gathers on its floor, and the way to Zone 4 opens. No price any more.
- **Changed:** Zone 3 prices fit the new zone: Lake Egg 50K, Snowplow 350K, Thermite 90K.
- **Changed:** Zone 4 lies further back, and so does the glacier on the horizon.
- **Removed:** the last AI-generated ice models on the map.

## 0.8.37 · 2026-12-24 · Milestone 8b: sounds
- **Added:** ice sounds: it sizzles while you melt it, cracks as the cracks grow, and breaks. Castle windows shatter; a tower snaps loose with a deep crack and lands with a crash. You hear them from where they happen.
- **Added:** each tool has its own sound while it is on. The Lava Cannon and Plasma Drill also have shots. You hear other players' tools too.
- **Added:** sounds for pickups, selling, buttons, messages, hatching, events, icicle warnings, thermite, the finale's rumble and its wave.
- **Fixed:** the thermite blast is timed to the landing, not the throw.

## 0.8.36 · 2026-12-24 · Milestone 8b: ice that cracks, a castle of ice blocks and livelier steam
- **Added:** cracks spread over the ice from the spot you aim at and grow while you keep melting, in every zone.
- **Added:** ice shows its damage: whole, cracked, then badly cracked before it breaks. The ice around a hole cracks too, and so do the castle's windows, pillars and towers. The cracks are white and don't glow.
- **Changed:** the castle looks built from big frosted blocks of ice instead of plain ice.
- **Changed:** steam is never twice the same: plumes, quick wisps, slow clouds and side puffs, with now and then a jet. Each tool makes its own amount.

## 0.8.35 · 2026-12-24 · Milestone 8b: the ice palace, built from free models
- **Changed:** the castle in Zone 2 is built from free Creator Store models now: a cluster of slender Gothic spires, four belfries with a light inside, a tall pointed gate, and walls of pointed windows between pillars with pinnacles.
- **Changed:** it breaks in real pieces. A window goes first, then its pillars. Cut through the foot of a tower and the whole tower comes down and shatters. Pieces turn paler while you wear them down.
- **Changed:** clean, pale ice with fine bumps. The carved texture that looked stretched is gone.
- **Changed:** the feet of towers are tougher, because everything above falls with them. HP and shards of the castle stay the same.

## 0.8.34 · 2026-12-24 · Milestone 8b: an ice palace, storybook trees and no more blue pattern
- **Changed:** the castle is now a tall ice sculpture: slender eight-sided towers with needle spires around a stepped centre tower, 188 studs high, with a pointed gate and niches. Carved ice with ribs and arches, cold white windows, glowing ribs and crowns of ice needles. The gold trims, flags and banners are gone.
- **Changed:** all pines and bushes in Zone 2 use free Creator Store models now: layered branches with green edges under thick snow.
- **Fixed:** the blue crack pattern on ice you are melting is gone, in Zones 1 and 2. Ice only gets paler and sinks in.
- **Fixed:** Aurora Night no longer makes ice blindingly bright.
- **Fixed:** the castle gets fewer decorations when Low Performance switches on after it was built.

## 0.8.33 · 2026-12-24 · Milestone 8b: a bigger, carved castle and a cartoony forest
- **Changed:** the ice castle is about one and a half times as tall (158 studs) and wider, with flat, sharp faces like carved ice. It stands on a slab of ice with a ramp, and has slanted supports, battlements and gold ledges.
- **Changed:** the castle's lower ice is much tougher and holds up more, so cutting at its feet no longer brings it down quickly. 55,000 HP (was 40,000) and more shards.
- **Changed:** Zone 2 is bigger. Zones 3 and 4 moved back by 96 studs to make room.
- **Changed:** new chunky, snow-capped trees and bushes instead of the realistic spruces and ferns.
- **Changed:** a darker dusk in Zone 2, so the castle's glow stands out. Each zone's light now starts at the wall in front of it.
- **Added:** soft snowfall in Zone 2 until it is thawed.

## 0.8.32 · 2026-12-24 · Milestone 8b: the ice castle in the forest (I3)
- **Added:** Zone 2 is one big glowing ice castle you break: ten towers and a tall spire, an outer wall with a gate, and a keep with glowing crystals in its hall. Warm windows, gold trims, banners and flags fall and shatter when the ice behind them goes.
- **Changed:** the forest is new. Cliffs with frozen waterfalls surround it, then spruces of 50 to 90 studs, ferns, rocks and glowing mushrooms. A stone path leads to the castle in a snowy clearing with drifting lights.
- **Changed:** Zone 2's light is an enchanted dusk; it turns golden when the zone is thawed.
- **Changed:** thawing Zone 2 opens the way to Zone 3. The 2.1M gate price is gone. Zone 2 event rewards went down to match the new income.

## 0.8.31 · 2026-12-24 · Milestone 8b: Zone 1 around the wave (I2)
- **Changed:** Zone 1 shards sell for 2 Meltwater each instead of 1, so you walk to the deposit less often. Blowtorch 130 (was 120), Frozen Egg 200 (was 120), bicycle 500 (was 300). Zone 1 event, quest and gift rewards went up to match.
- **Added:** two tutorial steps: bring down the ship, then destroy 90% of the wave. The tutorial sends you to the deposit when your backpack is full, says how much you still need for an upgrade, and makes the Shop button throb when you can afford one.
- **Changed:** the first penguin stands deeper in the ice, so you have to dig for it.
- **Added:** the wave rumbles and drops crystals at 25, 50 and 75%. At the end the melted ice rolls over the beach as a wave, the sky clears, and a card shows your time and how much of the ice you broke.
- **Added:** a crashing ship shakes the view. No shaking if your device is set to reduced motion.
- **Added:** for testing in Studio, the Workspace attribute `TestNewPlayer` starts everyone as a new player without touching real saves.

## 0.8.30 · 2026-12-24 · Milestone 8b: the shore becomes a glacier bay
- **Added:** ice cliffs with frozen waterfalls and snowy ledges close both sides of Zone 1, from the sea to the forest. You can't climb or walk out.
- **Changed:** the beach fades from snow to frosted sand to wet sand at the water, instead of a hard edge.
- **Changed:** Zone 1's sky and light: a low warm sun breaks through rosy storm clouds, with long blue shadows. It replaces the flat grey sky.
- **Changed:** ice chunks are upright crystal clusters with facets, a sparkle and a soft light. Flying splinters have new shapes too.
- **Changed:** fewer, better-placed igloos, snowmen and snow piles. The rest are kept in ServerStorage.OldDetail.

## 0.8.29 · 2026-12-24 · Milestone 8b: clearer ice, a wider wave, real ice shards
- **Changed:** the wave is one and a half times as wide.
- **Changed:** the ice looks clear and lit from inside. You can see the frozen penguins as dark shapes in it.
- **Added:** see-through icicles under the wave's lip. They fall when you break the ice above them.
- **Changed:** ice shows cracks and sinks in before it breaks. Everything that flies off, falls down or lies on the ground is a pointed ice crystal now, not a block.
- **Changed:** the Lighter, Blowtorch and Solar Lens are 35 to 47% weaker on the wave.

## 0.8.28 · 2026-12-24 · Milestone 8b: the giant frozen wave (I1)
- **Added:** Zone 1 is now a giant wave, frozen as it crashed onto the beach, with a ship stuck in its crest and penguins inside.
- **Changed:** melting is destruction. Hits crack the ice and knock out whole pieces, shards fly, and ice that nothing holds up crashes down. You can dig tunnels and walk through them.
- **Changed:** the Plasma Drill fires single shots that bore straight through. Thermite blows a bigger hole. Ice chunks land close to you.
- **Added:** break enough ice under the ship and it crashes onto the beach, where it stays.
- **Removed:** snow that melts. Snow is normal ground now.

## 0.8.27 · 2026-12-24 · Milestone 8b: every tool melts in its own way (C1)
- **Added:** tool shapes on snow and ice. Lighter: a wide, shallow sweep. Blowtorch: a narrow, deep hole that is strong on ice. Solar Lens: grows hotter while you hold it on one spot. Flamethrower: a wide cone. Plasma Drill: a long tunnel. Lava Cannon: lobs one shot a second that leaves a crater.
- **Changed:** Thermite leaves a crater, and it melts when it lands instead of when you throw it. You now see other players throw from where they stand.
- **Changed:** the shop says in one line what each tool is good at, and how much it melts a second.
- **Fixed:** owning five or six tools broke switching tools (a Roblox limit on the length of a text).
- **Added (Studio only):** a Debug button that lends you every tool and Thermite. Your save keeps your own.

## 0.8.26 · 2026-12-24 · Milestone 8b: overcast shore, softer melting, more steam
- **Changed:** Zone 1 has an overcast, cloudy sky with soft grey light and soft shadows. The other zones and Aurora Night keep their own sky.
- **Changed:** melting settles over 0.9 seconds (was 0.65), and snow changes colour in 16 small steps (was 10).
- **Changed:** the server redraws melting snow quickly only near a player, so Roblox resends the ground less often.
- **Changed:** more steam while melting, in a cooler shade that shows against the snow.

## 0.8.25 · 2026-12-24 · Milestone 8b: melting rebuilt, no more flicker
- **Fixed:** the flicker while snow melts. The server and your device were both drawing the same snow; now your device draws it on every frame.
- **Changed:** melting is a soft animation that settles about 0.65 seconds after the last hit. The middle of a spot sinks fastest, so a smooth bowl forms.
- **Changed:** snow and ice turn bluer in many small steps instead of swapping textures (this replaces the slush and cracked ice looks), and uncovered ground fades in from frosty instead of popping in.
- **Changed:** shorter tool ranges: Lighter 7, Blowtorch 9, Solar Lens 12, Flamethrower 14, Plasma Drill 18, Lava Cannon 22 (was 10, 13, 16, 20, 25, 32). On snow and ice terrain, height hardly counts, so a sinking spot stays in reach.
- **Changed:** steam is slightly bigger.
- **Changed:** Zone 1 has 2,000 HP (was 2,300) and the Blowtorch costs 120 (was 160). The numbers of 0.8.24 would have made the zone take about 16 to 19 minutes.

## 0.8.24 · 2026-12-24 · Milestone 8b: flat ground, weaker starting tools, lighter steam
- **Fixed:** the ground no longer seems to bend and move next to melting snow. The slope at the edge now looks like slush, and the ground stays flat.
- **Changed:** tool range now grows with every tool: Lighter 10, Blowtorch 13, Solar Lens 16, Flamethrower 20, Plasma Drill 25, Lava Cannon 32 (was 14, 20, 30, 18, 22, 40). This also counts in Zones 2 to 4.
- **Changed:** each tool melts a wider patch of snow than the one before. The Lighter and Blowtorch are weaker on snow (3 and 12 HP a second, was 4 and 18), and upgrades make a spot melt at most 1.5 times faster.
- **Changed:** to keep Zone 1 about as long, its snow and ice have 2,300 HP (was 2,740) and the Blowtorch costs 160 (was 250).
- **Changed:** steam is smaller and more see-through, and the flame's light no longer washes out the snow.

## 0.8.23 · 2026-12-24 · Milestone 8b: melt by holding, better steam and snow
- **Changed:** one tap only melts a little. A spot melts away while you keep the tool on it: about 2 seconds with the Lighter, 1 with the Solar Lens. Tools stronger than that melt a wider patch instead of a faster one.
- **Changed:** melting is smooth on every frame near you, not in small steps (off in Low Performance).
- **Changed:** new steam: white, curling plumes that rise and drift, with low mist around the spot.
- **Added:** snow glints in the sun, wind lifts thin veils of powder off it, and it lies in wind-shaped drifts (glints and powder are off in Low Performance).
- **Fixed:** the first person camera jerked when jumping while moving, most of all when the server corrected the jump.
- **Fixed:** melting no longer stops because the snow you aim at sinks slightly out of reach.

## 0.8.22 · 2026-12-24 · Milestone 8b: smoother melting and better snow
- **Changed:** new snow texture: soft white powder instead of the dark, streaky one.
- **Changed:** melting is gradual. A spot sinks smoothly over 0.8 to 2.6 seconds depending on the tool, instead of dropping with each hit.
- **Added:** the more a spot melts, the wetter, bluer and darker it looks: snow turns to slush, ice deepens and cracks. The ice blocks in Zones 2 to 4 fade smoothly and turn bluer too.
- **Fixed:** the camera jerked at the start and end of every jump in first person.

## 0.8.21 · 2026-12-23 · Milestone 8b: Zone 1 fits together
- **Changed:** new Zone 1 prices, because it is now played once: Blowtorch 250, Frozen Egg 120, Bicycle 300.
- **Changed:** in a party, thawing Zone 1 pays each player about as much as playing alone.
- **Added:** the tutorial has you free the penguin near the camp. It guards your first frozen egg.
- **Added:** a gold mark on the melt bar shows where the finale starts.
- **Changed:** in first person your pets fly ahead of you, so you can see them.
- **Fixed:** owning many tools and passes could go over Roblox's limit for player data on screen.

## 0.8.20 · 2026-12-23 · Milestone 8b: thawing the shore for good
- **Added:** a finale. At 90% the rest of Zone 1 melts by itself in about 7 seconds, and everyone in the zone shares the payout.
- **Added:** frozen penguins: one near the camp and a colony inside the ice mound. They break free, waddle to the sea, and one follows you home as a pet.
- **Changed:** the way to the Frozen Forest is an ice wall that melts when Zone 1 is thawed. It costs no Meltwater, and it opens for everyone.
- **Changed:** Zone 1 stays thawed instead of freezing again after 10 seconds.
- **Added:** small leftover patches melt by themselves and still pay, and a soft glow shows where to melt next after 10 seconds without melting.

## 0.8.19 · 2026-12-23 · Milestone 8b: first person and better melting
- **Added:** first person is the main view, with your arm and tool in front of you. The hand reaches forward and moves while you melt. Settings (or V) offers third person; riding always uses it.
- **Added:** models for all six tools, real flames and beams, and an arm pose that other players see.
- **Changed:** tools melt only what the crosshair points at, never the nearest thing. Hits are smaller and more frequent at the same strength, and the Lighter reaches a little further (14 studs).
- **Added:** new snow and ice textures, cracks in ice that is about to break, wet ground that dries, more steam, meltwater and crumbs, and chunks that tumble and bounce.
- **Added:** on touch, dragging the Melt button turns the camera. With a mouse, M frees the cursor for the menus.

## 0.8.18 · 2026-12-23 · Milestone 8b: the shore
- **Added:** a beach with a camp, dock and sea with icebergs; snowbanks, a forest edge and the glacier's peak in the distance. Players start facing it.
- **Added:** sand, grass, a rowing boat, driftwood, shells, rocks and flowers to uncover under Zone 1's snow.
- **Fixed:** thin snow no longer pops away; it thins out smoothly onto the ground.
- **Changed:** cheaper scenery models, about 60% fewer triangles in the view from the beach.

## 0.8.17 · 2026-12-23 · Milestone 8b: Zone 1 melts smoothly
- **Changed:** Zone 1 is one smooth snowfield with an ice mound, made of terrain, instead of 400 blocks. You sweep or carve wherever you aim. Zones 2 to 4 still use blocks.
- **Changed:** melting in Zone 1 drops snow clumps and ice chunks that merge into fewer, bigger ones, instead of small shards. A full clear pays the same as before.
- **Added:** pets, vehicles, Thermite, Blizzards and the refreeze work on the new snow and ice.

## 0.8.16 · 2026-12-23 · Milestone 8b: terrain test passed
- **Design:** live terrain passed on a real phone (58 fps, 0.19 s delay), so the glacier keeps free carving. Melted ice will drop chunks you pick up and sell. Better snow and ice materials and effects are part of task B3.

## 0.8.15 · 2026-12-23 · Milestone 8b: live terrain test
- **Design:** the overhaul plan is approved and is now Milestone 8b.
- **Added:** a standalone terrain test place that measures frame rate, melt delay, network and memory on a phone (`docs/PLAYTEST_A1.md`). The game itself is unchanged.

## 0.8.14 · 2026-12-23 · Overhaul plan
- **Design:** proposed plan for the map, terrain and melting overhaul (`docs/PLAN_OVERHAUL.md`). No code changed; waiting for approval.

## 0.8.13 · 2026-12-23 · Milestone 8: UI art pass
- **Changed:** menu bar cut to Shop, Pets, Rewards, Quests plus Rides and More pop-ups; panels no longer cover the menu bar (menu hides on short screens while a panel is open).
- **Added:** right-side offer tiles (next game pass, Boosts and packs).
- **Changed:** one cartoon-and-snow UI style for all panels, buttons, text and cards (UiSkin), plus a new loading screen and teleport screen. Placeholder 3D models are not part of this change.

## 0.8.12 · 2026-12-23 · Milestone 8: mobile UI pass
- **Changed:** HUD buttons no longer overlap on phones: one wrapping menu row, a fixed left stack, a tutorial panel that moves with the screen shape, and portrait support.

## 0.8.11 · 2026-12-23 · Milestone 8: sound system
- **Added:** the sound system (Audio API): effects, zone music with cross-fade, volumes from the Settings panel. Audio ids are still empty in `SoundConfig`, so the game is silent until they are chosen.

## 0.8.10 · 2026-12-23 · Milestone 8: settings and leaderboards
- **Added:** a Settings panel (music and sound volume, Low Performance Auto/On/Off), leaderstats in the player list, and a Top Melters board in the Lobby. Saves gain `Settings`.

## 0.8.9 · 2026-12-23 · Milestone 8: tutorial
- **Added:** a four-step tutorial for new players (melt, sell, first upgrade, hatch a pet) with a guided arrow, a guaranteed first egg, and first-session analytics funnel steps. Saves gain `Tutorial`.

## 0.8.8 · 2026-12-23 · Milestone 8: codes
- **Added:** a Codes box to redeem promo codes (once per player), and a "Next update" line in the Lobby. Saves gain `Codes`.

## 0.8.7 · 2026-12-23 · Milestone 8: quests
- **Added:** 3 daily and 2 weekly quests (melt, sell, earn, events, eggs) with Meltwater rewards, a Quests button and panel. Saves gain `Quests` and two new stats.

## 0.8.6 · 2026-12-23 · Milestone 8: daily rewards
- **Added:** a daily login streak (7-day cycle, VIP doubles it, day 7 adds a boost) and playtime gifts every few minutes, with a Rewards button and panel. Saves gain a `Daily` field.

## 0.8.5 · 2026-12-23 · Milestone 8: VIP pass
- **Added:** the VIP pass now gives a gold [VIP] chat tag in the Lobby and the Game, and a VIP lounge in the Lobby with a door only VIPs can walk through. The daily gift comes with the daily rewards (task 7).

## 0.8.4 · 2026-12-23 · Milestone 8: paid eggs
- **Added:** the Premium Frozen Egg in the Store tab, with its odds shown before you can buy, blocked for accounts that cannot buy paid random items.

## 0.8.3 · 2026-12-23 · Milestone 8: boost products
- **Added:** 15-minute 2x Melt, Shards and Egg Luck boosts you can buy (stack by adding time, saved across rejoin) and a boost timer row at the top of the screen.

## 0.8.2 · 2026-12-23 · Milestone 8: behaviour passes
- **Added:** the Auto-Sell pass (sells from anywhere when the backpack is full) and the Auto-Melt pass (the tool fires while you aim; a toggle on touch and gamepad).

## 0.8.1 · 2026-12-23 · Milestone 8: stat passes
- **Added:** the 2x Meltwater, Giant Backpack, Super Magnet and +3 Pet Slots passes now take effect.

## 0.8.0 · 2026-12-23 · Milestone 8: monetization framework
- **Added:** passes and products config, safe purchase handling (repeat-proof receipts), a Store tab in the shop and Studio test grants. Saves gain a `Receipts` field. No pass or product has an effect yet (tasks 2 to 6).

## 0.7.13 · 2026-12-23 · Milestone 7 closed
- **Done:** all eight launch events, the two zone events and the event and boost framework are in and playtested by the user.

## 0.7.12 · 2026-12-23 · Playtest feedback
- **Changed:** the supply crate is opened with a prompt instead of melted; the Penguin Thief is faster (14).
- **Added:** a Low Performance toggle in the Debug panel to help track a jump stutter near ice (not yet reproduced).

## 0.7.11 · 2026-12-23 · Milestone 7: playtest tools
- **Added:** a Studio-only Debug panel for testing events, and the playtest guide `docs/PLAYTEST_M7.md`.

## 0.7.10 · 2026-12-23 · Milestone 7: Event balance
- **Changed:** event rewards now scale with the zone's income (1 to 3 minutes of melting) instead of a flat block count; boost loot shortened.

## 0.7.9 · 2026-12-23 · Milestone 7: Creature thaw
- **Added:** the creature thaw zone event (tools drive thawed creatures back, helpers are paid, a creature can be tamed once per save). Saves gain a `TamedCreatures` field.

## 0.7.8 · 2026-12-23 · Milestone 7: Zone events and Yeti abduction
- **Added:** zones now run an event when they reach 100% melted, before refreezing; the Yeti abduction (top melter caged, party melts them free for a boost and a crown).

## 0.7.7 · 2026-12-23 · Milestone 7: Fall through the ice
- **Added:** the Fall through the ice event for Zone 3 (a player is held in an ice shell; teammates melt them free, or they melt out alone).

## 0.7.6 · 2026-12-23 · Milestone 7: Blizzard, Aurora Night, new sky and lighting
- **Added:** the Blizzard and Aurora Night events.
- **Changed:** the sky and lighting of every zone (Realistic lighting, clouds, warm sun and cool bounce light, reflective ice).

## 0.7.5 · 2026-12-23 · Milestone 7: Penguin Thief
- **Added:** the Penguin Thief event (it steals a fifth of the top carrier's shards; catch it for a bonus; the shards always come back).

## 0.7.4 · 2026-12-23 · Milestone 7: Elf supply drop
- **Added:** the Elf supply drop event (a parachuting crate; the player who breaks it open wins a boost, an egg or shards).

## 0.7.3 · 2026-12-23 · Milestone 7: Golden Glacier
- **Added:** the Golden Glacier event (a giant gold block the party melts together; the reward is split by damage share).

## 0.7.2 · 2026-12-23 · Milestone 7: event banner
- **Added:** the event panel (name, goal, countdown), a marker over the event spot and a result banner.

## 0.7.1 · 2026-12-23 · Milestone 7: event and boost framework
- **Added:** the event framework (`EventConfig`, `EventService`: a random event every 3 to 5 minutes once events exist, one at a time, with reward helpers) and `BoostService` (timed melt, shard, egg luck and egg find multipliers for a player or the server). No real event is built yet; a Studio-only test event and force command are there for testing.

## 0.6.11 · 2026-12-23 · Milestone 6 closed
- **Changed:** milestone 6 is closed. Its playtest (reach Zone 4, ride the vehicles, use the new tools, phone check) was deferred by the user's call and moved to Parked in `NOW.md`.

## 0.6.10 · 2026-12-23 · Milestone 6: the ice world
- **Added:** an ice-world map: snow ground with a different surface per zone, a ring of ice mountains, and richer scenery in all four zones (10 free Creator Store models). A sky and lighting mood per zone that blends as you walk, a Credits panel and `docs/CREDITS.md`, and an automatic Low Performance mode for weak phones.

## 0.6.9 · 2026-12-23 · Milestone 6: zone scenery
- **Added:** pines beside Zone 2, ice pillars beside Zones 3 and 4 (two free Creator Store models, scripts removed). Saved in the Game place, not in Git.

## 0.6.8 · 2026-12-23 · Milestone 6: zone hazards
- **Added:** falling icicles in Zone 2, thin-ice patches in Zone 3 and crevasses in Zone 4. A hit only slows you for a few seconds. Placeholder looks.

## 0.6.7 · 2026-12-22 · Milestone 6: Thermite grenade
- **Added:** the Thermite grenade (Zone 3, 400K Meltwater, bought once). Throw with G, gamepad X or its button; 8 second cooldown; the server damages every block within 14 studs for half its max HP. Placeholder arc and blast effect.
- **Changed:** the vehicle buttons moved to a row under the Backpack panel, with the Thermite button as the fifth.

## 0.6.6 · 2026-12-22 · Milestone 6: ATV, Snowplow and Steamroller
- **Added:** the ATV (Zone 2, 60K, lane 9), Snowplow (Zone 3, 3M, lane 16) and Steamroller (Zone 4, 250M, lane 16, also wears down ice). The Snowplow has no passenger seat yet.

## 0.6.5 · 2026-12-22 · Milestone 6: Bicycle and snow blocks
- **Added:** snow blocks in every zone (35%, 30%, 20% and 10% of the blocks). They have 10% of an ice block's HP and drop a quarter of the shards. The Bicycle (Zone 1, 1,200 Meltwater) makes you 1.6x faster and the server plows every snow block in a 5-stud lane in front of it. Ice is never plowed. A Ride and Get off button sits under the Pets button.
- **Changed:** egg values (found eggs, luck, paid-egg restriction) are now attributes on a `Player.EggData` folder, and vehicle values are on `Player.VehicleData`, because the Player's own attributes reached the 1024-byte limit.

## 0.6.4 · 2026-12-22 · Milestone 6: balance pass for zones 2 to 4
- **Changed:** the Zone 3 and Zone 4 gates cost 2.1M and 200M Meltwater (were 30K and 300K), the Flamethrower, Plasma Drill and Lava Cannon deal less damage and cost 150K, 1B and 10B, and the Lake and Glacier eggs cost 3.3M and 320M. A model says each zone now takes about 15 minutes (it took under 2 before).
- **Added:** the balance model, in `docs/balance/`.

## 0.6.3 · 2026-12-22 · Milestone 6: Plasma Drill and Lava Cannon
- **Added:** the Plasma Drill (bores through a line of blocks behind the target at 75%) and the Lava Cannon (huge 16-stud blast at 60%), both Zone 4 tools. Piercing is done on the server.
- **Not yet:** Thermite grenades.

## 0.6.2 · 2026-12-22 · Milestone 6: Solar Lens and Flamethrower
- **Added:** the Solar Lens (long range, 60 HP/s, unlocked at Zone 2) and the Flamethrower (600 HP/s, also burns neighbouring blocks at half power within 9 studs, unlocked at Zone 3). Tools can now have a splash; it is done on the server.
- **Changed:** pets and tools now share one damage and break routine in `IceService`.
- **Not yet:** Thermite grenades, Plasma Drill, Lava cannon, the balance pass.

## 0.6.1 · 2026-12-22 · Milestone 6: Zone 3 and Zone 4
- **Added:** Ice Lakes (Zone 3) and Glacier Fields (Zone 4) as placeholder zones, each with a gate, base deposit and Thaw Station, plus the Lake Egg and Glacier Egg and three new pets (Seal Pup, Baby Sabertooth, Baby Mammoth). It is all config; no service code changed.
- **Note:** zones 3 and 4 are not realistically playable until the new tools and the balance pass land (next tasks).

## 0.5.6 · 2026-12-22 · Milestone 5 closed
- **Design:** milestone 5 (Pets) is done. Its playtest and phone check were deferred by the user's call and are listed under Parked in `docs/NOW.md`.

## 0.5.5 · 2026-12-22 · Milestone 5: merging
- **Added:** merge 5 of the same pet (same species and rarity, not Golden) into one Golden pet that melts at 2x. A Merge row appears at the top of the Pets panel when you have enough. The server picks unequipped pets first and keeps the Golden in an equipped slot if one was used.

## 0.5.4 · 2026-12-22 · Milestone 5: paid-egg policy check
- **Added:** a per-player PolicyService lookup for paid random items (`PaidEggsRestricted`, `EggService.CanSellPaidEggs`). Failure counts as restricted. Eggs are still Meltwater only, so nothing changes for players yet.

## 0.5.3 · 2026-12-22 · Milestone 5: eggs and Thaw Stations
- **Added:** frozen eggs found while melting (1% a block, tool or pet), a Thaw Station in each zone, and an egg panel that shows the odds of every pet as percentages before you thaw. Thaw a found egg for free or buy one with Meltwater; the roll is on the server.
- **Added:** `EggOdds` config (one source for the shown odds and the roll), `EggService`, `EggController`, `Eggs` in the save.
- **Not yet:** the PolicyService check for paid eggs, merging.

## 0.5.2 · 2026-12-22 · Milestone 5: pet models and auto-melt
- **Added:** equipped pets follow you as placeholder models and melt nearby ice on the server (nearest blocks within 26 studs, power per rarity and Golden). Their hits break blocks, drop shards and count for the owner exactly like the tool.
- **Added:** `IceService.DamageBlock`, the `PetHit` event for hit effects, and `PetsWorldController`.
- **Note:** pets can out-melt the tool right now; the egg and balance work will tune it.

## 0.5.1 · 2026-12-22 · Milestone 5: pets, save data and equip slots
- **Added:** `PetConfig` (5 rarities, the first 4 pets, 3 equip slots, Golden 2x), pets in the save, `PetService` with Equip and Unequip remotes, and a Pets button and panel.
- **Design:** a pet's rarity is rolled per pet inside its species' range.
- **Not yet:** eggs, pets appearing in the world and auto-melt, merging.

## 0.4.6 · 2026-12-22 · Milestone 4 done
- **Done:** Lobby and parties: party pads, teleport to a private Game server, reconnect, Roblox Party grouping and party-size ice HP.
- **Deferred:** the two-player playtest, by the user's call. The cases are listed in NOW.md under Parked. Everything was tested with one player or hand-made data only.

## 0.4.5 · 2026-12-22 · Milestone 4: party size scaling
- **Changed:** when a party arrives in the Game, every zone refreezes once at the party's size, so ice HP is solo HP x (1 + 0.6 x (size - 1)). Shards per block are unchanged.
- **Added:** `ZoneConfig.GetEventSeconds` and `PartyEventTimeScale` for event timers to use in milestone 7.

## 0.4.4 · 2026-12-22 · Milestone 4: Roblox Party grouping
- **Added:** players who joined through Roblox's Party feature are put on the same pad: when one takes a pad, the rest of their party are moved on as far as there is room. They also skip the Friends only check for their own party's host.
- **Not yet tested:** with a real Roblox party (needs Studio's Party Simulator). Solo play is unchanged.

## 0.4.3 · 2026-12-22 · Milestone 4: reconnect
- **Added:** a player who disconnects from a party can rejoin it from the Lobby. The Game server records its party per member in a MemoryStore (refreshed every 30 s, gone 90 s after the server ends); the Lobby offers a "Rejoin your party" button while a record exists and teleports the player back to the same reserved server.
- **Not yet tested:** the whole loop with a real arrival, and with two players.

## 0.4.2 · 2026-12-22 · Milestone 4: teleport
- **Added:** `PartyTeleportService` (Lobby): a launched party is moved to its own reserved server of the Game place in one `TeleportAsync` call, with the party details as teleport data. One retry, then a banner.
- **Added:** `ArrivalService` (Game): reads and checks that teleport data and publishes `PartyId` and `PartySize` on Workspace.
- **Added:** `GameInfo.PlaceIds` for the Lobby and Game places.
- **Tested:** a real Studio test teleport from the Lobby into the Game place carried the party data. Two-player teleport and the Game place side with the new scripts are still untested.

## 0.4.1 · 2026-12-22 · Milestone 4: party pads
- **Added:** `PartyConfig`, the Lobby's `PartyService` and `PartyController`. Eight pads (parties of 1 to 8) stand in a row in front of the spawn. Step on one to start or join a party; the host picks Open or Friends only, can kick members and can start early; a full pad launches after 10 seconds. Stepping off leaves.
- **Added:** a party panel with the members, the countdown and the host's buttons, plus banners for refusals.
- **Not yet:** the teleport (a launch just returns the party to the spawn), reconnect, Roblox Party grouping. Only solo play was tested; the multi-player rules need two players.

## 0.3.9 · 2026-12-22 · Milestone 3 done
- **Done:** Upgrades and progression: the 6 upgrades, tool levels, shop, placeable deposits, Zone 2 and its gate, Refreeze, balance pass, and Server Authority with Move Speed.
- **Deferred:** the timed playtest and the phone and touch check, by the user's call. They are listed in NOW.md under Parked.

## 0.3.8 · 2026-12-22 · Milestone 3: balance pass
- **Changed:** Zone 1 blocks drop 4 shards instead of 2 (`ShardsPerHp` 0.4). Zone 2 sells at 12x instead of 6x, so it pays about 9x Zone 1 per HP.
- **Why:** a fresh save took about 35 minutes (modelled) to afford the 2,500 gate; it is now about 17, inside the design's 10 to 20 minutes.
- **Not changed:** gate price, tool and upgrade prices. The playtest task times it for real.

## 0.3.7 · 2026-12-22 · Milestone 3: Refreeze
- **Added:** RefreezeService and a Refreeze tab in the shop. After unlocking Zone 2 you can refreeze: Meltwater, tools and zone unlocks reset, upgrades are kept, and every refreeze adds +50% to sell value for good. It takes two steps (Refreeze, then Confirm refreeze); the server checks both and the confirm expires after 15 seconds.
- **Added:** `ToolService.Reset` and `ZoneAccessService.Reset`.
- **Design:** Backpack contents are kept through a refreeze.

## 0.3.6 · 2026-12-21 · Milestone 3: Zone 2 and the gate
- **Added:** Zone 2, Frozen Forest, in `ZoneConfig` (16×16 blocks, 90 HP, 9 BlueIce shards per block, sell multiplier 6) with its own base deposit. Its ice field is built at server start like Zone 1.
- **Added:** ZoneAccessService. The save now has `HighestZone`. A placeholder gate at the edge of Zone 2 unlocks it for 2,500 Meltwater (hold E at the pedestal); the server checks the price and saves at once. Melting in a locked zone is refused with a banner. Tools use `HighestZone` for their unlock zone.
- **Added:** `Notice` remote and NoticeController for one-player banners from the server.
- **Changed:** The HUD melt bar shows the zone nearest to the player.
- **Fixed:** A shard now sells for the multiplier of the zone that drops it, not of the deposit it is sold at, so carrying Zone 1 shards to a Zone 2 deposit can't be exploited.
- **Design:** Zone 2's price and numbers are start values; the balance pass tunes them.

## 0.3.5 · 2026-12-21 · Milestone 3: placeable deposits
- **Added:** `PlaceDeposit` and `PickUpDeposit` remotes in DepositService. You can have as many deposits out as your Deposit Slots (1 at the start, up to 4). The server picks the spot from your character, keeps deposits 18 studs apart and 3 studs clear of the ice field, and removes your deposits when you leave. Anyone can sell at a placed deposit. They are not saved.
- **Added:** DepositController with "Place deposit n/m" and "Pick up" buttons under the Shop button (placeholder looks).
- **Added:** Placeable-deposit tuning in `EconomyConfig` (spacing, field margin, pick-up range).

## 0.3.4 · 2026-12-21 · Milestone 3: shop UI
- **Added:** ShopController, a phone-first shop with placeholder looks. A "Shop" button on the left edge (or the B key) opens a panel with an Upgrades tab (level, current > next value, price, Buy) and a Tools tab (Buy, Level up, Equip). Buttons grey out when you can't afford them or the item is maxed. Refusals from the server show as a banner.
- **Design:** The art and button style pass for the shop waits for milestone 8, like the rest of the UI.

## 0.3.3 · 2026-12-21 · Milestone 3: tool levels
- **Added:** `LevelUpTool(toolId)` remote in ToolService. The server checks that you own the tool, it isn't at max level (10) and you can pay, then spends Meltwater, raises the level and saves at once. Higher levels already add damage when melting.
- **Added:** `ToolLevel_<Id>` player attributes (0 = not owned) for the shop.

## 0.3.2 · 2026-12-21 · Milestone 3: Server Authority and Move Speed
- **Changed:** Server Authority is on for the Game place (`Workspace.AuthorityMode = Server`). This also turns on StreamingEnabled and the other Server Authority prerequisites. Saved to Roblox, not published.
- **Added:** `MoveSpeedSimulation` (shared) and MovementService (server). The Move Speed upgrade now sets the Character Controller Library's `BaseMoveSpeed`, predicted on the client and authoritative on the server. A speed hack can't beat it.
- **Design:** Melt, pickup and tools still work with Server Authority on in a solo playtest. Multi-player latency testing is still to do.

## 0.3.1 · 2026-12-21 · Milestone 3: UpgradeService
- **Added:** UpgradeService with a `BuyUpgrade(upgradeId)` remote. The server checks the id, the max level and the price, spends Meltwater, raises the level and saves straight away. Buying is rate limited per player.
- **Added:** Player attributes `Upgrade_<Id>` (level) and `Value_<Id>` (current value) for the shop and HUD. Saved levels are clamped to the config on load.
- **Fixed:** Backpack capacity now updates the moment Backpack Size is bought. Melt Power, Mining Yield and Pickup Range already read the level when used.
- **Design:** Server Authority change request: Do now. Move Speed and the movement approach are decided as their own task before Move Speed is applied. Deposit Slots only stores its level until placeable deposits exist.

## 0.2.11 · 2026-12-21 · Milestone 2 done: mobile check
- **Fixed:** HUD text was too small on phones in landscape. The HUD now scales with the screen's short side and never below 0.9, and the backpack and melt labels are a little larger.
- **Fixed:** In portrait, the melt bar overlapped the Meltwater panel. It now stacks under the panel in portrait, and banners sit lower and wider to match.
- **Design:** Checked on an iPhone 17 Pro (landscape and portrait) and a Galaxy A06 in Studio's device emulator. The touch Melt button melts while held, and the Swap button shows once you own two tools and switches them.
- **Design:** Milestone 2 (Core melt and inventory) is done. Milestone 3 (Upgrades and progression) is next.

## 0.2.10 · 2026-12-21 · Milestone 2: playtest
- **Design:** Playtested the milestone 2 loop end to end in Studio: melt with a real mouse hold, collect, sell at the deposit, leave, check the stored save, rejoin. Progress was kept. No code changes.

## 0.2.9 · 2026-12-21 · Milestone 2: zone reset at 100%
- **Added:** ZoneEventService, a placeholder for the zone event. When a zone reaches 100%, everyone sees "Frozen Shore is fully melted! It refreezes in 10 seconds."; then leftover drops are cleared, the field refreezes from its template, anyone standing inside the field is lifted on top of the new ice, and "Frozen Shore has refrozen!" is shown. It can't trigger twice at once.
- **Added:** `Announce` remote for banners to every player, with an Info or Celebrate colour.
- **Added:** `ZoneService.GetFieldBounds`.

## 0.2.8 · 2026-12-21 · Milestone 2: basic HUD
- **Added:** HudController. Top-left: Meltwater (short numbers like 1.23K, with a pop when it goes up) and the backpack fill bar, which turns orange when nearly full and red when full. Top-centre: the zone's shared melt bar ("Frozen Shore · 5.0% melted"). Scales with screen height, phones first.
- **Added:** `Shared/Util/Format` for short numbers and percentages.
- **Changed:** Notification banners now sit below the melt bar.

## 0.2.7 · 2026-12-20 · Milestone 2: selling at the deposit
- **Added:** DepositService. Each zone has a base deposit pad beside the spawn; standing on it sells your whole backpack. The server checks who is on a pad 4 times a second, with a 1-second cooldown. Price per shard = shard value × zone multiplier × refreeze boost (+50% per refreeze). Uses `ServerStorage.DepositModel` if it exists, else a placeholder pad with a "SELL SHARDS" sign. Deposits are a list, ready for placeable deposits in milestone 3.
- **Added:** CurrencyService, the one place Meltwater changes (`Add`, `Spend`), keeping the `Meltwater` player attribute up to date. `Stats.ShardsSold` and `Stats.MeltwaterEarned` now count.
- **Added:** A green "Sold N shards for N Meltwater" banner after each sale, through the `Sold` remote.
- **Added:** EconomyConfig: refreeze sell bonus, deposit radius, timings and base deposit positions.
- **Changed:** ToolService spends Meltwater through CurrencyService.
- **Fixed:** The placeholder deposit no longer comes out rotated 90°.

## 0.2.6 · 2026-12-20 · Milestone 2: Backpack full message
- **Added:** Client NotificationController: banners at the top centre of the screen, either timed (`Show`) or pinned until removed (`Pin`/`Unpin`), sized for phones first.
- **Added:** BackpackController pins "Backpack full! Sell your shards at the deposit." while the backpack is full, and removes it when there's room again.

## 0.2.5 · 2026-12-20 · Milestone 2: shard drops and pickup
- **Added:** ShardService. Broken blocks drop `BlockHp × ShardsPerHp × Mining Yield` shards (2 per Zone 1 block at start), scattered around the block. Drops are server data only; `ShardsDropped`, `ShardsCollected` and `ShardsRemoved` remotes tell clients what to draw.
- **Added:** Server-side auto-pickup 5 times a second: any player within their Pickup Range collects a drop if their backpack has room; only part of a drop is taken when the backpack is nearly full. Drops despawn after 60 seconds, and late joiners see drops already on the ground.
- **Added:** InventoryService backpack basics: capacity from the Backpack Size upgrade, `Add`, `TakeAll`, and the `BackpackCount` and `BackpackCapacity` player attributes.
- **Added:** Client ShardController: shards pop out of the block, bob and spin on the ground, and fly to the player who collects them.
- **Changed:** ZoneConfig gained `DropShard`; ShardConfig gained `PickupTick`, `PickupDelay` and `ScatterRadius`.

## 0.2.4 · 2026-12-20 · Milestone 2: tools and melting
- **Added:** ToolService with `EquipTool` and `BuyTool` remotes (server-checked: owned, price, zone, switch cooldown). The equipped tool is shown in the right hand, from `ServerStorage.ToolModels` if a model exists there, else a placeholder. `EquippedTool` and `OwnedTools` player attributes.
- **Added:** Client ToolController using the Input Action System: `PlayContext` with Melt (mouse left / R2 / touch Melt button) and SwitchTool (Q / Y / touch Swap button). Aims at the block under the cursor, or the nearest block in range on touch and gamepad. Local flame beam while melting.
- **Added:** MeltEffectsController: blocks fade as they lose HP, steam on each hit and a burst on break, for every player's melting. Skipped particles with the `LowPerformance` attribute.
- **Changed:** Remotes are created through a shared server `Remotes` module. IceService sets `Hp` to 0 before removing a broken block so clients can tell a break from streaming. ToolConfig gained `SwitchCooldown`, `FlameColor` and `BeamWidth`.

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
