# Assets
The complete asset inventory for coinkeep, derived from the content bible. Every file the
game needs is listed here with its exact path, format, size and licence rule. This document is
also the manifest: a file that is not in this table does not go in the repository, and a file
in the repository that is not in this table is a review blocker (`agents.md` section 8).

Placeholder art uses these exact paths and names. A placeholder is a flat silhouette or a
solid colour at the stated pixel size or triangle budget, so swapping in the final asset is a
file replacement with no code and no data change.

## 1. Naming and paths

Data ids are `camelCase` and match the content bible. File names are the same id in
`snake_case`, prefixed with the category:

```
<category>_<snake_id>[_<variant>][_l<level>].<ext>
```

| Category | Path pattern | Example |
|---|---|---|
| Card icon | `assets/icons/cards/card_<id>.png` | `card_sharp_arrows.png` |
| Hero model | `assets/models/heroes/hero_<id>.glb` | `hero_bannerlord.glb` |
| Animation library | `assets/models/heroes/anim_<pack>.glb` | `anim_rig_medium_movement.glb` |
| Hero icon | `assets/icons/heroes/hero_<id>.png` | `hero_tinker.png` |
| Enemy model | `assets/models/enemies/enemy_<id>.glb` | `enemy_shieldbearer.glb` |
| Boss model | `assets/models/bosses/boss_<id>.glb` | `boss_grave_lord.glb` |
| Tower model | `assets/models/towers/tower_<id>_l<1-7>.glb` | `tower_archer_l3.glb` |
| Baked tower mesh | `assets/baked/tower_<id>_<1-7>.res` | `tower_archer_3.res` |
| Prop model | `assets/models/props/<name>.glb` | `castle_l2.glb` |
| Scenery model | `assets/models/scenery/<name>.glb` | `tree_pine_a.glb` |
| Tool icon | `assets/icons/tools/tool_<id>.png` | `tool_powder_keg.png` |
| UI element | `assets/icons/ui/<name>.png` | `icon_coin.png` |
| Sound effect | `assets/audio/sfx/<name>.wav` | `tower_fire_cannon.wav` |
| Music | `assets/audio/music/music_<name>.ogg` | `music_run.ogg` |
| Font | `assets/fonts/font_<role>.<ext>` | `font_ui.ttf` |

Two ids that exist in two categories keep the category prefix and stay distinguishable:
`hero_necromancer` and `enemy_necromancer` are different files in different folders.

## 2. Formats and budgets

| Kind | Format | Size or budget | Import settings |
|---|---|---|---|
| Character, enemy, boss, tower model | GLB, embedded textures | hero 4,000 tris, enemy 2,000, boss 6,000, tower level 1,200 | Root Type `Node3D` (or `Skeleton3D` for characters), animations to `.res`, LODs off, shadows on for characters and towers |
| Prop and scenery model | GLB | prop 3,000, scenery 800 | Same, shadows off for deep scenery |
| Texture | PNG inside the GLB, or a shared `colormap.png` per pack | 1024 for heroes, bosses, towers; 512 for enemies and props | Metallic 0, roughness at least 0.75; ETC2/ASTC for Android, uncompressed for web |
| Icon | PNG, RGBA, transparent background | 256x256 for a hero render, 128x128 for an enemy render; the CC0 pack glyphs ship at their own 100 or 128 px (3.5); 128x128 for the bosses' small badge | Filter on, mipmaps off, no compression on the icon atlas |
| UI element | PNG, RGBA, nine-patch where stated | As listed per row | Filter on, nine-patch margins set in the theme |
| Sound effect | WAV, mono, 44.1 kHz, 16 bit | As listed per row, under 0.3 MB total per file | No looping |
| Music | OGG Vorbis, stereo, 44.1 kHz, quality 5 | 60 to 90 s loop, loop point at bar 0 | Loop on, single stream |
| Font | TTF or OTF | Two weights, regular and bold, Latin plus the glyphs Spanish needs | Dynamic font, no bitmap |

Budget for the whole set: models under 9 MB, icons under 5 MB, audio under 2 MB. The web pck
target is 14 MB after Brotli, and the build reports the real size on every deploy
(`docs/ARCHITECTURE.md` section 12).

## 3. Licence and source rule

Every asset is in one of the categories below, and a row that cannot name its category does
not ship. The repository licence itself is still open (decision D12). What follows is the
recommendation for each category, so the only thing left when Ahmed decides is the choice.

### 3.1 The repository licence (pending D12)

**Recommended: A, MIT for the code, assets under their own licences.** It is what a Godot
game repo normally does, it is compatible with the CC0 and OFL assets below, and it lets
anyone read and build the code without giving away the art. B, all rights reserved, leaves
contributors and agents with no reuse rights and turns every asset question into a legal
one. C, no file, is the most restrictive of the three in law and the least clear to a reader.

| What | Recommended treatment |
|---|---|
| `.gd`, `.tscn`, `.tres`, `.gdshader`, `tools/`, `tests/`, `docs/` | MIT |
| `data/` (cards, heroes, enemies, waves, runs, i18n) | MIT, it is code in another form |
| Project-owned art and audio (icons, UI, branding, store art, synthesised sound, music) | All rights reserved. MIT does not cover these |
| CC0 models and textures | CC0 1.0, unchanged |
| Fonts | SIL OFL 1.1, unchanged, `assets/fonts/OFL.txt` travels with them Chosen: Baloo 2 ExtraBold (display, `font_display.ttf`) and Inter 400, 500, 600, 700 (UI, `font_ui_*.ttf`). Licence texts: `OFL-Baloo2.txt`, `OFL-Inter.txt`. |

What lands in one commit when he picks, and nothing before it:

1. `LICENSE` at the root: the standard MIT text, then one short paragraph saying the art and
audio listed above are not MIT and that third-party assets keep their own licences. One
file, not two, so a reader cannot miss the second half.
2. The copyright line. **Open: the name to put on it.** The repository says Ahmed Elgammal
and the GitHub handle is `ahmed-m-elgammal`; a licence line wants the name he would sign a
contract with, and that is not guessed here.
3. `README.md` section Licence: replace "Not chosen yet" with one sentence naming MIT for the
code and pointing at this section for the assets.

If he picks B, `LICENSE` says all rights reserved in one paragraph and the carve-out is not
needed. If he picks C, this section is the only statement of asset terms, and `README.md`
already says that a public repository with no licence grants nothing.

### 3.2 Licence and provenance, by category

The provenance column is the part that matters later. It says what has to be in the
repository to prove the licence of a file, not just what the licence is. An asset whose
provenance record is missing does not ship, even when its licence is permissive.

| Category | Paths | Recommended licence | Source rule | Provenance record that must be committed |
|---|---|---|---|---|
| 3D models and their textures | `assets/models/{heroes,enemies,bosses,towers,props,scenery}/` | CC0 1.0 | Kenney, KayKit and Quaternius kits only, the families the prototype already ships (port plan 2.5). A new model is a kitbash of pieces in those kits, or a new CC0 model from the same authors. No commissioned or scraped model without a written licence recorded in the row | `assets/models/LICENSE-<pack>.txt`, copied verbatim from the pack download, for every pack a model comes from, plus the pack name, author, version and download date in the manifest row that uses it (§5 to §10) |
| Baked tower meshes | `assets/baked/` | Project owned, derived from CC0 | Build output of `tools/merge_static.gd` over the tower GLBs. Regenerated, never hand edited | None of its own. The tower row it is baked from is the record, and the bake is reproducible from the committed models |
| Fonts | `assets/fonts/` | SIL OFL 1.1 | One open family, regular and bold, Latin plus the glyphs Spanish needs. Not the engine default, not a system font | `assets/fonts/OFL.txt` copied verbatim from the family, plus the family name, version, source URL and download date in the comment row in §11 Chosen: Baloo 2 ExtraBold (display, `font_display.ttf`) and Inter 400, 500, 600, 700 (UI, `font_ui_*.ttf`). Licence texts: `OFL-Baloo2.txt`, `OFL-Inter.txt`. |
| Icons and UI art | `assets/icons/{cards,heroes,enemies,towers,tools,ui}/` | CC0 1.0 for the 120 glyph icons (3.5); project owned for the UI frames that are still to come | Kenney icon packs, CC0 1.0, recoloured to the token gold. A drawn icon would have to replace a whole category at once, never one file | `assets/icons/LICENSE-kenney-<pack>.txt` copied verbatim from each pack, the pack name, author, URL and date in 3.5, and the per-file map in `assets/icons/ICON-MAP.json` |
| Sound effects | `assets/audio/sfx/` | Project owned, with a CC0 exception | Synthesised for this project, or rendered once from the prototype's own synth (port plan 2.8). The prototype's sample groups are Kenney audio packs, CC0 1.0, and those rows are CC0, not project owned | For synthesised rows, the render script and its seed in the commit that adds the file, so a re-render is identical. For sampled rows, `assets/audio/LICENSE-kenney-audio.txt` and the pack name in §12.1 |
| Music | `assets/audio/music/` | Project owned | Rendered from the prototype's own 16-bar scheduler (port plan 2.8). No licensed tracks | The scheduler source and the render command in the commit that adds the file |
| Branding and store art | `assets/branding/`, `assets/store/` | Project owned | Drawn, or captured from the running build. Screenshots are captures of the real UI, never mockups | The row in §13 says which build each screenshot came from. A store image is re-captured, not edited, when the UI changes |
| Placeholder files | every generated `.png`, `.wav`, `.ogg` in the tree today | Project owned, no licence claim | Generated by the scaffold, not art. Replaced file for file | `PLACEHOLDERS.md`. A placeholder that survives into a store build is a bug, not an asset |
| Localisation strings | `data/i18n/strings.csv` | Project owned | Written for this project | Git history. It is data, not an asset, and is listed here because it is authored content with the same review rule |
| 3D models, Quaternius packs | `assets/models/quaternius/animals/wolf.glb`, `assets/models/quaternius/monsters/bat.glb` | CC0 1.0, as the publisher still states on the two pack pages themselves | Kept. The bundled licence file says CC0 1.0 and both release pages still mark these packs CC0 (checked 2026-12-05), so the copies are CC0 by the publisher's own current words and not only by the non-retroactivity clause. The general Quaternius Asset License v1.0 on quaternius.com/license.html applies to assets released under it, and its section 7 says a new version is not retroactive. No swap needed; the bat's CC0 alternative in the KayKit Monsters pack is recorded in section 6 in case those pages ever change | `assets/models/LICENSE-quaternius.txt` verbatim from the pack, plus the CC0 deed, plus the two pack URLs and the date checked |
| Engine | `project.godot`, addons if any | MIT (Godot) | Godot 4.7.2 stock. An addon needs a row here before it lands | Godot's own `LICENSE.txt` and copyright notice ship with the engine, which the export already requires |

Rules that follow:

- No asset enters the repository without a row here naming its source and licence.
- The CC0 packs are committed as GLB with their licence text in `assets/models/LICENSE-<pack>.txt`.
- If a model is replaced by a commissioned one, the row's licence column changes and the old
  file is deleted in the same commit. Two licences on one path is how a project loses track.
- Attribution is not required by CC0, but the credits screen lists the kits anyway. That
  screen reads from `data/i18n/strings.csv` like every other string.
- A pack licence text and `OFL.txt` are paperwork, not content: they are committed beside
  what they cover and are not part of the 388-file count in §15.

### 3.3 Gaps to close before the art drop

Four things this table cannot settle on its own. None blocks the scaffold; each blocks the
commit that adds the asset.

1. **The licence pick and the copyright name** (3.1). Both are Ahmed's.
2. **Which sound effects are sampled.** §12.1 marks 25 rows `prototype`, and the prototype
   mixes a 20-case synthesis switch with Kenney sample groups for impacts and footsteps
   (port plan 2.8). Each row has to say `synth` or `kenney` when T7.1 lands, and the Kenney
   licence text is committed if any row is `kenney`. Until then the sound effect category is
   "project owned with a CC0 exception", not "project owned".
3. **The pack list.** The port plan names Kenney, KayKit and Quaternius; the earlier version
   of this section said Kenney and KayKit only. Quaternius is CC0 1.0 like the others, so the
   rule now names all three, but which pack a given model came from has to be written into
   its row when the model drop lands. `LICENSE-<pack>.txt` only helps if the file is
   traceable to a pack.
4. **The prototype's own terms.** Every model, sound and string here descends from the
   browser prototype, and the port carries its code and its asset choices forward. Worth one
   line from Ahmed confirming the prototype is his own work and not built on a licensed
   template.

### 3.4 The art drop: what is in the repository and where it came from

The models are in. Every row below was checked against the pack's own page or its own licence
file on 2026-12-05, not carried over from the earlier draft's claim that the packs are CC0.
Only the pieces the data names were committed: a pack is 40 to 330 assets and the game uses
between two and twenty-five of each.

| Pack | Version | What is committed | Licence, verified | Evidence in the repository | Source |
|---|---|---|---|---|---|
| Kenney Tower Defense Kit | 2.1 | `assets/models/kenney/td/` (25 pieces + `Textures/colormap.png`) | CC0 1.0 | `assets/models/LICENSE-cc0-1.0.txt` | kenney.nl/assets/tower-defense-kit, page states "CC0 License" |
| Kenney Castle Kit | 2.0 | `assets/models/kenney/castle/` (26 pieces + colormap) | CC0 1.0 | same | kenney.nl/assets/castle-kit |
| Kenney Fantasy Town Kit | 2.0 | `assets/models/kenney/town/` (14 pieces + colormap) | CC0 1.0 | same | kenney.nl/assets/fantasy-town-kit |
| Kenney Nature Kit | 1.0 | `assets/models/kenney/nature/` (26 models) | CC0 1.0 | same | kenney.nl/assets/nature-kit |
| Kenney Mini Characters | 2.0 | `assets/models/kenney/mini_characters/character-male-b.glb` + colormap | CC0 1.0 | same | kenney.nl/assets/mini-characters |
| Kenney Impact Sounds | 1.0 | `assets/audio/kenney-impact/` (45 samples) | CC0 1.0 | `assets/audio/kenney-impact/LICENSE-cc0-1.0.txt` | kenney.nl/assets/impact-sounds |
| KayKit Adventurers 2.0 | 2.0 | `assets/models/kaykit/adventurers/` (dagger, crossbow). The rogue and the Rig_Medium clip libraries were already committed at E1 and are the same files | CC0 1.0 | `assets/models/LICENSE-kaykit-adventurers-2.0.txt`, verbatim from the pack | kaylousberg.itch.io/kaykit-adventurers, "Creative Commons Zero v1.0 Universal" |
| KayKit Adventurers 1.0 | 1.0 | `assets/models/heroes/hero_warden.glb`, `hero_bannerlord.glb`, `hero_alchemist.glb`, `hero_falconer.glb` (Barbarian, Knight, Mage, Rogue_Hooded, with the pack's own animations stripped: the shared Rig_Medium library drives them) | CC0 1.0 | `assets/models/LICENSE-kaykit-adventurers-1.0.txt`, verbatim from the pack | github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0, `LICENSE.txt` says "Creative Commons Zero, CC0" |
| KayKit Skeletons 1.1 | 1.1 | `assets/models/kaykit/skeletons/` (warrior, minion, mage and their blade, axe, staff, shield) | CC0 1.0 | `assets/models/LICENSE-kaykit-skeletons-1.1.txt`, verbatim from the pack | kaylousberg.itch.io/kaykit-skeletons, "Creative Commons Zero v1.0 Universal" |
| Quaternius Ultimate Animated Animals | 1.0 | `assets/models/quaternius/animals/wolf.glb` | CC0 1.0 on the copy committed here | `assets/models/LICENSE-quaternius.txt`, verbatim from the pack | quaternius.com/packs/ultimateanimatedanimals.html |
| Quaternius Animated Monster Pack | 2018 | `assets/models/quaternius/monsters/bat.glb` | CC0 1.0 on the copy committed here | same file | quaternius.com/packs/animatedmonster.html |
| Quaternius Ultimate Monsters | October 2022 | `assets/models/quaternius/monsters/` (8 models: Orc, Yeti, Ghost_Skull, Hywirl, Monkroose, Ninja, Wizard, Squidle, each a `.gltf` with its buffer and atlas embedded, plus the `*_Atlas_Monsters.png` the importer needs beside it) | CC0 1.0 on the copy committed here, and the pack page says "free to use in personal and commercial projects" | `assets/models/LICENSE-quaternius-monsters.txt`, verbatim from the pack download | quaternius.com/packs/ultimatemonsters.html, listed through poly.pizza/bundle/Ultimate-Monsters-Bundle-5oyGWAmOB6; the download is a Google Drive folder linked from the pack page |
| KayKit Adventurers 2.0 (Ranger body) | 2.0 | `assets/models/heroes/hero_ranger.glb` (Ranger, animations already absent from the file, driven by the shared `Rig_Medium` library) | CC0 1.0 | `assets/models/LICENSE-kaykit-adventurers-2.0.txt`, already committed | kaylousberg.itch.io/kaykit-adventurers; the file was fetched from the pack's own `Characters/gltf/Ranger.glb` as mirrored at github.com/GeorgeQLe/assets-kaykit-3d-characters, whose `LICENSES/KayKit-CC0-License.txt` is the same CC0 grant |

Two things to know about the Quaternius rows. The packs' own licence file, which ships inside
the download and is committed here verbatim, says CC0 1.0. So do the two release pages, checked
on 2026-12-05: quaternius.com/packs/ultimateanimatedanimals.html and
quaternius.itch.io/lowpoly-animated-monsters both still mark the pack CC0. So these two files are
CC0 by the publisher's current words, not only by a non-retroactivity clause.

The Ultimate Monsters pack's own `License.txt` is committed verbatim as
`assets/models/LICENSE-quaternius-monsters.txt` and says CC0 1.0, but its header line names
"Ultimate Platformer Pack": Quaternius shipped the same text file with another pack's name in
it. The body is the standard Quaternius CC0 1.0 grant, the pack page still offers the models
free for personal and commercial use (checked 2026-12-05), and the pack is from October 2022,
which is before the QAL v1.0 update, so the same non-retroactivity reading recorded for the
wolf and the bat applies here too. It is the weakest provenance record in this section and is
written down rather than smoothed over.

quaternius.com also publishes a general Quaternius Asset License v1.0 (updated 2026-08-28) that
forbids redistributing the assets as assets. It applies to assets released under it, and its
section 7 says a new version does not apply retroactively. That is why committing these two
.glb files in a public repository is not the problem it first looked like, and why the wolf and
the bat stay. If those two pages ever move to QAL, the bat has a CC0 alternative in the KayKit
Monsters pack named in section 6, and the wolf would need a new CC0 source.

**Towers and the other assemblies are scenes, not one GLB per level.** Section 8 above asks for
`tower_archer_l3.glb` and fifty-five more like it. The kits do not ship towers: they ship
bottom, middle, top, crystal and weapon pieces, and the prototype stacks them by level. So the
file the data names is a scene, `scenes/units/towers/<tower>_l<1-7>.tscn`, assembled from the
kit's pieces by `tools/author_art.gd` at the prototype's own heights. That is the "kitbash of
pieces in those kits" this section allows, and it is what keeps the art drop a data change: the
bake reads `TowerDef.level_scenes`, so a tower that ships as one model later is a new scene at
the same path and nothing else moves. The same applies to the castle, the hut, the kennel, the
table and the two helpers.

**What is still the game's own art, on purpose.** The kits have no build pad, no coin, no
ground and no projectile model that reads at this scale, and the prototype draws its pads,
coins and board the same way, so those stay procedural: a ring per plot kind, one gold disc
instanced four thousand times, four ground discs, and the Tower Defense Kit's own arrow and
cannonball for the shots.

### 3.5 The icon drop: CC0 glyphs for the UI, renders for the cast

The 145 icon placeholders were flat silhouettes with the id printed on them. 120 of them are
now real art, in two kinds. 92 are CC0 Kenney glyphs: all 60 cards, the 8 towers, the 8 tools
and 16 UI glyphs. 28 are renders of the game's own models, flattened to the same gold: the 8
heroes, their 8 portraits and the 12 enemies. Three placeholder files are left, all in
`assets/icons/ui/` (`rarity_gem_common`, `build_button`, `threat_badge`); the other 22 frame
paths are retired, see section 11.

The 92 glyph icons come from one of three Kenney packs, all CC0 1.0, and every one is
recoloured to `UiTokens.GOLD_400` `#FFC94A`. Nothing in the set was drawn here and no file
comes from anywhere else. The 28 renders are not pack art at all: they are the models in
section 3.4, rendered by `tools/icon_render.gd` and flattened by `tools/icon_flatten.py` to the
same three gold steps.

| Pack | Icons used | Source | Author | Licence | Licence file | Downloaded |
|---|---|---|---|---|---|---|
| Board Game Icons | 105 of 255 | https://opengameart.org/content/board-game-icons | Kenney Vleugels, kenney.nl | CC0 1.0 | `assets/icons/LICENSE-kenney-board-game-icons.txt` | 2026-12-05 |
| Game Icons | 14 of 105 | https://opengameart.org/content/game-icons | Kenney Vleugels, kenney.nl | CC0 1.0 | `assets/icons/LICENSE-kenney-game-icons.txt` | 2026-12-05 |
| Game Icons Expansion | 1 of 81 | https://opengameart.org/content/game-icons-expansion | Kenney Vleugels, kenney.nl | CC0 1.0 | `assets/icons/LICENSE-kenney-game-icons-expansion.txt` | 2026-12-05 |

Kenney's own site serves the packs from a script rather than a link, so the downloads came from
the OpenGameArt mirrors above. Both pages state CC0 1.0, and each pack's own licence text is
committed beside the icons.

The three packs read as one set because of the recolour, not because they started that way:
every pixel keeps its alpha and becomes the same gold, so 120 files from three packs look like
one family at 24 to 48 px. That is also the constraint on the next icon: it has to be a flat
single colour silhouette, or it will not match.

**What the icons are, and what they are not.** They are symbols, not illustrations. A card icon
says "a bow", not "the archery family drawn in this world". At card size they are clear and
consistent; blown up into a store screenshot they would look like clip art. Within a family the
same symbol repeats on purpose, because four sword cards are four swords. Across categories it
repeats too: the shield card and the shieldbearer enemy are the same shield, and the ranger hero
and the archer tower are the same bow.

**The cast icons are renders, not glyphs.** Kenney's packs have no fantasy creatures, so for a
while a bat was a pawn, the burrower a chess pawn, the golem a rook and the mage a queen: they
identified a unit without depicting it, and next to real bodies on the board they looked like
placeholders. They are gone. Every hero and every enemy icon is now the unit's own model,
rendered at three quarters front under one key light and flattened to the same three gold steps,
so the icon and the thing on the board are the same shape:

```
xvfb-run -a -s "-screen 0 700x700x24" godot --rendering-driver opengl3 --path . \
    --script tools/icon_render.gd -- --out /tmp/units_raw
python3 tools/icon_flatten.py --in /tmp/units_raw --out assets/icons --colour FFC94A --size 256
```

`tools/icon_render.gd` frames each model by its own box, so a wide bat and a small leech fill
their icons to the same weight, and it reads the unit's scene for anything the data names, so
re-running it after an art change is the whole update. Hero icons are 256, enemy icons 128,
which is what the slots draw. Card, tower, tool and UI icons stay pack glyphs: there is no
model behind most of them, and a glyph is the right answer for a symbol.

Glyph sizes are the pack's own: 128x128 for Board Game Icons, 100x100 for the other two. The
256x256 rule in section 2 applies to the cast renders (heroes 256, enemies 128). Scaling a 128 px source to 256 adds no detail
and triples the bytes, and every slot in the game draws its icon well under 128 px. Import is
unchanged: filter on, mipmaps off.

To re-tint the set when the gold changes, or to swap one slot, `assets/icons/ICON-MAP.json`
holds the map from repository path to pack icon name, and `tools/tint_icons.py` reads that map
and rewrites the files from the three pack folders at any colour:

```
python3 tools/tint_icons.py --packs ~/kenney-icons --colour FFC94A
```

| Icon file (under `assets/icons/`) | Pack | Pack icon | px |
|---|---|---|---|
| `cards/card_apprentice.png` | Board Game Icons | `bg_book_open` | 128x128 |
| `cards/card_arrow_cart.png` | Board Game Icons | `bg_resource_lumber` | 128x128 |
| `cards/card_arrow_rain.png` | Board Game Icons | `bg_arrow_diagonal` | 128x128 |
| `cards/card_arrow_slits.png` | Board Game Icons | `bg_arrow_reserve` | 128x128 |
| `cards/card_assay.png` | Board Game Icons | `bg_flask_half` | 128x128 |
| `cards/card_barbican.png` | Board Game Icons | `bg_structure_gate` | 128x128 |
| `cards/card_bat_hunter.png` | Board Game Icons | `bg_card_target` | 128x128 |
| `cards/card_beacon.png` | Board Game Icons | `bg_campfire` | 128x128 |
| `cards/card_berserk.png` | Board Game Icons | `bg_sword` | 128x128 |
| `cards/card_black_powder.png` | Board Game Icons | `bg_exploding` | 128x128 |
| `cards/card_blood_pact.png` | Board Game Icons | `bg_suit_hearts` | 128x128 |
| `cards/card_bodkin_points.png` | Board Game Icons | `bg_arrow_right` | 128x128 |
| `cards/card_boiling_oil.png` | Board Game Icons | `bg_fire` | 128x128 |
| `cards/card_boss_bone.png` | Board Game Icons | `bg_skull` | 128x128 |
| `cards/card_cart.png` | Board Game Icons | `bg_resource_planks` | 128x128 |
| `cards/card_chain_powder.png` | Board Game Icons | `bg_exploding_6` | 128x128 |
| `cards/card_coin_blade.png` | Board Game Icons | `bg_sword` | 128x128 |
| `cards/card_compound.png` | Board Game Icons | `bg_flask_full` | 128x128 |
| `cards/card_discount.png` | Board Game Icons | `bg_tag_2` | 128x128 |
| `cards/card_focus_fire.png` | Game Icons | `target` | 100x100 |
| `cards/card_foundations.png` | Board Game Icons | `bg_structure_wall` | 128x128 |
| `cards/card_giant_slayer.png` | Board Game Icons | `bg_sword` | 128x128 |
| `cards/card_gold_fever.png` | Board Game Icons | `bg_pouch_add` | 128x128 |
| `cards/card_grapeshot.png` | Board Game Icons | `bg_dice` | 128x128 |
| `cards/card_grave_salt.png` | Board Game Icons | `bg_flask_empty` | 128x128 |
| `cards/card_hawk_eye.png` | Board Game Icons | `bg_hand_token_open` | 128x128 |
| `cards/card_heavy_shot.png` | Board Game Icons | `bg_bow` | 128x128 |
| `cards/card_hunters_mark.png` | Game Icons | `target` | 100x100 |
| `cards/card_interest.png` | Board Game Icons | `bg_dollar` | 128x128 |
| `cards/card_kennel_master.png` | Board Game Icons | `bg_character` | 128x128 |
| `cards/card_last_stand.png` | Board Game Icons | `bg_shield` | 128x128 |
| `cards/card_light_boots.png` | Board Game Icons | `bg_pawn_up` | 128x128 |
| `cards/card_litter.png` | Board Game Icons | `bg_pouch` | 128x128 |
| `cards/card_longstride.png` | Board Game Icons | `bg_pawn_right` | 128x128 |
| `cards/card_magnet.png` | Board Game Icons | `bg_token_in` | 128x128 |
| `cards/card_moat.png` | Board Game Icons | `bg_hexagon_outline` | 128x128 |
| `cards/card_mortar.png` | Board Game Icons | `bg_structure_tower` | 128x128 |
| `cards/card_mortar_emplacement.png` | Board Game Icons | `bg_structure_watchtower` | 128x128 |
| `cards/card_pack.png` | Board Game Icons | `bg_cards_fan` | 128x128 |
| `cards/card_piercing_bolt.png` | Game Icons | `arrowUp` | 100x100 |
| `cards/card_purse.png` | Board Game Icons | `bg_pouch_add` | 128x128 |
| `cards/card_quick_hands.png` | Board Game Icons | `bg_hand` | 128x128 |
| `cards/card_rally_cry.png` | Board Game Icons | `bg_flag_triangle` | 128x128 |
| `cards/card_reinforced_walls.png` | Board Game Icons | `bg_structure_wall` | 128x128 |
| `cards/card_second_wind.png` | Board Game Icons | `bg_flip_full` | 128x128 |
| `cards/card_sharp_arrows.png` | Board Game Icons | `bg_arrow_right_curve` | 128x128 |
| `cards/card_shatter_shell.png` | Board Game Icons | `bg_shield` | 128x128 |
| `cards/card_siege_engineer.png` | Game Icons | `wrench` | 100x100 |
| `cards/card_siege_shot.png` | Board Game Icons | `bg_d20` | 128x128 |
| `cards/card_silence.png` | Board Game Icons | `bg_tag_d6_cross` | 128x128 |
| `cards/card_spikes.png` | Game Icons | `arrowUp` | 100x100 |
| `cards/card_suppressing_fire.png` | Board Game Icons | `bg_card_tap_down` | 128x128 |
| `cards/card_taut_string.png` | Board Game Icons | `bg_bow` | 128x128 |
| `cards/card_tempered_blade.png` | Board Game Icons | `bg_sword` | 128x128 |
| `cards/card_thrift.png` | Board Game Icons | `bg_pouch_remove` | 128x128 |
| `cards/card_tithe.png` | Board Game Icons | `bg_crown_b` | 128x128 |
| `cards/card_tremor_sense.png` | Board Game Icons | `bg_hexagon` | 128x128 |
| `cards/card_twin_nock.png` | Board Game Icons | `bg_cards_diagonal` | 128x128 |
| `cards/card_wardrum.png` | Board Game Icons | `bg_dice_3D` | 128x128 |
| `cards/card_whirlwind.png` | Board Game Icons | `bg_spinner` | 128x128 |
| `enemies/enemy_bat.png` | render of the model | `scenes/units/enemies/enemy_bat.tscn` | 128x128 |
| `enemies/enemy_burrower.png` | render of the model | `scenes/units/enemies/enemy_burrower.tscn` | 128x128 |
| `enemies/enemy_golem.png` | render of the model | `scenes/units/enemies/enemy_golem.tscn` | 128x128 |
| `enemies/enemy_harpy.png` | render of the model | `scenes/units/enemies/enemy_harpy.tscn` | 128x128 |
| `enemies/enemy_hexer.png` | render of the model | `scenes/units/enemies/enemy_hexer.tscn` | 128x128 |
| `enemies/enemy_leech.png` | render of the model | `scenes/units/enemies/enemy_leech.tscn` | 128x128 |
| `enemies/enemy_mage.png` | render of the model | `scenes/units/enemies/enemy_mage.tscn` | 128x128 |
| `enemies/enemy_minion.png` | render of the model | `scenes/units/enemies/enemy_minion.tscn` | 128x128 |
| `enemies/enemy_necromancer.png` | render of the model | `scenes/units/enemies/enemy_necromancer.tscn` | 128x128 |
| `enemies/enemy_sapper.png` | render of the model | `scenes/units/enemies/enemy_sapper.tscn` | 128x128 |
| `enemies/enemy_shieldbearer.png` | render of the model | `scenes/units/enemies/enemy_shieldbearer.tscn` | 128x128 |
| `enemies/enemy_warrior.png` | render of the model | `scenes/units/enemies/enemy_warrior.tscn` | 128x128 |
| `heroes/hero_alchemist.png` | render of the model | `scenes/units/heroes/hero_alchemist.tscn` | 256x256 |
| `heroes/hero_alchemist_portrait.png` | render of the model | `scenes/units/heroes/hero_alchemist_portrait.tscn` | 256x256 |
| `heroes/hero_bannerlord.png` | render of the model | `scenes/units/heroes/hero_bannerlord.tscn` | 256x256 |
| `heroes/hero_bannerlord_portrait.png` | render of the model | `scenes/units/heroes/hero_bannerlord_portrait.tscn` | 256x256 |
| `heroes/hero_falconer.png` | render of the model | `scenes/units/heroes/hero_falconer.tscn` | 256x256 |
| `heroes/hero_falconer_portrait.png` | render of the model | `scenes/units/heroes/hero_falconer_portrait.tscn` | 256x256 |
| `heroes/hero_necromancer.png` | render of the model | `scenes/units/heroes/hero_necromancer.tscn` | 256x256 |
| `heroes/hero_necromancer_portrait.png` | render of the model | `scenes/units/heroes/hero_necromancer_portrait.tscn` | 256x256 |
| `heroes/hero_ranger.png` | render of the model | `scenes/units/heroes/hero_ranger.tscn` | 256x256 |
| `heroes/hero_ranger_portrait.png` | render of the model | `scenes/units/heroes/hero_ranger_portrait.tscn` | 256x256 |
| `heroes/hero_rogue.png` | render of the model | `scenes/units/heroes/hero_rogue.tscn` | 256x256 |
| `heroes/hero_rogue_portrait.png` | render of the model | `scenes/units/heroes/hero_rogue_portrait.tscn` | 256x256 |
| `heroes/hero_tinker.png` | render of the model | `scenes/units/heroes/hero_tinker.tscn` | 256x256 |
| `heroes/hero_tinker_portrait.png` | render of the model | `scenes/units/heroes/hero_tinker_portrait.tscn` | 256x256 |
| `heroes/hero_warden.png` | render of the model | `scenes/units/heroes/hero_warden.tscn` | 256x256 |
| `heroes/hero_warden_portrait.png` | render of the model | `scenes/units/heroes/hero_warden_portrait.tscn` | 256x256 |
| `tools/tool_barricade.png` | Board Game Icons | `bg_structure_wall` | 128x128 |
| `tools/tool_conscription.png` | Board Game Icons | `bg_pawns` | 128x128 |
| `tools/tool_frost_flask.png` | Board Game Icons | `bg_flask_empty` | 128x128 |
| `tools/tool_masonry.png` | Board Game Icons | `bg_resource_planks` | 128x128 |
| `tools/tool_powder_keg.png` | Board Game Icons | `bg_exploding` | 128x128 |
| `tools/tool_rally.png` | Board Game Icons | `bg_flag_triangle` | 128x128 |
| `tools/tool_truce.png` | Board Game Icons | `bg_puzzle` | 128x128 |
| `tools/tool_volley.png` | Board Game Icons | `bg_arrow_horizontal` | 128x128 |
| `towers/tower_arc.png` | Board Game Icons | `bg_arrow_right` | 128x128 |
| `towers/tower_archer.png` | Board Game Icons | `bg_bow` | 128x128 |
| `towers/tower_ballista.png` | Board Game Icons | `bg_arrow_reserve` | 128x128 |
| `towers/tower_banner.png` | Board Game Icons | `bg_flag_square` | 128x128 |
| `towers/tower_cannon.png` | Board Game Icons | `bg_exploding` | 128x128 |
| `towers/tower_frost.png` | Board Game Icons | `bg_flask_half` | 128x128 |
| `towers/tower_mortar.png` | Board Game Icons | `bg_structure_watchtower` | 128x128 |
| `towers/tower_watchtower.png` | Board Game Icons | `bg_structure_tower` | 128x128 |
| `ui/icon_castle_hp.png` | Board Game Icons | `bg_structure_tower` | 128x128 |
| `ui/icon_check.png` | Game Icons | `checkmark` | 100x100 |
| `ui/icon_chevron.png` | Board Game Icons | `bg_arrow_right` | 128x128 |
| `ui/icon_coin.png` | Game Icons Expansion | `exp_coin` | 100x100 |
| `ui/icon_lock.png` | Game Icons | `locked` | 100x100 |
| `ui/icon_music_off.png` | Game Icons | `musicOff` | 100x100 |
| `ui/icon_music_on.png` | Game Icons | `musicOn` | 100x100 |
| `ui/icon_pause.png` | Game Icons | `pause` | 100x100 |
| `ui/icon_reroll.png` | Board Game Icons | `bg_cards_shuffle` | 128x128 |
| `ui/icon_sound_off.png` | Game Icons | `audioOff` | 100x100 |
| `ui/icon_sound_on.png` | Game Icons | `audioOn` | 100x100 |
| `ui/icon_wave.png` | Board Game Icons | `bg_pawns` | 128x128 |
| `ui/stat_icon_dps.png` | Board Game Icons | `bg_sword` | 128x128 |
| `ui/stat_icon_hp.png` | Board Game Icons | `bg_suit_hearts` | 128x128 |
| `ui/stat_icon_magnet.png` | Board Game Icons | `bg_token_in` | 128x128 |
| `ui/stat_icon_speed.png` | Board Game Icons | `bg_pawn_up` | 128x128 |

### 3.6 Unit icons: renders of the models

Where a unit has a mesh, its icon is no longer a pack glyph. It is a render of the model the
player sees, flattened to three gold tone steps, so the icon and the thing on the board are the
same object. `tools/icon_render.gd` renders each unit to 512 px on transparency with an
orthographic camera framed from the model's own bounding box, three quarters front, one key
light and flat ambient; `tools/icon_flatten.py` maps the blurred luminance to `#C97C10`,
`#F5A623` and `#FFC94A`, crops to the figure and writes 256 px.

Wired now: the 7 heroes that have a mesh (alchemist, bannerlord, falconer, necromancer, rogue,
tinker, warden). The ranger keeps its pack glyph until it has a model: there is no
`hero_ranger.glb`. The portrait file beside each hero is the same render, not a separate crop.

The 12 enemy icons are still pack glyphs, on purpose. Only 4 enemies have a scene (`bat`,
`mage`, `minion`, `warrior`); the other 8 have no mesh, so rendering them would leave four real
renders beside eight symbols, and twelve glyphs that agree beat four that do not. When the
missing models land, re-run:

```
xvfb-run -a -s "-screen 0 700x700x24" godot --rendering-driver opengl3 --path . \
    --script tools/icon_render.gd -- --out /tmp/units
python3 tools/icon_flatten.py --in /tmp/units --out assets/icons --colour FFC94A
```

The renders are project-owned captures of CC0 models; the model rows in sections 5 and 6 remain
the licence record for them.

## 4. Cards (60 icons)

The 60 files below exist in `assets/icons/cards/` and V9 resolves every one of them. Each one
is a Kenney CC0 glyph recoloured to the token gold, with its pack icon named in the table in
3.5.

One PNG per card, `assets/icons/cards/card_<id>.png`, 128x128. The icon shows the card's
mechanic, not its rarity; rarity is the frame, which is a UI element shared by all cards.

| # | Card | Family | Rarity | Unlock | Icon file |
|---|---|---|---|---|---|
| 1 | sharpArrows | archery | common | start | `assets/icons/cards/card_sharp_arrows.png` |
| 2 | tautString | archery | common | start | `assets/icons/cards/card_taut_string.png` |
| 3 | hawkEye | archery | rare | 0 | `assets/icons/cards/card_hawk_eye.png` |
| 4 | bodkinPoints | archery | common | 0 | `assets/icons/cards/card_bodkin_points.png` |
| 5 | focusFire | archery | rare | 4 | `assets/icons/cards/card_focus_fire.png` |
| 6 | twinNock | archery | epic | 6 | `assets/icons/cards/card_twin_nock.png` |
| 7 | arrowCart | archery | common | 3 | `assets/icons/cards/card_arrow_cart.png` |
| 8 | suppressingFire | archery | rare | 7 | `assets/icons/cards/card_suppressing_fire.png` |
| 9 | arrowRain | archery | epic | 10 | `assets/icons/cards/card_arrow_rain.png` |
| 10 | blackPowder | siege | common | start | `assets/icons/cards/card_black_powder.png` |
| 11 | grapeshot | siege | common | 0 | `assets/icons/cards/card_grapeshot.png` |
| 12 | shatterShell | siege | epic | 2 | `assets/icons/cards/card_shatter_shell.png` |
| 13 | siegeEngineer | siege | rare | 4 | `assets/icons/cards/card_siege_engineer.png` |
| 14 | mortarEmplacement | siege | rare | 7 | `assets/icons/cards/card_mortar_emplacement.png` |
| 15 | heavyShot | siege | common | 6 | `assets/icons/cards/card_heavy_shot.png` |
| 16 | siegeShot | siege | rare | 8 | `assets/icons/cards/card_siege_shot.png` |
| 17 | chainPowder | siege | epic | 8 | `assets/icons/cards/card_chain_powder.png` |
| 18 | temperedBlade | hero | common | start | `assets/icons/cards/card_tempered_blade.png` |
| 19 | magnet | hero | common | start | `assets/icons/cards/card_magnet.png` |
| 20 | quickHands | hero | common | 0 | `assets/icons/cards/card_quick_hands.png` |
| 21 | lightBoots | hero | common | 2 | `assets/icons/cards/card_light_boots.png` |
| 22 | huntersMark | hero | rare | 5 | `assets/icons/cards/card_hunters_mark.png` |
| 23 | longstride | hero | rare | 5 | `assets/icons/cards/card_longstride.png` |
| 24 | piercingBolt | hero | rare | 6 | `assets/icons/cards/card_piercing_bolt.png` |
| 25 | coinBlade | hero | epic | 7 | `assets/icons/cards/card_coin_blade.png` |
| 26 | rallyCry | hero | epic | 7 | `assets/icons/cards/card_rally_cry.png` |
| 27 | whirlwind | hero | epic | 9 | `assets/icons/cards/card_whirlwind.png` |
| 28 | reinforcedWalls | castle | common | start | `assets/icons/cards/card_reinforced_walls.png` |
| 29 | barbican | castle | common | 1 | `assets/icons/cards/card_barbican.png` |
| 30 | spikes | castle | common | 1 | `assets/icons/cards/card_spikes.png` |
| 31 | moat | castle | rare | 1 | `assets/icons/cards/card_moat.png` |
| 32 | mortar | castle | rare | 3 | `assets/icons/cards/card_mortar.png` |
| 33 | boilingOil | castle | rare | 3 | `assets/icons/cards/card_boiling_oil.png` |
| 34 | arrowSlits | castle | rare | 4 | `assets/icons/cards/card_arrow_slits.png` |
| 35 | secondWind | castle | epic | 8 | `assets/icons/cards/card_second_wind.png` |
| 36 | discount | economy | common | start | `assets/icons/cards/card_discount.png` |
| 37 | foundations | economy | common | 1 | `assets/icons/cards/card_foundations.png` |
| 38 | purse | economy | common | 2 | `assets/icons/cards/card_purse.png` |
| 39 | thrift | economy | common | 2 | `assets/icons/cards/card_thrift.png` |
| 40 | tithe | economy | rare | 3 | `assets/icons/cards/card_tithe.png` |
| 41 | interest | economy | rare | 4 | `assets/icons/cards/card_interest.png` |
| 42 | cart | economy | rare | 4 | `assets/icons/cards/card_cart.png` |
| 43 | assay | economy | rare | 5 | `assets/icons/cards/card_assay.png` |
| 44 | compound | economy | epic | 8 | `assets/icons/cards/card_compound.png` |
| 45 | bossBone | helpers | common | 5 | `assets/icons/cards/card_boss_bone.png` |
| 46 | pack | helpers | rare | 5 | `assets/icons/cards/card_pack.png` |
| 47 | litter | helpers | rare | 6 | `assets/icons/cards/card_litter.png` |
| 48 | apprentice | helpers | epic | 6 | `assets/icons/cards/card_apprentice.png` |
| 49 | kennelMaster | helpers | common | 8 | `assets/icons/cards/card_kennel_master.png` |
| 50 | beacon | helpers | epic | 9 | `assets/icons/cards/card_beacon.png` |
| 51 | batHunter | counters | common | start | `assets/icons/cards/card_bat_hunter.png` |
| 52 | wardrum | counters | rare | 0 | `assets/icons/cards/card_wardrum.png` |
| 53 | silence | counters | common | 1 | `assets/icons/cards/card_silence.png` |
| 54 | graveSalt | counters | rare | 2 | `assets/icons/cards/card_grave_salt.png` |
| 55 | tremorSense | counters | common | 3 | `assets/icons/cards/card_tremor_sense.png` |
| 56 | giantSlayer | counters | rare | 7 | `assets/icons/cards/card_giant_slayer.png` |
| 57 | bloodPact | risk | epic | 9 | `assets/icons/cards/card_blood_pact.png` |
| 58 | goldFever | risk | epic | 9 | `assets/icons/cards/card_gold_fever.png` |
| 59 | berserk | risk | epic | 9 | `assets/icons/cards/card_berserk.png` |
| 60 | lastStand | risk | epic | 10 | `assets/icons/cards/card_last_stand.png` |

Card icons are the largest single art block: 60 files. Placeholder policy: a solid silhouette
of the card's family colour plus a 1-pixel border, at 256x256, so the card sheet reads
correctly before any final art exists.

## 5. Heroes (8 models, 8 icons, 8 portraits)

Model budget per hero: 4,000 tris, one 1024x1024 atlas, eight animation clips (`idle`, `run`,
`attack_sword`, `attack_alt`, `cast`, `hit`, `die`, `celebrate`). The model faces +Z in the
file; Godot's forward is -Z, so the facing helper in `render/units.gd` handles it once
(port plan 2.15, trap 1). Import scale per hero lives in the constant table in
`render/units.gd`, not in the model, so an art change is one number. The icon and portrait beside each hero are CC0 pack glyphs (3.5), not part of the
model record.

| # | Hero id | Model | Icon | Portrait | Source | Licence |
|---|---|---|---|---|---|---|
| 1 | `rogue` | `assets/models/heroes/hero_rogue.glb` **committed (E1)** | `assets/icons/heroes/hero_rogue.png` | `assets/icons/heroes/hero_rogue_portrait.png` | KayKit Adventurers, Rogue | CC0 |
| 2 | `tinker` | `assets/models/heroes/hero_rogue.glb`, the rogue's own body (T9.2/T9.3) | `assets/icons/heroes/hero_tinker.png` | `assets/icons/heroes/hero_tinker_portrait.png` | KayKit Adventurers, Rogue body, kitbashed pack | CC0 |
| 3 | `ranger` | `assets/models/heroes/hero_ranger.glb` **committed** (Adventurers 2.0, Ranger), scene `scenes/units/heroes/hero_ranger.tscn`, driven by the shared `Rig_Medium` library: the 2.0 rig has the same 23 bones by name. No `data/heroes/ranger.tres` exists yet, so the body is ready but the hero is not in the roster | `assets/icons/heroes/hero_ranger.png` | `assets/icons/heroes/hero_ranger_portrait.png` | KayKit Adventurers 2.0, Ranger | CC0 |
| 4 | `falconer` | `assets/models/heroes/hero_falconer.glb` **committed (T9.3)** | `assets/icons/heroes/hero_falconer.png` | `assets/icons/heroes/hero_falconer_portrait.png` | KayKit Adventurers 1.0, Rogue_Hooded, the nearest body to a Ranger in the published pack + Quaternius bat as the falcon | CC0 |
| 5 | `warden` | `assets/models/heroes/hero_warden.glb` **committed (T9.3)** | `assets/icons/heroes/hero_warden.png` | `assets/icons/heroes/hero_warden_portrait.png` | KayKit Adventurers 1.0, Barbarian | CC0 |
| 6 | `alchemist` | `assets/models/heroes/hero_alchemist.glb` **committed (T9.3)** | `assets/icons/heroes/hero_alchemist.png` | `assets/icons/heroes/hero_alchemist_portrait.png` | KayKit Adventurers 1.0, Mage + Kenney cannonball as the flask | CC0 |
| 7 | `necromancer` | `assets/models/kaykit/skeletons/Skeleton_Mage.glb` **committed (E1)** | `assets/icons/heroes/hero_necromancer.png` | `assets/icons/heroes/hero_necromancer_portrait.png` | KayKit Skeletons, Mage variant | CC0 |
| 8 | `bannerlord` | `assets/models/heroes/hero_bannerlord.glb` **committed (T9.3)** | `assets/icons/heroes/hero_bannerlord.png` | `assets/icons/heroes/hero_bannerlord_portrait.png` | KayKit Adventurers 1.0, Knight + Kenney banner as the prop | CC0 |

Animation libraries are not content: they are the KayKit `Rig_Medium` clips, shared by every
character built on that skeleton, and they ship as their own GLB because the rig is authored
that way (port plan 2.5). One file per library, committed once, imported with animations on.

Three things about the four bodies committed at T9.3. The pack is the 1.0 release of the same
Adventurers pack the rogue came from; 2.0 is the one that ships the Ranger, and it is published
only on itch, so the falconer wears `Rogue_Hooded` instead and the ranger row above stays empty
rather than borrowing a body that does not exist. Each body shipped with all 76 of the pack's
clips embedded, 3.6 MB apiece, so the animations were stripped out of the file (mesh, skin,
materials and the embedded texture kept) and the body is driven by the shared `Rig_Medium`
library instead, which is 310 to 380 KB per hero. That library is authored against the
`Rig_Medium` armature and the 1.0 bodies call theirs `Rig`, so `render/units.gd` re-points every
track at the body's own skeleton and binds it by bone name; the two rigs share all 23 bones.
The Skeletons pack ships no animation files at all (no `Animations` folder, and each character
GLB carries zero clips), which is why the necromancer's body is driven the same way.

| # | File | Clips used | Source | Licence |
|---|---|---|---|---|
| A1 | `assets/models/heroes/anim_rig_medium_movement.glb` **committed (E1)** | `Running_A` (move loop), `Walking_A/B/C`, `Jump_*`, `T-Pose` | KayKit Adventurers 2.0, `Rig_Medium_MovementBasic` | CC0 |
| A2 | `assets/models/heroes/anim_rig_medium_general.glb` **committed (E1)** | `Idle_A` (rest loop), `Throw` (the waist-up slash), `Death_*`, `Hit_*`, `Use_Item` | KayKit Adventurers 2.0, `Rig_Medium_General` | CC0 |

## 6. Enemies (12 models, 12 icons)

Model budget: 2,000 tris, 512x512 atlas, five clips (`idle`, `walk`, `attack`, `hit`, `die`).
Flying kinds also need a `fly` idle. A kind whose mechanic changes its silhouette (Burrower
submerged, Sapper with a pick) needs that variant in the same file as a second animation or a
second mesh node, not a second file. The 12 icons are renders of these models (3.5).

| # | Enemy id | Tier | From wave | Model (scene over file) | Icon | Source | Licence |
|---|---|---|---|---|---|---|---|
| 1 | `warrior` | 0 | 1 | `scenes/units/enemies/enemy_warrior.tscn` over `assets/models/kaykit/skeletons/Skeleton_Warrior.glb` | `assets/icons/enemies/enemy_warrior.png` | KayKit Skeletons, Warrior | CC0 1.0 |
| 2 | `minion` | 0 | 3 | `scenes/units/enemies/enemy_minion.tscn` over `assets/models/kaykit/skeletons/Skeleton_Minion.glb` | `assets/icons/enemies/enemy_minion.png` | KayKit Skeletons, Minion | CC0 1.0 |
| 3 | `bat` | 0 | 6 | `scenes/units/enemies/enemy_bat.tscn` over `assets/models/quaternius/monsters/bat.glb` | `assets/icons/enemies/enemy_bat.png` | Quaternius Animated Monster Pack, Bat | CC0 1.0 |
| 4 | `mage` | 0 | 8 | `scenes/units/enemies/enemy_mage.tscn` over `assets/models/kaykit/skeletons/Skeleton_Mage.glb` | `assets/icons/enemies/enemy_mage.png` | KayKit Skeletons, Mage | CC0 1.0 |
| 5 | `shieldbearer` | 1 | 7 | `scenes/units/enemies/enemy_shieldbearer.tscn` over `assets/models/quaternius/monsters/Orc.gltf` | `assets/icons/enemies/enemy_shieldbearer.png` | Quaternius Ultimate Monsters, Orc | CC0 1.0 |
| 6 | `golem` | 2 | 7 | `scenes/units/enemies/enemy_golem.tscn` over `assets/models/quaternius/monsters/Yeti.gltf` | `assets/icons/enemies/enemy_golem.png` | Quaternius Ultimate Monsters, Yeti | CC0 1.0 |
| 7 | `necromancer` | 3 | 7 | `scenes/units/enemies/enemy_necromancer.tscn` over `assets/models/quaternius/monsters/Ghost_Skull.gltf` | `assets/icons/enemies/enemy_necromancer.png` | Quaternius Ultimate Monsters, Ghost Skull | CC0 1.0 |
| 8 | `harpy` | 4 | 7 | `scenes/units/enemies/enemy_harpy.tscn` over `assets/models/quaternius/monsters/Hywirl.gltf` | `assets/icons/enemies/enemy_harpy.png` | Quaternius Ultimate Monsters, Hywirl | CC0 1.0 |
| 9 | `burrower` | 5 | 7 | `scenes/units/enemies/enemy_burrower.tscn` over `assets/models/quaternius/monsters/Monkroose.gltf` | `assets/icons/enemies/enemy_burrower.png` | Quaternius Ultimate Monsters, Monkroose | CC0 1.0 |
| 10 | `sapper` | 6 | 7 | `scenes/units/enemies/enemy_sapper.tscn` over `assets/models/quaternius/monsters/Ninja.gltf` | `assets/icons/enemies/enemy_sapper.png` | Quaternius Ultimate Monsters, Ninja | CC0 1.0 |
| 11 | `hexer` | 7 | 7 | `scenes/units/enemies/enemy_hexer.tscn` over `assets/models/quaternius/monsters/Wizard.gltf` | `assets/icons/enemies/enemy_hexer.png` | Quaternius Ultimate Monsters, Wizard | CC0 1.0 |
| 12 | `leech` | 8 | 7 | `scenes/units/enemies/enemy_leech.tscn` over `assets/models/quaternius/monsters/Squidle.gltf` | `assets/icons/enemies/enemy_leech.png` | Quaternius Ultimate Monsters, Squidle | CC0 1.0 |

## 7. Bosses (11 models)

Model budget: 6,000 tris, 1024x1024 atlas, the same five clips plus one `mechanic` clip. Nine
of the eleven are scaled and re-materialled variants of an existing enemy, which is why the
count is affordable. The other two are the Usurper and its ascended form, which use the knight
model with a dark material and, in the ascended case, an emissive variant.

| # | Boss id | Tier | Model | Built from | Licence |
|---|---|---|---|---|---|
| 1 | `skeleton_warlord` | 0 | `assets/models/bosses/boss_skeleton_warlord.glb` | KayKit Skeletons, Warrior, x1.4 scale, crown | CC0 |
| 2 | `shield_captain` | 1 | `assets/models/bosses/boss_shield_captain.glb` | Shieldbearer, x1.4 scale, cape | CC0 |
| 3 | `golem_heart` | 2 | `assets/models/bosses/boss_golem_heart.glb` | Golem, x1.3 scale, crystal core | CC0 |
| 4 | `grave_lord` | 3 | `assets/models/bosses/boss_grave_lord.glb` | Necromancer enemy, x1.4 scale, staff | CC0 |
| 5 | `harpy_queen` | 4 | `assets/models/bosses/boss_harpy_queen.glb` | Harpy, x1.4 scale, crest | CC0 |
| 6 | `burrow_king` | 5 | `assets/models/bosses/boss_burrow_king.glb` | Burrower, x1.5 scale | CC0 |
| 7 | `siege_master` | 6 | `assets/models/bosses/boss_siege_master.glb` | Sapper, x1.4 scale, banner | CC0 |
| 8 | `hexer_lord` | 7 | `assets/models/bosses/boss_hexer_lord.glb` | Hexer, x1.4 scale, mask | CC0 |
| 9 | `leech_mother` | 8 | `assets/models/bosses/boss_leech_mother.glb` | Leech, x1.5 scale | CC0 |
| 10 | `usurper` | 9 | `assets/models/bosses/boss_usurper.glb` | KayKit Adventurers, Knight, dark material | CC0 |
| 11 | `usurper_ascendant` | 10 | `assets/models/bosses/boss_usurper_ascendant.glb` | Reuse of usurper, emissive material + VFX | CC0 |

## 8. Towers (8 towers, 7 levels each, 56 models)

Each tower needs a model per level, because the level is visible in the silhouette and the
player has to read the board at a glance. Cost is the reason the bake exists: 56 models is
fine on disk, 56 draw calls is not, so every assembled level is merged into one `ArrayMesh`
per material by `tools/merge_static.gd` and saved as `assets/baked/tower_<id>_<n>.res`.

Budget per level: 1,200 tris, one shared 1024x1024 atlas per tower. Level 7 is the same
silhouette as level 6 with one added element (a flag, a crystal, a second barrel), so the
ladder reads at a glance without seven distinct models per tower.

| Tower id | Unlock | Cost | Levels | Model pattern | Baked mesh pattern | Source |
|---|---|---|---|---|---|---|
| `watchtower` | start | 45 | 7 | `assets/models/towers/tower_watchtower_l<1-7>.glb` | `assets/baked/tower_watchtower_<1-7>.res` | KayKit Tower Defense, round base + lookout |
| `archer` | start | 60 | 7 | `assets/models/towers/tower_archer_l<1-7>.glb` | `assets/baked/tower_archer_<1-7>.res` | KayKit Tower Defense, archer tower |
| `cannon` | start | 120 | 7 | `assets/models/towers/tower_cannon_l<1-7>.glb` | `assets/baked/tower_cannon_<1-7>.res` | KayKit Tower Defense, cannon tower |
| `mortar` | 1 | 180 | 7 | `assets/models/towers/tower_mortar_l<1-7>.glb` | `assets/baked/tower_mortar_<1-7>.res` | KayKit Tower Defense, cannon + elevated barrel |
| `ballista` | 3 | 200 | 7 | `assets/models/towers/tower_ballista_l<1-7>.glb` | `assets/baked/tower_ballista_<1-7>.res` | KayKit Tower Defense, ballista |
| `banner` | 5 | 160 | 2 | `assets/models/towers/tower_banner_l<1-7>.glb` | `assets/baked/tower_banner_<1-7>.res` | KayKit Castle Kit, banner pole |
| `arc` | 6 | 240 | 7 | `assets/models/towers/tower_arc_l<1-7>.glb` | `assets/baked/tower_arc_<1-7>.res` | KayKit Tower Defense, crystal tower |
| `frost` | 9 | 260 | 7 | `assets/models/towers/tower_frost_l<1-7>.glb` | `assets/baked/tower_frost_<1-7>.res` | KayKit Tower Defense, crystal tower, blue material |

### Tower icons (8)

One 256x256 PNG per tower for the build menu and the tower card. The icon shows the tower at
its silhouette, not its level; level is the number badge, a UI element. The eight files are CC0 pack glyphs (3.5). These were missing
from the first manifest even though `docs/ARCHITECTURE.md` section 3 lists `icons/towers/`.

| Tower id | Icon file |
|---|---|
| `watchtower` | `assets/icons/towers/tower_watchtower.png` |
| `archer` | `assets/icons/towers/tower_archer.png` |
| `cannon` | `assets/icons/towers/tower_cannon.png` |
| `mortar` | `assets/icons/towers/tower_mortar.png` |
| `ballista` | `assets/icons/towers/tower_ballista.png` |
| `banner` | `assets/icons/towers/tower_banner.png` |
| `arc` | `assets/icons/towers/tower_arc.png` |
| `frost` | `assets/icons/towers/tower_frost.png` |

Banner has 2 levels and Frost scales its slow rather than its damage (bible 5.4), so those two
use the same 7 models with the level 3 to 7 variants disabled in their `TowerDef`.

## 9. Tools (8 icons)

The eight icons are CC0 pack glyphs (3.5).

| # | Tool id | Rarity | Unlock | Charges | Price | Icon file |
|---|---|---|---|---|---|---|
| 1 | `masonry` | common | start | 3 | 60 + 8w | `assets/icons/tools/tool_masonry.png` |
| 2 | `frostFlask` | common | T1 | 2 | 50 + 8w | `assets/icons/tools/tool_frost_flask.png` |
| 3 | `rally` | rare | 3 | 2 | 180 | `assets/icons/tools/tool_rally.png` |
| 4 | `barricade` | rare | T5 | 2 | 50 + 8w | `assets/icons/tools/tool_barricade.png` |
| 5 | `powderKeg` | common | T6 | 2 | 55 + 9w | `assets/icons/tools/tool_powder_keg.png` |
| 6 | `volley` | rare | 7 | 2 | 100 + 6w | `assets/icons/tools/tool_volley.png` |
| 7 | `conscription` | epic | T9 | 2 | 50 + 8w | `assets/icons/tools/tool_conscription.png` |
| 8 | `truce` | epic | T10 | 2 | 50 + 8w | `assets/icons/tools/tool_truce.png` |

Tool icons are 256x256 and read at 96x96 in the button row, so the silhouette has to survive a
70% downscale.

The five tools T10.2 landed carry the prices the bench measured, not the ones this table first
carried: the earlier `70 + 9w` for the Frost Flask was never affordable to the bench's player, and
a price a run never pays is not a price. Each of the five is in `tests/bench/cases/<tool>.json`
with the measured share in `docs/TASKS.md` T10.2. Charges are 2 across the five so a charge is
small enough to be bought mid run and the total still lands in the 3.5% to 7% band.

The Unlock column is the threat tier the tool opens at and is what the data's `unlock_tier` becomes
when that tier exists: the bible's own values, T1, T5, T6, T9 and T10. The data carries `-1` today,
so a tier 0 run still has all five, because `data/threats` holds only tier 0 and a tool gated behind
a tier nobody can play is content that is simply gone. When the tiers land, each tool's
`unlock_tier` becomes the number in this column and it switches on at that tier with no code
change; `Tools.fill_charges` already enforces it.

**Icons.** The five tools point at the icon files already committed in `assets/icons/tools`, so
the row has its picture from the day the tool lands and nothing waits on art. Every one of those
files, like every card icon beside them, is a placeholder tile with its own name printed on it:
the committed set is a layout stand-in, not art. The paths are right and the size is right; what
is still owed is real tool art drawn over the same filenames.

## 10. Props, helpers and projectiles

| Asset | Path | Budget | Notes |
|---|---|---|---|
| Castle, level 1 | `assets/models/props/castle_l1.glb` | 8,000 tris | Three levels, not five (port plan 3.12) |
| Castle, level 2 | `assets/models/props/castle_l2.glb` | 8,000 tris | |
| Castle, level 3 | `assets/models/props/castle_l3.glb` | 8,000 tris | Banners and the high roof |
| Castle, damaged states | `assets/models/props/castle_l1_dmg.glb` etc. | 8,000 tris | One variant per level, cracks and rubble |
| Hut, levels 1 to 5 | `assets/models/props/hut_l<1-5>.glb` | 1,500 tris | Capacity is visible |
| Kennel, levels 1 to 5 | `assets/models/props/kennel_l<1-5>.glb` | 1,500 tris | |
| Build pad | `assets/models/props/pad_build.glb` | 200 tris | Glowing ring |
| Upgrade pad | `assets/models/props/pad_upgrade.glb` | 200 tris | |
| Power pad | `assets/models/props/pad_power.glb` | 200 tris | |
| Coin table | `assets/models/props/table.glb` | 600 tris | Coins stack on it |
| Coin | `assets/models/props/coin.glb` | 60 tris | Drawn as a `MultiMesh`, 4,000 instances |
| Peon | `assets/models/props/helper_peon.glb` | 1,200 tris | KayKit, CC0 |
| Wolf | `assets/models/props/helper_wolf.glb` | 1,200 tris | KayKit animals, CC0 |
| Hero skeleton | `assets/models/props/helper_skeleton.glb` | 1,200 tris | Necromancer hero's raised units |
| Falcon | `assets/models/props/helper_falcon.glb` | 600 tris | Falconer hero |
| Trap pad | `assets/models/props/trap.glb` | 150 tris | Tinker's level 7 trap |
| Barricade | `assets/models/props/barricade.glb` | 400 tris | Barricade tool |
| Arrow projectile | `assets/models/props/proj_arrow.glb` | 20 tris | |
| Cannonball projectile | `assets/models/props/proj_cannonball.glb` | 40 tris | |
| Mortar shell | `assets/models/props/proj_mortar.glb` | 40 tris | |
| Ballista bolt | `assets/models/props/proj_bolt.glb` | 20 tris | |
| Flask | `assets/models/props/proj_flask.glb` | 60 tris | Alchemist |
| Arc bolt | `assets/models/props/proj_arc.glb` | 20 tris | Drawn with a chain shader |
| Scenery: 3 tree species | `assets/models/scenery/tree_a.glb` (also `tree_b.glb`, `tree_c.glb`) | 800 tris each | 12 angular sectors, 3 species each, `MultiMesh` per species per sector |
| Scenery: rocks | `assets/models/scenery/rock_a.glb` (also `rock_b.glb`) | 200 tris each | |
| Scenery: grass tuft | `assets/models/scenery/grass.glb` | 40 tris | Instanced, shadows off |
| Ground | `assets/models/scenery/ground.glb` | 2,000 tris | One plane with the play radius baked in |

## 11. UI elements

Twenty-two of the 25 placeholder UI files are retired. They were flat chips standing in for
frames, panels, bars and buttons that the theme draws as `StyleBoxFlat` and that nothing in the
repo referenced: only `rarity_gem_common`, `build_button` and `threat_badge` are used, and they
stay. The four card and hero frame paths are retired rather than deleted, so the path is still
there if a direction ever wants carved frames instead of a border; there is no file behind them
and no call site. Wiring a real frame set means sourcing a CC0 UI pack, slicing nine-patches and
replacing theme entries, which is a direction-level decision, not a placeholder.

All UI art lives in `assets/icons/ui/`. Sizes are the source size; the theme scales by
`Control` anchors and never by bitmap resampling, so a nine-patch is stretched only along its
margins. The exception is the 16 glyph rows, coin through chevron and the four stat icons: they
are CC0 pack glyphs (3.5) at the pack's 100 or 128 px, and the size in their row is the size
the UI draws them at, not the file size.

| Element | File | Size | Notes |
|---|---|---|---|
| Card frame common | `assets/icons/ui/card_frame_common.png` | retired | Reserved path, no file. The frame is drawn by the theme today; if we ever want art instead of a border, it lands here |
| Card frame rare | `assets/icons/ui/card_frame_rare.png` | retired | Reserved path, no file. The frame is drawn by the theme today; if we ever want art instead of a border, it lands here |
| Card frame epic | `assets/icons/ui/card_frame_epic.png` | retired | Reserved path, no file. The frame is drawn by the theme today; if we ever want art instead of a border, it lands here |
| Rarity gem common | `assets/icons/ui/rarity_gem_common.png` | 16x16 | Rarity pip |
| Icon coin | `assets/icons/ui/icon_coin.png` | 48x48 | Coin counter |
| Icon wave | `assets/icons/ui/icon_wave.png` | 48x48 | Wave counter |
| Icon castle hp | `assets/icons/ui/icon_castle_hp.png` | 48x48 | Castle health |
| Icon sound on | `assets/icons/ui/icon_sound_on.png` | 48x48 | Sound on |
| Icon sound off | `assets/icons/ui/icon_sound_off.png` | 48x48 | Sound off |
| Icon music on | `assets/icons/ui/icon_music_on.png` | 48x48 | Music on |
| Icon music off | `assets/icons/ui/icon_music_off.png` | 48x48 | Music off |
| Icon pause | `assets/icons/ui/icon_pause.png` | 48x48 | Pause |
| Icon reroll | `assets/icons/ui/icon_reroll.png` | 48x48 | Reroll |
| Icon lock | `assets/icons/ui/icon_lock.png` | 32x32 | Locked content |
| Icon check | `assets/icons/ui/icon_check.png` | 32x32 | Completed |
| Icon chevron | `assets/icons/ui/icon_chevron.png` | 32x32 | List affordance |
| Build button | `assets/icons/ui/build_button.png` | 128x128 | Build action |
| Threat badge | `assets/icons/ui/threat_badge.png` | 64x64 | Threat tier badge |
| Hero frame | `assets/icons/ui/hero_frame.png` | retired | Reserved path, no file. The frame is drawn by the theme today; if we ever want art instead of a border, it lands here |
| Stat icon dps | `assets/icons/ui/stat_icon_dps.png` | 24x24 | Damage stat |
| Stat icon hp | `assets/icons/ui/stat_icon_hp.png` | 24x24 | Health stat |
| Stat icon speed | `assets/icons/ui/stat_icon_speed.png` | 24x24 | Speed stat |
| Stat icon magnet | `assets/icons/ui/stat_icon_magnet.png` | 24x24 | Magnet stat |

Fonts: `assets/fonts/font_ui.ttf` (regular and bold weights in one family) and
`assets/fonts/font_display.ttf` for the title and the card names. Both SIL OFL 1.1, with
`assets/fonts/OFL.txt` beside them. The theme sets four sizes: 14 for body, 18 for card text,
24 for numbers, 40 for the title. Spanish accents and the inverted question mark have to be in
the glyph set, which is why the font choice is a licence question and a coverage question at
once.

## 12. Audio

### 12.1 Sound effects

WAV, mono, 44.1 kHz, 16 bit, no loop. The rows marked `prototype` come from the prototype's
own synth, rendered once offline (port plan 2.8): 25 effects, and with the five sample variants
of nine groups that is 65 files and well under 1 MB. The rows marked `new` have no source in
the prototype and need synthesising in the same style: short, dry, no reverb, one octave of
variation across the five sample variants.

| # | File | Sound | Length (s) | Source |
|---|---|---|---|---|
| 1 | `assets/audio/sfx/ui_tap.wav` | UI tap | 0.08 | prototype |
| 2 | `assets/audio/sfx/ui_open.wav` | Panel open | 0.25 | prototype |
| 3 | `assets/audio/sfx/ui_close.wav` | Panel close | 0.20 | prototype |
| 4 | `assets/audio/sfx/ui_deny.wav` | Denied | 0.25 | prototype |
| 5 | `assets/audio/sfx/card_offer.wav` | Card offer appears | 0.60 | prototype |
| 6 | `assets/audio/sfx/card_pick.wav` | Card picked | 0.35 | prototype |
| 7 | `assets/audio/sfx/coin_pickup.wav` | Coin pickup | 0.10 | prototype |
| 8 | `assets/audio/sfx/coin_drop.wav` | Coin lands | 0.08 | prototype |
| 9 | `assets/audio/sfx/build_start.wav` | Pad payment starts | 0.40 | prototype |
| 10 | `assets/audio/sfx/build_done.wav` | Tower raised | 0.70 | prototype |
| 11 | `assets/audio/sfx/upgrade.wav` | Tower upgraded | 0.55 | prototype |
| 12 | `assets/audio/sfx/tower_fire_archer.wav` | Archer shot | 0.12 | prototype |
| 13 | `assets/audio/sfx/tower_fire_cannon.wav` | Cannon shot | 0.30 | prototype |
| 14 | `assets/audio/sfx/arrow_hit.wav` | Arrow impact | 0.10 | prototype |
| 15 | `assets/audio/sfx/cannon_blast.wav` | Cannon impact | 0.40 | prototype |
| 16 | `assets/audio/sfx/enemy_hit.wav` | Enemy hit | 0.08 | prototype |
| 17 | `assets/audio/sfx/enemy_die.wav` | Enemy dies | 0.30 | prototype |
| 18 | `assets/audio/sfx/boss_spawn.wav` | Boss arrives | 1.20 | prototype |
| 19 | `assets/audio/sfx/boss_die.wav` | Boss dies | 1.60 | prototype |
| 20 | `assets/audio/sfx/castle_hit.wav` | Castle damaged | 0.35 | prototype |
| 21 | `assets/audio/sfx/wave_start.wav` | Wave starts | 0.50 | prototype |
| 22 | `assets/audio/sfx/wave_clear.wav` | Wave cleared | 0.80 | prototype |
| 23 | `assets/audio/sfx/hero_sword.wav` | Hero sword swing | 0.15 | prototype |
| 24 | `assets/audio/sfx/hero_bow.wav` | Hero bow release | 0.12 | prototype |
| 25 | `assets/audio/sfx/hero_hurt.wav` | Hero takes damage | 0.20 | prototype |
| 26 | `assets/audio/sfx/hero_dash.wav` | Shadowstep | 0.30 | new |
| 27 | `assets/audio/sfx/hero_shout.wav` | Warden shout | 0.60 | new |
| 28 | `assets/audio/sfx/hero_volley.wav` | Ranger volley | 0.35 | new |
| 29 | `assets/audio/sfx/falcon_cry.wav` | Falcon cry | 0.25 | new |
| 30 | `assets/audio/sfx/tower_fire_mortar.wav` | Mortar launch | 0.35 | new |
| 31 | `assets/audio/sfx/tower_fire_ballista.wav` | Ballista release | 0.30 | new |
| 32 | `assets/audio/sfx/tower_fire_arc.wav` | Arc discharge | 0.25 | new |
| 33 | `assets/audio/sfx/tower_slow.wav` | Frost pulse | 0.60 | new |
| 34 | `assets/audio/sfx/banner_aura.wav` | Banner hum | 1.00 | new |
| 35 | `assets/audio/sfx/mage_heal.wav` | Mage heal | 0.45 | new |
| 36 | `assets/audio/sfx/skeleton_raise.wav` | Raise dead | 0.70 | new |
| 37 | `assets/audio/sfx/submerge.wav` | Burrower submerges | 0.40 | new |
| 38 | `assets/audio/sfx/hex_disable.wav` | Tower disabled | 0.50 | new |
| 39 | `assets/audio/sfx/leech_drain.wav` | Leech drains | 0.50 | new |
| 40 | `assets/audio/sfx/trap_trigger.wav` | Trap detonates | 0.35 | new |
| 41 | `assets/audio/sfx/tool_use.wav` | Tool spent | 0.30 | new |
| 42 | `assets/audio/sfx/freeze.wav` | Freeze applied | 0.50 | new |
| 43 | `assets/audio/sfx/barricade_place.wav` | Barricade placed | 0.40 | new |
| 44 | `assets/audio/sfx/keg_blast.wav` | Powder keg blast | 0.55 | new |
| 45 | `assets/audio/sfx/truce.wav` | Truce begins | 0.70 | new |
| 46 | `assets/audio/sfx/level_up.wav` | Card or hero levelled | 0.80 | new |
| 47 | `assets/audio/sfx/chest_open.wav` | Chest opens | 0.90 | new |
| 48 | `assets/audio/sfx/run_win.wav` | Run won | 1.80 | new |
| 49 | `assets/audio/sfx/run_lose.wav` | Run lost | 1.80 | new |

The files are rendered by `tools/audio/render_sfx.py` and `tools/audio/render_music.py`, which
carry the prototype's synth offline (port plan 2.8) and are the record of how each row was
made. Two notes on this table:

- The prototype's five sample variants of a Kenney impact group are not separate files here.
  The manifest lists 49 sound rows and `agents.md` section 8 makes a file outside this table a
  review blocker, so the variants live in the playback layer: `Sfx` varies pitch and gain per
  play the way `audio.ts` did, over the one rendered sound.
- The stated lengths are met exactly, mono 44.1 kHz 16 bit, and the music loops are whole bars
  at 90 BPM (24, 18 and 12 bars) so the loop point is bar 0. The prototype's tempo is 88, which
  cannot land on these lengths at a whole number of bars.

Rendered sizes: 49 sound effects at 2.06 MB, three music loops at 2.70 MB, 4.76 MB together.
That is over the 2 MB audio budget in section 2, and the 24.43 s of sound at the stated format
alone is 2.06 MB of it; see the note under E7 in `docs/TASKS.md`.

### 12.2 Music

| File | Use | Length | Format | Source |
|---|---|---|---|---|
| `assets/audio/music/music_run.ogg` | A run, from wave 1 to the boss | 64 s loop | OGG Vorbis, stereo, 44.1 kHz | Rendered from the prototype's 16-bar scheduler |
| `assets/audio/music/music_menu.ogg` | The lobby: title, collection, deck builder | 48 s loop | OGG Vorbis, stereo, 44.1 kHz | Same scheduler, rendered as a bed: kit out, pad and bass held across the bar line, loop rendered as a circle so the loop point is one more bar line |
| `assets/audio/music/music_boss.ogg` | The final boss only, optional | 32 s loop | OGG Vorbis, stereo, 44.1 kHz | Same scheduler, transposed |

Music is one `AudioStreamPlayer` per track, one stream at a time, loop points set in the
import. If the boss track is cut for budget, nothing else changes.

## 13. Application and store assets

| Asset | Path | Size | Notes |
|---|---|---|---|
| App icon | `assets/branding/icon_1024.png` | 1024x1024 | No alpha on iOS, alpha allowed on Android |
| Android adaptive icon, foreground | `assets/branding/icon_adaptive_fg.png` | 432x432 | Safe zone 66% |
| Android adaptive icon, background | `assets/branding/icon_adaptive_bg.png` | 432x432 | Flat colour or gradient |
| Web favicon | `assets/branding/favicon.png` | 64x64 | |
| PWA icon | `assets/branding/icon_pwa_192.png`, `icon_pwa_512.png` | 192, 512 | Maskable safe zone |
| Splash | `assets/branding/splash.png` | 1280x1920 | Portrait, logo centred |
| Web social card | `assets/branding/og_1200x630.png` | 1200x630 | For the Pages link preview |
| Google Play feature graphic | `assets/store/play_feature_1024x500.png` | 1024x500 | |
| Play screenshots | `assets/store/play_<n>_1080x1920.png` | 1080x1920, 6 shots | Portrait phone |
| Play tablet screenshots | `assets/store/play_tablet_<n>_1600x2560.png` | 1600x2560, 4 shots | Required for tablet listing |
| App Store screenshots, 6.7 inch | `assets/store/ios_67_<n>_1290x2796.png` | 1290x2796, 6 shots | iPhone 15 Pro Max class |
| App Store screenshots, 6.5 inch | `assets/store/ios_65_<n>_1242x2688.png` | 1242x2688, 6 shots | |
| App Store screenshots, iPad | `assets/store/ios_ipad_<n>_2048x2732.png` | 2048x2732, 4 shots | If the tablet build ships |

Screenshots are captures of the running game with the final UI, not mockups. Six per phone
listing: title, a mid-run board, the card sheet, the collection, a boss, the run end chest.

## 14. Localisation

| File | Format | Contents |
|---|---|---|
| `data/i18n/strings.csv` | CSV, UTF-8, `keys,en,es` | Every player-visible string. About 128 carried over from the prototype plus roughly 400 new: 60 cards times name and description, 8 heroes, 12 enemies, 11 bosses, 8 towers, 8 tools, 11 threat tiers, and the UI |

The CSV is data, not an asset, but it is listed here because it is authored content with the
same review rules. Spanish is the second column from day one if decision D5 goes that way;
if English ships first, the `es` column stays in the file and is filled before the store
submission.

## 15. Counts

| Category | Files |
|---|---|
| Card icons | 60 |
| Hero models, icons, portraits | 24 |
| Enemy models, icons | 24 |
| Boss models | 11 |
| Tower models and baked meshes | 56 + 56 |
| Tool icons | 8 |
| Props, helpers, projectiles | 32 |
| Scenery | 6 |
| UI elements | 23 |
| Sound effects | 49 |
| Music | 3 |
| Fonts and licence | 3 |
| Branding and store | 15 |
| **Total files** | **388** |

The three art blocks that dominate the work are the 60 card icons, the 56 tower level models
and the 12 enemy models. Everything else is small or is a kitbash of something already in a
CC0 pack.

Of the 145 icon files, 120 are CC0 pack glyphs (3.5), 22 are retired (11) and 3 are still
placeholders. The hero icons are renders of the models (3.6).
