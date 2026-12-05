class_name UiTokens
extends RefCounted
## Coinkeep's visual identity as numbers: the palette, the type scale, the radii, the
## strokes and the space. One file, no node code, no words. `tools/build_theme.gd` turns this
## into `ui/coinkeep_theme.tres`, and the widgets that draw themselves (MenuTile, GameButton,
## TitleLogo, HeroCrest, the HUD bars) read these constants instead of writing their own.
##
## The identity in one line: a sunlit low-poly courtyard, and on top of it navy-slate signage
## with hammered gold. Gold is value and the one action. Red is damage. Green is a good number,
## never a button. Nothing else is a fill.
##
## Why navy and not the near-black the UI used before: the reference lobby's panels are a deep
## desaturated blue (#10151F to #2E3A4E), which sits under a gold accent instead of fighting
## the world's warm green and sand. A warm-brown ink was the alternative; it reads muddy against
## terracotta roofs and loses the gold's pop.

# --- palette ----------------------------------------------------------------------------

## Ink: panels, bars, scrims. The darkest thing on screen is a scrim, never a panel face.
const INK_950 := Color("#0A0E16")
const INK_900 := Color("#10151F")
const INK_800 := Color("#18202E")
const INK_700 := Color("#222C3D")
const INK_600 := Color("#2E3A4E")

## Lines: dividers are quiet, borders are visible, the locked edge is heavier and colder.
const LINE_800 := Color("#26303F")
const LINE_700 := Color("#38465C")
const LINE_500 := Color("#4E5F79")

## Gold: the only accent that carries value. 500 is the primary action face, 600 the lip under
## it, 700 the outline that keeps it readable on grass and sand.
const GOLD_300 := Color("#FFE08A")
const GOLD_400 := Color("#FFC94A")
const GOLD_500 := Color("#F5A623")
const GOLD_600 := Color("#C97C10")
const GOLD_700 := Color("#8A4E06")

## Text.
const CREAM := Color("#FFF6E2")
const CREAM_DIM := Color("#D9CCB4")
const MUTED := Color("#9AA6B8")

## Meaning, not decoration.
const DANGER := Color("#D8433A")
const DANGER_DEEP := Color("#9E2620")
const DANGER_LIGHT := Color("#F0705F")
const SUCCESS := Color("#57B14A")
const SUCCESS_DEEP := Color("#2F7A2A")
const INFO := Color("#4A86E8")
const EPIC := Color("#9B5DE5")
## The epic hue at text contrast. EPIC itself is 3.96:1 on INK_800, which is a frame colour,
## not a text colour.
const EPIC_TEXT := Color("#B47BEE")

## Rarity, indexed by CardDef.Rarity: common, rare, epic. Frames and gems only.
const RARITY_COLORS := [Color("#8C9AAD"), INFO, EPIC]

## The world's own palette, for reference: render/ and the 3D props keep these, and nothing in
## ui/ should invent a green or a sand that is not here.
const WORLD_GRASS := Color("#5FA83E")
const WORLD_GRASS_SHADE := Color("#39612E")
const WORLD_SAND := Color("#E8CE93")
const WORLD_STONE := Color("#C4AE84")
const WORLD_ROOF := Color("#C72B29")
const WORLD_WATER := Color("#3E7BC4")
const WORLD_SKY := Color("#6FB6E8")
const WORLD_WOOD := Color("#6B4224")

# --- type -------------------------------------------------------------------------------

## Two OFL families. Display is Baloo 2 ExtraBold, a fat rounded grotesque that matches the
## reference's logo letterforms; UI is Inter, for the small sizes where a card's second line
## has to stay legible on a 667 unit wide phone.
const FONT_DISPLAY := "res://assets/fonts/font_display.ttf"
const FONT_UI := "res://assets/fonts/font_ui_regular.ttf"
const FONT_UI_MEDIUM := "res://assets/fonts/font_ui_medium.ttf"
const FONT_UI_SEMIBOLD := "res://assets/fonts/font_ui_semibold.ttf"
const FONT_UI_BOLD := "res://assets/fonts/font_ui_bold.ttf"

## The scale the screens are already laid out against (UiKit.SIZE_*), kept so a font swap does
## not re-flow every panel. DISPLAY is the one change: 42 in a fat display face is wider than
## 42 in the engine default, so screens that set a long line in it drop to 38.
const SIZE_DISPLAY := 42
const SIZE_HEAD := 24
const SIZE_BODY := 19
const SIZE_SMALL := 15
const SIZE_MICRO := 12
const SIZE_NUM := 22
const SIZE_NUM_BIG := 30

## Caps tracking for the micro tags ("SOON", "COMMON", "LOCKED"): extra pixels per character,
## drawn as a space between letters because Godot's Label has no letter-spacing property.
const MICRO_TRACK := 1.0

# --- shape ------------------------------------------------------------------------------

const R_CHIP := 8
const R_BTN := 12
const R_PANEL := 16
const R_TILE := 18
const R_CTA := 26

const STROKE_HAIR := 2
const STROKE_STRONG := 3
## The lip under a chunky button: the bottom border that disappears when the button is pressed,
## which is the whole press feel.
const LIP := 6

## Space: 4 is the hairline gap, 8 pairs two things, 12 inside a panel, 16 between groups,
## 24 between blocks, 32 a screen margin, 48 a poster margin.
const SPACE_1 := 4
const SPACE_2 := 8
const SPACE_3 := 12
const SPACE_4 := 16
const SPACE_5 := 24
const SPACE_6 := 32
const SPACE_7 := 48

## Tap targets. 56 is the smallest a thumb may be asked to hit (port plan 3.2); a 44 square is
## only for the HUD's corner buttons, which sit inside a 56 row and are never the only way to
## do something.
const TOUCH := 56
const ICON_BTN := 44
const ICON_SM := 20
const ICON_MD := 28
const ICON_LG := 40

## The width of a hairline that has to survive a 2x screen, in game units.
const OUTLINE := 5

# --- helpers ----------------------------------------------------------------------------

static func rarity_color(rarity: int) -> Color:
	return RARITY_COLORS[clampi(rarity, 0, RARITY_COLORS.size() - 1)]


## Every panel in the game is this box: flat navy face, a visible line, a shadow that says it
## floats, and the same content margins so two panels side by side line up.
static func panel_box(fill: Color = INK_800, radius: int = R_PANEL, border: Color = LINE_700, shadow: bool = true) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(STROKE_HAIR)
	box.set_corner_radius_all(radius)
	box.content_margin_left = SPACE_4
	box.content_margin_right = SPACE_4
	box.content_margin_top = SPACE_3
	box.content_margin_bottom = SPACE_3
	if shadow:
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		box.shadow_size = 8
		box.shadow_offset = Vector2(0.0, 3.0)
	return box


## A chunky button face. `lip` is the dark band under it; pressed draws without it and with the
## face pushed down, so the button travels 3 units into the screen.
static func button_box(fill: Color, lip: Color, edge: Color, radius: int = R_BTN, pressed: bool = false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill if not pressed else fill.darkened(0.10)
	box.border_color = edge
	box.set_border_width_all(STROKE_HAIR)
	box.border_width_bottom = STROKE_HAIR if pressed else LIP
	box.border_color = edge if not pressed else lip
	box.set_corner_radius_all(radius)
	box.content_margin_left = SPACE_5
	box.content_margin_right = SPACE_5
	box.content_margin_top = SPACE_2 + (0.0 if pressed else LIP * 0.5)
	box.content_margin_bottom = SPACE_2
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	box.shadow_size = 5 if not pressed else 2
	box.shadow_offset = Vector2(0.0, 3.0 if not pressed else 1.0)
	return box
