extends SceneTree
## Reduce shake and reduce flashing: the global switch defaults to effects on, the settings
## carry both toggles through a save, and turning one off zeroes its scale for the run.
##
## Usage:  godot --headless --script tests/test_accessibility.gd
## Exit:   0 every check holds, 1 one failed.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	print("test_accessibility: reduce shake and flashing")
	_check(Accessibility.shake_scale() == 1.0, "shake defaults on")
	_check(Accessibility.flash_scale() == 1.0, "flashing defaults on")
	var s := Settings.new()
	_check(s.shake and s.flashing, "settings default to effects on")
	s.shake = false
	s.flashing = false
	var d: Dictionary = s.to_dict()
	_check(d["shake"] == false and d["flashing"] == false, "to_dict carries both")
	Accessibility.shake_on = false
	Accessibility.flashing_on = false
	_check(Accessibility.shake_scale() == 0.0, "shake off scales to zero")
	_check(Accessibility.flash_scale() == 0.0, "flashing off scales to zero")
	print("test_accessibility: %d checks, %d failures" % [checks, failures])
	print("test_accessibility: RESULT: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL: %s" % what)
