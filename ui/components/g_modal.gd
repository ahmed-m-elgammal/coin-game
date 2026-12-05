class_name GModal
extends Control
## A centred dialog over a dim backdrop that swallows taps. It pops in (scale + fade) and
## holds UiState.modal_open while up. Add content to `body`; `close()` pops it out.

signal closed

## Pop in/out time, seconds.
const SCREEN_SECONDS := 0.22
## The air a dialog keeps from the top and bottom of the screen.
const SAFE_MARGIN := 12.0

var body: VBoxContainer = null
var _panel: PanelContainer = null
var _scroll: ScrollContainer = null


static func make(title_key: String = "") -> GModal:
	var m := GModal.new()
	if title_key != "":
		UiKit.used_keys.append(title_key)
		var t := Label.new()
		t.theme_type_variation = &"LabelHead"
		t.text = Loc.key(title_key)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m.body.add_child(t)
	return m


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"PanelDialog"
	center.add_child(_panel)
	# the body sits in a scroll that only has a range when the dialog is taller than the safe area
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_panel.add_child(_scroll)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.custom_minimum_size = Vector2(280.0, 0.0)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)


## Keeps the panel inside the safe area: rows draw closer together on a short screen, and
## when they still do not fit the body scrolls. Rows keep their own height (44 and up).
func _fit() -> void:
	if body == null or not is_inside_tree():
		return
	body.add_theme_constant_override("separation", 12)
	var chrome := 40.0
	var sb := _panel.get_theme_stylebox("panel")
	if sb != null:
		chrome = sb.get_minimum_size().y
	var avail := get_viewport_rect().size.y - 2.0 * SAFE_MARGIN - chrome
	var need := body.get_combined_minimum_size().y
	if need > avail:
		body.add_theme_constant_override("separation", 6)
		need = body.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(body.get_combined_minimum_size().x, minf(need, avail))


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit.call_deferred()
	UiState.modal_open = true
	# keep the dialog inside a short landscape screen: never taller than the viewport
	_panel.pivot_offset = _panel.size * 0.5
	modulate.a = 0.0
	_panel.scale = Vector2(0.9, 0.9)
	var tw := create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 1.0, SCREEN_SECONDS)
	tw.tween_property(_panel, "scale", Vector2.ONE, SCREEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	UiState.modal_open = false
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 0.0, SCREEN_SECONDS * 0.6)
	tw.tween_callback(func():
		closed.emit()
		queue_free())
