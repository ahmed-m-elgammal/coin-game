class_name RunEnd
extends Control
## The end of a run: what happened, what it earned, the chest, and the two ways out (T6.3).
##
## A run can be lost, scored and restarted without leaving the app: "Play again" starts the
## same run at the same tier with a fresh seed, and "Title" drops the run and shows the front
## door. The chest shows what `Game` banked into the profile when the run ended (docs/META.md 2);
## opening it pays nothing, so a second tap or a crash cannot pay twice.

## The outcome the screen is showing, `win` or `loss`.
var outcome: StringName = &""
## True once the chest has been opened on this screen.
var chest_opened: bool = false

var _run_id: StringName = &""
var _tier: int = 0
var _heading: Label = null
var _stats: VBoxContainer = null
var _chest: Button = null
var _reward: VBoxContainer = null
var _again: Button = null
var _upgrade: Button = null
var _title: Button = null
var _board: PanelContainer = null
var _scroll: ScrollContainer = null
var _body: BoxContainer = null
var _scrim: ColorRect = null

const MARGIN := 12
const WIDE_MIN := 480.0
const BOARD_MAX_WIDTH := 820.0
## Board padding and edge around the scrolling body, in px.
const BOARD_PADDING := 48.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.run_ended.connect(show_result)
		game.run_abandoned.connect(_on_abandoned)


# --- build ------------------------------------------------------------------------------

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.05, 0.04, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, backdrop, false)
	# the scrim covers the whole window, notch and gesture bar included, not just the safe area
	_scrim = backdrop

	var center := MarginContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		center.add_theme_constant_override("margin_" + side, MARGIN)
	UiKit.full_rect(self, center, false)

	# A gold-edged board like the lobby and settings. Wide windows put the result on the left and
	# the chest and the two ways out on the right; narrow ones stack them.
	_board = UiKit.panel(UiKit.INK, 22)
	var box := _board.get_theme_stylebox("panel") as StyleBoxFlat
	if box != null:
		box.border_color = UiKit.GOLD
		box.set_border_width_all(3)
	_board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_board.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(_board)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_board.add_child(_scroll)
	_body = BoxContainer.new()
	_body.add_theme_constant_override("separation", 24)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)

	var left := UiKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(left)
	_heading = UiKit.key_label("run_end.loss.title", UiKit.SIZE_TITLE, UiKit.PAPER)
	left.add_child(_heading)
	_stats = UiKit.vbox(4)
	left.add_child(_stats)

	var right := UiKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_child(right)
	_chest = UiKit.button("run_end.chest", true, UiKit.SIZE_HEAD)
	_chest.name = "Chest"
	_chest.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 12.0)
	_chest.pressed.connect(_on_chest)
	right.add_child(_chest)
	_reward = UiKit.vbox(4)
	_reward.visible = false
	right.add_child(_reward)
	_again = UiKit.button("run_end.again", true, UiKit.SIZE_HEAD)
	_again.name = "Again"
	_again.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 8.0)
	_again.pressed.connect(_on_again)
	right.add_child(_again)
	# shown only when a level up is affordable now: hidden, never disabled, so the loop is taught
	# at the moment it can be played
	_upgrade = UiKit.button("run_end.upgrade", false, UiKit.SIZE_BODY)
	_upgrade.name = "Upgrade"
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		_upgrade.remove_theme_stylebox_override(st)
	_upgrade.theme_type_variation = &"BtnSecondary"
	_upgrade.custom_minimum_size = Vector2(0.0, UiKit.TOUCH)
	_upgrade.visible = false
	_upgrade.pressed.connect(_on_upgrade)
	right.add_child(_upgrade)
	_title = UiKit.button("run_end.title", false, UiKit.SIZE_BODY)
	_title.name = "ToTitle"
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		_title.remove_theme_stylebox_override(st)
	_title.theme_type_variation = &"BtnSecondary"
	_title.custom_minimum_size = Vector2(0.0, UiKit.TOUCH)
	_title.pressed.connect(_on_title)
	right.add_child(_title)
	resized.connect(_fit)
	_fit()
	_fit.call_deferred()


## Side by side when the window is wide, stacked when it is narrow; the board never passes the
## window and the body scrolls if even that is too tall.
func _fit() -> void:
	if _board == null or _body == null:
		return
	if _scrim != null:
		_scrim.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_scrim.global_position = Vector2.ZERO
		_scrim.size = get_viewport_rect().size
	var avail := size - Vector2(MARGIN * 2.0, MARGIN * 2.0)
	_body.vertical = avail.x < WIDE_MIN
	var width := minf(avail.x, BOARD_MAX_WIDTH)
	_board.custom_minimum_size.x = maxf(width, 0.0)
	# a landscape window is short: the right column of four buttons is the tallest thing on
	# screen, and its last button is the one that used to hang off the board
	_dense(not _body.vertical)
	_fit_body.call_deferred()


## The board's own height, measured after the dense pass has settled: the list is what the
## body needs, never more than the board has, so the last row cannot be cut with no room to
## scroll to it.
func _fit_body() -> void:
	if _scroll == null or _body == null:
		return
	var avail := size - Vector2(MARGIN * 2.0, MARGIN * 2.0)
	var room := maxf(avail.y - BOARD_PADDING, 80.0)
	_scroll.custom_minimum_size.y = clampf(_body.get_combined_minimum_size().y, 0.0, room)


## Buttons drop to the touch floor and the gaps give way, so four of them fit a 375 tall
## window. Nothing here changes a font below its real size.
func _dense(on: bool) -> void:
	_heading.add_theme_font_size_override("font_size", UiKit.SIZE_HEAD if on else UiKit.SIZE_TITLE)
	_body.add_theme_constant_override("separation", 14 if on else 24)
	var column := _chest.get_parent() as VBoxContainer
	column.add_theme_constant_override("separation", 6 if on else 10)
	_chest.custom_minimum_size.y = UiKit.TOUCH if on else UiKit.TOUCH + 12.0
	_again.custom_minimum_size.y = UiKit.TOUCH if on else UiKit.TOUCH + 8.0
	_upgrade.custom_minimum_size.y = UiKit.TOUCH
	_title.custom_minimum_size.y = UiKit.TOUCH


# --- showing ----------------------------------------------------------------------------

## Fill the screen from the run that just ended. Called from `Game.run_ended`, and directly
## by a test.
func show_result(result: StringName) -> void:
	var game := get_node_or_null("/root/Game")
	var state: SimState = game.state if game != null else null
	if state == null:
		return
	outcome = result
	_run_id = state.run_id
	_tier = state.threat_tier
	chest_opened = false
	_heading.text = Loc.key("run_end.win.title" if result == &"win" else "run_end.loss.title")
	_heading.add_theme_color_override("font_color", UiKit.GOLD if result == &"win" else UiKit.BLOOD)
	for child in _stats.get_children():
		child.queue_free()
	_stats.add_child(UiKit.key_label("run_end.waves", UiKit.SIZE_BODY, UiKit.PAPER, {
		"n": state.wave, "total": state.waves_total,
	}))
	_stats.add_child(UiKit.key_label("run_end.coins", UiKit.SIZE_BODY, UiKit.GOLD, {"n": Loc.num(_earned(state))}))
	_stats.add_child(UiKit.key_label("run_end.cards", UiKit.SIZE_BODY, UiKit.PAPER, {"n": state.stats.cards_taken}))
	_stats.add_child(UiKit.key_label("run_end.bosses", UiKit.SIZE_BODY, UiKit.PAPER, {"n": state.stats.bosses}))
	_chest.visible = true
	_reward.visible = false
	for child in _reward.get_children():
		child.queue_free()
	refresh_upgrade()
	visible = true
	UiState.modal_open = true
	_fit.call_deferred()


## The Upgrade button shows when at least one card or hero can be levelled now, by the same
## check the Upgrade screen uses (`Leveling.check`), and is hidden otherwise.
func refresh_upgrade() -> void:
	if _upgrade == null:
		return
	_upgrade.visible = _can_upgrade_any()
	_fit.call_deferred()


func _can_upgrade_any() -> bool:
	var services := get_node_or_null("/root/Services")
	var reg: DataRegistry = Sim.catalog()
	if services == null or services.profile == null or reg == null:
		return false
	for table in [reg.cards, reg.heroes]:
		for id in table:
			if Leveling.check(services.profile, id, reg).is_empty():
				return true
	return false


func _earned(state: SimState) -> float:
	var total: float = 0.0
	for key in state.stats.earned:
		total += float(state.stats.earned[key])
	return total


# --- intents ----------------------------------------------------------------------------

func _on_chest() -> void:
	var game := get_node_or_null("/root/Game")
	var state: SimState = game.state if game != null else null
	if state == null or state.run_def == null or state.run_def.reward == null:
		return
	# the run was already banked when it ended (Game._bank_run); the chest only shows it
	var payout: Profile.Payout = game.last_payout
	if payout == null:
		return
	chest_opened = true
	_chest.visible = false
	_reward.visible = true
	for child in _reward.get_children():
		child.queue_free()
	_reward.add_child(UiKit.key_label("run_end.chest.gold", UiKit.SIZE_HEAD, UiKit.GOLD, {"n": Loc.num(payout.gold)}))
	_reward.add_child(UiKit.key_label("run_end.chest.copies", UiKit.SIZE_BODY, UiKit.PAPER, {"n": Loc.num(payout.copies_total)}))
	# what the run opened, each only when it happened
	if payout.first_clear:
		_reward.add_child(UiKit.key_label("run_end.first_clear", UiKit.SIZE_BODY, UiKit.LEAF))
	if payout.tier_opened:
		_reward.add_child(UiKit.key_label("run_end.tier_opened", UiKit.SIZE_BODY, UiKit.LEAF, {"n": payout.cleared_tier_after + 1}))
	if not payout.unlocked.is_empty():
		_reward.add_child(UiKit.key_label("run_end.unlocked", UiKit.SIZE_BODY, UiKit.LEAF, {"n": payout.unlocked.size()}))
	_fit.call_deferred()
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.haptic(state.bal.haptic_ms_heavy)


func _on_again() -> void:
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	visible = false
	UiState.modal_open = false
	game.start_run(_run_id, _tier)


func _on_upgrade() -> void:
	# Home, then the Upgrade screen: the title opens it and comes back to itself on Back
	_on_title()
	var title := get_node_or_null("../Title")
	if title != null and title.has_method("open_mode"):
		title.open_mode(MetaScreen.Mode.UPGRADE)


func _on_title() -> void:
	var game := get_node_or_null("/root/Game")
	visible = false
	UiState.modal_open = false
	if game != null:
		game.abandon_run()


func _on_abandoned() -> void:
	visible = false
	UiState.modal_open = false
