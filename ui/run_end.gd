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
var _title: Button = null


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

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full_rect(self, center, false)

	var panel := UiKit.panel(UiKit.INK, 20)
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	center.add_child(panel)

	var column := UiKit.vbox(12)
	panel.add_child(column)
	_heading = UiKit.key_label("run_end.loss.title", UiKit.SIZE_TITLE, UiKit.PAPER)
	column.add_child(_heading)
	_stats = UiKit.vbox(4)
	column.add_child(_stats)
	_chest = UiKit.button("run_end.chest", false, UiKit.SIZE_BODY)
	_chest.name = "Chest"
	_chest.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 12.0)
	_chest.pressed.connect(_on_chest)
	column.add_child(_chest)
	_reward = UiKit.vbox(4)
	_reward.visible = false
	column.add_child(_reward)
	_again = UiKit.button("run_end.again", true, UiKit.SIZE_HEAD)
	_again.name = "Again"
	_again.custom_minimum_size = Vector2(0.0, UiKit.TOUCH + 8.0)
	_again.pressed.connect(_on_again)
	column.add_child(_again)
	_title = UiKit.button("run_end.title", false, UiKit.SIZE_BODY)
	_title.name = "ToTitle"
	_title.pressed.connect(_on_title)
	column.add_child(_title)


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
	visible = true
	UiState.modal_open = true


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


func _on_title() -> void:
	var game := get_node_or_null("/root/Game")
	visible = false
	UiState.modal_open = false
	if game != null:
		game.abandon_run()


func _on_abandoned() -> void:
	visible = false
	UiState.modal_open = false
