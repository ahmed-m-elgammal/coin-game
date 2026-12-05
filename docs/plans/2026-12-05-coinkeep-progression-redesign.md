# Coinkeep progression redesign: chapters, card levels, ascension

Status: design proposal, planning only. No code, no branch, nothing deployed.
Suggested repo path: `docs/plans/2026-12-05-coinkeep-progression-redesign.md`
Builds on: `2026-12-05-coinkeep-godot-port-plan.md` (called "the port plan" below, with its section numbers). That document has the analysis, the balance model (1.5) and the content brainstorm (3.6 to 3.10). This one does not re-derive them.

Every number below is either read from the source (`src/config.ts`, `src/game/cards.ts`, `src/game/sim.ts`, `supabase/schema.sql`) or computed from it with the formulas in sections 3 and 5. Anything marked HYPOTHESIS has to be confirmed by the headless bench before it ships.

---

## 0. Summary and the positions this document takes

1. Hard and nightmare are deleted. Normal's curve becomes the single base curve. Pressure choice moves to ascension modifiers.
2. The long ladder is replaced by 6 chapters of 12 waves. Each chapter is its own short run with a fresh pad ring, a mini boss at wave 6 and a chapter boss at wave 12. After chapter 6 there are two endgames: ascension tiers per chapter, and an endless mode called the Depths.
3. The meta layer is Clash Royale shaped (collection, deck, copies plus gold to level, levels 1 to 7), but horizontal first. Most progress is new cards, heroes, towers and tools. Levels 1 to 7 are a slow second axis worth about 1.3x damage at level 7, and the wave curve scales up to absorb about 70% of that.
4. The loadout is 1 hero, 8 cards, 1 tool and 3 tower types. In a run the player drafts from their own 8 cards instead of from all 28.
5. The wave curve is parameterised by the loadout through one number, the Loadout Power Index (PI). Enemy health is multiplied by `PI^0.7`. Formula in section 3.
6. Without that retune, a level 7 deck is worth about 1.45 free waves per 12 wave chapter and every ascension tier is mis-calibrated. Section 5.4 works it out.

Where this document disagrees with the request as written:

- "Every run gets levels, like 7 levels" is read as: every card, hero and tool in the collection has levels 1 to 7, earned by playing runs. If the intent was that a run itself levels up in play, that already exists as the card draft and the tower upgrade pads, and this design keeps both.
- "87 waves": the repo has no wave cap and no win condition. `supabase/schema.sql` allows `wave between 1 and 300`, `CLAUDE.md` records autopilot medians of 55 to 75 on Normal, and real players sit at about 20. I could not find 87 anywhere in the source, so I treat it as "a very long endless run" and use no number from it.

---

## 1. The new run structure

### 1.1 The problem

The current run is one unbroken curve. Per the port plan (1.5), wave 30 on Normal is 60,030 total wave HP against 24 at wave 1. Humans stop at 15 to 20 and only the autopilot reaches 55 to 75, so most of the authored curve is content nobody sees. Nothing persists: closing the tab ends the run, and the only carry-over is a name and a language.

### 1.2 The structure

| Element | Value | Source or reason |
|---|---|---|
| Chapters | 6 | one per enemy roster step, section 1.4 |
| Waves per chapter | 12 | boss at 6 and 12 replaces `WAVES.bossEvery` 5 |
| Mini boss | wave 6, HP x3 the wave's warrior | replaces `WAVES.bossHp` 6 |
| Chapter boss | wave 12, HP x8 the wave's warrior, one unique mechanic per chapter | the old boss has no mechanic. Warlord in port plan 3.7 is the model |
| Card offers | after wave 3, after the mini boss at 6, after wave 9 | 3 per chapter. Today it is 1 per boss, about 2.4 per 12 waves |
| State between chapters | none. Fresh pad ring, 0 coins, full castle | makes each chapter a closed economy, so section 5 tunes it on its own |
| Checkpoint | at the mini boss kill (wave 6) | the save point from port plan 2.9, used for phone sessions |

Why a fresh run per chapter and not one long run split into acts: the economy is the unstable part of this game. Income per point of enemy health falls 7.6% per wave (`1.15^0.8 / 1.21 = 0.924`). One continuous 72 wave run stretches that decay over 72 waves, which is why the old curve needed three growth rates and still gave bimodal results. A 12 wave closed run lets the decay be tuned once and reused. The cost is real: the castle no longer grows across an hour of play. See section 7.

Chapter length: the schema's plausibility check is `seconds >= 5 + (wave-1) * 18`, so 12 waves is at least 203 s. Real waves run longer than the floor (spawn window 13 s, break 8 s, first wave delay 5 s). Expect 5 to 7 minutes of play plus about 20 s for each of three card sheets. Target: 6 to 8 minutes per chapter, hard ceiling 10. HYPOTHESIS, to be measured on the first playable build.

### 1.3 A run's arc

| Waves | What the player is doing |
|---|---|
| 1 to 3 | First archer, power pad, second archer. Same opening as today (pads at cost 10, 15, 25). First card offer after wave 3 |
| 4 to 6 | Cannon, forge and wolves come online. Mini boss at wave 6, checkpoint saved, second card offer |
| 7 to 9 | Mid ring pads (120 to 700 in `PAD_DEFS`). The chapter's new enemy kind arrives at wave 7. Third card offer after wave 9 |
| 10 to 12 | Pressure peaks. Chapter boss at wave 12. Kill it and the chapter is won |

`PAD_DEFS` has 26 pads, and the last eight cost 850 to 2,600 with `unlock` 13 to 20. A 12 wave chapter never reaches them (port plan 3.12 already recommends cutting them). Pads 1 to 18 are the chapter layout. The outer ring becomes part of the Depths layout.

### 1.4 The chapters

The enemy roster is where chapters differ in kind, not only in numbers. Enemy costs are in port plan 3.7. Names are placeholders.

| # | Name | New enemy at wave 7 | Chapter boss | Boss mechanic | Unlocked on first clear |
|---|---|---|---|---|---|
| 1 | The Clearing | none (warrior, minion, bat, mage as today, all in by wave 8) | Skeleton Warlord | aura: nearby enemies +25% speed, +15% damage (inverse of `shamanCast`) | 3 cards |
| 2 | The Mire | Shieldbearer (flat -2 per hit) | Shield Captain | takes half damage while shieldbearers live | Ranger hero, Mortar tower, 3 cards |
| 3 | The Barrow | Necromancer | Grave Lord | raises the last dead enemy every 6 s | Rally tool, 3 cards |
| 4 | The Warrens | Burrower | Burrow King | submerges 4 s every 15 s, cannot be targeted | Warden hero, Banner tower, 4 cards |
| 5 | The Quarry | Sapper (attacks towers) | Siege Master | sappers come in pairs, he targets the strongest tower | Volley tool, 3 cards |
| 6 | The Citadel | all of the above, shorter intervals | The Usurper | phases: shield at 100%, summon at 60%, aura at 30% | Frost tower, 4 cards, Ascension and the Depths |

Masonry (tool) is owned from the start. From chapter 2 on, each new enemy appears at wave 7, so the player has 6 waves of a new threat and one card offer (wave 9) to answer it. Shieldbearer comes first because it punishes the archer monoculture directly (archers do 55 to 78% of kills).

### 1.5 After the last chapter

Three things open at the first clear of chapter 6. A chapter's own ascension ladder opens at that chapter's first clear.

1. **Ascension.** Per chapter, tiers 1 to 10, section 4.
2. **The Depths.** An endless run in the chapter 6 layout plus the outer ring pads. Floors are 12 waves. Floor 1 is chapter 6 at ascension 0. At each new floor, one random modifier from the ascension list is added and stays. Enemy health continues at 1.20 per wave (the old `mid` rate), loot continues on the old `lootHp` curve. It is the only endless mode, it is leaderboarded, and it is where the old long run goes. Score is floors cleared, then waves, then time.
3. **Daily seed.** One chapter and one ascension tier per day, same seed for everybody, using the seeded RNG from port plan 2.6. The reward is a bonus chest.

### 1.6 How a phone session fits

| Session | Time | What it is |
|---|---|---|
| Half chapter | 3 to 4 min | play to the wave 6 checkpoint, quit, resume later |
| One chapter | 6 to 8 min | the normal session |
| Two chapters | 12 to 16 min | the longest the design expects |

Resume works at the checkpoint only, not mid wave. A killed app loses at most 6 waves of one chapter (about 3 minutes). Today it loses the whole 10 to 20 minute run. Raid mode in port plan 3.3 is absorbed: a chapter replaces it.

---

## 2. The meta layer

### 2.1 What the player owns

| Collection | Count at launch | Levels | Notes |
|---|---|---|---|
| Cards | 28 (the existing `CARDS` in `src/game/cards.ts`) | 1 to 7 | the run draft modifiers. Rarity weights `55 / 35 / 10` in `RARITY_WEIGHT` are kept |
| Heroes | 3 (Rogue, Ranger, Warden, port plan 3.6) | 1 to 7 | one per run |
| Towers | 5 (Archer, Cannon, Mortar, Banner, Frost) | none in the meta | blueprints are unlocks. Towers already have 7 levels inside every run |
| Tools | 3 (Masonry, Rally, Volley, port plan 3.9) | 1 to 7 | one tool slot |

Towers are deliberately not levelled in the meta. They already have a seven level ladder in every run (`TOWER_UPGRADE.maxLevel` 7, damage `1.35^(level-1)`, upgrade cost `ceil(max(15, baseCost * 0.6) * 1.6^step)`). A second seven level ladder on the same object adds to the multiplicative pile the port plan warns about.

### 2.2 Starting roster: what the existing cards become

The player starts with 8 cards at level 1. They are chosen so that the first deck is playable and none of them needs something the player has not unlocked (the `when` predicates in `cards.ts` gate cannon, wolf and upgrade pad cards):

`sharpArrows`, `tautString`, `blackPowder`, `temperedBlade`, `magnet`, `reinforcedWalls`, `discount`, `batHunter`.

The other 20 unlock on first clears, in the order their counter appears:

| Chapter cleared | Cards unlocked |
|---|---|
| 1 | `hawkEye`, `tithe`, `silence` |
| 2 | `lightBoots`, `foundations`, `moat` |
| 3 | `mortar`, `boilingOil`, `siegeShot` |
| 4 | `pack`, `bossBone`, `cart`, `interest` |
| 5 | `piercingBolt`, `giantSlayer`, `apprentice` |
| 6 | `arrowRain`, `whirlwind`, `bloodPact`, `goldFever` |

8 + 3 + 3 + 3 + 4 + 3 + 4 = 28, every id in `CardId`. The epics (`arrowRain`, `whirlwind`, `apprentice`, `bloodPact`, `goldFever`) sit in chapters 5 and 6 on purpose, since they are the cards that break builds.

Heroes: Rogue is the current hero and the start. Ranger after chapter 2, Warden after chapter 4. Stat blocks are in port plan 3.6.

### 2.3 The level curve, 1 to 7

One rule per object, so the system stays explainable.

**Card level multiplier.** A card's effect increment is multiplied by `m(l) = 1 + 0.10 * (l - 1)`. It scales what the card adds, not the stat as a whole.

| Level | m(l) | `sharpArrows` per copy (base +20% archer damage) | `temperedBlade` per copy (base +30% sword) |
|---|---|---|---|
| 1 | 1.00 | +20.0% | +30% |
| 2 | 1.10 | +22.0% | +33% |
| 3 | 1.20 | +24.0% | +36% |
| 4 | 1.30 | +26.0% | +39% |
| 5 | 1.40 | +28.0% | +42% |
| 6 | 1.50 | +30.0% | +45% |
| 7 | 1.60 | +32.0% | +48% |

Level 4 also gives the card a draw weight of 1.5 in `drawHand`. That is consistency, not power: a card the player invested in shows up more. It is the only non-numeric card perk.

In code terms: `computeMods` in `cards.ts` already turns card counts into a `CardMods` struct. The change is that `n('sharpArrows')` becomes `n('sharpArrows') * m(level)`. One function, no new consumer in `cardDamage`, `towerStats`, `spawnEnemy` or `shamanCast`. Count and flag cards scale only their numeric part: `pierce` is `2 * n` and becomes `round(2 * n * m)`, `whirlwind` stays one charge and its radius scales.

**Hero level.** Hero weapon damage is multiplied by `m(l)`. Two milestones, both small:

| Level | Perk |
|---|---|
| 4 | passive trait. Rogue: first hit on a full health enemy deals +50%. Ranger: pierce +1 becomes +2. Warden: cleave radius +30% |
| 7 | one active with a 20 s cooldown. Rogue: dash and slash. Ranger: volley. Warden: shout, enemies within 4 tiles slow to 0.5x for 4 s |

The active is the only combat button in the game and is a risk (section 7), since the game today is one thumb. It is acceptable at level 7 only because it is optional and a reward for long investment.

**Tool level.** Magnitude and duration scale by `m(l)`. Masonry heals `25% * m(l)`, Volley lasts `8 s * m(l)`.

**Cost to level.** Clash's structure: copies (specific to the card, hero or tool) plus gold. Copies are the gate.

| Step | Gold (all rarities) | Copies, common | Copies, rare | Copies, epic |
|---|---|---|---|---|
| 1 to 2 | 10 | 2 | 1 | 1 |
| 2 to 3 | 30 | 4 | 2 | 1 |
| 3 to 4 | 80 | 8 | 4 | 2 |
| 4 to 5 | 200 | 14 | 8 | 4 |
| 5 to 6 | 500 | 24 | 14 | 8 |
| 6 to 7 | 1,000 | 40 | 24 | 14 |
| **Total to level 7** | **1,820** | **92** | **53** | **30** |

Rarer cards need fewer copies because they are offered less often and are already stronger per copy. Heroes use the rare column, tools the common column.

### 2.4 Currencies and where they come from

Two currencies. There is no premium currency, since the plan is zero cost to run and there is no store.

| Currency | Used for | Source |
|---|---|---|
| Gold | the gold cost of a level | every run, any outcome |
| Copies | the copy gate of a level, per card, hero or tool | end of run chest |

Gold per run: `round(8 * wavesCleared * (1 + 0.15 * (chapter - 1))) + 60 if the chapter boss died + 40 on the first clear of that chapter`, times `(1 + 0.10 * ascension)`.

Copies per run: `N = round(4 + 0.75 * wavesCleared + 6 if the boss died)`. 60% go to the cards in the deck that was played, split evenly, and 40% go to random owned cards. Playing a deck levels that deck, which is the point of having one. The 40% keeps benched cards moving.

| Run | Gold | Copies |
|---|---|---|
| Chapter 1, full clear, first time | 196 | 19 |
| Chapter 6, full clear, repeat | 228 | 19 |
| Chapter 3, died at wave 5 | 52 | 8 |
| Died before clearing a wave | 0 | 4 |

**How a bad run still pays.** Copies have a floor of 4, so no run is empty. Gold and copies both scale with waves cleared, so reaching wave 8 pays about 70% of a win in copies. After a lost run the next run's gold is x1.5, once, so a loss then a win is not worse than two average runs. There is no loss penalty, nothing is lost, no deck is lost.

**Time to level.** HYPOTHESIS, from the numbers above. An average run, with a mix of wins and losses, pays about 14 copies and about 150 gold. An 8 card deck gets about 8.4 deck copies per run (about 1.05 per card) plus about 0.2 per card from the random share, so about 1.3 copies per card per run.

- One common card to level 7: 92 copies, about 70 runs. One rare: 53, about 40 runs. One epic: 30, about 23 runs.
- Gold for one card to level 7 is 1,820, about 12 runs of income. A full 8 card deck is about 14,560 gold, about 97 runs.
- So gold, not copies, is the long pole: about 100 runs, 11 to 13 hours, for a full deck. That is slow on purpose. It is also the first number to move if playtests say the second axis is too slow or too fast.

### 2.5 What each piece rides on

| Meta piece | Existing system | Why it is not a new problem |
|---|---|---|
| Card levels | `computeMods`, `CardMods` | one multiplier at the point mods are computed |
| Deck of 8 | `drawHand`, `pool` | the pool shrinks from 28 to 8 and the `when` predicates keep working |
| Heroes | `PLAYER` in `config.ts`, `updatePlayer` | `HeroDef` resource, port plan 3.6 |
| Tools | `G.mods` | timed overlay on mods, port plan 3.9 |
| Chapters | `WAVES`, `updateWaves` | `WAVES.bossEvery` becomes a per chapter value |
| Copies, gold, profile | none | the only genuinely new data: one save file |

---

## 3. The loadout and the parameterised wave curve

### 3.1 What the player picks

| Slot | Count | From |
|---|---|---|
| Hero | 1 | owned heroes |
| Cards | 8 | owned cards. The run draft draws only from these |
| Tool | 1 | owned tools |
| Tower types | 3 | owned towers |

Deck size 8, as in Clash. With 3 offers per chapter and a hand of 3, the player sees most of the deck in a run, so the draft becomes "which cards, in what order, stacked how deep" instead of luck over 28. That trades variance for build identity and weakens the roguelike surprise (risk 8 in section 7).

The tower slot is the largest engineering change in the loadout. Today each of the 26 `PAD_DEFS` entries has a fixed `type`, and archer and cannon placement is hand authored. First release: pads 1 to 10 keep their fixed types, pads 11 to 18 become generic plots that build any of the 3 chosen tower types. Cost in section 6.

### 3.2 Loadout Power Index

PI measures how much more damage a loadout gives than the same deck at level 1. It is computed from `CardMods`, so it works for any deck and needs no separate table.

```
For each card in the deck take n_ref = ceil(max / 2) copies (a typical pickup).
mods(L) = computeMods with those copies and the level multipliers m(l_i)
P(mods) = allDmg * ( 0.65 * archerDmg * archerRate
                   + 0.15 * (1 + 0.5 * (cannonSplash - 1))
                   + 0.20 * swordDmg * m(l_hero) )
PI      = P(mods at the deck's levels) / P(mods with every card at level 1)
```

The weights 0.65 / 0.15 / 0.20 are the archer, cannon and hero shares of kills in the documented data (archers 55 to 78%, cannons 0 to 19%, the hero the rest), rounded to sum to 1. Cards that do not touch damage (`discount`, `tithe`, `magnet`) add 0 to PI. That is correct for this purpose: they do not change how hard the enemies need to be. Their levels are bounded by the loot cap in 5.3.

Starter deck, every card at the same level (`sharpArrows`, `tautString`, `temperedBlade` at 2 copies, `blackPowder` at 1):

| Deck level | PI | Waves of damage headroom (`ln PI / ln 1.21`) |
|---|---|---|
| 1 | 1.000 | 0.00 |
| 2 | 1.050 | 0.26 |
| 3 | 1.102 | 0.51 |
| 4 | 1.154 | 0.75 |
| 5 | 1.208 | 0.99 |
| 6 | 1.263 | 1.23 |
| 7 | 1.319 | 1.45 |

Mixed level decks interpolate card by card. The bench computes PI per deck, and this table is what it must reproduce.

### 3.3 The curve formula

```
waveHp(c, w, L, A) = 3 * 1.21^(w-1) * P_c * PI(L)^0.7 * M_A       w = 1..12, chapter local
P_c                = 1.08^(c-1)                                   chapter pressure
M_A                = product of the HP-equivalent factors of ascension tiers 1..A   (section 4)
waveCount(c, w)    = round((4 + 2w) * 1.4)                        unchanged from Normal
enemyValue(w)      = max(2, round(lootHp(w)^0.8 * loot_A))        unchanged, chapter local w
```

`3 * 1.21^(w-1)` is the existing Normal `waveHp` below wave 15. Chapter 1 at level 1 and ascension 0 is therefore exactly the first 12 waves of Normal as it plays today, and the existing bench data (Normal autopilot median 38 to 67) already covers it.

The exponent 0.7 is the central parameter. A loadout that gives `x` times the damage gets `x^0.7` times the health in front of it, so the player keeps `x^0.3` of the gain. At level 7: PI 1.319, enemies get x1.214, the player keeps x1.087, which is about 0.44 waves of net headroom (`ln 1.087 / ln 1.21`). Levels feel like power (damage numbers are 32% bigger, health bars 21% bigger) but a level 7 deck is only mildly ahead of the curve. That is the "slow second axis".

Why not an exponent of 1.0: levelling becomes invisible, because the game is exactly as hard as the player is strong. Why not 0: that is the no-retune case in 5.4.

`P_c` is the across-chapter ramp: 1.00, 1.08, 1.17, 1.26, 1.36, 1.47. The expected deck level rises with the chapter, so PI absorbs part of that ramp. Section 5.5 has the target clear rates.

### 3.4 Worked example

Chapter 3, wave 12, ascension 0:

- Level 1 deck: `3 * 1.21^11 * 1.17 * 1.0` = 28.4, so 29 health per warrior.
- Level 7 deck: `3 * 1.21^11 * 1.17 * 1.214` = 34.5, so 35.
- 39 enemies in the wave (`round(28 * 1.4)`). Total wave health about 1,130 at level 1 and about 1,370 at level 7.

---

## 4. Difficulty as ascension modifiers

### 4.1 Rules

- Ascension is per chapter. Tier 1 of a chapter appears after its first clear. Clearing at tier `n` unlocks tier `n + 1` for that chapter.
- Tiers stack. Tier 4 includes tiers 1, 2 and 3.
- Maximum tier 10. The reward bonus is +10% gold per tier (section 2.4).
- Modifiers change enemies, economy or the castle. Only tier 9 touches the card offers. The meta layer does not branch by tier.
- No hand picked modifier sets at launch. A ladder is one number and is much easier to bench than a combinatorial set. Custom stacks are a later mode.

### 4.2 The list

`HP-eq` is the health multiplier that would have the same pressure effect. It is a design target, not a measurement. HYPOTHESIS until benched.

| Tier | Modifier | What it changes | Where in code | HP-eq | Cumulative |
|---|---|---|---|---|---|
| 1 | Lean Pockets | loot -10% | `loot` in `enemyStats` | x1.11 | 1.11 |
| 2 | Thick Hides | enemy health +10% | `waveHp` | x1.10 | 1.22 |
| 3 | Swarm | enemy count +20%, health per enemy -8% | `waveCount`, `waveHp` | x1.10 | 1.35 |
| 4 | Fast March | enemy speed +10% | speed in `enemyStats` | x1.05 | 1.42 |
| 5 | Brittle Wall | castle max health -20%, clear heal halved | `BASE_HP`, `clearHeal` | x1.06 | 1.50 |
| 6 | Tax Collector | pad and upgrade costs +15% | `PAD_DEFS` cost, `TOWER_UPGRADE.cost` | x1.15 | 1.73 |
| 7 | Veteran Mages | mage share x2, mage heal 18% to 25% | `ENEMY_KINDS.shaman.share`, `SHAMAN.pct` | x1.08 | 1.87 |
| 8 | Elite Escorts | one elite at waves 4 and 8: health x3, speed x0.8, value x5 | `spawnEnemy` | x1.08 | 2.01 |
| 9 | Meager Offers | card hand 3 to 2, reroll price x2 | `CARD_RULES.hand`, `rerollMult` | x1.05 | 2.12 |
| 10 | Warlord's Wrath | boss health +50%, enemy damage to the castle +10% | boss factor, `dmg` | x1.10 | 2.33 |

Order logic: the first four are number changes and teach the system. Tiers 5 and 6 attack the economy, the game's real lever (`CLAUDE.md`: money is what decides difficulty the most). Tiers 7 to 10 change behaviour, and by then the player has the cards to answer them.

Reference points against the modes being removed, computed from `DIFFICULTY` for a 12 wave window (health growth, count and loot together):

| Old mode, wave 12, relative to Normal | Pressure |
|---|---|
| Hard | x1.20 |
| Nightmare | x1.68 |

Tier 3 (x1.35) is roughly the old Hard. Tier 6 (x1.73) is roughly the old Nightmare at wave 12. Tiers 7 to 10 go past anything the old modes offered. Over a 12 wave window Nightmare is not extreme. Its problem was the long tail, where the same gap compounds past 20x by wave 30.

### 4.3 Why not keep hard and nightmare as presets

Each needed its own bench pass (three columns in the `CLAUDE.md` table). A ladder is one function with one product, `M_A`, and one place to adjust. Ascension also never hides content behind difficulty, which is what made the old modes feel like a re-skin.

---

## 5. The retuned curves

### 5.1 The three functions

```
Enemy health  waveHp(c, w, L, A) = 3 * 1.21^(w-1) * 1.08^(c-1) * PI(L)^0.7 * M_A
Income        loot per kill      = max(2, round(lootHp(w)^0.8 * loot_A))
                                   lootHp(w) = 3 * 1.15^(w-1), chapter local
                                   loot_A    = 0.9 at tier 0, 0.81 from tier 1 up
Tower damage  archer damage      = 1.6 * 1.35^(tl-1) * towerMult * cardArcher(L)
                                   cardArcher = archerDmg * archerRate, capped (5.3)
```

All three are the current functions with three terms added: `P_c`, `PI^0.7` and `M_A`. The base shape does not change.

### 5.2 Worked tables

Base curve, chapter 1, level 1, tier 0. This is today's Normal:

| Wave | Health per warrior | Loot per warrior | Enemies | Total wave health |
|---|---|---|---|---|
| 1 | 3 | 2 | 8 | 24 |
| 3 | 5 | 3 | 14 | 70 |
| 6 | 8 | 4 | 22 | 176 |
| 9 | 14 | 5 | 31 | 434 |
| 12 | 25 | 7 | 39 | 975 |

Health per warrior (`ceil`), tier 0, by chapter and deck level:

| Chapter | Deck level | Wave 1 | Wave 6 | Wave 12 |
|---|---|---|---|---|
| 1 | 1 | 3 | 8 | 25 |
| 1 | 4 | 4 | 9 | 28 |
| 1 | 7 | 4 | 10 | 30 |
| 3 | 1 | 4 | 10 | 29 |
| 3 | 4 | 4 | 11 | 32 |
| 3 | 7 | 5 | 12 | 35 |
| 6 | 1 | 5 | 12 | 36 |
| 6 | 4 | 5 | 13 | 40 |
| 6 | 7 | 6 | 14 | 44 |

Bosses at level 1, tier 0: wave 12 boss (x8) is 200 health in chapter 1 and 288 in chapter 6. Mini boss (x3, wave 6) is 24 and 36.

Ascension multiplies the health column by `M_A`. Chapter 3, wave 12, level 4, tier 5: `32 * 1.50 = 48` against 32 at tier 0.

### 5.3 Caps, so the pile stays stable

`CLAUDE.md` says the multiplicative pile is where this game breaks. Levels add a multiplier to it, so each limit below is enforced in a function that already exists:

| Cap | Value | Where |
|---|---|---|
| Card damage product (`archerDmg * archerRate * allDmg`) | 3.5 at most | `cardDamage`, `towerStats` |
| Card `loot` multiplier (`tithe`, `goldFever`) | 1.6 at most | `computeMods` |
| Hero level multiplier on weapons | 1.6 (reached at level 7 by construction) | `updatePlayer` |
| Forge and Power repeatables | stay capped at 3, as today | `REPEAT_COST_MULT` rules |
| Meta multiplier on towers | none, towers are not levelled in the meta | section 2.1 |

At level 7 with the reference stacks, `archerDmg * archerRate` is `1.64 * 1.64 = 2.7`, under the 3.5 cap. The cap guards against stack abuse and does not change the reference case.

### 5.4 What breaks if card levels are added without the retune

From the numbers above.

1. **A level 7 deck gives 1.45 free waves.** PI at level 7 is 1.319. Health grows 1.21x per wave, so a 32% damage gain is `ln 1.319 / ln 1.21 = 1.45` waves. In a 12 wave chapter that is 12% of the chapter, and the last stretch including the boss lead-in is cleared with room to spare.
2. **It does not wear off.** Income already decays 7.6% per wave. A flat damage gain does not touch income, so the extra headroom does not shrink as waves go on. The game moves from "the curve eventually beats you" to "the curve beats you only if you misplay". That is the bimodal outcome `CLAUDE.md` documents: "small changes go from losing at wave 30 to never losing".
3. **The player gets no signal.** Chapter 1 at level 7 plays like chapter 1 at level 1, only easier. Players spend hundreds of runs getting stronger and are rewarded with less challenge.
4. **Ascension breaks.** Every tier is calibrated at level 1. A level 7 deck is worth about x1.32 in health terms, which pays for tiers 1 to 3 (cumulative x1.35) before the player picks one. The first meaningful tier becomes tier 4.
5. **The chapter ramp breaks.** `P_c` ends at 1.47. A maxed deck cancels `1.47 / 1.32`, leaving a real step of only 1.11 from chapter 1 to chapter 6. The endgame chapters feel like chapter 1.
6. **Hand retuning does not scale.** The alternative to a formula is retuning by hand after each card or level change. The notes say every card value had to be halved once already. Doing it per level, per chapter and per tier is 7 x 6 x 10 combinations and nobody can maintain that.

### 5.5 Targets the retune has to hit (HYPOTHESIS, set by the bench)

Autopilot clear rate at tier 0 with the expected deck level for the chapter. Humans have historically reached about 36 to 52% of autopilot waves (Normal 20 vs 55, Nightmare 15 vs 29), so the human target sits 30 points under the autopilot.

| Chapter | Expected deck level | Autopilot clear rate | Human clear rate (target) |
|---|---|---|---|
| 1 | 1 | 95% | 65% |
| 2 | 1 to 2 | 90% | 60% |
| 3 | 2 to 3 | 85% | 55% |
| 4 | 3 to 4 | 80% | 50% |
| 5 | 4 to 5 | 75% | 45% |
| 6 | 5 to 6 | 70% | 40% |

Two exponent checks. If a level 7 deck at tier 0 clears more than 5 points above a level 1 deck in the same chapter, the exponent 0.7 is too low. If it clears less often than level 1, it is too high.

Also on the bench list: chapters have 3 card offers where Normal had about 2.4 per 12 waves, which is about +0.6 picks of card power before levels. Expect `P_c` or the base health to need a small correction for that.

---

## 6. What this costs to build in Godot

Costs are engineering days for one person who knows the codebase, in the convention of port plan 3.11, without playtesting. M1 to M5 assume the port plan's own phases exist: the simulation ported, the seeded RNG (2.6) and the headless bench.

| Phase | Work | Touches | Days | Ships alone? |
|---|---|---|---|---|
| M0 | Port plan P0 to P2: core loop in Godot, seeded RNG, headless bench | port plan 2.13 | per port plan | yes, a port of today's game |
| M1 | **Chapter 1 playable.** `ChapterDef` resource, 12 wave run, mini boss at 6, chapter boss at 12, run end screen. Delete `DIFFICULTY` and the `sg-diff` key. Normal becomes the base curve | `config.ts` (`WAVES`, `waveHp`, `waveCount`), `updateWaves`, `killEnemy` | 4 | **yes. First playable and testable build** |
| M2 | Card offers at waves 3, 6, 9 as a bottom sheet with a 12 s auto pick (port plan 3.2) | `pickCard`, `drawHand`, `CARD_RULES` | 2 | yes |
| M3 | Profile save: gold, copies, levels, unlocks, deck. Local versioned JSON | new `Profile` autoload, port plan 2.9 | 3 | yes |
| M4 | Meta screens: collection, deck builder, level up, end of run chest | UI layer, port plan 2.7 | 6 | with M3 |
| M5 | Level multiplier in `computeMods`, PI computation, `waveHp(c, w, L, A)`, caps from 5.3, bench reports PI per deck | `cards.ts`, `config.ts`, bench | 4 | with M4. **Calibration happens here** |
| M6 | Chapters 2 to 6: layouts, enemy intros (Shieldbearer 1, Necromancer 2, Burrower 1, Sapper 4, Warlord aura 1), chapter bosses, unlock table | `ENEMY_KINDS`, `updateEnemies`, port plan 3.7 | 14 | one chapter at a time |
| M7 | Ascension: 10 modifiers behind one `M_A` and a modifier list | `enemyStats`, `PAD_DEFS`, `CARD_RULES`, `SHAMAN` | 5 | yes |
| M8 | Heroes: Ranger and Warden, level perks and actives | `HeroDef`, port plan 3.6 | 8 | one hero at a time |
| M9 | Tools (3) and tower types (Mortar, Banner, Frost) with the 3 slot loadout and generic plots | port plan 3.8, 3.9, `PAD_DEFS` | 12 | partly |
| M10 | The Depths and the daily seed, leaderboard schema change | `leaderboard.ts`, `supabase/schema.sql` | 5 | yes |
| M11 | Balance passes with the bench against section 5.5, after each of M6 to M9 | bench | 8, spread out | n/a |

New work beyond the port: about 60 to 65 days of one person, 12 to 13 weeks with the balance passes inside. It assumes one art source (the CC0 kits). The two extra heroes and the new tower models need characters and pieces from the same families (port plan 3.6).

**Ship order.** M1, then M2. At that point there is one playable chapter with the card draft and a finite run, and nothing else. That is enough to test chapter length, offer rate, and the bench against the Normal curve. M3 to M5 give the loop "play, earn, level, play again", which is the one part of the design that cannot be judged on paper. M6 onward is content, one chapter at a time, each playable alone.

Do not start M6 until M5's bench shows a level 7 deck inside the section 5.5 band. Content built on an uncalibrated curve gets rebuilt.

### 6.1 Leaderboard and schema (M10)

`supabase/schema.sql` has `wave between 1 and 300` and `seconds >= 5 + (wave-1) * 18` as checks, both built for one endless wave count. New columns: `mode` (`chapter`, `depths`, `daily`), `chapter`, `ascension`, `floor`, `seed` (nullable), `version`. The plausibility check becomes per mode. Levels and decks live on the device, so the server cannot verify that a score used a level 7 deck. Options in order of effort: (a) accept it and store PI in the row so boards can be filtered, or (b) leaderboards for the Depths and the daily only, at a fixed loadout. Recommendation: (a) now, (b) if cheating shows up.

---

## 7. Risks and honest counter-arguments

### 7.1 Where the design can go wrong

| # | Risk | Why it is real | Mitigation | Fallback |
|---|---|---|---|---|
| 1 | PI does not predict real difficulty | it is a proxy from kill shares. An economy heavy deck has PI near 1 and may still be much stronger | the bench measures clear rate per archetype (damage heavy, economy heavy, helper heavy) at each level, and the exponent is fitted to that | cap economy card levels at +30% instead of +60% |
| 2 | Levels feel pointless because the curve eats them | net gain at level 7 is 8.7%, and the health bars are visibly bigger | show a Threat rating on the loadout screen, show the damage numbers going up, and give real perks at hero levels 4 and 7 | lower the exponent from 0.7 to 0.5. The player then keeps `x^0.5`, about 15% at level 7 |
| 3 | Closed chapters lose what is good about the game: a castle that grows over 20 minutes | 12 wave runs reach 18 of 26 pads at most | the Depths restores the long run with the full ring | lengthen chapters to 15 waves, a one constant change in the formula |
| 4 | Content volume | M6 to M9 is about 40 of the 60 days: six chapters, five new enemies, three heroes, three towers, three tools | each chapter ships alone. Chapters 1 to 3 are already a complete product | launch with 3 chapters and 2 heroes, add the rest as updates |
| 5 | Grind | about 100 runs for a full deck is long | no timers, no chest waits. The 40% random copy share and the post-loss gold bonus soften bad luck | levels 1 to 5 only, and halve the copy and gold costs |
| 6 | The hero active breaks the one thumb design | the strength of the game is that one thumb plays it | level 7 only, one button, never needed for the autopilot clear targets | cut the active, keep the passive |
| 7 | Ascension modifiers interact in ways the product `M_A` hides | tier 5 (clear heal halved) and tier 6 (costs +15%) both hit the economy and compound with `loot_A` | bench every tier alone and cumulatively, and adjust HP-eq from data | merge tiers 5 and 6, or drop one |
| 8 | A deck of 8 reduces run variety | 3 offers from 8 cards means most runs see nearly the same cards | each offer draws from the deck minus cards already taken, and epic cards raise the ceiling | add a "wild" offer per chapter drawn from all owned cards |
| 9 | The curve changes before the bench exists | M1 to M5 all change the curve, and the bench is the only proof nothing broke | the bench is part of M0 and runs before every merge in M1 to M5 | none, it is a hard prerequisite |
| 10 | Local progression is trivially editable and the board cannot tell | the profile is a JSON file on the device | section 6.1 | sign the save, which only slows the problem |

### 7.2 Counter-arguments to this design

- **"Clash Royale levels are the genre."** True, and a steep vertical ladder is what keeps Clash players for years. This design argues that this economy cannot take one, with the numbers in 5.4. That is a judgement about balance cost, not a law. If the goal is a long lived live game, a steeper ladder (+15% per level, exponent 0.5) is a legitimate choice. It needs a bigger bench and an owner who keeps tuning it.
- **"Chapters break the tower defense fantasy."** A closed 12 wave run is a different game from one long defense where the base grows. The Depths and its full pad ring are the answer, but a player who loves the old run may feel the main mode is a tutorial for it. If playtests say so, chapters become acts of one run that carries state forward, at the cost of the closed economy and a harder balance problem.
- **"Ascension is a grind for people who already won."** It is, by design, and only the endgame. Nothing in the first six chapters needs it.
- **"A deck of 8 narrows the roguelike."** Yes. The wild offer in risk 8 is the cheap fix.
- **"60 days is too much."** Chapters 1 to 3, one extra hero and the meta layer are about half of it and make a complete game. The rest is optional.

### 7.3 What this document does not claim

- It does not claim that `P_c = 1.08^(c-1)`, the 0.7 exponent, the caps, the HP-eq per tier, the copy and gold ladders or the target clear rates are right. They are starting values for the bench. The shape of the formula is the part to argue with.
- Nothing has been run. Every table is computed from the formulas and the numbers in the source. The port plan (1.5) notes the autopilot is optimistic against humans, which is why the human target is set 30 points lower.

### 7.4 Open questions for Ahmed

1. Closed chapters (this design) or one continuous run in acts? It is the largest structural choice and changes the balance work the most.
2. Is about 100 runs, 11 to 13 hours, the right road to a full deck, or should levels stop at 5?
3. Does a hero active button at level 7 fit a one thumb game?
4. Leaderboards: one per mode, per chapter and tier, or only the Depths and the daily seed?
5. Are Spanish and English both required for the new content? Cards, chapters and modifiers add roughly 80 strings to the 128 in `src/i18n.ts`.
6. Does the new schema live in the existing Supabase project, keeping the history, or in a new one?

---

## Appendix: numbers used

| Item | Value | Source |
|---|---|---|
| Normal `grow`, `mid`, `late` | 1.21, 1.20, 1.22 | `DIFFICULTY` in `src/config.ts` |
| Hard, Nightmare `grow` | 1.22, 1.24 | same |
| Count multiplier Normal, Hard, Nightmare | 1.4, 1.45, 1.6 | same |
| Loot multiplier Normal, Hard, Nightmare | 0.9, 0.85, 0.8 | same |
| `lootHp` | `3 * 1.15^(min(w,25)-1) * 1.12^max(0,w-25)` | `src/config.ts` |
| Income per HP decay | `1.15^0.8 / 1.21 = 0.924` per wave | derived |
| Boss today | x6, every 5 waves | `WAVES.bossHp`, `WAVES.bossEvery` |
| Card rarity weights | 55 / 35 / 10 | `RARITY_WEIGHT` in `src/game/cards.ts` |
| Hand size, reroll | 3, `5 + wave`, x1.5 each | `CARD_RULES`, `rerollCost` |
| Tower level scaling | damage 1.35x, cooldown 0.92x, range +0.3, max 7 | `TOWER_UPGRADE` |
| Run time floor | `5 + (wave-1) * 18` s | `supabase/schema.sql` |
| Kill shares | archers 55 to 78%, cannons 0 to 19% | port plan 1.5, `CLAUDE.md` |
