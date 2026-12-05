extends SceneTree
## The cooldown sweep view hook: it clamps the fraction it is given and ignores the mouse, so a
## button under it still takes the tap.
##
## Usage:  godot --headless --script tests/test_cooldown_sweep.gd
## Exit:   0 every check holds, 1 one failed.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	print("test_cooldown_sweep: the clock wipe hook")
	var sweep := CooldownSweep.new()
	root.add_child(sweep)
	sweep.set_fraction(1.7)
	_check(sweep.fraction == 1.0, "a fraction above 1 clamps to 1")
	sweep.set_fraction(-0.3)
	_check(sweep.fraction == 0.0, "a fraction below 0 clamps to 0")
	sweep.set_fraction(0.4)
	_check(is_equal_approx(sweep.fraction, 0.4), "a fraction in range is kept")
	_check(sweep.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the wipe never takes the tap")
	print("test_cooldown_sweep: %d checks, %d failures" % [checks, failures])
	print("test_cooldown_sweep: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL: %s" % what)
