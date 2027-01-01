# Plan: story and cutscenes (Milestone 8c)

Written 2027-01-01. The story script is in `docs/STORY.md` (locked, except the final boss, which is a DRAFT).
Proposed as **Milestone 8c**, to start once milestone 8b's remaining systems are done (see "When to start").

Work like 8b: **one task per session**, stop at each **STOP** point so the owner can play it and decide, and log everything in `NOW.md` and `CHANGELOG.md` as usual.

---

## Ground rules for every phase

- **The script is data.** Every scene lives in `src/shared/Config/StoryConfig.luau`: shots, speaker, line, camera marker, length, and a Borrin version and a Ysolde version where they differ. No dialogue is hard-coded in scripts.
- **Placeholders first.** Build each scene with placeholder models and simple camera moves, so the owner can judge pacing early. Final models and polish come in phase S7 and milestone 8's art pass.
- **Every scene can be skipped** (C1 only after 5 s on first viewing). In a party, each player skips alone, and events and timers pause until the last player is done.
- **Comfort and maturity rules stay.** Nobody is hurt; hits only chill, push or slow. No game over. Content maturity: Minimal, Mild at most.
- **Melting is the damage.** Every boss is beaten by melting ice with HP: armour, anchors, masks, prisons.
- **Keep internal ids.** Tools keep their ids (the Star Heart is `SolarLens`), so saves don't break.
- **Check Roblox best practices** through the Studio MCP before each system (camera, input, audio, data).
- **Don't publish.** Saving is fine; publishing is the owner's call.

---

## When to start

Milestone 8b still has pets, vehicles, hazards, events and the glacier finale (I5d) open. Recommended order:

1. Finish 8b's C2 (pets, vehicles, hazards).
2. Start 8c phase S0 (story foundations).
3. Rebuild 8b's C3 events with the story in mind (Blizzard and Aurora Night become the Rime's weather in Zones 3 to 5).
4. **The glacier finale I5d becomes scene C21 ("Sunrise")**, so build it in phase S6, not before.

Ask the owner before reordering. (2027-01-01: the owner started S0 before vehicles and hazards.)

---

## Phases at a glance

| Phase | What it builds | Scenes | Est. sessions | Model |
|---|---|---|---|---|
| S0 | Story foundations: data, triggers, cutscene player, radio, Pip, relics, sky states | none | 3 to 4 | Opus |
| S1 | Act I: the ship, the wave, the beach, the two giants | C1 to C4 | 3 to 4 | Sonnet |
| S2 | Act II: the war in Frosthold, the betrayal, the Old Wood chase | C5 to C8 | 3 | Sonnet |
| S3 | Act III: the Ice Lake boss (two phases) and the violet sky | C9 to C11 | 4 to 5 | Opus, then Sonnet |
| S4 | The Hollow Way interlude, and Act IV: the Crystal Cavern | C12 to C17 | 4 | Sonnet |
| S5 | Act V up to the Queen: the stolen sky, the Staff, the Spear | C18 to C20 | 2 to 3 | Sonnet |
| S6 | The final boss and the ending (**waits for the owner to lock the boss**) | boss, C21 to C23 | 3 to 4 | Opus |
| S7 | The cold open, replays and polish | C0 | 2 to 3 | Sonnet |

About 24 to 30 sessions in total.

---

## S0 · Story foundations (3 to 4 sessions)

- [x] **S0a. StoryConfig + StoryService.** `StoryConfig` holds scenes as data. A server `StoryService` tracks story flags per expedition (scenes seen, `FreedGiant` = "Borrin" or "Ysolde", relics given), saves them in the player's data (keys `User_` .. UserId, as now), and fires scenes for the whole party at the right triggers (zone %, entering an area, reaching a marker).
- **Rule for every scene (the owner, 2027-01-01):** use it, like every loading screen, black screen and finale, to load what comes next (a new zone, new models), so it is there and looks right when the player arrives. Nobody waits for it. `LoadAheadConfig` says what belongs to each zone; a new long moment calls `LoadAheadService.Next`. Things only one scene needs: its `Load` list, or `Warm` of its stage.
- **Camera of every scene (the owner, 2027-01-01):** smooth and natural, never perfect or robotic. Move it through `HeadMotion`, and break big movements up (push, pause, push; head first, then body).
- [x] **S0b. CutscenePlayer (client).** Builds on `CameraController.SetCutscene`. Camera moves along marker parts placed in Studio (`Workspace.StoryMarkers`), letterbox bars, subtitles that type out with a coloured speaker name and a voice blip per word (Borrin a low hum, Ysolde a sharp chirp, Juno a radio crackle, the Rime a breathy chime, Aurelia a soft bell), item cards ("EMBER AXE, relic of..."), a hold-to-skip button that works on touch, and a party pause.
- [ ] **S0c. Radio and whispers.** Short lines outside cutscenes, triggered by zone %, by area, or by hand. Juno's lines look like a radio (crackle, her colour). The Rime's whispers are violet and italic. The radio can be turned off by the story (static from C7 to C14).
- [ ] **S0d. Pip, the companion.** (First slice, 0.8.135: pick him up, carry him on your shoulder, put him down or call him with a button. Following, the idle hint and the setting are open.) Not a pet: no slot, no melting, no stats, nothing saved except "has Pip". He follows, rides on the backpack or shoulder on vehicles, can be hidden in Settings, and **is the idle hint**: after 10 s of no melting he waddles to the nearest ice and taps it (this replaces the glow hint). He's a grey chick in a red scarf, not the adult Penguin pet.
- [ ] **S0e. Relics as story rewards.** Remove the shop price of the Ember Axe, Star Heart (`SolarLens`) and Sunfall Staff (the Storm Ring is already found, not bought). Add `ToolService.GrantRelic(player, toolId)` for the story to call. They level up with Meltwater as now. Rerun the balance model in `docs/balance/` for the new timing.
- [ ] **S0f. Sky states.** One extra lighting state per zone in `ZoneLookConfig` and `AtmosphereController`: normal, dark (boss phase 2), violet (from C11 to C21, over the whole map) and sunrise (the ending).

> **STOP S0.** The owner plays a test scene with two speakers, a camera move, a skip and an item card, on PC and phone. Check the subtitle size, speed and voice blips.

---

## S1 · Act I: Frozen Shore (3 to 4 sessions)

- [ ] **S1a. The Kettle (C1, playable).** (Done without Pip: 0.8.131, `KettleStage`, on `Workspace.KettleSea`. By the owner's wish all first person, Juno never turns round, no capsize.) A deck stage at sea: the player starts sitting on a crate, Juno at the railing (a simple captain model), lines triggered by where you walk, the SAMPLE 7 crate and the first melt, Pip's thaw (keep this exact shot: C16 repeats it), the fog, and the camera taking over for the freezing tsunami and the capsize. Decide with the owner where the stage lives (its own small area at sea, or a separate place).
- [ ] **S1b. Washed ashore (C2).** (Seventh version, with a natural camera: 0.8.139, `AshoreStage`, all first person; the violet flicker is out for now.) Waking on the beach, Pip pecking you, picking up the radio, the turn and reveal, the violet flicker in the sky, the title card.
- [ ] **S1c. The frozen wave.** Zone 1's big ice structure becomes the curling frozen tsunami around the two giants, using the destruction system. Check with the owner before changing Zone 1's look.
- [x] **S1d. The giants (C3, C4).** (C3 done, 11 seconds: 0.8.141, `GiantsStage`; the pale shape is `PaleShapeController`, while melting. C4 done: 0.8.143, `EmberStage`, `AxeIceController`.) C3 on first approach, then the choice: the first giant freed wins (this already works). C4 in two versions, with the Ember Axe granted. Save `FreedGiant`. (The blue flash in the eye is cut by the owner.)
- [ ] **S1e. Zone 1 radio lines, and Juno's father.** The radio lines from STORY.md, plus the buried camp with the HALE mug, and the journal page system (collectibles across zones, last page in the cavern).

> **STOP S1.** The owner plays from the ship to the open wall, both choices. Check pacing: Zone 1's scenes should feel quick.

---

## S2 · Act II: Frosthold and the Old Wood (3 sessions)

- [ ] **S2a. C5 and the war.** C5 (two sets of lines). Frozen soldiers thaw as walls melt (reuse the creature thaw event): your side fights beside you, the other side pushes back, beaten soldiers run into the forest, hits only chill. Hero moments: "Thaw-hand!", allies falling in behind you, the fox kit's gift.
- [ ] **S2b. C6 and C7.** C6 at 50% (two versions). C7, the betrayal: the Star Heart granted, the lanterns going out, the other leader, Juno's warning, the ally's voice changing, the other leader frozen to the wall, Juno cut to static. Add the Star Heart's omen (a slow uneasy pulse, a whisper in its charged shot).
- [ ] **S2c. The Old Wood (C8, 20 to 30 s).** A strip of giant trees behind the castle (map work), and the chase cutscene ending at the lake shore. Check with the owner where the forest fits on the map.

> **STOP S2.** Play both paths through the betrayal. The reveal should land hard. If it doesn't, fix it here.

---

## S3 · Act III: the Ice Lake boss (4 to 5 sessions)

- [ ] **S3a. The arena.** Spike clusters, leaning pillars, thin ice patches and tall ice ridges on the lake. No ship.
- [ ] **S3b. C9 and phase 1, the Frostbound giant.** The giant (Borrin or Ysolde, scaled up with ice plates) waiting on the lake, C9, then the fight: telegraphed charges into spikes (stun), pillars melted down on it, thin ice it falls through, the frost spine reached from the ridges. Plates are ice with HP. Ends with the giant unconscious.
- [ ] **S3c. C10, True Form.** The abyssal sphere (it should look like the Star Heart), the shape-shift to Juno and then to a copy of the player's avatar, sinking into the lake, the sky turning dark.
- [ ] **S3d. Phase 2, the melting fight.** The Rime in the lake's bottom layer, found by digging, with the Star Heart as a compass. Its abyss ice is the HP bar (three rounds). The attacks from STORY.md: Starfall (take cover in a pit), Frost Nova, Ink Tide (climb out or drain it), Refreeze Pulse, Abyss Tendrils, False Orders (violet subtitle) and Mirror Diggers. All ice melted counts toward the lake.
- [ ] **S3e. C11, the Violet Sky.** You lose, the Rime rises, the violet dome over everything, Pip chasing sparks into the crevice. Zone 3's whispers.

> **STOP S3.** A full solo and two-player run of the boss. Check that phase 2 feels like melting, not dodging, and that the loss feels earned, not unfair.

---

## S4 · The Hollow Way and Act IV: the Crystal Cavern (4 sessions)

- [ ] **S4a. The Hollow Way.** A tunnel from the crevice to the cavern (2 to 3 minutes of walking, no melting): violet ghosts of the village, lanterns, throne and townsfolk rising from the walls, their whispers, Pip's distant honk, and C12 (walking through the copy of yourself).
- [ ] **S4b. Branching caverns.** Three branches (Frozen Hall, Storm Gallery, Hidden Pool), with frozen families in the walls (warm amber, never violet) that thank you when freed, and a "Frosthold folk freed" counter. C13 on entry.
- [ ] **S4c. The Storm Ring and Memories (C14, C15).** Rework the existing ring moment into C14: lightning punching a hole in the violet sky, and Juno's radio coming back. The Ring's lightning lights dark branches and wakes the great crystal for C15.
- [ ] **S4d. Pip and the truce (C16, C17).** Pip frozen in the Hidden Pool (C16 repeats his thaw from C1), both leaders arriving, the truce, "Thaw-hand", your giant's calf or cub as a new pet, then C17's steam ride up.

> **STOP S4.** Play from the end of the boss through to C17. This is the emotional turn, so check that the tunnel feels heavy and the cavern feels healing.

---

## S5 · Act V: up to the Queen (2 to 3 sessions)

- [ ] **S5a. The stolen sky (C18).** Violet threads from the dome's eye into the glacier, which flicker as the glacier is melted, and the sky's light attacks while you melt. C18.
- [ ] **S5b. The Sunfall Staff (C19).** Found at the foot of the mountain with its star dark; it works as a weapon for the climb.
- [ ] **S5c. The Queen and the Spear (C20).** Aurelia (a great snow owl) at the core, the threads around her, the cleansing of the Star Heart, and the forging of the **Sunfall Spear** (a new tool). After the ending the Spear can split back into the Staff and the cleansed Star Heart, unless the owner decides otherwise.

> **STOP S5.** The owner locks the final boss's mechanics here, before S6.

---

## S6 · The final boss and the ending (3 to 4 sessions, waits for the owner)

- [ ] **S6a. The final boss**, exactly as the owner locks it. STORY.md has a draft (Anchors, the Masquerade, Charge the Spear). Don't build from the draft without the owner's OK.
- [ ] **S6b. Sunrise (C21).** The spear throw, the Storm Ring's lightning racing across the dome, the shatter, the sunrise, and the glacier melting in one long breath. **This is 8b's glacier finale (I5d).**
- [ ] **S6c. Spring and Sleigh Bells (C22, C23).** The ending, credits, and the post-credits tease. The Rime as a glass bead on Pip's scarf. Juno arriving over the dunes.

> **STOP S6.** A full playthrough from Zone 1 to the credits.

---

## S7 · The cold open, replays and polish (2 to 3 sessions)

- [ ] **S7a. C0, the cold open.** A small sealed stage in the Lobby place, played once per player on first join: the 15 s finale flash-forward, then the 75 s playable lake scene, built from S3's phase 2 and S6's spear throw.
- [ ] **S7b. Replays and expeditions.** A replay list for seen scenes. On later expeditions, short versions by default, and the other giant's lines as the replay hook. The sky is normal again until Zone 3.
- [ ] **S7c. Phone check and timing.** Subtitles readable on a phone, skip on touch, the party pause tested with two players, scene lengths checked against STORY.md.

> **STOP S7.** The owner plays the whole story once more, start to finish, on a phone.
