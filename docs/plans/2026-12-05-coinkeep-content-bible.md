# Coinkeep content bible: runs, heroes, cards, tools, enemies, towers

Status: design proposal, planning only. No code, no branch, nothing deployed.
Suggested repo path: `docs/plans/2026-12-05-coinkeep-content-bible.md`
Builds on: `2026-12-05-coinkeep-godot-port-plan.md` (the port plan) and
`2026-12-05-coinkeep-progression-redesign.md` (the redesign).

Revision note: the first version of this document was cut into chapters. That framing is withdrawn. The unit of play is a **run**: wave 1 to a win or a death, one session. Everything else, unlocks, card levels, heroes, tools, happens between runs. The redesign's chapter split is superseded on this point and its numbers are adapted here rather than restated; section 1.6 shows the conversion, and every place a chapter number still holds is labelled as such.

What was read: the full source archive (23 TypeScript files, 6,244 lines under `src/`), `src/config.ts`, `src/game/cards.ts`, `src/game/stats.ts`, `src/game/sim.ts`, `src/i18n.ts`, `supabase/schema.sql`, `CLAUDE.md`, and the two earlier documents. Every existing number is quoted from those files. Every new number is derived from the existing formulas or marked HYPOTHESIS for the bench.

---

## 0. What this document does, and the positions it takes

| # | Position | Why |
|---|---|---|
| 1 | A run is 20 waves, one session, 7 to 9 minutes, ending in a wave 20 boss or a dead castle. | It is the length humans already play. `CLAUDE.md` records real players stopping at 15 to 20 waves on Normal. The run makes that the finish line instead of a wall. |
| 2 | Difficulty is a threat ladder of 10 tiers chosen before the run. Each tier adds one modifier, one enemy kind and one boss mechanic. | One ladder replaces the two deleted modes and the chapter ramp. The player picks the pressure, and the pressure is the content order. |
| 3 | Between runs the player earns gold and copies, levels cards, heroes and tools, and unlocks. Nothing persists inside a run. | A run is a closed economy, so its 20 waves can be tuned once. |
| 4 | Cards go from 28 to 60 in 8 families. The 28 stay, 22 unchanged and 6 reworked. | A deck of 8 drawn from 28 gives one viable archetype per family at most. Twelve archetypes need 5 to 7 cards per family. |
| 5 | Heroes go from 3 to 8, each a different attack shape, not a different stat line. | A hero that only changes numbers is a skin. |
| 6 | Tools go from 3 to 8, bought with in-run coins, 1 to 3 charges per run, never with money or meta gold. | A tool is a coin sink. A sink bought outside the run is a pay-to-win lever. |
| 7 | Enemies go from 4 kinds to 12, plus 11 bosses, one per threat tier. Towers go from 2 to 8. | Ten new cards and five new heroes need targets and answers. |
| 8 | The collection is calibrated so 3 runs a day (about 25 minutes) maxes everything in about 5 months, and a regular player has a maxed deck by month 2. | This is the request: months, not days. Section 6 does the arithmetic and says where it fails. |
| 9 | The authored novelty is about 6 weeks. Months come from mastery and collection, not from more waves. | Section 6.6 says it plainly and lists the cheapest ways to stretch it. |

Where this document disagrees with the request as written:

- "expand Hero, Cards, Tool, and everything": it does, capped at 60 cards, 8 heroes, 8 tools, 8 towers and 23 enemies. Beyond that the binding constraint is player learning time, not content supply (section 7.3).
- "the player can finish it in months": for a player doing 3 runs a day, about 5 months to a maxed collection. For 1 run a day, about 15 months. Section 6.5 gives the levers and 6.6 says which one I would pull.

---

## 1. What a run is

### 1.1 The shape

| Element | Value | Where it comes from |
|---|---|---|
| Waves | 20, starting at wave 1 every run | a run is the unit, so it always starts at the beginning |
| Duration | 7 to 9 minutes, ceiling 11 | 20 waves at 21 to 26 s each: spawn window 13 s (`WAVES.spawnWindow`), break 8 s (`WAVES.breakTime`), plus kill time |
| Mini bosses | waves 5, 10, 15, health x3 the wave's warrior | replaces `WAVES.bossEvery` 5, which already puts a boss on every fifth wave |
| Final boss | wave 20, health x8, the tier's mechanic | the win condition the game does not have today |
| Card offers | after waves 3, 6, 9, 12, 15, 18: 6 per run | 1 per 3.3 waves, above the current 1 per boss |
| Economy | fresh pad ring, 0 coins, full castle at wave 1 | a closed economy per run, so one tuning pass per tier |
| Ends | wave 20 boss killed, or the castle falls | the two states the score screen needs |
| Resume | wave boundaries only, as a crash guard | port plan 2.9. Not a checkpoint: a run is one session |

Wave 20 is 113 health per warrior and 7,006 total wave health, against 3 and 24 at wave 1. The whole run is 31,724 wave health and pays out about 7,183 coins (`waveCount * enemyStats.value` summed over 20 waves plus four boss values of 10x). That is the economy the 14 to 18 towers of a run have to be built from.

### 1.2 A run's arc

| Waves | What the player is doing | Cumulative income |
|---|---|---|
| 1 to 3 | First archer, power pad, second archer. Pads at 10, 15, 25 (`PAD_DEFS`). First card offer at 3 | 80 |
| 4 to 6 | Cannon, kennel, forge. Mini boss at 5. Second offer at 6 | 280 |
| 7 to 10 | Mid ring pads (40 to 220). The tier's new enemy arrives at 7. Mini boss at 10. Third offer at 9 | 800 |
| 11 to 15 | 280 to 700 pads. Fourth and fifth offers. Mini boss at 15 | 2,500 |
| 16 to 20 | Outer ring pads (850 to 2,600) become reachable for the first time. Final boss at 20 | 7,100 |

That last row is the one thing a 12-wave chapter could not do: at 20 waves the outer ring is reachable, so the 8 pads the port plan wanted to cut (3.12) get a purpose.

### 1.3 Difficulty: the threat ladder

Threat 0 is the tutorial and is always available. Threats 1 to 10 are the ladder: clearing tier `t` unlocks `t + 1`. Each tier is one modifier, one new enemy kind and one boss mechanic.

`M_t` is the health-equivalent multiplier, taken from the redesign's ascension table (4.2). The modifiers are the same list; the change is that the ladder is now the campaign rather than an endgame.

| Tier | Modifier | HP-eq `M_t` | New enemy at wave 7 | Final boss mechanic |
|---|---|---|---|---|
| 0 | none (tutorial) | 1.00 | none | Skeleton Warlord: aura, nearby enemies +25% speed and +15% damage |
| 1 | Lean Pockets: loot -10% | 1.11 | Shieldbearer | Shield Captain: takes half damage while shieldbearers live |
| 2 | Thick Hides: enemy health +10% | 1.22 | Golem | Golem Heart: armour 4, immune to slows below 0.6 |
| 3 | Swarm: count +20%, health per enemy -8% | 1.35 | Necromancer | Grave Lord: raises the last dead every 6 s |
| 4 | Fast March: enemy speed +10% | 1.42 | Harpy | Harpy Queen: dives towers, spawns two harpies on landing |
| 5 | Brittle Wall: castle max health -20%, clear heal halved | 1.50 | Burrower | Burrow King: submerges 4 s every 15 s, untargetable |
| 6 | Tax Collector: pad and upgrade costs +15% | 1.73 | Sapper | Siege Master: sappers in pairs, targets the strongest tower |
| 7 | Veteran Mages: mage share x2, heal 25% | 1.87 | Hexer | Hexer Lord: disables three towers for 3 s |
| 8 | Elite Escorts: one elite at waves 4 and 8 | 2.01 | Leech | Leech Mother: heals from all castle damage on the field |
| 9 | Meager Offers: hand 3 to 2, reroll x2 | 2.12 | none (all kinds) | The Usurper: shield at 100%, summon at 60%, aura at 30% |
| 10 | Warlord's Wrath: boss health +50%, castle damage +10% | 2.33 | none | The Usurper, all three phases at once |

The ladder in one formula, the redesign's 3.3 with `P_c` and `M_A` merged into `M_t`:

```
waveHp(w, L, t) = 3 * 1.21^(w-1) * PI(L)^0.7 * M_t        w = 1..20
```

Three notes on that formula:

1. `PI` is computed from a 1-copy reference instead of `ceil(max/2)`, because a 20-wave run only sees 6 picks (section 3.14). With one stack per card, the starter deck's PI at level 7 is **1.184**, not the redesign's 1.319. Levels scale a smaller increment when a run stacks less.
2. The exponent stays 0.7. At PI 1.184 that means enemies get x1.126 and the player keeps 5.2%, about 0.25 waves. That is a slower second axis than the redesign's 8.7%, and it is the honest consequence of a shorter run. If the bench says levels are invisible, lower the exponent to 0.5 (the player then keeps 8.8%) rather than raising the level increments.
3. `M_t` is one number, not `P_c * M_A`. Chapters multiplied a ramp by a tier product; a single ladder cannot, so the ramp is gone and the tiers carry all the pressure.

### 1.4 What happens between runs

| Step | Screen | What it does |
|---|---|---|
| 1 | Result | waves cleared, time, kills by source (the `WaveLog` data), and the chest |
| 2 | Chest | gold and copies. Gold `round(8 * waves * (1 + 0.15 * (tier - 1)))` + 60 if the boss died + 40 on a first clear. Copies `round(4 + 0.75 * waves + 6 if the boss died)` |
| 3 | Collection | level up cards, heroes and tools with the gold and copies |
| 4 | Deck | 1 hero, 8 cards, 1 tool, 3 tower types |
| 5 | Threat | next tier, or replay for copies |
| 6 | Run | back to wave 1 |

| Run | Gold | Copies |
|---|---|---|
| Tier 0, 20 waves, first clear | 260 | 25 |
| Tier 0, repeat | 220 | 25 |
| Tier 10, repeat | 436 | 25 |
| Died at wave 12 | 96 | 13 |
| Died at wave 5 | 40 | 8 |
| Died before wave 1 | 0 | 4 |

Copies are the floor that makes a bad run pay: 4 minimum, and 60% of them go to the 8 cards in the deck that was played, so a run always advances the deck the player used.

### 1.5 The four things a run can be

| Mode | Length | What it is | Unlock |
|---|---|---|---|
| Threat run | 20 waves, 7 to 9 min | the campaign, tiers 0 to 10 | from the start |
| Depths | 20 waves per floor, endless | the same 20 wave run with the floor's modifier added and kept, leaderboarded | tier 10 clear |
| Daily seed | 20 waves | one tier, one seed, same for everybody, a bonus chest for the first clear | tier 3 clear |
| Free run | 20 waves | any tier already cleared, no chest, for testing a deck | tier 1 clear |

All four are the same 20 wave loop with a different stop condition and a different modifier source. That is the point of the run framing: one loop, four reasons to play it.

### 1.6 What of the redesign still holds, and the conversion

The redesign was written in chapters. Most of it survives because a 12-wave chapter and a 20-wave run are the same session.

| Redesign element | Status | Conversion |
|---|---|---|
| 12-wave chapter, 6 to 8 min | replaced | a run is 20 waves, 7 to 9 min. Same session length, so every hours figure in section 6 transfers 1:1 |
| 6 chapters | replaced | 11 threat tiers (0 to 10). The 72 authored waves become 3.6 runs of the old ladder, but the run replays waves 1 to 20 every time, so the authored surface is 20 waves times 11 modifiers, not 72 waves once |
| `P_c = 1.08^(c-1)` | dropped | folded into `M_t`. A single ladder cannot multiply a ramp by a product |
| Card level curve `1 + 0.10 * (l-1)` | holds | unchanged |
| Copy and gold ladders (92 / 53 / 30 copies, 1,820 gold) | holds | unchanged |
| Gold and copy per run | adapted | `waves` is now 1 to 20 instead of 1 to 12, so a full clear pays 260 instead of 196, and the tier ramp replaces the separate ascension bonus |
| Deck of 8, 1 hero, 1 tool, 3 towers | holds | unchanged |
| Card offers 3 per chapter | adapted | 6 per run, one per 3.3 waves |
| Ascension tiers 1 to 10 | holds | they are the threat ladder now |
| Depths, daily seed | holds | both are 20-wave runs |
| Meta screens, save, leaderboard schema | holds | unchanged |
| The `P_c` clear-rate targets (redesign 5.5) | replaced | per-tier targets in section 6.4 |

Two numbers that must be re-benched because of the conversion: the PI reference (1 stack, section 3.14) and the per-tier clear rate.

### 1.7 The risks this framing creates

| # | Risk | Why it is real | Mitigation |
|---|---|---|---|
| 1 | Every run replays waves 1 to 5, which are easy | 5 of 20 waves, about 2 minutes, are warm-up | at tier 3 and above, offer a fast start: begin at wave 3 with two pads pre-built and 40 coins |
| 2 | A run has no mid-run save | a phone call at wave 17 loses 6 minutes | wave-boundary resume (port plan 2.9), which is 3 days and is already in the redesign's M3 |
| 3 | 20 waves at 62 enemies is heavy on a phone | wave 20 is 62 entities before separation | the port plan's 3.5 change (half the count, double the health) is now more valuable, not less |
| 4 | 6 offers against 8 cards leaves 2 cards unfired | a deck where 2 cards never appear feels wasteful | the offer hand always contains one card not yet taken, so breadth comes before depth. If it still feels bad, the deck drops to 6 |
| 5 | One run is one difficulty, so a player who cannot clear tier 5 has nothing else to do | the ladder is linear | free runs at cleared tiers and the Depths are always open, and both pay copies |

---

## 2. Heroes

### 2.1 What a hero is in this game

The hero is the only thing the player moves. Today it is one stat block (`PLAYER` in `config.ts`), one model (the KayKit Rogue) and two weapons picked automatically: sword if an enemy is within `sword.range` 1.5, otherwise bow. Power pads multiply both by 1.4 per level. `CLAUDE.md` records the known problem: "the knight matters little from wave 7 on".

The fix is not bigger hero numbers. It is heroes whose damage arrives in a different shape, so the hero keeps a job the towers cannot do. Eight shapes:

| Shape | Job the towers cannot do | Heroes |
|---|---|---|
| Single target burst | Kill the one thing that matters (boss, hexer, necromancer) | Rogue, Falconer |
| Sustained ranged | Cover a lane the towers cannot reach | Ranger |
| Area denial | Hold a clump at the wall | Warden, Alchemist |
| Economy | Turn movement into money | Tinker, Coin Blade builds |
| Bodies | Add targets the enemy must chew through | Necromancer |
| Multiplier | Make the towers better by standing still | Bannerlord |

### 2.2 The roster

Sword and bow are damage, range in tiles, cooldown in seconds, read by `updatePlayer` from a `HeroDef` resource. `L1 DPS` is the better weapon with no cards. `L7 DPS` applies the level rule: weapon damage times `m(7) = 1.6`.

| # | Hero | Sword (dmg/range/cd) | Bow or alt (dmg/range/cd) | Speed | Magnet | L1 DPS | L7 DPS | Unlock |
|---|---|---|---|---|---|---|---|---|
| 1 | Rogue | 2.0 / 1.5 / 0.35 | 1.0 / 5.0 / 0.55 | 4.4 | 1.8 | 5.7 | 9.1 | start |
| 2 | Tinker | 1.4 / 1.4 / 0.40 | 0.8 / 4.5 / 0.60 | 4.5 | 2.0 | 3.5 | 5.6 | threat 1 clear |
| 3 | Ranger | 1.2 / 1.5 / 0.35 | 1.6 / 6.5 / 0.45 | 4.6 | 2.2 | 3.6 | 5.7 | threat 3 clear |
| 4 | Falconer | 1.2 / 1.4 / 0.40 | 1.2 / 5.0 / 0.50 + falcon 1.5 dps | 4.5 | 2.0 | 3.9 | 6.2 | threat 4 clear |
| 5 | Warden | 3.2 / 1.7 / 0.50 (cleave) | 0.6 / 4.0 / 0.60 | 4.0 | 1.8 | 6.4 | 10.2 | threat 6 clear |
| 6 | Alchemist | 1.2 / 1.3 / 0.60 | flask 1.5 / 3.5 / 0.90, splash 1.2 | 4.2 | 1.8 | 2.0 (+splash) | 3.2 (+splash) | threat 8 clear |
| 7 | Necromancer | 1.2 / 1.5 / 0.40 | 0.7 / 4.5 / 0.60 | 4.3 | 1.9 | 3.0 + 4.8 | 4.8 + 10.0 | threat 9 clear |
| 8 | Bannerlord | 2.4 / 1.6 / 0.40 | 1.0 / 5.0 / 0.55 | 4.0 | 1.8 | 6.0 | 9.6 | threat 10 clear |

Necromancer's second figure is its skeletons at the cap (6 at level 1, 10 at level 7).

### 2.3 Per hero

**1. Rogue** (start). Baseline, no signature. 2.0 at 0.35 s is 5.7 dps, one-shots a wave 1 warrior (3 HP) and takes two hits on a wave 7 warrior (10 HP). Bow for pulling and for bats.
- Level 4: the first hit on a full health enemy deals +50%.
- Level 7 active: Shadowstep, dash 3 tiles, next slash x3, 20 s cooldown.
- Bad at: crowds, flyers, and anything that needs a tower repaired.
- Tiers: strong 0 to 2, weak 3 and 6.

**2. Tinker** (threat 1 clear). The economy hero. Signature: pad build time -40% (`padDelay` 0.4 s to 0.24 s and the payment rate x1.4), all pad costs -10%, and a repair pulse on the nearest damaged tower every 6 s for 20% of its max HP. The pulse does nothing until sappers appear at tier 6, which is why the Tinker is the answer to that tier.
- Level 4: build time -55%, repair 30%.
- Level 7: a free trap on the nearest empty pad every 2 waves, trap damage x2.
- Bad at: combat (3.5 dps, the lowest melee), bosses, and killing anything.
- Tiers: strong 0, 5 and 6, weak 2 and 9.

**3. Ranger** (threat 3 clear). Signature: every bolt pierces 1 extra enemy, the `piercingBolt` mod for free. Range 6.5 covers a lane from the pad ring.
- Level 4: pierce +2.
- Level 7: Volley, 5 arrows in a cone at 70%, 20 s cooldown.
- Bad at: melee (1.2), flat armour (many small hits), and the Golem, which is the enemy in its own unlock tier. That is deliberate: the Ranger is the reward for clearing tier 3, not the answer to it.
- Tiers: strong 4 and 5, weak 1 and 2.

**4. Falconer** (threat 4 clear). Signature: a falcon that flies, attacks independently at 1.5 dps, prioritises flyers, and marks its target so everything deals +20% to it. Reuses the helper movement in `moveTowards`.
- Level 4: falcon 2.4 dps.
- Level 7: marks up to 3 targets at +35%.
- Bad at: armour (small hits), crowds, and it does not collect coins, so it is a slow earner.
- Tiers: strong 3 and 4, weak 2 and 6.

**5. Warden** (threat 6 clear). Signature: every slash cleaves, the `whirlwind` mod for free. 3.2 per hit is the highest single hit in the roster, which flat armour punishes least.
- Level 4: cleave radius +30%.
- Level 7: Shout, enemies within 4 tiles move at 0.5x for 4 s, 20 s cooldown.
- Bad at: flyers (1.09 dps), economy (4.0 speed, 1.8 magnet), ranged pressure.
- Tiers: strong 1, 2, 8 and 9, weak 4 and 5.

**6. Alchemist** (threat 8 clear). Signature: flasks splash 1.2 tiles for 1.5 at 0.9 s, and every 5th flask is a potion that alternates a 3% castle heal and a 2 s freeze in 2 tiles. The only hero whose damage is mostly area.
- Level 4: every 4th flask is a potion.
- Level 7: every 3rd, potion effects x1.6 (4.8% heal, 3.2 s freeze).
- Bad at: single target (2.0), bosses, and holding a lane alone.
- Tiers: strong 3, weak 0 and 8.

**7. Necromancer** (threat 9 clear). Signature: one skeleton per 4 kills, cap 6, each 4 HP and 0.8 dps, walking at the nearest enemy. Skeletons are targets, so they buy the towers time. Reuses `spawnEnemy` with a friendly flag.
- Level 4: cap 8, skeletons 1.0 dps.
- Level 7: cap 10, skeletons inherit 30% of the card damage mods.
- Bad at: the opening (no kills, no skeletons), armour, and any run where enemies die slowly.
- Tiers: strong 9 and 10, weak 0, 1 and 6.

**8. Bannerlord** (threat 10 clear). Signature: towers within 3 tiles get +15% damage. A tower multiplier that has to stand still, which is a real trade against collecting coins.
- Level 4: aura +22%.
- Level 7: plants a banner every 20 s that extends the aura to 6 tiles for 6 s at +30%.
- Bad at: everything alone, and the outer ring where towers are far apart.
- Tiers: strong 6 and 10, weak 0.

### 2.4 The level curve

One rule, as for cards: weapon damage times `m(l) = 1 + 0.10 * (l - 1)`, plus two milestones.

| Level | Weapon multiplier | What else |
|---|---|---|
| 1 | 1.00 | base |
| 2 | 1.10 | |
| 3 | 1.20 | |
| 4 | 1.30 | passive trait, per hero |
| 5 | 1.40 | |
| 6 | 1.50 | |
| 7 | 1.60 | one active, 20 s cooldown, one button |

Cost is the rare column: 53 copies and 1,820 gold to level 7. Eight heroes is 14,560 gold and 424 copies, about 33 runs of income at 436 gold a run, which is why heroes are a month-two project.

The active button is the one input risk in the design. It exists at level 7 only, it is never required for the clear targets, and it is one fixed button in the lower right, outside the joystick zone. If playtests say it breaks one-thumb play, cut it and keep the passive (redesign risk 6).

### 2.5 Which hero makes which tier easier

`++` much easier, `+` easier, `=` neutral, `-` harder, `--` much harder. Design intent, not a measurement; the bench confirms it per hero per tier.

| Hero | T1 | T2 | T3 | T4 | T5 | T6 | T7 | T8 | T9 | T10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Rogue | + | = | - | = | = | - | = | = | = | = |
| Tinker | + | - | = | = | + | ++ | = | = | - | = |
| Ranger | - | -- | = | ++ | + | = | = | = | = | + |
| Falconer | = | - | ++ | + | = | - | = | = | = | = |
| Warden | ++ | ++ | + | - | - | + | = | + | ++ | + |
| Alchemist | - | = | ++ | + | + | = | = | - | = | = |
| Necromancer | - | - | + | = | = | - | - | = | ++ | ++ |
| Bannerlord | + | = | = | = | = | ++ | + | = | + | ++ |

Read the columns. Tier 2 (Golem, armour 4) is the anti-Ranger tier. Tier 6 (Sapper) has two heroes that are strong at it, one that is fine and three that are bad. Tier 9 is the Necromancer's and the Warden's, which is why the Necromancer unlocks there.

---

## 3. Cards

### 3.1 How the set is organised

Eight families, each with a job. A deck of 8 with fewer than 3 damage cards or no economy card does not clear a run, so the families are also the deck-building constraint (section 7).

| Family | Cards | Job |
|---|---|---|
| A Archery | 9 | scale the archer line, the main damage source (55 to 78% of kills) |
| B Siege | 8 | scale cannons and splash, the answer to armour and clumps |
| C Hero | 10 | make the hero matter past wave 7 |
| D Castle | 8 | survive, which is what the castle actually does |
| E Economy | 9 | turn the run's income curve into towers |
| F Helpers | 6 | wolves and peons, the layer most players never touch |
| G Counters | 6 | specific answers to specific enemies |
| H Risk | 4 | big multipliers with a real cost |

Rarity: 23 common, 22 rare, 15 epic. Weights stay `55 / 35 / 10` (`RARITY_WEIGHT`).

`Unl` is the threat tier whose **clear** unlocks the card. `S` is owned from the start. The rule behind the schedule: a counter unlocks one tier before its enemy appears, or is in the starting set.

Level rule, unchanged from the redesign: the effect increment is multiplied by `m(l) = 1 + 0.10 * (l - 1)`, so level 7 is x1.6. Level 4 also gives the card a draw weight of 1.5 in `drawHand`. `L1` and `L7` are per stack; a card with `max 3` at level 7 with 3 stacks gives three times the L7 figure.

### 3.2 Archery (9)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| sharpArrows | c | 3 | S | archer damage +20% | +32% | tautString, Arrow Cart, Focus Fire | nothing specific, raw damage |
| tautString | c | 3 | S | archer fire rate +20% | +32% | sharpArrows, Suppressing Fire | clumps, by volume of shots |
| hawkEye | r | 2 | T0 | all tower range +20% | +32% | Mortar, Ballista, Banner | long lanes, outer ring |
| Bodkin Points | c | 2 | T0 | archer shots ignore 1 flat armour | ignore 2 | sharpArrows, Twin Nock | Shieldbearer, Golem |
| Focus Fire | r | 2 | T4 | towers target the highest health enemy, +20% to it | +32% | giantSlayer, siegeShot, Falconer mark | bosses, Necromancer, Leech |
| Twin Nock | e | 1 | T6 | each shot fires 2 arrows at 65% | 2 arrows at 74% | sharpArrows, Suppressing Fire | single targets, not armour |
| Arrow Cart | c | 2 | T3 | +4% archer rate per archer tower, cap +20% | +6.4%, cap +32% | wide archer builds, Banner | long waves, not bursts |
| Suppressing Fire | r | 2 | T7 | archer hits slow 10% for 1.5 s | 16% | moat, Frost, Twin Nock | Minions, Harpies, Burrower |
| arrowRain | e | 1 | T10 | every 4th shot fires 3 arrows (+50% arrows) | every 3rd shot fires 5 arrows (+133%) | tautString, Arrow Cart | clumps, escorts |

- `sharpArrows` at 3 stacks level 7 is +96%, and with `tautString` at 3 stacks the product is `1.96 * 1.96 = 3.84`, over the 3.5 cap on `archerDmg * archerRate * allDmg` from the redesign (5.3). That pair is exactly what the cap exists for.
- `Twin Nock` is a trap against armour on purpose: two arrows of 65% each lose 2 to flat armour twice, so against a Shieldbearer with armour 2 it deals `2 * (0.65 * 1.6 - 2) < 0`. The tooltip has to say so.
- `Arrow Cart` at 8 archer towers is at its cap; at 2 towers it is +8%. It rewards the mid ring, the opposite of `Banner` (which rewards clustering).
- `arrowRain` is a product of two things (arrows per volley and shot interval), so it does not land on `m`: L1 is 6 arrows per 4 shots (1.50 per shot), L7 is 5 per 3 (1.67), a ratio of 1.11. In absolute terms that is +50% arrows at level 1 (2.1 waves) and +67% at level 7 (2.6 waves), which puts it between one and two stacks of `sharpArrows`. It multiplies `sharpArrows` and `tautString` on top, which is what makes it the epic.

### 3.3 Siege (8)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| blackPowder | c | 2 | S | cannon splash radius +50% | +80% (1.3 to 2.34 tiles) | Grapeshot, Mortar Emplacement, Arc | clumps, Shieldbearer escorts |
| Grapeshot | c | 2 | T0 | splash +0.3 tiles, +10% damage within 1 tile of impact | +0.48 tiles, +16% | blackPowder, Shatter Shell | tight clumps, Minions |
| Shatter Shell | e | 1 | T2 | cannon hits strip armour for 4 s and the target takes +20% | 6.4 s, +32% | Bodkin, Wardrum, Focus Fire | Golem, Shieldbearer |
| Siege Engineer | r | 2 | T4 | cannon cooldown -12% | -19.2% | Heavy Shot, Banner | sustained waves |
| Mortar Emplacement | r | 2 | T7 | cannon impacts burn 3 s at 15% of the shot per second | 4.8 s at 24% | Grapeshot, boilingOil | Golem, Leech, anything slow |
| Heavy Shot | c | 2 | T6 | cannon damage +25%, cooldown +8% | +40%, +12.8% | Siege Engineer to cancel the cost | bosses, armour |
| siegeShot | r | 2 | T8 | cannons deal x2 to bosses | x2.6 per stack (x4.2 at 2 stacks) | giantSlayer, Focus Fire | the final boss |
| ChainPowder | e | 1 | T8 | every 4th cannon shot fires twice | every 3rd | Siege Engineer, Heavy Shot | clumped waves |

`siegeShot` is one of the six reworked cards. Today it is an integer multiplier (`cannonBoss: 1 + n`), which cannot take `m(l)` without a breakpoint at every level. The rework makes it `1 + 1.6 * n` at level 7, so the two-stack value is x4.2, not x5. Cap `cannonBoss` at x4.5.

`ChainPowder` counts shots, it does not roll a chance, because the simulation has to stay reproducible under the seeded RNG (port plan 2.6).

### 3.4 Hero (10)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| temperedBlade | c | 3 | S | sword damage +30% | +48% | Warden, Quick Hands, Berserk | armour, bosses |
| magnet | c | 2 | S | pickup radius +1.0 tile | +1.6 | lightBoots, Coin Blade, Tinker | nothing, it is income |
| Quick Hands | c | 2 | T0 | sword and bow cooldown -10% | -16% | temperedBlade, piercingBolt | everything, raw rate |
| lightBoots | c | 2 | T2 | move speed +20% | +32% | magnet, Longstride, Coin Blade | sappers, harpies |
| Hunter's Mark | r | 2 | T5 | +20% damage to enemies below 30% health | +32% | Focus Fire, Falconer mark | bosses, Leech |
| Longstride | r | 2 | T5 | dash 2.5 tiles every 6 s | 4.0 tiles every 3.8 s | lightBoots, Warden | sappers, repositioning |
| piercingBolt | r | 2 | T6 | bolts pierce 2 more enemies | pierce 3 | Ranger, Twin Nock | lines, Minions |
| Coin Blade | e | 1 | T7 | each coin picked gives +1% hero damage for 5 s, cap +30% | +1.6%, cap +48% | magnet, Tinker, Peon builds | sustained fights, not bursts |
| Rally Cry | e | 1 | T7 | towers within 3 tiles +15% damage | +24% | Bannerlord, Banner | any tower cluster |
| whirlwind | e | 1 | T9 | the slash hits every enemy in range | +25% cleave damage, +30% radius | Warden, temperedBlade | Minions, escorts, raised minions |

`magnet` at 2 stacks level 7 is 1.8 + 3.2 = 5.0 tiles, most of the clearing. Intended: coin collection is the least interesting verb (port plan 3.5) and the card is the mobile relief valve.

`Coin Blade` is the only card that pays the hero for playing the economy, and it is what makes a Tinker build a damage build.

### 3.5 Castle (8)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| reinforcedWalls | c | 2 | S | +25 max HP and heal 25% of max | +40 max HP, 40% heal | Barbican, Second Wind | burst damage |
| Barbican | c | 2 | T1 | castle takes 8% less damage | 12.8% | reinforcedWalls, Spikes | Leech, bosses |
| Spikes | c | 2 | T1 | attackers take 2 damage per hit | 3.2 | boilingOil, Barbican | Minions, Harpies |
| moat | r | 2 | T1 | enemies within 3 tiles move at 0.7x | 0.565x per stack | Suppressing Fire, Frost | everything, it is time |
| mortar | r | 2 | T3 | clearing a wave heals +15% | +24% | Barbican, Second Wind | attrition |
| boilingOil | r | 2 | T3 | attackers burn 20% of their max HP per second | 32% | Spikes, Mortar Emplacement | Golem, Shieldbearer at the wall |
| Arrow Slits | r | 2 | T4 | the castle shoots nearby enemies for 1 per 1.5 s | 1.6 per 1.5 s | Barbican, Spikes | stragglers, sappers |
| Second Wind | e | 1 | T8 | once per run, at 20% health heal 50% | heal 80% | reinforcedWalls, Last Stand | one bad boss pull |

`boilingOil` at 2 stacks level 7 burns 64% of max HP per second, which kills any non-boss in under two seconds once it is at the wall. Fine, because it only works at the wall, and the bench has to confirm it does not trivialise tiers 0 to 2.

### 3.6 Economy (9)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| discount | c | 2 | S | pad cost -40% | -64% | foundations, Purse | early waves |
| foundations | c | 2 | T1 | upgrade cost -50% | -80% | discount, Thrift | tower leveling |
| Purse | c | 2 | T2 | +12 coins at each wave end | +19 | interest, Compound | early waves |
| Thrift | c | 2 | T2 | tool price -20% | -32% | tool builds, Purse | nothing, it is a sink discount |
| tithe | r | 2 | T3 | enemy coins +10% | +16% | Assay, goldFever | nothing, it is income |
| interest | r | 2 | T4 | +5% of carried coins at wave end, cap 50 | 8%, cap 80 | Purse, Compound | hoarding builds |
| cart | r | 2 | T4 | +30% of table coins at wave end | +48% | peons, Kennel Master | tower-heavy builds |
| Assay | r | 2 | T5 | +1 coin per kill | +2 | tithe, Gold Fever | high kill counts |
| Compound | e | 1 | T8 | interest cap +100 and interest +50% | cap +240, +80% | interest, cart | hoarding builds |

The two cost cards need a hard floor. `discount` and `foundations` multiply, and levels multiply them again: at 2 stacks each and level 7 the multipliers are `0.36^2 = 0.13` and `0.20^2 = 0.04`, so the combined cost is `0.005`, a 99.5% discount. The redesign's cap table needs a third row: combined pad and upgrade cost cannot go below 25% of base. Without it, a level 7 economy deck builds the whole ring for free.

### 3.7 Helpers (6)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| bossBone | c | 2 | T5 | wolves deal x3 to bosses | x4.2 per stack | pack, Kennel Master | the final boss |
| pack | r | 2 | T5 | wolf damage +60% and +3% per wave | +96% | bossBone, Kennel Master | everything, wolves scale with the wave |
| Litter | r | 2 | T6 | peon capacity +40%, delivery +10% | +64%, +16% | cart, Beacon | income, not damage |
| apprentice | e | 2 | T6 | a free peon | free peon + 25% peon capacity | Litter, Beacon | income |
| Kennel Master | c | 2 | T8 | +1 wolf, wolves +10% speed | +1 wolf, +16% | pack, Beacon | chip damage, coin pickup |
| Beacon | e | 1 | T9 | +1 peon, +1 wolf, helpers 25% faster near the hero | +2 of each, 40% | Coin Blade, Rally Cry | all helper builds |

`pack` is the only card whose effect grows with the wave (`cardDamage` already has `1 + 0.03 * G.wave`), which is why it is the strongest helper card and why its increment is capped at +96%.

### 3.8 Counters (6)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| batHunter | c | 2 | S | +60% damage to flyers | +96% | Twin Nock, Arc | Bats, Harpies |
| Wardrum | r | 2 | T0 | shieldbearer armour -1 and +10% damage to armoured | -2, +16% | Bodkin, Shatter Shell | Shieldbearer, Shield Captain |
| silence | c | 2 | T1 | mage healing x0.4 | x0.23 per stack | Focus Fire | Mage, Hexer |
| Grave Salt | r | 2 | T2 | raised enemies spawn at 50% health, +25% damage to undead | 30% health, +40% | Alchemist, Warden | Necromancer, Grave Lord |
| Tremor Sense | c | 2 | T3 | burrowed enemies are visible and take +40% damage | +64% | Suppressing Fire, Watchtower | Burrower, Burrow King |
| giantSlayer | r | 2 | T7 | everything deals +50% to bosses | +80% | siegeShot, Focus Fire | every boss |

`Wardrum` and `Bodkin Points` make armour a solvable problem instead of a wall. Both unlock at tier 0 clear, one tier before the Shieldbearer appears at tier 1.

### 3.9 Risk (4)

| Card | R | Max | Unl | L1 | L7 | Combos with | Counters |
|---|---|---|---|---|---|---|---|
| bloodPact | e | 2 | T9 | all damage +35%, castle max HP -20 | +56%, -32 | Second Wind, Barbican | everything, at a real cost |
| goldFever | e | 2 | T9 | coins +25%, enemies +25% | +40%, +40% | tithe, Assay | nothing, it is a bet |
| Berserk | e | 1 | T9 | hero damage +50% while the castle is below 50% | +80% | Coin Blade, Warden | losing fights |
| Last Stand | e | 1 | T10 | tower damage +2% per 1% of castle HP missing, cap +60% | +3.2%, cap +80% | Second Wind, Barbican | losing fights |

`Berserk` and `Last Stand` are the only cards that reward being behind, which is what makes a losing run interesting. They are capped because a 1% health castle would otherwise be a 100% damage buff.

### 3.10 The unlock schedule

| Tier cleared | Cards unlocked | Count |
|---|---|---|
| start | sharpArrows, tautString, blackPowder, temperedBlade, magnet, reinforcedWalls, discount, batHunter | 8 |
| 0 | hawkEye, Bodkin Points, Grapeshot, Quick Hands, Wardrum | 5 |
| 1 | silence, moat, foundations, Barbican, Spikes | 5 |
| 2 | lightBoots, Purse, Thrift, Shatter Shell, Grave Salt | 5 |
| 3 | Arrow Cart, mortar, boilingOil, tithe, Tremor Sense | 5 |
| 4 | Focus Fire, Siege Engineer, Arrow Slits, interest, cart | 5 |
| 5 | Hunter's Mark, Longstride, Assay, bossBone, pack | 5 |
| 6 | Twin Nock, Heavy Shot, piercingBolt, Litter, apprentice | 5 |
| 7 | Suppressing Fire, Mortar Emplacement, Coin Blade, Rally Cry, giantSlayer | 5 |
| 8 | siegeShot, ChainPowder, Second Wind, Compound, Kennel Master | 5 |
| 9 | whirlwind, Beacon, bloodPact, goldFever, Berserk | 5 |
| 10 | arrowRain, Last Stand | 2 |

8 + 50 + 2 = 60. Five cards per tier clear, so the card pool grows faster than the gold can level it, which is the intended pressure: the player always owns more than they can afford to upgrade.

### 3.11 The existing 28: what survives, what is reworked

| Verdict | Cards | Count |
|---|---|---|
| Unchanged (numbers only, now scaled by level) | sharpArrows, tautString, hawkEye, blackPowder, temperedBlade, lightBoots, magnet, piercingBolt, reinforcedWalls, mortar, boilingOil, moat, discount, tithe, interest, cart, pack, apprentice, bossBone, batHunter, silence, giantSlayer | 22 |
| Reworked | arrowRain, siegeShot, whirlwind, bloodPact, goldFever, foundations | 6 |

Why those six:

- `arrowRain`, `siegeShot`, `whirlwind` are integer flags (`n('arrowRain')`, `1 + n('siegeShot')`, `n('whirlwind')`). An integer cannot take a 1.6 multiplier without a breakpoint, so each gets a fractional formula and a stated L1 and L7 behaviour. Without this, all six level increments would do nothing for three of the most-picked cards.
- `bloodPact` and `goldFever` are the two cards that most often broke the multiplicative pile. `CLAUDE.md` records that every card value was halved once already. Both get hard caps: `allDmg` from `bloodPact` at x2.1, `loot` from `goldFever` at x1.6, `enemyCount` from `goldFever` at x1.8.
- `foundations` and `discount` stack multiplicatively on cost and reach a 99.5% discount with levels. Both get a cap and a combined floor.

### 3.12 New engine surface

Every card is a number in `CardMods` or a small branch where the effect lands. The redesign says the extension point is `computeMods`; this is what it has to grow to hold 60 cards.

| New field | Cards | Where it is read | Size |
|---|---|---|---|
| `armourPierce` | Bodkin Points | `cardDamage` | 1 line |
| `focusDmg`, `focusTarget` | Focus Fire | `updateBuildings` target pick | 5 lines |
| `multiShot` | Twin Nock | `updateBuildings` shot spawn | 4 lines |
| `archerSlow` | Suppressing Fire | `updateEnemies` speed | 2 lines |
| `cannonRate` | Siege Engineer, Heavy Shot | `towerStats` | 1 line |
| `cannonBurn` | Mortar Emplacement | `updateEnemies` burn timer | 8 lines |
| `armourStrip` | Shatter Shell | `cardDamage` + enemy timer | 4 lines |
| `chainShots` | ChainPowder | `updateBuildings` shot counter | 3 lines |
| `heroCd`, `dashCd` | Quick Hands, Longstride | `updatePlayer` | 4 lines |
| `executeDmg` | Hunter's Mark | `cardDamage` | 2 lines |
| `coinDmg` | Coin Blade | `updateDrops` + `cardDamage` | 6 lines |
| `towerAura` | Rally Cry, Bannerlord | `towerStats` | 4 lines |
| `castleArmor`, `thorns`, `castleTurret`, `secondWind` | Barbican, Spikes, Arrow Slits, Second Wind | `updateEnemies` attack branch | 20 lines |
| `toolCost` | Thrift | `toolPrice` | 1 line |
| `waveGold`, `perKillGold`, `interestCap` | Purse, Assay, Compound | `waveEndBonuses` | 6 lines |
| `wolfCount`, `peonCapacity` | Kennel Master, Litter, Beacon | `HELPERS` reads | 6 lines |
| `undeadDmg`, `burrowReveal` | Grave Salt, Tremor Sense | `cardDamage`, `updateEnemies` | 4 lines |
| `berserk`, `lastStand` | Berserk, Last Stand | `cardDamage` | 4 lines |

About 90 lines of simulation code and 20 fields. The bigger job is the data: 32 new cards need an icon, a name and a description in both languages, which is 64 new translation keys on top of the 128 in `src/i18n.ts`.

`pool(G)` filters `CARD_IDS`. With a deck of 8 it must filter the deck:

```
pool(G) = G.deck.filter(id => (G.cards[id] ?? 0) < CARDS[id].max && (CARDS[id].when?.(G) ?? true))
```

Everything else in `drawHand`, `rerollCost` and `pickCard` works unchanged. The five one-off `if` branches in `pickCard` (castle health, free peon, discounts, bloodPact, foundations) become the fields above, so adding a card is one data entry plus one consumer, not two files in two styles.

### 3.13 The draft with a 20-wave run, and the number that does not work

6 offers, hand of 3, take 1. A deck of 8 with the maximums above (4 commons at 3, 3 rares at 2, 1 epic at 1) has `12 + 6 + 1 = 19` stack slots.

6 picks against 19 slots. **Two of the eight cards never fire in a run.** That is the cost of a 20-wave run, and it is a real design cost: a deck where 2 cards are dead weight is a deck the player has to think about.

Three fixes, in order of preference:

1. The offer hand always contains one card not yet taken this run, so breadth comes before depth. One line in `drawHand`, and it guarantees 6 distinct cards fire.
2. The sixth offer (wave 18) draws one wild card from the owned collection outside the deck (the redesign's risk 8 fix). It keeps the last offer a real choice.
3. If playtests say 8 cards in a 6-pick run feels wasteful, drop the deck to 6 and every card fires exactly once. That is a one-constant change and it removes the stacking decision, which is the trade.

### 3.14 The PI reference for a 6-pick run

The redesign computed PI with `n_ref = ceil(max / 2)` copies per card, about 2 stacks. A 20-wave run gets 1 stack. With the starter deck (sharpArrows, tautString, blackPowder, temperedBlade as its damage cards, one stack each):

```
P(m) = 0.65 * (1 + 0.2m)^2 + 0.15 * (1 + 0.25m) + 0.20 * (1 + 0.3m)
PI(l) = P(m(l)) / P(m(1))
```

| Level | m | P | PI | Waves of headroom |
|---|---|---|---|---|
| 1 | 1.0 | 1.384 | 1.000 | 0.00 |
| 2 | 1.1 | 1.425 | 1.030 | 0.14 |
| 3 | 1.2 | 1.466 | 1.060 | 0.29 |
| 4 | 1.3 | 1.509 | 1.091 | 0.44 |
| 5 | 1.4 | 1.552 | 1.121 | 0.59 |
| 6 | 1.5 | 1.595 | 1.153 | 0.75 |
| 7 | 1.6 | 1.639 | 1.184 | 0.89 |

At level 7 the deck is worth 0.89 waves of damage headroom, and after `PI^0.7` the player keeps 5.2% net, about 0.25 waves. Levels are a slow axis on purpose, and in a 20-wave run they are slower than the redesign assumed. If that reads as "levels do nothing", the lever is the exponent (0.5 gives 8.8%), not the level increments.

---

## 4. Tools

### 4.1 What a tool is

The game has no inventory and no combat buttons, which is why it works with one thumb. A tool keeps that: it is bought between waves with coins in hand, it has 1 to 3 charges per run, and it is a temporary overlay on `G.mods` or a one-shot effect, both of which every consumer already reads.

The tool slot is part of the loadout (1 of 8), so a run has 1 tool, not 8. That is the anti-pay-to-win argument in one line: the player cannot buy more charges, cannot buy a second slot, and cannot buy a charge with anything except the coins the run itself paid out.

### 4.2 The eight tools

Prices are run coins. The rule: **all charges of a tool together cost 3.5 to 7% of a run's total income**, which is 7,183 coins on tier 0 (`waveCount * enemyStats.value` summed over 20 waves plus four boss values). That is about 250 to 500 coins per run of tool spend, against 14 to 18 towers to build.

| Tool | R | Unlock | Charges | Price | All charges | % of run | Effect at L1 | At L7 |
|---|---|---|---|---|---|---|---|---|
| Masonry | c | start | 3 | 60 + 8w | 468 at waves 6, 12, 18 | 6.5% | heal 25% of castle max | 40% |
| Frost Flask | c | T1 | 2 | 70 + 9w | 338 at waves 8, 14 | 4.7% | enemies in 3 tiles frozen 2 s | 3.2 s |
| Rally | r | T3 | 2 | 180 | 360 | 5.0% | helpers +50% speed and capacity, 10 s | 16 s |
| Barricade | r | T5 | 2 | 160 | 320 | 4.5% | blocks a 3 tile lane for 8 s | 12.8 s |
| Powder Keg | c | T6 | 2 | 130 | 260 | 3.6% | 12 damage, splash 2.5 tiles | 19 damage |
| Volley | r | T7 | 2 | 100 + 6w | 356 at waves 10, 16 | 5.0% | archers fire 3 arrows for 8 s | 12.8 s |
| Conscription | e | T9 | 1 | 400 | 400 | 5.6% | 4 free peons for the rest of the run | 6 peons |
| Truce | e | T10 | 1 | 480 | 480 | 6.7% | next wave's spawn window 13 s to 30 s | 40 s |

`w` is the current wave, 1 to 20. Prices rise with the wave because income does: a flat price is free by wave 15 and expensive at wave 2.

### 4.3 How charges are earned and spent

| Rule | Value | Why |
|---|---|---|
| Charges per run | 1 to 3, fixed by the tool, refilled free at the start of every run | A per-run resource, not a meta one. Nothing accumulates, so nothing can be bought in bulk |
| Price | in-run coins, rising with the wave | It is a coin sink, the difficulty lever the author warns about |
| Slot | 1 of 8 in the loadout | A second slot doubles the sink and halves the trade |
| Level | 1 to 7, magnitude and duration only, never charges | `m(l)`, so x1.6 on the effect and x1.0 on the number of uses |
| Cooldown | none. Charges are the limit | A cooldown plus charges is two limits on one button |
| Tool levels cost | common column: 92 copies and 1,820 gold | Same ladder as a common card |

The cap that matters: **tool spend cannot exceed 8% of a run's income**, because tools are bought with the coins that buy towers. Every tool in the table sits between 3.5% and 7%, so the cap has room.

### 4.4 Why this is not pay-to-win

Four structural reasons, in order of weight:

1. There is no premium currency and no store. The plan is zero cost to run (redesign 2.4), so there is nothing to buy.
2. Charges are per run and refilled free. No amount of money or play time turns into more uses in a run.
3. Tool levels are worth x1.6 on a sink that costs 3.5 to 7% of a run's income. A level 7 tool buys about 0.5 of a wave, less than one card level.
4. The tool competes with towers for the same coins. Every charge is a tower the player did not build. That is a sidegrade by construction.

The one thing to watch: a level 7 Masonry at 40% heal plus `Second Wind` at 80% is 120% of castle health in one run. That is the strongest defensive stack in the game and the bench has to check it does not make tier 10 unloseable. The fallback is to make `Second Wind` and Masonry share a per-run cap.

---

## 5. The supporting cast: enemies and towers

### 5.1 The rule the cast follows

Ten new cards and five new heroes need something to answer, or they are filler. Every new enemy is tied to at least one card or hero that exists before it appears, and every new tower exists because a card or an enemy needs it. **A counter unlocks one tier before its enemy appears, or is in the starting set.**

### 5.2 Enemies

Base stats are multipliers on that run's warrior, as `ENEMY_KINDS` already works. `From` is the wave the kind first appears within a run. `Share` is the starting proportion of the wave, `max` the ceiling.

| Enemy | Tier | From | HP | Speed | Value | Share to max | Mechanic | Counter |
|---|---|---|---|---|---|---|---|---|
| Warrior | 0 | 1 | 1.0 | 1.0 | 1.0 | 1.0 | none | everything |
| Minion | 0 | 3 | 0.5 | 1.75 | 0.8 | 0.20 to 0.35 | fast, fragile | splash, Arc, Spikes |
| Bat | 0 | 6 | 0.55 | 1.3 | 1.0 | 0.15 to 0.25 | flies | batHunter, Ranger, Arc |
| Mage | 0 | 8 | 2.2 | 0.8 | 3.0 | 0.05 to 0.10 | heals 18% every 3.2 s in 2.8 tiles | silence, Focus Fire |
| Shieldbearer | 1 | 7 | 1.6 | 0.9 | 1.3 | 0.12 to 0.20 | flat armour 2 per hit | Bodkin, Grapeshot, Warden |
| Golem | 2 | 7 | 6.0 | 0.55 | 4.0 | 0.06 | armour 4, immune to slow below 0.6 | Bodkin, Wardrum, Shatter Shell |
| Necromancer | 3 | 7 | 2.6 | 0.75 | 3.5 | 0.05 to 0.08 | raises the last dead within 3 tiles, 1 per 6 s, cap 3 | Grave Salt, Falconer, Focus Fire |
| Harpy | 4 | 7 | 0.7 | 1.9 | 1.2 | 0.10 to 0.15 | flies, dives the nearest tower | batHunter, Ranger, Arc |
| Burrower | 5 | 7 | 1.1 | 1.2 | 1.4 | 0.10 to 0.15 | submerged 3 s every 12 s, untargetable | Tremor Sense, Suppressing Fire, Watchtower |
| Sapper | 6 | 7 | 1.3 | 1.0 | 1.5 | 0.08 | attacks towers, not the castle | Tinker, traps, Warden, Arrow Slits |
| Hexer | 7 | 7 | 2.0 | 0.85 | 3.0 | 0.05 | disables a tower for 3 s every 10 s | silence, spread towers, Banner |
| Leech | 8 | 7 | 2.4 | 1.0 | 3.0 | 0.07 | heals itself 50% of the damage it deals to the castle | burst, Barbican, Focus Fire |

Twelve kinds. The maths of flat armour, since it is the mechanic most likely to be misread: a Shieldbearer at wave 7 has `ceil(3 * 1.21^6) = 10` HP times 1.6 = 16 HP and armour 2. An archer at level 1 deals 1.6, so it deals `1.6 - 2 < 0` and does nothing. A cannon deals 6, so it deals 4. A Golem at wave 7 has 60 HP and armour 4, so an archer at level 7 (7.7 damage) deals 3.7 and an unupgraded archer deals nothing.

### 5.3 The eleven bosses

One per tier, at wave 20, health x8 the wave's warrior. Mini bosses at waves 5, 10 and 15 are x3 with no mechanic.

| Tier | Boss | Mechanic | Check it makes | Answer |
|---|---|---|---|---|
| 0 | Skeleton Warlord | aura: nearby enemies +25% speed, +15% damage | can you kill the trash without the aura | sharpArrows + tautString, Rogue burst |
| 1 | Shield Captain | takes half damage while any shieldbearer lives | do you have splash or armour pierce | Grapeshot, Bodkin, Wardrum |
| 2 | Golem Heart | armour 4, immune to slow below 0.6 | do you have armour pierce | Bodkin + Wardrum, cannons |
| 3 | Grave Lord | raises the last dead every 6 s | can you out-damage the raises | Grave Salt, temperedBlade burst |
| 4 | Harpy Queen | dives towers, spawns two harpies on landing | can you defend a tower and the castle at once | batHunter, Ranger, Watchtower |
| 5 | Burrow King | submerges 4 s every 15 s, untargetable | do you have area denial | Tremor Sense, Watchtower, moat |
| 6 | Siege Master | sappers come in pairs, targets the strongest tower | can you fight without your best tower | Tinker, Arrow Slits, traps |
| 7 | Hexer Lord | disables three towers for 3 s every 12 s | can you survive a gap in your line | silence, Banner, spread towers |
| 8 | Leech Mother | heals from all castle damage on the field | can you kill it before it drains you | burst, Barbican, Focus Fire |
| 9 | The Usurper | shield at 100%, summon at 60%, aura at 30% | do you have all of the above | the whole collection |
| 10 | The Usurper, all phases | all three at once, +50% health | have you mastered the loadout | everything |

Boss health at level 1, tier 0: the wave 20 boss is 904 (`113 * 8`), the mini bosses are 21, 51 and 132. At tier 10 with `M_t = 2.33` and a level 7 deck (`PI^0.7 = 1.126`), the wave 20 boss is about 2,360.

### 5.4 Towers

Eight types, 3 in the loadout. All keep the 7 level ladder inside a run (`TOWER_UPGRADE`: damage x1.35, cooldown x0.92, range +0.3 per level). None are levelled in the meta, because a second 7 level ladder on the same object is the multiplicative pile the port plan warns about.

| Tower | Unlock | Cost | Range | Cd | Dmg | Splash | L1 DPS | L7 DPS | Coins per DPS | Job |
|---|---|---|---|---|---|---|---|---|---|---|
| Watchtower | start | 45 | 3.5 | 0.9 | 1.0 | 0 | 1.11 | 11.1 | 40 | cheap early coverage, reveals burrowers |
| Archer | start | 60 (first pad 10) | 4.6 | 0.7 | 1.6 | 0 | 2.29 | 22.8 | 26 | the main line |
| Cannon | start | 120 | 3.8 | 2.0 | 6.0 | 1.3 | 3.00 | 30.0 | 40 | armour, clumps |
| Mortar | T1 | 180 | 7.0 (min 2.5) | 3.4 | 9.0 | 2.0 | 2.65 | 26.4 | 68 | long range, ground only |
| Ballista | T3 | 200 | 6.0 | 2.4 | 8.0 | pierce 2 | 3.33 | 33.3 | 60 | single target, lines |
| Banner | T5 | 160 | 2.5 aura | - | - | - | - | - | - | +12% damage, +8% rate to towers in range |
| Arc | T6 | 240 | 3.2 | 1.2 | 3.0 | chains 3 | 2.50 (x3 targets) | 25.0 | 96 | swarm, flyers |
| Frost | T9 | 260 | 3.0 aura | - | 0.2/s | 0 | 0.2 | 1.4 | - | slow 0.65, floors at 0.35 |

Coins per DPS is level 1 damage divided by cooldown, the only fair comparison before upgrades. The Ballista is deliberately the best damage per coin and the worst at everything else: no splash, one target at a time, 200 coins.

Banner and Frost are the two exceptions to the 7 level ladder: Banner has 2 levels, Frost scales its slow with level instead of damage. Both are stated in their tooltips.

The loadout picks 3 of 8, which is 56 tower sets. Pads 1 to 10 keep their fixed types and pads 11 to 26 become generic plots (redesign 3.1), which is what makes the choice real. At 20 waves the outer ring (850 to 2,600 coins) is reachable, so all 26 pads are in play.

### 5.5 Every new thing has a reason to exist

| New thing | Exists because | Answered by |
|---|---|---|
| Shieldbearer | punishes the archer monoculture directly | Bodkin, Grapeshot, Warden |
| Golem | makes armour a real axis, not a one-tier trick | Shatter Shell, Ballista, boilingOil |
| Necromancer | fights the clear heal, the game's free sustain | Grave Salt, Falconer |
| Harpy | makes flyers a tier-long problem, not a bat cameo | batHunter, Ranger, Arc |
| Burrower | breaks the "stand behind the wall" habit | Tremor Sense, Suppressing Fire |
| Sapper | makes towers destructible, which the outer ring never was | Tinker, traps, Warden |
| Hexer | makes tower clustering a risk | silence, Banner, spread |
| Leech | makes a slow loss compound | burst, Barbican |
| Mortar | gives the outer ring a purpose | hawkEye, Focus Fire |
| Ballista | single-target damage the archer line cannot reach | Shatter Shell, giantSlayer |
| Banner | rewards clustering, which no card did | Rally Cry, Bannerlord |
| Arc | a swarm answer that is not splash | Twin Nock, batHunter |
| Frost | area denial without damage | moat, Suppressing Fire |

---

## 6. The progression calendar

### 6.1 The run economy

```
gold per run    = round(8 * waves * (1 + 0.15 * (tier - 1))) + 60 if the boss died + 40 on a first clear
copies per run  = round(4 + 0.75 * waves + 6 if the boss died)
copy split      = 60% to the 8 cards in the deck, 40% to random owned cards
```

| Run | Gold | Copies |
|---|---|---|
| Tier 0, 20 waves, first clear | 260 | 25 |
| Tier 0, repeat | 220 | 25 |
| Tier 5, repeat | 316 | 25 |
| Tier 10, repeat | 436 | 25 |
| Died at wave 12 | 96 | 13 |
| Died at wave 5 | 40 | 8 |
| Died before wave 1 | 0 | 4 |

Cost to take one object to level 7: 1,820 gold plus 92 common, 53 rare or 30 epic copies.

| Object | Count | Gold to max | Copies to max |
|---|---|---|---|
| All 60 cards | 60 | 109,200 | 3,732 |
| All 8 heroes (rare column) | 8 | 14,560 | 424 |
| All 8 tools (common column) | 8 | 14,560 | 736 |
| **Everything** | 76 | **138,320** | **4,892** |

At 25 copies per run the copy gate is about 196 runs. At an average of 300 gold per run the gold gate is about 461 runs. Gold is the long pole by a factor of 2.3, exactly as the redesign found, and it is the number to move if the calendar is wrong.

One deck (4 common, 3 rare, 1 epic) is 14,560 gold and 557 copies: 23 runs of copies, 61 runs of gold. **A full deck is a gold problem, and gold is a time problem, which is what a calendar is.**

### 6.2 Three player profiles

8.5 minutes per run, including the chest, the collection screen and the deck screen.

| Profile | Runs a day | Runs a month | Hours a month |
|---|---|---|---|
| Casual | 1 | 30 | 4.25 |
| Regular | 2 | 60 | 8.5 |
| Committed | 3 | 90 | 12.75 |

Average gold per run rises with the account, because the highest cleared tier is what gets replayed: 240 in month 1, then 280, 310, 340, 370, 400.

### 6.3 Months one to six

Cumulative. `Objects at 7` is cumulative gold divided by 1,820, out of 76.

**Casual, 1 run a day**

| Month | Runs | Hours | Gold | Objects at 7 | What the player has |
|---|---|---|---|---|---|
| 1 | 30 | 4.3 | 7,200 | 4.0 | tier 6 cleared, 38 of 60 cards, deck at 4 |
| 2 | 60 | 8.5 | 15,600 | 8.6 | tier 10 cleared, 60 cards, deck at 6 |
| 3 | 90 | 12.8 | 24,900 | 13.7 | first maxed deck, 3 heroes at 4, Depths floor 5 |
| 4 | 120 | 17.0 | 35,100 | 19.3 | 2 maxed decks, Depths floor 8 |
| 5 | 150 | 21.3 | 46,200 | 25.4 | 3 maxed decks, 4 heroes at 6, Depths floor 11 |
| 6 | 180 | 25.5 | 58,200 | 32.0 | 4 maxed decks, 45 of 60 cards at 5 or better |

**Regular, 2 runs a day**

| Month | Runs | Hours | Gold | Objects at 7 | What the player has |
|---|---|---|---|---|---|
| 1 | 60 | 8.5 | 14,400 | 7.9 | tier 10 cleared, 60 cards, deck at 6 |
| 2 | 120 | 17.0 | 31,200 | 17.1 | first maxed deck, 2 heroes at 7, Depths floor 8 |
| 3 | 180 | 25.5 | 49,800 | 27.4 | 3 maxed decks, 4 heroes at 7, Depths floor 10 |
| 4 | 240 | 34.0 | 70,200 | 38.6 | 5 heroes at 7, every tier on farm, Depths floor 12 |
| 5 | 300 | 42.5 | 92,400 | 50.8 | 50 of 60 cards at 6 or better |
| 6 | 360 | 51.0 | 116,400 | 64.0 | 64 of 76 objects at 7. Collection nearly complete |

**Committed, 3 runs a day**

| Month | Runs | Hours | Gold | Objects at 7 | What the player has |
|---|---|---|---|---|---|
| 1 | 90 | 12.8 | 21,600 | 11.9 | tier 10 cleared, 60 cards, first maxed deck |
| 2 | 180 | 25.5 | 46,800 | 25.7 | 3 maxed decks, 4 heroes at 7, Depths floor 8 |
| 3 | 270 | 38.3 | 74,700 | 41.0 | 6 heroes at 7, Depths floor 14 |
| 4 | 360 | 51.0 | 105,300 | 57.9 | 8 heroes at 7, 50 cards at 6 or better |
| 5 | 450 | 63.8 | 138,600 | 76.2 | everything at 7. Collection complete |
| 6 | 540 | 76.5 | 174,600 | 95.9 | the archetype chase, not the collection |

The committed curve is the one the request asks for: **about 5 months, 64 hours, collection done.** The casual curve is 15 months to the same place, which is too slow and is addressed in 6.5.

### 6.4 Completion states, and the clear rate the bench has to hit

| State | Requirement | Runs | Hours | Casual | Regular | Committed |
|---|---|---|---|---|---|---|
| C1 First clear | tier 0 cleared | 3 | 0.4 | day 1 | day 1 | day 1 |
| C2 Ladder | tiers 1 to 10 cleared, at about 2 attempts each and the gold to reach deck 6 | 58 | 8.2 | month 1.9 | month 1.0 | month 0.6 |
| C3 Mastery | one deck at 7, one hero at 7 | 70 | 9.9 | month 2.3 | month 1.2 | month 0.8 |
| C4 Depths | floor 20 (20 floors, 1.5 attempts each) | 110 | 15.6 | month 3.7 | month 1.8 | month 1.2 |
| C5 Collection | all 60 cards, 8 heroes, 8 tools at 7 | 461 | 65.3 | month 15.4 | month 7.7 | month 5.1 |

The clear rate each tier has to hit, with the deck level expected at that tier. The autopilot figure is the bench target; the human figure is set 25 to 30 points under it, because `CLAUDE.md` records humans reaching about 36 to 52% of autopilot waves.

| Tier | Expected deck level | Autopilot clear | Human clear |
|---|---|---|---|
| 0 | 1 | 95% | 70% |
| 1 | 1 | 92% | 65% |
| 2 | 2 | 90% | 62% |
| 3 | 2 | 88% | 60% |
| 4 | 3 | 85% | 57% |
| 5 | 3 | 82% | 54% |
| 6 | 4 | 80% | 52% |
| 7 | 4 | 78% | 50% |
| 8 | 5 | 75% | 47% |
| 9 | 5 | 72% | 45% |
| 10 | 6 | 70% | 42% |

Two exponent checks, the same as the redesign's. If a level 7 deck at tier 0 clears more than 5 points above a level 1 deck, the exponent is too low. If it clears less often, the exponent is too high.

### 6.5 Where the walls are

| Wall | At | What the player hits | Runs of grinding | Fix if playtests say it is too hard |
|---|---|---|---|---|
| W1, after the ladder | runs 30 to 60 | tier 8 needs a deck at 5 and the player has gold for about 4 cards at 7 | 30 to 40 | lower the level 7 gold step from 1,000 to 700 (deck 14,560 to 12,160, about 10 runs) |
| W2, tiers 8 to 10 | runs 58 to 90 | tiers 8 to 10 need a deck at 6 and a second hero | 25 to 35 | this is a difficulty wall, not a grind wall. Lower the tier 8 to 10 `M_t` by 10% |
| W3, Depths 10+ | runs 120 to 170 | floors 10+ assume a second deck and a second tower set | 40 to 50 | scale the Depths payout with floor, `x(1 + 0.15 * floor)`, which also lifts the late curve |
| W4, collection tail | runs 300+ | the last 20 cards each cost 1,820 for a card the player will not play | never ends | the completionist sink. Do not fix it, do not advertise it |

W1 is the one that matters. It sits between "the game was free for a week" and "the game wants 30 runs of the same tier", which is where a mobile player leaves. The cheapest fix is not a cost change: it is that **the first maxed deck should be the deck the player actually played**, which the 60/40 copy split already does. Gold is the gate, so the level 7 step is the lever.

### 6.6 The honest verdict, and the cheapest ways to stretch

**The authored novelty is about six weeks.** Break it down at 3 runs a day: the ladder is 58 runs (weeks 1 to 3), the Depths and the daily seed carry weeks 3 to 5, and the last unlocks land in week 6. After that the player is replaying 20 waves with numbers they earned. That is what a collection game is, but it should be said plainly rather than sold as months of content.

What carries months is the meta: 461 runs to a full collection at 3 a day is 5 months, and the archetype chase is longer than the collection because the player wants a second and third deck (section 7.2). The risk is that those 461 runs are the same 20 waves.

The cheapest stretchers, in order of value per day:

| Stretch | Days | What it buys |
|---|---|---|
| Custom threat stacks (pick any 3 modifiers instead of the fixed ladder) | 3 | 10 modifiers become 120 triples. The highest value per day in the document |
| Weekly challenge seed: one tier, one fixed loadout, one leaderboard, resets Monday | 2 | a reason to return every week that costs no content |
| Hero mastery: 3 tiers per hero, each a small permanent perk, visible on the hero card | 4 | 24 small goals on the hero the player already has |
| Four more enemies and two more modifiers | 10 | about 2 more weeks of novelty, the most expensive per week |
| Depths seasons: reset the floor leaderboard monthly with a cosmetic | 2 | a reason to replay the mode the player finished |
| Daily seed chest: 150 gold and 6 copies for the first clear each day | 1 | lifts the casual curve about 25%, pulling C5 from month 15 to month 11 |

If "does this support months" has to be yes on content alone, it does not, and no number of cards fixes that. The content supports about six weeks. The meta supports five months. The stretchers above are what turn the second number into something the player feels.

### 6.7 What the player is still chasing at month six

At month six on the regular curve (360 runs, 64 of 76 objects at 7):

- The last 12 objects at level 7, about 20 runs.
- Depths floor 20, the leaderboard ceiling.
- A fourth and fifth deck, which is where the archetype chase lives.
- The last two cards and the last hero, if the ladder was cleared late.
- Weekly challenge seeds, if they ship.

Nothing is finished, nothing is blocked, and every open goal is a run away. That is a reasonable place to be at six months.

---

## 7. The combinatorial argument, with numbers

### 7.1 The raw count, and why it is the wrong number to quote

A deck is 8 cards from 60, order irrelevant.

```
C(60, 8) = 2,558,620,845
```

Two and a half billion. True and useless, because most of those decks do not clear tier 0. Apply the two constraints the families imply, at least 3 damage cards (archery 9 + siege 8 = 17) and at least 1 economy card (9):

```
viable decks = 692,438,220
```

27% of the space. The other 73% cannot kill or cannot build, which is why the deck builder needs a warning line ("3 damage cards, 1 economy card") rather than a free-form grid.

Now collapse decks that play the same. Two decks that differ by one card play nearly identically, so count decks at pairwise distance of at least 2. A ball of radius 1 around a deck holds `1 + 8 * 52 = 417` decks.

```
meaningfully distinct decks ≈ 692,438,220 / 417 ≈ 1,660,523
```

1.66 million. Still not the number that carries months, because nobody plays 1.66 million decks. They play the ones they can learn.

### 7.2 The number that carries months

The binding constraint is human. A player holds about 12 distinct play patterns in their head, and each one needs 8 cards they have levelled. The 12 archetypes:

| # | Archetype | Core cards | Hero it wants |
|---|---|---|---|
| 1 | Archer Wall | sharpArrows, tautString, Arrow Cart, hawkEye | Bannerlord |
| 2 | Cannon Line | blackPowder, Grapeshot, Siege Engineer | Warden |
| 3 | Frost Control | Suppressing Fire, moat, Frost tower, Focus Fire | Bannerlord |
| 4 | Economy Rush | discount, foundations, interest, Compound | Tinker |
| 5 | Wolf Pack | pack, bossBone, Kennel Master, Beacon | Rogue |
| 6 | Peon Empire | Litter, apprentice, cart, Beacon | Tinker |
| 7 | Hero Solo | temperedBlade, Quick Hands, Berserk, Coin Blade | Rogue, Warden |
| 8 | Castle Turtle | Barbican, Spikes, Second Wind, boilingOil | Warden |
| 9 | Splash Swarm | blackPowder, Grapeshot, Arc tower, Twin Nock | Alchemist |
| 10 | Armour Break | Bodkin, Wardrum, Shatter Shell, Ballista | Warden |
| 11 | Boss Killer | giantSlayer, siegeShot, Focus Fire, Hunter's Mark | Falconer |
| 12 | Attrition | Mortar Emplacement, boilingOil, Spikes, Litter | Tinker |

Each archetype has about 8 card variants that keep it intact (swap one card inside its family), so about 96 decks a player could build and tell apart. Times 8 heroes and 8 tools, but an archetype only fits 2 or 3 heroes:

```
96 decks x 2.5 hero fits x 2 tool fits x 56 tower sets / overlap ≈ 27,000 playable loadouts
```

Still large, and still not the number. The time one is: **one archetype at level 7 costs 61 runs, so 12 archetypes is 728 runs, which is 103 hours, which is 8.1 months at 3 runs a day.** That is longer than the collection (5.1 months), so the archetype chase is the real ceiling, and it is where "months" comes from. Not the card count, the number of times a player wants to rebuild.

### 7.3 Why more than 60 cards does not help

1. **The equip rate falls.** A player equips 8. At 60 cards the average card is equipped 13% of the time; at 120 it is 7%, so half the content is never touched and the marginal card adds less play than the marginal archetype.
2. **The unlock curve dilutes.** 5 unlocks per tier is already a batch every run. Doubling the set means either 10 per tier (a wall of pop-ups) or a slower drip than the levels.
3. **The balance surface grows.** 60 cards against 12 kinds and 10 bosses is 1,320 interactions. 120 cards is 2,640, and `CLAUDE.md` already records one full pass of halving every card value. The bench cost per card does not fall.

The number that matters is archetypes. Twelve need about 60 cards at 5 per family. That is where the set stops.

### 7.4 The unlock ramp, which is the real first week

| After | Cards owned | Decks available |
|---|---|---|
| start | 8 | 1 |
| tier 0 clear | 13 | 1,287 |
| tier 1 clear | 18 | 43,758 |
| tier 3 clear | 28 | 3,108,105 |
| tier 5 clear | 38 | 48,903,492 |
| tier 8 clear | 53 | 886,322,710 |
| tier 10 clear | 60 | 2,558,620,845 |

`C(13,8) = 1,287` is the number that matters for day one: one tier clear turns a fixed deck into 1,287 decks. `C(18,8) = 43,758` after the second. The ladder is 58 runs, so the deck game opens in week one and is fully open by week three.

---

## 8. Build cost and order

### 8.1 What the redesign already costed

The redesign's M0 to M11 is about 60 to 65 engineering days for one person who knows the codebase, and it produces the Godot port, the 28 cards with levels, 3 heroes, 3 tools, 3 towers, the modifier ladder, the Depths, the daily seed and the meta screens. None of that is re-costed here. The chapter structure it assumed is replaced, but the day counts for the systems do not change; only the run assembly (20 waves, 6 offers, tier select) is new, about 4 days inside M1 and M7.

### 8.2 What this bible adds

Days are engineering days, same convention, no playtesting.

| Block | Work | Days |
|---|---|---|
| C1 | Card engine: 20 new `CardMods` fields, the caps from 3.11 and 3.12, `pool` reading the deck, the five `pickCard` branches folded into data | 6 |
| C2 | 32 new cards: data, icons, 64 translation keys, one bench case each | 13 |
| C3 | 6 card reworks (arrowRain, siegeShot, whirlwind, bloodPact, goldFever, foundations) | 2 |
| C4 | Hero framework: `HeroDef` resource, kit scenes, the active button, the L4/L7 milestones | 4 |
| C5 | 5 new heroes (Tinker, Falconer, Alchemist, Necromancer, Bannerlord) with models and mechanics | 13 |
| C6 | Tool framework: charges, the button row, the timers, pricing | 3 |
| C7 | 5 new tools (Frost Flask, Barricade, Powder Keg, Conscription, Truce) | 4 |
| C8 | Enemy framework: armour, `target_kind`, submerge, hex, leech, revive | 6 |
| C9 | 8 new enemies (Shieldbearer, Golem, Necromancer, Harpy, Burrower, Sapper, Hexer, Leech) and the Shieldbearer re-stat | 20 |
| C10 | Tower framework: minimum range, chain, aura, slow, pierce, reveal | 5 |
| C11 | 6 new towers (Watchtower, Mortar, Ballista, Banner, Arc, Frost) with models | 15 |
| C12 | Bench passes for all of the above, spread across the blocks | 10 |
| | **Total added** | **101** |

101 days on top of the redesign's 60 to 65 is about 165 days, or 33 weeks for one person, for the content-complete game. That is a real number and it should be said out loud rather than discovered in month four.

### 8.3 The order, in blocks that each ship alone

Every block ends with a build that is playable and benchable. No block depends on a later one.

| Block | Weeks | Contents | Ships alone as |
|---|---|---|---|
| K0 | 2 | C1, the first 8 new cards, the Shieldbearer, the Watchtower, the 20-wave run assembly | 36 cards and a real armour problem in a 20-wave run |
| K1 | 2 | C6, C7 (4 tools), C4, C5 (Tinker) | the tool layer and the economy hero |
| K2 | 3 | C2 (cards 9 to 24), C11 (Ballista), C9 (Golem, Harpy) | 52 cards, 5 towers, 8 enemies |
| K3 | 3 | C5 (Ranger, Falconer, Warden), C10, the redesign's Mortar and Banner | 6 heroes, 6 towers |
| K4 | 3 | C2 (cards 25 to 40), C9 (Necromancer, Burrower, Sapper), bosses 3 to 6 | 60 cards nearly done, tiers 0 to 6 complete |
| K5 | 3 | C2 (cards 41 to 56), C5 (Alchemist, Necromancer), Arc and Frost, bosses 7 to 9 | tiers 0 to 9 complete |
| K6 | 2 | the last 4 cards, Bannerlord, Hexer, Leech, boss 10 | content complete |
| K7 | 2 | C12: the full bench pass, the collection UI, the deck builder warnings | balanced |

20 weeks of content work, which lands inside the redesign's 33 week total because K0 to K7 overlap the port phases. The critical path is K0, because the card engine and the 20-wave assembly are what everything else writes into.

### 8.4 What not to build

| Cut | Why |
|---|---|
| A second tool slot | doubles the sink and halves the trade, and the anti-pay-to-win argument depends on 1 slot |
| Meta levels on towers | they already have 7 levels inside every run |
| More than 8 heroes | the hero is one input. Nine heroes is a menu, not a game |
| Cards above 60 | section 7.3 |
| A premium currency | there is no store and nothing to sell |
| A longer run than 20 waves | 20 is where humans already stop, and a 30-wave run is a 12-minute session with no save |

---

## 9. What the bench has to settle, and the risks

### 9.1 Every proposal that needs the bench

| Proposal | Why it needs measuring | What would falsify it |
|---|---|---|
| 20 waves as the run length | it is the human ceiling from `CLAUDE.md`, so a level-appropriate deck should clear it, not barely reach it | if tier 0 clear is under 55%, shorten to 18 or cut `M_t` at tier 0 |
| Flat armour 2 on the Shieldbearer | it makes archers deal exactly zero | if tier 1 human clear drops below 55%, armour goes to 1 or archers get a floor of 1 damage |
| Twin Nock at 65% per arrow | two small hits are worse than one big hit against armour | if the bench shows under 1.0x against 30% of the bestiary, raise it to 75% |
| Ballista at 200 for 3.33 DPS | best damage per coin in the set by design | if a Ballista deck clears 5 points above an archer deck, raise the cost to 260 |
| Banner +12%/+8% per level | multiplicative on towers, the pile that breaks the game | if a banner cluster clears two tiers above, make it additive with `allDmg` |
| PI at 1.184 for a level 7 deck | levels may be invisible at 5.2% net | if the level 7 and level 1 clear rates are within 2 points, drop the exponent to 0.5 |
| The 8 heroes' tier fit table | design intent, not a measurement | run the autopilot per hero per tier against 6.4 |
| Tool prices at 3.5 to 7% of run income | a sink too cheap starves the forge, too expensive is dead content | if tool use is under 1.5 charges per run, halve the price |
| Second Wind plus Masonry at 120% heal | the strongest defensive stack in the game | if tier 10 becomes unloseable, share one per-run cap |
| The month-six calendar | every number in section 6 is computed, not observed | instrument real run counts and compare the C3 and C5 dates |

### 9.2 Risks

| # | Risk | Why it is real | Mitigation |
|---|---|---|---|
| 1 | 6 offers against 8 cards leaves 2 cards unfired | a deck where 2 cards never appear feels wasteful | the guaranteed-untaken card in each hand (3.13) |
| 2 | 8 heroes multiply the balance surface by 8 | every hero changes the kill distribution the economy is calibrated on | bench per hero, with the 2.5 table as the acceptance test |
| 3 | The tool layer becomes a second economy | tools compete with towers for the same coins | the 8% cap (4.3) and the price table |
| 4 | Twelve enemy kinds and eleven bosses is a lot of new rules | one new kind and one new boss per tier is two rules every 8 minutes | one kind per tier at wave 7, one boss mechanic per tier, everything else is a variant |
| 5 | 101 extra days is a second project | the redesign already said 60 to 65 days | the K blocks each ship alone, and K0 to K3 are about half the value |
| 6 | The collection tail is 461 runs | 65 hours for the last 20 cards | accepted. Do not advertise completion, advertise the next archetype |
| 7 | The hero active button breaks one thumb | the game's strength is that one thumb plays it | level 7 only, never required, cut it if playtests say so |
| 8 | Local saves are editable, so the board cannot tell a level 7 deck from a level 1 one | the profile is a JSON file on the device | store PI in the leaderboard row and filter (redesign 6.1) |
| 9 | A 20-wave run replays waves 1 to 5 every time | 2 minutes of every 8 are warm-up | the fast start at tier 3 and above (1.7) |

### 9.3 Open questions

1. Is 60 cards the ceiling for the first release, or should it ship 44 and add the last 16 as an update? K0 to K3 is 44 cards and about half the value.
2. Does the 20-wave run want a mid-run save at wave 10, or is the wave-boundary crash guard enough?
3. Is the Necromancer hero worth its balance cost? It is the only hero that spawns bodies, and bodies are the only thing that absorbs damage for free.
4. Does the game need 8 towers, or do 6 cover every job (archer, cannon, mortar, banner, arc, frost)? The Ballista and the Watchtower are the two I would cut first.
5. Spanish and English for 64 new card strings, 8 hero strings and 8 tool strings: 160 keys on top of the 128 in `src/i18n.ts`. Both languages, or English first?
6. Does "months" mean 5 months at 3 runs a day (the current numbers) or 5 months at 1 run a day? The second needs costs cut about 40% and it changes every table in section 6.

---

## Appendix: numbers used

| Item | Value | Source |
|---|---|---|
| Card level multiplier | `1 + 0.10 * (l - 1)`, x1.6 at 7 | redesign 2.3 |
| Gold per level step | 10, 30, 80, 200, 500, 1,000 (1,820 total) | redesign 2.3 |
| Copies to 7 | common 92, rare 53, epic 30 | redesign 2.3 |
| Gold per run | `round(8 * waves * (1 + 0.15 * (tier - 1)))` + 60 boss + 40 first clear | adapted from redesign 2.4 |
| Copies per run | `round(4 + 0.75 * waves + 6 boss)` | redesign 2.4 |
| Run income, tier 0 | 7,183 coins over 20 waves including four boss values | computed from `waveCount` and `enemyStats` |
| Run length | 20 waves, 7 to 9 min, 31,724 total wave health | computed from `waveHp` and `waveCount` |
| Enemy health | `3 * 1.21^(w-1) * PI^0.7 * M_t` | redesign 3.3, adapted |
| Threat multipliers `M_t` | 1.00, 1.11, 1.22, 1.35, 1.42, 1.50, 1.73, 1.87, 2.01, 2.12, 2.33 | redesign 4.2 |
| Boss multipliers | mini x3 at waves 5, 10, 15; final x8 at wave 20 | adapted from `WAVES.bossHp` 6 and `bossEvery` 5 |
| Tower level scaling | damage x1.35, cooldown x0.92, range +0.3, max 7 | `TOWER_UPGRADE` |
| Card rarity weights | 55 / 35 / 10 | `RARITY_WEIGHT` |
| Kill shares | archers 55 to 78%, cannons 0 to 19% | port plan 1.5, `CLAUDE.md` |
| Existing cards | 28, 8 start owned | redesign 2.2 |
| Existing enemies | warrior, minion, bat, mage + boss | `ENEMY_KINDS` |
| Existing towers | archer (1.6 / 0.7 / 4.6), cannon (6 / 2.0 / 3.8 / splash 1.3) | `TOWER_STATS` |
| Archery share of a deck's damage | 0.65 in PI | redesign 3.2 |
| Wave health growth | 1.21x per wave, so a multiplier x is `ln x / ln 1.21` waves | port plan 1.5 |
| Set totals | 60 cards (23 common, 22 rare, 15 epic), 8 heroes, 8 tools, 8 towers, 12 kinds, 11 bosses | this document |
| Collection cost | 138,320 gold, 4,892 copies, 461 runs, 65 hours | computed from the above |
| Archetype chase | 12 archetypes x 61 runs = 728 runs, 103 hours, 8.1 months at 3 a day | computed from the above |
