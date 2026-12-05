#!/usr/bin/env bash
## Render every screen at the size sweep every screen has to fit, one folder per size:
##
##   GODOT=/path/to/godot tools/ui_sweep.sh /tmp/sweep [size ...]
##
## With no sizes it runs 812x375 and 375x812 (phones), 1024x768 and 768x1024 (tablets),
## 1180x820 (iPad), 1280x720 (desktop browser) and 2340x1080 (modern phone). Each size gets
## its own xvfb screen and its own run of tools/ui_shot.gd, with the notch it implies, and
## the files land as OUT/<WxH>/shot-<screen>.png. Exit is non-zero when any size fails.
set -u
out=${1:-/tmp/ui-sweep}; shift || true
sizes=("$@")
[ ${#sizes[@]} -eq 0 ] && sizes=(812x375 375x812 1024x768 768x1024 1180x820 1280x720 2340x1080)
godot=${GODOT:-godot}
rc=0
for size in "${sizes[@]}"; do
	mkdir -p "$out/$size"
	xvfb-run -a -s "-screen 0 ${size}x24" "$godot" --rendering-driver opengl3 --resolution "$size" \
		--script tools/ui_shot.gd -- --prefix "$out/$size/shot" > "$out/$size/log.txt" 2>&1
	code=$?
	echo "$size exit $code"
	[ $code -ne 0 ] && rc=1
done
exit $rc
