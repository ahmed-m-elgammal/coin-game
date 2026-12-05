class_name LobbyTabs
extends PanelContainer
## The upright lobby's bottom tab bar: Heroes, Cards, Home, Upgrade, Shop. The tabs are the
## same destinations as the landscape tiles (one list, two presentations). Home is the screen
## you are on, so it is the lit tab; Shop has no system behind it, so it is dimmed with
## "Soon" and cannot be pressed. No counters.

signal tab_pressed(tab: StringName)

const HEIGHT := 64.0


func _ready() -> void:
	theme_type_variation = &"PanelHud"
	custom_minimum_size = Vector2(0.0, HEIGHT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	# id, caption key, state: 0 live, 1 current, 2 locked
	for t in [[&"heroes", "title.tile.heroes", 0], [&"cards", "title.tab.cards", 0],
			[&"home", "title.tab.home", 1], [&"upgrade", "title.tile.upgrade", 0],
			[&"shop", "title.tile.shop", 2]]:
		row.add_child(_tab(t[0], t[1], t[2]))


func _tab(id: StringName, key: String, state: int) -> Button:
	var b := Button.new()
	b.name = "Tab_" + String(id)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0.0, HEIGHT - 12.0)
	UiKit.used_keys.append(key)
	var caption := Loc.key(key)
	match state:
		0:
			b.theme_type_variation = &"BtnTab"
			b.text = caption
		1:
			b.theme_type_variation = &"BtnTabOn"
			b.text = caption
		2:
			b.theme_type_variation = &"BtnTileLocked"
			UiKit.used_keys.append("title.soon")
			b.text = "%s\n%s" % [caption, Loc.key("title.soon")]
			b.disabled = true
	b.clip_text = true
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(st)
		if sb != null:
			sb = sb.duplicate()
			sb.content_margin_left = 2.0
			sb.content_margin_right = 2.0
			b.add_theme_stylebox_override(st, sb)
	b.add_theme_font_size_override("font_size", 13)
	if state != 2:
		b.pressed.connect(func(): tab_pressed.emit(id))
	return b
