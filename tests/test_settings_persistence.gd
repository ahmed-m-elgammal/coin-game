extends SceneTree
## Proves T7.3: the four settings survive a restart, an unknown language falls back instead
## of leaving the game in a language it does not have, the battery saver moves the frame
## budget, and a switch on the settings screen reaches the file.
##
##   godot --headless --path . --script tests/test_settings_persistence.gd
##
## "A restart" here is a fresh `Settings` reading the same file, which is exactly what the
## next launch does; nothing is cached between the two instances.
##
## Exit: 0 pass, 1 failure.

const TEST_PATH := "user://settings_test.cfg"
const WORLD := preload("res://scenes/world.tscn")

var failures := 0
var checks := 0
var phase := 0
var world: Node = null
var screen: SettingsScreen = null


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	_check_round_trip()
	_check_defaults()
	_check_language_fallback()
	_check_apply()
	# the screen needs a frame of layout before its switches exist
	world = WORLD.instantiate()
	world.autostart = false
	world.autopilot = false
	get_root().add_child(world)
	world.set_process(false)
	world.set_physics_process(false)


func _process(_delta: float) -> bool:
	phase += 1
	if phase == 1:
		# the autoloads have run their `_ready` by the first frame, so the live switch check
		# can reach Services and Sfx
		_check_live_switch()
		return false
	_check_screen()
	_cleanup()
	_finish()
	return true


# --- the file --------------------------------------------------------------------------

func _check_round_trip() -> void:
	var first := Settings.new()
	first.language = "en"
	first.muted = true
	first.music = false
	first.haptics = false
	first.battery_saver = true
	# write the test file through the same class, then read it back as a new instance
	first.path = TEST_PATH
	_check(first.save(), "the settings file did not save")
	var second := Settings.new()
	_check(second.load_from(TEST_PATH), "the settings file did not load")
	_check(second.muted, "mute did not survive the restart")
	_check(not second.music, "music did not survive the restart")
	_check(not second.haptics, "haptics did not survive the restart")
	_check(second.battery_saver, "battery saver did not survive the restart")
	_check(second.language == "en", "the language did not survive the restart")
	_check(second.to_dict() == first.to_dict(), "the reloaded settings differ from the saved ones")
	# a ConfigFile on disk really holds them, not just a field in memory
	var config := ConfigFile.new()
	_check(config.load(TEST_PATH) == OK, "the file on disk is not a ConfigFile")
	_check(bool(config.get_value("settings", "muted", false)), "the file on disk has no muted key")
	_check(config.has_section_key("settings", "battery_saver"), "the file on disk has no battery_saver key")


func _check_defaults() -> void:
	var fresh := Settings.new()
	_check(not fresh.load_from("user://there_is_no_such_settings.cfg"),
		"a missing file reported that it loaded")
	_check(not fresh.muted and fresh.music and fresh.haptics and not fresh.battery_saver,
		"a first run does not start from the defaults")
	_check(fresh.language == Settings.DEFAULT_LANGUAGE, "a first run does not start in English")


func _check_language_fallback() -> void:
	var config := ConfigFile.new()
	config.set_value("settings", "language", "es")
	config.save(TEST_PATH)
	var loaded := Settings.new()
	loaded.load_from(TEST_PATH)
	# D5 ships English only, so a file written by a build with Spanish must not strand this one
	_check(loaded.language == "en", "a language this build does not have was accepted: %s" % loaded.language)
	_check(not loaded.set_language("es"), "set_language accepted Spanish, which this build does not ship")
	_check(Settings.LANGUAGES.size() == 1 and Settings.LANGUAGES[0] == &"en",
		"the shipped language list is not English only (D5)")


func _check_apply() -> void:
	var s := Settings.new()
	s.path = TEST_PATH
	s.battery_saver = false
	s.apply(60, 30)
	_check(Engine.max_fps == 60, "with the battery saver off the frame budget is %d, not 60" % Engine.max_fps)
	s.battery_saver = true
	s.apply(60, 30)
	_check(Engine.max_fps == 30, "with the battery saver on the frame budget is %d, not 30" % Engine.max_fps)
	s.battery_saver = false
	s.apply(60, 30)
	_check(Engine.max_fps == 60, "the battery saver did not give the frames back")
	_check(TranslationServer.get_locale().begins_with("en"), "the language was not applied to the translation server")


## A switch moved anywhere reaches the file: Sfx holds the state, Services writes it.
func _check_live_switch() -> void:
	var services := get_root().get_node_or_null("Services")
	var sfx := get_root().get_node_or_null("Sfx")
	_check(services != null and services.settings != null, "Services has no settings")
	if services == null or services.settings == null or sfx == null:
		return
	var original: String = services.settings.path
	services.settings.path = TEST_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	sfx.set_muted(true)
	sfx.set_music_on(false)
	services.save_settings()
	var reloaded := Settings.new()
	_check(reloaded.load_from(TEST_PATH), "the switch did not write the file")
	_check(reloaded.muted, "the mute switch did not reach the file")
	_check(not reloaded.music, "the music switch did not reach the file")
	sfx.set_muted(false)
	sfx.set_music_on(true)
	services.settings.path = original


# --- the screen ------------------------------------------------------------------------

func _check_screen() -> void:
	var services := get_root().get_node_or_null("Services")
	screen = world.get_node_or_null("HUD/SafeArea/Screen/Settings") as SettingsScreen
	_check(screen != null, "the world has no settings screen")
	if screen == null:
		return
	_check(not screen.is_shown(), "the settings screen is up before anything opened it")
	var title := world.get_node_or_null("HUD/SafeArea/Screen/Title")
	_check(title != null, "the world has no title screen")
	if title == null:
		return
	var button := title.find_child("Settings", true, false) as Button
	_check(button != null, "the title screen has no way into the settings")
	if button == null:
		return
	button.pressed.emit()
	_check(screen.is_shown(), "the settings button did not open the screen")
	_check(UiState.modal_open, "the settings screen does not hold the board still")
	var language := screen.find_child("Language", true, false) as Button
	var sound := screen.find_child("Sound", true, false) as Button
	var battery := screen.find_child("Battery", true, false) as Button
	_check(language != null and sound != null and battery != null, "the screen is missing a row")
	_check(language.text == Loc.key("settings.language.en"), "the language row does not read English")
	if services != null and services.settings != null:
		var original: String = services.settings.path
		services.settings.path = TEST_PATH
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
		var was: bool = services.settings.battery_saver
		if battery != null:
			battery.pressed.emit()
		_check(services.settings.battery_saver != was, "the battery row did not change the setting")
		var reloaded := Settings.new()
		_check(reloaded.load_from(TEST_PATH), "the battery row did not write the file")
		_check(reloaded.battery_saver == services.settings.battery_saver,
			"the file disagrees with the screen about the battery saver")
		if battery != null:
			battery.pressed.emit()
		services.settings.path = original
	var back := screen.find_child("Back", true, false) as Button
	_check(back != null, "the screen has no back button")
	if back != null:
		back.pressed.emit()
	_check(not screen.is_shown(), "back did not close the screen")
	_check(title.is_shown(), "back did not bring the title screen back")


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	if world != null:
		world.queue_free()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("test_settings: FAIL %s" % message)


func _finish() -> void:
	if failures == 0:
		print("test_settings: %d checks, 0 failures" % checks)
		print("test_settings: RESULT: PASS")
	else:
		print("test_settings: %d checks, %d failures" % [checks, failures])
		print("test_settings: RESULT: FAIL")
	quit(1 if failures > 0 else 0)
