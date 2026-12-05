class_name GBar
extends ProgressBar
## Progress / health bar. `set_fraction` eases the fill so a hit reads as a drop, not a jump.
## `bar_variation` picks the Theme bar: BarHp (red, damage), BarGold, BarTimer, BarCastle.

var _tween: Tween = null


static func make(bar_variation: StringName = &"BarHp", height: float = 16.0) -> GBar:
	var b := GBar.new()
	b.theme_type_variation = bar_variation
	b.custom_minimum_size = Vector2(0.0, height)
	return b


func _init() -> void:
	theme_type_variation = &"BarHp"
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
