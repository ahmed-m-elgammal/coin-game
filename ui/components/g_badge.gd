class_name GBadge
extends PanelContainer
## A small pill: a count, or a word such as "Soon". `alert` makes it red. `set_count(0)`
## hides it, so nothing shows a counter it has not earned.

var _label: Label = null

@export var text := "":
	set(v):
		text = v
		if _label != null:
			_label.text = v
@export var alert := false:
	set(v):
		alert = v
		_restyle()


static func make(value: String, is_alert: bool = false) -> GBadge:
	var b := GBadge.new()
	b.alert = is_alert
	b.text = value
	return b


func _init() -> void:
	theme_type_variation = &"PanelChip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.theme_type_variation = &"LabelMicro"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _restyle() -> void:
	if alert:
		var box := UiTokens.panel_box(UiTokens.DANGER, UiTokens.R_CHIP, UiTokens.DANGER_DEEP, false)
		box.content_margin_left = 6.0
		box.content_margin_right = 6.0
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		add_theme_stylebox_override("panel", box)
		_label.add_theme_color_override("font_color", UiTokens.CREAM)
	else:
		remove_theme_stylebox_override("panel")
		_label.remove_theme_color_override("font_color")


func set_count(n: int) -> void:
	visible = n > 0
	text = str(n) if n < 100 else "99+"
