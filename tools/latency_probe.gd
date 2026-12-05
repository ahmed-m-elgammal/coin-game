extends SceneTree
## T7.4: print this build's audio latency.
##
##   godot --headless --path . --script tools/latency_probe.gd
##
## Desktop and mobile builds are measured here. The web build cannot take a `--script`, so it
## runs the same measurement from `Sfx` when the page is opened with `?latency=1`, and writes
## the result into the page title as well as the console (see `services/audio_latency.gd`).
##
## Exit: 0 always; this is a measurement, not a test.

func _initialize() -> void:
	# the audio server needs one mix before it has a latency to report
	await process_frame
	await process_frame
	var values := AudioLatency.measure()
	print("latency_probe: %s" % JSON.stringify(values))
	print("latency_probe: total %.1f ms (%.1f ms buffer + %.1f ms to the next mix)" % [
		AudioLatency.total_ms(values),
		float(values.get("output_latency_ms", 0.0)),
		float(values.get("to_next_mix_ms", 0.0)),
	])
	quit(0)
