#!/usr/bin/env python3
"""Content pipeline: python3 tools/build_content.py [--sounds] [--check]
Generates data/*.json, the tile atlas, the icon sheet and a machine readable validation report.
All art, sounds and models are synthesised by the scripts in tools/content (nothing is imported from other games)."""
import csv, hashlib, json, math, os, re, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import numpy as np
from PIL import Image
from tools.content import base
from tools.content.structures import *
from tools.content.structures import structures
from tools.content.creatures import PATTERNS, pattern_sheet
ROOT = base.ROOT; errors, warnings = [], []
def err(*a): errors.append(" ".join(map(str, a)))
def warn(*a): warnings.append(" ".join(map(str, a)))

# ------------------------------------------------------------------ merge first-generation data
shaped = {r["out"] for r in rec}
recipes = [r for r in base.rec if r["out"] not in shaped or r["station"] == "furnace" or r["out"] in ("oak_planks", "birch_planks", "pine_planks") and False]
seen = {r["id"] for r in recipes}
for r in rec:
    i, k = r["id"], 2
    while r["id"] in seen: r["id"] = "%s_%d" % (i, k); k += 1
    seen.add(r["id"]); recipes.append(r)
uniq = {}
for r in recipes: uniq.setdefault((r["station"], r["out"], json.dumps(r["in"], sort_keys=True)), r)
recipes = list(uniq.values())
for r in recipes:       # legacy smelting groups used by the specialised furnaces
    if r["station"] == "furnace" and "group" not in r: r["group"] = "food" if r["out"].startswith(("cooked", "baked")) else ("metal" if r["out"].endswith("_ingot") else "mineral")
for t, v in base.tags.items(): tags[t] = list(dict.fromkeys(tags.get(t, []) + v))
L_ = dict(base.loot); L_.update(loot); loot = L_
for k in ("grass",): loot[k] = [base.L("wheat_seeds", 1, 1, .12)]+[base.L(c, 1, 1, .012) for c in ("tomato_seeds", "corn_seeds", "cabbage_seeds", "napa_seeds", "radish_seeds", "beet_seeds", "carrot", "potato", "onion", "garlic", "rice_seeds", "barley_seeds", "cotton_seeds", "chili_seeds", "bean_seeds", "soybean_seeds", "pumpkin_seeds", "melon_seeds", "lettuce_seeds", "spinach_seeds", "cucumber_seeds", "eggplant_seeds", "peanut_seeds", "tea_seeds", "sesame_seeds", "rye_seeds", "pepper_corn_seeds", "ginger")]
for f in ("junk", "fish", "treasure"): pass
loot["fishing"] = [base.L(n, 1, 1, w) for n, w in (("carp", .3), ("trout", .2), ("salmon", .2), ("catfish", .12), ("goldfish", .05), ("eel", .1), ("piranha", .04))]
loot["fishing_sea"] = [base.L(n, 1, 1, w) for n, w in (("cod", .3), ("sardine", .25), ("mackerel", .2), ("tuna", .1), ("snapper", .1), ("clownfish", .05), ("pufferfish", .05), ("raw_squid", .06), ("sturgeon", .03), ("icefish", .04))]
loot["fishing_lava"] = [base.L("lavafish", 1, 1, 1.)]
loot["fishing_treasure"] = [base.L(n, 1, 1, w) for n, w in (("pearl", .3), ("ancient_coin", .5), ("name_tag", .1), ("tome_lure_1", .1), ("saddle_whistle", .08), ("gold_ingot", .2), ("sapphire", .1), ("bow", .1))]

# ------------------------------------------------------------------ tint / animation post-processing of tiles
def soft(n, sel=None):
    im = tiles[n]; m = im[..., 3] > 0
    if sel is not None: m &= sel(im)
    im[m, 3] = 178
green = lambda im: (im[..., 1].astype(int) > im[..., 0].astype(int)+8)
soft("grass_top"); soft("grass_side", green)
for t in ("tall_grass", "fern", "vines"): soft(t)
B_ = {b["id"]: b for b in blocks}
B_["grass"]["tint"] = "grass"; B_["tall_grass"]["tint"] = "grass"
for w in WOODS: soft(w+"_leaves"); B_[w+"_leaves"]["tint"] = "foliage"; B_[w+"_leaves"]["sway"] = True
for b in blocks:
    if b.get("fluid") == "water": b["tint"] = "water"
def waves(n, frames, base_, amp, cols, a, seed):
    r = rng(seed); ks = [(int(r.integers(-2, 3)), int(r.integers(-2, 3)), int(r.choice([-1, 1])), r.uniform(0, 6.28)) for _ in range(7)]; Y, X = np.mgrid[0:16, 0:16]
    for f in range(frames):
        h = sum(np.sin(2*np.pi*((kx*X+ky*Y)/16+s*f/frames)+p) for kx, ky, s, p in ks)/3.2; im = blank()
        for y in range(16):
            for x in range(16): im[y, x] = [*hexc(cols[int(np.clip((h[y, x]+1)*.5*len(cols), 0, len(cols)-1))]), a]
        tiles[n if f == 0 else "%s@%d" % (n, f)] = im
waves("water", 8, 0, 0, ["2a5cb8", "3066c4", "3a72cf", "4a86dc", "6ba4ec"], 176, "w1"); waves("lava", 8, 0, 0, ["a82c08", "cc4410", "ec6a18", "fb9428", "ffc850"], 255, "l1")
waves("_m", 8, 0, 0, ["0", "1", "2", "3", "4"] if False else ["000000", "404040", "808080", "c0c0c0", "ffffff"], 255, "mg1"); mg = tiles["magma"].copy()
for f in range(4):
    q = tiles["_m" if f == 0 else "_m@%d" % (f*2)]; im = mg.copy(); hot = im[..., 0] > 150; im[hot, :3] = np.clip(im[hot, :3]*(.72+.5*q[hot, :1]/255.), 0, 255); tiles["magma" if f == 0 else "magma@%d" % f] = im
for k in [k for k in tiles if k.startswith("_m")]: del tiles[k]
anims = {"water": 8, "lava": 8, "magma": 4}
ms_ = blank(); ms_[...] = [255, 0, 255, 255]; ms_[:8, :8] = ms_[8:, 8:] = [20, 20, 20, 255]; tiles["missing"] = ms_; B_["missing"]["tex"] = "missing"

# ------------------------------------------------------------------ block model of state 0 (mirror of src/core/shapes.gd)
P = .0625
def model0(b):
    s = b.get("shape", "cube")
    if s == "stairs": return [[0, 0, 0, 1, .5, 1], [0, .5, 0, 1, 1, .5]]
    if s == "slab": return [[0, 0, 0, 1, .5, 1]]
    if s == "gate": return [[0, .3125, .4375, .125, 1, .5625], [.875, .3125, .4375, 1, 1, .5625], [.125, .375, .4375, .875, .5625, .5625], [.125, .75, .4375, .875, .9375, .5625], [.4375, .5625, .4375, .5625, .75, .5625]]
    if s == "trapdoor": return [[0, 0, 0, 1, .1875, 1]]
    if s == "button": return [[.25, .3, .375, .75, .55, .625]]
    if s == "lever": return [[.3125, 0, .25, .6875, .1875, .75], [.4375, .1875, .25, .5625, .6875, .375]]
    if s == "plate": return [[P, 0, P, 1-P, P, 1-P]]
    if s == "torch": return [[.4375, 0, .4375, .5625, .625, .5625]]
    if s == "panel": return b.get("boxes", [[0, 0, 0, 1, 1, P]])
    if s == "sign": return [[0, .5, .4375, 1, 1, .5625], [.4375, 0, .4375, .5625, .5, .5625]]
    if s == "fence": return [[.0625, 0, .375, .3125, 1, .625], [.6875, 0, .375, .9375, 1, .625], [.3125, .375, .4375, .6875, .5625, .5625], [.3125, .75, .4375, .6875, .9375, .5625]]
    if s == "wall": return [[0, 0, .3125, 1, .875, .6875], [.25, 0, .25, .75, 1, .75]]
    if s == "flat": return [[0, 0, 0, 1, b.get("height", P), 1]]
    if s == "box": return b.get("boxes", [b.get("box", [0, 0, 0, 1, 1, 1])])
    return [[0, 0, 0, 1, 1, 1]]
STATES = dict(stairs=8, sign=8, trapdoor=8, slab=3, gate=4, door=16, button=12, lever=12, plate=2, torch=5, panel=4)
def nstates(b):
    if "stages" in b: return b["stages"]
    n = STATES.get(b.get("shape", "cube"), {"axis": 3, "facing": 4}.get(b.get("orient"), 1)); return n*2 if "lit" in b else n
def texs(t): return [t] if isinstance(t, str) else list(t.values())
def btiles(b):
    if "stages" in b: return ["%s_%d" % (b["tex"] if isinstance(b["tex"], str) else b["id"], s) for s in range(b["stages"])]
    o = texs(b["tex"])
    if "lit" in b and "tex" in b["lit"]: o = o+texs(b["lit"]["tex"])
    return o

# ------------------------------------------------------------------ icons
def face_tex(b, f):       # f: 0 side(+x) 1 top 2 front(+z)
    t = b["tex"]
    if isinstance(t, str): return tiles[t]
    side = t.get("side"); return tiles[side if f == 0 else (t.get("top", side) if f == 1 else t.get("front", side))]
r_ = np.array([1, 0, -1])*.7071; u_ = np.array([-1, 2, -1])*.40825; d_ = np.array([-1, -1, -1])*.57735
gx, gy = np.meshgrid(np.arange(32), np.arange(32)); OR = np.array([.5, .5, .5])-d_*4+r_*(((gx+.5)/32-.5)*1.5)[..., None]+u_*((.5-(gy+.5)/32)*1.72)[..., None]
def iso(b):
    im = np.zeros((32, 32, 4), np.uint8); best = np.full((32, 32), 1e9)
    for q in model0(b):
        lo, hi = np.array(q[:3], float), np.array(q[3:6], float); t0 = (hi-OR)/d_; t1 = (lo-OR)/d_; tn = t0.max(-1); ax = t0.argmax(-1); tf = t1.min(-1); ok = (tn < tf) & (tn < best)
        h = OR+d_*tn[..., None]
        for a in range(3):
            t = face_tex(b, a); m = ok & (ax == a); X, Y, Z = h[m].T
            U, Vv = ((1-Z, 1-Y), (X, Z), (X, 1-Y))[a]; c = t[np.clip((Vv*16).astype(int), 0, 15), np.clip((U*16).astype(int), 0, 15)].astype(float)
            vis = c[:, 3] > 25; idx = np.argwhere(m)[vis]; k = (.62, 1., .82)[a]; c = c[vis]
            al = np.where(c[:, 3] < 250, 255 if not b.get("translucent") else 215, 255)
            im[idx[:, 0], idx[:, 1]] = np.concatenate([np.clip(c[:, :3]*k, 0, 255), al[:, None]], 1).astype(np.uint8); best[idx[:, 0], idx[:, 1]] = tn[m][vis]
    return im
def big(t): o = np.kron(t, np.ones((2, 2, 1), np.uint8)); o[..., 3] = np.where((o[..., 3] > 0), np.where(o[..., 3] < 120, 150, 255), 0); return o
def block_icon(b):
    if b.get("shape") == "door":
        o = np.zeros((32, 32, 4), np.uint8); o[:16, 8:24] = tiles[b["tex"]["upper"]]; o[16:, 8:24] = tiles[b["tex"]["side"]]; o[..., 3] = np.where(o[..., 3] > 0, 255, 0); return o
    if "stages" in b: return big(tiles[btiles(b)[-1]])
    if b.get("shape") in ("cross", "pane") or b.get("flat_icon"): return big(face_tex(b, 2))
    return iso(b)

# ------------------------------------------------------------------ validation
ids = [b["id"] for b in blocks]; iid = [i["id"] for i in items]; ALL = set(ids) | set(iid)
for l_, n in ((ids, "block"), (iid, "item"), ([r["id"] for r in recipes], "recipe"), ([b["id"] for b in biomes], "biome"), ([s["id"] for s in structures], "structure")):
    d = {x for x in l_ if l_.count(x) > 1} if len(set(l_)) != len(l_) else set()
    for x in d: err("duplicate", n, x)
for x in set(ids) & set(iid): err("item shadows block", x)
used = set()
for b in blocks:
    try: ts = btiles(b)
    except Exception as e: err("block", b["id"], "texture spec", e); continue
    for t in ts:
        used.add(t)
        if t not in tiles: err("block", b["id"], "missing tile", t)
        if t in anims: used.update("%s@%d" % (t, k) for k in range(1, anims[t]))
    if not b.get("hidden") and b.get("loot") and b["loot"] not in loot: err("block", b["id"], "unknown loot", b["loot"])
    if b.get("drop") and b["drop"] not in ALL: err("block", b["id"], "unknown drop", b["drop"])
    if b.get("machine") and b["machine"] not in machines: err("block", b["id"], "unknown machine")
used.add("missing")
hang = re.compile("[가-힣]"); nm = {}
for d in blocks+items:
    if not hang.search(d["name"]): err("no Korean name", d["id"], d["name"])
    if not d.get("hidden"): nm.setdefault(d["name"], []).append(d["id"])
for n, l_ in nm.items():
    if len(l_) > 1: warn("shared display name", n, l_)
for i in items:
    if i["id"] not in tiles: err("item without sprite", i["id"])
    if i.get("places") and i["places"] not in ids: err("item places unknown block", i["id"])
    for k in ("effect", "hit"):
        if k in i and i[k][0] not in effects: err("item effect", i["id"], i[k])
    for e in i.get("passive", {}):
        if e not in effects: err("item passive", i["id"], e)
for r in recipes:
    if r["out"] not in ALL: err("recipe output", r["id"], r["out"])
    for k in r["in"]:
        if k.startswith("#"):
            if k[1:] not in tags: err("recipe tag", r["id"], k)
        elif k not in ALL: err("recipe input", r["id"], k)
    if r["out"] in r["in"] and len(r["in"]) == 1 and r["count"] >= r["in"][r["out"]]: err("self duplicating recipe", r["id"])
STN = {b.get("station") for b in blocks} | {"hand", "workbench"} | {k for m in machines.values() for k in m["recipes"]}
for s in {r["station"] for r in recipes}-STN: err("recipe station without block", s)
for m, d in machines.items():
    for k in d["recipes"]:
        for r in recipes:
            if r["station"] == k and len(r["in"]) > max(x["inputs"] for x in machines.values() if k in x["recipes"]): err("recipe needs too many slots", r["id"], m)
for t, l_ in tags.items():
    for x in l_:
        if x not in ALL: err("tag", t, x)
    tags[t] = list(dict.fromkeys(l_))
for t, l_ in loot.items():
    for e in l_:
        if e["item"] not in ALL: err("loot", t, e["item"])
for e in ents.values():
    if e["loot"] not in loot: err("entity loot", e["id"])
    for t in e.get("trades", []):
        for x in (t[0], t[2]):
            if x not in ALL: err("trade", e["id"], x)
    for k in ("food", "tame", "lays", "shear"):
        if e.get(k) and e[k] not in ALL: err("entity", k, e["id"], e[k])
    for k in ("summons", "splits"):
        if e.get(k) and e[k] not in ents: err("entity", k, e["id"], e[k])
    for p in e["parts"]:
        if p.get("pat", "plain") not in PATTERNS: err("pattern", e["id"], p["pat"])
TREES = set(WOODS) | {"big_oak", "swamp_oak", "tall_birch", "fruit_oak", "giant_pine", "giant_mahogany", "baobab", "giant_redcap", "giant_browncap", "giant_glowcap"}
for b in biomes:
    for x in [b["top"], b["fill"]]+[p[0] for p in b["plants"]]+b["flowers"]+b.get("extra", [])+b.get("strata", [])+[c[0] for c in b.get("ceil", [])]+[b[k] for k in ("patch", "rock") if k in b]:
        if x not in B_: err("biome block", b["id"], x)
    for t in b["trees"]:
        if t[0] not in TREES: err("biome tree", b["id"], t[0])
for s in structures:
    for n in s["palette"]:
        if n in ("", "air"): continue
        a, _, k = n.partition("#")
        if a not in {b["id"] for b in blocks}: err("structure block", s["id"], n)
        elif int(k or 0) >= nstates(next(b for b in blocks if b["id"] == a)): err("structure state", s["id"], n)
    for e in s["entities"]:
        if e[0] not in ents: err("structure entity", s["id"], e)
    if sum(s["data"][1::2]) != s["size"][0]*s["size"][1]*s["size"][2]: err("structure data", s["id"])
# two hand/table recipes that a crafting grid cannot tell apart
sig = {}
for r in recipes:
    if r["station"] in ("hand", "workbench"):
        k = ("s", tuple(r["pattern"]), tuple(sorted(r["key"].items()))) if "pattern" in r else ("u", tuple(sorted(r["in"].items())))
        if "pattern" in r: k = ("s", tuple("".join(r["key"].get(c, " ") + "|" for c in row) for row in r["pattern"]))
        sig.setdefault(k, set()).add(r["out"])
for k, v in sig.items():
    if len(v) > 1: err("ambiguous grid recipe", k, sorted(v))
# every survival item needs a source
src = {r["out"] for r in recipes} | {e["item"] for l_ in loot.values() for e in l_} | {b.get("drop", b["id"]) for b in blocks if not b.get("hidden") and b.get("category", "자연") == "자연"} | {t[2] for e in ents.values() for t in e.get("trades", [])} | {e[k] for e in ents.values() for k in ("lays", "shear") if e.get(k)} | {i.get("leaves") for i in items} | {b["seed"] for b in blocks if b.get("seed")}
base_nat = {b["id"] for b in blocks if "category" not in b}
palu = {n.split("#")[0] for s in structures for n in s["palette"]}
nosrc = sorted(x for x in ALL if x not in src and x not in base_nat and x not in palu and not (B_.get(x) or {}).get("hidden") and not next((i for i in items if i["id"] == x and (i.get("creative") or i["id"].endswith("_bucket"))), None))
nosrc = [x for x in nosrc if not (B_.get(x, {}).get("category", "자연") == "자연" or x.endswith(("_stripped_log", "_leaves")) or x == "water_bottle")]   # careful engraving, shears, axe, vial: proven by the "survival_sources" game test
for x in nosrc: warn("no survival source", x)

# ------------------------------------------------------------------ icon sheet
vis = [b for b in blocks if not b.get("hidden")]; ic_names, ic_imgs = [], []
if not [e for e in errors if "tile" in e or "sprite" in e]:
    for b in vis: ic_names.append(b["id"]); ic_imgs.append(block_icon(b))
    for i in items: ic_names.append(i["id"]); ic_imgs.append(big(tiles[i["id"]]))
hs = {}
for n, im in zip(ic_names, ic_imgs):
    if (im[..., 3] > 0).sum() < 24: err("blank icon", n)
    hs.setdefault(hashlib.md5(im.tobytes()).hexdigest(), []).append(n)
for l_ in hs.values():
    if len(l_) > 1: warn("identical icon", l_)

cats = {}
for d in vis+items: cats[d.get("category", "재료")] = cats.get(d.get("category", "재료"), 0)+1
food = [i for i in items if i.get("food") or i.get("drink")]; gear = [i for i in items if i.get("tool") or "armor" in i or i.get("bow") or i.get("shield") or i.get("passive") or i.get("staff") or i.get("rod")]
report = dict(ok=not errors, errors=errors, warnings=warnings, counts=dict(blocks=len(blocks), visible_blocks=len(vis), block_states=sum(nstates(b) for b in blocks), items=len(items), recipes=len(recipes), creatures=len(ents), bosses=sum(e["kind"] == "boss" for e in ents.values()), npcs=sum(e["kind"] == "npc" for e in ents.values()), biomes=len(biomes), structures=len(structures), decor=cats.get("장식", 0), building=cats.get("건축", 0), food_and_drink=len(food), equipment=len(gear), functional=cats.get("기능", 0), machines=len(machines), effects=len(effects), engravings=len(engravings), tiles=len(used), icons=len(ic_names), loot_tables=len(loot), tags=len(tags), **{"ambient_"+k: v for k, v in dict(kinds=len({b["ambient"] for b in biomes if b["ambient"]})).items()}))
os.makedirs(os.path.join(ROOT, "reports"), exist_ok=True); json.dump(report, open(os.path.join(ROOT, "reports/content_validation.json"), "w"), ensure_ascii=False, indent=1)
print(json.dumps(report["counts"], ensure_ascii=False)); print(len(errors), "errors", len(warnings), "warnings")
for e in errors[:40]: print("ERROR", e)
if "-v" in sys.argv: [print("warn", w) for w in warnings]
if errors: sys.exit(1)
if "--check" in sys.argv: sys.exit(0)

# ------------------------------------------------------------------ output
def dump(name, d):
    with open(os.path.join(ROOT, "data", name+".json"), "w") as f:
        if isinstance(d, list): f.write("[\n"+",\n".join(json.dumps(x, ensure_ascii=False, separators=(",", ":")) for x in d)+"\n]\n")
        else: json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
def sheet(names, imgs, size, cols, path):
    rows = math.ceil(len(names)/cols); o = np.zeros((rows*size, cols*size, 4), np.uint8)
    for k, im in enumerate(imgs): o[k//cols*size:k//cols*size+size, k % cols*size:k % cols*size+size] = im
    Image.fromarray(o, "RGBA").save(os.path.join(ROOT, path), optimize=True)
names = sorted(used)+sorted(set(iid)-used); sheet(names, [tiles[n] for n in names], 16, 64, "assets/textures/atlas.png"); sheet(ic_names, ic_imgs, 32, 48, "assets/textures/icons.png")
Image.fromarray(pattern_sheet(), "RGBA").save(os.path.join(ROOT, "assets/textures/skins.png"))
for b in blocks:
    if b.get("tex") == b["id"]: del b["tex"]
dump("blocks", blocks); dump("items", items); dump("recipes", recipes); dump("tags", tags); dump("loot", loot); dump("entities", list(ents.values())); dump("worldgen", worldgen); dump("machines", machines); dump("biomes", biomes); dump("effects", effects); dump("engravings", engravings); dump("structures", structures)
dump("atlas", dict(tile=16, columns=64, names=names, anims=anims)); dump("icons", dict(columns=48, size=32, names=ic_names)); dump("skins", dict(patterns=PATTERNS)); dump("armor_sets", SETE)
os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
with open(os.path.join(ROOT, "docs/content_registry.csv"), "w", newline="") as f:
    w = csv.writer(f); w.writerow(["type", "id", "name_ko", "category", "states"])
    for b in blocks: w.writerow(["block", b["id"], b["name"], b.get("category", "자연"), nstates(b)])
    for i in items: w.writerow(["item", i["id"], i["name"], i.get("category", "재료"), ""])
    for e in ents.values(): w.writerow(["entity", e["id"], e["name"], e["kind"], ""])
    for b in biomes: w.writerow(["biome", b["id"], b["name"], b["kind"], ""])
    for s in structures: w.writerow(["structure", s["id"], s["name"], s["group"], ""])
if "--sounds" in sys.argv: from tools.content import sounds
