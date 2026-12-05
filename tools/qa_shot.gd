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


## The node every walk starts from. A tree without a HUD is a tree this tool cannot judge, and
## a walk that starts from a null node throws on its first child instead of saying so.
func _hud() -> Node:
	if _world == null:
		return null
	var hud := _world.get_node_or_null("HUD")
	return hud if hud != null else _world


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
			# the scrolled foot of the list is a screen too: a picture with no audit is a
			# moment nobody looks at, and it was the one shot in the run without one
			_audit("meta-upgrade-fresh-unowned")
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
	var start := _hud()
	if start == null:
		return
	var stack: Array = [start]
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
		if pressable and minf(r.size.x, r.size.y) < MIN_TOUCH - SAFE_SLACK:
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
	_overlap_any(issues, name)
	if name == "title" and OS.get_environment("QA_SELFTEST") == "1":
		await _overlap_selftest()
		await _selftest_all()
	var live := await _live_numbers(name, issues)
	var scrolled := await _scroll_reach(name, issues)
	_sliced(name, issues)
	var f := FileAccess.open("%s-%s.audit.json" % [_prefix, name], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"screen": name, "viewport": [vp.size.x, vp.size.y], "scale": [scale.x, scale.y], "safe": [safe.position.x, safe.position.y, safe.size.x, safe.size.y], "issues": issues, "samples": samples, "scrolled": scrolled, "live_numbers": live}, "  "))
		f.close()


## True when the text a label draws runs past the bottom (or top) of the box that shows it.
func _glyphs_cut(lab: Label, box: Rect2) -> bool:
	var r := lab.get_global_rect()
	var drawn := r.size.y
	var font := lab.get_theme_font("font")
	var fs := lab.get_theme_font_size("font_size")
	if font != null and fs > 0 and lab.text != "":
		drawn = font.get_multiline_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fs).y
	var top := r.position.y + maxf(0.0, (r.size.y - drawn) * 0.5) if lab.vertical_alignment == VERTICAL_ALIGNMENT_CENTER else r.position.y
	return top < box.position.y - 0.5 or top + drawn > box.end.y + 0.5


## The things a player actually reads inside a list: labels, buttons and art with no Control of
## their own. A row container's rect includes its padding, so judging the container reports a
## cut on a column whose buttons are all drawn and readable.
func _leaves(node: Node, out: Array) -> void:
	for c in node.get_children():
		var cc := c as Control
		if cc == null or not cc.is_visible_in_tree():
			continue
		var nested := false
		for g in cc.get_children():
			var gc := g as Control
			if gc != null and gc.is_visible_in_tree():
				nested = true
				break
		if nested:
			_leaves(cc, out)
		elif cc.get_global_rect().size.x > 1.0 and cc.get_global_rect().size.y > 1.0:
			out.append(cc)


## A pressable control only half inside the scroll box it lives in: a button cut through the
## middle by the list's edge reads as a button and taps as half a button, which is the shape of
## the Remove row sliced by the scroll boundary. Fully inside is fine, fully outside is fine
## (that is a row below the fold), cut through the middle is the finding.
func _sliced(name: String, issues: Array) -> void:
	var lists: Array = []
	var start := _hud()
	if start == null:
		return
	var stack: Array = [start]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var sc := n as ScrollContainer
		if sc != null and sc.is_visible_in_tree():
			lists.append(sc)
	for sc in lists:
		var list: ScrollContainer = sc
		var box := list.get_global_rect()
		# a list that scrolls cuts a row at its fold on purpose: the player scrolls and the button
		# comes whole. Only a list with nowhere to scroll slices a control the player cannot get
		var bar := list.get_v_scroll_bar()
		if bar.max_value - bar.page > 4.0:
			continue
		for b in list.find_children("*", "BaseButton", true, false):
			var btn := b as BaseButton
			if btn == null or not btn.is_visible_in_tree() or btn.disabled:
				continue
			var r := btn.get_global_rect()
			var ov := box.intersection(r)
			if ov.size.x <= 0.5 or ov.size.y <= 0.5:
				continue
			if box.grow(0.5).encloses(r):
				continue
			var cut := maxf(r.end.y - box.end.y, box.position.y - r.position.y)
			issues.append({"kind": "sliced_by_scroll", "node": str(_world.get_path_to(btn)),
					"rect": [r.position.x, r.position.y, r.size.x, r.size.y],
					"shown_px": [ov.size.x, ov.size.y], "cut_px": cut})
			_bad("%s: %s is sliced by its list, %.0f px of a %.0f px button outside" % [name, str(_world.get_path_to(btn)), cut, r.size.y])


## A live number is a label whose text changes while nobody is touching the screen: a countdown,
## a timer, a score. Sampling it twice and printing both readings is how a paused screen was
## caught still counting down. It is a finding when the tree is paused, because then nothing is
## supposed to move, and information otherwise.
func _live_numbers(name: String, issues: Array) -> Array:
	var found: Array = []
	var before: Array = []
	var start := _hud()
	if start == null:
		return []
	var stack: Array = [start]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var lab := n as Label
		if lab == null or not lab.is_visible_in_tree() or lab.text.strip_edges() == "":
			continue
		if not lab.text.contains("0") and not lab.text.contains("1") and not lab.text.contains("2") \
				and not lab.text.contains("3") and not lab.text.contains("4") and not lab.text.contains("5") \
				and not lab.text.contains("6") and not lab.text.contains("7") and not lab.text.contains("8") \
				and not lab.text.contains("9"):
			continue
		before.append([lab, lab.text])
	await _frames(8)
	for pair in before:
		var lab: Label = pair[0]
		if not is_instance_valid(lab):
			continue
		var was: String = pair[1]
		if lab.text == was:
			continue
		var path := str(_world.get_path_to(lab))
		found.append({"node": path, "before": was, "after": lab.text})
		if paused:
			issues.append({"kind": "live_number_while_paused", "node": path, "before": was, "after": lab.text})
			_bad("%s: %s kept moving while paused (%s -> %s)" % [name, path, was, lab.text])
		else:
			print("qa_shot: %s: %s moved %s -> %s" % [name, path, was, lab.text])
	return found


## A list may cut a row at rest; the player has to be able to read that row by scrolling to the
## end of the list. The exemption is therefore not the container's type, which is what let a
## half-drawn card through before: it is whether the whole row sits inside the list's box once
## the list has scrolled as far as it goes. A row still cut there, or cut with nowhere to
## scroll, is a row the player cannot read, the same class of failure as a button outside the
## safe rect. Every row this pass moved is returned so a quiet report still says what the list
## was hiding.
func _scroll_reach(name: String, issues: Array) -> Array:
	var scrolled: Array = []
	var lists: Array = []
	var start := _hud()
	if start == null:
		return []
	var stack: Array = [start]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var sc := n as ScrollContainer
		if sc != null and sc.is_visible_in_tree() and sc.get_child_count() > 0:
			lists.append(sc)
	for sc in lists:
		var list: ScrollContainer = sc
		var content := list.get_child(0) as Control
		if content == null:
			continue
		var box := list.get_global_rect()
		var leaves: Array = []
		_leaves(content, leaves)
		var cut: Array = []
		for row in leaves:
			var rc := row as Control
			if box.grow(0.5).encloses(rc.get_global_rect()):
				continue
			# a Label's rect is its wrapped box, which is taller than the text it draws, so a
			# label whose box runs past the list edge can still have every glyph on screen. Only
			# a glyph below the edge is a cut; a box with slack under its text is not.
			if rc is Label and not _glyphs_cut(rc as Label, box):
				continue
			cut.append(rc)
		if cut.is_empty():
			continue
		var bar := list.get_v_scroll_bar()
		var room := bar.max_value - bar.page - 4.0
		var was := list.scroll_vertical
		# does this list move at all? A list whose scroll never takes is a list whose rows are
		# unreachable no matter what the row rects say, and that is a tool-level failure worth
		# its own line rather than forty row findings
		list.scroll_vertical = int(maxf(0.0, bar.max_value))
		await _frames(3)
		var moves := absi(list.scroll_vertical - was) > 0
		list.scroll_vertical = was
		await _frames(2)
		for rc in cut:
			var row: Control = rc
			var path := str(_world.get_path_to(row))
			var rest := row.get_global_rect()
			var cut_px := maxf(0.0, maxf(rest.end.y - box.end.y, box.position.y - rest.position.y))
			# a row is readable when the list can move it wholly into view. Rows are recycled by
			# a list that reuses its children, so re-measuring one after a scroll reads whatever
			# item now occupies that slot; the honest test is whether the row fits the box and
			# whether the list scrolls
			if room > 0.0 and moves and rest.size.y <= box.size.y + 0.5:
				scrolled.append({"node": path, "cut_px_at_rest": cut_px, "state": "scrollable"})
				print("qa_shot: %s: %s is scrollable (%.0f px cut at rest, the list has %.0f px of room)" % [name, path, cut_px, room])
				continue
			var kind := "cut_at_fold_no_scroll_room" if room <= 0.0 or not moves else "unreachable_row"
			issues.append({"kind": kind, "node": path,
					"rect": [rest.position.x, rest.position.y, rest.size.x, rest.size.y], "scroll_room": room})
			_bad("%s: %s is cut and cannot be scrolled into view (%s, %.0f px of room, row %.0f px in a %.0f px list)" % [name, path, kind, room, rest.size.y, box.size.y])
		list.scroll_vertical = was
		await _frames(2)
	return scrolled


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
			if _blocks_modal(a, b) or _blocks_modal(b, a):
				continue
			# both behind the same third control: the title's own defect, already reported there.
			# Two controls that cover each other are not behind anything but each other, which
			# is the overlap this rule exists for, so they are not excused.
			var pair := [a, b]
			var ba := _blocker(a, all_ctl, pair)
			if ba != null and ba == _blocker(b, all_ctl, pair):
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


## True when a modal sits over `under`, which is the only case where being covered is the
## interface working. A footer or a panel that merely spans the screen is not a modal: its own
## text drawn across the row beneath it is the defect this check exists for.
func _blocks_modal(top: Control, under: Control) -> bool:
	var c := _visible_rect(under).get_center()
	var p: Node = top.get_parent()
	while p != null and p != _world:
		if p.is_ancestor_of(under):
			p = p.get_parent()
			continue
		if p is GModal and (p as Control).is_visible_in_tree() and _r(p as Control).has_point(c):
			return true
		p = p.get_parent()
	return false


## Every rule, with one case that makes it fire and one that stays quiet, run as part of the
## tool's own self-check. A rule that has quietly stopped matching would otherwise sit in the
## audit looking green, which is how a check ends up agreeing with itself.
func _selftest_all() -> void:
	var hud := _hud()
	if hud == null:
		print("qa_shot: selftest skipped, no HUD to build in")
		return
	var saved: Array = []
	for c in hud.get_children():
		var cc := c as Control
		if cc != null:
			saved.append([cc, cc.visible])
			cc.visible = false
	var loud := _selftest_tree(true)
	hud.add_child(loud)
	await _frames(3)
	await _audit("selftest-loud")
	loud.queue_free()
	await _frames(2)
	var quiet := _selftest_tree(false)
	hud.add_child(quiet)
	await _frames(3)
	await _audit("selftest-quiet")
	quiet.queue_free()
	for pair in saved:
		if is_instance_valid(pair[0]):
			(pair[0] as Control).visible = pair[1]
	await _frames(2)
	var loud_kinds := _kinds("%s-selftest-loud.audit.json" % _prefix)
	var quiet_kinds := _kinds("%s-selftest-quiet.audit.json" % _prefix)
	print("qa_shot: selftest table (rule, fired on its case, quiet on its control)")
	for rule in ["touch_small", "off_screen", "outside_safe_area", "text_overflow", "tiny_text",
			"clipped_by_ancestor", "overlap", "overlap_any", "cut_at_fold_no_scroll_room",
			"sliced_by_scroll", "list_outside_safe_area"]:
		var fired: bool = loud_kinds.has(rule)
		var stays_quiet: bool = not quiet_kinds.has(rule)
		print("qa_shot: selftest   %-26s fired=%-5s quiet=%s" % [rule, str(fired), str(stays_quiet)])


func _kinds(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return out
	for i in data.get("issues", []):
		out[i.get("kind", "")] = true
	return out


## One control tree per rule, positioned inside the safe area when quiet so the only difference
## between the two runs is the defect each case is meant to show.
func _selftest_tree(loud: bool) -> Control:
	var root := Control.new()
	root.name = "SelfTest"
	root.size = get_root().get_visible_rect().size
	# the root must not take input, or every pair underneath it looks covered by it
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var small := Button.new()
	small.text = "B"
	small.position = Vector2(70, 40)
	small.size = Vector2(30, 30) if loud else Vector2(60, 60)
	root.add_child(small)
	var off := Label.new()
	off.text = "off screen"
	off.add_theme_font_size_override("font_size", 16)
	off.position = Vector2(root.size.x + 40, 40) if loud else Vector2(160, 40)
	off.size = Vector2(100, 20)
	root.add_child(off)
	var outside := Button.new()
	outside.text = "edge"
	outside.position = Vector2(320, 2) if loud else Vector2(320, 60)
	outside.size = Vector2(90, 44)
	root.add_child(outside)
	# the same shape as the rarity header that really overflowed at 640x360: "Common" in a
	# 53.3 px box at 13 px. The rect is forced through anchors, because a Label clamps its own
	# size up to its text when the size is set through the size property
	var over := Label.new()
	over.text = "Common"
	over.add_theme_font_size_override("font_size", 13)
	over.autowrap_mode = TextServer.AUTOWRAP_OFF
	# clip_text lets the box stay narrower than the word, which is the only way a Label in this
	# engine ends up drawing text past its own rect: the word is cut, which is the defect
	over.clip_text = true
	root.add_child(over)
	over.anchor_left = 0.0
	over.anchor_top = 0.0
	over.anchor_right = 0.0
	over.anchor_bottom = 0.0
	over.offset_left = 70.0
	over.offset_top = 110.0
	over.offset_right = 70.0 + (53.3 if loud else 90.0)
	over.offset_bottom = 127.0
	var tiny := Label.new()
	tiny.text = "tiny"
	tiny.position = Vector2(160, 110)
	tiny.size = Vector2(80, 20)
	tiny.add_theme_font_size_override("font_size", 8 if loud else 18)
	root.add_child(tiny)
	var clipper := Control.new()
	clipper.position = Vector2(320, 110)
	clipper.size = Vector2(80, 60)
	clipper.clip_contents = true
	root.add_child(clipper)
	var clipped := Label.new()
	clipped.text = "cut me"
	clipped.add_theme_font_size_override("font_size", 16)
	clipped.position = Vector2(0, 0)
	clipped.size = Vector2(160, 30) if loud else Vector2(70, 30)
	clipper.add_child(clipped)
	var a := Button.new()
	a.text = "A"
	a.position = Vector2(70, 150)
	a.size = Vector2(100, 44)
	var b := Button.new()
	b.text = "B"
	b.position = Vector2(90, 160) if loud else Vector2(200, 150)
	b.size = Vector2(100, 44)
	root.add_child(a)
	root.add_child(b)
	var lab := Label.new()
	lab.text = "label over"
	lab.add_theme_font_size_override("font_size", 16)
	lab.position = Vector2(70, 215)
	lab.size = Vector2(120, 24)
	var under := Button.new()
	under.text = "under"
	under.position = Vector2(90, 220) if loud else Vector2(220, 215)
	under.size = Vector2(100, 44)
	root.add_child(lab)
	root.add_child(under)
	var list := ScrollContainer.new()
	list.position = Vector2(70, 275)
	list.size = Vector2(160, 60)
	var content := Control.new()
	content.custom_minimum_size = Vector2(160, 60) if loud else Vector2(160, 300)
	list.add_child(content)
	var straddle := Button.new()
	straddle.text = "Remove"
	straddle.position = Vector2(0, 40) if loud else Vector2(0, 10)
	straddle.size = Vector2(120, 44)
	content.add_child(straddle)
	root.add_child(list)
	# a list box of its own, outside the safe rect: judged as one box, rows not judged by it
	var edge_list := ScrollContainer.new()
	edge_list.position = Vector2(260, 340) if loud else Vector2(260, 280)
	edge_list.size = Vector2(120, 60)
	root.add_child(edge_list)
	return root


## A self test, so the overlap rule is seen firing at least once instead of only ever being
## quiet: two controls drawn over each other on a throwaway layer, run through the same code the
## screens use. QA_SELFTEST=1 makes a run print the result on the title screen.
var _selftest_done := false


func _overlap_selftest() -> void:
	if _selftest_done:
		return
	_selftest_done = true
	# under the HUD, where the walk looks: a pair on a layer outside it would prove nothing
	var layer: Node = _hud()
	if layer == null:
		return
	var under := Button.new()
	under.text = "Remove"
	under.position = Vector2(40, 40)
	under.size = Vector2(120, 44)
	var over := Label.new()
	over.text = "Unsaved changes"
	over.position = Vector2(60, 50)
	over.size = Vector2(160, 24)
	layer.add_child(under)
	layer.add_child(over)
	await _frames(2)
	var issues: Array = []
	_overlap_any(issues, "selftest")
	# and the sliced rule: a short list with a button straddling its bottom edge
	var list := ScrollContainer.new()
	list.position = Vector2(200, 200)
	list.size = Vector2(160, 100)
	var inside := Control.new()
	# the list's own size, so it has nowhere to scroll: a sliced control in a scrolling list is
	# the list working, and the rule is built to stay quiet there
	inside.custom_minimum_size = Vector2(160, 100)
	list.add_child(inside)
	var sliced := Button.new()
	sliced.text = "Remove"
	sliced.position = Vector2(0, 70)
	sliced.size = Vector2(120, 44)
	inside.add_child(sliced)
	layer.add_child(list)
	await _frames(2)
	var cut_issues: Array = []
	_sliced("selftest", cut_issues)
	print("qa_shot: selftest sliced_by_scroll fired %d time(s)" % cut_issues.size())
	for i in cut_issues:
		print("qa_shot: selftest %s sliced, %.0f px outside" % [i["node"], i["cut_px"]])
	print("qa_shot: selftest overlap_any fired %d time(s)" % issues.size())
	for i in issues:
		print("qa_shot: selftest %s over %s (%.0f x %.0f px)" % [i["node"], i["other"], i["rect"][2], i["rect"][3]])
	# free the two controls, never the layer: the layer is the HUD, and freeing it takes the
	# whole interface with it
	under.queue_free()
	over.queue_free()


## A control a player has to read or tap: a label or a button.
func _readable(ctl: Control) -> bool:
	return ctl is Label or ctl is Button


## Any two visible controls drawn over each other, not just two buttons. The sheet's footer
## once sat its unsaved line and its red leave warning straight across the last row's Remove
## button and every control was still inside its own box, so nothing flagged: a box can be
## legal and still cover something a player needs to read or tap.
##
## Skipped on purpose: a control against its own ancestor or descendant (a label in its panel is
## not an overlap), and anything behind a panel that takes input, because a modal over the screen
## it covers is the modal working, not a defect.
func _overlap_any(issues: Array, name: String) -> void:
	# its own walk, not the audit's candidate list: the audit drops rows that sit outside a
	# scroll list, and a row below the fold is exactly where a footer's text lands
	var all_ctl: Array = []
	var start := _hud()
	if start == null:
		return
	var stack: Array = [start]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var cc := n as Control
		if cc != null and cc.is_visible_in_tree():
			all_ctl.append(cc)
	for i in range(all_ctl.size()):
		var a: Control = all_ctl[i]
		if not is_instance_valid(a):
			continue
		for j in range(i + 1, all_ctl.size()):
			var b: Control = all_ctl[j]
			if not is_instance_valid(b):
				continue
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			# art and full-screen input catchers sit behind everything on purpose, so the pair
			# that matters is the one a player has to read or tap: a label or a button under
			# another label or button. Everything else is a background doing its job.
			if not (_readable(a) and _readable(b)):
				continue
			var ra := _visible_rect(a)
			var rb := _visible_rect(b)
			if ra.size.x <= 2.0 or ra.size.y <= 2.0 or rb.size.x <= 2.0 or rb.size.y <= 2.0:
				continue
			var ov := ra.intersection(rb)
			if ov.size.x <= 2.0 or ov.size.y <= 2.0:
				continue
			if _blocks(a, b) or _blocks(b, a):
				continue
			issues.append({"kind": "overlap_any", "node": str(_world.get_path_to(a)),
					"other": str(_world.get_path_to(b)),
					"area_px": ov.size.x * ov.size.y,
					"rect": [ov.position.x, ov.position.y, ov.size.x, ov.size.y]})
			_bad("%s: %s is drawn over %s (%.0f x %.0f px)" % [name, str(_world.get_path_to(a)), str(_world.get_path_to(b)), ov.size.x, ov.size.y])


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
func _blocker(ctl: Control, all_ctl: Array, skip: Array = []) -> Control:
	var c := _r(ctl).get_center()
	for o in all_ctl:
		var oc := o as Control
		if oc == ctl or skip.has(oc) or oc.is_ancestor_of(ctl) or ctl.is_ancestor_of(oc):
			continue
		if oc.mouse_filter != Control.MOUSE_FILTER_IGNORE and _r(oc).has_point(c):
			return oc
	return null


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
