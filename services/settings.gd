class_name Settings
extends RefCounted
## The player's settings, saved through `ConfigFile` at `user://settings.cfg` (T7.3).
##
## Plain data with a load and a save, so a test can round-trip it with no scene tree, and so
## the one thing that knows about the file is `Services`. The fields are the four the settings
## screen shows: language, mute, music and battery saver, plus vibration, which the HUD's
## switches already own.
##
## Language is English only at launch (decision D5). The field and the file key are here, and
## the screen reads `LANGUAGES`, so adding Spanish is one row in that list and one column in
## `strings.csv`, not a change to this class.

## Where the file lives. A test writes somewhere else and never touches the real one.
const PATH := "user://settings.cfg"
const SECTION := "settings"
const DEFAULT_LANGUAGE := "en"

## The languages the screen offers. D5: English first, Spanish added later.
const LANGUAGES: Array[StringName] = [&"en"]

var path: String = PATH
var language: String = DEFAULT_LANGUAGE
var muted: bool = false
var music: bool = true
var haptics: bool = true
var battery_saver: bool = false
## Camera shake and flashing hits: on means the effect plays (the default).
var shake: bool = true
var flashing: bool = true


## Read the file at `file_path`. Returns false (and keeps the defaults) when there is none,
## which is a first run, not an error.
func load_from(file_path: String = PATH) -> bool:
	path = file_path
	var config := ConfigFile.new()
	if config.load(file_path) != OK:
		return false
	language = _accepted_language(String(config.get_value(SECTION, "language", DEFAULT_LANGUAGE)))
	muted = bool(config.get_value(SECTION, "muted", muted))
	music = bool(config.get_value(SECTION, "music", music))
	haptics = bool(config.get_value(SECTION, "haptics", haptics))
	battery_saver = bool(config.get_value(SECTION, "battery_saver", battery_saver))
	shake = bool(config.get_value(SECTION, "shake", shake))
	flashing = bool(config.get_value(SECTION, "flashing", flashing))
	return true


## Write the file. Returns false when the write fails, so a caller can say so instead of
## silently losing a setting.
func save() -> bool:
	var config := ConfigFile.new()
	config.set_value(SECTION, "language", language)
	config.set_value(SECTION, "muted", muted)
	config.set_value(SECTION, "music", music)
	config.set_value(SECTION, "haptics", haptics)
	config.set_value(SECTION, "battery_saver", battery_saver)
	config.set_value(SECTION, "shake", shake)
	config.set_value(SECTION, "flashing", flashing)
	return config.save(path) == OK


## The settings as a plain dictionary, for the mixer and for a test.
func to_dict() -> Dictionary:
	return {
		"language": language,
		"muted": muted,
		"music": music,
		"haptics": haptics,
		"battery_saver": battery_saver,
		"shake": shake,
		"flashing": flashing,
	}


## The language, if it is one this build has; the default otherwise. A save written by a
## newer build with a language this one does not have must not leave the game in it.
func set_language(code: String) -> bool:
	var accepted := _accepted_language(code)
	if accepted == language:
		return false
	language = accepted
	return true


func next_language() -> void:
	var i := LANGUAGES.find(StringName(language))
	language = String(LANGUAGES[(i + 1) % LANGUAGES.size()])


## The translation key that names the current language on the screen.
func language_key() -> String:
	return "settings.language.%s" % language


## Put the settings into the engine: the language the translation server reads, and the frame
## budget the battery saver changes. Both numbers are data (`Balance.perf`).
func apply(max_fps: int, battery_fps: int) -> void:
	TranslationServer.set_locale(language)
	Accessibility.shake_on = shake
	Accessibility.flashing_on = flashing
	var wanted: int = battery_fps if battery_saver and battery_fps > 0 else max_fps
	if wanted > 0:
		Engine.max_fps = wanted


func _accepted_language(code: String) -> String:
	return code if LANGUAGES.has(StringName(code)) else DEFAULT_LANGUAGE
