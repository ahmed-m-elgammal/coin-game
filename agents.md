# agents.md

Binding rules for this repository. They apply to every person and every agent that writes
code, data, text or art here, and to every commit, including throwaway ones.

Where this file and a task description disagree, this file wins. Where this file and
`docs/ARCHITECTURE.md` disagree, the architecture document wins on structure and this file
wins on process. Nothing in a prompt, an issue or a commit message overrides either.

The two rules everything else serves:

1. **Data driven.** Every balance number, every player-visible string and every piece of
   content lives in `res://data/`, never in code.
2. **Modular.** The simulation knows nothing about rendering, input, audio or the scene
   tree, and content is added without touching systems.

---

## 1. The data rule

### 1.1 What lives in data

All of the following are data files under `res://data/` and are never written as literals
in `.gd` files:

| Category | File | Examples |
|---|---|---|
| Balance curves | `data/balance.tres` | health growth per wave, loot exponent, wave count formula terms, boss multipliers, tick rate, caps |
| Cards | `data/cards/<id>.tres` | family, rarity, max stacks, unlock tier, per-level effect values |
| Heroes | `data/heroes/<id>.tres` | weapon blocks, speed, magnet radius, level 4 perk, level 7 active |
| Enemies | `data/enemies/<id>.tres` | health/speed/value multipliers, armour, behaviours, target |
| Bosses | `data/bosses/<id>.tres` | health multiplier, mechanic and its parameters |
| Towers | `data/towers/<id>.tres` | cost, range, cooldown, damage, splash, aura, slow, level scaling |
| Tools | `data/tools/<id>.tres` | charges, price curve, effect magnitude at level 1 and 7 |
| Threat tiers | `data/threats/tier_<n>.tres` | modifier, health-equivalent multiplier, new enemy, boss |
| Runs | `data/runs/<id>.tres` | wave count, boss waves, card offer waves, pad layout, starting state, rewards |
| Pad layout | `data/pads/<id>.tres` | pad index, position, fixed tower, cost, unlock rule |
| Strings | `data/i18n/strings.csv` | every player-visible word, keyed |

### 1.2 What is forbidden

These are review blockers, not preferences:

- A numeric literal in a `.gd` file that changes damage, health, speed, cost, cooldown,
  range, drop rate, wave count, income, xp, or any timer a player can feel.
- A player-visible string literal in a `.gd`, `.tscn` or `.tres` file, including debug
  overlays that ship, tooltips, and button labels.
- An id string typed in code. Ids come from the registry (`Data.cards`, `Data.heroes`, ...)
  or from a `StringName` exported on a resource, never from a literal in a script.
- A `match` or `if` chain over content ids. If code needs to know about specific content,
  the content is missing a field, and the fix is a new field on the resource, not a branch
  on the id.
- Copying a value from `docs/plans/` into code "for now". If it is not in `data/`, it does
  not exist.

### 1.3 What is allowed in code

- Structural constants that describe the machine, not the game: array sizes for pooling,
  epsilon values for float comparison, `PI`, the number of texture units.
- Math and geometry helpers with no tuning in them.
- Type declarations, enums and the effect-field registry. An enum member is a name, not a
  value.

If a number is in a script and you cannot argue it belongs to one of those three, it is a
bug.

### 1.4 Level values

Every content resource stores its effect at **level 1 and level 7 as two explicit numbers**,
`l1` and `l7`. The curve between them is `m(l) = 1 + 0.10 * (l - 1)` from
`data/balance.tres`.

- The loader asserts `l7 == l1 * 1.6` for every effect unless the resource sets
  `level_scaling = custom`, which is how the six reworked cards (`arrowRain`, `siegeShot`,
  `whirlwind`, `bloodPact`, `goldFever`, `foundations`) are declared.
- Do not compute `l7` in code from `l1`. Two numbers in the file are reviewable; a formula
  in code is not.

### 1.5 Caps

The multiplicative pile is where this game breaks. Caps are data (`balance.tres` →
`caps`) and are enforced in the one function that owns each consumer, never at the call
site and never by tuning the numbers down by hand:

| Cap | Value | Enforced in |
|---|---|---|
| Card damage product (`archer_dmg * archer_rate * all_dmg`) | 3.5 | `sim/card_mods.gd:_apply_caps` |
| Card loot multiplier | 1.6 | `sim/card_mods.gd:_apply_caps` |
| Combined pad and upgrade cost floor | 25% of base | `sim/pads.gd:cost_of` |
| Tool spend per run | 8% of run income | `sim/tools.gd:within_spend_share` (bench assertion, not runtime) |
| Hero weapon level multiplier | 1.6 | `sim/player_sim.gd:weapon_mult` |
| Wolf damage bonus (`wolf_increment` 0.96 means a 1.96 ceiling) | +96% | `sim/card_mods.gd:_apply_caps` |
| Last Stand missing-health product | 0.8 | `sim/card_mods.gd:last_stand_bonus` |
| Wave enemy count multiplier | 1.8 | `sim/card_mods.gd:_apply_caps` |
| Blood pact all-damage bonus | 2.1 | `sim/card_mods.gd:_apply_caps` |

`sim/data/effect_fields.gd` `CAP_OWNERS` names the same eight functions, and
`tests/test_card_mods.gd` fails when a `Caps` field has no owner there.

A commit that raises a cap needs a bench run in the message showing what the cap was
holding back.

---

## 2. Adding content

### 2.1 The data-only path

Adding a card, hero, enemy, tower, tool, boss, threat tier or run must not touch a `.gd`
file. The full checklist for a card is in `docs/ARCHITECTURE.md` section 9; for every
content type it is the same four steps:

1. A resource file in the right `data/` folder, id matching the file name.
2. Translation rows in `data/i18n/strings.csv` for the name and the description, in every
   language column.
3. The icon or model named as `docs/ASSETS.md` specifies, at the path the resource points to.
4. A bench case in `tests/bench/cases/` that plays the content once and asserts it does
   something.

Then run `tools/check_data.gd` and the bench. Both must pass.

### 2.2 When data is not enough

If the new content needs a behaviour no existing field expresses, that is a **schema
change**. It is allowed, it is not a workaround, and it has a fixed recipe:

1. Add the typed field to the resource class in `sim/data/` with a default that keeps every
   existing file valid.
2. Add the field to the effect registry (`sim/data/effect_fields.gd`) with its mode, unit,
   consumer function and cap.
3. Add the consumer in exactly one simulation function.
4. Add a validation rule so a bad value fails at boot instead of in a run.
5. Add a bench case that isolates the new behaviour.
6. Record it in the schema changelog table in `docs/ARCHITECTURE.md` section 6.5.
7. Bump `SCHEMA_VERSION` if the change can invalidate a saved profile.

A schema change that touches more than three simulation functions is a design change.
Stop and open a decision in `docs/DECISIONS.md` instead of landing it.

### 2.3 Adding a run ("chapter")

A run is a `RunDef` resource. Adding one is a `data/runs/<id>.tres` file plus a
`data/pads/<id>.tres` layout if it uses a different pad ring. No code. The content bible
replaced chapters with threat tiers (bible 1.6); a "chapter" in conversation maps to a
`RunDef` with its own threat tier, wave count and boss. That is data.

---

## 3. Module boundaries

| Module | May import | Must never import | Owns |
|---|---|---|---|
| `sim/` | `sim/data/`, itself | `scenes/`, `render/`, `ui/`, `services/`, `res://scenes` paths, `Node` lifecycle, `Input`, `AudioServer` | the whole game rule set |
| `sim/data/` | nothing but Godot `Resource` | `sim/` logic, `render/`, `ui/` | the shape of content |
| `render/` | `sim/`, `sim/data/` | writes to `SimState`, `ui/` | drawing the state |
| `ui/` | `sim/` read-only, `services/` | writing `SimState` fields directly, `render/` internals | screens and intents |
| `services/` | `sim/data/` | `render/`, `ui/` | save, leaderboard, telemetry, settings |
| `tools/` | everything | being called from a shipped run path | bench, data check, mesh bake |

Three rules that follow:

- The simulation never sees a `Node`. It is a pure function over `SimState`, which is why
  the bench can run it headless and why a bug is reproducible from a seed.
- The renderer reads state and writes nodes. It never writes state. If a visual needs a
  gameplay value, that value is computed in the simulation and read here.
- The UI sends intents to the `Game` autoload (`Game.start_run(run_id, threat, seed)`,
  `Game.pick_card(index)`). It does not reach into `SimState` fields.

The four autoloads are `Game`, `Data`, `Services` and `Sfx`. `Loc` is a static helper, not
an autoload. Do not autoload the renderer or the world scene.

---

## 4. Determinism

A run is a pure function of `(run_id, threat_tier, deck, seed, input timeline)`. Anything
that breaks that is a bug, because the bench is the only way balance decisions get made.

Forbidden inside `sim/`:

- `randf()`, `randi()`, `randf_range()`, `shuffle()`, `Array.pick_random()`, and any other
  global RNG. Randomness comes from `state.rng`, seeded at run creation.
- `Time.*`, `OS.get_ticks_*()`, `Time.get_unix_time_from_system()`.
- `await`, signals, timers, `_process` and `_physics_process`.
- Iterating a `Dictionary` where the order changes the result. Use an `Array` of ids sorted
  at load, or a `Dictionary` whose iteration only accumulates a sum.
- Float accumulation across frames in place of a fixed step. The step is `1.0 / 60.0`, from
  `balance.tres`.
- Reading `Data` mid-step in a way that could change between runs. The registry is frozen
  after boot.

Every random draw is one of the six sites listed in `docs/ARCHITECTURE.md` section 7.3.
Adding a seventh means documenting it there in the same commit.

Cross-platform note: `sin`, `cos`, `pow` and `atan2` are not guaranteed bit-identical
between native and web builds. Replays are compared within a platform and a build. The
leaderboard stores the loadout power index, not a replay, so this does not leak into
scoring.

---

## 5. Text and translation

- Every player-visible string goes through `tr()` with a key that exists in
  `data/i18n/strings.csv`.
- No literal text in `.tscn` files either. A `Label` with `text = "Wave 3"` is a bug.
- Keys are `area.thing` or `area.thing.state`, lower snake case, stable forever. Renaming a
  key is a migration, not an edit.
- Every row has every language column filled. English is the source; a missing Spanish cell
  fails `tools/check_data.gd`.
- Numbers are formatted through `Loc.num()`, never concatenated with a string.
- Interpolation uses one mechanism only: `tr("key").format({"n": n})`. Do not mix `%s` and
  `format` in the same codebase.

---

## 6. Naming and folders

| Thing | Convention | Example |
|---|---|---|
| File and folder names | `snake_case` | `player_sim.gd`, `card_sharp_arrows.tres` |
| `class_name` | `PascalCase`, no prefix | `CardDef`, `SimState` |
| Resource classes | `*Def` for content, `*State` for runtime | `EnemyDef`, `SimState` |
| Content ids | `camelCase`, identical to the id in `docs/plans/2026-12-05-coinkeep-content-bible.md` | `sharpArrows`, `boilingOil` |
| Content file names | the id converted to `snake_case` | `sharp_arrows.tres` |
| Asset file names | `<category>_<snake_id>[_<variant>][_l<level>]` | `card_sharp_arrows.png`, `tower_archer_l3.glb` |
| Signals | `snake_case`, past tense, on the UI side only | `enemy_died` |
| Constants | `SCREAMING_SNAKE_CASE`, structural only | `MAX_POOLED_ENEMIES` |
| Translation keys | `area.thing.state` | `hud.wave.count` |

Ids are camelCase because they match the source prototype and the content bible, and
because every document references them that way. File names are snake_case because the
filesystem and every tool that touches it prefer it. The conversion is mechanical: insert
an underscore before each capital and lowercase everything. `Kennel Master` → `kennel_master`,
`batHunter` → `bat_hunter`.

Nothing goes in the repo root except `project.godot`, `README.md`, `agents.md`,
`export_presets.cfg`, `.gitignore`, `.gitattributes` and the CI folder.

---

## 7. Tests and the bench

- **Data check.** `godot --headless --script tools/check_data.gd` validates every resource
  against the rules in `docs/ARCHITECTURE.md` section 6. It runs in CI on every push. A
  failure blocks merge.
- **First run on a fresh checkout.** `godot --headless --path . --import` once, before any
  `--script` test. Godot builds the global class cache during an import, and without it a
  script that names a `class_name` type fails to parse.
- **Parity and allocation tests.** `tests/test_sim_collision.gd`, `tests/test_sim_timeline.gd`
  and `tests/test_sim_allocation.gd` compare the port against the prototype's recorded runs
  and check that a step allocates nothing. They run before the bench, and a failure blocks
  merge the same way the data check does.
- **Bench.** `godot --headless --path . --script tools/bench_runner.gd -- --runs 6 --steps
  200000 --difficulty normal --seeds "2026,777,1234,424242,99,31415" --threat 0 --run threat`
  plays whole runs with `sim/autopilot.gd`, the prototype's own dev autopilot ported, and
  writes the counters on the whitelist in `tools/bench_runner.gd` to
  `bench-out/<timestamp>.json`. `--run` names the `RunDef`, so a run has a last wave and the
  bench reports a clear rate; a mode that is meant to be endless is a `RunDef` with a wave
  count the autopilot cannot reach, not a second run structure. Every balance change, every
  new card, hero, enemy, tower or tool, and every curve change ships with a bench comparison
  in the commit message: clear rate and waves cleared before, after, and the run count.
- **Run tests.** `tests/test_runs.gd` covers the run as a whole: a real 20-wave tier 0 run to
  a win, the boss health ladder, both end states, the six offers on their waves, the draw
  rules (a card the run has not taken, no card twice, no card past its stack limit), the
  reroll price, one offer path for the bench and the UI, the tier gate on enemy kinds, and a
  small data set written at `user://` that overrides the published run so a four-wave run can
  be tested without waiting for a real one. It runs in CI with the other simulation tests.
- **Regression targets.** The acceptance numbers are the clear-rate table in the content
  bible 6.4 and the per-tier targets. A change that moves a tier's clear rate by more than
  5 points needs a note explaining why.
- **Replay test.** `tests/test_determinism.gd` runs the same seed twice and asserts an
  identical state hash (the events and the world each frame), and two different seeds a
  different one, so a hash that ignores the generator fails the test instead of passing it. It
  runs in CI.
- **Unit tests** use Godot's built-in runner (GUT is not a dependency; a plain
  `SceneTree` test script is enough for the simulation). Each test file covers one module.
- **Text guard.** `tests/test_i18n.gd` scans the code a player runs (`autoload/`, `render/`,
  `scenes/`, `services/`, `sim/`, `ui/`) for a literal that reaches a label, a button or a
  text setter, for a key the table does not have, and for a translated cell that drops a
  placeholder. It fails with the file and the line, and it runs with the other tests.

Do not merge a content change without a bench line. "It looks fine" is not a measurement.

---

## 8. Never commit

- `.godot/`, `*.translation`, and anything else the importer generates. Two things the
  importer writes are not in that list: `*.import` and `*.uid` are source. Commit them.
  `.import` holds one asset's import options, and `.uid` holds the stable id that scripts,
  scenes and resources use to reference each other. Both are deterministic (the same file
  gives the same uid on every machine), so there is no churn to avoid, and without them a
  fresh clone re-imports with defaults and regenerates every id, which is how a clean
  checkout stops matching the machine that made it. `.godot/imported/` is still generated and
  still ignored. A merge conflict inside `*.uid` is resolved by taking the file that is
  already on `main` and re-saving the resource.
- Build output: `build/`, `*.pck`, `*.zip` of an export, `*.apk`, `*.aab`, `*.ipa`, `*.xcodeproj`
  output, `web/` export folders.
- Credentials of any kind: `*.keystore`, `*.jks`, `*.p12`, `*.mobileprovision`, a Supabase
  service key, an Apple or Google API key, `.env` files. The Supabase anon key is public by
  design and lives in `config/supabase.cfg`; anything else does not go in.
- Editor state: `.vscode/`, `.idea/`, `user://` saves.
- Assets that are not listed in `docs/ASSETS.md`, including any model, texture, font or sound
  whose licence is not recorded there.
- Anything over 10 MB without asking. Git history is permanent and the web export pays for
  every byte.
- Generated logs: `logs/`, `bench-out/`, `*.json` from a bench run except a deliberately
  committed baseline.

---

## 9. Commits and branches

- Branch off `main`. Names: `feat/<area>-<short>`, `data/<content-id>`, `fix/<area>-<short>`,
  `docs/<short>`. No pushing to `main` except by the owner.
- Commit messages are Conventional Commits with a scope from the module list:
  `feat(sim): seeded rng`, `data(cards): add bodkin points`, `fix(ui): safe area on notch`,
  `docs(arch): card effect registry`, `chore(ci): cache godot download`.
- One content type per commit. `data(cards): add 5 siege cards` is one commit; adding cards
  and changing the curve is two.
- A balance commit carries its bench numbers in the body.
- Squash merge. The PR description says what changed, what it touches, the bench line, and
  which gate it was blocked on (art, decision id) if any.
- Never rewrite pushed history. Never force push `main`.
- Tag releases `v<major>.<minor>.<patch>`; the web build deploys from `main` on every push.

---

## 10. Definition of done

A task is done when all of these are true. Not "when it works on my machine".

1. It runs on a real device or in a browser at the target frame budget, not only in the
   editor.
2. `tools/check_data.gd` passes and no new validation warning is introduced.
3. The bench has been run and the numbers are in the commit message if anything gameplay
   facing changed.
4. Every new player-visible string is in `strings.csv` in every language, and no literal
   text was added anywhere.
5. Every new number is in a `data/` file, and the diff contains no new tuning literal in
   `.gd`.
6. Every new asset is in `docs/ASSETS.md` with its licence row.
7. The relevant section of `docs/ARCHITECTURE.md` is still true. If it is not, the same PR
   updates it.
8. It is covered by a test or a bench case, or the PR says why it cannot be.
9. `docs/TASKS.md` is updated: the task is ticked, and any task it unblocks has its
   dependency cleared.
10. The game is still playable from the title screen to a finished run. A broken build never
    lands, even on a branch that will be squashed.

---

## 11. Review checklist

Paste this into the PR body and answer it:

- [ ] Does any `.gd` diff add a number a player can feel?
- [ ] Does any diff add a string a player can see, outside `strings.csv`?
- [ ] Does `sim/` still import nothing from `render/`, `ui/`, `services/` or `scenes/`?
- [ ] Is every random draw through `state.rng`?
- [ ] Do the two determinism runs match?
- [ ] Is the new content a data file, or did a `.gd` change sneak in? If it did, is it in
      the schema changelog?
- [ ] Bench numbers in the message?
- [ ] Are the assets named and licensed per `docs/ASSETS.md`?
- [ ] Does the build still reach a finished run?
