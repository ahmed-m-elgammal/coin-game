class_name GBadge
extends Label
## A small pill: a count, or a word such as "Soon". `alert` makes it red. A badge with a
## count of 0 hides, so nothing shows a counter it has not earned.

@export var alert := false:
	set(v):
		alert = v
		theme_type_variation = &"BadgeAlert" if v else &"Badge"


static func make(value: String, is_alert: bool = false) -> GBadge:
	var b := GBadge.new()
	b.alert = is_alert
	b.text = value
	return b


func _init() -> void:
	theme_type_variation = &"Badge"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_count(n: int) -> void:
	visible = n > 0
	text = str(n) if n < 100 else "99+"
