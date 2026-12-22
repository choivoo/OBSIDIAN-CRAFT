#!/bin/bash
# Runs the automated test suite in parallel shards and merges reports/test_results.json.
cd "$(dirname "$0")/.." || exit 1
N=${N:-4}; O=$(mktemp -d); GODOT=${GODOT:-godot}
for i in $(seq 0 $((N-1))); do
  XDG_DATA_HOME=$O/d$i timeout ${T:-300} $GODOT --headless --path . --script src/tests/run_tests.gd -- --shard=$i/$N "$@" > "$O/$i.log" 2>&1 &
done
wait
grep -hE "^(PASS|FAIL|     )|SCRIPT ERROR|at: GDS|RESULT|Program crashed" "$O"/*.log | cut -c1-240 | awk '!s[$0]++'
ERR=$(cat "$O"/*.log | grep -c "SCRIPT ERROR"); echo "script errors: $ERR"
python3 - "$O" "$ERR" <<'P'
import json,glob,os,sys
t=[];m={}
for f in sorted(glob.glob('reports/test_part_*.json')):
    d=json.load(open(f)); t+=d.pop('tests'); m=d; os.remove(f)
if t:
    m['script_errors']=int(sys.argv[2]); m['passed']=sum(x['ok'] for x in t); m['total']=len(t); m['tests']=sorted(t,key=lambda x:x['test'])
    json.dump(m,open('reports/test_results.json','w'),ensure_ascii=False,indent=1)
    print(f"TOTAL {m['passed']}/{m['total']}")
    sys.exit(m['passed']!=m['total'] or int(sys.argv[2])>0)
P
R=$?; rm -rf "$O"; exit $R
