class_name CardSheet
extends Control
## The card offer, as a bottom sheet rather than a modal (T6.2, port plan 3.2).
##
## The run pauses for the offer (E4's `offer_active`), and the fight stays visible above the
## sheet: the sheet covers the lower part of the screen and nothing else, so the player can
## still see what killed them. Ignoring it for `Balance.offer_auto_pick_seconds` takes the
## left card, which is the prototype's own autopilot choice and the safety valve that keeps a
## phone call from ending a run at a card offer.
##
## Everything it sends is an intent to `Game` (`pick_card`, `reroll_offer`), the same two calls
## the bench makes, so a hand offered here and a hand offered in a bench run are one path
## (T4.2). It writes no state of its own beyond the countdown.

signal closed

## How long the slide takes. Drawing, not game feel: the offer itself is already paused.
const SLIDE_SECONDS := 0.18
## The reveal: each card turns face up in turn, left to right, so the hand lands as three
## moments instead of one wall of text. Driven by `tick`, not a Tween, so the test can step
## it and the countdown and the reveal share one clock. The whole hand is face up in about
## half a second, well inside the auto pick window.
const REVEAL_SECONDS := 0.22
const REVEAL_STAGGER := 0.09
## How much of the screen the sheet takes. The rest is the fight, still running behind it.
const HEIGHT_RATIO_PORTRAIT := 0.78
const HEIGHT_RATIO_LANDSCAPE := 0.65
## Card tile minimum height: roomy upright, tight on a short landscape screen so name,
## two lines of text and the stack count all fit above the bottom edge.
const CARD_HEIGHT_PORTRAIT := 120.0
const CARD_HEIGHT_LANDSCAPE := 140.0
## A short phone upright: the card floor drops so four cards land whole, and every inset and
## gap tightens. The text sizes do not move.
const CARD_HEIGHT_SHORT := 92.0
## The sheet may grow to here from the top of the screen when the hand needs the room.
const TOP_GAP := 8.0

## The ids on show, in the order the sheet lists them. Left card first, which is the one an
## ignored sheet takes.
var cards: Array = []
## How many offers this sheet has auto-picked. A test reads it.
var auto_picks: int = 0
## How many label writes the countdown has done. A test reads it.
var writes: int = 0

var _panel: PanelContainer = null
var _row: BoxContainer = null
var _scroll: ScrollContainer = null
var _title: Label = null
var _auto_label: Label = null
var _bar: ProgressBar = null
var _barrow: HBoxContainer = null
var _reroll: Button = null
var _column: VBoxContainer = null
var _header: HBoxContainer = null
var _timer: float = 0.0
var _duration: float = 0.0
var _hint: Control = null
var _shown_seconds: int = -1
var _open: bool = false
var _tween: Tween = null
var _reveal_t: float = 0.0
var _reveal_done: bool = true
## Bumped by every fit request, so a stale wait cannot resize a newer hand.
var _fit_gen: int = 0
## The HUD row the sheet covered, and whether it was showing before, so it comes back.
var _hud: CanvasItem = null
var _hud_was_visible: bool = true
var _hud_hidden: bool = false
## A pause menu is over the sheet: it is off screen and its countdown is not running.
var _suspended: bool = false
## The last fit needed the top of the screen, so the HUD row stays hidden when the sheet returns.
var _covers_top: bool = false
## The clock and the drawn second, held for as long as a menu is over the sheet.
var _frozen: float = 0.0
var _frozen_shown: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false
	# the run is already paused for an offer, so a pause menu over it is a second modal: the
	# sheet steps aside while the menu is up and comes back, timer intact, on resume
	var pause := get_node_or_null("../Hud/PauseMenu") as PauseMenu
	if pause != null:
		pause.opened.connect(_on_pause_opened)
		pause.resumed.connect(_on_pause_closed)
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.offer_opened.connect(open)
		game.run_ended.connect(_on_run_ended)
		game.run_abandoned.connect(_on_run_abandoned)
	set_process(true)


func _process(delta: float) -> void:
	tick(delta)


## Advance the countdown. Public so the screenshot tool can fast-forward twelve seconds
## without waiting twelve seconds.
func tick(delta: float) -> void:
	if _suspended:
			return
	if not _open:
		return
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null or not game.state.offer_active:
		close()
		return
	_timer = maxf(0.0, _timer - delta)
	var seconds: int = int(ceil(_timer))
	if seconds != _shown_seconds:
		_shown_seconds = seconds
		_auto_label.text = Loc.key("card.sheet.auto", {"n": seconds})
		_bar.value = 0.0 if _duration <= 0.0 else clampf(_timer / _duration, 0.0, 1.0)
		writes += 1
	if _timer <= 0.0:
		_auto_pick()
	if not _reveal_done:
		_reveal_t += delta
		_apply_reveal()


# --- open and close ---------------------------------------------------------------------

func _on_pause_opened() -> void:
	if not _open:
		return
	_suspended = true
	# the number the player sees is what is held: the clock, the label and the bar all come back
	# exactly as they were, whoever ticks in the meantime
	_frozen = _timer
	_frozen_shown = _shown_seconds
	visible = false
	# the pause menu is built inside the HUD row, so the row has to be back for the menu to be
	# seen at all; the sheet re-hides it if it still needs the height once the player resumes
	_set_hud_shown(true)


func _on_pause_closed() -> void:
	if not _open or not _suspended:
		return
	_suspended = false
	_timer = _frozen
	_shown_seconds = _frozen_shown
	visible = true
	# the menu cleared the modal flag on its way out, and the offer is still owed
	UiState.modal_open = true
	_set_hud_shown(not _covers_top)


## Show a hand. Called from `Game.offer_opened`, and directly by a test.
func open(ids: Array) -> void:
	if ids.is_empty():
		return
	cards = ids.duplicate()
	_open = true
	UiState.modal_open = true
	_duration = _auto_seconds()
	_timer = _duration
	_shown_seconds = -1
	_reveal_t = 0.0
	_reveal_done = false
	_rebuild()
	visible = true
	_slide_in()
	_apply_reveal()



func close() -> void:
	_set_hud_shown(true)
	_suspended = false
	if not _open:
		return
	_open = false
	visible = false
	cards.clear()
	UiState.modal_open = false
	closed.emit()


func is_open() -> bool:
	return _open


func remaining() -> float:
	return _timer


# --- the hand ---------------------------------------------------------------------------

## The flip, per card: scale.x from a sliver to full on an ease out, fading in over the
## first half so the turn never pops. Left to right on the stagger. A card that has finished
## is left exactly at identity, so the settled sheet costs nothing per frame.
func _apply_reveal() -> void:
	var tiles := _row.get_children()
	var done := true
	for i in range(tiles.size()):
		var p: float = clampf((_reveal_t - float(i) * REVEAL_STAGGER) / REVEAL_SECONDS, 0.0, 1.0)
		var tile := tiles[i] as Control
		if tile == null:
			continue
		if p < 1.0:
			done = false
		else:
			if tile.modulate.a >= 1.0 and tile.scale == Vector2.ONE:
				continue
		var ease: float = 1.0 - (1.0 - p) * (1.0 - p)
		tile.pivot_offset = tile.size * 0.5
		tile.modulate.a = clampf(p * 1.6, 0.0, 1.0)
		tile.scale = Vector2(lerpf(0.08, 1.0, ease), 1.0)
	_reveal_done = done


func _rebuild() -> void:
	for child in _row.get_children():
		child.queue_free()
	var game := get_node_or_null("/root/Game")
	var state: SimState = game.state if game != null else null
	if state == null:
		return
	for i in range(cards.size()):
		var card := state.card_defs.get(cards[i]) as CardDef
		if card == null:
			continue
		_row.add_child(_card_tile(card, i, state))
	_refresh_reroll(state)
	_fit_soon()



func _card_tile(card: CardDef, index: int, state: SimState) -> Button:
	var color := UiKit.rarity_color(int(card.rarity))
	var tile := Button.new()
	tile.name = "Card%d" % index
	tile.custom_minimum_size = Vector2(0.0, CARD_HEIGHT_LANDSCAPE if not _portrait() else CARD_HEIGHT_PORTRAIT)
	tile.clip_contents = true
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_NONE
	tile.add_theme_stylebox_override("normal", UiKit.panel_style(UiKit.INK_SOFT, color, 14))
	tile.add_theme_stylebox_override("hover", UiKit.panel_style(UiKit.INK_SOFT.lightened(0.06), color.lightened(0.15), 14))
	tile.add_theme_stylebox_override("pressed", UiKit.panel_style(UiKit.INK_SOFT.darkened(0.10), color, 14))
	tile.add_theme_stylebox_override("focus", UiKit.panel_style(UiKit.INK_SOFT, color, 14))
	tile.pressed.connect(_on_card.bind(index))

	var tight := _short()
	# four cards across a phone on its side leave about 130 px each: the icon and the gaps give
	# way so the rarity word and the stack count both fit on the top row
	var crush := cards.size() >= 4 and not _portrait() and size.x < 760.0
	var box := UiKit.vbox(3 if tight else (3 if size.x < 760.0 and not _portrait() else 6))
	var tex: Texture2D = null
	if card.icon_path != "" and ResourceLoader.exists(card.icon_path):
		tex = load(card.icon_path) as Texture2D
	var frame := UiKit.hbox(4 if size.x < 760.0 and not _portrait() else 8)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 6.0 if (tight or crush) else 8.0
	frame.offset_top = 2.0 if tight else 6.0
	frame.offset_right = -6.0 if (tight or crush) else -8.0
	# a short phone on its side: three description lines keep a real bottom inset
	frame.offset_bottom = -2.0 if tight else (-12.0 if size.x < 760.0 and not _portrait() else -6.0)
	tile.add_child(frame)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var icon: TextureRect = null
	if tex != null:
		icon = TextureRect.new()
		icon.name = "Icon"
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# a 667 wide phone has 170 px a card: the icon shrinks before the text clips
		var side := 32.0 if size.x < 760.0 and not _portrait() else 44.0
		icon.custom_minimum_size = Vector2(side, side)
	# a wide tile has the icon at the left of the text; a narrow one stacks it above
	if icon != null:
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		if _portrait():
			icon.custom_minimum_size = Vector2(48.0, 48.0)
		# a short phone on its side: the icon rides the top row so the text gets the full width
		if size.x < 760.0 and not _portrait():
			icon.custom_minimum_size = Vector2(18.0 if crush else 22.0, 18.0 if crush else 22.0)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		elif tight:
			# a short phone upright: same reason, and the icon is smaller so the row stays low
			icon.custom_minimum_size = Vector2(32.0, 32.0)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			frame.add_child(icon)
	frame.add_child(box)

	var rarity_key := "card.rarity.%s" % Cards.RARITY_KEYS[clampi(int(card.rarity), 0, Cards.RARITY_KEYS.size() - 1)]
	# rarity left, stack count right, on one row: the description gets the height they saved
	var top := UiKit.hbox(4 if crush else 6)
	if icon != null and icon.get_parent() == null:
		top.add_child(icon)
	# four cards across a short landscape window leave about 110 px of text: the rarity word and
	# the stack count cannot both sit on the header, and the count is the one that changes a
	# decision mid run. The rarity keeps its colour on the tile edge and the icon behind it.
	if not crush:
		top.add_child(UiKit.key_label(rarity_key, UiKit.SIZE_SMALL - 2, color))
	var top_gap := Control.new()
	top_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(top_gap)
	var held := int(state.card_counts.get(card.id, 0))
	var stack_params := {"n": held, "max": card.max_stacks}
	top.add_child(UiKit.key_label("card.sheet.stacks", UiKit.SIZE_SMALL - 2, UiKit.GOLD, stack_params))
	box.add_child(top)
	var card_name := UiKit.key_label(card.name_key, UiKit.SIZE_BODY, UiKit.PAPER)
	card_name.theme_type_variation = &"LabelHead"
	card_name.add_theme_font_size_override("font_size", UiKit.SIZE_BODY)
	# three tiles across a 540 wide canvas leave about 120 px of text: a name that does not
	# wrap runs under the tile next to it
	# names stay on one line: the font shrinks to fit the room the card has (never below 12)
	card_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	card_name.clip_text = true
	card_name.custom_minimum_size.x = 0.0
	card_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_name.resized.connect(_fit_name.bind(card_name))
	box.add_child(card_name)
	var narrow_row: bool = size.x < 760.0 and not _portrait()
	var desc := UiKit.key_label(card.desc_key, UiKit.SIZE_SMALL - (3 if narrow_row else 0), UiKit.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# the whole description shows; the card grows and the sheet scrolls
	desc.custom_minimum_size.y = 0.0
	box.add_child(desc)
	# the height a wrapped line takes depends on the width the card finally has: a tile that
	# was measured before its text had its column can be short by a line, so measure again
	# whenever the text box changes size
	desc.resized.connect(_fit_tile.bind(tile))
	# the frame is not a child of a container, so the tile does not grow by itself: it takes the
	# height the wrapped text needs (plus the frame insets) whenever that changes
	tile.set_meta("frame", frame)
	frame.minimum_size_changed.connect(_fit_tile.bind(tile))
	return tile


func _tile_base() -> float:
	if _short():
		return CARD_HEIGHT_SHORT
	return CARD_HEIGHT_PORTRAIT if _portrait() or size.x >= 760.0 else CARD_HEIGHT_LANDSCAPE


func _fit_tile(tile: Control) -> void:
	var frame := tile.get_meta("frame", null) as Control
	if frame == null:
		return
	# the frame's own insets, not a fixed pad: a short phone insets 2 px top and bottom, and
	# counting 6 there made every tile 4 px taller than the sheet was told to expect
	var need := frame.get_combined_minimum_size().y + frame.offset_top + absf(frame.offset_bottom)
	var want := maxf(_tile_base(), need)
	if absf(tile.custom_minimum_size.y - want) < 0.5:
		return
	tile.custom_minimum_size.y = want
	# a taller card can want a taller sheet, and never the other way round
	if want > need - 1.0:
		_fit_soon()


## The sheet takes the height the hand needs, up to the top of the screen: four cards on a
## 640 tall phone land whole instead of behind a scroll the ten second countdown never waits
## for. It never shrinks below the base ratio, so a short hand keeps the board in view.
func _fit_height() -> void:
	if _panel == null or not _open:
		return
	# the sheet's own height: it already sits inside the safe area, and the canvas may be scaled
	var room := size.y
	# a sheet that is mid resize reports a size no card can live in: wait for the real one
	if room < 240.0:
		return
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	var need := box.get_minimum_size().y + absf(_panel.offset_bottom)
	var shown := 0
	for c in _column.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		shown += 1
		# the list asks for what the hand itself needs, not what the scroll offers
		if ctl == _scroll.get_parent():
			need += _row.get_combined_minimum_size().y
		else:
			need += ctl.get_combined_minimum_size().y
	need += float(maxi(0, shown - 1)) * float(_column.get_theme_constant("separation"))
	var base_top: float = room * (1.0 - _base_ratio())
	var top: float = clampf(room + _panel.offset_bottom - need, TOP_GAP, base_top)
	_panel.anchor_top = top / room
	# a sheet that has to reach the top would leave a half covered HUD row showing above it,
	# which reads as a rendering fault: hide the row for as long as the sheet needs the height
	_covers_top = top < base_top - 0.5
	_set_hud_shown(not _covers_top)
## Wait for the layout to settle before measuring: a tile has no width on the frame it is
## added, and a label that wraps at zero width reports a height nothing can fit.
func _fit_soon() -> void:
	_fit_gen += 1
	var gen := _fit_gen
	await get_tree().process_frame
	await get_tree().process_frame
	if gen != _fit_gen or not _open:
		return
	_fit_height()


## Show or hide the HUD row the sheet would otherwise cut in half. Restored on close.
func _set_hud_shown(shown: bool) -> void:
	if _hud == null:
		_hud = get_node_or_null("../Hud") as CanvasItem
	if _hud == null:
		return
	if shown:
		if _hud_hidden:
			_hud.visible = _hud_was_visible
			_hud_hidden = false
		return
	if _hud_hidden:
		return
	_hud_was_visible = _hud.visible
	_hud.visible = false
	_hud_hidden = true


## The share of the screen the sheet takes when the hand is small enough for it.
func _base_ratio() -> float:
	if _portrait():
		return HEIGHT_RATIO_PORTRAIT
	return 0.655 if size.x < 760.0 else HEIGHT_RATIO_LANDSCAPE


func _fit_name(label: Label) -> void:
	var font := label.get_theme_font("font")
	var room := label.size.x
	if font == null or room < 20.0:
		return
	var px := UiKit.SIZE_BODY
	while px > 12 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	label.add_theme_font_size_override("font_size", px)


## A fade and a chevron at the foot of the list while there is more below it.
func _update_hint() -> void:
	if _hint == null or _scroll == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	_hint.visible = _scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED \
		and bar.max_value > bar.page + 4.0 and _scroll.scroll_vertical < bar.max_value - bar.page - 4.0


func _refresh_reroll(state: SimState) -> void:
	var game := get_node_or_null("/root/Game")
	if _reroll == null or game == null:
		return
	var price: float = game.reroll_price()
	_reroll.text = Loc.key("card.sheet.reroll", {"n": Loc.num(price)})
	_reroll.disabled = state.player == null or state.player.coins < price


# --- layout -----------------------------------------------------------------------------

func _build() -> void:
	_panel = UiKit.panel(UiKit.INK, 18)
	_panel.clip_contents = true
	_panel.name = "Sheet"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# the sheet's height is a fraction of the screen by construction, not a number computed
	# from a cached size: an anchor cannot go stale between a resize and the offer that opens
	_panel.anchor_left = 0.0
	_panel.anchor_top = 1.0 - HEIGHT_RATIO_LANDSCAPE
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 10.0
	_panel.offset_top = 0.0
	_panel.offset_right = -10.0
	_panel.offset_bottom = -10.0
	add_child(_panel)

	var column := UiKit.vbox(8)
	_column = column
	_panel.add_child(column)

	var header := UiKit.hbox(10)
	_header = header
	column.add_child(header)
	_title = UiKit.key_label("card.sheet.title", UiKit.SIZE_HEAD, UiKit.PAPER)
	header.add_child(_title)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_auto_label = UiKit.key_label("card.sheet.auto", UiKit.SIZE_SMALL, UiKit.DIM, {"n": 0})
	header.add_child(_auto_label)
	# Reroll lives in the header so no screen height can push it off the bottom
	_reroll = GButton.new()
	_reroll.kind = GButton.Kind.SECONDARY
	_reroll.name = "Reroll"
	_reroll.custom_minimum_size = Vector2(136.0, 44.0)
	_reroll.add_theme_font_size_override("font_size", UiKit.SIZE_BODY)
	_reroll.pressed.connect(_on_reroll)
	header.add_child(_reroll)

	# a short phone puts the countdown beside the bar instead of on a row of its own
	_barrow = UiKit.hbox(8)
	column.add_child(_barrow)
	_bar = UiKit.bar(UiKit.GOLD, 8)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_barrow.add_child(_bar)

	# a plain BoxContainer: a row of three on a wide screen, a column of three upright
	_row = BoxContainer.new()
	_row.add_theme_constant_override("separation", 10)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# upright, three readable rows can be taller than a short phone: the list scrolls
	_scroll = ScrollContainer.new()
	_scroll.name = "Hand"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_row)
	var wrap := Control.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(wrap)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.add_child(_scroll)
	var fade := Gradient.new()
	fade.set_color(0, Color(UiKit.INK.r, UiKit.INK.g, UiKit.INK.b, 0.0))
	fade.set_color(1, Color(UiKit.INK.r, UiKit.INK.g, UiKit.INK.b, 0.96))
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	_hint = TextureRect.new()
	_hint.name = "ScrollHint"
	(_hint as TextureRect).texture = tex
	(_hint as TextureRect).expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.anchor_right = 1.0
	_hint.offset_top = -44.0
	var chev := Label.new()
	chev.text = Loc.key("card.sheet.more")
	chev.add_theme_font_size_override("font_size", UiKit.SIZE_BODY)
	chev.add_theme_color_override("font_color", UiKit.GOLD)
	chev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chev.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	chev.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(chev)
	_hint.visible = false
	wrap.add_child(_hint)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v): _update_hint())
	_scroll.get_v_scroll_bar().changed.connect(_update_hint)
	# the list's height is the number the sheet fits to: when a card's own height settles after
	# a reflow, measure again, so the sheet and the list can never disagree by a few pixels
	_row.minimum_size_changed.connect(_fit_soon)

	UiKit.used_keys.append("card.sheet.reroll")
	UiKit.used_keys.append("card.sheet.more")
	resized.connect(_layout)
	_layout()


func _portrait() -> bool:
	return size.y > size.x


## A phone upright with no height to spare: 360x640 and the like.
func _short() -> bool:
	return _portrait() and size.y < 760.0


## Height share and card size follow the shape of the screen.
func _layout() -> void:
	if _panel == null:
		return
	var portrait := _portrait()
	# the countdown shares the title row on a wide screen and gets a row of its own upright,
	# so the header never needs more width than the screen has
	var want_parent: Node = _barrow if _short() else (_column if portrait else _header)
	if _auto_label.get_parent() != want_parent:
		_auto_label.reparent(want_parent)
		if want_parent == _column:
			_column.move_child(_auto_label, 1)
		elif want_parent == _header:
			_header.move_child(_auto_label, 2)
	var narrow_land: bool = not portrait and size.x < 760.0
	_row.add_theme_constant_override("separation", 6 if _short() else 10)
	_panel.anchor_top = 1.0 - _base_ratio()
	_column.add_theme_constant_override("separation", 4 if (_short() or narrow_land) else 8)
	_panel.custom_minimum_size = Vector2.ZERO
	var tight := not portrait
	var margin := 6.0 if _short() else (8.0 if tight else 16.0)
	var box := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	# upright, the three cards are rows, one under the other, each with its icon on the left
	_row.vertical = portrait
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if portrait else ScrollContainer.SCROLL_MODE_DISABLED
	_update_hint.call_deferred()
	for tile in _row.get_children():
		(tile as Control).custom_minimum_size.y = _tile_base()
		_fit_tile.call_deferred(tile)
		(tile as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	_fit_soon()


func _slide_in() -> void:
	var height: float = _panel.size.y
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# 4.7's offset transform moves the sheet without the layout putting it back (ARCHITECTURE
	# 11). A build without it still slides, from its own position.
	if _panel.get("offset_transform_enabled") != null:
		_panel.set("offset_transform_enabled", true)
		_panel.set("offset_transform_position", Vector2(0.0, height))
		_tween = create_tween()
		_tween.tween_property(_panel, "offset_transform_position", Vector2.ZERO, SLIDE_SECONDS)
		return
	_panel.position.y += height
	_tween = create_tween()
	_tween.tween_property(_panel, "position:y", _panel.position.y - height, SLIDE_SECONDS)


# --- intents ----------------------------------------------------------------------------

func _on_card(index: int) -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	if game.pick_card(index):
		close()


func _on_reroll() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null:
		return
	if not game.reroll_offer():
		return
	cards = game.state.offer_cards.duplicate()
	_rebuild()


func _auto_pick() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		close()
		return
	if game.pick_card(0):
		auto_picks += 1
	close()


func _on_run_ended(_outcome: StringName) -> void:
	close()


func _on_run_abandoned() -> void:
	close()


func _auto_seconds() -> float:
	var game := get_node_or_null("/root/Game")
	if game == null or game.state == null:
		return 0.0
	return game.state.bal.offer_auto_pick_seconds
