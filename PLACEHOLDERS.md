# Placeholder assets

Every asset path in [docs/ASSETS.md](docs/ASSETS.md) that a placeholder can meaningfully stand in
for has a file at exactly that path, so data files, scene loaders and `res://` lookups resolve
today. Replace them in place: names and paths do not change.

## Generated (55 files)

| Type | Count | What it is |
|---|---|---|
| `.png` icons, portraits, UI | 3 | 256x256 flat category colour, the asset id printed on it, `PLACEHOLDER` corner tag. `rarity_gem_common`, `build_button`, `threat_badge` only |
| `.wav` sound effects | 49 | 0.5 s of silence, 44.1 kHz mono |
| `.ogg` music | 3 | 1 s of silence, 44.1 kHz stereo |

Nothing here is art. These exist so the game runs end to end with no missing-resource errors,
and so the real asset drop is a straight file-for-file replacement.

## Icons: 120 of 145 replaced with CC0 pack art

Every card, hero, enemy, tower and tool icon, plus 16 UI glyphs, is now a Kenney CC0 glyph
recoloured to the token gold. Same paths, same names, same import settings, so nothing else
changed. `docs/ASSETS.md` 3.5 has the packs, the licences and the per-file map.

Three placeholder icons are left: `rarity_gem_common`, `build_button` and `threat_badge`. The
other 22 `assets/icons/ui/` frame paths are retired: the theme draws those frames as
`StyleBoxFlat`, nothing referenced the files, and `docs/ASSETS.md` section 11 records it.

## Models: landed with the art drop

The 55 absent model paths are no longer absent. The CC0 kits' pieces are committed under
`assets/models/{kenney,kaykit,quaternius}/`, and `tools/author_art.gd` assembles them into the
scenes the data names: 14 tower levels, 4 enemies, the boss, 3 castles plus 3 damaged, 5 huts,
5 kennels, the coin table, the wolf and the peon. Re-run that tool after an import to
regenerate them. `docs/ASSETS.md` 3.4 has the licence and the source of every pack.

What is still generated is three UI icons, the sound effects and the music: none of it is art yet.

## Not generated (60 manifest paths)

Deliberately absent until the art pipeline fills them:

| Type | Paths in the manifest | Why |
|---|---|---|
| `.glb` models | 0 of 55 (landed) | A placeholder mesh has to carry the real pivot, scale and animation rig to be worth anything; a wrong one breaks the scene it lands in. The manifest's section 15 totals expand these to roughly 125 once every tower level and prop variant is a file. Loaders must tolerate the missing model until the art drop. |
| `.res` baked tower meshes | 56 in the manifest's totals | Build output of the tower bake step, not a source asset. |
| `.ttf` fonts | 2 | Placeholder type would ship a licensing question and a look nobody chose. The UI falls back to the engine default until the licensed faces land. |
| `.txt` data files | 2 | Content, not art. Written with the real data. |

`hero_rogue.glb` and the two `anim_rig_medium_*` libraries landed at E1 (T1.2), so they are no
longer placeholders: the Rogue is the prototype's own KayKit model at the port plan's scale,
and the libraries carry the clips it plays. The remaining 55 model paths are still absent.

Store screenshots are exported from the built game, never authored, so they are absent by design.
Every path above is still specified in `docs/ASSETS.md`; nothing was dropped from the plan.

