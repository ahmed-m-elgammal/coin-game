class_name GTile
extends Button
## A lobby tile: icon, caption under it. A locked tile is dimmed, shows "Soon" and cannot be
## pressed. A badge shows only when `set_badge` is given a real count.

var _icon: TextureRect = null
var _caption: Label = null
var _soon: GBadge = null
var _badge: GBadge = null

static func make(caption_key: String, tex: Texture2D, locked: bool) -> GTile:
	var t := GTile.new()
	t.setup(caption_key, tex, locked)
	return t


func setup(caption_key: String, tex: Texture2D, locked: bool) -> void:
	UiKit.used_keys.append(caption_key)
	_caption.text = Loc.key(caption_key)
	_icon.texture = tex
	disabled = locked
	theme_type_variation = &"BtnTileLocked" if locked else &"BtnTile"
	_soon.visible = locked
	_icon.modulate = Color(1, 1, 1, 0.45) if locked else Color.WHITE
	if locked:
		UiKit.used_keys.append("title.soon")
		_soon.text = Loc.key("title.soon")


func set_badge(n: int) -> void:
	_badge.set_count(n)


func _init() -> void:
	theme_type_variation = &"BtnTile"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(64.0, 72.0)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_icon)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", UiTokens.SIZE_MICRO)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_caption)
	_soon = GBadge.new()
	_soon.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_soon.position.y = -4.0
	add_child(_soon)
	_badge = GBadge.make("", true)
	_badge.visible = false
	_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_badge.position = Vector2(-8.0, -6.0)
	add_child(_badge)
