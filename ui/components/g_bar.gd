class_name GBar
extends ProgressBar
## Progress / health bar. `set_fraction` eases the fill so a hit reads as a drop, not a jump.
## The fill turns red under 30%.

var _tween: Tween = null


func _init() -> void:
	theme_type_variation = &"HpBar"
	show_percentage = false
	max_value = 1.0
	value = 1.0
	custom_minimum_size = Vector2(0.0, 16.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_fraction(f: float, animate: bool = true) -> void:
	f = clampf(f, 0.0, 1.0)
	if _tween != null:
		_tween.kill()
	if animate and is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(self, "value", f, 0.2)
	else:
		value = f
	var fill := get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	fill.bg_color = Tokens.RED if f < 0.3 else Tokens.GREEN
	add_theme_stylebox_override("fill", fill)
