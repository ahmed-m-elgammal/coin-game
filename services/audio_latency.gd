class_name AudioLatency
extends RefCounted
## T7.4: the audio latency of the build it runs in, measured rather than assumed.
##
## Two numbers make up the delay a player hears between a tap and its sound: the buffer the
## driver or the browser holds (`AudioServer.get_output_latency()`) and the wait for the next
## mix (`AudioServer.get_time_to_next_mix()`). `total_ms()` is the worst case, which is the
## number the latency check in `docs/AUDIO.md` records.
##
## On the web the browser's own `AudioContext` adds to it, and iOS Safari is the one that
## matters: it starts its context suspended until a gesture, and its buffer is larger than
## Chrome's. `web()` reads what the browser will say, and `report()` writes the whole set out
## so a device run can be read from the page title or the console without a debugger.
##
## This is a diagnostic, not a rule: nothing in the game reads it, and it costs one call.

## Everything the platform will say about its audio path, in milliseconds.
static func measure() -> Dictionary:
	var out := {
		"platform": "web" if OS.has_feature("web") else ("mobile" if OS.has_feature("mobile") else "desktop"),
		"mix_rate": AudioServer.get_mix_rate(),
		"output_latency_ms": AudioServer.get_output_latency() * 1000.0,
		"to_next_mix_ms": AudioServer.get_time_to_next_mix() * 1000.0,
		"driver_latency_setting_ms": float(ProjectSettings.get_setting("audio/driver/output_latency", 15.0)),
		"driver_latency_web_setting_ms": float(ProjectSettings.get_setting("audio/driver/output_latency.web", 50.0)),
		"mix_buffer_setting": int(ProjectSettings.get_setting("audio/driver/mix_buffer_size", 0)),
	}
	if AudioServer.has_method("get_driver_name"):
		out["driver"] = AudioServer.get_driver_name()
	if OS.has_feature("web"):
		out["web"] = web()
	return out


## What the browser reports about the AudioContext it hands a page.
static func web() -> Dictionary:
	var out := {"base_ms": -1.0, "output_ms": -1.0, "rate": 0}
	if not OS.has_feature("web"):
		return out
	var script := "(function(){try{var C=window.AudioContext||window.webkitAudioContext;var c=new C();" \
		+ "var r={base_ms:(c.baseLatency||-1)*1000,output_ms:(c.outputLatency||-1)*1000,rate:c.sampleRate};" \
		+ "c.close();return JSON.stringify(r);}catch(e){return '{\"error\":\"'+e+'\"}';}})()"
	var text := String(JavaScriptBridge.eval(script, true))
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		out = parsed
	return out


## The worst case a tap waits: the driver's buffer plus the wait for the next mix.
static func total_ms(values: Dictionary) -> float:
	return float(values.get("output_latency_ms", 0.0)) + float(values.get("to_next_mix_ms", 0.0))


## Write the measurement where a device run can be read: the console always, and on the web
## the page title too, so a headless browser's `--dump-dom` returns it with no debugger.
static func report() -> Dictionary:
	var values := measure()
	print("latency: %s" % JSON.stringify(values))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("document.title='latency %s';" % _title(values), true)
		print("latency: title set")
	return values


static func _title(values: Dictionary) -> String:
	var web: Dictionary = values.get("web", {})
	return "out=%.1f next=%.1f total=%.1f base=%.1f browser_out=%.1f rate=%d" % [
		float(values.get("output_latency_ms", 0.0)),
		float(values.get("to_next_mix_ms", 0.0)),
		total_ms(values),
		float(web.get("base_ms", -1.0)),
		float(web.get("output_ms", -1.0)),
		int(values.get("mix_rate", 0)),
	]
