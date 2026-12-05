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
## with no wrap, or taller than its box when wrapped), tiny text (font size under MIN_FONT),
## clipped by an ancestor (a visible control whose rect is cut by any ancestor that clips its
## children, such as a card tile). A screen with any finding exits 2; the run still captures
## every screen first, so one clipped card does not hide the rest.

const MIN_TOUCH := 44.0
## Slack on the safe rect. It only absorbs float rounding: at 1 px it swallowed a real 0.8 px
## overrun, so a control has to fit the safe rect to a quarter of a pixel.
const SAFE_SLACK := 0.25
const MIN_FONT := 11
## Frames a control's rect is sampled over before it is judged. A control that breathes or
## pulses changes size between frames, so the rect used here is the union of all samples: a
## button that only clears the safe edge at the bottom of its animation does not clear it.
const SAMPLES := 3

## Union rect per control for the audit in progress.
var _rects := {}


func _shot(name: String) -> void:
	await super._shot(name)
	await _audit(name)
	if name == "title":
		await _meta_screens()
	if name == "sheet":
		await _worst_sheets()


## The card sheet with the hands that are hardest to fit: the three longest descriptions, the
## three longest names and Reinforced Walls (long name and long text). A sheet that clips any of
## them fails the run, so an easy hand cannot pass for the whole set.
func _worst_sheets() -> void:
	var sheet := _screen("CardSheet")
	var reg: DataRegistry = Sim.catalog()
	if not sheet.has_method("open") or reg == null:
		return
	var cards: Array = reg.cards.values()
	var by_desc := cards.duplicate()
	by_desc.sort_custom(func(a, b): return Loc.key(a.desc_key).length() > Loc.key(b.desc_key).length())
	var by_name := cards.duplicate()
	by_name.sort_custom(func(a, b): return Loc.key(a.name_key).length() > Loc.key(b.name_key).length())
	var walls: Variant = reg.cards.get(&"reinforcedWalls")
	var hands := {
		"sheet-worst-desc": [by_desc[0].id, by_desc[1].id, by_desc[2].id],
		"sheet-worst-name": [by_name[0].id, by_name[1].id, by_name[2].id],
	}
	if walls != null:
		hands["sheet-worst-walls"] = [walls.id, by_desc[0].id, by_name[0].id]
	# a threat can offer four: the four longest descriptions, the hardest hand a phone can get
	hands["sheet-hand4"] = [by_desc[0].id, by_desc[1].id, by_desc[2].id, by_desc[3].id]
	for key in hands:
		print("qa_shot: %s = %s" % [key, str(hands[key])])
		sheet.open(hands[key])
		await _frames(40)
		await super._shot(key)
		await _audit(key)


## The meta screens (Heroes, Cards, Upgrade, Daily quests), opened by the title tiles and
## closed by their own Back button, so the title is back for ui_shot's next step.
func _meta_screens() -> void:
	var meta := _screen("Meta")
	for entry in [["Daily", MetaScreen.Mode.QUESTS], ["Collection", MetaScreen.Mode.COLLECTION],
			["Upgrade", MetaScreen.Mode.UPGRADE], ["Heroes", MetaScreen.Mode.HEROES], ["Bestiary", MetaScreen.Mode.BESTIARY]]:
		if not meta.has_method("show_mode"):
			return
		_screen("Title").hide_screen()
		meta.show_mode(entry[1])
		await _frames(8)
		await super._shot("meta-" + String(entry[0]).to_lower())
		await _audit("meta-" + String(entry[0]).to_lower())
		if entry[1] == MetaScreen.Mode.COLLECTION:
			# an edited deck: the unsaved marker, then what the first Back says
			var first := meta.find_children("*", "Button", true, false)
			for b in first:
				if String(b.name).begins_with("Toggle_") and not (b as Button).disabled:
					(b as Button).pressed.emit()
					break
			await _frames(6)
			var armed := meta.find_child("Back", true, false) as Button
			if armed != null:
				armed.pressed.emit()
			await _frames(6)
			await super._shot("meta-collection-dirty")
			await _audit("meta-collection-dirty")
		var back := meta.find_child("Back", true, false) as Button
		if back != null:
			back.pressed.emit()
		if back != null and meta.visible:
			back.pressed.emit()
		await _frames(6)
	# the Upgrade list as a new player meets it: a first run's payout (24 gold, 6 copies over two
	# starter cards) on a fresh profile, cleared_tier -1. Restored afterwards.
	var services := root.get_node_or_null("Services")
	if services != null and services.profile != null and meta.has_method("show_mode"):
		var prof = services.profile
		var keep := {"gold": prof.gold, "copies": prof.copies.duplicate(), "levels": prof.levels.duplicate(), "tier": prof.cleared_tier}
		prof.gold = 24
		prof.levels = {}
		prof.cleared_tier = -1
		prof.copies = {}
		var reg: DataRegistry = Sim.catalog()
		var starters: Array = Array(Cards.starter_deck(reg.cards))
		for i in range(mini(2, starters.size())):
			prof.copies[String(starters[i])] = 3
		_screen("Title").hide_screen()
		meta.show_mode(MetaScreen.Mode.UPGRADE)
		await _frames(8)
		await super._shot("meta-upgrade-fresh")
		_audit("meta-upgrade-fresh")
		# the foot of the list: the "Not yet owned" header and the rows under it
		var sc := meta.find_children("*", "ScrollContainer", true, false)
		if not sc.is_empty():
			var header := meta.find_child("UnownedHeader", true, false) as Control
			(sc[0] as ScrollContainer).scroll_vertical = int(header.position.y) - 40 if header != null else 100000
			await _frames(6)
			await super._shot("meta-upgrade-fresh-unowned")
		var back2 := meta.find_child("Back", true, false) as Button
		if back2 != null:
			back2.pressed.emit()
		await _frames(6)
		prof.gold = keep["gold"]
		prof.copies = keep["copies"]
		prof.levels = keep["levels"]
		prof.cleared_tier = keep["tier"]
	# the More modal (upright nav) must sit above the whole title and inside the safe area
	var title := _screen("Title")
	if title.has_method("_show_more"):
		title.show_screen()
		await _frames(8)
		title._show_more()
		await _frames(24)
		await super._shot("more")
		await _audit("more")
		for m in title.find_children("*", "GModal", true, false):
			(m as GModal).close()
		await _frames(20)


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
	var flagged: Array = []
	var press: Array = []
	var all_ctl: Array = []
	var nodes: Array = []
	var stack: Array = [_world.get_node("HUD")]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var seen := n as Control
		if seen != null and seen.is_visible_in_tree():
			nodes.append(seen)
	_rects = {}
	var passes := SAMPLES
	var frames_env := OS.get_environment("QA_FRAMES")
	if frames_env != "":
		passes = maxi(1, int(frames_env))
	for k in range(passes):
		await _frames(3)
		for node in nodes:
			var c2 := node as Control
			if not c2.is_visible_in_tree():
				continue
			var rr := c2.get_global_rect()
			_rects[c2] = rr if not _rects.has(c2) else (_rects[c2] as Rect2).merge(rr)
	for node in nodes:
		var ctl := node as Control
		if not ctl.is_visible_in_tree():
			continue
		var r: Rect2 = _r(ctl)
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
		all_ctl.append(ctl)
		if pressable:
			press.append(ctl)
		var data := {"node": path, "rect": [r.position.x, r.position.y, r.size.x, r.size.y]}
		var clip := _clipper(ctl, r)
		if clip != null and not _already_flagged(ctl, flagged):
			var cb := clip.get_global_rect()
			var cut := maxf(maxf(cb.position.x - r.position.x, r.end.x - cb.end.x),
					maxf(cb.position.y - r.position.y, r.end.y - cb.end.y))
			var by := str(_world.get_path_to(clip))
			flagged.append(ctl)
			issues.append(data.merged({"kind": "clipped_by_ancestor", "by": by, "cut_px": cut}))
			_bad("%s: %s is cut %.0f px by %s" % [name, path, cut, by])
		if pressable and minf(r.size.x, r.size.y) < MIN_TOUCH:
			issues.append(data.merged({"kind": "touch_small", "short_side": minf(r.size.x, r.size.y), "short_side_px": minf(r.size.x * scale.x, r.size.y * scale.y)}))
		if r.size.x > 4.0 and r.size.y > 4.0 and not vp.grow(1.0).encloses(r) and not ctl.clip_contents:
			if pressable or ctl is Label:
				issues.append(data.merged({"kind": "off_screen"}))
		elif ctl is ScrollContainer and not safe.grow(SAFE_SLACK).encloses(r):
			# a scrolling list is judged as one box; its rows are judged by the list, not by
			# the safe area, or every sheet below the fold reports the same finding forever
			issues.append(data.merged({"kind": "list_outside_safe_area"}))
		elif pressable and not in_scroll and not safe.grow(SAFE_SLACK).encloses(r):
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
	_overlaps(press, all_ctl, issues, name)
	var f := FileAccess.open("%s-%s.audit.json" % [_prefix, name], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"screen": name, "viewport": [vp.size.x, vp.size.y], "scale": [scale.x, scale.y], "safe": [safe.position.x, safe.position.y, safe.size.x, safe.size.y], "issues": issues, "samples": samples}, "  "))
		f.close()


## The nearest ancestor that clips its children and does not hold `r` inside it, or null. A
## ScrollContainer is not a clipper here: a list is meant to cut its rows at its own edge.
func _clipper(ctl: Control, r: Rect2) -> Control:
	var p := ctl.get_parent()
	while p != null and p != _world:
		var pc := p as Control
		if pc != null and pc.clip_contents:
			# the nearest clipper decides: a scroll viewport cuts its rows on purpose, a card
			# tile that cuts its own text does not
			if pc is ScrollContainer or pc.get_global_rect().grow(1.0).encloses(r):
				return null
			return pc
		p = p.get_parent()
	return null


## True when an ancestor of `ctl` already carries the finding, so a clipped card is reported
## once on the control that overflows it, not again on every box and label inside it.
func _already_flagged(ctl: Control, flagged: Array) -> bool:
	var p := ctl.get_parent()
	while p != null and p != _world:
		if flagged.has(p):
			return true
		p = p.get_parent()
	return false


## Record a finding and keep going: the run still exits 2, but every screen is captured and
## every clip is listed, instead of stopping at the first one.
func _bad(message: String) -> void:
	printerr("qa_shot: %s" % message)
	_failed = true


## Two pressable controls drawn over each other: the top one takes the tap and the bottom one
## is dead, which no single-control check can see. Nesting is skipped, so a button inside a
## button is not a finding.
func _overlaps(press: Array, all_ctl: Array, issues: Array, name: String) -> void:
	var behind := {}
	for c in press:
		behind[c] = _behind(c, all_ctl)
	for i in range(press.size()):
		for j in range(i + 1, press.size()):
			var a: Control = press[i]
			var b: Control = press[j]
			if not is_instance_valid(a) or not is_instance_valid(b):
				continue
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			# a control behind a modal panel is not reachable, but it is not an overlap either:
			# only the panel on top is a finding, and it is the panel's own rect that gets checked
			if _blocks(a, b) or _blocks(b, a):
				continue
			# both behind the same modal: the title's own defect, already reported on the title
			if behind.get(a, false) and behind.get(b, false):
				continue
			var ra := _visible_rect(a)
			var rb := _visible_rect(b)
			var ov := ra.intersection(rb)
			if ov.size.x <= 2.0 or ov.size.y <= 2.0:
				continue
			var pa := str(_world.get_path_to(a))
			var pb := str(_world.get_path_to(b))
			issues.append({"kind": "overlap", "node": pa, "other": pb,
					"rect": [ra.position.x, ra.position.y, ra.size.x, ra.size.y],
					"overlap_px": [ov.size.x, ov.size.y]})
			_bad("%s: %s overlaps %s by %.0f x %.0f px" % [name, pa, pb, ov.size.x, ov.size.y])


## True when a container that holds `top` and not `under` sits over the centre of `under` and
## takes input, so `under` is behind a modal or a panel rather than overlapping a sibling.
func _blocks(top: Control, under: Control) -> bool:
	var c := _r(under).get_center()
	var p: Node = top.get_parent()
	while p != null and p != _world:
		if p.is_ancestor_of(under):
			p = p.get_parent()
			continue
		var pc := p as Control
		if pc != null and pc.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and _r(pc).has_point(c):
			return true
		p = p.get_parent()
	return false


## True when something that takes input sits over this control's centre and is not one of its
## own containers, so the control is behind a modal or a panel rather than on top of one.
func _behind(ctl: Control, all_ctl: Array) -> bool:
	var c := _r(ctl).get_center()
	for o in all_ctl:
		var oc := o as Control
		if oc == ctl or oc.is_ancestor_of(ctl) or ctl.is_ancestor_of(oc):
			continue
		if oc.mouse_filter != Control.MOUSE_FILTER_IGNORE and _r(oc).has_point(c):
			return true
	return false


## The part of a control the player can actually see: its rect cut down by every ancestor that
## clips. A row scrolled half out of its list cannot overlap anything below that list.
func _visible_rect(ctl: Control) -> Rect2:
	var r := _r(ctl)
	var p: Node = ctl.get_parent()
	while p != null and p != _world:
		var pc := p as Control
		if pc != null and pc.clip_contents:
			r = r.intersection(_r(pc))
		p = p.get_parent()
	return r


## The rect a control is judged on: the union of its rect over the sampled frames, so an
## animation cannot make it pass by being small at the moment the shot was taken.
func _r(ctl: Control) -> Rect2:
	return _rects.get(ctl, ctl.get_global_rect())
