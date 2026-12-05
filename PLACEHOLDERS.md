# Placeholder assets

Every path in [docs/ASSETS.md](docs/ASSETS.md) that a placeholder can meaningfully stand in for
now has a file at the exact path the manifest specifies, so data files, scene loaders and
`res://` lookups resolve today. Replace them in place; the names and paths do not change.

## Generated (208 files)

| Type | Count | What it is |
|---|---|---|
| `.png` icons, portraits, UI | 154 | 256x256 (512x512 for store/title art), flat category colour, the asset id printed on it, `PLACEHOLDER` corner tag |
| `.wav` sound effects | 50 | 0.5 s of silence, 44.1 kHz mono |
| `.ogg` music | 4 | 1 s of silence, 44.1 kHz stereo |

Nothing here is art. They exist so the game runs end to end with no missing-resource errors
and so the real asset drop is a straight file-for-file replacement.

## Not generated (87 paths)

These cannot be faked usefully, so they are deliberately absent until the art pipeline fills them:

| Type | Count | Why |
|---|---|---|
| `.glb` models (heroes, enemies, bosses, towers, props, scenery) | 72 | A placeholder mesh would need to carry the real pivot, scale and animation rig to be worth anything; a wrong one breaks the scene it lands in. Loaders must tolerate the missing file until the model drop. |
| `.res` baked tower meshes | 10 | Build output of the tower bake step, not a source asset. |
| `.ttf` fonts | 2 | Placeholder type would ship a licensing question and a look nobody chose. The UI falls back to the engine default until the licensed faces land. |
| `.txt` data files | 2 | Content, not art. Written with the real data. |

Every one of those paths is still specified in `docs/ASSETS.md`; nothing was dropped from the plan.

