#!/bin/bash
# Multiplayer test: one dedicated server process + separate client processes over real WebSockets.
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; O=$(mktemp -d); PORT=$((26000 + RANDOM % 2000))
mkdir -p "$O/keys"; for k in a b c; do openssl genrsa -traditional -out "$O/keys/$k.pem" 2048 2>/dev/null; openssl rsa -in "$O/keys/$k.pem" -pubout -out "$O/keys/$k.pub" 2>/dev/null; done
OPS=$(printf %s "$(cat "$O/keys/a.pub")" | sha256sum | cut -d' ' -f1)      # player id = sha256 of the public key
XDG_DATA_HOME=$O/s timeout 90 $G --headless --path . -- --server --world=net --type=flat --difficulty=0 --port=$PORT --password=pw --ops=$OPS > "$O/server.log" 2>&1 & S=$!
for _ in $(seq 60); do grep -q "서버 시작" "$O/server.log" && break; sleep .25; done
bot() { XDG_DATA_HOME=$O/$1 timeout 75 $G --headless --path . res://src/tests/net_bot.tscn -- --role=$1 --key=$O/keys/$2.pem --victim=$O/keys/a.pub --port=$PORT > "$O/$1.log" 2>&1; }
bot a a & A=$!; bot b b & B=$!; bot badpass c & C=$!; bot badproto c & D=$!; bot forged c & F=$!
R=0; for p in $A $B $C $D $F; do wait $p || R=1; done
kill $S 2>/dev/null; wait $S 2>/dev/null
grep -hE "^(PASS|FAIL)|SCRIPT ERROR|at: .*res://" "$O"/*.log
E=$(cat "$O"/*.log | grep -c "SCRIPT ERROR"); P=$(cat "$O"/*.log | grep -c ^PASS); F=$(cat "$O"/*.log | grep -c ^FAIL)
[ "$E" -gt 0 ] || [ "$F" -gt 0 ] && R=1
echo "NET passed=$P failed=$F script_errors=$E"
printf '{"date":"%s","passed":%d,"failed":%d,"script_errors":%d,"checks":%s}\n' "$(date -u +%FT%TZ)" $P $F $E "$(cat "$O"/{a,b,badpass,badproto,forged}.log | grep -E '^(PASS|FAIL)' | python3 -c 'import sys,json;print(json.dumps(sys.stdin.read().splitlines(),ensure_ascii=False))')" > reports/net_results.json
[ -n "$KEEP" ] && cp "$O"/*.log "$KEEP"; rm -rf "$O"; exit $R
