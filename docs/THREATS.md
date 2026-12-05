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
