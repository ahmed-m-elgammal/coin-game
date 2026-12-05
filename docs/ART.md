# ART: Coinkeep's visual identity

Status: v1.0, 5 December 2026. Read only against main at `7b78f02`: nothing in this document is
applied to the game yet. `docs/ARCHITECTURE.md` owns structure, `docs/ASSETS.md` owns files and
licences, this page owns how the game looks and how a control is built.

The reference is the user's lobby style pick, option 1 Classic Castle: blue sky over a green
field, a stone keep with blue roofs, a glossy gold logo, a yellow Play button, dark navy rounded
panels, a bottom tab bar. The user's rule on top of it: a tile for a system that does not exist
stays visibly locked with a Soon tag, and no counter shows a number nothing produces.

## 1. The identity in one paragraph

A sunlit low-poly courtyard, and on top of it navy-slate signage with hammered gold. The world
is bright, saturated and cheap to render: flat-shaded kits, one green field, sand paths, stone,
terracotta. The UI is the opposite in value and temperature: deep desaturated blue panels that
make the field read as daylight, a single gold accent that means value or the one action on the
screen, and cream text. Gold is a material, not a colour scheme: it appears on the logo, on the
button that starts or advances the game, and on a number you are earning. Everything else is
ink, slate and cream.

Three rules do most of the work:

1. **One gold action per screen.** Play in the lobby, Build in a run. If two things on a screen
   are gold, neither is the action.
2. **A colour means something or it is not there.** Red is damage. Green is a good number.
   Blue and purple are rarity. None of them is a button face.
3. **A locked thing looks locked.** Dimmed, a lock, a Soon tag, not pressable. No counter shows
   a number that no system produces.

## 2. Palette

Hex is the truth; `ui/ui_tokens.gd` carries the same values as named constants and the theme is
built from it.

### Ink and lines

| Token | Hex | Where |
|---|---|---|
| `INK_950` | `#0A0E16` | scrims, the deepest well, the outline on words that sit on the world |
| `INK_900` | `#10151F` | HUD bar, the card sheet, dialogs |
| `INK_800` | `#18202E` | the standard panel face, tiles |
| `INK_700` | `#222C3D` | a secondary button, a slot, a raised row |
| `INK_600` | `#2E3A4E` | hover on a slate button |
| `LINE_800` | `#26303F` | dividers inside a panel |
| `LINE_700` | `#38465C` | the border of a panel |
| `LINE_500` | `#4E5F79` | the border of a button, a locked edge |

### Gold

| Token | Hex | Where |
|---|---|---|
| `GOLD_300` | `#FFE08A` | the highlight along the top of the logo |
| `GOLD_400` | `#FFC94A` | icons, gold text, a selected segment |
| `GOLD_500` | `#F5A623` | the primary action face, a cost chip, the coin |
| `GOLD_600` | `#C97C10` | the lip under the face |
| `GOLD_700` | `#8A4E06` | the outline that keeps gold readable on grass and sand |

### Text

| Token | Hex | Contrast on `INK_800` | Where |
|---|---|---|---|
| `CREAM` | `#FFF6E2` | 15.2:1 | every line a player reads |
| `CREAM_DIM` | `#D9CCB4` | 10.3:1 | the second line of a card, a caption |
| `MUTED` | `#9AA6B8` | 6.6:1 | labels of labels, a locked tile's word |

### Meaning

| Token | Hex | Contrast on `INK_800` | Where |
|---|---|---|---|
| `DANGER` | `#D8433A` | 4.3:1 (fill) | castle health, damage numbers |
| `DANGER_LIGHT` | `#F0705F` | 5.1:1 | danger as text |
| `DANGER_DEEP` | `#9E2620` | 6.0:1 (fill) | a destructive button face |
| `SUCCESS` | `#57B14A` | 6.1:1 | a stat that went up, a switch that is on |
| `INFO` | `#4A86E8` | 4.6:1 | rare rarity |
| `EPIC` | `#9B5DE5` | 3.96:1 | epic rarity as a frame or a gem only |
| `EPIC_TEXT` | `#B47BEE` | 5.4:1 | epic rarity as text, if it ever is |

Rarity is a frame edge and a gem, never the text of the card: `#8C9AAD` common, `#4A86E8` rare,
`#9B5DE5` epic.

### The world keeps these

The UI never invents a green or a sand. When something has to sit on the world it uses the
world's own values, and the outline (`INK_950`, 5 units) is what makes it readable.

`#5FA83E` grass · `#39612E` grass shade · `#E8CE93` sand · `#C4AE84` stone · `#C72B29` roof ·
`#3E7BC4` water · `#6FB6E8` sky · `#6B4224` wood

## 3. Type

Two families, both SIL OFL 1.1, both committed under `assets/fonts/`.

| Role | Family | File | Weights |
|---|---|---|---|
| Display: the logo, screen titles, big numbers | Baloo 2 ExtraBold | `font_display.ttf` | 800 |
| UI: everything a player reads | Inter | `font_ui_regular.ttf`, `font_ui_medium.ttf`, `font_ui_semibold.ttf`, `font_ui_bold.ttf` | 400, 500, 600, 700 |

Baloo 2 matches the reference's logo letterforms: a fat rounded grotesque with a high x-height.
Inter is the opposite job: a card's second line at 15 units on a 667-wide phone, and tabular
figures so a coin count going 9 to 10 does not move the label beside it.

Source: `github.com/google/fonts/tree/main/ofl/baloo2` and `.../ofl/inter`, downloaded
2026-12-05, `OFL.txt` copied verbatim to `assets/fonts/OFL-Baloo2.txt` and `OFL-Inter.txt`.
`docs/ASSETS.md` §3.2 needs a font row with those two URLs and that date.

### Scale

The scale is the one the screens are already laid out against (`UiKit.SIZE_*`), so a font swap
does not re-flow every panel.

| Token | Size | Face | Use |
|---|---|---|---|
| `SIZE_DISPLAY` | 42 | Baloo 800 | a screen title: The castle fell |
| `SIZE_HEAD` | 24 | Baloo 800 | a panel title: Choose a card, Settings |
| `SIZE_BODY` | 19 | Inter 500 | body, card text, a button's word |
| `SIZE_SMALL` | 15 | Inter 600 | the second line, a caption, a stat |
| `SIZE_MICRO` | 12 | Inter 700 | tags: SOON, EPIC · TOWER, HEROES |
| `SIZE_NUM` | 22 | Inter 700 tabular | a counter in a chip, a cost |
| `SIZE_NUM_BIG` | 30 | Inter 700 tabular | the run's payout, the castle's health |

Rules: nothing below 12. Display only for names, titles and numbers: a 42-unit Baloo sentence
is unreadable. A number that sits beside another number uses the tabular figures (a
`FontVariation` with `tnum`), never the plain weight.

### Fitting

Baloo at 42 is wider than the engine default at 42. A screen that sets a long line in
`SIZE_DISPLAY` drops to 38 rather than shrinking the font per screen. "The castle fell" at 42
fits 812 wide; check any new title at 667.

### Web budget

The five files are 1.77 MB, which is real money against the 14 MB pck budget. Subset them to
the glyphs the two locales use and the same set is about 250 KB (87% off the display face, 73%
off a UI weight), measured with:

```
pyftsubset font_display.ttf --output-file=font_display.subset.ttf \
  --unicodes="U+0000-00FF,U+0100-017F,U+2018-201D,U+2022,U+20AC" --layout-features='*'
```

That is a build step, not something to do by hand: a new locale re-runs it, and a missing glyph
in `strings.csv` is a test failure.

## 4. Shape, stroke and light

One light, from the top left. Every raised thing has a lit top edge and a dark lip under it.

| Token | Value | Use |
|---|---|---|
| `R_CHIP` | 8 | a slot, an inset, a small icon button |
| `R_BTN` | 12 | a button, the HUD bar |
| `R_PANEL` | 16 | a panel, a card |
| `R_TILE` | 18 | a lobby tile |
| `R_CTA` | 26 | the one gold action |

| Stroke | Value | Use |
|---|---|---|
| `STROKE_HAIR` | 2 | every border |
| `STROKE_STRONG` | 3 | the gold edge of a dialog |
| `LIP` | 6 | the bottom border of a chunky button |

Shadows: a panel `0,3` with an 8 blur at 35% black; a dialog `0,8` with a 20 blur at 45%; a
button `0,3` with a 5 blur at 30%, dropping to `0,1` with a 2 blur when held.

A panel is flat: one face colour, one border, one shadow. No gradient, no glass, no second
border, no inner glow. The gold face of the primary button is the only thing in the UI allowed
a sheen, and it is a lighter top edge, not a gradient.

## 5. Space and layout

`4 · 8 · 12 · 16 · 24 · 32 · 48`. Four is the hairline gap, 8 pairs two things, 12 is inside a
panel, 16 between groups, 24 between blocks, 32 a screen margin, 48 a poster margin.

Tap targets: 56 is the smallest a thumb may be asked to hit (`port plan 3.2`). A 44 square is
only for a HUD corner button that sits inside a 56 row and is never the only way to do
something. The gold action is at least 64 tall.

The design size stays 667x375 (`ui/viewport_policy.gd`), the UI is laid out in game units, and
every screen has to survive the seven sizes in `tools/ui_sweep.sh`. Nothing in this document
changes a layout rule; it changes what the boxes look like.

## 6. Components

Every component below exists as a `theme_type_variation` in `ui/coinkeep_theme.tres`, so a
control is one line: `node.theme_type_variation = "BtnPrimary"`. Sizes are the minimum; a
container may make one bigger, never smaller.

### Buttons

| Variation | Face | Text | Lip | Radius | Height | Use |
|---|---|---|---|---|---|---|
| `BtnPrimary` | `GOLD_500` | `INK_950`, Baloo 24 | `GOLD_700` | 26 | 72 | the one action: Play, Build |
| `BtnSecondary` | `INK_700` | `CREAM` | `INK_900` | 12 | 56 | Title, Play again, a normal choice |
| `BtnGhost` | transparent | `GOLD_400` | none | 12 | 56 | the quiet way out beside a primary |
| `BtnDanger` | `DANGER_DEEP` | `CREAM` | `#5E1410` | 12 | 56 | retire a run, clear a save |
| `BtnLocked` | `INK_800` | `MUTED` | `INK_900` | 12 | 56 | disabled with a reason |
| `BtnIcon` | `INK_700` | glyph `GOLD_400` | `INK_900` | 12 | 44 or 56 | gear, pause, sound, music |
| `BtnIconGold` | `GOLD_500` | glyph `INK_950` | `GOLD_700` | 8 | 28 | the add on a currency chip |
| `BtnSegOn` / `BtnSegOff` | `GOLD_500` / `INK_800` | `INK_950` / `CREAM_DIM` | `GOLD_700` / `INK_900` | 12 | 44 | difficulty |
| `BtnTab` / `BtnTabOn` | transparent | `CREAM_DIM` / `GOLD_400` | none | 8 | 40 | bottom tabs |
| `BtnTile` / `BtnTileLocked` | `INK_800` | `CREAM` / `MUTED` | `INK_950` | 18 | 46 to 58 | lobby tiles |

States: rest, hover (face lightened 6%), held (face darkened 10%, lip removed, content pushed
down 3), disabled (face at 35%, text at 45%), focus (a `GOLD_400` border, drawn by the theme and
unused on touch). A press is the lip disappearing, not a scale bounce: a HUD button that grows
under a thumb covers what it was pointing at.

### Tiles

A tile is 46 to 58 square, `INK_800`, radius 18, a 24-unit glyph in `GOLD_400` centred, and its
word under it in `SIZE_MICRO` cream with a 4-unit `INK_950` outline (the word sits on the world,
not on the tile). Live: full colour, press state, no tag. Locked: the glyph and the word in
`MUTED`, the face at `INK_800` with a `LINE_800` edge, a 13-unit lock at the top right, a
`SOON` tag (`INK_950` at 88%, radius 6, `SIZE_MICRO` at 10) across the bottom of the face, and
`disabled = true`. Nothing else marks it, and a locked tile is never animated.

Side tiles sit at the screen edge and their captions are wider than the tile: the left column
needs 96 units of margin or the words clip ("Achievements" is 88 wide at 12).

### Chips

A chip is a value with its icon: `INK_950` at 72%, a `LINE_800` border, radius 16, 32 to 40
tall, 12 padding each side, 6 between the icon and the number. Coin and gem icons are 18 to 22.
The number is `SIZE_NUM` tabular cream. An empty wallet shows `0`, not a dash and not a hidden
chip: zero is a fact, and it is what the player will spend.

A gold chip (`PanelChipGold`) is a cost on a card: `GOLD_500`, `GOLD_700` border, radius 8, the
number in `INK_950`.

### Bars

`PanelHud` holds the bar: `INK_900` at 94%, radius 12, 30 tall, an icon, the bar, the value.
The bar itself is a 14 tall well at 50% black with a 7 radius and a fill whose top 2 units are
22% lighter. Castle health is `DANGER`; value toward a cost is `GOLD_500`; a countdown is
`GOLD_400`. The value beside it is `SIZE_NUM` tabular, right aligned, 92 wide so the bar never
resizes as the number grows.

### Panels

| Variation | Face | Edge | Radius | Use |
|---|---|---|---|---|
| `PanelCard` | `INK_800` | `LINE_700` | 16 | a card, a row group |
| `PanelSheet` | `INK_900` | `LINE_700` | 20 top, 0 bottom | the card sheet, attached to the bottom |
| `PanelDialog` | `INK_900` | `GOLD_700`, 3 | 16 | a dialog that floats: run end, data error |
| `PanelHud` | `INK_900` 94% | `LINE_800` | 12 | the top bar, a bar |
| `PanelToast` | `INK_950` 92% | `LINE_800` | 12 | a confirmation |
| `PanelChip` | `INK_950` 72% | `LINE_800` | 16 | a currency pill |
| `PanelInset` | `INK_950` 45% | none | 8 | the well of a bar, a switch track |
| `PanelSlot` | `INK_700` | rarity | 8 | a deck slot |

A sheet has a handle: 64x6, `LINE_500`, radius 3, centred, 10 above the title. A dialog has one
title in `SIZE_HEAD`, body lines in `SIZE_BODY` cream-dim, and at most two ways out.

### Cards

A card row is `PanelCard` or `PanelSlot` with a 2-unit rarity border, a 16-unit gem in the
rarity colour, the name in `SIZE_BODY`, the cost as a gold chip on the right, the effect in
`SIZE_BODY` `CREAM_DIM`, and the rarity and kind as `SIZE_MICRO` `MUTED` ("EPIC · TOWER"). The
art well is `INK_950` at 60%, radius 6. Card art is 256 square, drawn for the frame.

### Switches

A switch is a 52x30 `PanelInset` with a 22 knob: `SUCCESS` when on, `SUCCESS` at 22% when off,
knob at the right when on. It is not a button with a word: a switch is a state, and a label
beside it says which state it is.

### Words on the world

Anything that sits on grass, sand or stone gets a 5-unit `INK_950` outline (`LabelCaption`). A
label on a panel never has an outline: an outline on a panel is mud.

## 7. Icons

Every icon in `assets/icons/` today is a placeholder chip: a flat category colour with the asset
id printed on it (`PLACEHOLDERS.md`). They are not a style, they are a stopgap, and they are the
largest remaining art debt in the UI.

The set to draw:

- 24-unit grid, 2-unit stroke, round caps, 2 units of padding inside the grid, no gradient, one
  colour.
- `GOLD_400` on a slate face; `CREAM` on gold; `MUTED` when disabled or locked.
- Sizes: 16 (inline in a line), 20 to 24 (a button, a bar), 28 to 32 (a tile), 40 (a hero or a
  tower on a card).
- Filled only for the coin, the gem and a rarity gem; everything else is stroke.
- Silhouettes have to read at 16 units: the wave is three crests, not a detailed sea.

Needed first, because they are on a screen today: coin, gem, wave, castle, heart, gear, pause,
sound on/off, music on/off, reroll, lock, chevron, plus, check, cards, trophy, gift, calendar,
shop, upgrade, play, chest, the eight tower types, the eight hero portraits, the twelve enemy
types, the 60 card illustrations.

## 8. In the engine

Three files, one source of truth:

- `ui/ui_tokens.gd`: the palette, the scale, the radii, the strokes, the space, and the two
  stylebox builders (`panel_box`, `button_box`) that the hand-drawn widgets share.
- `tools/build_theme.gd`: builds `ui/coinkeep_theme.tres` from the tokens. The theme is build
  output the way `assets/baked/` is: change a token, re-run, and the theme follows, so a colour
  cannot drift from the table.
- `ui/coinkeep_theme.tres`: the Theme. Set it once on the `Screen` control inside `SafeArea` and
  every child inherits it.

```
godot --headless --script tools/build_theme.gd
```

Usage in a screen:

```gdscript
var play := Button.new()
play.text = Loc.key("title.play")
play.theme_type_variation = "BtnPrimary"
```

What that replaces: `ui/ui_kit.gd`'s `panel_style`, `button_style`, `bar` and the per-node
`add_theme_stylebox_override` calls in `hud.gd`, `settings_screen.gd`, `run_end.gd` and
`card_sheet.gd`. The widgets that draw themselves (`MenuTile`, `GameButton`, `TitleLogo`,
`HeroCrest`, `TouchStick`, `CooldownSweep`) keep drawing: they read `UiTokens` instead of their
own constants, which is how five different golds become one.

Suggested order, smallest risk first:

1. Fonts in, `default_font` on the Screen. One commit, every screen changes at once, no layout
   moves. Verify with `tools/ui_sweep.sh`.
2. `UiKit` constants repointed at `UiTokens` (the palette only). Same sizes, same code.
3. The theme on the Screen, and the per-node overrides deleted screen by screen, checking the
   sweep each time.
4. `MenuTile`, `GameButton`, `TitleLogo`, `HeroCrest` reading `UiTokens` and taking their shapes
   from `UiTokens.button_box` / `panel_box`.
5. Icons replaced file for file as they are drawn.

`tools/art_sheet.gd` renders the two sheets from the theme, so a sheet can be regenerated after
any change:

```
xvfb-run -a -s "-screen 0 1600x1000x24" godot --rendering-driver opengl3 \
    --script tools/art_sheet.gd -- --out /tmp/art --mode components
```

CI: a test that re-runs `tools/build_theme.gd` and fails if the committed `.tres` differs, so a
hand edit to the theme is caught the way `check_data` catches a bad `.tres`.

## 9. What clashes today

Measured from the code and from the six screens `tools/ui_shot.gd` renders at 812x375.

### Structural

| # | What | Where | Why it clashes | Fix |
|---|---|---|---|---|
| 1 | 102 distinct hard-coded colours across `ui/` and `render/`, no shared source | all of `ui/*.gd` | Six near-blacks (`#0E1311`, `#161D18`, `#080D0A`, `#0A120D`, `#0F0D14`, `#1A120D`), three golds, two woods: nothing can be changed once | `UiTokens`, one palette |
| 2 | No font files at all: every screen, including the logo, is the engine default sans | `assets/fonts/` empty | Type is the biggest single mismatch with the reference; the logo's slab look is an accident of extrusion | the two OFL families |
| 3 | Green as a primary button face | `UiKit.button(primary=true)` used by the HUD Build button (`hud.gd:146`), settings Back, run end Play again | Green is the field's colour and the reference's Play is gold; a green Build competes with the gold Play and says "good", not "do this" | `BtnPrimary` gold, `BtnSecondary` slate |
| 4 | Five golds: `#FFD15C` `#FFC733` `#FFBD2E` `#FFC738` `#FFE873` | `ui_kit.gd:25`, `game_button.gd:11`, `title_logo.gd:10`, `menu_tile.gd:16`, `title_logo.gd:9` | Five golds read as five materials | `GOLD_500` / `GOLD_400` / `GOLD_300` |
| 5 | Three icon styles at once: drawn shapes in `MenuTile`, drawn marks in `GameButton`, placeholder PNG chips in `assets/icons/` | `menu_tile.gd:60-120`, `game_button.gd:88-110` | A tile's gift and the HUD's coin are not from the same world | one icon language (§7), placeholder PNGs replaced |
| 6 | Radii 12, 16, 18, 22, 26, 58 | `ui_kit.gd`, `settings_screen.gd:73`, `run_end.gd:53`, `game_button.gd:75` | The eye reads inconsistency as sloppiness before it reads anything else | `R_CHIP` to `R_CTA` |
| 7 | Green `LEAF` `#80C266` used for the success colour and for a button face | `ui_kit.gd:27` | One colour with two meanings | `SUCCESS` is a number, never a face |
| 8 | Rarity in code `#C7CCD1 #5C9EF2 #B86BEB` against rarity gems drawn separately | `ui_kit.gd:40` | Two rarity palettes | `RARITY_COLORS` in `UiTokens` |

### Screen by screen

| Screen | What is wrong | Fix |
|---|---|---|
| HUD | The Build button is a flat green rect with no lip, no icon, no border, and it is the most important control in a run; the three stat marks are bare colour dots; the top strip is `INK` at 55% and reads as a smear on bright grass | `BtnPrimary` Build at 64+ tall with the coin cost as a chip; `PanelHud` strip at 94%; icons per §7 |
| HUD | The castle health bar is `#E65747` on a 45% black well, and its value label is the same size as the wave label, so the number that matters is not the number that shouts | `DANGER` fill with the lit top edge, `SIZE_NUM` tabular right aligned |
| Card sheet | Card rows are near-black with a 2-unit white border and a white name; the rarity is only a word | `PanelSlot` with the rarity edge and gem, cream name, `CREAM_DIM` effect |
| Settings | Nine rows of white-on-near-black with bright green and yellow dots; the Back button is green and as loud as Play | `PanelDialog`, `PanelInset` switch tracks, `SUCCESS` knob, Back as `BtnSecondary` |
| Run end | A red headline, a gold border, a green button and a yellow "24 gold": four accents on one dialog | `PanelDialog` with one title in cream, gold only on the payout numbers, one `BtnSecondary` and one `BtnGhost` |
| Lobby | Every tile is `INK` at 92% with a printed-looking caption; the six Soon tags are correct but the tile faces are colder than the world and the caption overflows on the side column | `BtnTile` / `BtnTileLocked` per §6, captions in `SIZE_MICRO` with 96 units of side margin |
| Lobby | The coin chip shows nothing because no system produces a number, which is right, but the chip is the same size and weight as a live one | keep the chip, show `0` only when the profile exists, otherwise no chip at all (a `0` that nothing can change is still a fake) |
| All | `UiKit.chip()` draws stat marks as coloured circles because the icon set cannot say which stat is which | real icons, then delete `chip()` |

### Placeholder art

| Asset group | Files | State | What it costs |
|---|---|---|---|
| `assets/icons/ui/` | 44 | flat colour chip with the id printed | every button mark, switch and stat is a colour, not a shape |
| `assets/icons/cards/` | 60 | same | a card is a colour block |
| `assets/icons/heroes/`, `enemies/`, `towers/`, `tools/` | 61 | same | the lobby, the collection and the run cannot show what a thing is |
| `assets/fonts/` | 0 of 2 | absent | the engine default |
| `assets/branding/icon_1024.png` | 1 | placeholder | the store icon is the only art a new player sees before installing |

## 10. Decisions I need

1. **Roofs.** The reference castle has blue roofs; the Kenney and KayKit pieces in the repo are
   red. I recommend keeping red: it is consistent across 26 castle pieces, the bake is derived
   from them, and a blue UI accent is what makes gold pop. Repainting the world is a texture
   edit, not a UI change. If the user wants the reference exactly, that is a separate job.
2. **Font subsetting** (§3): do it as a build step now, or ship 1.77 MB and revisit when the pck
   budget bites? I recommend the build step.
3. **`UiKit` retirement.** Repoint its constants at `UiTokens` (cheap, keeps every call site) or
   delete it and move every screen to theme variations (correct, touches every screen)? I
   recommend 1 to 3 in §8 in that order, and `UiKit` gone once the theme is on all five screens.
4. **Icon authorship.** 145 icons are the largest remaining art job. Drawn by hand, or
   generated from one grid with a script and reviewed as a sheet? The second is the only way
   the set stays consistent at 16 units.

## 11. Files delivered with this page

| File | What it is |
|---|---|
| `docs/ART.md` | this page |
| `ui/ui_tokens.gd` | the tokens, as constants and two stylebox builders |
| `ui/coinkeep_theme.tres` | the Theme, generated |
| `tools/build_theme.gd` | the generator, so the theme is reproducible |
| `tools/art_sheet.gd` | renders the two sheets from the theme |
| `assets/fonts/font_display.ttf` | Baloo 2 ExtraBold |
| `assets/fonts/font_ui_*.ttf` | Inter 400, 500, 600, 700 |
| `assets/fonts/OFL-Baloo2.txt`, `OFL-Inter.txt` | the licences, verbatim |
| `coinkeep-identity.png` | palette, type, shape, contrast, rules |
| `coinkeep-components.png` | every component, rendered from the theme |
| `coinkeep-mock-lobby.png` | the lobby in the new style, over the real world render |
| `coinkeep-mock-hud.png` | the run HUD in the new style, over the real world render |

The three code files arrive as one `git am --3way` patch on `7b78f02`; the fonts and the two
`OFL.txt` are attachments to drop into `assets/fonts/` in the same commit.
