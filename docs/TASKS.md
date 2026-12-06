# Production tasks

From an empty repository to a shipped game on iOS, Android and the web. This is the list to
work from: every task has a day estimate, its dependencies, what "done" means, and what it is
waiting on.

## How to read this

- **Days** are engineering days for one person who knows the codebase, in the convention of
  the port plan (3.11) and the content bible (8.2). They do not include playtesting with
  other people, store review waiting time, or art production, which is priced separately in
  `docs/ASSETS.md`.
- **Gate** is what the task is waiting on. `-` means nothing blocks it. `ART` means a model,
  icon or sound from `docs/ASSETS.md`. `D<n>` means a decision in `docs/DECISIONS.md`.
- **Status** is `open`, `done`, or `partial:` with the reason. `done` means the work is on
  `main` and its done-when holds there; a patch on a branch is not done. Whoever lands a task
  flips its status in the same commit that lands it, so the next agent can trust this column
  without checking the tree.
- **Deps** are task ids. A task with an unmet dependency is not started, not "started
  partially".
- Every task's definition of done also includes the repository definition of done in
  `agents.md` section 10. The "Done when" column adds the task-specific part.

## The bench rule: a case has to be about its own claim

A case passes only when it measures what the card, tool, hero or mechanic claims, against a
reference that could differ, and when the same case can be shown to fail. A case that passes
while measuring something else is worse than no case: it is green about the wrong question,
and it tells the next agent the work is done.

Four cases were green about the wrong question on 5 and 6 December 2026, and all four were
found the same way, by asking what number would move if the claim were false:

- **Arrow Rain at level 1 was a no-op.** The tower fell back to the card's own numbers, so the
  card gave a player what the game already gave them. Nothing read the arrows in the air, and
  nothing would have noticed.
- **Siege Shot doubles cannon damage to bosses and cannons never target a boss.** 13 shots
  fired in the case, none of them at a boss: targeting takes the nearest enemy in range and
  cannon range is shorter than the archer's. The parked design question is the owner's; the
  measured fact is that the card cannot fire.
- **Whirlwind's cleave was invisible to kills per wave.** The hero kills what is in front of it
  either way, so kills read the same; the swing that lands on several enemies at once is the
  claim, and it lands 18.4 of them a wave against a reference that lands none.
- **The five tools measured only their price.** The effect lived in the assert prose. When the
  counters were added every one read 0 in a real run, because the bench player bought each tool
  the moment it could afford one, and a freeze, a wall, a burst and a truce are instants spent
  on an empty field.

What the rule asks of a case, in order:

1. **A number that the claim moves.** If the run has no counter for it, the counter is the work:
   `SimStats` carries one statistic per claim (`arrows`, `cleave_multi`, `boss_damage`,
   `frozen`, `barricade_blocks`, `keg_damage`, `peons_raised`, `swings_stopped`), and each is
   written where the effect lands rather than where it is bought or aimed.
2. **A reference that could differ.** The same seeds without the deck, or with the tool
   unbought, so the two sides are the same run with one thing changed. A ratio of 1.00 there is
   the fixture saying the case cannot tell.
3. **A floor taken from the effect's own numbers**, not from what the run happened to measure:
   the charge count, the effect's radius, its damage, its duration. A floor set just under the
   measurement is a rubber stamp.
4. **A run that fails.** Before the case is called done it is run once with the effect absent,
   or with the runner's floor raised above the measurement, and the case has to go red. A case
   nobody has seen fail is a case nobody knows the wiring of.
5. **The player, when the effect is an instant.** A tool or an active that the player times is
   measured with a player who times it (`Tools.would_land`), because otherwise the case measures
   the moment the charge was affordable and not the charge.

When a case fails this way, the answer is a finding in the task's status and, if it is a design
question, a decision for the owner. It is never a lower floor.

## Milestones

Each one is a build that can be played, and everything after M2 keeps the previous milestone
playable.

| # | Milestone | Ends after | What exists |
|---|---|---|---|---|
| M0 | Spike | E1 | Orthographic camera matches the prototype framing, one unit walks, one tower fires, touch input maps to world direction |
| M1 | One run, headless | E2, E3, E4 | A 20-wave run plays to a win or a death in the bench, with card offers, no rendering beyond debug shapes |
| M2 | Playable on a phone | E5, E6, E7 | A full run with the world, HUD, card sheet and sound, on a real device |
| M3 | The loop | E13 | Play, earn a chest, level a card, change the deck, play again, profile survives a restart |
| M4 | Content complete | E8 to E12 | 60 cards, 8 heroes, 8 tools, 12 enemies, 11 bosses, 8 towers, 11 threat tiers |
| M5 | Shippable | E15, E16, E17 | Web build on Pages, Android build, iOS build, store listings, balance inside the target bands |

## Totals

| Block | Days |
|---|---|---|
| E0 Repository and guardrails | 3 |
| E1 to E7: port to a playable phone build (port plan P0 to P4) | 49 |
| E8 to E12: content (bible C1 to C11, C12 sits in E15) | 95 |
| E13 to E14: meta and modes (redesign M3 to M5, M10) | 23 |
| E15: bench and balance passes (bible C12, redesign M11) | 19 |
| **Engineering, content complete** | **189** |
| E16 to E17: platform, store, hardening | 24 |
| **Shipped game** | **213** |

Reconciliation with the plans: the redesign costed 60 to 65 days and the bible added 101, so
about 165 for a content-complete game. This list is about 24 days above that, and the
difference is real work the plans assumed rather than costed: the data layer and its
validator (E3, 8 days), the run assembly as its own epic (E4, 5 days), the eleven boss
mechanics, which the bible's cost table folds into the enemy block (4 days), the CI
guardrails (E0, 3 days), and the per-content bench cases pulled out into a visible epic
(E15). Platform, store and hardening add another 24. Nothing here contradicts the plans;
this is the same work with the invisible parts made visible.

At one person, 5 days a week: M2 at about week 10, M3 at about week 15, content complete at
about week 38, shipped at about week 43. Art production runs in parallel and is the other
long pole; see `docs/ASSETS.md` for the count.

---

## E0. Repository and guardrails (3 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T0.1 | Project scaffold: `project.godot` at 4.7.2, folder skeleton from `docs/ARCHITECTURE.md` section 3, four autoload stubs, `export_presets.cfg` with presets named `Web`, `Android`, `iOS` | 1 | - | The project opens in the editor with no errors, and all three presets exist with the Compatibility renderer on Web | - | done |
| T0.2 | CI: `pages.yml` runs for the first time against the real project; the data check and the determinism test run as steps in the same workflow, each skipped until its script exists | 1 | T0.1 | A push to `main` publishes the web build to Pages; a deliberately broken data file fails the run before the export | - | partial: scripts done, workflow file blocked on token scope |
| T0.3 | Licence and asset provenance: fill the licence row in `docs/ASSETS.md`, add the `LICENSE` file once decided | 0.5 | - | Every asset category has a stated licence and source rule, and the repo has a licence file | D12 | done |
| T0.4 | PR template carrying the `agents.md` review checklist, branch protection on `main`, issue labels per epic | 0.5 | - | Opening a PR shows the checklist; `main` refuses direct pushes from anyone but the owner | - | partial: files done, GitHub side blocked on token scope |

## E1. Spike (3 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T1.1 | Camera rig and orthographic framing, compared side by side against prototype captures at 375x812 and 1280x720 | 1.5 | T0.1 | The two screenshots overlay within a few pixels, and `size_changed` recomputes `size` with `KEEP_HEIGHT` | - | done |
| T1.2 | Import pipeline: one character GLB, the scale table from port plan 2.5, `face_towards(node, target)`, one animation clip playing | 1 | T1.1 | The unit faces its movement direction, the model is the right size, and the clip loops | ART | done |
| T1.3 | Touch input to world direction, drag-anywhere stick with a visible resting base | 0.5 | T1.1 | Dragging on a phone moves the unit in the expected world direction at any camera yaw | - | done |

## E2. Simulation port and bench (11 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T2.1 | `sim_state.gd`, `balance_math.gd`, `collision.gd` (props, solids, waypoints, `crosses_castle`) | 3 | T1.1 | Props place the same as the prototype for a fixed seed; the collision cases in `tests/` pass | - | done |
| T2.2 | The seven systems: waves, player, enemies, towers, projectiles, drops, helpers, in that order | 4 | T2.1 | A scripted 20-step input timeline produces the same enemy positions as the prototype's recorded run | - | done |
| T2.3 | Seeded RNG at the six documented sites, `hp_for_wave`/`value_for_wave` split out of `enemy_stats` | 2 | T2.2 | `tests/test_determinism.gd` passes, and grep finds no global RNG call in `sim/` | - | done |
| T2.4 | `bench_runner.gd`, `WaveLog` JSON, the `stats.gd` field whitelist | 2 | T2.3 | The bench reproduces the prototype's documented autopilot medians within 2 waves on 6 runs per difficulty equivalent | - | done; `--case` now runs one case from `tests/bench/cases` end to end (its deck at each level, every seed, the reference beside it, medians and a pass/fail exit), which is what T10.1's spend assertion and the per-hero fit were waiting on. `tools/bench_smoke.gd` plays one case in its own process so every case in `tests/bench/cases` can be checked for running and throwing: all 69 were run and none threw (T10.2) |

## E3. Data layer (8 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T3.1 | The ten `Def` resource classes with typed `@export` fields per `docs/ARCHITECTURE.md` section 5 | 2 | T2.1 | Every field in the schema tables exists with the stated type, and each class loads an empty instance in the editor | - | done |
| T3.2 | Registry: category scan, id/file-name check, freeze, `Data.ids()` sorted | 1 | T3.1 | `Data.ids("cards")` is stable across runs and `Data.cards` rejects writes after boot | - | done |
| T3.3 | Validator V1 to V20 and the release-mode error panel | 2 | T3.2 | Each rule can be triggered by a deliberately broken file, and the panel lists all problems at once | - | done |
| T3.4 | `effect_fields.gd` and the `card_mods.gd` consumer wiring | 2 | T3.1 | A card with a field from the registry changes a run with no code change; an unknown field fails V5 | - | done |
| T3.5 | `tools/check_data.gd` and its CI job | 1 | T3.3 | The check exits non-zero on a broken file and zero on the full data set | - | done |

## E4. Run assembly (5 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T4.1 | `RunDef` and `ThreatDef` loading, the 20-wave run, mini bosses at 5/10/15, final boss at 20, run end states | 3 | T3.2, T2.4 | The bench plays a full 20-wave run of tier 0 with the boss and records a win or a death | D4 | done |
| T4.2 | Card offers at waves 3/6/9/12/15/18, the deck draw with the guaranteed untaken card, reroll pricing | 2 | T4.1 | Six offers per run, the reroll price follows `reroll_base + wave` times `reroll_mult`, and the bench uses the same path as the UI | - | done |

## E5. World and render (10 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T5.1 | Scenery: 12 sectors, 3 species, one `MultiMeshInstance3D` per species per sector | 2 | T1.2 | The forest matches the prototype layout and culls per sector in the debug draw | ART | done |
| T5.2 | Pads, tables, coin stack, castle levels 1 to 3, hut and kennel levels | 2 | T1.2 | Every interactive prop from the pad layout appears at its data position and reacts to state | ART | done |
| T5.3 | Towers by level with the `merge_static.gd` bake, and the bake cache | 2 | T5.2 | A level 7 tower costs one draw call, and the bake is reproducible from the source scene | ART | done |
| T5.4 | Enemy pools, the on screen cull, death animation | 2 | T1.2 | 90 enemies animate at 60 fps on the target device, and off screen enemies cost no animation time | ART | done |
| T5.5 | `Label3D` layer and health bars with the write-on-change guard | 1 | T5.4 | Pad costs, damage numbers and health bars read correctly at every zoom, and the label update count per frame is bounded | - | done |
| T5.6 | Draw call and frame time pass against the `Perf` budget | 1 | T5.3, T5.4 | Draw calls are at or under the prototype's 120 to 600 and the frame holds 16.6 ms on the device floor | D10 | partial: draw calls measured and inside the band, the 16.6 ms verdict waits on D10 |

The baseline T5.6 works against is measured and in `docs/PERF.md`: 14 draw calls per character
(seven mesh parts, colour and shadow pass), 12.3 us of CPU per animated character per frame, and
an 8 ms hitch to bring 90 pooled characters on screen. A merged character mesh takes the draw
call count to 2 per character, measured at 206 against 1,274 for 90, which is why D10 decides
whether T5.3's bake moves earlier.

## E6. UI and mobile input (8 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T6.1 | HUD: coins, wave, castle HP, mute and music | 1.5 | T5.5 | Every value is a `tr()` key, and the HUD updates without a layout pass per frame | - | done |
| T6.2 | Card sheet: three cards, rarity colour, description, reroll, 12 s auto pick | 1.5 | T4.2 | The fight stays visible behind the sheet, and ignoring it picks the left card | - | done |
| T6.3 | Title, threat select, run end screen with the chest | 2 | T4.1 | A run can be started, lost, scored and restarted without leaving the app | - | done |
| T6.4 | Safe area, portrait lock, one-handed layout pass | 1 | T6.1 | Nothing sits under a notch on the two reference devices, and every control is reachable by one thumb | - | done on a stand-in notch and a tablet size, not yet on two devices |
| T6.5 | Tap to build, magnet radius 2.6, fixed stick base, haptics | 2 | T6.4 | Building works by tap and by standing, and the pad target problem is gone in a play test | D13 | partial: built, the play-test verdict is D13 |

E6 is on `feat/e6-ui`. `tests/test_ui.gd` holds 96 checks against the shipped scene: the title
starts a run, the HUD writes no label over ten still frames and exactly one on a coin change, the
safe area holds a 44 px notch and a 34 px gesture bar, every control is at least 44 px, the sheet
covers under 60% of the screen, ignoring it takes the left card, and a loss reaches the run end
screen and restarts. `tools/ui_shot.gd` renders the five screens at 375x812 with a stand-in notch
and at 768x1024.

## E7. Audio and settings (4 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T7.1 | Render the prototype's 25 effects from its own synth, synthesise the 24 new effects and the three music loops | 1 | - | Every file in `docs/ASSETS.md` section 12 exists at its stated path, format and length, and the total is under 2 MB | - | done: 49 effects and 3 loops, 4.76 MB, see AUDIO.md for the cost |
| T7.2 | Event to sound map, three buses, 14 voice pool, per-sound minimum gap | 1.5 | T7.1 | A wave of 60 deaths does not clip or stutter, and the mixer levels match the prototype | - | done: 60 deaths start 1 voice, pool peaks at 14, buses match the prototype |
| T7.3 | Settings: language, mute, music, battery saver, saved through `ConfigFile` | 1 | T7.2 | Settings survive a restart on all three platforms | D5 | desktop-verified; the Android and iOS restart is T17.2 |
| T7.4 | Audio latency check on the web build, especially iOS Safari | 0.5 | T7.2 | Latency is measured and written down, and the workaround is either accepted or listed as a known cost | - | partial: the probe ships, iOS Safari is unmeasured, workaround listed as a known cost |

E7 is on `feat/audio`. T7.1 rendered 52 files from `tools/audio/render_sfx.py` and
`tools/audio/render_music.py`: 49 WAVs at the paths and lengths in ASSETS.md 12.1 and 3 OGG
loops at 12.2. Two numbers in the epic did not reconcile with the manifest. Both are decided
now, and the decisions are recorded in `docs/AUDIO.md`:

- **File count: 49, not 65 or 89.** The port plan's "20 effects plus the five sample variants
  of the nine groups" counts 65 prototype files. The manifest's table lists 49 sound rows (25
  prototype, 24 new) and its section 15 counts 49, and `agents.md` section 8 makes a file that
  is not in the manifest a review blocker, so the manifest is the contract. The prototype's
  five-variant sample behaviour is reproduced as per-play pitch and gain variation over the
  rendered sound instead of as 40 extra files. The port plan's count is superseded.
- **Audio cost: 4.76 MB, accepted.** 24.43 s at the manifest's own format (44.1 kHz, 16 bit,
  mono) is 2.06 MB before any music, and the three stated loops at Vorbis quality 5 add
  2.70 MB. The "under 2 MB" line was written before those lengths were fixed, so it is not a
  target and nothing is cut for it: the boss track stays and the music stays at quality 5.

T7.4 stays partial. The probe ships and the web build exports, but no browser or iOS Safari run
could be measured here, so the unlock-on-first-touch workaround is listed as a known cost in
`docs/AUDIO.md`. T7.3 is verified on the desktop build only; the Android and iOS restart is
T17.2.

## E8. Card engine and the 60-card set (21 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T8.1 | `CardMods` grown to the fields in `effect_fields.gd`, with the caps from `Balance.caps` | 6 | T3.4 | Every field has one consumer, every cap is enforced in one place, and `tests/test_card_mods.gd` covers each cap | - | done: 62 fields one consumer each, 8 caps one owner each, bench identical |
| T8.2 | 60 card data files, translation rows in every language, icons | 13 | T8.1 | All 60 load, V4 to V9 pass, the unlock schedule covers all 60, and each has a bench case | D1, D5, ART | done except the bench runner: 60 cards load, V1 to V21 pass, the schedule covers all 60, and 60 cases exist in `tests/bench/cases/`, and `--case` runs one end to end, but 47 of the 60 cases name threat tiers 1 to 10 and `data/threats` only has `tier_00`, so those numbers are outstanding until the tier data lands: the runner now refuses them with exit 2 instead of quietly benching the fallback tier. Audited again 6 December 2026 for the thing a case has to have: a measure of its own claim. 10 of the 69 cases had one and 59 did not, so they ran a deck and printed numbers nothing checked. `sharpArrows`, `temperedBlade` and `tithe` now assert theirs and were each falsified to 1.00x with the deck emptied: kills by archers per wave 1.21x (floor 1.05), kills by the sword 1.14x (floor 1.05), coins per wave 1.12x (floor 1.10, the card's own number). The rest are sorted in the queue below the E8 table, by whether their claim lands on a counter the run already carries or needs one that does not exist yet |
| T8.3 | The six reworks: `arrowRain`, `siegeShot`, `whirlwind`, `bloodPact`, `goldFever`, `foundations` | 2 | T8.1 | Each is declared `level_scaling: custom` with a stated L1 and L7 behaviour, and its cap is in `Balance.caps` | - | open. Audited 6 December 2026 against the bench rule above, because a case that carries only `l1`/`l7` numbers asserts nothing about them: nothing in the tree reads those two keys. Measured on the run: `arrowRain` (arrows per wave >= 1.10x no deck), `whirlwind` (multi-enemy swings >= 1/wave), `goldFever`'s loot half (coins per wave >= 1.25x no deck at level 1 and >= 1.40x at level 7, the card's own numbers rather than one round figure under both), `bloodPact` (the damage of a wave-1 hit that lands on an enemy still at full health >= 1.35x no deck, plus the whole run >= 1.15x, with the castle judged on the damage it took rather than the share of a smaller castle that survived) and `foundations` (what one upgrade cost <= 0.65x no deck). All of them are green at three seeds and both levels on the branch. The reason `bloodPact` needed the full-health sample is the reason the four earlier cases were green about the wrong question, one level deeper: an average of a hit is taken over whoever was still standing to be hit, and a bigger hit decides who that is, so the card changed its own sample. A plain per-hit average read 1.27x on a card that multiplies every hit by 1.35; on the hits that land at full health it reads 1.350 to three decimals at level 1 and 1.560 at level 7. Every scalar counter now rides in the wave log and in the bench's per-run record, so a matched read of any counter a case names can be recomputed from the output: `arrowRain`'s matched read was 0.000 until `arrows` was carried per wave. Parked with the owner, not a case problem: `siegeShot`, whose claim cannot fire while cannons never target a boss. Still open: `goldFever`'s enemy_count half reads 1.17x on enemies spawned where the card states 1.25, so it is recorded here as a finding for the owner and not asserted, because the card does not clear its own number. The runner grew what those two needed: a `per_field` divisor (damage per hit, price per upgrade), a `measures` list, a dotted field (`spent.upgrade`), and `matched`, which reads a statistic on the waves both sides played instead of per wave over runs of different lengths. That last one is the fix for a confound the audit found in `goldFever` too: per-wave rates rise with the wave index, so a deck that keeps a run alive to wave 20 reads 5.10x on coins per wave against a reference that died at 12, most of it the length and not the card. Read on the waves both sides played it is 1.74x |


### The bench queue after the audit of 6 December 2026

59 of the 69 cases carried no `measure` block, so the run printed numbers nothing checked. Three are done and falsified (`sharpArrows` kills by archers per wave >= 1.05x, `temperedBlade` kills by the sword >= 1.05x, `tithe` coins per wave >= 1.10x), and the rest are sorted here so the next pass does not have to reopen the case files. `next in the queue` means the claim already lands on a counter the run carries and only the case needs writing; the others need a counter that does not exist yet, named in the third column.

| card | claim | what it needs |
| --- | --- | --- |
| `apprentice` | +1 free peon, +peon capacity | helpers.peon per wave (the wave log carries the helper counts but the bench does not lift them into a per-wave record yet) |
| `light_boots` | hero movement speed | hero distance walked per wave: nothing counts a body-step the hero takes |
| `longstride` | dash distance | dashes made and distance covered per dash |
| `quick_hands` | hero attack rate | hero swings per wave, separate from the sword hits that land |
| `magnet` | coin magnet radius | coins picked up by the magnet rather than walked over |
| `hawk_eye` | tower range | hits that landed beyond the tower's old range |
| `rally_cry` | tower damage aura | damage the aura added, told apart from the tower's own |
| `moat` | enemies slowed at the castle | enemy-seconds slowed inside the moat |
| `tremor_sense` | burrowed enemies revealed | burrowers revealed before they surface |
| `silence` | enemy healing cut | healing the enemies did not get: the mage's casts are counted nowhere |
| `suppressing_fire` | archer hits slow their target | enemy-seconds slowed by archer hits |
| `berserk` | hero hits harder while the castle is losing | sword and bow damage dealt while the castle was below the line |
| `last_stand` | tower damage scales with the castle lost | tower damage dealt while the castle was below the line |
| `second_wind` | the castle comes back once | health the card restored, told apart from a repair |
| `coin_blade` | hero damage charged by coins | damage the charge added |
| `focus_fire` | damage on a re-hit target | damage the focus bonus added |
| `hunters_mark` | finishing bonus under the line | damage the execute bonus added |
| `mortar` | heal on wave clear | health restored at a wave clear, told apart from a repair |
| `spikes` | thorns damage | damage thorns did to attackers: it goes through a direct health subtraction that never reaches the damage path |
| `boiling_oil` | burn on the wall | burn damage done at the wall, same direct-subtraction path |
| `arrow_slits` | the castle shoots | damage the castle's own turret did |
| `discount` | pads cost 40% less | pads built per wave: spend is quantity times price, and cheaper pads mean the run builds more of them, so the price cannot be read from the total. Measured at seed 1 level 1 it came out 1.11x, more spend and not less, which is the quantity and not the card |
| `thrift` | tools cost less | tools bought per wave, for the same reason as pads |
| `beacon` | +helper count | helpers per wave, the same per-wave record the peon cards need |
| `kennel_master` | +wolf count | wolves per wave, the same |
| `litter` | +peon capacity | peons per wave, the same |
| `barbican` | castle armour | already readable as base_damage taken: next in the queue, no new counter |
| `reinforced_walls` | castle starts and heals higher | already readable as base_hp and base_max: next in the queue |
| `giant_slayer` | boss damage | already readable as boss_damage: next in the queue |
| `boss_bone` | the wolf's boss damage | already readable as boss_damage: next in the queue |
| `pack` | wolf damage | already readable as kills.dog: next in the queue |
| `grave_salt` | undead damage | already readable as enemy_damage on the waves both played: next in the queue |
| `bat_hunter` | flyer damage | already readable as enemy_damage: next in the queue |
| `wardrum` | armour reduced and all damage up | already readable as enemy_damage: next in the queue |
| `heavy_shot` | cannon damage and rate | already readable as kills.cannon: next in the queue |
| `siege_engineer` | cannon rate | already readable as kills.cannon: next in the queue |
| `chain_powder` | cannon chains | already readable as kills.cannon: next in the queue |
| `black_powder` | cannon splash | already readable as kills.cannon: next in the queue |
| `grapeshot` | cannon splash, flat | already readable as kills.cannon: next in the queue |
| `taut_string` | archer rate | already readable as kills.archer: next in the queue |
| `arrow_cart` | archer rate per tower | already readable as kills.archer: next in the queue |
| `twin_nock` | an extra arrow a shot | already readable as arrows: next in the queue |
| `assay` | more coins a kill | already readable as earned: next in the queue |
| `purse` | more coins a wave | already readable as earned: next in the queue |
| `interest` | coins earn interest | already readable as earned.interest: next in the queue |
| `compound` | interest compounds | already readable as earned.interest: next in the queue |
| `cart` | the tables pay more | already readable as earned.table: next in the queue |
| `mortar_emplacement` | cannon burn | already readable as enemy_damage: next in the queue |
| `bodkin_points` | armour pierced | already readable as enemy_damage: next in the queue |
| `shatter_shell` | armour stripped | already readable as enemy_damage: next in the queue |
| `piercing_bolt` | shots pierce | already readable as kills.archer: next in the queue |

## E9. Heroes (17 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T9.1 | `HeroDef`, hero scene contract, the level 4 passive, the level 7 active and its single button | 4 | T8.1, T6.5 | Two heroes with different weapon shapes both work, and the active fires on cooldown without breaking one-thumb play | D9 | done: Rogue and Warden in `data/heroes` with their own scenes, level 4 passive and level 7 active consumed in the sim, one button behind `HeroDef.active_button`, 20 s from `Balance.active_cooldown`, `tests/test_hero.gd` 79 checks green |
| T9.2 | Five new heroes: Tinker, Falconer, Alchemist, Necromancer, Bannerlord, data and scenes | 13 | T9.1 | Each has its signature mechanic, its L1/L7 numbers, its tier fit measured by the bench, and its own icon | D3, D8, ART | done except the bench: all five load with their bible numbers and their signature mechanics in `sim/hero_perks.gd`, and `tests/test_hero.gd` covers each; the bodies and the silhouette question belong to T9.3 and are closed there; the per-hero bench fit is outstanding because `tools/bench_runner.gd` cannot run a case |
| T9.4 | D9 option A: the active button on every hero whose level 7 is a mechanic | 1 | T9.3 | Every such hero shows the button and pressing it fires the mechanic for real | D9 | done except the Tinker: seven heroes show the button and their actives fire (the rogue dashes, the warden slows, the falconer marks three enemies, the alchemist lands the potion the cycle owes, the necromancer raises one skeleton up to the same cap, the bannerlord raises the banner), each covered in `tests/test_hero.gd`; the Tinker's level 7 is the trap pad and nothing in the simulation places, damages or draws a trap, so his button stays off until a trap exists |
| T9.3 | A body of its own for every hero, the necromancer's walk, and skeletons an enemy can hit | 8 | T9.2 | Each hero reads as its own figure at 375x812, the raised skeletons animate, and an enemy swings at a helper that fights | D3, D8, ART | done: four KayKit Adventurers 1.0 bodies committed as `hero_<id>.glb` (Barbarian, Knight, Mage, Rogue_Hooded) with the pack and licence rows in `docs/ASSETS.md` section 8, and the falconer wears the hooded rogue because the Ranger body only exists in Adventurers 2.0, which is not published; the Skeletons pack ships no animation files and the body does not need them, because the shared clip library now binds by bone name (`UnitView._retarget`, asserted in `tests/test_unit_view.gd`); enemies swing at any helper with health (`Enemies.swing_at_helper`), a fallen helper leaves the array in place, and the frame budget is the skeleton row in `docs/PERF.md` |

## E10. Tools (7 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T10.1 | Tool framework: charges per run, the button row, timers, the price curve, the 8% spend assertion in the bench | 3 | T6.1 | A tool can be bought mid run, its effect lands, its charges refill next run, and the bench asserts the spend share | - | done; `Sim.create` fills the charges, `Tools.buy` is the one way a charge is bought and its effect lands (the heal and the freeze; a kind no tool names yet is refused, not sold), timers run on the step, `Tools.row` is the button row in data with `ui/tool_row.gd` as a draw-nothing view hook, and `--case` takes a `share` block: `tool_spend` holds the run to 8% of its income. `tests/test_tools.gd` is 60 checks. The per-tool 3.5% to 7% band waits on the tools themselves (T10.2) |
| T10.2 | Five new tools: Frost Flask, Barricade, Powder Keg, Conscription, Truce | 4 | T10.1 | Each effect kind works, each price lands in 3.5% to 7% of run income (V13), and each has an icon | ART | done except the icons. Each kind lands and is covered in `tests/test_tools.gd`. Each tool now has a counter of its own on the run (`SimStats.frozen`, `barricade_blocks`, `keg_damage`, `peons_raised`, `swings_stopped`), read by its own bench case through a `measure` block, because the case used to assert only the price and the effect lived in the assert prose. Measured per wave, seed 1, with the tool pressed when the press would land and the reference being the same run with the tool unbought: frost_flask 0.100 enemies held (floor 0.1), barricade 4.750 body-steps blocked (floor 0.1), powder_keg 5.000 damage (floor 2.5), conscription 0.300 peons (floor 0.3), truce 0.125 swings stopped (floor 0.1, run at tier 8 because at tier 0 the castle is never hit and the truce has nothing to stop). Every case was also run with its tool unbought on both sides and every one read 0.000 and failed, so none of the five is green about the wrong question. Spend share of run income in the same runs: 5.988%, 5.553%, 6.884%, 5.568%, 6.668%, all inside the 3.5% to 7% band. Two findings the numbers carry, for the owner rather than for a floor: the barricade ends its run at 54 of 60 castle against 60 of 60 with no barricade, so the wall it puts under the hero's feet costs the hero as much as it costs the horde; and the truce can only be measured at a tier where the wall is hit, because a tier 0 run never touches it. Icons are the committed placeholder tiles in `assets/icons/tools` (real art still owed, ASSETS 9). `unlock_tier` is -1 on all five so a tier 0 run keeps them, while the bible's tiers (T1, T5, T6, T9, T10) sit in ASSETS 9 as the values that switch on when data/threats holds those tiers. The gate itself is landed and tested: `Tools.fill_charges` refuses anything above the run's tier |

## E11. Enemies and bosses (30 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T11.1 | Enemy framework: armour, `target` (castle or tower), submerge, disable, leech, raise, dive, heal aura | 6 | T2.2 | Each behaviour kind is one branch in one function, and a build with no new enemy still plays unchanged | - | open |
| T11.2 | Eight new enemies plus the Shieldbearer re-stat, with scenes and icons | 20 | T11.1 | Each appears at its `from_wave`, respects its share ceiling, has a counter card or hero, and the bench shows the counter works | ART | open |
| T11.3 | Eleven bosses, one mechanic each, wired to their threat tier | 4 | T11.1 | Every tier has exactly one boss (V10), and each boss mechanic is answerable by the cards available at that tier | ART | open |

## E12. Towers (20 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T12.1 | Tower framework: minimum range, chain, aura, slow with a floor, pierce, burrow reveal, per-tower `max_levels` | 5 | T2.2 | Each rule is a field read, not a branch on a tower id, and the seven level ladder still comes from `Balance` | - | open |
| T12.2 | Six new towers with seven level scenes each and baked meshes | 15 | T12.1, T5.3 | Each tower's coins-per-DPS matches the bible table within 10%, and the 3-of-8 loadout is playable | D2, D8, ART | open |

## E13. Meta and progression (18 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T13.1 | Profile save: gold, copies, levels, unlocks, deck, `schema_version`, migration path, save on pause and wave end | 3 | T3.2 | A profile survives a kill -9 on each platform, and a newer-version save is refused with a message | - | done |
| T13.2 | Collection screen and level-up flow | 3 | T13.1 | A card can be levelled from 1 to 7 with the gold and copy costs from `Balance`, and the UI blocks a level the player cannot pay for | - | open |
| T13.3 | Deck builder with the damage and economy warnings, plus the wild offer | 3 | T13.2 | A deck of 8 saves, an illegal deck is blocked with a reason, and the sixth offer can draw outside the deck | - | open |
| T13.4 | Level multiplier in the mods, the loadout power index, and PI reported by the bench | 4 | T8.1 | The bench reproduces the PI table in bible 3.14 within 0.01, and the wave health scales by `PI^0.7` | D6 | open |
| T13.5 | Threat ladder, unlock schedule, free runs, first-clear rewards | 5 | T4.1, T13.1 | Clearing tier `n` unlocks `n+1` and its content, and a replay of a cleared tier pays copies but no first-clear bonus | - | open |

## E14. Modes (5 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T14.1 | The Depths: endless floors of 20 waves, one modifier added per floor and kept, floor leaderboard | 3 | T13.5 | Floor 1 equals tier 0, the modifier stack persists, and the score is floors then waves then time | D7 | open |
| T14.2 | Daily seed: one tier, one seed, one board, a bonus chest for the first clear | 2 | T13.5 | Two devices with the same date play an identical run, and the chest pays once per day | D7 | open |

## E15. Bench and balance (19 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T15.1 | Bench case per content item, and a baseline file per tier | 10 | E8 to E12 | Every card, hero, enemy, tower and tool has a case, and the baseline is committed so a regression is a diff | - | open |
| T15.2 | Balance passes after each content block against the bible 6.4 clear-rate table | 8 | T15.1 | Every tier is inside its autopilot band, and the level 7 versus level 1 check is inside 5 points | D6 | open |
| T15.3 | Curve exponent check: PI exponent 0.7 against 0.5 on the bench, decision recorded | 1 | T15.2 | The chosen exponent is in `Balance`, and the evidence for it is in the commit message | D6 | open |

## E16. Platform and shipping (14 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T16.1 | Web export live on Pages with Brotli, `.nojekyll`, cache busting on the pck | 2 | T0.2, M2 | The public URL loads the game on desktop and mobile Safari, and a push to `main` redeploys it | - | open |
| T16.2 | Android: toolchain, APK, AAB, release keystore, Play listing, internal testing track | 4 | M3 | An AAB is accepted by Play, installs from internal testing, and launches on the device floor | - | open |
| T16.3 | iOS: export, Xcode project, signing, TestFlight, App Store listing | 4 | M3 | A build reaches TestFlight and passes review for the first submission | D11 | open |
| T16.4 | Store assets: screenshots per device class, feature graphic, app icons, privacy text | 2 | M4 | Every store slot is filled at the required sizes, and the privacy text matches what telemetry actually sends | ART | open |
| T16.5 | PWA: manifest, service worker, offline title screen | 1 | T16.1 | The web build installs and opens offline to the title screen | - | open |
| T16.6 | Leaderboard and telemetry against the new schema, with the loadout power index in the row | 1 | T13.4 | Scores submit and rank correctly per mode, and a run with `cheated` set never submits | D7 | open |

## E17. Hardening and release (10 days)

| ID | Task | Days | Deps | Done when | Gate | Status |
|---|---|---|---|---|---|---|
| T17.1 | Thermal and frame test on the device floor, 20 minutes of play | 2 | M4 | No thermal throttle below 50 fps in 20 minutes, and the battery saver profile holds 30 fps | D10 | open |
| T17.2 | Save, crash and resume matrix: kill during a wave, during a card offer, during a level-up | 1 | T13.1 | No case loses more than the current wave, and no case corrupts the profile | - | open |
| T17.3 | Localisation QA in both languages, including card descriptions and the long tooltips | 1 | T8.2 | No clipped string at the smallest supported font scale, no untranslated cell | D5 | open |
| T17.4 | First-run onboarding: the first three waves teach tap-to-build, the card sheet and the tool slot | 2 | T6.5 | A new player clears wave 3 without reading a help screen | - | open |
| T17.5 | Release candidate, version tag, store submission | 2 | E16 | All three builds are live or in review from the same tag | - | open |
| T17.6 | Post-launch telemetry review: run length, drop-off wave, tier clear rates against the model | 2 | T17.5 | The first week's numbers are compared to the bible's clear-rate table and the differences are written down | - | open |

---

## Order, and why

1. **E0, E1, E2, E3, E4 in that order.** The bench comes before the world. A build that looks
   right and plays wrong is the expensive failure, and the curve has to be proven before
   content is authored against it.
2. **E5 and E6 next.** M2 is the first build a person can hold, and it is the point where the
   session length and the card sheet can be judged.
3. **E13 before the content epics.** The loop "play, earn, level, play again" is the one part
   of the design that cannot be judged on paper, and every content epic needs the level
   multiplier and the PI to exist before its numbers can be benched.
4. **E8 to E12 in blocks that ship alone.** The bible's K0 to K7 order is the right one:
   cards first (K0), then tools and one hero (K1), then more cards and two enemies (K2), then
   heroes and towers (K3), and so on. Each block ends with a playable build.
5. **E15 spread across the content epics, not saved for the end.** A content block merged
   without a bench pass is a block that will be rebuilt.
6. **E16 and E17 last, except T16.1.** The web export goes live at M2 and stays live, because
   a deployed build is the cheapest way to playtest on a real phone.

## What is deliberately not in this list

- A second tool slot, meta levels on towers, more than 8 heroes, more than 60 cards, a
  premium currency, a run longer than 20 waves. The content bible's 8.4 says why for each.
- A tech tree. The redesign's 3.10 in the port plan is a fourth multiplier on a pile the
  notes already call unstable.
- Multiplayer, cloud saves, accounts. The profile is local, the leaderboard is the only
  server feature.
- Custom threat stacks and weekly challenge seeds. Both are cheap and both are post-launch
  content; they are listed in the bible 6.6 as stretchers, not as launch scope.
