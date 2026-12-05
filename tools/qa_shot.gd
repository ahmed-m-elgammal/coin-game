extends "res://tools/ui_shot.gd"
## Mobile visual QA capture: the same run of screens as tools/ui_shot.gd, and next to every
## PNG a PREFIX-<screen>.audit.json listing what is wrong on that screen. Read only, it
## changes no game state beyond what ui_shot.gd already does.
##
##   godot --rendering-driver opengl3 --resolution 812x375 --script tools/qa_shot.gd -- --prefix /tmp/qa/812x375/shot
##
## Checks, per visible Control: touch target (a pressable control under MIN_TOUCH logical
## pixels on its short side), off screen (outside the window), outside the safe area (outside
## the SafeArea's inner rect), text overflow (a Label or Button whose text is wider than its box
## with no wrap, or taller than its box when wrapped), tiny text (font size under MIN_FONT).

const MIN_TOUCH := 44.0
const MIN_FONT := 11


func _shot(name: String) -> void:
	await super._shot(name)
	_audit(name)
	if name == "title":
		await _meta_screens()


## The meta screens (Heroes, Cards, Upgrade, Daily quests), opened by the title tiles and
## closed by their own Back button, so the title is back for ui_shot's next step.
func _meta_screens() -> void:
	var meta := _screen("Meta")
	for entry in [["Daily", MetaScreen.Mode.QUESTS], ["Collection", MetaScreen.Mode.COLLECTION],
			["Upgrade", MetaScreen.Mode.UPGRADE], ["Heroes", MetaScreen.Mode.HEROES]]:
		if not meta.has_method("show_mode"):
			return
		_screen("Title").hide_screen()
		meta.show_mode(entry[1])
		await _frames(8)
		await super._shot("meta-" + String(entry[0]).to_lower())
		_audit("meta-" + String(entry[0]).to_lower())
		var back := meta.find_child("Back", true, false) as Button
		if back != null:
			back.pressed.emit()
		await _frames(6)


func _audit(name: String) -> void:
	var root := get_root()
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var scale := root.get_final_transform().get_scale()
	var safe := vp
	var sa := _world.get_node_or_null("HUD/SafeArea")
	if sa != null and sa.has_method("insets"):
		var ins: Dictionary = sa.insets()
		safe = Rect2(ins.left, ins.top, vp.size.x - ins.left - ins.right, vp.size.y - ins.top - ins.bottom)
	var issues: Array = []
	var samples: Array = []
	var stack: Array = [_world.get_node("HUD")]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var ctl := n as Control
		if ctl == null or not ctl.is_visible_in_tree():
			continue
		var r := ctl.get_global_rect()
		# rows inside a scroll list are off screen by design: only judge what the list shows
		var sc := ctl.get_parent()
		var in_scroll := false
		while sc != null and sc != _world:
			if sc is ScrollContainer:
				in_scroll = true
				break
			sc = sc.get_parent()
		if in_scroll and not (sc as Control).get_global_rect().intersects(r):
			continue
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		var path := str(_world.get_path_to(ctl)).replace("HUD/SafeArea/Screen/", "")
		var pressable := ctl is BaseButton and ctl.mouse_filter != Control.MOUSE_FILTER_IGNORE and not (ctl as BaseButton).disabled
		var data := {"node": path, "rect": [r.position.x, r.position.y, r.size.x, r.size.y]}
		if pressable and minf(r.size.x, r.size.y) < MIN_TOUCH:
			issues.append(data.merged({"kind": "touch_small", "short_side": minf(r.size.x, r.size.y), "short_side_px": minf(r.size.x * scale.x, r.size.y * scale.y)}))
		if r.size.x > 4.0 and r.size.y > 4.0 and not vp.grow(1.0).encloses(r) and not ctl.clip_contents:
			if pressable or ctl is Label:
				issues.append(data.merged({"kind": "off_screen"}))
		elif pressable and not safe.grow(1.0).encloses(r):
			issues.append(data.merged({"kind": "outside_safe_area"}))
		var text := ""
		var font_size := 0
		var wrap := false
		if ctl is Label:
			text = (ctl as Label).text
			font_size = (ctl as Label).get_theme_font_size("font_size")
			wrap = (ctl as Label).autowrap_mode != TextServer.AUTOWRAP_OFF
		elif ctl is Button:
			text = (ctl as Button).text
			font_size = (ctl as Button).get_theme_font_size("font_size")
			wrap = (ctl as Button).autowrap_mode != TextServer.AUTOWRAP_OFF
		if text != "":
			samples.append({"node": path, "text": text.left(40), "font_px": font_size * minf(scale.x, scale.y), "box_px": [r.size.x * scale.x, r.size.y * scale.y]})
		elif ctl.name.begins_with("Tile") or ctl.get_parent().name in ["Side", "Bottom"]:
			samples.append({"node": path, "text": "", "font_px": 0, "box_px": [r.size.x * scale.x, r.size.y * scale.y]})
		if text != "":
			var font := ctl.get_theme_font("font")
			if font_size > 0 and font_size < MIN_FONT:
				issues.append(data.merged({"kind": "tiny_text", "text": text, "font_size": font_size}))
			if font != null and font_size > 0:
				var ext := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x if wrap else -1.0, font_size)
				if ext.x > r.size.x + 1.0 or ext.y > r.size.y + 1.0:
					issues.append(data.merged({"kind": "text_overflow", "text": text, "text_size": [ext.x, ext.y]}))
	var f := FileAccess.open("%s-%s.audit.json" % [_prefix, name], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"screen": name, "viewport": [vp.size.x, vp.size.y], "scale": [scale.x, scale.y], "safe": [safe.position.x, safe.position.y, safe.size.x, safe.size.y], "issues": issues, "samples": samples}, "  "))
		f.close()
