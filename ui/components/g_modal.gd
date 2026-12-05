class_name GModal
extends Control
## A centred dialog over a dim backdrop that swallows taps. It pops in (scale + fade) and
## holds UiState.modal_open while up. Add content to `body`; `close()` pops it out.

signal closed

## Pop in/out time, seconds.
const SCREEN_SECONDS := 0.22

var body: VBoxContainer = null
var _panel: PanelContainer = null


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
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.custom_minimum_size = Vector2(280.0, 0.0)
	_panel.add_child(body)


func _ready() -> void:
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
