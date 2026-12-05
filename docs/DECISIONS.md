# Open decisions

The questions that block work, with the options and what each one costs. Everything here is
Ahmed's to decide; nothing below is settled by this document.

Each entry names the tasks it blocks, so a decision can be made in the order that unblocks
the most work. `docs/TASKS.md` refers to these by id in its Gate column.

## Settled, do not reopen

Recorded here so they are not relitigated in review.

| # | Decision | Why it is closed |
|---|---|---|
| S1 | GDScript, not C# | C# cannot export to the web in Godot 4, and the web build is a required target |
| S2 | 3D with an orthographic camera, not 2D | All 155 prototype assets are 3D with skeletal animation; a 2D port is a redraw |
| S3 | Compatibility renderer on every target | It is the only renderer that runs on the web; using Mobile on Android would fork the builds |
| S4 | A run is 20 waves, one session | Ahmed rejected the chapter framing; the content bible cuts the whole design around the run |
| S5 | No premium currency, no store | Zero cost to run is the plan, and a store would make the tool layer pay to win |
| S6 | One tool slot, one hero, 8 cards, 3 tower types | The loadout is the design; a second slot doubles the sink and halves the trade |
| S7 | Towers are not levelled in the meta | They already have seven levels inside every run |
| S8 | Web, Android and iOS are all launch targets | Ahmed asked for a mobile game on both stores plus a Pages build |
| S9 | No tech tree at launch | It is a fourth multiplier on a pile the prototype's notes already call unstable |
| S10 | A plot and the stick are drawn the way the prototype draws them | Ahmed asked for the circles to match the live build (5 December 2026). A plot is the prototype's white dashed frame with a gold edge fill, one frame for every kind, so the per-kind pad palette is gone; the stick is its 100 px circle at the prototype's opacities. The stick's base still stays where it was learned, and is not drawn until a thumb has landed on it |
| S11 | The first card offer follows wave 2, and the two opening waves state their own enemy counts (`Balance.opening_counts` = [4, 6], 6 and 8 on normal) | A new player met the wall before ever seeing a card, and the card is the game. A per-wave table takes the edge off the opening without moving the curve every later wave shares |
| S12 | The level 4 opening strike is the first hit, not the first slash, so it reaches the arrow as well as the sword | A bow hero's first hit is an arrow. A passive that only pays on the sword would pay nothing on the Ranger, and the passive's own words do not name a weapon. The cost is that the Rogue's first arrow carries its own 0.5 too |

---

## D1. Ship 60 cards or 44?

**Blocks:** T8.2 (13 days of card data), 60 card icons in `docs/ASSETS.md`, the E15 baselines.

**Options**

| | A: 60 cards | B: 44 cards at launch, 16 later |
|---|---|---|
| Content | All 8 families complete, 12 archetypes | K0 to K3 only, about 6 archetypes, roughly half the deck variety |
| Cost | 13 days of data plus 16 extra icons | Saves about 4 days and 16 icons |
| Risk | More balance surface now, 1,320 card-to-enemy interactions | The collection runs out sooner, and the update lands into a live economy |
| Months of play | The 461-run collection | About 330 runs, and the tail arrives as an update |

**Recommendation:** A. The bible's own argument is that archetypes, not cards, carry the
months, and 44 cards cannot express 12 archetypes. The saving is 4 days against a launch that
runs out of things to chase.

---

## D2. Eight towers or six?

**Blocks:** T12.2 (15 days), 56 tower models, the loadout's 3-of-8 choice.

**Options**

| | A: 8 towers | B: 6 towers, cutting Ballista and Watchtower |
|---|---|---|
| Content | Every enemy has a purpose-built answer, 56 tower sets | Arc, Frost, Mortar and Banner still cover armour, swarm, range and clustering |
| Cost | 15 days and 56 models | Saves about 4 days and 14 models |
| Risk | Watchtower is the only cheap early tower, and Ballista is the single-target answer the archer line cannot reach | The early game gets harder to open, and boss killing leans entirely on cards |

**Recommendation:** A, but build Watchtower first and Ballista last, so the cut is easy if the
schedule slips. The bible's own 9.3 names those two as the first to go.

---

## D3. Does the Necromancer hero ship?

**Blocks:** T9.2 (2 of its 13 days), one hero icon and model.

**Options**

| | A: Ship it | B: Cut it, ship 7 heroes |
|---|---|---|
| Content | The only hero that adds bodies, which is the only free damage absorption in the game | The roster is complete except the tier 9 fantasy |
| Cost | 2 to 3 days plus a bench pass per tier | Saves 3 days |
| Risk | Bodies are a new class of entity on the field; it needs its own frame budget and a cap | Tier 9 loses its themed hero, and the 8-hero count in the calendar changes |

**Recommendation:** A, with the cap at 6 skeletons at level 1 and 10 at level 7 as the bible
specifies. If the frame budget on the device floor cannot hold 10 extra bodies, cut it then,
with data.

---

## D4. Confirm 20 waves, and is a mid-run save needed?

**Blocks:** T4.1 (run assembly), the session length of every playtest.

**Options**

| | A: 20 waves, save at wave boundaries only | B: 20 waves plus a save at wave 10 | C: 30 waves |
|---|---|---|---|
| Session | 7 to 9 minutes | 7 to 9 minutes, resumable mid run | 11 to 13 minutes |
| Cost | Already in T13.1 | Adds about 2 days and a resume UI | Adds 2 to 3 days and rebenches every tier |
| Risk | A phone call at wave 17 loses 6 minutes | Saves can be scummed for a better card offer | Breaks the "humans stop at 20" finding the whole design rests on |

**Recommendation:** A. The wave-boundary save is a crash guard, not a checkpoint, and that is
the honest reading of a 7 to 9 minute run. C is ruled out by the prototype's own data.

---

## D5. English and Spanish, or English first?

**Blocks:** T7.3 (settings), T8.2 (card text), T17.3 (localisation QA), about 400 new strings.

**Options**

| | A: Both languages at launch | B: English at launch, Spanish within a month |
|---|---|---|
| Content | Every string in both columns, 128 carried over plus about 400 new | The `es` column exists but is empty at launch |
| Cost | About 3 extra days of authoring and QA, no engineering | Saves the authoring until after launch, costs an update |
| Risk | Spanish card text is longer, so the card sheet has to be laid out for the longer string from day one | The card sheet gets laid out for English and has to be revisited |

**Recommendation:** A, because the prototype already ships both and the layout risk is
cheaper before launch than after. If it must be B, still lay out the card sheet against the
Spanish string.

---

## D6. What does "months" mean, three runs a day or one?

**Blocks:** T13.4 (level multiplier and PI), T15.2 and T15.3 (balance passes), every number in
the progression calendar.

**Options**

| | A: 5 months at 3 runs a day (current numbers) | B: 5 months at 1 run a day |
|---|---|---|
| Calendar | 461 runs, 65 hours, collection complete in about 5 months | Costs drop about 40%, every table in bible section 6 is rewritten |
| Cost | Nothing, it is the current design | About 3 days of re-deriving the calendar plus a bench pass per tier |
| Risk | A casual player takes 15 months, which the bible itself calls too slow | A committed player finishes in about 7 weeks and runs out of goals |

**Recommendation:** A, and fix the casual curve with the cheap stretchers (daily seed chest,
weekly challenge) rather than by cutting every cost 40%. Those are 3 days and they lift the
casual player by about 25%.

---

## D7. Leaderboard: which project, which boards, and what goes in the row?

**Blocks:** T14.1, T14.2, T16.6, the Supabase schema migration.

**Options**

| | A: Existing Supabase project, boards per mode, loadout power index in the row | B: New project, boards for the Depths and the daily only | C: No leaderboard at launch |
|---|---|---|---|
| Content | Chapter/threat, Depths and daily boards, PI stored so boards can be filtered | Two boards at a fixed loadout, cheat-proof by construction | Nothing |
| Cost | 2 days, one nullable column set | 3 days, plus losing the prototype's score history | Saves 3 days |
| Risk | The device can lie about its deck, so a board can be gamed by editing a local file | The main ladder has no board at all | Loses the only social feature |

**Recommendation:** A now, B if cheating shows up. The schema already has the checks it needs;
the PI column is the honest mitigation.

---

## D8. Art: CC0 kitbash, or commissioned?

**Blocks:** T9.2, T11.2, T12.2, T16.4, and every row in `docs/ASSETS.md` that says CC0.

**Options**

| | A: CC0 Kenney and KayKit only | B: Commission heroes, bosses and towers |
|---|---|---|
| Content | Coherent flat-shaded style, 8.12 MB, no cost | Distinct silhouettes for 8 heroes and 11 bosses |
| Cost | Kitbash time only, inside the task estimates | Money, plus a lead time that becomes the critical path, plus a style mismatch risk |
| Risk | Heroes read as recolours of the same rig, which is exactly the "a hero that only changes numbers is a skin" problem | The commissioned set has to match the CC0 kits or the whole board looks patched |

**Recommendation:** A for launch, with a commissioned pass for the 8 heroes and the final boss
only if the kitbash reads badly in playtest. Decide before T9.2 starts, because it changes
what that task builds.

---

## D9. Does the hero get an active button at level 7?

**Blocks:** T9.1 (4 days), the one-thumb input design.

**Options**

| | A: One active, level 7 only, 20 s cooldown | B: No active, passive only |
|---|---|---|
| Content | A reward for long investment, 8 distinct actives | Cleaner one-thumb play |
| Cost | 1 day inside T9.1 | Saves 1 day, removes a control |
| Risk | A second control in a game whose strength is one thumb, and the bible lists it as risk 7 | Level 7 has less to give, and the hero fantasy is thinner |

**Recommendation:** A, gated on a playtest: if a tester uses the thumb that should be on the
stick, cut it. It is one button in the lower right, outside the stick zone.

---

## D10. What is the device floor?

**Blocks:** T5.6 (draw call pass), T17.1 (thermal test), the shadow and scenery budget in
`Balance.perf`.

**Options**

| | A: 2019 mid range Android (for example Snapdragon 665 class) | B: 2023 mid range |
|---|---|---|
| Content | Shadows on towers and characters only, 1024 shadow atlas, reduced forest on the web | Shadows everywhere, more scenery, higher enemy counts |
| Cost | Nothing extra, it is the conservative setting | Fewer optimisations, but a smaller audience |
| Risk | The web build looks plainer than the prototype on a desktop | A measurable share of the Android audience cannot play it |

**Recommendation:** A. The prototype already runs in a browser, so the floor is proven; the
port should not raise it. Measure on a real device, not an emulator.

---

## D11. iOS: own developer account and store listing now?

**Blocks:** T16.3 (4 days), the iOS half of T17.5.

**Options**

| | A: Enrol now, ship iOS with Android and the web | B: Android and web first, iOS in a later release |
|---|---|---|
| Content | All three targets at launch, as asked | Two targets, iOS after |
| Cost | 99 USD a year, plus 4 days of signing, TestFlight and review | Saves 4 days now, and the iOS work still happens later |
| Risk | Review rejects a first submission, which delays the whole launch if the three are coupled | The export config drifts while Android ships |

**Recommendation:** A, but keep the three releases decoupled: the web build is live from M2,
Android and iOS submit independently so one rejection does not hold the others.

---

## D12. What licence does the repository carry?

**Blocks:** T0.3 (0.5 days), the first public commit.

**Options**

| | A: MIT for the code, assets under their own licences | B: All rights reserved, public repo for reading only | C: No licence file |
|---|---|---|---|
| Content | Standard for a Godot game, compatible with the CC0 and OFL assets | Keeps the code closed while the repo is visible | Nothing stated |
| Cost | An hour | An hour | None |
| Risk | Someone republishes the game with a new name, which the store can handle | Contributors and agents cannot assume reuse rights | A public repo with no licence is legally the most restrictive option, which is the worst of both |

**Recommendation:** A, with `docs/ASSETS.md` naming the asset licences. Do not add the file
until Ahmed confirms, because a licence is hard to walk back once it is in the history.

---

## D13. Does the magnet radius go to 2.6 tiles on touch?

**Blocks:** T6.5 (its last line), and every recorded run made before the change.

**Options**

| | A: keep the prototype's 1.8 tiles and 0.35 pickup | B: take the port plan's 2.6 and 0.5 |
|---|---|---|
| Content | Coins behave exactly as the recorded runs behave | Coins are collected from further away, which is what the port plan wants for a thumb |
| Cost | None | `tests/fixtures/timeline_2026.json` and `timeline_777.json` are the prototype's own frame recordings at 1.8, so they have to be re-recorded from the JS build, which is not in this repository |
| Risk | Coin collection stays the least pleasant verb on a phone | The parity test stops being a parity test, and the one gate that catches a simulation that drifted is gone |

**Recommendation:** A until the JS build can record a new timeline. The change is one line in
`data/balance.tres`, but the fixture is worth more than the radius, and the aiming problem T6.5 is
about is answered at the input layer instead: `ui/tap_input.gd` matches a tap to the nearest plot
within 44 px. `feat/e6-ui` ships 1.8.

## Open question: the epic stack allowance is one, and the bible gives three epics two

**Blocks:** nothing yet. It is a balance question for the pass that owns `Balance.caps`.

The bible gives `apprentice`, `bloodPact` and `goldFever` two stacks each as epics.
`Balance.max_stacks_by_rarity` is 3 / 2 / 1, and V6 refuses a card above its rarity's
allowance, so all three ship at one stack (T8.2).

| | A: keep the allowance at 1, three cards at one stack | B: raise the epic allowance to 2 |
|---|---|---|
| Content | The bible's three cards lose a stack each | The bible's numbers hold as written |
| Risk | Two of them (`bloodPact`, `goldFever`) are the cards that most often broke the multiplicative pile, so one stack is the safe side | Every epic in the set gains a stack, which is a change to the whole pool, not to three cards |
| Cost | None | A bench run: the clear rate at tier 9 and 10 with two-stack epics against one |

**Recommendation:** A until the bench says otherwise. B needs the clear-rate table in bible
6.4 re-measured, because a two-stack `bloodPact` multiplies every damage source in the run.


## Proposal (agents.md 2.2): a hit that does not kill shoves the enemy back

**Blocks:** nothing. It is off by default; the question is the number to ship.

`Balance.enemy_knockback` is how far, in tiles, a surviving hit pushes a non-boss enemy away from
the castle, delivered over `enemy_hit_flash` (0.12 s) so the shove and the white flash are one beat.
It touches two simulation functions (`damage_enemy` queues it, `update_enemies` delivers it), under
the three-function line. `tests/test_knockback.gd` pins the behaviour; the validator refuses a value
outside 0..0.6.

| | A: ship 0.0 (off) | B: ship 0.3 |
|---|---|---|
| Content | The sim is the prototype's, and hits read through the flash and squash alone | Hits visibly push the enemy back, which is the weight the feel pass wants |
| Measure | the reference | `tests/bench/cases/knockback.json`, 8 seeds, full run, threat 0: median waves cleared 20 against 20 (+0), 8 of 8 wins in both, mean castle health at the end 56.5 against 56.25 |
| Risk | None | It slows what it hits for a moment, which helps the defence a little. The bench sees no change at tier 0; tiers 9 and 10 are not measured |

**Recommendation:** B at 0.3 once tier 9 and 10 are benched and the recorded-run tests
(`test_determinism`, `test_sim_timeline`) have been re-run with it, since I have not run them at 0.3. Until then the field
ships at 0.0 and the render-only shove on a kill is the visible part.

## Threat modifiers get a consumer (ThreatMods)

`Modifier` was data nothing read. `ThreatMods` (sim/threat_mods.gd) resolves a tier's modifiers once at
`Sim.create`; every field is neutral by default, so tier 0 is unchanged. It touches more than three
simulation functions (`enemy_stats_into`, `pick_enemy_kind`, `count_mult`, `spawn_elite`, `cost_of`,
`draw`, `reroll_price`, `shaman_cast`, `_apply_castle_cards`), so this entry is the required record.
`tests/test_threat_mods.gd` pins each kind; V22 validates the data. No shipped balance number changed.
Open: bible secondary effects with no kind (clear heal halved, castle damage +10%, Swarm health -8%
via a second `hp` row).

## A deck with no Arrow Rain fires a baseline volley

The volley gate used to be the card's alone: with no Arrow Rain in the deck an archer tower fired one arrow a
shot, which took away a volley the tower's own numbers were tuned around and made the game about a fifth
harder for every deck without the card. The tower now fires `Balance.arrow_rain_baseline_shots` (2: the shot
plus one extra) every `Balance.arrow_rain_every` shots, and the card states its own count on top of that.
Measured on a twelve-case sample, the no-deck reference's mean waves go from 13.65 to 17.91, against 18.89 in
the table before the volley gate changed; Arrow Rain's arrows per wave sit at 1.76x the reference rather than
2.13x, so the card is still worth taking. `tests/test_arrow_rain_volley.gd` pins the baseline and the card's
own numbers.
