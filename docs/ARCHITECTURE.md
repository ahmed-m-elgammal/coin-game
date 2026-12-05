# Architecture

How coinkeep is put together: a pure simulation, a data layer that content is written into,
and a presentation layer that only reads. This document is the contract. If code disagrees
with it, the code is wrong or this file gets updated in the same pull request.

Engine facts that constrain everything below (from the port plan, section 2.1):

- GDScript only. C# cannot export to the web in Godot 4, so it is not a candidate.
- The Compatibility renderer, because it is the only one that runs on the web. Android could
  use Mobile, but then the two builds diverge.
- Web export is single threaded. No threads, no cross origin isolation, so the Supabase
  calls keep working from the same page.
- 3D with an orthographic `Camera3D`, fixed 60 Hz physics, rendering in `_process`.

---

## 1. The two rules, and what they cost

**Data driven.** Content and balance are files. A card is a `.tres` with two numbers per
effect. The wave curve is a `.tres`. The pad ring is a `.tres`. Code contains the machinery
that reads those files and nothing about what the values are.

**Modular.** The simulation is a pure function over a plain state object. It never sees a
`Node`, an input event, a texture or a locale. Rendering reads state. UI sends intents.
Data defines shapes.

What that buys: a run is reproducible from a seed, the bench can play ten thousand runs
without a window, a new card is a file, and a bug report is a seed plus a wave number.

What it costs: indirection at the boundaries (the registry, the effect field table), and
discipline at review time. There is no ECS and no event bus inside the simulation, because
both would hide the update order that the balance depends on.

---

## 2. Module map

```
                       data/  (Resource files, no code)
                          |
        +-----------------+------------------+
        |                                    |
   sim/data/  (schema + registry + validator) |
        |                                    |
      sim/  (pure simulation, headless)      |
        |                                    |
   +----+----+-----------+                   |
   |         |           |                   |
render/     ui/      services/  -------------+
   |         |
 scenes/  (only place Node trees are authored)
```

| Module | Responsibility | Forbidden |
|---|---|---|
| `sim/data/` | Resource classes (`CardDef`, `HeroDef`, ...), the registry, the validator, the effect field table | Any gameplay logic, any reference to `Node` or scenes |
| `sim/` | `SimState`, `Sim.step()`, the seven systems, the mods computation, the bench hooks | `Node`, `Input`, `AudioServer`, `TranslationServer`, `render/`, `ui/`, `services/`, `scenes/` |
| `render/` | Sync `SimState` to the 3D world: pools, multimeshes, labels, camera, particles | Writing to `SimState` |
| `ui/` | Screens, HUD, card sheet, deck builder, collection, threat select | Writing `SimState` fields; reading `render/` internals |
| `services/` | Save and load, settings, leaderboard, telemetry | Anything gameplay |
| `scenes/` | `.tscn` files: the only place a `Node` tree is authored | Gameplay constants, string literals |
| `tools/` | Headless bench, data check, mesh bake (`@tool`) | Being called from a shipped run path |

Autoloads, four, in this order: `Data` (registry, loads and validates), `Game` (run
lifecycle, owns the current `SimState`), `Services` (save, leaderboard, telemetry, settings),
`Sfx` (audio pool and the event to sound map). `Loc` is a static helper over
`TranslationServer`, not an autoload. The renderer is never an autoload; the world scene owns
it so the bench can run with no world.

---

## 3. Folder layout

```
project.godot
export_presets.cfg              # preset named "Web", plus Android and iOS
agents.md  README.md
autoload/                       # the four autoloads of section 2, in order
  data.gd game.gd services.gd sfx.gd
docs/
  ARCHITECTURE.md  TASKS.md  ASSETS.md  DECISIONS.md
  plans/                        # the three source documents, unchanged
data/                           # content and balance, all .tres, all data
  balance.tres                  # curves, caps, level curve, costs, rewards, perf budget
  cards/<id>.tres               60 files
  heroes/<id>.tres              8
  enemies/<id>.tres             12
  bosses/<id>.tres              11
  towers/<id>.tres              8
  tools/<id>.tres               8
  threats/tier_00.tres .. tier_10.tres
  runs/<id>.tres                threat run, depths, daily, free
  pads/<id>.tres                pad rings
  i18n/strings.csv              one table, every language column
  theme/ui_theme.tres           font sizes, colours, nine-patches
sim/
  data/
    defs/card_def.gd hero_def.gd enemy_def.gd boss_def.gd tower_def.gd
         tool_def.gd threat_def.gd run_def.gd pad_def.gd balance.gd
    effect_fields.gd            the closed list of card effect fields
    registry.gd                 load, validate, freeze, publish
    validator.gd                the rules in section 6
  sim_state.gd sim.gd balance_math.gd collision.gd waves.gd enemies.gd
  player_sim.gd towers.gd projectiles.gd drops.gd helpers.gd cards.gd
  card_mods.gd pads.gd tools.gd stats.gd wave_log.gd autopilot.gd rng.gd
render/
  world.gd scenery.gd units.gd labels.gd coins.gd camera_rig.gd debug_draw.gd
  spike.gd                      # M0 only: the E1 harness, replaced by world.gd at E2
ui/
  hud.gd card_sheet.gd title.gd run_end.gd threat_select.gd collection.gd
  deck_builder.gd board.gd news.gd safe_area.gd touch_stick.gd
services/
  save.gd settings.gd leaderboard.gd telemetry.gd
scenes/
  main.tscn title.tscn world.tscn
  ui/*.tscn
  units/character.tscn tower.tscn castle.tscn hut.tscn kennel.tscn pad.tscn
        table.tscn coin.tscn enemies/*.tscn
assets/
  models/{heroes,enemies,bosses,towers,props,scenery}/
  baked/                        # @tool merged ArrayMesh per tower and castle level
  icons/{cards,heroes,enemies,towers,tools,ui}/
  audio/{sfx,music}/
  fonts/
tools/
  bench_runner.gd check_data.gd merge_static.gd
  reference/                    # the prototype harness that recorded tests/fixtures/
tests/
  test_determinism.gd test_card_mods.gd test_waves.gd test_camera_input.gd
  bench/cases/<content_id>.json
config/
  supabase.cfg
.github/workflows/pages.yml
```

Rule of thumb for a new file: if it holds a number a player feels, it goes in `data/`. If it
decides something, it goes in `sim/`. If it draws something, `render/`. If a person reads
it, `ui/`.

---

## 4. Why `.tres` and not JSON

The port plan already chose custom `Resource` classes for balance (section 2.2), and the
reason holds for content too:

- Typed fields. A misspelled field is a load error, not a silently missing value.
- Inspector editing with `@export` ranges and enums, which is how a designer will tune cards.
- Text format, so a diff shows exactly which number changed. Godot writes `.tres` as stable
  key/value text; the noise is small and reviewable.
- No runtime parser to maintain, no schema drift between a parser and the code.

The text format has no comments. A `#` line is not skipped: it ends the property that
follows it, so the value under a comment is dropped without an error and the field keeps its
default. Reasoning goes in this document, the commit message or the class's doc comment,
never in a `.tres`.

JSON is used only where Godot is not the reader: the save file, the telemetry payload and
the bench output. CSV is used only for translation, because Godot's translation importer
reads it and translators can work in a spreadsheet.

---

## 5. Data schemas

Types are GDScript types on the `@export` field. `int`, `float`, `bool`, `String`,
`StringName`, `Vector2`, `Array[X]`, or an enum declared on the class. Every content
resource has `id: StringName` in `camelCase`, matching the content bible, and lives in a file
named after it in `snake_case`: `id.to_snake_case()` equals the file basename, so
`sharpArrows` is `data/cards/sharp_arrows.tres`. The loader enforces the pair, not one half of
it (V1).

### 5.1 `Balance` (`data/balance.tres`)

One file, grouped by category. Nothing in here is read by the renderer.

| Field | Type | Value today | Meaning |
|---|---|---|---|
| `sim_hz` | int | 60 | fixed step rate, `1.0 / sim_hz` per step |
| `waves_per_run` | int | 20 | a run always starts at wave 1 |
| `mini_boss_waves` | Array[int] | [5, 10, 15] | health multiplier from `mini_boss_hp_mult` |
| `boss_wave` | int | 20 | the win condition |
| `mini_boss_hp_mult` | float | 3.0 | |
| `boss_hp_mult` | float | 8.0 | |
| `offer_waves` | Array[int] | [2, 6, 9, 12, 15, 18] | card offers, 6 per run |
| `hp_base` | float | 3.0 | `waveHp = hp_base * hp_growth^(w-1) * PI^pi_exponent * M_t` |
| `hp_growth` | float | 1.21 | |
| `pi_exponent` | float | 0.7 | the lever if levels read as invisible (bible 3.14) |
| `count_base` | float | 4.0 | `waveCount = round((count_base + count_per_wave*w) * count_mult)` |
| `count_per_wave` | float | 2.0 | |
| `opening_counts` | Array[int] | [4, 6] | per-wave count for the opening, before `count_mult`; empty or 0 comes off the curve |
| `count_mult` | float | 1.4 | |
| `loot_hp_base` | float | 3.0 | `lootHp = loot_hp_base * loot_growth^(min(w,25)-1) * 1.12^max(0,w-25)` |
| `loot_growth` | float | 1.15 | |
| `loot_exponent` | float | 0.8 | `value = max(min_value, round(lootHp^loot_exponent * loot_mult))` |
| `min_value` | int | 2 | |
| `loot_mult_tier0` | float | 0.9 | |
| `loot_mult_tiered` | float | 0.81 | tiers 1 and up (bible 5.1) |
| `hand_size` | int | 3 | |
| `reroll_base` | int | 5 | `reroll = reroll_base + wave`, `* reroll_mult` per use |
| `reroll_mult` | float | 1.5 | |
| `offer_auto_pick_seconds` | float | 12.0 | the sheet takes the left card after this long |
| `pad_tap_stop_radius` | float | 0.3 | a tap on a plot stops the hero this close, in tiles |
| `haptic_ms_tap` | int | 30 | a tap, a build, a card taken |
| `haptic_ms_heavy` | int | 60 | the castle taking damage, a boss going down |
| `slow_duration` | float | 1.5 | seconds an archer or Frost slow lasts |
| `burn_duration` | float | 3.0 | seconds a cannon burn ticks |
| `armour_strip_duration` | float | 4.0 | seconds stripped armour stays stripped |
| `execute_below` | float | 0.3 | an execute card fires under this fraction of health |
| `berserk_below` | float | 0.5 | the boss berserk threshold |
| `second_wind_below` | float | 0.2 | the castle heals once under this fraction |
| `coin_charge_seconds` | float | 5.0 | the window a coin charge lives for |
| `tower_aura_radius` | float | 3.0 | tiles the Banner aura reaches |
| `castle_turret_interval` | float | 1.5 | seconds between turret shots |
| `castle_turret_radius` | float | 3.0 | tiles the turret covers |
| `interest_cap_base` | float | 50.0 | coins of interest before a card raises it |
| `multi_shot_share` | float | 0.65 | a multi shot does this share of a full arrow |
| `chain_every` | int | 4 | every nth shot chains |
| `dash_interval` | float | 6.0 | seconds between hero dashes |
| `rarity_weight` | Dictionary | {common 55, rare 35, epic 10} | |
| `level_max` | int | 7 | |
| `level_step` | float | 0.10 | `m(l) = 1 + level_step * (l - 1)` |
| `level4_draw_weight` | float | 1.5 | a level 4 card draws 1.5x more often |
| `hero_passive_level` | int | 4 | |
| `hero_active_level` | int | 7 | |
| `active_cooldown` | float | 20.0 | seconds, the only combat button |
| `gold_steps` | Array[int] | [10, 30, 80, 200, 500, 1000] | 1 to 2, 2 to 3, ... 6 to 7 |
| `copies_common` | Array[int] | [2, 4, 8, 14, 24, 40] | sums to 92 |
| `copies_rare` | Array[int] | [1, 2, 4, 8, 14, 24] | sums to 53 |
| `copies_epic` | Array[int] | [1, 1, 2, 4, 8, 14] | sums to 30 |
| `tower_dmg_mult` | float | 1.35 | per tower level |
| `tower_cd_mult` | float | 0.92 | per tower level |
| `tower_range_add` | float | 0.3 | per tower level |
| `tower_max_level` | int | 7 | |
| `gold_per_wave` | int | 8 | `round(gold_per_wave*waves*(1 + gold_tier_step*(tier-1)))` |
| `gold_tier_step` | float | 0.15 | |
| `gold_boss` | int | 60 | if the boss died |
| `gold_first_clear` | int | 40 | |
| `copies_base` | int | 4 | floor, so no run is empty |
| `copies_per_wave` | float | 0.75 | |
| `copies_boss` | int | 6 | |
| `deck_copy_share` | float | 0.6 | rest goes to random owned cards |
| `loss_gold_bonus` | float | 1.5 | next run's gold after a loss |
| `caps` | `Caps` (nested) | see 5.2 | |
| `perf` | `Perf` (nested) | see 5.11 | mobile budget |

**Touch numbers.** `player_magnet_range` (1.8 tiles) and `player_pickup_range` (0.35) stay at
the prototype's values. `tests/fixtures/timeline_*.json` are the prototype's own frame
recordings, so a wider magnet is a different run and the parity test in
`tests/test_sim_timeline.gd` says so at frame 1542 of the first fixture. The port plan 3.5 wants
2.6 and 0.5 for a thumb; D13 is that question, and until it is answered the aiming is done at the
input layer instead (`ui/tap_input.gd`).

**Run structure.** `waves_per_run`, `mini_boss_waves`, `boss_wave` and `offer_waves` are the
defaults a `RunDef` inherits for every field it leaves empty (5.10). `boss_hp_mult` is the
final boss's multiplier and `mini_boss_hp_mult` the mini boss's; the boss's own `hp_mult`
multiplies the first (5.7). `boss_every` is the prototype's flat "a boss every fifth wave"
rule, which a run's `mini_boss_waves` and `boss_wave` replace; it stays in the file because
the balance is generated from the prototype's config, and nothing reads it any more.

### 5.2 `Caps` (nested in `Balance`)

| Field | Value | Enforced in | Notes |
|---|---|---|---|
| `damage_product` | 3.5 | `card_mods.gd:_apply_caps` | the three damage fields are scaled together, so the ratio a deck built survives the clamp |
| `loot_mult` | 1.6 | `card_mods.gd:_apply_caps` | the `loot` value is clamped at build time |
| `cost_floor` | 0.25 | `pads.gd:cost_of` | a pad or an upgrade never costs less than a quarter of its list price |
| `tool_spend_share` | 0.08 | `tools.gd:within_spend_share` | the bench asserts it (T10.1); nothing in the step calls it, because a run that has spent cannot un-spend |
| `hero_level_mult` | 1.6 | `player_sim.gd:weapon_mult` | the weapon level ladder is clamped where the hero is built |
| `wolf_increment` | 0.96 | `card_mods.gd:_apply_caps` | written as a bonus, so the ceiling on `wolf_dmg` is 1.96 |
| `last_stand_cap` | 0.8 | `card_mods.gd:last_stand_bonus` | the missing-health product is clamped in the reader |
| `enemy_count_mult` | 1.8 | `card_mods.gd:_apply_caps` | the `enemy_count` value is clamped at build time |
| `blood_pact_cap` | 2.1 | `card_mods.gd:_apply_caps` | the ceiling on what one blood pact may add to all damage (bible 3.11) |

`EffectFields.CAP_OWNERS` is this table in code: one row per `Caps` field, naming the one
function that enforces it. `tests/test_card_mods.gd` walks every property on `Caps` and
fails when a cap has no owner, so a new cap cannot land without the function that applies
it. A cap is never enforced at a call site, and never by tuning the number down by hand.

### 5.3 `CardDef` (`data/cards/<id>.tres`)

| Field | Type | Notes |
|---|---|---|
| `id` | StringName | camelCase, matches the bible; the file is its snake_case form (`sharp_arrows.tres`) |
| `family` | enum `Family` | archery, siege, hero, castle, economy, helpers, counters, risk |
| `rarity` | enum `Rarity` | common, rare, epic |
| `max_stacks` | int | 1 to 3 |
| `unlock_tier` | int | -1 for the starting eight, else the tier whose clear unlocks it |
| `name_key`, `desc_key` | String | keys in `strings.csv` |
| `icon_path` | String | `res://assets/icons/cards/card_<snake_id>.png` |
| `level_scaling` | enum | `standard` (l7 = l1 x 1.6) or `custom` (six reworked cards) |
| `effects` | Array[`CardEffect`] | one entry per effect; most cards have one |
| `requires` | Array[StringName] | unlock predicates, e.g. `needs_cannon`, `needs_wolf` |
| `bench_case` | String | optional path under `tests/bench/cases/` |

`CardEffect` (sub-resource):

| Field | Type | Notes |
|---|---|---|
| `field` | StringName | must exist in `effect_fields.gd` |
| `mode` | enum | `add`, `mul`, `flag`; must match the field's declared mode |
| `l1` | float | value at level 1, per stack |
| `l7` | float | value at level 7, per stack |

Example, `data/cards/sharp_arrows.tres`:

```
[gd_resource type="Resource" script_class="CardDef" load_steps=3 format=3]

[ext_resource type="Script" path="res://sim/data/defs/card_def.gd" id="1"]
[ext_resource type="Script" path="res://sim/data/defs/card_effect.gd" id="2"]

[sub_resource type="Resource" id="CardEffect_1"]
script = ExtResource("2")
field = &"archer_dmg"
mode = 0
l1 = 0.20
l7 = 0.32

[resource]
script = ExtResource("1")
id = &"sharpArrows"
family = 0
rarity = 0
max_stacks = 3
unlock_tier = -1
name_key = "card.sharp_arrows.name"
desc_key = "card.sharp_arrows.desc"
icon_path = "res://assets/icons/cards/card_sharp_arrows.png"
level_scaling = 0
effects = Array[ExtResource("2")]([SubResource("CardEffect_1")])
```

### 5.4 The effect field registry (`sim/data/effect_fields.gd`)

This is the closed list of things a card can do. It is the whole extension surface: a card
using a field from this table is data only; a card needing a new field is a schema change
(section 9.3).

| Field | Mode | Unit | Read by | Cap |
|---|---|---|---|---|
| `archer_dmg` | mul | fraction | `enemies.gd:card_damage` | `damage_product` |
| `archer_rate` | mul | fraction | `balance_math.gd:tower_stats_into` | `damage_product` |
| `archer_range` | mul | fraction | `balance_math.gd:tower_stats_into` |  |
| `tower_range` | mul | fraction | `balance_math.gd:tower_stats_into` |  |
| `armour_pierce` | add | points | `enemies.gd:apply_hit` |  |
| `multi_shot` | add | arrows | `towers.gd:_fire` |  |
| `focus_dmg` | mul | fraction | `towers.gd:update_buildings` |  |
| `archer_slow` | add | fraction | `enemies.gd:apply_hit` |  |
| `archer_rate_per_tower` | add | fraction | `card_mods.gd:archer_rate_per_tower` | 0.32 |
| `arrow_rain_shots` | custom | arrows | `towers.gd:update_buildings` |  |
| `arrow_rain_every` | custom | shots | `towers.gd:update_buildings` | floor 2 |
| `cannon_splash` | mul | fraction | `balance_math.gd:tower_stats_into` |  |
| `cannon_splash_flat` | add | tiles | `balance_math.gd:tower_stats_into` |  |
| `cannon_dmg` | mul | fraction | `enemies.gd:card_damage` | `damage_product` |
| `cannon_rate` | mul | fraction | `balance_math.gd:tower_stats_into` |  |
| `cannon_boss` | custom | multiplier | `enemies.gd:card_damage` | 4.5 |
| `armour_strip` | add | points | `enemies.gd:apply_hit` |  |
| `cannon_burn` | add | fraction/s | `enemies.gd:apply_hit` |  |
| `chain_shots` | custom | shots | `towers.gd:update_buildings` |  |
| `sword_dmg` | mul | fraction | `enemies.gd:card_damage` | `damage_product` |
| `hero_rate` | mul | fraction | `player_sim.gd:_attack` |  |
| `hero_speed` | mul | fraction | `player_sim.gd:update_player` |  |
| `magnet_radius` | add | tiles | `player_sim.gd:_magnet` |  |
| `execute_dmg` | mul | fraction | `enemies.gd:card_damage` |  |
| `dash_distance` | add | tiles | `player_sim.gd:update_player` |  |
| `pierce` | add | targets | `projectiles.gd:update_shots` |  |
| `coin_dmg` | add | fraction/coin | `card_mods.gd:coin_dmg_bonus` | 0.48 |
| `tower_aura` | mul | fraction | `towers.gd:update_buildings` |  |
| `whirlwind_reach` | add | tiles | `player_sim.gd:_attack` | 2.0 tiles |
| `castle_max_hp` | add | hp | `sim.gd:_apply_castle_cards` |  |
| `castle_heal` | add | fraction | `sim.gd:_apply_castle_cards` |  |
| `castle_armor` | add | fraction | `enemies.gd:update_enemies` |  |
| `thorns` | add | damage | `enemies.gd:update_enemies` |  |
| `castle_slow` | add | fraction | `enemies.gd:update_enemies` |  |
| `clear_heal` | add | fraction | `waves.gd:update_waves` |  |
| `wall_burn` | add | fraction/s | `enemies.gd:update_enemies` |  |
| `castle_turret` | add | dps | `enemies.gd:update_enemies` |  |
| `second_wind` | flag+add | fraction | `enemies.gd:update_enemies` |  |
| `pad_cost` | mul | fraction | `pads.gd:cost_of` | `cost_floor` |
| `upgrade_cost` | mul | fraction | `pads.gd:cost_of` | `cost_floor` |
| `wave_gold` | add | coins | `waves.gd:wave_end_bonus` |  |
| `tool_cost` | mul | fraction | `tools.gd:price_of` |  |
| `loot` | mul | fraction | `waves.gd:_dress` | `loot_mult` |
| `interest` | add | fraction | `waves.gd:wave_end_bonus` |  |
| `interest_cap` | add | coins | `waves.gd:wave_end_bonus` |  |
| `table_share` | add | fraction | `waves.gd:wave_end_bonus` |  |
| `per_kill_gold` | add | coins | `enemies.gd:kill_enemy` |  |
| `wolf_dmg` | mul | fraction | `enemies.gd:card_damage` | `wolf_increment` |
| `wolf_boss_mult` | mul | multiplier | `enemies.gd:card_damage` |  |
| `wolf_count` | add | wolves | `helpers.gd:sync_from_mods` |  |
| `peon_capacity` | mul | fraction | `helpers.gd:capacity` |  |
| `free_peon` | add | peons | `helpers.gd:sync_from_mods` |  |
| `helper_count` | add | each | `helpers.gd:sync_from_mods` |  |
| `flyer_dmg` | mul | fraction | `enemies.gd:card_damage` |  |
| `armour_reduce` | add | points | `enemies.gd:apply_hit` |  |
| `heal_mult` | mul | fraction | `enemies.gd:shaman_cast` |  |
| `undead_dmg` | mul | fraction | `enemies.gd:card_damage` |  |
| `burrow_reveal` | flag+add | fraction | `enemies.gd:update_enemies` |  |
| `boss_dmg` | mul | fraction | `enemies.gd:card_damage` |  |
| `all_dmg` | mul | fraction | `enemies.gd:card_damage` | `damage_product` |
| `enemy_count` | mul | fraction | `waves.gd:count_mult` | `enemy_count_mult` |
| `berserk` | add | fraction | `enemies.gd:card_damage` |  |
| `last_stand` | add | fraction per % | `card_mods.gd:last_stand_bonus` | `last_stand_cap` |
| `whirlwind` | add | fraction | `player_sim.gd:_attack` |  |

`cap_kind` in the registry says how the cap is applied: `CAP_VALUE` clamps the field's own
value at build time, `CAP_PRODUCT` shares one ceiling across the three damage fields,
`CAP_DERIVED` puts the ceiling on the product of the value and a run quantity (coins,
towers, missing health), and `CAP_FLOOR` is a floor on a price. `cap_increment` marks
`wolf_increment` as a bonus rather than a multiplier.

`card_mods.gd` is the single place that turns a deck, its levels and the current run state
into one immutable `CardMods` object. Every consumer reads `mods`, never the card list. That
is why 60 cards do not mean 60 code paths.

### 5.5 `HeroDef` (`data/heroes/<id>.tres`)

| Field | Type | Notes |
|---|---|---|
| `id`, `name_key`, `desc_key`, `icon_path` | | |
| `unlock_tier` | int | -1 = Rogue, the start |
| `scene_path` | String | `res://scenes/units/heroes/hero_<id>.tscn` |
| `sword` / `alt` | `WeaponDef` | see below |
| `primary` | `WeaponDef.Kind` | `SWORD` swings inside `sword_range` and shoots beyond it; `BOW` shoots at every range and never swings |
| `speed` | float | tiles per second, 4.0 to 4.6 in the roster |
| `magnet_radius` | float | tiles |
| `signature` | `HeroPerk` | the level 1 mechanic the hero is picked for (T9.2) |
| `passive` | `HeroPerk` | granted at level 4 |
| `active` | `HeroPerk` | granted at level 7, `active_cooldown` seconds |
| `active_button` | bool | whether the run shows the active's button at all (D9). Off means the active is unreachable and the HUD builds no control |

`WeaponDef`: `kind` (sword, bow, flask, falcon), `damage`, `range`, `cooldown`, `splash`,
`cleave_radius`, `projectile_scene`. `HeroPerk`: `kind` (enum), `value`, `radius`, `duration`,
`params` (the extra numbers a mechanic needs, in the order the kind's comment states them; a
short array is a neutral mechanic, never an error). A perk kind that does not exist yet is a
schema change; the eight heroes use eighteen kinds. Every kind is consumed in exactly one
function of `sim/hero_perks.gd`, which is the only reader of a perk's numbers, and nothing
there branches on a hero id.

The run's player takes the hero's numbers at create (`Sim._apply_hero`): `sword` and `alt` give
`sword_dmg`, `bow_dmg`, `sword_range`, `bow_range`, `sword_cd`, `bow_cd` and `cleave_radius`,
and `speed` and `magnet_radius` go to the player as well. The weapon picks itself from those
reaches, so a hero's shape is its data and not a branch in the step: the Rogue's sword reaches
1.5 and its bow 5.0, the Warden's sword 1.7 with a 0.9 cleave and its bow only 4.0. A run with
no hero data falls back to `Balance`'s single weapon pair.

A hero scene is `res://scenes/units/heroes/hero_<id>.tscn` and inherits
`scenes/units/character.tscn` until the hero's own model lands (T9.2). The contract is the
path in `scene_path`, the `unit_id` the render reads and the animation clip sources.

### 5.6 `EnemyDef` (`data/enemies/<id>.tres`)

| Field | Type | Notes |
|---|---|---|
| `id`, `name_key`, `icon_path`, `scene_path` | | |
| `tier` | int | the threat tier it belongs to, 0 to 10 |
| `from_wave` | int | first wave it can appear in a run |
| `hp_mult`, `speed_mult`, `value_mult` | float | multipliers on that wave's warrior |
| `share_start`, `share_max` | float | starting and maximum share of a wave |
| `flying` | bool | skips solids and pads |
| `armour` | int | flat reduction per hit |
| `undead` | bool | takes the `undead_dmg` field (Grave Ward); three enemies are raised, not bred |
| `target` | enum | `castle` or `tower` (Sapper) |
| `behaviours` | Array[`Behaviour`] | `kind`, `value`, `interval`, `duration`, `radius`, `cap` |

Behaviour kinds: `heal_aura` (Mage, Hexer support), `raise_dead` (Necromancer),
`submerge` (Burrower), `disable_tower` (Hexer), `leech` (Leech), `dive_tower` (Harpy),
`slow_immune` (Golem). Seven kinds cover the twelve enemies.

### 5.7 `BossDef` (`data/bosses/<id>.tres`)

`id`, `tier`, `name_key`, `scene_path`, `hp_mult`, `mechanic: Mechanic{kind, value,
interval, duration, radius, phases: Array[Phase]}`.
Mechanic kinds: `aura`, `shield_while`, `armour`, `raise`, `dive`, `submerge`, `sapper_pairs`,
`disable_towers`, `drain`, `phases`.

`hp_mult` multiplies `Balance.boss_hp_mult` on the boss wave, so a standard boss states 1.0
and a tier that fields a tougher one states its own factor (the Usurper's +50% health at tier
10 is 1.5). A mini boss is the same boss at `Balance.mini_boss_hp_mult` with no mechanic, so
the mini boss waves are not a second boss file; V10 is one boss per tier because of it.

The mechanic is declared data that `Behaviours.dress_boss` reads when the final boss spawns; what
`value` means per kind is the table in `sim/behaviours.gd`. The aura is two numbers: `value` is
the speed bonus and `value2` the damage bonus (+25% and +15% at tier 0), inside `radius`. A
`phases` mechanic lists `Phase{at, speed_mult, damage_mult, mechanics}`: on entering a phase the
boss's speed and damage become base times the multipliers, and each mechanic in `mechanics` (any
kind but `phases`) switches on, which is how the Usurper turns on a shield, then a raise, then
an aura. `Phase.hp_mult` is not read: the bible never says what a phase does to health. The
shipped tier 0 boss states no mechanic, so tier 0 does not change.

### 5.8 `TowerDef` (`data/towers/<id>.tres`)

| Field | Type | Notes |
|---|---|---|
| `id`, `name_key`, `icon_path`, `unlock_tier` | | |
| `cost` | int | run coins |
| `range`, `min_range` | float | tiles; `min_range` is the Mortar's dead zone |
| `cooldown`, `damage`, `splash` | float | level 1 values |
| `pierce`, `chain_count` | int | Ballista, Arc |
| `aura_damage_mult`, `aura_rate_mult`, `aura_radius` | float | Banner |
| `slow_factor`, `slow_floor`, `slow_scales_with_level` | float/bool | Frost |
| `reveal_burrow` | bool | Watchtower |
| `max_levels` | int | 7, except Banner (2) |
| `projectile_speed`, `muzzle_count`, `arc` | float/int | shot shape; `sfx` is the sound event, `hits_flyers` whether it can hit air |
| `damage_mod`, `boss_mod`, `rate_mod`, `splash_mod`, `range_mod`, `per_tower_mod` | StringName | the card field this tower reads for that stat, empty when no card touches it |
| `arrow_rain` | bool | the tower fires the volley that `arrow_rain_shots` adds to |
| `level_scenes` | Array[String] | `res://scenes/units/towers/<id>_l<n>.tscn` |
| `baked_meshes` | Array[String] | `res://assets/baked/tower_<id>_<n>.res` |

Level scaling comes from `Balance` (`tower_dmg_mult`, `tower_cd_mult`, `tower_range_add`),
not per tower, so the seven level ladder is one rule. Banner and Frost override with
`max_levels` and `slow_scales_with_level`.

### 5.9 `ToolDef` (`data/tools/<id>.tres`)

`id`, `name_key`, `desc_key`, `rarity`, `unlock_tier`, `charges` (1 to 3), `price_base`,
`price_per_wave`, `effect: ToolEffect{kind, magnitude_l1, magnitude_l7, duration_l1,
duration_l7}`. Kinds: `heal`, `freeze`, `rally`, `barricade`, `blast`, `volley`, `conscript`,
`truce`. `icon_path` is the row's icon from a committed asset; empty is allowed and means the row
shows the name alone. The price rule is data plus a bench assertion: all charges together must
land between 3.5% and 7% of a run's income (V13 checks the estimate at load, the bench case checks
a real run), and the run's total tool spend cannot exceed 8%.

What `magnitude` and `duration` mean is the kind's own business, and each kind reads them in one
place, `Tools.apply`: a heal's magnitude is a share of the castle; a freeze's magnitude is its
radius in tiles and its duration the seconds it holds; a blast's magnitude is its damage and its
radius `Balance.tool_blast_radius`, because a blast is the one kind that needs both; a barricade's
magnitude is its radius and its duration the seconds it stands; a conscription's magnitude is the
peons it raises, capped by `Balance.conscript_max` in `Helpers.conscript`; a truce's duration is
the seconds the gate holds shut and nobody swings (`Waves.update_waves`, `Enemies.update_enemies`).
`rally` and `volley` have no consumer yet, and `Tools.can_apply` refuses them rather than selling a
charge that lands nothing.

`unlock_tier` is the threat tier a tool opens at, the same field and the same meaning as a card's:
`Tools.unlocked_for` compares it to the run's tier (`Tools.run_tier`, the ThreatDef's `tier`, 0 for
a run with no ThreatDef) and `Tools.fill_charges` leaves out anything above it, so a tier 0 run is
never offered a tool that opens at tier 5. `-1` is always.

Every tool in `data/tools` is `-1` today, and that is deliberate: `data/threats` holds only tier 0,
so the bible's tiers (ASSETS 9: T1, T5, T6, T9, T10) would take all five tools out of the only tier
a run can play. The gate is code that is right and is switched on by data: when the tiers land, a
tool's `unlock_tier` becomes its bible number and it appears at that tier with no code change. A run that names its tools (`only`, which
is what a bench case does to price one tool on its own) takes them by name: the case is stating
that this run has that tool, so a case can price a tool whose tier it is not playing.

`sim/tools.gd` is the framework around that data (T10.1). `Sim.create` calls `fill_charges`, so a
run starts with each tool's own `charges` in `SimState.tool_charges` and the next run fills them
again rather than carrying the spent count over. `Tools.buy` is the one way a charge is bought: it
checks the charges left, the price and the ceiling, takes the coins, records the spend under
`"tool"` in `SimStats.spent`, spends the charge and lands the effect. `Tools.price_of` is still the
only reader of `tool_cost`, and `Tools.within_spend_share` the only place
`Caps.tool_spend_share` is enforced; `can_buy` is the one caller that refuses on it. A timed
effect starts its own timer in `SimState.tool_timers`, ticked by `Tools.tick` on the step and
nowhere else. `Tools.row` is the button row as data (id, the two keys, the price now, the charges
left, whether a press would land, the timer), and `ui/tool_row.gd` is the plain view hook that
turns each entry into its words and its one press call and draws nothing: the HUD owns the pixels.
`can_apply` is the list of kinds this build can land, which is the heal and the freeze today; a
kind no tool names yet cannot be bought, so no charge is ever sold for nothing.

### 5.10 `ThreatDef`, `RunDef`, `PadDef`

`ThreatDef` (`data/threats/tier_<nn>.tres`): `tier`, `name_key`, `m_t` (health-equivalent
multiplier: 1.00, 1.11, 1.22, 1.35, 1.42, 1.50, 1.73, 1.87, 2.01, 2.12, 2.33),
`modifier: Modifier{kind, value, target}`, `new_enemy`, `boss`, `gold_mult`.
Modifier kinds: `loot`, `hp`, `count`, `speed`, `castle`, `cost`, `mage`, `elite`, `offers`,
`boss`.

`RunDef` (`data/runs/<id>.tres`): `id`, `name_key`, `waves` (20), `mini_boss_waves`,
`boss_wave`, `offer_waves`, `threat_tiers: Array[int]`, `pad_layout`, `starting_coins`,
`starting_build: Array[StringName]`, `reward: RewardDef`, `modifier_source` (fixed tier,
escalating floor, daily seed). This is what a "chapter" means in this project: a run
definition. Adding one is a data file.

A `RunDef` states what it changes and inherits the rest: a field left at its empty default
(`waves <= 0`, an empty `mini_boss_waves`, `boss_wave <= 0`, an empty `offer_waves`) takes the
matching `Balance` value, so a mode that only shortens the run is three lines of data.
`pad_layout` is the one field V7 requires, and `reward` is the one it requires non-null: both
are the run's own, not the balance's. `starting_build` is a list of tower ids that are already
standing when wave 1 starts, one per free plot of that type, and `starting_coins` is what the
run opens with; the tier 3 fast start (bible 1.7) is those two fields.

`PadDef` (`data/pads/<id>.tres`): `id`, `pads: Array[PadEntry{index, position, kind,
fixed_tower, cost, unlock_rule, unlock_value}]`. `kind` is `build`, `upgrade` or `power`.
Pads 1 to 10 keep fixed tower types; pads 11 to 26 are generic plots that build any tower in
the loadout (redesign 3.1).

### 5.11 `Perf` (nested in `Balance`)

`scenery_sectors` (12), `species_per_sector` (3), `max_pooled_enemies` (120),
`max_pooled_coins` (4000), `coin_visible_cap`, `label_max_distance`, `shadow_atlas_size`
(1024), `max_fps` (60). These are the mobile budget, and they are data so a device profile
can override them without a code change.

---

## 6. Loader, validation, failure

### 6.1 Boot sequence

1. `Data._ready()` scans `res://data/**/*.tres` by category.
2. Each file is instantiated as its `Def` class. A missing `script` property or a class
   mismatch is a hard error.
3. Every `id` is checked against the file name and for uniqueness within its category.
4. Cross references are resolved: card `requires`, threat `new_enemy` and `boss`, run
   `pad_layout` and `threat_tiers`, tower `level_scenes`, enemy `behaviours`, hero perks.
5. Every `name_key` and `desc_key` is checked against the translation table.
6. Every `icon_path`, `scene_path` and asset path is checked for existence.
7. The registry is frozen: dictionaries become read-only, arrays are duplicated, and the
   `Balance` object is stored once. Nothing reloads at runtime.
8. `Data.ready` is emitted. `Game` refuses to start a run before it.

### 6.2 Rules

| Rule | Check |
|---|---|
| V1 | `id` is unique within its category, is `camelCase`, and `id.to_snake_case()` equals the file basename: `sharpArrows` in `data/cards/sharp_arrows.tres` |
| V2 | required fields are non-null (strings non-empty, arrays non-empty where the schema says so) |
| V3 | numeric fields are in range: costs > 0, cooldown > 0, `range > min_range`, shares in (0, 1], multipliers > 0 |
| V4 | `l7 == l1 * (1 + level_step * (level_max - 1))` when `level_scaling == standard` |
| V5 | `effects[].field` exists in `effect_fields.gd` and `mode` matches the field's declared mode |
| V6 | `max_stacks` matches the family's allowance and the effect's cap |
| V7 | cross references resolve (see 6.1 step 4) |
| V8 | every `*_key` exists in `strings.csv` with every language column filled |
| V9 | every referenced asset exists at its path, with the extension the manifest expects |
| V10 | exactly one boss per threat tier and exactly one threat tier per `M_t` step |
| V11 | every enemy `tier` has a matching `ThreatDef`, and `from_wave <= boss_wave` |
| V12 | every tower's `level_scenes` has exactly `max_levels` entries |
| V13 | every tool's total charge price lands in 3.5% to 7% of the tier 0 run income, computed from `Balance` |
| V14 | the unlock schedule covers every card, hero and tool exactly once, and no content unlocks after tier 10 |
| V15 | `Balance` arrays that pair up (`gold_steps` and each `copies_*`) are the same length |
| V16 | `offer_waves` are strictly increasing, less than `boss_wave`, and no two share a wave, in `Balance` and in every `RunDef` that states its own |
| V17 | every `CardDef.requires` predicate is a known predicate in `cards.gd` |
| V18 | no two content files declare the same `name_key` |
| V19 | `m_t` is non-decreasing with tier |
| V20 | schema version in `strings.csv` and each resource's `schema_version` match `SCHEMA_VERSION` |
| V21 | the audio map: one `AudioDef`, every cue and music track points at a file that exists with the right extension, every level is in `(0, 1]`, every structured event names a cue, and no WAV in `assets/audio/sfx/` is orphaned |
| V22 | a threat tier's modifiers: every kind is known, every multiplier positive, `value2` and `at_waves` present where the kind needs them |
| V23 | a boss mechanic: aura needs a reach, shield_while a value in (0, 1], raise and disable_towers an interval, submerge `0 < duration < interval`; phases descend from `at` <= 1, carry no nested phases, and only a phases mechanic carries them |
| V24 | a run's `wild_offer` is 0 or names one of its offers, 1 to the number of its `offer_waves` |
| V25 | a quest: a known kind, `target` at least 1, `min_tier` not negative, pays gold or copies and never a negative amount; the pool holds at least `daily_quest_count` |
| V26 | `opening_counts` states a wave that exists, at least one enemy, and never more than the curve would give that wave |
| V27 | a hero's `primary` is the sword or the bow, and the weapon it names is on the def |

### 6.3 What failure looks like

- All problems are collected, not just the first, and printed as one block:
  `ERROR data/cards/sharp_arrows.tres: V4 l7 0.30 != l1 0.20 * 1.6`.
- Debug build: `push_error` per problem, then `assert(false)` at the end of boot, so the
  editor stops on the problem instead of running with half a dataset.
- Release build: the title screen is replaced by a blocking error panel listing the
  problems, and `Game.start_run` refuses. A shipped build with bad data does not play a
  broken run; it tells the player and reports the file.
- CI: `tools/check_data.gd` runs the same validator and exits non-zero. A data error never
  reaches `main`.

### 6.4 Registry API

```
Data.balance           -> Balance (frozen)
Data.cards[id]         -> CardDef
Data.heroes[id]        -> HeroDef
Data.enemies[id]       -> EnemyDef
Data.bosses[id]        -> BossDef
Data.towers[id]        -> TowerDef
Data.tools[id]         -> ToolDef
Data.threats[tier]     -> ThreatDef
Data.runs[id]          -> RunDef
Data.pads[id]          -> PadDef
Data.audio[id]         -> AudioDef   (one, the audio map)
Data.ids(category)     -> Array[StringName]  (sorted, stable order)
```

Ids are `StringName` so a lookup is a hash, not a string compare, and so a typo is visible in
a diff. `Data.ids()` is sorted at load because dictionary order is not part of the contract.

### 6.5 Schema changelog

| Version | Change | Migration |
|---|---|---|
| 1 | Initial: cards, heroes, enemies, bosses, towers, tools, threats, runs, pads | none |
| 2 | `Balance` gains `offer_auto_pick_seconds`, `pad_tap_stop_radius`, `haptic_ms_tap`, `haptic_ms_heavy` | none, each has a default |
| 2 (no bump) | New content category `audio`: one `AudioDef` in `data/audio/sfx_map.tres`, the event to sound map, the bus levels, the voice pool and the per-sound gap (T7.2). `Perf` gains `battery_saver_fps` (T7.3) | none: a new category and a new field with a default, and neither can invalidate a saved profile |
| 2 (no bump) | `TowerDef` gains `range_mod`, `per_tower_mod`; `EnemyDef` gains `undead`; `Balance` gains the fourteen card timers `slow_duration`, `burn_duration`, `armour_strip_duration`, `execute_below`, `berserk_below`, `second_wind_below`, `coin_charge_seconds`, `tower_aura_radius`, `castle_turret_interval`, `castle_turret_radius`, `interest_cap_base`, `multi_shot_share`, `chain_every`, `dash_interval` (T8.1) | none: every new field has a default that keeps the existing files valid, and none of them is saved into a profile |
| 2 (no bump) | `HeroDef` gains `signature`; `HeroPerk` gains `params`; `HeroPerk.Kind` gains `REPAIR_PULSE`, `TRAP_PAD`, `TOWER_AURA`, `POTION` and `SKELETONS`; `SimState` gains `hero_timer` (T9.2) | none: a hero with no signature plays as before, and an empty `params` array is neutral |
| 2 (no bump) | `HeroDef` gains `active_button`; `HeroPerk.Kind` gains `OPENING_STRIKE` and `CLEAVE`; `PlayerState` gains `hero_id`, `sword_range`, `bow_range`, `sword_cd`, `bow_cd`, `cleave_radius`, `magnet_radius`, `active_cd`, `boost`; `Balance` gains `hero_cleave_share` (T9.1) | none: the flag defaults on, the two perk kinds have no hero using them until a hero file says so, the player fields are filled at create, and the share has a default |
| 2 (no bump) | `EffectFields` gains `arrow_rain_every` (the interval Arrow Rain volleys come at, floor 2) and `whirlwind_reach` (extra cleave tiles, capped at 2.0); `Caps` gains `blood_pact_cap` 2.1 (T8.3) | none: a field with no card on it is neutral, and the cap only lowers a value a card could not reach before |
| 2 (no bump) | `Balance` gains `enemy_helper_pad`, the gap at which an enemy stops and swings at a helper that fights, and a helper with health on its record becomes a target the enemy side can hit (T9.3) | none: the pad has a default, the targeting is read off a field the helper record already carries, and neither is saved into a profile |
| 2 (no bump) | `ToolDef` gains `icon_path`, the row's icon from a committed asset, empty when there is none; `Balance` gains `tool_blast_radius` and `conscript_max`; `SimState` gains `tool_charges`, `tool_timers`, `tool_defs`, `truce_t`, `tool_solids`, `tools_explicit`; `HelperState` gains `conscripted` (T10.1, T10.2) | none: every new field has a default that keeps an existing file valid, none of them is saved into a profile, and a tool with no icon draws its name |
| 2 (no bump) | `AudioDef` gains `ui_press`, the cue every button plays, and `button_cues`, a node name to cue table for the button that is not a tap (the chest); `Sfx` hooks `SceneTree.node_added` and walks the tree at boot, so a press sounds wherever a screen builds the button | none: a screen with no `AudioDef` press falls back to `ui_tap`, and a button the table does not name plays the tap |
| 2 (no bump) | `AudioDef` gains `priority` per cue, `pitch_variation` and `gain_variation_db` with per-cue `pitch` and `db`, `outcome_cues` (`win`, `loss` to a stinger) and `music_fade_seconds`; `music_cues` loses the three rows that replayed the menu track, so the lobby bed returns after a stinger instead of starting twice | none: every new field has a default, a cue with no `pitch` or `db` plays exact, and a cue that is not marked priority competes for the pool as before |
| 2 (no bump) | `HeroPerk` gains `sfx`, the cue a hero's level 7 active plays; `PlayerSim.activate` emits it where it spends the cooldown | none: an empty cue is silent, and V21 requires one only where `HeroDef.active_button` is on |
| 2 (no bump) | `Modifier` gains `value2` and `at_waves`; `ThreatDef` gains `modifiers` (the old `modifier` slot still read); `SimState` gains `threat` (ThreatMods) and `EnemyState.elite` | none: empty defaults leave tier 0 byte-identical |
| 2 (no bump) | `SimStats` gains `arrows`, one per shot a tower puts in the air, so a card that fires more arrows has a counter to move and the bench can measure it (T8.3) | none: a counter nothing branches on, and the bench's whitelist carries it |
| 2 (no bump) | `SimStats` gains `boss_damage` (damage that landed on a boss) and `cleave_multi` (slash swings that landed on more than one enemy), because a card can multiply cannon damage against a boss without ever being the thing that kills it, and cleave is invisible in kills (T8.3) | none: counters nothing branches on |
| 2 (no bump) | `Modifier.Kind` gains `CLEAR_HEAL` and `CASTLE_DAMAGE` (appended, so saved ints keep their meaning); `ThreatMods` gains `clear_heal` and `castle_damage` | none: neutral 1.0 leaves tier 0 byte-identical |
| 2 (no bump) | `EnemyState` gains `leech` and `slow_floor`, read from the `leech` and `slow_immune` behaviours at spawn (`Behaviours.dress`) | none: zero is neutral |
| 2 (no bump) | `EnemyState` gains `sub_every`, `sub_for`, `sub_t` (the `submerge` cycle). A burrower now spawns surfaced and walks while under, where before the flag was set once at spawn and never cleared | none: no shipped kind carries `submerge` |
| 2 (no bump) | `BuildingState.hp`, `Balance.tower_hp` (40) and `Balance.tower_contact` (0.9), `EnemyState.hunts_tower`. A building with no health left is removed with its upgrade plot, refunding nothing; events `tower_hit` and `tower_destroyed`, text `float.tower_lost` | none: nothing at tier 0 hits a building |
| 2 (no bump) | `BuildingState.disabled_t` and the `disable_tower` fields on `EnemyState` (`dis_*`) | none: zero is neutral |
| 2 (no bump) | `data/heroes/ranger.tres`: the eighth hero, a bow that fires at every range and never swings (`HeroDef.primary`), the opening strike at level 4, and a three-arrow volley at level 7 (`HeroPerk.Kind.VOLLEY`, params `[arrows, radius in tiles]`, which had no consumer before) | none: a new hero file, and the volley kind had no consumer to change |
| 2 (no bump) | `HeroDef` gains `primary`, which weapon the hero leads with: the sword swings inside its reach and shoots beyond it, the bow shoots at every range and never swings | none: the default is the sword, so every hero in the roster plays as before |
| 2 (no bump) | `Balance` gains `opening_counts`, the normal enemy count of the opening waves before the difficulty multiplier, so the first two waves can be gentler than the curve without moving every wave after them | none: an empty table comes off the curve, and nothing is saved into a profile |
| 2 (no bump) | `SimState.corpse_*` (a ring of the last deaths, `Balance.corpse_memory` 16), the `raise_dead` fields on `EnemyState` (`rs_*`, `raised`), `Waves.spawn_raised` | none: no shipped kind carries `raise_dead` |
| 2 (no bump) | Boss mechanics read at `Waves.spawn_boss` (final only) by `Behaviours.dress_boss`: `EnemyState.shield`, `strongest`, `dive_spawn`, `drain`, `phase`, `base_speed`, `base_dmg`; `SimState.pair_extra`, `drain_on`. Meaning of `Mechanic.value` per kind is the table in `sim/behaviours.gd`. `aura` is still not read | none: tier 0 has no mechanic the sim reads |
| 2 (no bump) | `BuildingState.s_reveal` from `TowerDef.reveal_burrow`: a tower that reveals targets a submerged enemy. `HeroPerks.repair_tick` also mends the hurt tower nearest the Tinker | none: no shipped tower sets `reveal_burrow`, and nothing at tier 0 hurts a tower |
| 2 (no bump) | `Mechanic.value2` (the aura's damage bonus), `Phase.mechanics`; `EnemyState.aura_*`, `SimState.aura_on`; a diving boss flies as high as the dive_tower kind does; V23 | none: no shipped boss states a mechanic |
| 2 (no bump) | `Balance` gains `enemy_knockback` (tiles, default 0.0, V3 holds it to 0..0.6); `EnemyState` gains `kick`. Consumers: `enemies.gd:damage_enemy` queues the shove, `enemies.gd:update_enemies` delivers it over `enemy_hit_flash`. Bench: `tests/bench/cases/knockback.json` (UI and feel pass) | none: the default is no knockback, so every existing run and fixture is unchanged, and neither field is saved into a profile |
| 2 (no bump) | `Balance` gains `run_camera_zoom` (default 1.0, V3 holds it to 0.8..2.5), read by `world.gd:attach` only; render only, so no bench case. `data/balance.tres` ships 1.4 (the UI and feel pass) and `enemy_knockback` 0.3 | none: the defaults are the old behaviour, and neither is saved into a profile |
| 2 (no bump) | `Balance` gains `deck_size` (default 8, V3 holds it at or above `hand_size`). Consumer: `services/loadout.gd:check_deck`. Test: `tests/test_loadout.gd` (meta slice 3) | none: the default is the size of the starting deck, so every existing file and run is unchanged, and the field is not saved into a profile |
| 2 (no bump) | `Balance` gains `hit_tint_strength` (V3 0..0.6), `shake_castle_hit`, `shake_boss_death`, `shake_decay`, `shake_reach` (V3 ranges in the validator). Render only: the tint replaces the white pop when Accessibility.flash_scale() is 0, trauma comes from `base_hit` and boss `enemy_died` and is multiplied by Accessibility.shake_scale() | none: new defaults, nothing saved |
| 2 (no bump) | `Balance` gains `pi_weight_archer`, `pi_weight_cannon`, `pi_weight_hero`, `pi_splash_share` (V3: the three weights add to 1) next to the existing `pi_exponent` (V3: 0..1). `SimState` gains `pi`. Consumer: `sim/power_index.gd:compute`, applied once in `Sim.create` (and `Sim.set_hero`) as `m_t *= PI^pi_exponent`; `PlayerSim.level_mult` is the shared hero level curve. Bench: `tests/bench/cases/loadout_levels.json`, `tests/test_power_index.gd` (meta slice 4) | none: at level 1 PI is exactly 1.0, so every existing run and fixture is unchanged, and `pi` is not saved into a profile |
| 2 (no bump) | `RunDef` gains `wild_offer` (default 0, V24 holds it to 0 or one of the run's offers); `Sim.create` gains `owned`, `SimState` gains `owned` and `wild_offer`. Consumer: `Cards._add_wild`, reached from `Cards.draw`. The run's Nth offer swaps its last slot for an owned card outside the deck; the generator is touched only when that applies, so a run with no such card is unchanged | none: zero is neutral and the field is not saved |
| 2 (no bump) | New content category `quests` (`QuestDef`: `kind`, `target`, `min_tier`, `gold`, `copies`; files under `data/quests/`); `Balance` gains `daily_quest_count` (3, V3 at or above 1); `Profile` gains `quest_day`, `quest_ids`, `quest_progress`, `quest_claimed`. Consumers: `Quests.pick` (the day's set), `Quests.gain` (what a run adds), `Services.claim_quest` (the payout). Validator V25 | none: a new category, and the profile fields read as empty from an older save |
| | *append new rows here* | |

A saved profile records `schema_version`. A save from a newer version is refused with a
message, not loaded partially.

---

## 7. The simulation

### 7.1 Shape

`SimState` is one flat object of typed arrays and records, mirroring the prototype's
`GameState` (port plan 1.4):

| Group | Fields |
|---|---|
| Identity | `run_id`, `threat_tier`, `seed`, `over`, `outcome`, `cheated` |
| Run | `run_def`, `threat_def`, `boss_def`, `m_t`, `waves_total`, `mini_boss_waves`, `boss_wave`, `offer_waves`, `wave_logged` |
| Time | `t`, `wave`, `wave_timer`, `spawn_left`, `spawn_timer` |
| Player | `player` (position, coins, weapon, cooldowns, facing, target, the hero's reaches and cleave, the active's cooldown) |
| Castle | `base_hp`, `base_max` |
| Entities | `enemies`, `drops`, `shots`, `buildings`, `pads`, `helpers`, `props`, `solids` |
| Economy | `tower_mult`, `transfer_acc`, `helper_levels` |
| Loadout | `deck: Array[StringName]`, `card_counts: Dictionary`, `card_picks: Dictionary`, `card_levels: Dictionary`, `card_defs: Dictionary`, `mods: CardMods`, `offer_active`, `offer_cards`, `offer_wave`, `offer_rerolls`, `offer_index` |
| Diagnostics | `stats`, `events: Array[Dictionary]`, `rng` |

`Sim.step(state, dt, dir)` runs the same seven systems in the same order every step, because
the balance depends on that order:

```
1 waves     2 player     3 enemies     4 towers
5 projectiles     6 drops     7 helpers
```

### 7.1.1 Nothing allocates on the tick

The target is 60 fps on a mid-range phone, so a step must not create objects. `SimState`
holds free lists for enemies, drops and shots (`acquire_*` / `release_*`), the three scratch
dictionaries the helper pass needs, the sort scratch array, and one reusable point for a
walk's goal. Arrays of entities are compacted in place with a read/write cursor, never with
`filter` or a fresh array. `tests/test_sim_allocation.gd` measures the live object count over
3000 steps and also scans the step path for `.new(` outside the creation functions
(`Sim.create`, the `acquire_*` pool fills, `place_props`, `prop_solids`, the once-per-wave
`stats.snapshot`), so an allocation added later fails a test instead of shipping.

`SimState.events` is an `Array[Dictionary]` drained once per frame by the renderer, the
audio layer and the HUD. No signals inside the simulation. `SimBus` exists only for the UI to
subscribe to, and nothing the simulation reads comes from it.

### 7.1.2 The state is plain data

Every field above is a number, a string, an array, a dictionary of those, or a record whose
fields are those: there are no closures, no node paths and no engine handles in a `SimState`.
That is what makes a wave-boundary save additive rather than a restructure (D4): a
`to_dict()` / `from_dict()` pair over these fields is mechanical, and the two content
references (`run_def`, `threat_def`, `boss_def`) are recovered from `run_id` and
`threat_tier` rather than stored. What a save still needs is the pool contents and the
`card_defs` table's identity check, both of which are a version number away, not a redesign.

### 7.2 Determinism rules

- One `RandomNumberGenerator` on the state, seeded at run creation from the run's seed.
- No wall clock, no frame delta other than the fixed step, no `await`.
- No `Dictionary` iteration where order affects the result; use sorted `Array` of ids.
- Entity ids are integers from a monotonic counter, never pointers or instance ids.
- The event log is append only and never reordered.
- A run is replayable from `(run_id, threat_tier, deck, seed, input timeline)`. The bench
  asserts this by running the same seed twice and comparing a state hash (the events plus
  every live enemy's kind, position and health each frame), and asserts that two different
  seeds hash differently, so a hash that ignores the generator cannot pass as evidence.

### 7.3 Where randomness is allowed

Six sites, and only these:

1. `place_props`: prop angle, radius, rotation, scale.
2. `pick_enemy_kind`: the kind roll for a spawn.
3. `spawn_enemy`: spawn angle.
4. `enemy_stats`: the speed jitter `0.9 + rng * 0.25`.
5. `kill_enemy`: coin scatter angle and speed.
6. `draw_hand` (`Cards.draw`): the weighted pick and the "avoid already taken" filter. The
   guarantee is not a second roll: the hand is filled one card at a time and the first slot
   takes from the untaken pool when one is left, so the order of the remaining slots does not
   change the guarantee, only which cards follow it.

A body raised by `raise_dead` (`Waves.spawn_raised`) draws site 4 through the ordinary spawn stats and no
spawn angle, so it adds no site. `disable_tower`, `leech`, `dive_tower` and the sapper draw nothing.

A seventh site is a documentation change in this section plus a bench case. A reroll draws
again through site 6, so its price and the hand size are the only levers on how much a run's
cards cost; the reroll itself adds no randomness of its own.

One trap worth naming, because it silently breaks the bench: `stats.gd` records the wave's
enemy hp and value, and the prototype did that by calling `enemy_stats()` again, which also
rolled the speed jitter. In this port the pure part (`hp_for_wave`, `value_for_wave`) is
separate from `enemy_stats`, so logging cannot advance the gameplay RNG.

### 7.3 Debug hooks

`?wave=N` on the web page, or `--wave N` on the command line, starts a run at wave N instead of
wave 1 (`Game.jump_to_wave`, read once at run start by `Game._debug_start_wave`). The run is set up
as if wave `N-1` had just ended, so the next step starts wave N the ordinary way; it grants no
coins, so it is a way to look at a run and not a way to win one. The offers of the waves it flies
over are behind it (`Game.offers_passed` sets `offer_index`), so a jump to wave 6 owes the wave 6
hand rather than a wave it has already passed. It exists so a screen that only appears later, the
card offers at waves 2, 6 and 9, can be reached in a browser without playing to it.

`?offer=1` on the web page, or `--offer` on the command line, opens a card hand at run start
(`Game.open_debug_offer`), so the sheet can be captured and tapped with no wave to clear. The hand
is the run's own, out of the run's own generator, and the offer the run would have owed next is
left owed, so a run opened this way still gets its offers in order.

Both ship in the web build. Both are read once, at run start, by one reader (`Game._debug_int`),
which takes `--key=N` or `--key N` from the command line and `?key=N` from the page.

### 7.4 The bench

`tools/bench_runner.gd` runs headless:

```
godot --headless --path . --script tools/bench_runner.gd -- \
    --runs 6 --steps 200000 --difficulty normal --seeds "2026,777,1234,424242,99,31415" --threat 0 --run threat
```

It creates a state, drives it with `Sim.step(state, 1.0 / 60.0, dir)` and `SimAutopilot`
until the run ends, and writes the counters on the whitelist in `bench_runner.gd` (per run:
seed, difficulty, ticks, sim time, wave, waves logged, outcome, castle hp, earned by source,
spent by pad type and by reroll, kills by source, base damage, spawned by kind, bosses,
whether the final boss died, offers, rerolls, cards taken, buildings, helpers, towers, the
replay hash, and the timing). Output goes to `bench-out/<timestamp>.json`, one file per
invocation. `--run` picks the `RunDef`, so the bench plays any mode in `data/runs`.

A case runs on its own: `--case <id|path>` loads `tests/bench/cases/<id>.json`, plays the case's
deck at each of its levels and every seed, and plays the reference beside it (the same seeds and
tier with no deck, or whatever the case names in `reference_deck`), then prints the wave each side
reached and the castle health it ended on, seed by seed. A case is judged per seed and not on the
median: on a seed where both sides reached the same wave the number to compare is the share of the
castle that survived, and a seed may end up to `within_hp` of that share below its reference (a tenth
by default, looser per case when a card states a cost), while on a seed where the waves differ the
only honest comparison is won against lost, so
a case may not turn a reference win into a loss. A level fails when any seed does and the case fails
when any level does: exit 0 pass, 1 one out, 2 the case cannot run at all. The median is still
printed because it is the shape of the run, but it is not the verdict: runs on this bench are
bimodal, ending at 8 to 10 waves or at 20, so a median taken across the cliff says nothing about
any single seed. The castle comparison is a share and never a number of points, because a card may
change the castle's own maximum: bloodPact ends on 40 of 40, a full castle, where its reference ends
on 66 of 75, and raw health would read the first as a nine point regression. A case that names a tier with no
`ThreatDef` gets the 2: the simulation logs the missing tier and falls back, and a bench number
taken off the wrong tier is worse than no number. A case may also name `hero` and `hero_level` for
a per-hero fit, and `steps` to shorten a run. A case may name a `share` block, `{field, max, min}`,
and the runner then reads that spend field off every run of the case as a share of what the run
earned: it fails when the worst run is over `max` and, when `min` is above zero, when the lowest is
under it. `tests/bench/cases/tool_spend.json` is the 8% tool ceiling; the per-tool 3.5% to 7% band
is the same block with the tool's own field once the five tools land (T10.2). A case may name
`tools`, the only tool ids its runs may buy: five tools in one run cannot each sit inside a band
the whole lot has to share under one 8% ceiling, so the bench reads one tool's price at a time.

A case says what it measured. It names itself by its `card`, else by the `tools` it holds, else by
its own `name`, and a case that states none of the three is refused with exit 2 rather than printed
green under an empty name. A case that runs one level never compares anything, so a single-level
case must state a `single_level` reason: that is right for a tool's price band and for a mechanic
and wrong for a card, and the case says which it is instead of the runner guessing. `--check-cases`
reads every file in `tests/bench/cases/` against those two rules and exits non-zero on the first
one that breaks them; it is the check to run before a sweep, because a case that prints green
without naming itself or without a second level is worse than a case that is missing.

Every case can also be played once, on its own, to see that it runs at all: `bench_smoke.gd --case
<id|path> [--steps N]` loads the case, plays its deck at each level it names with the case's first
seed, and exits 0 when every level played, 2 when the case cannot run (no ThreatDef for its tier,
an unreadable file). It is deliberately one case per process, so a case that dies takes only itself
down and the shell loop over `tests/bench/cases/*.json` can attribute the failure to the file. It
checks that a case runs and throws nothing; `bench_runner --case` is what checks what its median
is, and the two are not a substitute for each other.

`sim/autopilot.gd` is the prototype's own dev autopilot, ported: walk to the enemy closest
to the castle and stop at 80% of sword range, collect every coin and table instantly, buy the
cheapest affordable plot up to five times a tick, buy whatever tool it can afford once a tick,
leave a repair alone until the castle is under 60%. On a card offer it takes the left card through `Cards.pick`, the same call the
card sheet makes, and never rerolls. It is bench-only and never called by the game: `render/world.gd` exports `autopilot := false`
marked "Tools only", no shipped scene sets it true, and the game's hero is the touch stick. A bug here is a measurement bug, and
the fix for one is a bench re-bake, never a gameplay change.

Its chase ranking used squared distance from the world origin until 2026-12-05. The castle sits at (60, 60) and enemies spawn on a
ring around it, so that ranking scored the enemy at the castle highest of all and sent the hero to the southwest arc; because the
target is whatever enemy is alive, a stronger turret killed a different subset and moved the hero, which made a card that buffs the
castle read as a card that loses the run. It now ranks from `base_x` and `base_y`, which is what the comment always claimed.

**E2's recording, kept as history.** Before E4 a run had no last wave, so the bench played
until the castle fell and the medians could be compared with the prototype's endless runs.
That is the recording `tests/fixtures/autopilot_medians.json` holds: 6 seeds per difficulty,
prototype first and this port second, cards off.

| Difficulty | Prototype median wave | Port median wave |
|---|---|---|
| Normal | 36 | 35 |
| Hard | 33 | 31 |
| Nightmare | 23 | 24 |

A 20-wave run cannot reproduce those numbers, and inventing an endless mode to keep them
would be a second run structure. What E4 records instead is the tier 0 clear rate the bible
asks for (6.4: 95% autopilot). Six seeds, `--run threat --threat 0 --steps 60000`, 6 wins of
6, 20 waves logged in each, 4 bosses killed in each (three mini bosses and the final one),
6 offers opened and 0 cards taken because `data/cards/` is empty until E8. A full run costs
about 40,000 steps, 381 to 420 us per step on a single slow vCPU, and pays 7,021 to 7,958
coins, against the bible's estimate of 7,183.

The bench is the only accepted evidence for a balance change, and it runs before the first
playable build exists, because the curve has to be right before content is built on it.

### 7.5 The run: waves, bosses and offers

A run is assembled at `Sim.create` from three resources (5.10): the `RunDef` names the mode
and its wave structure, the tier's `ThreatDef` its health multiplier, and that tier's
`BossDef` the thing standing on the last wave. The structure is copied onto the state, so a
step reads an int and never a resource.

- **Waves.** `waves_total` is the last wave; the clock never invents a wave past it. A wave
  fully cleared gets `wave_break_time` of quiet and a small heal, as it always did.
- **Bosses.** `mini_boss_waves` spawn the tier boss at `mini_boss_hp_mult` (x3) with no
  mechanic; `boss_wave` spawns it at `boss_hp_mult` times the boss's own `hp_mult`, and that
  kill is the win condition. A boss spawn draws the spawn angle and no speed jitter, which
  is the prototype's order for a boss.
- **End states.** `outcome` is `win` when the final boss dies and `loss` when the castle
  falls; either way the wave it ended on gets its `WaveLog` row. A run that is over does not
  step.
- **Offers.** After each wave in `offer_waves`, `Cards.open` draws a hand of
  `Balance.hand_size` out of the deck: one card the run has not picked yet, no card twice, no
  card at its stack limit, weighted by `rarity_weight` and by `level4_draw_weight` once a card
  reaches `hero_passive_level`. The hand pauses the run (`Sim.step` returns early) until
  `Cards.pick`, and `Cards.reroll` charges `reroll_base + wave` times `reroll_mult` per
  reroll already taken on that hand, out of the run's coins. The wave log row for the wave an
  offer followed records the offer and the pick, which is why `wave_logged` exists: the run
  resumes at the same wave boundary and must not log that wave twice.

The bench and the game come through the same functions: `SimAutopilot.resolve_offer` and
`Game.pick_card` both call `Cards.pick`.

---

## 8. The seams

Every row is a content addition that needs no `.gd` change. This table is the promise the
architecture makes, and the review checklist enforces it.

| To add | You create | You do not touch |
|---|---|---|
| A card | `data/cards/<id>.tres`, 2 translation rows, 1 icon, 1 bench case | any script |
| A hero | `data/heroes/<id>.tres`, a `.tscn`, 1 icon, 2 translation rows | any script, if it uses an existing weapon and perk kind |
| An enemy | `data/enemies/<id>.tres`, a `.tscn`, 1 icon, 2 translation rows | any script, if it uses an existing behaviour kind |
| A boss | `data/bosses/<id>.tres`, a `.tscn`, 1 icon, 2 translation rows | any script, if its mechanic kind exists |
| A tower | `data/towers/<id>.tres`, 7 level scenes, baked meshes, 1 icon | any script, unless it needs a new targeting rule |
| A tool | `data/tools/<id>.tres`, 1 icon, 2 translation rows | any script, if its effect kind exists |
| A threat tier | `data/threats/tier_<nn>.tres`, its boss and enemy | any script |
| A run ("chapter") | `data/runs/<id>.tres`, a `data/pads/<id>.tres` if the ring differs | any script |
| A pad layout | `data/pads/<id>.tres` | any script |
| A language | a new column in `strings.csv`, a locale entry in `settings.gd` | any screen |
| A UI string | one row in `strings.csv` | any script, if the key is new |

The seams are the resource class boundary and the effect field registry. Everything else is
machinery that reads them.

---

## 9. Worked example: a new card, end to end, data only

Target: add a card, `Frost Arrow`, archery family, rare, one stack, unlocks at tier 4, slows
what the archers hit.

**Step 1. Check the effect exists.** `archer_slow` is in `effect_fields.gd`, mode `add`,
unit fraction, read by `enemies.gd`, no cap. No code needed.

**Step 2. Write the resource.** `data/cards/frost_arrow.tres`:

```
[gd_resource type="Resource" script_class="CardDef" load_steps=3 format=3]

[ext_resource type="Script" path="res://sim/data/defs/card_def.gd" id="1"]
[ext_resource type="Script" path="res://sim/data/defs/card_effect.gd" id="2"]

[sub_resource type="Resource" id="CardEffect_1"]
script = ExtResource("2")
field = &"archer_slow"
mode = 0
l1 = 0.10
l7 = 0.16

[resource]
script = ExtResource("1")
id = &"frostArrow"
family = 0
rarity = 1
max_stacks = 1
unlock_tier = 4
name_key = "card.frost_arrow.name"
desc_key = "card.frost_arrow.desc"
icon_path = "res://assets/icons/cards/card_frost_arrow.png"
level_scaling = 0
effects = Array[ExtResource("2")]([SubResource("CardEffect_1")])
```

**Step 3. Two translation rows** in `data/i18n/strings.csv`:

```
card.frost_arrow.name,Frost Arrow,Flecha de Escarcha
card.frost_arrow.desc,Archer hits slow the target by 10% for 1.5 s.,Los impactos de arquero ralentizan al objetivo un 10% durante 1,5 s.
```

**Step 4. The icon.** `assets/icons/cards/card_frost_arrow.png`, 256x256, per
`docs/ASSETS.md`.

**Step 5. A bench case.** `tests/bench/cases/frost_arrow.json`: deck with `frostArrow` at
level 1 and 7, threat 4, 3 seeds, assert the run's wave log shows slowed enemies, and that no seed
ends below its reference on the share of the castle that survived where the two reached the same
wave and no seed turns a reference win into a loss.

**Step 6. Run the checks.**

```
godot --headless --script tools/check_data.gd
godot --headless --script tools/bench_runner.gd -- --deck frost_arrow --threat 4 --runs 6 --seed 1
```

Both pass, and the commit message carries the bench line. The diff contains no `.gd` file.
That is the whole cost of a card.

**What the same card would cost if `archer_slow` did not exist:** a schema change. Add
`archer_slow` to `effect_fields.gd` (mode, unit, consumer, cap), add the field read in
`enemies.gd` speed calculation, add validation V5 coverage automatically through the
registry, add a bench case, add a row to the schema changelog. About half a day, and it is
the only kind of change that touches code.

---

## 10. Second example: a new run

A new run is `data/runs/endless_depths.tres` plus, if the ring differs,
`data/pads/depths_ring.tres`:

- `waves = 20`, `modifier_source = escalating_floor`, `threat_tiers = [0..10]`.
- `reward` inherits `Balance` defaults except the floor multiplier.
- `starting_build = []`, `starting_coins = 0`.

No code. The run select screen lists `Data.ids("runs")` and shows what `RunDef` says. If the
mode needs a rule that is not a field (for example "the floor's modifier persists"), that is
one field on `RunDef` and one branch in `Game`, and it is a schema change with a changelog row.

---

## 11. Render, UI and services boundaries

**Render.** `world.gd` owns pools. `units.gd` maps `enemy.id` to a `Node3D` and syncs
transform, animation state and health bar. `labels.gd` uses `Label3D` with
`billboard = BILLBOARD_ENABLED`, `fixed_size = true`, `no_depth_test = true` and writes only
when the value changed, which is the prototype's own rule and still saves work at 200 labels.
Scenery is one `MultiMeshInstance3D` per species per angular sector (12 sectors, 3 species),
so frustum culling drops most of the forest. Coins are one `MultiMeshInstance3D` with
`visible_instance_count` set per frame. Enemies are pooled scenes with an on screen cull,
because Godot has no instanced skinned mesh; measure with
`Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` before optimising anything else.

**One place chooses a model.** Every mesh in the world comes from `render/stand_ins.gd`: enemy,
tower, prop, pad, coin, castle, hut, kennel, helper, shot and hero. It asks the data first
(`EnemyDef.scene_path`, `TowerDef.level_scenes`, `TowerDef.baked_meshes`) and falls back to a
merged primitive when the file is not there, which is the state the art gate leaves it in. So the
art drop is a swap inside that one file: point the data paths at the models, or change the
fallback, and no call site in `world.gd`, `enemy_pool.gd` or `scenery.gd` is touched. Towers keep
their bake: `tools/merge_static.gd` writes `assets/baked/tower_<type>_<level>.res` from the source
scene, `StandIns.tower_mesh` prefers it when present, and the bakes are reproducible build output
rather than committed art.

**Camera.** A `Node3D` rig at the player position, `lerp` at `delta * 6`, a `Camera3D` child
at local `(12, 14, 12)` looking at the rig, `PROJECTION_ORTHOGONAL`,
`size = 2 * max(6.5, 5.2 * h / w)` recomputed on `size_changed`, `keep_aspect = KEEP_HEIGHT`.
Same 45 degree yaw and 39.5 degree elevation as the prototype, so the framing transfers.

**UI.** A `CanvasLayer` with a `SafeArea` `MarginContainer` reading
`DisplayServer.get_display_safe_area()`, scaled with the viewport, with a 48 unit floor on a
device and 12 elsewhere, so a notch cannot cover the wave counter and a gesture bar cannot cover
the build button. Inside it one `Control` holds the five screens: `Hud`, `TouchStick`, `TapInput`,
`CardSheet`, `Title`, `RunEnd`. `ui/ui_kit.gd` is the only place a colour, a font size or a
stylebox is written and `ui/loc.gd` the only place a string is looked up; `UiKit.used_keys` records every key a screen asked for at run time, and every label on the five
screens `tools/ui_shot.gd` renders reads real text, so no screen is asking for a key that is not
in `data/i18n/strings.csv`.

The screens read `Game.state` and the autoload's signals, never the simulation: `run_started` and
`run_abandoned` mount and clear the board, `offer_opened` opens the sheet, `run_ended` shows the
score, and every intent goes back through `Game` (agents.md 3). The HUD writes a label only when
the number behind it changed and counts the writes, so a test can hold the budget.

The stick's base is fixed at `(150, height - 150)`: a press sets where the drag started, never
where the ring is drawn, which is the difference between the prototype's stick and one that chases
a thumb. `TapInput` turns a press that lifted without moving into a build intent through
`Game.tap_pad`, matching the tap to the nearest plot within 44 px. The card sheet is a bottom
sheet at 42% of the screen height, not a modal, with a 12 s auto pick of the left card, slid in
with `Control.offset_transform_*` (4.7) so the container layout does not fight the animation.
`project.godot` locks the window to portrait (`display/window/handheld/orientation = 1`), which
supersedes the port plan 3.2's "do not lock landscape": T6.4 is newer, and a one-handed layout has
no meaning on a landscape phone.

**Services.** (T13.1 landed as `services/profile.gd`, `profile_store.gd` and `rewards.gd`: the
profile is a plain `Profile` held by `Services`, written atomically by `ProfileStore`, and a run is
banked once from `Game` when it ends. The design is `docs/META.md`. The paragraph below is the
original plan; the file names differ.) `save.gd` writes `user://profile.json` (gold, copies, levels, unlocks, deck,
schema version) and `user://run.json` (a run in progress, wave boundaries only, with the seed
and the wave number). Save on `NOTIFICATION_APPLICATION_PAUSED`, on
`NOTIFICATION_WM_CLOSE_REQUEST`, and at every wave end. `leaderboard.gd` keeps the Supabase
URLs and headers of the prototype; `telemetry.gd` keeps the row shape and uses
`JavaScriptBridge.eval("navigator.sendBeacon(...)")` on web for the closing event.

---

## 12. Performance budget

| Budget | Value | Where it is enforced |
|---|---|---|
| Frame time, mid range Android | 16.6 ms at 60 fps | `Engine.max_fps = 60`, measured on device |
| Draw calls | at or under the prototype's 120 to 600 | `Performance` monitor, P2 acceptance |
| Enemies on screen | 60 to 90 animated, culled off screen | `Perf.max_pooled_enemies` |
| Shadow atlas | 1024, one split | `Perf.shadow_atlas_size`, and `project.godot` until E3 lands |
| Audio voices | 14 pooled, and a minimum gap per sound that is data (`AudioDef.cues`, the prototype's 8 ms for a sword swing up to 300 ms for a heal) | `Sfx` |
| Web pck | under 14 MB after Brotli | CI reports the size on every deploy |

The web build is the tightest target, because single threaded means physics and rendering
share one thread. The simulation must stay under 2 ms per step at wave 20; the bench reports
step time alongside the wave log.

---

## 13. Testing

| Test | What it proves | Runs |
|---|---|---|
| `tools/check_data.gd` | every rule in section 6.2 | CI, every push |
| `tests/test_determinism.gd` | same seed, same state hash, twice; two seeds, two hashes | CI |
| `tests/test_card_mods.gd` | caps hold, level scaling applies, no card exceeds its cap | CI |
| `tests/test_waves.gd` | curve values at waves 1, 10, 20 match the bible's tables | CI |
| `tests/test_audio_map.gd` | every manifest sound exists at its stated length and format, every event has a cue, the buses are the prototype's, and sixty deaths stay inside the voice pool | CI |
| `tests/test_settings_persistence.gd` | the four settings survive a restart, an unknown language falls back, the battery saver moves the frame budget, and a switch on the screen reaches the file | CI |
| `tests/bench/cases/*.json` | each content item does something measurable | bench, before merge |
| Export smoke test | the web build boots to the title screen | CI after export |
| `tools/perf_probe.gd` | draw calls per entity, per frame CPU, the load hitch, frame time at both reference viewports | manual, before a perf change and on the device floor |

The numbers in `docs/PERF.md` are what the probe printed on the day it was written. A change to
the spike, the world or the pools updates them in the same PR.

---

## 14. What this architecture deliberately does not do

- No ECS. The systems are seven functions over typed arrays, in a fixed order. An ECS would
  hide the order the balance depends on.
- No event bus inside the simulation. One event array, drained once per frame.
- No runtime asset loading. Everything is imported at build time.
- No C#. It cannot export to the web.
- No second level ladder on towers in the meta. Towers already have seven levels inside a
  run, and a second ladder on the same object is the multiplicative pile that breaks the
  game.
- No scripting language for content. Content is data, not code. A card that needs logic
  beyond a field is a schema change, reviewed as code.
