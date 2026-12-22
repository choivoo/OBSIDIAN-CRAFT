#!/bin/bash
# Usage: tools/shots.sh OUT_DIR [stage...]  Runs visual smoke-test stages in parallel under Xvfb.
cd "$(dirname "$0")/.."; OUT=$1; shift; mkdir -p "$OUT"
for s in "${@:-menu}"; do
  ( D=$(mktemp -d); XDG_DATA_HOME=$D timeout ${T:-75} xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --audio-driver Dummy res://src/tests/shots.tscn -- --out="$OUT" $(case $s in *:*) echo "--only=tour --tour=$s";; gallery@*) echo "--only=gallery --from=${s#*@}";; *) echo "--only=$s";; esac) > "$OUT/${s//[:,]/_}.log" 2>&1; echo "$s exit $?"; rm -rf "$D" ) &
done; wait
grep -hE "ERROR|TIMEOUT|at: .*res://|\[0\]|^E " "$OUT"/*.log | sort | uniq -c | head -${N:-30}
