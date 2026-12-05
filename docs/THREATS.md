# Threat tiers

Tiers are authored to docs/plans/2026-12-05-coinkeep-content-bible.md section 1.3 (modifier, `M_t`, new enemy, boss) and 5.2/5.3 (enemy and boss stats). Tier files are `data/threats/tier_<nn>.tres`.

## Definition of a clear

The bible does not define one; it only says clearing tier `t` unlocks `t + 1`. This file defines it, and every clear rate in the repo uses it:

> A clear is a run that ends with `outcome == win` (the final boss died) and `base_hp > 0`.

"Reached wave 20" is not a clear. The wave 20 boss spawns at about 600 s of sim time, so the bench needs **48000 steps (800 s) at 60 Hz**. At 36000 steps every run ends as the boss spawns and reads as a failure.

## How the numbers are measured

`tools/bench_runner.gd --threat <t> --steps 48000 --seed 20260101 --deck sharpArrows,tautString,blackPowder,temperedBlade,magnet,reinforcedWalls,discount,batHunter`. The deck is the bible's starting set (the `S` rows of the card table). An empty deck gives the autopilot no hand, so it takes no cards (`cards: 0`); that is a weaker run than the bible's "expected deck level" assumes. The autopilot takes the left card with no reroll. Deck level is 1 (no levels passed), so tiers 2 and up are measured below the bible's expected level (2 to 6). Seeds are consecutive from 20260101.

## Status

Base: main at 1ce7398, which has the Modifier consumers (`ThreatMods`). The modifier of every tier below is live; what is still inert is the enemy behaviours and the boss mechanics.

| Tier | Modifier | Live in the sim today | Waiting on |
|---|---|---|---|
| 1 | loot x0.9 | modifier, `m_t`, Shieldbearer stats and armour 2, boss hp | boss SHIELD_WHILE mechanic |
| 2 | enemy health x1.10 | modifier, `m_t`, Golem stats and armour 4, boss hp | SLOW_IMMUNE behaviour; boss ARMOUR mechanic |
| 3 | count x1.2 | modifier, `m_t`, Necromancer stats, boss hp | RAISE_DEAD behaviour; boss RAISE mechanic |

`m_t` and the modifier stack: the HP and COUNT consumers apply the modifier on top of `m_t`, and the bible's `M_t` is the health-equivalent of the whole tier. So where a modifier has a health effect, `m_t` is the bible's value divided by it, which keeps the tier's total pressure equal to the bible's: tier 2 `m_t` 1.11 (1.11 x 1.10 = 1.22), tier 3 `m_t` 1.125 (1.125 x 1.2 = 1.35, the -8% health per enemy is not representable in one Modifier and is not applied). Tier 1 is a loot modifier, so `m_t` stays 1.11. This keeps V19 (non-decreasing) true. The bible's tier-9 and 10 rows will be treated the same way.

New enemies and bosses reuse existing scenes as stand-ins (`enemy_warrior`, `enemy_mage`, `boss_skeleton_warlord`) because no art exists for them; icons exist.

## Measured, batch 1 (tiers 1 to 3)

Starter deck, deck level 1, 6 seeds from 20260101, 48000 steps, autopilot, on main 1ce7398. Tier 0 with the same deck (measured on 9c2a79e): 8/8.

| Tier | Clear | Castle HP at end | Bible autopilot target |
|---|---|---|---|
| 1 | 6/6 | 85/85 every seed | 92% |
| 2 | 6/6 | 85/85 every seed | 90% |
| 3 | 6/6 | 85/85 every seed | 88% |

Peak live enemies at the end of the runs: 12 to 25. The bench has never run past about 28 enemies at peak, so tiers with count modifiers are not covered beyond that.

Reading: 100% with a full castle means the three tiers are not yet pressure; the inert behaviours and mechanics explain part of it. With 6 seeds the rate cannot distinguish 100% from 90%. The rates are provisional until the behaviours and mechanics land.

## Batch 2 (tiers 4 to 6)

Authored on main 9e7ac76 (behaviours and boss mechanics live; boss `aura` and `phases` were not yet read). Same method as above, 6 seeds from 20260101, starter deck, level 1, 48000 steps.

| Tier | Modifier | New enemy | Boss mechanic | `m_t` | Clear | Castle HP at end | Target |
|---|---|---|---|---|---|---|---|
| 4 | speed x1.1 | Harpy (flies, dives towers) | Harpy Queen: dive, 2 harpies on landing | 1.42 | 6/6 | 85 | 85% |
| 5 | castle x0.8 | Burrower (submerges 3 s every 12 s) | Burrow King: submerge 4 s every 15 s | 1.50 | 6/6 | 73 | 82% |
| 6 | cost x1.15 | Sapper (targets towers) | Siege Master: sappers in pairs, hits the strongest tower | 1.73 | 6/6 | 85 (one seed 90) | 80% |

`m_t` stays at the bible's value for these three: their modifiers (speed, castle, cost) are not health, so the divide rule above does not apply. If speed's own pressure is already inside the bible's 1.42, tier 4 is over-pressured, but the bench shows no pressure at all yet. The Burrow King and the Siege Master mechanic meaning follow the table in `sim/behaviours.gd`.

The numbers were measured before rebasing onto the newest main (e83a705); re-run them there. Peak live enemies 17 to 25 at the end of the runs. Every tier is still at 100% clear, so the autopilot is not stressed and 7 seeds cannot tell 100% from 90%. Reaching 70 to 85% needs `m_t` well above the bible's table or a deck-less autopilot; that is a finding for tiers 7 to 10, not fixed here.

## Batch 3 (tiers 7 to 9)

Authored on main 7b78f02. `ThreatDef.modifiers` (a list) is live, so tiers 3 and 5 now carry their second modifier as well: tier 3 gains health x0.92 (so its `m_t` is 1.35 / (1.2 x 0.92) = 1.223) and tier 5 gains clear heal x0.5. Tiers 7 to 9 use the list form too. `m_t` is still the bible's M_t divided by the health and count effects only.

| Tier | Modifiers | New enemy | Boss | `m_t` |
|---|---|---|---|---|
| 7 | mage share x2, mage heal 25% | Hexer (disable 1 tower for 3 s every 10 s) | Hexer Lord: disables 3 towers for 3 s every 12 s | 1.87 |
| 8 | elite escort at waves 4 and 8 | Leech (heals 50% of castle damage it deals) | Leech Mother: drain, heals from all castle damage | 2.01 |
| 9 | hand 3 to 2, reroll cost x2 | none (all kinds) | The Usurper: phases, shield at 100%, raise at 60%, aura at 30% | 2.12 |

Numbers the bible does not state, chosen here and open to change: the elite's health multiplier (1.5) and its kind (warrior) for tier 8; the Hexer Lord's radius (0, the whole field); the aura at 3 tiles with +25% speed and +15% damage (the Warlord's numbers); the Usurper's raise at 1.0 health share every 6 s with no radius limit.

Measured, 5 seeds from 20260101, starter deck, level 1, 48000 steps, on main 7b78f02 plus this patch: tier 3 5/5 (castle 85), tier 5 5/5 (castle 73), tier 7 5/5 (castle 85), tier 8 5/5 (castle 85), tier 9 5/5 (castle 79 to 85). Targets 88, 82, 78, 75, 72%. Peak live enemies at the end of a run: 10 to 24.

Every tier through 9 is still a 100% clear for the autopilot. The bible ties its targets to human play (the human target is 25 to 30 points lower), and the starter-deck autopilot is stronger than a human. The keep-the-bible-numbers decision stands; `tools/m_t_sweep.gd` shows how far `m_t` must rise before the autopilot loses.

## Tier 10 and the m_t sweep

Tier 10 Warlord's Wrath: boss health x1.5 and castle damage x1.1 (`modifiers`), `m_t` 2.33 (neither is a health effect on the trash, so no divide), no new enemy, boss `theUsurperUnbound`: one phase at 1.0 that carries all three Usurper mechanics (shield 0.5, raise, aura) at once. The +50% boss health is the modifier, not `hp_mult`.

Measured, 4 seeds from 20260101, starter deck, level 1, 48000 steps: 4/4 clears, castle 78 to 85, peak live enemies 13 to 29 (one seed at 29, just past the 28 the perf pass measured at tier 0, so the bench has barely been past its covered range). Target 70%.

`tools/m_t_sweep.gd --tier 10 --seeds N --values a,b,c` plays one tier at several `m_t` values (overwritten after `Sim.create`, data on disk untouched) with the same deck and prints clear rate, castle and mean wave. Tier 10, starter deck, level 1, 48000 steps:

| `m_t` | Seeds | Clear | Castle at end | Mean wave |
|---|---|---|---|---|
| 2.33 (the bible) | 1 | 1/1 | 85 | 20 |
| 4.0 | 1 | 1/1 | 70.6 | 20 |
| 5.0 | 2 | 0/2 | 0 | 12.5 |
| 5.5 | 2 | 0/2 | 0 | 13 |
| 6.0 | 2 | 0/2 | 0 | 7.5 |
| 8.0 | 2 | 0/2 | 0 | 5 |
| 12.0 | 2 | 0/2 | 0 | 4 |

So the autopilot with the starter deck at level 1 stops clearing tier 10 somewhere between `m_t` 4 and 5, about twice the bible's 2.33. The bible's 70% autopilot clear target would sit near there, but a human is 25 to 30 points under the autopilot, so the bible's own human targets are not what the bible's `m_t` table produces on this bench. The sample is 1 to 2 seeds per value: a finding to follow up with a larger sweep, not a calibration.
