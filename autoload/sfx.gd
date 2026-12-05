## Sfx: the audio pool and the map from a game event to a sound.
##
## The simulation emits events and this node decides what they sound like, so no sound
## choice lives in sim/. Buses, the voice pool and the per-sound minimum gap are here.
##
## Stub. The event to sound map and the pool are T7.2. Until then nothing plays, and the two
## switches the HUD owns (mute and music) only flip the state the mixer will read, so the
## buttons are not lying about what they do: they are the same two settings T7.3 saves.
##
## Haptics live here for the same reason the sounds do: they are device output a screen asks
## for, never a rule. The lengths are data (`Balance.haptic_ms_tap`, `haptic_ms_heavy`).
extends Node

## Emitted when either switch changes, so a button can redraw without polling.
signal settings_changed

## Every sound off. Music is a separate switch, as it is on every phone game.
var muted: bool = false
## Music on or off, independent of the effects.
var music_on: bool = true
## Haptics on or off. Off on the web and on desktop, where there is no motor to turn.
var haptics_on: bool = true


func set_muted(value: bool) -> void:
	if muted == value:
		return
	muted = value
	settings_changed.emit()


func set_music_on(value: bool) -> void:
	if music_on == value:
		return
	music_on = value
	settings_changed.emit()


func toggle_muted() -> void:
	set_muted(not muted)


func toggle_music() -> void:
	set_music_on(not music_on)


## One short vibration, in milliseconds. The caller passes a length from the balance
## (`haptic_ms_tap` or `haptic_ms_heavy`), so the feel is data. A no-op off mobile, with
## haptics off, or in a build with no motor.
func haptic(ms: int) -> void:
	if not haptics_on or not OS.has_feature("mobile"):
		return
	if ms > 0:
		Input.vibrate_handheld(ms)
