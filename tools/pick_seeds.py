#!/usr/bin/env python3
"""Writes data/seeds.json from seed_scan.gd logs: python3 tools/pick_seeds.py LOG..."""
import json, sys, os, statistics
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = {b["id"]: b["name"] for b in json.load(open(R+"/data/biomes.json"))}; T = {b["id"]: b["name"] for b in json.load(open(R+"/data/structures.json"))}
V = dict(plains="들판", snow="설원", desert="사막", savanna="사바나", swamp="늪", birch="자작나무", hanok="한옥", jungle="정글")
L = [json.loads(l[5:]) for f in sys.argv[1:] for l in open(f) if l.startswith("SEED")]
print(len(L), "seeds, median biomes within 200 blocks:", statistics.median(s["n"] for s in L))
used = set(); out = []
def pick(name, test, key):
    for s in sorted(filter(test, L), key=key):
        if s["seed"] in used: continue
        used.add(s["seed"])
        d = [f"시작: {B[s['spawn']]}"]
        for k in ("village", "surface", "sky"):
            if k in s and s[k][1] < 260: d.append(f"{V.get(s[k][0], s[k][0])+' 마을' if k == 'village' else T[s[k][0]]} 약 {s[k][1]}블록")
        near = [B[b] for b in sorted(s["biomes"], key=s["biomes"].get) if b != s["spawn"] and "ocean" not in b and "river" not in b][:4]
        out.append(dict(name=name, seed=s["seed"], type="normal", desc=" · ".join(d)+" · 주변: "+", ".join(near))); return
vil = lambda s: s.get("village", [0, 9999])[1]; sf = lambda s: s.get("surface", [0, 9999])[1]
pick("마을 옆 첫걸음", lambda s: True, vil)
pick("하늘을 찌르는 산맥", lambda s: True, lambda s: -s["top"])
pick("세계의 축소판", lambda s: True, lambda s: -s["n"])
pick("드넓은 평원", lambda s: s["spawn"] in ("plains", "meadow", "steppe"), lambda s: s["n"])
pick("벚꽃 나들이", lambda s: "cherry_grove" in s["biomes"], lambda s: s["biomes"]["cherry_grove"])
pick("한옥 마을 여행", lambda s: s.get("village", [""])[0] == "hanok", vil)
pick("사막의 비밀", lambda s: {"desert", "dunes"} & set(s["biomes"]), lambda s: min(s["biomes"].get(k, 999) for k in ("desert", "dunes")))
pick("얼음 나라", lambda s: "ice_spikes" in s["biomes"] or "glacier" in s["biomes"], lambda s: min(s["biomes"].get(k, 999) for k in ("ice_spikes", "glacier")))
pick("불의 땅", lambda s: {"volcano", "ember_forest", "ash_waste"} & set(s["biomes"]), lambda s: min(s["biomes"].get(k, 999) for k in ("volcano", "ember_forest", "ash_waste")))
pick("하늘섬 아래", lambda s: "sky" in s, lambda s: s["sky"][1])
pick("탐험가의 유적", lambda s: True, sf)
pick("환상의 숲", lambda s: {"crystal_fields", "ghost_forest", "mushroom_fields", "glow_forest"} & set(s["biomes"]), lambda s: min(s["biomes"].get(k, 999) for k in ("crystal_fields", "ghost_forest", "mushroom_fields", "glow_forest")))
out += [dict(name="한 블록에서 시작", seed=1, type="sky", desc="하늘에 뜬 단 하나의 블록. 캘 때마다 새 블록이 나오고 단계가 올라갑니다."), dict(name="해적의 바다", seed=77, type="islands", desc="크고 작은 섬이 흩어진 바다. 배와 낚싯대를 챙기세요."), dict(name="거인의 땅", seed=88, type="amplified", desc="산과 계곡이 극단적으로 과장된 지형.")]
json.dump(out, open(R+"/data/seeds.json", "w"), ensure_ascii=False, indent=1)
for o in out: print(o["name"], o["seed"], o["desc"])
