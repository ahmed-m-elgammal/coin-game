#!/usr/bin/env bash
## Mobile visual QA: render every screen at every size, audit each one, build the labeled grid.
##
##   GODOT=/path/to/godot tools/qa_grid.sh OUT [size ...]
##
## Default sizes: 812x375 667x375 896x414 375x812 390x844 360x640 1920x1080. Needs xvfb-run,
## python3 with Pillow. The project must be imported once (godot --headless --import).
## Writes OUT/<WxH>/shot-<screen>.png (+ .audit.json), OUT/grid-<screen>.png (one row per
## size), OUT/grid-<size>.png (one row per screen) and OUT/report.md (audit findings).
## Each size takes about 20 s on one core. Exit non-zero when a size fails to capture.
set -u
out=${1:?usage: qa_grid.sh OUT [size ...]}; shift || true
sizes=("$@")
[ ${#sizes[@]} -eq 0 ] && sizes=(812x375 667x375 896x414 375x812 390x844 360x640 1920x1080)
godot=${GODOT:-godot}
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/.." || exit 1
rc=0
for size in "${sizes[@]}"; do
	mkdir -p "$out/$size"
	xvfb-run -a -s "-screen 0 ${size}x24" "$godot" --rendering-driver opengl3 --resolution "$size" \
		--script tools/qa_shot.gd -- --seed 2026 --prefix "$out/$size/shot" > "$out/$size/log.txt" 2>&1
	code=$?
	echo "$size exit $code"
	[ $code -ne 0 ] && rc=1
done
python3 "$here/qa_grid.py" "$out" "${sizes[@]}" || rc=1
exit $rc
