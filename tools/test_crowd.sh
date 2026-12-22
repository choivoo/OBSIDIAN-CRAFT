#!/bin/bash
# Eight clients at once, each through a proxy with 100 ms +- 40 ms one-way delay, plus a rejected ninth.
cd "$(dirname "$0")/.." || exit 1
# fixed seed: the bots walk straight lines, and about a quarter of all flat worlds have a tree there
G=${GODOT:-godot}; O=$(mktemp -d); PORT=${PORT:-$((28000 + RANDOM % 1000))}; LAG=$((PORT + 1000)); N=${N:-8}
mkdir -p "$O/keys"; OPS=
for i in $(seq 0 $((N-1))); do openssl genrsa -traditional -out "$O/keys/c$i.pem" 2048 2>/dev/null; OPS+=$(printf %s "$(openssl rsa -in "$O/keys/c$i.pem" -pubout 2>/dev/null)" | sha256sum | cut -d' ' -f1),; done
XDG_DATA_HOME=$O/s timeout 115 $G --headless --path . -- --server --world=crowd --type=flat --seed=${SEED:-77} --difficulty=0 --port=$PORT --max=$N --password=pw --ops=$OPS --stats > "$O/server.log" 2>&1 & S=$!
timeout 115 python3 tools/lag_proxy.py $LAG $PORT ${DELAY:-100} ${JITTER:-40} & L=$!
for _ in $(seq 60); do grep -q "서버 시작" "$O/server.log" && break; sleep .25; done
bot() { XDG_DATA_HOME=$O/$1 timeout 100 $G --headless --path . res://src/tests/net_bot.tscn -- --role=$1 --count=$N --port=$LAG "${@:2}" > "$O/$1.log" 2>&1; }
PS=(); for i in $(seq 0 $((N-1))); do bot c$i --key=$O/keys/c$i.pem & PS+=($!); done
for _ in $(seq 120); do [ "$(cat "$O"/c?.log | grep -c 'crowd ready')" = $N ] && break; sleep .25; done
bot full & PS+=($!)
# HITCH=1: the server process freezes for 1.2 s twice while everybody is walking
[ -n "$HITCH" ] && { G_PID=$(pgrep -P $S | head -1); for _ in 1 2; do sleep 1.2; kill -STOP $G_PID; sleep 1.2; kill -CONT $G_PID; done; }
R=0; for p in "${PS[@]}"; do wait $p || R=1; done
kill $S $L 2>/dev/null; wait $S $L 2>/dev/null
grep -hE "^(PASS|FAIL)|missing|SCRIPT ERROR|at: .*res://" "$O"/*.log | sort | uniq -c | sort -rn | grep -E "FAIL|ERROR|full|missing"; grep "tick" "$O/server.log" | tail -1
E=$(cat "$O"/*.log | grep -c "SCRIPT ERROR"); P=$(cat "$O"/*.log | grep -c ^PASS); F=$(cat "$O"/*.log | grep -c ^FAIL)
{ [ "$E" -gt 0 ] || [ "$F" -gt 0 ]; } && R=1
echo "CROWD players=$N passed=$P failed=$F script_errors=$E"
printf '{"date":"%s","players":%d,"delay_ms":%d,"jitter_ms":%d,"passed":%d,"failed":%d,"script_errors":%d,"server":"%s"}\n' "$(date -u +%FT%TZ)" $N ${DELAY:-100} ${JITTER:-40} $P $F $E "$(grep tick "$O/server.log" | tail -1)" > reports/crowd_results.json
[ -n "$KEEP" ] && cp "$O"/*.log "$KEEP"; rm -rf "$O"; exit $R
