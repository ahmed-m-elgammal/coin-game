# coinkeep

An isometric tower defense for iOS, Android and the web. You control one hero around a
castle in a forest clearing, spend the coins enemies drop to raise and upgrade towers,
and survive 20 waves of a run. Everything you earn between runs goes into cards, heroes
and tools.

Rebuilt from the original browser prototype in Godot 4.7.2 (GDScript).

## Status

Planning. Pre-code.

The repository currently holds the design and production documents and the rules the code
has to follow. There is no `project.godot`, no scene, no script. The first code task is the
camera and import spike in `docs/TASKS.md` (E1).

## Stack

| Layer | Choice |
|---|---|
| Engine | Godot 4.7.2 stable, GDScript only (C# cannot export to the web, so it is not an option) |
| Renderer | Compatibility (the only renderer on the web), 3D with an orthographic camera |
| Targets | Android, iOS, web export on GitHub Pages |
| Simulation | Pure GDScript, fixed 60 Hz, seeded RNG, runs headless for the balance bench |
| Data | Godot `Resource` files under `res://data/`, one file per card, hero, enemy, tower, tool, boss, threat tier and run |
| Text | One CSV translation table, English and Spanish |
| Backend | Supabase for the leaderboard and anonymous telemetry (schema carried over unchanged in shape) |

## Where the documents are

| Document | What it holds |
|---|---|
| `docs/plans/` | The three source documents: the analysis and port plan, the progression redesign, the content bible. Read the bible first for content, the port plan first for engineering. |
| `docs/ARCHITECTURE.md` | The data-driven and modular design: folder layout, data schemas, boot-time validation, determinism, the seams where content is added. |
| `docs/TASKS.md` | The production task list from empty repo to shipped game, with days, dependencies and gates. |
| `docs/ASSETS.md` | The full asset inventory: every model, icon, sound and string, with file names, formats, sizes and licence rules. |
| `docs/DECISIONS.md` | The open decisions that block work, with options and a recommendation for each. |
| `agents.md` | The binding rules for anyone, human or agent, working in this repository. |

Where the documents disagree, the newer one wins: the content bible supersedes the
progression redesign on run structure (a run is 20 waves, not six chapters), and the
bible's own section 1.6 says which redesign numbers still hold.

## How work happens here

1. Read `agents.md` before the first commit. It is short and it is enforced.
2. Content is data. A new card, hero, enemy, tower, tool or run is a data file plus a
   translation row plus an icon. If it needs a `.gd` change, that is a schema change and
   follows the recipe in `docs/ARCHITECTURE.md` section 9.
3. Every balance change runs the headless bench and lands with its before and after
   numbers in the commit message.
4. The build stays playable. `docs/TASKS.md` is ordered so a run can be played from E3
   onward, and nothing lands that makes it unplayable.

## Licence

Not chosen yet. Do not add a `LICENSE` file until that is settled; see
`docs/DECISIONS.md` D12. The art pipeline assumes CC0 model kits (Kenney, KayKit) and an
OFL font, which are recorded per category in `docs/ASSETS.md`.
