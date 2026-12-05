## Services: the only autoload that talks to the outside world.
##
## Owns the profile save, settings, the leaderboard and telemetry, so no other module needs
## to know about `user://`, `ConfigFile` or `HTTPRequest`.
##
## T7.3 landed settings: `services/settings.gd` holds the four values the settings screen
## shows, this node loads them once at boot, puts them into the engine and the mixer, and
## writes them back whenever a switch moves. A restart therefore sounds and reads like the
## session before it. The profile save is still T13.1, and the leaderboard and telemetry are
## T16.6; until then nothing else is persisted and no request is made.
extends Node

## Emitted after the file is written, so a screen can redraw from the saved values.
signal settings_changed

## The player's settings, loaded at boot. Never null after `_ready`.
var settings: Settings = null


func _ready() -> void:
	settings = Settings.new()
	settings.load_from()
	apply_settings()


## Put the current settings into the engine and the mixer. `Sfx` is a sibling autoload that
## may not have run its own `_ready` yet (Services comes first in project.godot), so this is
## also called again from `Sfx`; both directions end in the same state.
func apply_settings() -> void:
	settings.apply(_max_fps(), _battery_fps())
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("apply_settings"):
		sfx.apply_settings(settings.to_dict())
	settings_changed.emit()


## Write the file from the live mixer state. `Sfx` owns the switches while the game runs, so
## it is the source for the three it holds; the language and the battery saver come from here.
func save_settings() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		settings.muted = bool(sfx.muted)
		settings.music = bool(sfx.music_on)
		settings.haptics = bool(sfx.haptics_on)
		settings.battery_saver = bool(sfx.battery_saver)
	if settings.save():
		settings_changed.emit()


## The language row on the settings screen. Returns false when nothing changed.
func set_language(code: String) -> bool:
	if not settings.set_language(code):
		return false
	apply_settings()
	settings.save()
	settings_changed.emit()
	return true


## Cycle to the next language the build has (D5: English only for now).
func next_language() -> void:
	settings.next_language()
	apply_settings()
	settings.save()
	settings_changed.emit()


## Battery saver: fewer frames and no music, which is where a phone run spends its battery.
func set_battery_saver(on: bool) -> void:
	if settings.battery_saver == on:
		return
	settings.battery_saver = on
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("set_battery_saver"):
		sfx.set_battery_saver(on)
	apply_settings()
	settings.save()
	settings_changed.emit()


func _max_fps() -> int:
	var data := get_node_or_null("/root/Data")
	if data != null and data.balance != null and data.balance.perf != null:
		return data.balance.perf.max_fps
	return 60


func _battery_fps() -> int:
	var data := get_node_or_null("/root/Data")
	if data != null and data.balance != null and data.balance.perf != null:
		return data.balance.perf.battery_saver_fps
	return 30
