class_name GTab
extends GButton
## One tab of a tab bar: a toggle, on = gold face. Put them in a ButtonGroup so one is on.

static func tab_make(key: String, group: ButtonGroup) -> GTab:
	var t := GTab.new()
	t.text_key = key
	t.toggle_mode = true
	t.button_group = group
	return t


func _init() -> void:
	super()
	theme_type_variation = &"BtnTab"
	toggled.connect(func(on: bool): theme_type_variation = &"BtnTabOn" if on else &"BtnTab")
