<!--
This repository squash-merges, so this description becomes the commit body. Write it for
whoever reads the log in six months.

agents.md is the rule book: section 11 is the review checklist, section 10 is the definition
of done. Answer every line. A "no" needs a sentence saying why.
-->

## What changed

## What it touches

- [ ] `sim/` - [ ] `data/` - [ ] `render/` - [ ] `ui/` - [ ] `services/` - [ ] `assets/` - [ ] `docs/` - [ ] CI

## Bench

<!-- agents.md section 7. If nothing gameplay facing changed, write "not gameplay facing"
     and say why. A content change without a bench line does not merge. -->

| | Median waves cleared | Runs |
|---|---|---|
| Before | | |
| After | | |

## Gate

<!-- ART from docs/ASSETS.md, a decision id from docs/DECISIONS.md, or none. -->

## Review checklist (agents.md section 11)

- [ ] Does any `.gd` diff add a number a player can feel?
- [ ] Does any diff add a string a player can see, outside `strings.csv`?
- [ ] Does `sim/` still import nothing from `render/`, `ui/`, `services/` or `scenes/`?
- [ ] Is every random draw through `state.rng`?
- [ ] Do the two determinism runs match?
- [ ] Is the new content a data file, or did a `.gd` change sneak in? If it did, is it in the
      schema changelog?
- [ ] Bench numbers in the message?
- [ ] Are the assets named and licensed per `docs/ASSETS.md`?
- [ ] Does the build still reach a finished run?

## Definition of done (agents.md section 10)

- [ ] Ran on a device or in a browser at the target frame budget, not only in the editor
- [ ] `tools/check_data.gd` passes and adds no new validation warning
- [ ] Every new player-visible string is in `strings.csv` in every language
- [ ] Every new number is in a `data/` file, with no new tuning literal in a `.gd`
- [ ] `docs/ARCHITECTURE.md` is still true, or this PR updates it
- [ ] `docs/TASKS.md` is ticked and the dependencies it unblocks are cleared
- [ ] The title screen to a finished run still works
