# META: everything between runs

Status: design, for review before the build. Base: main at 9c2a79e.
Source of the numbers: `docs/plans/2026-12-05-coinkeep-content-bible.md` (sections 3 and 5)
and `Balance` (`gold_steps`, `copies_*`, `gold_per_wave`, ...), which already exist. This page
adds nothing the bible decided; it says what gets built, in what order, and what stays locked.

## 1. What is missing today

A run ends and everything resets. `RunEnd` shows a chest and `Game.start_run` takes `levels` and
`hero_level` as arguments that nothing fills. The sim already consumes both (`CardMods.from_counts`,
`PlayerSim.weapon_mult`), so the meta layer is mostly a persistent profile, the rules that
feed it, and the screens. No new simulation behaviour except the loadout power index (slice 4).

## 2. Two currencies, one rule

| Currency | Earned | Spent on | Never |
|---|---|---|---|
| Gold | every run, any outcome: `round(8 * waves * (1 + 0.15 * (tier-1)))`, +60 boss, +40 first clear of a tier; x1.5 on the run after a loss | the gold half of a level-up | converted to copies, bought with real money |
| Copies | end-of-run chest: `round(4 + 0.75 * waves + 6 if boss)`; 60% to the deck that was played, 40% to random owned cards; floor of 4 | the copy half of a level-up, per card or hero | traded, timed, or gated behind a wait |

Rule: **gold and copies both gate a level, and a run always pays both.** No timers, no chest
waits. The coin a player spends inside a run is a third thing and never persists.

## 3. The upgrade ladder (all values already in `Balance`)

Levels 1 to 7, `m(l) = 1 + 0.10 (l-1)`, so level 7 is x1.6 (capped by `Caps`).
Gold per step: 10, 30, 80, 200, 500, 1000 (1,820 total). Copies per rarity, common 2/4/8/14/24/40
(92), rare 1/2/4/8/14/24 (53), epic 1/1/2/4/8/14 (30). Heroes use the rare column.
Hero level 4 grants the passive, level 7 the active (`hero_passive_level`, `hero_active_level`),
so a hero upgrade changes what the button does, not only damage.
Expected pace from the bible: about 14 copies and 150 gold a run, a full 8-card deck is about
100 runs. That is slow on purpose and is the first number to move after playtests.

How it changes the next run, not just a counter: levels go into `Sim.create(levels, hero_level)`,
the deck limits what the card sheet offers (6 offers, the sixth may draw outside the deck), and
the loadout power index raises enemy health by `PI^0.7` so a stronger deck faces a harder wave
instead of a free win. Without that last part levelling is a trap; it is slice 4 and is benched.

**Decision: hero copies (reviewable after a playtest).** The bible gives 60% of a run's copies
to the deck and 40% to random owned cards, and says nothing about heroes, which also level with
copies. Decision: owned heroes are in the same random pool as owned cards. Reason: otherwise hero
levels could never progress. Consequence to watch: with 8 cards and a few heroes owned, a hero
gets about 1 copy in 10 of the random share, so hero levels are slower than card levels. The split
is one function, `Rewards.split_copies`, so a playtest can change it in one place.

**Bench evidence for the power index (slice 4).** `PowerIndex` reproduces the bible's 3.14 table
within 0.001 on the starting deck, cards only: 1.030, 1.060, 1.091, 1.121, 1.153, 1.184 for levels
2 to 7; with the hero at the same level the index is 1.049 to 1.313. Case
`tests/bench/cases/loadout_levels.json` (starting deck and hero at level 7, tier 0, seeds 1 to 3,
60,000 steps): 3 of 3 wins, median 20 waves, against 20 for level 1, and the castle ends at 100 of
100 health with levels against 85 of 85 at level 1 with the index on, and the same with it off.
**Limit of that evidence:** tier 0 is a tutorial the autopilot wins at every level, so the clear
rate cannot show the index doing its job. The index is proved by the table and by the tests on
how health follows it, not by a clear-rate change. It needs the harder threat tiers to be measured
for real, and the tier workstream should re-run this case on each new tier. No level cap is
needed on this evidence: a level 7 deck is not a broken run, and the index returns about 5% net.

## 4. What unlocks when

Content already carries `unlock_tier` (starting 8 cards and Rogue at -1; Tinker and 5 cards at 1;
Falconer 4; Warden 6; Alchemist 8; Necromancer 9; Bannerlord 10). Rule from the bible: clearing
tier `t` unlocks tier `t+1` and everything with `unlock_tier == t+1`. The profile stores
`cleared_tier` and the first-clear flags, nothing else about unlocks.

**Open issue, needs a decision.** Only `tier_00` exists in `data/threats/`. Until tiers 1 to 10 are
authored, clearing tier 0 is the only unlock event: it opens tier-1 content (Tinker plus 5 cards)
and then nothing more. Options: (A, recommended) ship the meta against that ceiling and let tier
authoring raise it, since the meta reads `ThreatDef` and needs no change when tiers land;
(B) add an interim unlock track by cumulative waves. B is a schema change and a rule the bible
did not choose, so I will not build it unasked.

### One read for the end-of-run screen

`Game.last_payout` (a `Profile.Payout`, set before `run_ended` fires) is the whole read: `outcome`,
`tier`, `waves_cleared`, `gold` and `copies` (what this run paid), `copies_total`, `gold_after`
(the wallet), `copies_after` (held copies for the ids this run paid), `unlocked` (cards and heroes
this run opened), `cleared_tier_after`, `tier_opened`, `first_clear`, `bonus_applied` (the loss
bonus was paid), and `already_banked`. A screen needs nothing else and calls nothing else.

## 5. Which tiles become real

A tile is real only when its system is. Nothing is added to the lobby until the screen behind it
passes its test; I hand the front end rebuild the entry point name, not a layout.

| Tile | Becomes | By | Why |
|---|---|---|---|
| Heroes | hero list, pick, level up, lock reason | slice 5 | profile + levels exist |
| Cards | collection, level up, 8-card deck builder with warnings | slice 5 | same |
| Home | meta hub: wallet, deck summary, next unlock, Play with the saved loadout | slice 5 | reads profile only |
| Quests | 3 local daily quests from data (`data/quests/`), paying gold and copies | slice 6 | a new content type, schema change 2.2. Daily quests pick from the device's local date, so a clock change re-rolls them or replays a day. That is exploitable by design and accepted: single-player, offline, and the rewards are the ordinary ones. |
| Map | the threat ladder | when tier 1 exists | a map of one node is a dead tile |
| Ranking | stays locked | not in this plan | needs the leaderboard backend (T16.6) and a decision on anti-cheat |
| Shop | stays locked | not in this plan | no payment path, and the economy has no real-money lever by design |
| Events | stays locked | not in this plan | needs a server clock and authored events; local clock events would be exploitable and unreal |

## 6. Profile and save

`Services` owns it (agents.md 3: no fifth autoload). New `services/profile.gd` (data class) and
`services/save.gd` (IO): `user://profile.json`, `schema_version`, written to a temp file then
renamed, so a kill mid-write leaves the old file. A newer version is refused with a message and
never overwritten; an older one goes through a migration table. Saved on run end, on level-up, on
pause and on close. Banking a chest is idempotent by run key (seed + tier), so a double tap or a
crash after banking cannot pay twice. The profile holds gold, copies by id, levels by id, deck,
hero, `cleared_tier`, `loss_bonus`, quest state. No run state; mid-run save is T17.2.

### First run, and a newer profile

- **Empty profile (every player starts here).** No file is created until something is earned. The
  profile in memory is: 0 gold, 0 copies, every card and hero at level 1, the starting eight
  cards as the deck, Rogue as the hero, `cleared_tier = -1`. Play works immediately with that
  loadout, exactly as today. Collection shows the starting eight owned and everything else as a
  locked row with its reason ("Clear threat 1"). The first run end writes the file.
- **Profile from a newer version.** The game does not overwrite it, delete it, or migrate it down.
  It plays this session on a temporary empty profile that is never saved, and the Home screen
  shows one line from `strings.csv` saying the save is from a newer version and progress will
  not be kept until the game is updated. A file that does not parse is moved aside to
  `profile.bad.json`, the player starts empty, and the same line style says a damaged save
  was set aside.

## 7. Build order, each slice with its own test, green on 18 scripts + `check_data`

1. **Profile and wallet.** `Profile`, `Save`, `Services` API, chest banking in `RunEnd`,
   reward formula in one function reading `Balance`. Tests: round trip, atomic write, newer
   refused, double bank, loss bonus.
2. **Level-up**, held until slice 4 is benched and sent with it (or alone with the level cap the bench proves safe). `Services.level_up(id)` with costs from `Balance`, blocked with a reason when
   short; profile levels feed `Game.start_run`. Tests: 1 to 7 costs sum to 1,820 and 92/53/30;
   a levelled deck changes a run's state hash.
3. **Loadout.** Deck of `Balance.deck_size` (8), legality with a reason per refusal, hero pick,
   unlock gate from `cleared_tier`, the saved loadout reaching `Game.start_run`. The sim already
   offers only from the deck. The wild sixth offer (slice 3b, landed): `RunDef.wild_offer = 6` on the
   threat run and `Sim.create(..., owned)`. That offer swaps its last slot for an owned card
   outside the deck, drawn in `Cards._add_wild`. With no such card, or `wild_offer = 0`, the
   run is bit-identical to before. `Game.start_run` passes the saved collection.
4. **Power index.** `PI(L)` and `hp * PI^0.7` in one sim function; bench before and after, tier 0
   clear rate within the bible's target.
5. **Screens.** Heroes, Cards, Home. Test: `test_ui` checks, no literal text, size sweep shots.
6. **Quests.** `QuestDef`, `data/quests/`, local progress, daily pick from the date.

Each patch is a `git am` series on the current main tip; I tell you the base before sending.

## 8. Risks

- Slow pace (about 100 runs for a full deck). Mitigation: copy floor, loss bonus, no timers.
- Levelling without slice 4 makes tier 0 trivial. Slices 2 and 4 ship together, or 2 ships with the
  level cap set to what the bench shows is safe.
- Progression has no content past tier 1 until tiers are authored (section 4).

## 8. Quests (slice 6, landed)

`QuestDef` in `data/quests/`: a kind (play runs, win runs, waves cleared, boss kills, enemies
killed), a target, an optional minimum threat tier, and a payout in gold and copies. Eight ship.
`Quests.pick(reg, day)` takes `Balance.daily_quest_count` of them from the sorted pool,
shuffled by a generator seeded from the date string, so one date always offers the same set.

- **The day is the device's local date.** Set the clock back and a day replays, set it forward
  and the quests re-roll. This is accepted: single player, offline, ordinary rewards, and a
  daily quest is never a purchase. Nothing server-side to cheat.
- **Progress** moves in `Services.bank_run`, once per run key, after the day is rolled, so a run
  that ends after midnight counts for the new day. Progress stops at the target.
- **Claiming** is a button (`Services.claim_quest`): gold at once, copies split by
  `Rewards.split_copies` with a seed from the date and the quest id. A second press pays nothing.
- **Screen:** the lobby's Daily tile opens `MetaScreen` in `Mode.QUESTS`. Opening it rolls the day.
- **Old saves** load with no quests and roll on first look. No schema bump.
