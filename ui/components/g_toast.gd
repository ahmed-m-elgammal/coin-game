class_name GToast
extends PanelContainer
## A short message that fades in at the top centre and goes. `GToast.show_on(parent, key)`.
## Fade only: nothing flashes, so it needs no flash_scale; the slide shrinks with shake_scale
## so a player who turned motion off gets a plain fade.

static func show_on(parent: Control, text_key: String, params: Dictionary = {}) -> GToast:
	var t := GToast.new()
	UiKit.used_keys.append(text_key)
	var l := Label.new()
	l.text = Loc.key(text_key, params)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(320.0, parent.size.x - 40.0), 0.0)
	t.add_child(l)
	parent.add_child(t)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.theme_type_variation = &"PanelSoft"
	t.set_anchors_preset(Control.PRESET_CENTER_TOP, true)
	t.position.y = 12.0
	t.modulate.a = 0.0
	var slide := 14.0 * Accessibility.shake_scale()
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, Tokens.T_PRESS * 2.0)
	tw.parallel().tween_property(t, "position:y", 12.0 + slide, Tokens.T_PRESS * 2.0).from(12.0)
	tw.tween_interval(Tokens.T_TOAST)
	tw.tween_property(t, "modulate:a", 0.0, 0.25)
	tw.tween_callback(t.queue_free)
	return t
