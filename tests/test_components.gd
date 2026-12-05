extends SceneTree
## Components build, take the Theme variations, and Soon tiles are locked with no counter.
##   godot --headless --path . --script tests/test_components.gd
var fails := 0
func ok(c: bool, m: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", m)
func _init() -> void:
	var th := GameTheme.build()
	for v in ["Primary", "Secondary", "Danger", "Tab", "TabOn"]:
		ok(th.has_stylebox("pressed", v), "button variation " + v)
	for v in ["PanelDark", "PanelSoft", "Modal"]:
		ok(th.has_stylebox("panel", v), "panel variation " + v)
	var b := GButton.make("title.play", GButton.Kind.DANGER)
	ok(b.theme_type_variation == &"Danger", "kind sets variation")
	var tile := GTile.make("title.tile.shop", null, true)
	ok(tile.disabled, "locked tile is disabled")
	ok(not tile._badge.visible, "no badge without a count")
	tile.set_badge(0)
	ok(not tile._badge.visible, "zero count hides badge")
	tile.set_badge(3)
	ok(tile._badge.visible and tile._badge.text == "3", "count shows")
	var g := ButtonGroup.new()
	var t1 := GTab.tab_make("title.tile.heroes", g)
	var t2 := GTab.tab_make("title.tile.shop", g)
	t2.button_pressed = true
	ok(t2.theme_type_variation == &"TabOn" and t1.theme_type_variation == &"Tab", "tab on/off variation")
	var bar := GBar.new()
	bar.set_fraction(0.2, false)
	ok(is_equal_approx(bar.value, 0.2), "bar fraction")
	for n in [b, tile, t1, t2, bar]:
		n.free()
	print("test_components: ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
