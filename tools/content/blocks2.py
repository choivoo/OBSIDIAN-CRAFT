"""Expansion blocks: materials, shapes, furniture, nature, functional blocks - and their recipes."""
import zlib
import numpy as np
from . import base
from .base import tiles, blocks, items, rng, hexc, blank, noise, leaves, log_side, log_top, planks, plant, S, WOOL, W, st, wd, di
from .art import *

rec = []; tags = {}; loot = {}
_ids = {}
def B(id, name, tex=None, **k):
    assert id not in _ids and all(b["id"] != id for b in blocks), "duplicate id "+id
    _ids[id] = 1
    base.B(id, name, tex, **k)
def patch(id, **k):
    b = next(b for b in blocks if b["id"] == id); b.update(k); return b
def drop_key(id, *keys):
    b = next(b for b in blocks if b["id"] == id)
    for k in keys: b.pop(k, None)
_rn = {}
def R(out, n, ing, station="workbench", **k):
    """Shapeless / counted recipe."""
    _rn[out] = _rn.get(out, 0)+1
    rec.append(dict(id=out if _rn[out] == 1 else "%s_%d" % (out, _rn[out]), out=out, count=n, **{"in": ing}, station=station, **k))
def RP(out, n, rows, key, station="workbench", **k):
    """Shaped recipe; ingredient counts are derived from the pattern."""
    ing = {}
    for c in "".join(rows):
        if c != " ": ing[key[c]] = ing.get(key[c], 0)+1
    R(out, n, ing, station, pattern=rows, key={c: v for c, v in key.items() if any(c in r for r in rows)}, **k)

bc = dict(category="건축"); fn = dict(category="기능"); na = dict(category="자연"); dc = dict(category="장식")
def shapes(id, name, tex, props, src, which="ssw", cut=None):
    """Stairs / slab / wall family for a full block."""
    p = {k: v for k, v in props.items() if k not in ("light", "drop", "orient")}; p["category"] = "건축"
    B(id+"_stairs", name+" 계단", tex, shape="stairs", **p); RP(id+"_stairs", 4, ["X  ", "XX ", "XXX"], {"X": src})
    if id+"_slab" not in {b["id"] for b in blocks}: B(id+"_slab", name+" 반 블록", tex, shape="slab", **p); RP(id+"_slab", 6, ["XXX"], {"X": src})
    if "w" in which: B(id+"_wall", name+" 담장", tex, shape="wall", **p); RP(id+"_wall", 6, ["XXX", "XXX"], {"X": src})
    if cut:
        R(id+"_stairs", 1, {src: 1}, cut); R(id+"_slab", 2, {src: 1}, cut)
        if "w" in which: R(id+"_wall", 1, {src: 1}, cut)

# ============================================================== woods
WOODS = dict(oak=("참나무",), birch=("자작나무",), pine=("소나무",),
 maple=("단풍나무", ["5b3d2a", "6b4a34", "7a563d", "8a6448"], ["a8623a", "b97045", "c98052"], ["b5391f", "cf5324", "e2702c", "f09238"]),
 cherry=("벚나무", ["3e2a2c", "4b3436", "5a4042", "684c4d"], ["cf8f8a", "dda09a", "ebb4ac"], ["e58fb4", "f0a5c4", "f7bdd4", "fdd6e4"]),
 mahogany=("마호가니", ["4a3a24", "57462c", "655335", "74613f"], ["8a3f2a", "9a4a32", "ab573c"], ["1f6a28", "2a7d30", "36903a", "48a348"]),
 acacia=("아카시아", ["6b6358", "7a7164", "898071", "988f7f"], ["b8602c", "c86e36", "d87e44"], ["6e8a2c", "7f9b36", "90ac42", "a2bd52"]),
 mangrove=("맹그로브", ["4e2f28", "5d3a31", "6c463b", "7b5347"], ["7a2f2c", "8a3a36", "9b4641"], ["2f6e3a", "3a7f45", "479152", "58a462"]),
 palm=("야자나무", ["7d6240", "8f724c", "a18259", "b29368"], ["c9a468", "d6b478", "e2c48a"], ["4f9a3c", "5fab48", "70bc56", "84cc68"]),
 willow=("버드나무", ["4b4a3a", "595846", "686752", "77765f"], ["7f8a56", "8f9a64", "9faa74"], ["6b8f3e", "7ba04a", "8bb058", "9dc06a"]),
 ebony=("흑단", ["1e1a1c", "292427", "342e31", "3f383c"], ["332a2e", "3f3439", "4c4046"], ["1d4a30", "265a3b", "306a47", "3c7b54"]),
 ghostwood=("유령나무", ["b8bcc4", "c6cad1", "d4d8de", "e2e6ea"], ["d8dade", "e4e6ea", "f0f2f4"], ["9fb4b8", "b0c4c8", "c2d4d6", "d6e4e6"]),
 emberwood=("잿불나무", ["2a1512", "3a1c16", "4b251b", "8a3518"], ["a83c1c", "bd4c22", "d2602c"], ["c8421a", "e2601f", "f0852c", "ffb04a"]))
for n, v in WOODS.items():
    if len(v) > 1:
        kn, bark, wood, leaf = v
        log_side(n+"_log", bark); log_top(n+"_log_top", bark[1], wood); planks(n+"_planks", [mul(wood[0], .72)]+wood); leaves(n+"_leaves", leaf, .2)
        glow = {"light": 6} if n == "emberwood" else {}
        plant("sapling_"+n, [(8, 6, bark[1])], [(8, 8, 3, leaf[1]), (6, 6, 1, leaf[3]), (10, 7, 1, leaf[2])])
        B(n+"_log", kn+" 통나무", (n+"_log_top", n+"_log", n+"_log_top"), hardness=2, fuel=15, orient="axis", **wd, **na)
        B(n+"_leaves", kn+" 잎", hardness=.2, opacity=1, cutout=True, sound="grass", drop="", loot="leaves_"+n, **glow, **na)
        B(n+"_planks", kn+" 판자", hardness=2, fuel=15, **wd, **bc)
        B(n+"_sapling", kn+" 묘목", "sapling_"+n, shape="cross", hardness=0, sound="grass", soil="ground", grows="tree_"+n, fuel=5, **na)
        loot["leaves_"+n] = [base.L(n+"_sapling", 1, 1, .08), base.L("stick", 1, 2, .08)]
    else: patch(n+"_log", orient="axis"); patch(n+"_slab", shape="slab"); drop_key(n+"_slab", "box")
    kn = v[0]; wood_set(n, None, v[2] if len(v) > 1 else {"oak": ["9b7644", "ad8650", "bd955c"], "birch": ["c6b27c", "d4c18b", "e0cf9b"], "pine": ["72502f", "825d38", "916a42"]}[n])
    P_, w1, w2 = n+"_planks", dict(hardness=2, fuel=15, **wd, **bc), dict(hardness=1.5, fuel=8, **wd)
    B(n+"_stripped_log", "껍질 벗긴 "+kn+" 통나무", (n+"_stripped_top", n+"_stripped", n+"_stripped_top"), orient="axis", **w1)
    B(n+"_wood", kn+" 원목", n+"_log", orient="axis", **w1); R(n+"_wood", 3, {n+"_log": 4}, "hand")
    B(n+"_panel", kn+" 장식 판자", **w1); RP(n+"_panel", 4, ["XX", "XX"], {"X": P_}); R(n+"_panel", 1, {P_: 1}, "sawmill")
    B(n+"_mosaic", kn+" 쪽매널", **w1); RP(n+"_mosaic", 2, ["X", "X"], {"X": n+"_slab"}); R(n+"_mosaic", 1, {P_: 1}, "sawmill")
    shapes(n, kn, P_, w1, P_, "ss", "sawmill"); shapes(n+"_mosaic", kn+" 쪽매널", n+"_mosaic", w1, n+"_mosaic", "ss", "sawmill")
    B(n+"_fence", kn+" 울타리", P_, shape="fence", **w1); RP(n+"_fence", 3, ["XSX", "XSX"], {"X": P_, "S": "stick"})
    B(n+"_gate", kn+" 울타리 문", P_, shape="gate", use="toggle", joins=True, **w1); RP(n+"_gate", 1, ["SXS", "SXS"], {"X": P_, "S": "stick"})
    B(n+"_door", kn+" 문", dict(side=n+"_door", upper=n+"_door_up"), shape="door", use="toggle", flat_icon=True, **w2, **fn); RP(n+"_door", 3, ["XX", "XX", "XX"], {"X": P_})
    B(n+"_trapdoor", kn+" 다락문", n+"_trapdoor", shape="trapdoor", use="toggle", climb_open=True, **w2, **fn); RP(n+"_trapdoor", 2, ["XXX", "XXX"], {"X": P_})
    B(n+"_button", kn+" 버튼", P_, shape="button", use="button", hold=1.5, **w2, **fn); R(n+"_button", 1, {P_: 1}, "hand")
    B(n+"_plate", kn+" 압력판", P_, shape="plate", plate="any", **w2, **fn); RP(n+"_plate", 1, ["XX"], {"X": P_})
    B(n+"_sign", kn+" 표지판", n+"_sign", shape="sign", use="sign", **w2, **fn); RP(n+"_sign", 3, ["XXX", "XXX", " S "], {"X": P_, "S": "stick"})
    B(n+"_ladder", kn+" 사다리", n+"_ladder", shape="panel", climb=True, flat_icon=True, **w2, **fn); RP(n+"_ladder", 3, ["S S", "SXS", "S S"], {"X": P_, "S": "stick"})
    B(n+"_crate", kn+" 나무 상자", n+"_crate", use="chest", slots=18, **w2, **fn); RP(n+"_crate", 1, ["XSX", "S S", "XSX"], {"X": P_, "S": "stick"})
    B(n+"_barrel", kn+" 통", (n+"_barrel_top", n+"_barrel", n+"_barrel_top"), use="chest", slots=27, orient="axis", **w2, **fn); RP(n+"_barrel", 1, ["XLX", "X X", "XLX"], {"X": P_, "L": n+"_slab"})
    B(n+"_shelf", kn+" 책장", (P_, n+"_shelf", P_), bookshelf=1, **w1); RP(n+"_shelf", 1, ["XXX", "BBB", "XXX"], {"X": P_, "B": "book"})
    B(n+"_drawer", kn+" 서랍장", dict(top=P_, side=n+"_panel", bottom=P_, front=n+"_drawer"), orient="facing", use="chest", slots=9, **w2, **fn); RP(n+"_drawer", 1, ["XXX", "X X", "XXX"], {"X": n+"_slab"})
    leg = lambda x, z, h: [x, 0, z, x+.125, h, z+.125]
    B(n+"_chair", kn+" 의자", P_, shape="box", orient="facing", use="sit", boxes=[leg(.125, .125, .5), leg(.75, .125, .5), leg(.125, .75, .5), leg(.75, .75, .5), [.125, .5, .125, .875, .625, .875], [.125, .625, .125, .875, 1.0, .25]], **w2, **dc); RP(n+"_chair", 2, ["X  ", "XXX", "S S"], {"X": P_, "S": "stick"})
    B(n+"_stool", kn+" 걸상", P_, shape="box", use="sit", boxes=[leg(.1875, .1875, .4375), leg(.6875, .1875, .4375), leg(.1875, .6875, .4375), leg(.6875, .6875, .4375), [.125, .4375, .125, .875, .5625, .875]], **w2, **dc); RP(n+"_stool", 2, ["XX", "SS"], {"X": P_, "S": "stick"})
    B(n+"_table", kn+" 탁자", P_, shape="box", boxes=[[.375, 0, .375, .625, .875, .625], [.25, 0, .25, .75, .125, .75], [0, .875, 0, 1, 1, 1]], **w2, **dc); RP(n+"_table", 1, ["XXX", " S ", " X "], {"X": n+"_slab", "S": P_})
    B(n+"_beam", kn+" 들보", n+"_stripped", shape="box", boxes=[[.3125, 0, .3125, .6875, 1, .6875]], **w2, **dc); RP(n+"_beam", 4, ["X", "X"], {"X": n+"_log"})
    R(P_, 4, {n+"_log": 1}, "hand"); R(P_, 4, {n+"_stripped_log": 1}, "hand"); R(P_, 6, {n+"_log": 1}, "sawmill")
tags["planks"] = [n+"_planks" for n in WOODS]; tags["logs"] = [n+"_log" for n in WOODS]+[n+"_stripped_log" for n in WOODS]+[n+"_wood" for n in WOODS]
tags["saplings"] = [n+"_sapling" for n in WOODS]; tags["leaves"] = [n+"_leaves" for n in WOODS]

# ============================================================== stones
noise("granite", ["94594a", "a4685a", "b47a6c", "8a7a78"], 9, .7); speckle("marble", "e6e4e0", ["d0ccc8", "f8f6f4"], 14, .15, 3); veins("marble", "e8e6e2", "b8b4b4", 3)
noise("basalt", ["2e3036", "383a41", "43464d", "4e5159"], 4, .25); tiles["basalt"][:, ::5, :3] = hexc("26282d")
noise("limestone", ["cfc9b0", "d8d2ba", "e1dcc6", "eae6d2"], 5, .35); strata("slate", ["3f4a58", "485463", "525f6f"]); strata("red_sandstone", ["a8542c", "b86236", "c67042", "b25a30"])
noise("tuff", ["54594f", "5f655a", "6b7166", "787e72"], 7, .6); veins("jade", "3f9a72", "8fdcb4", 3); speckle("moonstone", "8f9cc4", ["d8e2ff", "b4c0ea", "6f7ba8"], 30, .3, 4)
STONES = dict(stone=("석재", 1.5, 1), deepstone=("심층암", 2.6, 1), voidrock=("공허암", 4, 3), sandstone=("사암", .9, 1), obsidian=("흑요석", 15, 4), granite=("화강암", 1.6, 1), marble=("대리석", 1.6, 1), basalt=("현무암", 2.2, 1),
              limestone=("석회암", 1.2, 1), slate=("점판암", 1.6, 1), red_sandstone=("붉은 사암", .9, 1), tuff=("응회암", 1.4, 1), jade=("옥석", 2.5, 2), moonstone=("월석", 3, 2))
BR = {"stone": "stone_bricks", "deepstone": "deep_bricks", "obsidian": "obsidian_bricks"}
have = {b["id"] for b in blocks}
for n, (kn, hd, tier) in STONES.items():
    p = dict(hardness=hd, tool="pickaxe", tier=tier, sound="stone")
    if n == "moonstone": p["light"] = 4; p["dim"] = True
    if n not in have: B(n, kn, **p, **na)
    br = BR.get(n, n+"_bricks")
    polished("polished_"+n, n)
    if br not in tiles: brick(br, n, 8, 4 if n in ("marble", "sandstone", "red_sandstone", "jade") else 8)
    tile4(n+"_tiles", n); chiseled("chiseled_"+n, n); pillar(n+"_pillar", n); cracked("cracked_"+br, br)
    mb = "mossy_bricks" if n == "stone" else "mossy_"+br
    if mb not in tiles: mossy(mb, br)
    b_ = {**p, **bc}
    B("polished_"+n, "윤나는 "+kn, **b_); RP("polished_"+n, 4, ["XX", "XX"], {"X": n})
    if br not in have: B(br, kn+" 벽돌", **b_)
    if n not in ("stone", "deepstone", "obsidian"): RP(br, 4, ["XX", "XX"], {"X": "polished_"+n})
    else: RP(br, 4, ["XX", "XX"], {"X": "polished_"+n})
    B(n+"_tiles", kn+" 타일", **b_); RP(n+"_tiles", 4, ["XX", "XX"], {"X": br})
    B("chiseled_"+n, "조각된 "+kn, **b_); RP("chiseled_"+n, 1, ["X", "X"], {"X": ("stone_slab" if n == "stone" else br+"_slab")})
    B(n+"_pillar", kn+" 기둥", (n+"_pillar_top", n+"_pillar", n+"_pillar_top"), orient="axis", **b_); RP(n+"_pillar", 2, ["X", "X"], {"X": "polished_"+n})
    B("cracked_"+br, "금 간 "+kn+" 벽돌", **b_); R("cracked_"+br, 1, {br: 1}, "furnace", time=8, xp=.1)
    if mb not in have: B(mb, "이끼 낀 "+kn+" 벽돌", **b_)
    R(mb, 1, {br: 1, "moss": 1}, "hand")
    if n == "stone":      # stone_slab already means "stone brick slab" in version 1
        patch("stone_slab", shape="slab", name="석재 벽돌 반 블록"); drop_key("stone_slab", "box")
        B("rock_slab", "석재 반 블록", "stone", shape="slab", **b_); RP("rock_slab", 6, ["XXX"], {"X": "stone"}); shapes_src = [("stone", kn, "stone"), ("polished_stone", "윤나는 석재", "polished_stone"), ("stone_bricks", "석재 벽돌", "stone_bricks"), ("stone_tiles", "석재 타일", "stone_tiles")]
        RP("stone_slab", 6, ["XXX"], {"X": "stone_bricks"})
    else: shapes_src = [(n, kn, n), ("polished_"+n, "윤나는 "+kn, "polished_"+n), (br, kn+" 벽돌", br), (n+"_tiles", kn+" 타일", n+"_tiles")]
    for i, k_, t in shapes_src:
        if i == "stone_bricks":
            for sx, kx, pt_, ct in (("_stairs", "계단", ["X  ", "XX ", "XXX"], 4), ("_wall", "담장", ["XXX", "XXX"], 6)): B(i+sx, k_+" "+kx, t, shape=sx[1:], **b_); RP(i+sx, ct, pt_, {"X": i}); R(i+sx, 1, {i: 1}, "stonecutter")
        else: shapes(i, k_, t, b_, i, "ssw", "stonecutter")
    for o in ("polished_"+n, br, n+"_tiles", "chiseled_"+n, n+"_pillar"): R(o, 1, {n: 1}, "stonecutter")
patch("cobble_slab", shape="slab"); drop_key("cobble_slab", "box"); RP("cobble_slab", 6, ["XXX"], {"X": "cobble"})
cb = dict(hardness=2, **st, **bc)
shapes("cobble", "조약돌", "cobble", cb, "cobble", "ssw", "stonecutter")
mossy("mossy_cobble", "cobble"); B("mossy_cobble", "이끼 낀 조약돌", **cb); R("mossy_cobble", 1, {"cobble": 1, "moss": 1}, "hand"); shapes("mossy_cobble", "이끼 낀 조약돌", "mossy_cobble", cb, "mossy_cobble")
shapes("bricks", "벽돌", "bricks", cb, "bricks", "ssw", "stonecutter")
noise("mud_dry", ["8f7355", "9c7f60", "a98b6b"], 5, .4); brick("mud_bricks", "mud_dry", 8, 4); B("mud_bricks", "흙벽돌", hardness=1.4, **st, **bc); RP("mud_bricks", 4, ["XWX", "WXW"], {"X": "mud", "W": "wheat"}); shapes("mud_bricks", "흙벽돌", "mud_bricks", cb, "mud_bricks")
tags["stone"] = ["cobble", "deepstone", "basalt", "tuff"]; tags["rock"] = list(STONES)

# ============================================================== colours
COL = {**{k: (v[0], v[1]) for k, v in WOOL.items()}, "brown": ("갈색", "7a4f2c"), "gray": ("회색", "565b61"), "silver_gray": ("연회색", "9da3a6"), "lime": ("연두", "7fc22b"), "sky": ("하늘", "54b4e0"), "magenta": ("자홍", "c04fb8")}
KC = {"white": "하얀색", "red": "빨간색", "orange": "주황색", "yellow": "노란색", "green": "초록색", "blue": "파란색", "purple": "보라색", "black": "검은색", "pink": "분홍색", "cyan": "청록색", "brown": "갈색", "gray": "회색", "silver_gray": "연회색", "lime": "연두색", "sky": "하늘색", "magenta": "자홍색"}
GLZ = [lambda x, y: (x+y) % 8 < 2, lambda x, y: (x-7.5)**2+(y-7.5)**2 < 20 and (x-7.5)**2+(y-7.5)**2 > 8, lambda x, y: x % 8 == y % 8 or x % 8 == 7-y % 8, lambda x, y: (x//4+y//4) % 2 == 0 and x % 4 not in (0, 3), lambda x, y: abs(x-7.5)+abs(y-7.5) < 5, lambda x, y: max(abs(x-7.5), abs(y-7.5)) in (2.5, 5.5)]
for i, (c, (_, h)) in enumerate(COL.items()):
    kn = KC[c]; dye = "dye_"+c
    if "wool_"+c not in tiles:
        noise("wool_"+c, pal(h, 4, .85, 1.08), 8, .5); B("wool_"+c, kn+" 양털", hardness=.6, sound="wool", tool="shears", **bc)
    else: patch("wool_"+c, name=kn+" 양털")
    R("wool_"+c, 8, {"#wool": 8, dye: 1}, "hand"); R("wool_"+c, 2, {"string": 4, dye: 1}, "loom")
    w_ = dict(hardness=.4, sound="wool"); s_ = dict(hardness=1.6, **st)
    B("carpet_"+c, kn+" 양탄자", "wool_"+c, shape="flat", soil="any", **w_, **dc); RP("carpet_"+c, 3, ["XX"], {"X": "wool_"+c}); R("carpet_"+c, 4, {"wool_"+c: 1}, "loom")
    noise("concrete_"+c, pal(mix(h, "808080", .08), 3, .97, 1.03), 3, .1); B("concrete_"+c, kn+" 콘크리트", **s_, **bc); R("concrete_"+c, 8, {"sand": 4, "gravel": 4, dye: 1}); shapes("concrete_"+c, kn+" 콘크리트", "concrete_"+c, s_, "concrete_"+c, "ssw", "stonecutter")
    tc = mix(h, "a05a3c", .5); noise("terracotta_"+c, pal(tc, 4, .93, 1.06), 4, .3); B("terracotta_"+c, kn+" 테라코타", **s_, **bc); R("terracotta_"+c, 8, {"terracotta": 8, dye: 1})
    noise("glazed_"+c, pal(h, 3, .95, 1.05), 3, .1); g = tiles["glazed_"+c]; f1, f2 = GLZ[i % 6], GLZ[(i//3+2) % 6]; o1, o2 = mix(h, "ffffff", .55), mul(h, .55)
    for y in range(S):
        for x in range(S):
            if f2(x, y): px(g, y, x, o2)
            if f1(x, y): px(g, y, x, o1)
    frame(g, mul(h, .7)); B("glazed_"+c, kn+" 유약 타일", **s_, **bc); R("glazed_"+c, 1, {"terracotta_"+c: 1}, "kiln", time=6, xp=.2)
    gl = blank(); gl[...] = [*hexc(h), 120]; gl[[0, -1], :] = [*hexc(mix(h, "ffffff", .25)), 210]; gl[:, [0, -1]] = [*hexc(mix(h, "ffffff", .25)), 210]
    for q in range(4): gl[3+q, 6-q, 3] = 190; gl[9+q, 12-q, 3] = 170
    put("glass_"+c, gl); g_ = dict(hardness=.3, translucent=True, opacity=0, sound="glass", drop="", **bc)
    B("glass_"+c, kn+" 색유리", **g_); R("glass_"+c, 8, {"glass": 8, dye: 1}); B("pane_"+c, kn+" 색유리판", "glass_"+c, shape="pane", **{**g_, "drop": "pane_"+c}); RP("pane_"+c, 16, ["XXX", "XXX"], {"X": "glass_"+c})
    if c != "red":
        bt = noise("bed_top_"+c, pal(h, 3, .9, 1.06), 4, .3); bt[:5] = [240, 240, 235, 255]; bt[4] = [200, 200, 200, 255]; bs = cp("oak_planks"); bs[:11] = bt[5:16]; put("bed_side_"+c, bs)
        B("bed_"+c, kn+" 침대", ("bed_top_"+c, "bed_side_"+c, "oak_planks"), shape="box", box=[0, 0, 0, 1, .5625, 1], hardness=.4, use="bed", sound="wood", **fn); RP("bed_"+c, 1, ["XXX", "PPP"], {"X": "wool_"+c, "P": "#planks"})
    lp = noise("lamp_"+c, pal(mix(h, "3a3a3a", .55), 3), 3, .1); frame(lp, "2a2a30"); lo = noise("lamp_on_"+c, pal(mix(h, "ffffff", .45), 3, .95, 1.1), 3, .1); frame(lo, "3a3a44"); rect(lo, 5, 5, 11, 11, mix(h, "ffffff", .75))
    B("lamp_"+c, kn+" 마력등", "lamp_"+c, hardness=.8, sound="glass", signal="consumer", use="lamp", lit=dict(tex="lamp_on_"+c, light=15), **fn); RP("lamp_"+c, 2, [" E ", "EGE", " E "], {"E": "ember_dust", "G": "glass_"+c})
    cd = blank(); rect(cd, 8, 6, 16, 10, h); rect(cd, 8, 6, 16, 7, mix(h, "ffffff", .3)); rect(cd, 7, 7, 8, 9, "3a2817"); cl = cd.copy(); rect(cl, 4, 7, 7, 9, "ffd860"); px(cl, 5, 7, "fff6c0"); put("candle_"+c, cd); put("candle_lit_"+c, cl)
    B("candle_"+c, kn+" 양초", "candle_"+c, shape="cross", sway=False, soil="any", hardness=0, sound="wool", use="lamp", lit=dict(tex="candle_lit_"+c, light=9), **dc); R("candle_"+c, 2, {"beeswax": 1, "string": 1, dye: 1}, "hand")
    B("sofa_"+c, kn+" 소파", "wool_"+c, shape="box", orient="facing", use="sit", boxes=[[0, .125, 0, 1, .5, 1], [0, .5, 0, 1, 1, .25], [0, .5, .25, .125, .75, 1], [.875, .5, .25, 1, .75, 1]], hardness=.8, sound="wool", **dc); RP("sofa_"+c, 1, ["X  ", "XXX", "PPP"], {"X": "wool_"+c, "P": "#planks"})
    B("cushion_"+c, kn+" 방석", "wool_"+c, shape="box", use="sit", solid=False, boxes=[[.125, 0, .125, .875, .1875, .875]], hardness=.2, sound="wool", soil="any", **dc); R("cushion_"+c, 2, {"wool_"+c: 1, "feather": 1}, "loom")
    rt = noise("roof_"+c, pal(mix(h, "5a4a44", .25), 4, .85, 1.1), 5, .3); d_ = mul(mix(h, "5a4a44", .25), .6)
    for y in range(S):
        for x in range(S):
            if (y % 5 == 4) or ((x+(y//5 % 2)*3) % 6 == 5 and y % 5 > 1): px(rt, y, x, d_)
    B("roof_"+c, kn+" 기와", **s_, **bc); R("roof_"+c, 4, {"clay": 4, dye: 1}, "kiln", time=8, xp=.2); shapes("roof_"+c, kn+" 기와", "roof_"+c, s_, "roof_"+c, "ss", "stonecutter")
    pp = cp("birch_planks"); f = pp[..., :3].astype(float).mean(2, keepdims=True)/200; pp[..., :3] = np.clip(hexc(h)*f+10, 0, 255); put("painted_"+c, pp)
    B("painted_"+c, kn+" 칠한 판자", hardness=2, fuel=10, **wd, **bc); R("painted_"+c, 8, {"#planks": 8, dye: 1}); shapes("painted_"+c, kn+" 칠한 판자", "painted_"+c, dict(hardness=2, **wd), "painted_"+c, "ss", "sawmill")
    bn = blank(); rect(bn, 0, 1, 14, 15, h); rect(bn, 0, 1, 1, 15, "6a4d31"); gq = GLYPHS[i % 4]
    for y in range(8):
        for x in range(8):
            if gq[y][x] == "X": px(bn, 3+y, 4+x, mix(h, "ffffff", .6) if c not in ("white", "silver_gray") else "5a4a8a")
    for x in range(1, 15, 2): px(bn, 14, x, h)
    put("banner_"+c, bn); B("banner_"+c, kn+" 깃발", "banner_"+c, shape="panel", flat_icon=True, hardness=.4, sound="wool", **dc); RP("banner_"+c, 1, ["XX", "XX", "S "], {"X": "wool_"+c, "S": "stick"})
patch("bed", name="빨간색 침대"); RP("bed", 1, ["XXX", "PPP"], {"X": "#wool", "P": "#planks"})
noise("terracotta", pal("a8624a", 4, .93, 1.06), 4, .3); B("terracotta", "테라코타", hardness=1.6, **st, **bc); R("terracotta", 1, {"clay": 1}, "kiln", time=6, xp=.2); shapes("terracotta", "테라코타", "terracotta", dict(hardness=1.6, **st), "terracotta", "ssw", "stonecutter")
tags["wool"] = ["wool_"+c for c in COL]; tags["beds"] = ["bed"]+["bed_"+c for c in COL if c != "red"]
patch("glass", ctm=True)
B("glass_pane", "유리판", "glass", shape="pane", hardness=.3, sound="glass", **bc); RP("glass_pane", 16, ["XXX", "XXX"], {"X": "glass"})
fg = cp("glass"); frame(fg, "4a4e56"); fg[[1, 14], 1:15] = [90, 95, 104, 255]; fg[1:15, [1, 14]] = [90, 95, 104, 255]; put("framed_glass", fg); B("framed_glass", "강화 유리", hardness=2, translucent=True, opacity=0, sound="glass", **bc); RP("framed_glass", 4, ["PXP", "X X", "PXP"], {"P": "iron_plate", "X": "glass"})
fr = cp("glass"); fr[..., 3] = 200; fr[..., :3] = np.clip(noise("frosted_glass", ["d4e4ec", "e0eef4", "ecf6fa"], 6, .6)[..., :3], 0, 255); put("frosted_glass", fr); B("frosted_glass", "서리 유리", hardness=.3, translucent=True, opacity=1, sound="glass", **bc); R("frosted_glass", 4, {"glass": 4, "snowball": 1}, "hand")

# ============================================================== metals & gems
METAL = dict(copper=("구리", "c87848", 2), tin=("주석", "c4ccd0", 1), bronze=("청동", "b8843c", 2), iron=("철", "d4d9de", 2), silver=("은", "dfe8f0", 2), gold=("금", "f3c53c", 2), steel=("강철", "8a94a2", 3), mythril=("미스릴", "7fd8c8", 3), obsidium=("흑요강", "6a4ab0", 4))
ORES = dict(copper=("raw_copper", 1, 1), tin=("raw_tin", 1, 1), silver=("raw_silver", 2, 2), mythril=("raw_mythril", 4, 6))
for i, (n, (kn, h, tier)) in enumerate(METAL.items()):
    m_ = dict(hardness=4, tool="pickaxe", tier=min(tier, 3), sound="metal"); ing = n+"_ingot"; pl = n+"_plate"
    if n in ORES:
        d, t, x = ORES[n]; cs = [mul(h, .62), h, mix(h, "ffffff", .4)]; ore2(n+"_ore", "stone", cs, i); ore2("deep_"+n+"_ore", "deepstone", cs, i)
        B(n+"_ore", kn+" 광석", hardness=3, tool="pickaxe", tier=t, sound="stone", drop=d, xp=x, **na); B("deep_"+n+"_ore", "심층 "+kn+" 광석", hardness=4, tool="pickaxe", tier=t, sound="stone", drop=d, xp=x, **na)
    if n+"_block" not in tiles:
        base.metal(n+"_block", pal(h, 3, .92, 1.08)); B(n+"_block", kn+" 블록", **m_, **bc)
    RP(n+"_block", 1, ["XXX"]*3, {"X": ing}); R(ing, 9, {n+"_block": 1}, "hand")
    plate(n+"_sheet", h); B(n+"_sheet", kn+" 강판", **m_, **bc); RP(n+"_sheet", 2, ["XX", "XX"], {"X": pl})
    cutplate(n+"_cut", h); B(n+"_cut", kn+" 절단판", **m_, **bc); RP(n+"_cut", 4, ["XX", "XX"], {"X": n+"_sheet"}); shapes(n+"_cut", kn+" 절단판", n+"_cut", m_, n+"_cut", "ss", "stonecutter")
    grate(n+"_grate", h); B(n+"_grate", kn+" 격자판", cutout=True, solid=True, **m_, **bc); RP(n+"_grate", 4, ["X X", " X ", "X X"], {"X": pl})
    bars(n+"_bars", h); B(n+"_bars", kn+" 창살", shape="pane", flat_icon=True, **m_, **bc); RP(n+"_bars", 16, ["XXX", "XXX"], {"X": ing})
    chain(n+"_chain", h); B(n+"_chain", kn+" 사슬", shape="cross", sway=False, climb=True, **m_, **dc); RP(n+"_chain", 3, ["N", "X", "N"], {"X": ing, "N": n+"_nugget"})
    gc = ["ffd27a", "ffe9b0", "ffc05a", "ffe28a", "cfe8ff", "ffd050", "ff9a50", "9affe8", "c89aff"][i]; lantern(n+"_lantern", mul(h, .8), gc)
    B(n+"_lantern", kn+" 등불", shape="box", box=[.25, 0, .25, .75, .625, .75], hardness=1, light=15, sound="glass", **dc); RP(n+"_lantern", 1, ["NNN", "NTN", "NNN"], {"N": n+"_nugget", "T": "torch"})
    metal_door(n, h); B(n+"_door", kn+" 문", dict(side=n+"_door", upper=n+"_door_up"), shape="door", signal="consumer", **({} if tier > 1 else {"use": "toggle"}), flat_icon=True, desc="신호로 여닫는 보안 문" if tier > 1 else "", **m_, **fn); RP(n+"_door", 3, ["XX", "XX", "XX"], {"X": ing})
    td = cp(n+"_sheet"); td[3:13:3, 3:13, :3] = hexc(mul(h, .55)); put(n+"_trapdoor", td); B(n+"_trapdoor", kn+" 다락문", shape="trapdoor", signal="consumer", use="toggle", climb_open=True, **m_, **fn); RP(n+"_trapdoor", 2, ["XXX", "XXX"], {"X": pl})
    B(n+"_beam", kn+" 들보", n+"_sheet", shape="box", boxes=[[.25, 0, .25, .75, .125, .75], [.375, .125, .375, .625, .875, .625], [.25, .875, .25, .75, 1, .75]], **m_, **dc); RP(n+"_beam", 3, ["X", "X", "X"], {"X": pl})
GEM = dict(ruby=("루비", "d8283c"), sapphire=("사파이어", "2c5ce0"), topaz=("황옥", "f0a828"), emerald=("에메랄드", "2cc068"), amethyst=("자수정", "a050d8"))
for i, (n, (kn, h)) in enumerate(GEM.items()):
    cs = [mul(h, .6), h, mix(h, "ffffff", .55)]; ore2(n+"_ore", "stone", cs, i+1); ore2("deep_"+n+"_ore", "deepstone", cs, i+1); o_ = dict(tool="pickaxe", tier=3, sound="stone", drop=n, xp=5)
    B(n+"_ore", kn+" 광석", hardness=3, **o_, **na); B("deep_"+n+"_ore", "심층 "+kn+" 광석", hardness=4, **o_, **na)
    gemblock(n+"_block", h); B(n+"_block", kn+" 블록", hardness=4, **st, **bc); RP(n+"_block", 1, ["XXX"]*3, {"X": n}); R(n, 9, {n+"_block": 1}, "hand")
    cluster(n+"_cluster", h); B(n+"_cluster", kn+" 군집", shape="cross", sway=False, soil="any", light=7, hardness=1, tool="pickaxe", tier=1, sound="glass", drop=n, xp=2, shearable=True, loot=n+"_cluster", **na); loot[n+"_cluster"] = [base.L(n, 0, 2)]
    la = cp(n+"_block"); frame(la, "3a3d49", "6a6e7c"); put(n+"_lamp", la); B(n+"_lamp", kn+" 보석등", hardness=1, light=14, sound="glass", **dc); RP(n+"_lamp", 1, ["NXN", "XTX", "NXN"], {"N": "iron_nugget", "X": n, "T": "torch"})
patch("iron_block", sound="metal"); patch("gold_block", sound="metal")
tags["gems"] = list(GEM)+["crystal"]; tags["ingots"] = [n+"_ingot" for n in METAL]

# ============================================================== nature: ground
noise("red_sand", ["b5602c", "c06c36", "cb7942", "d6874e"], 5, .5); noise("podzol_top", ["5a3a1e", "6b4726", "7d552e", "8f6238"], 7, .7); noise("mycel_top", ["6f6478", "7d7088", "8c7f97", "9b8ea6"], 8, .7)
noise("ash", ["4c4a4c", "575557", "636163", "706e70"], 6, .5); noise("frozen_dirt", ["6a6a72", "777880", "858790", "94969f"], 6, .5); noise("peat", ["2a1f16", "34271c", "3f3023", "4a392a"], 6, .5); noise("coarse_dirt", ["6b4f34", "7b5d40", "8f7354", "a08a6c"], 9, .7)
noise("salt", ["dcdad6", "e6e4e0", "f0eeec", "faf8f8"], 4, .3); noise("packed_ice", ["7fa8e0", "8bb4e8", "98c0ee"], 4, .2); noise("blue_ice", ["4f86dc", "5c94e6", "6ca4ee", "80b6f6"], 3, .2); noise("pumice", ["a8a29a", "b6b0a8", "c4bfb6", "8f8a82"], 9, .7)
noise("magma", ["2a1410", "3a1a12", "4a2216", "3a1a12"], 5, .3); m = smooth(rng("mg"), 4)
for y, x in np.argwhere(np.abs(m-.5) < .06): px(tiles["magma"], y, x, "f8751c" if (x+y) % 3 else "ffc046")
noise("lush_moss", ["2f7a3a", "3a8c46", "479e53", "57b062"], 7, .6); noise("spore_soil", ["2c4a5a", "355a6a", "3f6a7c", "50808f"], 7, .6); noise("crystal_soil", ["6a5a9a", "7a6aac", "8c7cc0", "a898d8"], 6, .5); noise("sulfur", ["b8a820", "c8b82c", "d8ca3c", "e8dc58"], 7, .5); noise("quicksand", ["b8a468", "c0ac70", "c8b478"], 4, .2); noise("honey_block", ["d88a18", "e69a24", "f2ac38"], 3, .2); noise("slime_block", ["5aa04a", "68b058", "78c068"], 3, .2)
tiles["slime_block"][..., 3] = 190; tiles["honey_block"][..., 3] = 215
def sided(n, top):
    im = cp("dirt"); r = rng(n+"sd")
    for x in range(S): h = 3+int(r.integers(0, 3)); im[:h, x] = tiles[top][:h, x]
    put(n+"_side", im)
for n, kn in (("podzol", "부엽토"), ("mycel", "균사토")): sided(n, n+"_top"); B(n, kn, (n+"_top", n+"_side", "dirt"), hardness=.6, drop="dirt", shearable=True, tool="shovel", sound="grass", **na)
for n, kn, k in (("red_sand", "붉은 모래", dict(gravity=True, tool="shovel", sound="sand")), ("ash", "화산재", dict(gravity=True, tool="shovel", sound="sand")), ("frozen_dirt", "얼어붙은 흙", dict(tool="pickaxe", sound="stone")), ("peat", "이탄", dict(tool="shovel", sound="dirt", fuel=60)), ("coarse_dirt", "거친 흙", dict(tool="shovel", sound="dirt")), ("salt", "소금 블록", dict(tool="pickaxe", sound="stone", drop="", loot="salt")),
                 ("packed_ice", "단단한 얼음", dict(tool="pickaxe", sound="glass", slippery=True)), ("blue_ice", "푸른 얼음", dict(tool="pickaxe", sound="glass", slippery=True)), ("pumice", "부석", dict(tool="pickaxe", tier=1, sound="stone")), ("magma", "마그마 블록", dict(tool="pickaxe", tier=1, sound="stone", light=5, contact_damage=1, contact="floor")),
                 ("lush_moss", "무성한 이끼", dict(tool="hoe", sound="grass")), ("spore_soil", "포자 흙", dict(tool="shovel", sound="dirt", light=3, dim=True)), ("crystal_soil", "수정 흙", dict(tool="shovel", sound="glass")), ("sulfur", "유황", dict(tool="pickaxe", tier=1, sound="stone", drop="", loot="sulfur")),
                 ("quicksand", "유사", dict(tool="shovel", sound="sand", solid=False, slow=.25, opacity=15)), ("honey_block", "꿀 블록", dict(sound="wool", translucent=True, slow=.4, step_slow=.4)), ("slime_block", "점액 블록", dict(sound="wool", translucent=True, bounce=.9))):
    B(n, kn, hardness=.6, **k, **na)
loot["salt"] = [base.L("salt_pile", 2, 4)]; loot["sulfur"] = [base.L("sulfur_dust", 2, 4)]
RP("slime_block", 1, ["XXX"]*3, {"X": "slime_gel"}); RP("honey_block", 1, ["XX", "XX"], {"X": "honey_bottle"}); RP("salt", 1, ["XX", "XX"], {"X": "salt_pile"}); RP("packed_ice", 1, ["XXX"]*3, {"X": "ice"}); RP("blue_ice", 1, ["XXX"]*3, {"X": "packed_ice"}); RP("snow_layer", 6, ["XXX"], {"X": "snow"}); R("coarse_dirt", 4, {"dirt": 2, "gravel": 2}, "hand"); R("magma", 1, {"obsidian": 1, "ember_dust": 4}, "hand")
RP("red_sandstone", 1, ["XX", "XX"], {"X": "red_sand"})
B("snow_layer", "쌓인 눈", "snow", shape="flat", height=.125, hardness=.1, tool="shovel", sound="snow", soil="any", replace=True, drop="snowball", **na); B("moss_carpet", "이끼 양탄자", "moss", shape="flat", hardness=.1, sound="grass", soil="any", **na); R("moss_carpet", 3, {"moss": 2}, "hand")
im = blank(); r = rng("petals")
for _ in range(26): px(im, int(r.integers(0, S)), int(r.integers(0, S)), ["f7bdd4", "f0a5c4", "fdd6e4"][int(r.integers(0, 3))])
put("petal_carpet", im); B("petal_carpet", "꽃잎 더미", shape="flat", hardness=0, sound="grass", soil="any", flat_icon=True, **na)
im = blank(); r = rng("litter")
for _ in range(34): px(im, int(r.integers(0, S)), int(r.integers(0, S)), ["b5391f", "e2702c", "f09238", "8a5a2c"][int(r.integers(0, 4))])
put("leaf_litter", im); B("leaf_litter", "낙엽 더미", shape="flat", hardness=0, sound="grass", soil="any", flat_icon=True, fuel=3, **na)

# ============================================================== nature: plants
pl = dict(shape="cross", hardness=0, sound="grass")
FL = [("lavender", "라벤더", "9a7ae0", "c8b4ff", 5, 11), ("tulip_red", "붉은 튤립", "d83040", "ffb0a0", 0, 9), ("tulip_yellow", "노란 튤립", "f0c020", "fff0a0", 0, 9), ("tulip_pink", "분홍 튤립", "f080a8", "ffe0ec", 0, 9), ("daisy", "데이지", "f4f4f0", "f0c030", 1, 7), ("orchid", "난초", "c060d0", "ffe070", 3, 9), ("lily", "백합", "fafaf4", "e8a030", 7, 10), ("sunflower", "해바라기", "f6c61c", "6b3f14", 5, 13), ("poppy", "양귀비", "e03c20", "20161a", 2, 8), ("cornflower", "수레국화", "3c62e0", "9ab4ff", 1, 8),
      ("marigold", "금잔화", "f08a14", "c05008", 5, 7), ("violet", "제비꽃", "6a3cc0", "f0d040", 2, 6), ("rose", "장미", "c01830", "7c0c1c", 0, 11), ("blue_rose", "푸른 장미", "2850c8", "142c80", 0, 11), ("bellflower", "초롱꽃", "8890f0", "ffffff", 2, 9), ("hibiscus", "무궁화", "f0a0c0", "a01840", 5, 9), ("chrysanthemum", "국화", "f8e060", "d09018", 6, 9), ("camellia", "동백꽃", "d02848", "ffd860", 6, 8), ("snowdrop", "설강화", "eef6ff", "a0d890", 2, 7), ("fire_lily", "불꽃나리", "f85a18", "ffe070", 7, 10),
      ("moonflower", "달맞이꽃", "c8d8ff", "fffbd0", 5, 9), ("ghost_orchid", "유령난초", "d8f0ee", "8fd0d0", 3, 10), ("spore_blossom", "포자꽃", "38c8c0", "c8fff0", 4, 8), ("desert_bloom", "사막꽃", "f06a7a", "fff0b0", 6, 5)]
DYE_FROM = {}
for i, (n, kn, h, c, f, ht) in enumerate(FL):
    flower(n, h, c, f, "4c8f3c" if n != "ghost_orchid" else "a8c0c0", ht); B(n, kn, soil="ground" if n != "desert_bloom" else "sand", flower=True, **({"light": 8} if n in ("moonflower", "spore_blossom", "fire_lily") else {}), **pl, **na)
tags["flowers"] = [f[0] for f in FL]+["flower_red", "flower_yellow", "flower_blue"]
SH = [("crimson_cap", "붉은갓버섯", "b02828", "f4e6da"), ("brown_cap", "갈색갓버섯", "8a6240", "c09a70"), ("golden_cap", "황금버섯", "e0a020", "fff0a0"), ("poison_cap", "독버섯", "7a3ca0", "b8f060"), ("ice_cap", "서리버섯", "a0d8f0", "ffffff"), ("ember_cap", "잿불버섯", "e05818", "ffd060"), ("truffle", "송로버섯", "3a2a20", "6a5040"), ("pine_shroom", "송이버섯", "c8a070", "8a6038")]
for i, (n, kn, h, c) in enumerate(SH): shroom(n, h, c, tall=[6, 5, 7, 6, 5, 6, 3, 6][i], w=[4, 3, 4, 3, 3, 4, 3, 4][i]); B(n, kn, soil="any", **({"light": 7} if n in ("ember_cap", "ice_cap") else {}), **pl, **na)
tags["mushrooms"] = ["mushroom", "glowshroom"]+[s[0] for s in SH]
for n, kn, c, k in (("fern", "고사리", "4c8f3c", dict(tint="grass")), ("dry_grass", "마른 풀", "c0a85a", {}), ("ember_grass", "잿불 풀", "c85a20", dict(light=4)), ("spore_grass", "포자풀", "38a0a0", dict(light=4)), ("ghost_grass", "유령풀", "b8ccd0", {}), ("red_fern", "붉은 고사리", "b04828", {}), ("crystal_grass", "수정풀", "a48ae0", dict(light=5)), ("heather", "히스", "a86aa0", {})):
    if n == "heather": blades(n, "5a7a3a", 1, 5, 10, c)
    elif "fern" in n:
        b = blank()
        for k_ in range(5):
            for y in range(4+k_ % 3*3): x = 8+(k_-2)*(y*.42); px(b, 15-y, int(x), mul(c, .8+y*.05)); px(b, 15-y, int(x)+(1 if k_ > 2 else -1), mul(c, 1.1)) if y % 2 else None
        put(n, b)
    else: blades(n, c)
    B(n, kn, drop="", soil="any", replace=True, shearable=True, loot="grass", **k, **pl, **na)
def panelplant(n, c, dens=.7, hang=False):
    b = blank(); r = rng(n)
    for x in range(S):
        h = int(r.integers(8, 17))
        for y in range(h):
            if r.random() < dens: px(b, y, x, mul(c, r.uniform(.72, 1.15)))
    put(n, b)
panelplant("vines", "3f8a35"); B("vines", "덩굴", shape="panel", solid=False, climb=True, flat_icon=True, hardness=.2, sound="grass", drop="", shearable=True, loot="none", tint="foliage", replace=True, **na)
panelplant("glow_vines", "e0b040", .45); B("glow_vines", "빛덩굴", shape="panel", solid=False, climb=True, flat_icon=True, hardness=.2, light=12, sound="grass", **na); loot["none"] = []
b = blank()
for y in range(S):
    for x in range(S):
        if (x-7.5)**2+(y-7.5)**2 < 50 and not (x > 7 and abs(y-7.5) < (x-7)*.35): px(b, y, x, ["3a8a3c", "459a46", "52aa52"][(x+y) % 3])
put("lily_pad", b); B("lily_pad", "연잎", shape="flat", solid=True, soil="water", flat_icon=True, hardness=0, sound="grass", **na)
blades("seagrass", "2f9a6a"); blades("kelp", "4a7a2a", 0, 14, 16); CORAL = dict(red=("붉은", "e04848"), blue=("푸른", "4070e0"), yellow=("노란", "f0d040"), pink=("분홍", "f080b0"), purple=("보라", "a050c8"), orange=("주황", "f08830"))
for n, kn in (("seagrass", "해초"), ("kelp", "다시마")): B(n, kn, soil="seabed", water=True, drop="kelp_leaf" if n == "kelp" else "", **pl, **na)
for n, (kn, h) in CORAL.items():
    speckle("coral_"+n, h, [mix(h, "ffffff", .5), mul(h, .6)], 34, .5, 7); B("coral_"+n, kn+" 산호 블록", hardness=1.2, tool="pickaxe", sound="stone", **na); b = blank(); r = rng("cf"+n)
    for k_ in range(6):
        x = 8.; 
        for y in range(int(r.integers(6, 14))): px(b, 15-y, int(x), mul(h, .8+.03*y)); px(b, 15-y, int(x)+1, h) if y % 3 == 0 else None; x += (k_-2.5)*.22+r.uniform(-.4, .4)
    put("coral_fan_"+n, b); B("coral_fan_"+n, kn+" 부채산호", soil="seabed", water=True, light=3 if n in ("blue", "purple") else 0, dim=True, **pl, **na)
speckle("sponge", "d8c848", ["8a7a20", "a89a30"], 40, .4); B("sponge", "해면", hardness=.6, sound="wool", tool="hoe", absorb=True, desc="놓으면 주변의 물을 빨아들인다", **na)
noise("bamboo_side", ["5f8f2c", "6f9f38", "80b046"], 4, .2); tiles["bamboo_side"][[3, 11], :, :3] = hexc("4a701f"); B("bamboo", "대나무", ("bamboo_side", "bamboo_side", "bamboo_side"), shape="box", box=[.375, 0, .375, .625, 1, .625], hardness=.6, tool="axe", sound="wood", soil="stack", fuel=5, **na)
R("stick", 2, {"bamboo": 2}, "hand"); planks("bamboo_planks", ["8a8a38", "b0a848", "c0b858", "d0c868"]); B("bamboo_planks", "대나무 판자", hardness=1.8, fuel=10, **wd, **bc); RP("bamboo_planks", 1, ["XX", "XX"], {"X": "bamboo"}); shapes("bamboo", "대나무", "bamboo_planks", dict(hardness=1.8, **wd), "bamboo_planks", "ss", "sawmill"); tags["planks"].append("bamboo_planks")
BUSH = [("strawberry", "딸기", "3f8a35", "e02838"), ("blueberry", "블루베리", "3a7a40", "3c54c8"), ("raspberry", "라즈베리", "4a8a3a", "d83878"), ("blackberry", "블랙베리", "3a6a34", "38204a"), ("gooseberry", "구스베리", "5a9a3a", "b8d850"), ("glowberry", "빛나는 열매", "4a7a4a", "f8c040"), ("frostberry", "서리 열매", "5a8a7a", "a8e0f8"), ("fireberry", "불꽃 열매", "6a4a2a", "f86020"), ("coffee", "커피나무", "2f6a2c", "c03828"), ("grape", "포도나무", "4a8238", "7a3a9a")]
for n, kn, lf, fr_ in BUSH:
    for s in range(3): bush("%s_bush_%d" % (n, s), lf, fr_ if s == 2 else None, .5+s*.15)
    B(n+"_bush", kn+(" 덤불" if "나무" not in kn else ""), n+"_bush", shape="cross", stages=3, regrow=1, use="pick", seed=n+"_bush", loot=n+"_bush", sway=True, hardness=.2, sound="grass", soil="ground", **({"light": 6} if n in ("glowberry", "fireberry") else {}), **na)
    fruit = {"coffee": "coffee_bean"}.get(n, n); loot[n+"_bush"] = [base.L(fruit, 2, 4)]

CROPS = [("carrot", "당근", "4f9a3c", "f0801c", 1), ("potato", "감자", "5a8f3a", "c8a058", 1), ("radish", "무", "5fa845", "f4f0f0", 1), ("beet", "비트", "7a3a3a", "a01c48", 1), ("onion", "양파", "6aa84a", "e0b070", 1), ("garlic", "마늘", "78a868", "f0ece0", 1), ("ginger", "생강", "6a9a3c", "c89a50", 1), ("rice", "벼", "7aa83c", "e8d078", 0), ("barley", "보리", "8aa848", "d0b050", 0), ("corn", "옥수수", "4f9a38", "f4cc30", 3), ("rye", "호밀", "7a9a50", "b89048", 0),
         ("tomato", "토마토", "3f8a3a", "e03020", 3), ("chili", "고추", "3a8a34", "d81818", 2), ("eggplant", "가지", "4a7a3a", "5a2878", 2), ("cucumber", "오이", "4a9a3a", "3a7a28", 3), ("bean", "콩", "5a9a40", "a8c850", 3), ("soybean", "대두", "6a9a3c", "e0c888", 2), ("cabbage", "양배추", "3f8a48", "a8d878", 4), ("napa", "배추", "4a9a40", "d8ecb0", 4), ("lettuce", "상추", "58a83c", "90d060", 4), ("spinach", "시금치", "2a7a30", "3a9a40", 4), ("cotton", "목화", "5a8a44", "f8f8f8", 2), ("peanut", "땅콩", "5a8f3a", "c89858", 1), ("tea", "찻잎", "2f7a38", "6ab050", 2), ("pepper_corn", "후추", "3a7a34", "302420", 3), ("sesame", "참깨", "7a9a4a", "e8dcb0", 0)]
ROOTSEED = {"carrot", "potato", "onion", "garlic", "ginger"}
for n, kn, lf, fr_, form in CROPS:
    crop(n+"_crop", lf, fr_, form); seed = n if n in ROOTSEED else n+"_seeds"
    B(n+"_crop", kn+" 작물", n+"_crop", shape="cross", stages=4, seed=seed, loot=n+"_crop", hidden=True, hardness=0, sound="grass", soil="farmland")
    loot[n+"_crop"] = [base.L(n, 1, 3)]+([base.L(seed, 1, 2)] if seed != n else [base.L(n, 0, 2)])
def gourd(n, c, stripe):
    noise(n+"_side", pal(c, 3, .92, 1.06), 4, .2); t = tiles[n+"_side"]
    for x in range(1, S, 5): t[:, x, :3] = hexc(mul(c, .72))
    if stripe:
        for y in range(S):
            for x in range(S):
                if (x+(y % 4 > 1)) % 5 in (2, 3): t[y, x, :3] = hexc(stripe)
    tp = noise(n+"_top", pal(c, 3, .95, 1.1), 4, .2); rect(tp, 6, 6, 10, 10, "6a7a2c")
gourd("pumpkin", "e07818", None); gourd("melon", "4a9a38", "2f6a24"); f = cp("pumpkin_side"); rect(f, 4, 3, 7, 6, "3a1a08"); rect(f, 4, 10, 7, 13, "3a1a08"); rect(f, 9, 4, 12, 12, "3a1a08"); rect(f, 9, 6, 10, 8, "e07818"); put("pumpkin_face", f); fl = f.copy(); m_ = (f[..., :3] == hexc("3a1a08").astype(np.uint8)).all(2); fl[m_] = [255, 214, 96, 255]; put("pumpkin_lit", fl)
B("pumpkin", "호박", ("pumpkin_top", "pumpkin_side", "pumpkin_top"), hardness=1, tool="axe", sound="wood", **na); B("carved_pumpkin", "조각 호박", dict(top="pumpkin_top", side="pumpkin_side", front="pumpkin_face"), orient="facing", hardness=1, tool="axe", sound="wood", **dc); B("jack_lantern", "호박등", dict(top="pumpkin_top", side="pumpkin_side", front="pumpkin_lit"), orient="facing", light=15, dim=True, hardness=1, tool="axe", sound="wood", **dc)
R("jack_lantern", 1, {"carved_pumpkin": 1, "torch": 1}, "hand"); R("carved_pumpkin", 1, {"pumpkin": 1}, "sawmill"); B("melon", "수박", ("melon_top", "melon_side", "melon_top"), hardness=1, tool="axe", sound="wood", drop="", loot="melon", **na); loot["melon"] = [base.L("melon_slice", 3, 7)]; RP("melon", 1, ["XXX"]*3, {"X": "melon_slice"})
for n, kn, lf in (("pumpkin", "호박", "e07818"), ("melon", "수박", "4a9a38")):
    crop(n+"_stem", "5a9a38", lf, 3); B(n+"_stem", kn+" 덩굴", n+"_stem", shape="cross", stages=4, seed=n+"_seeds", loot=n+"_stem", stem=n, hidden=True, hardness=0, sound="grass", soil="farmland"); loot[n+"_stem"] = [base.L(n+"_seeds", 1, 3)]
hb = noise("hay_side", ["b8942c", "c8a438", "d8b448", "e8c85c"], 8, .7); hb[[3, 4, 11, 12], :, :3] = hexc("a04030"); hb[4::7, :, :3] = hb[4::7, :, :3]*.8; ht_ = noise("hay_top", ["b8942c", "c8a438", "d8b448"], 9, .8); frame(ht_, "9a7a20")
B("hay_bale", "건초 더미", ("hay_top", "hay_side", "hay_top"), orient="axis", hardness=.5, sound="grass", tool="hoe", soft_fall=True, **bc); RP("hay_bale", 1, ["XXX"]*3, {"X": "wheat"}); R("wheat", 9, {"hay_bale": 1}, "hand")
hp = noise("hive_side", ["b8842c", "c89438", "d8a448"], 5, .4); hp[2::4, :, :3] = hexc("8a5c18"); rect(hp, 9, 6, 12, 10, "3a2408"); put("hive_side", hp)
for n, kn, h, l in (("giant_red_cap", "거대 붉은버섯 갓", "b02828", 0), ("giant_brown_cap", "거대 갈색버섯 갓", "8a6240", 0), ("giant_glow_cap", "거대 빛버섯 갓", "35b6b0", 11), ("giant_stem", "거대 버섯 자루", "e0d8c8", 0)):
    speckle(n, h, [mix(h, "ffffff", .7)] if n != "giant_stem" else [mul(h, .85)], 14, .2, 4); B(n, kn, hardness=.4, tool="axe", sound="wood", **({"light": l} if l else {}), **na)
R("crimson_cap", 2, {"giant_red_cap": 1}, "hand"); R("brown_cap", 2, {"giant_brown_cap": 1}, "hand"); R("glowshroom", 2, {"giant_glow_cap": 1}, "hand")
cw = blank()
for i in range(S): px(cw, i, i, "e8ecf0", 230); px(cw, i, 15-i, "e8ecf0", 230); px(cw, 7, i, "d0d6dc", 220); px(cw, i, 7, "d0d6dc", 220)
for r_ in (3, 6):
    for a in range(24): px(cw, int(7.5+r_*np.sin(a*.262)), int(7.5+r_*np.cos(a*.262)), "dfe4ea", 220)
put("cobweb", cw); B("cobweb", "거미줄", shape="cross", sway=False, hardness=2, tool="sword", slow=.2, drop="string", sound="wool", **na)
for n, kn, c in (("pebbles", "조약돌 더미", "8b8f97"), ("seashells", "조개 무더기", "f0d8c8"), ("bone_pile", "뼈 더미", "ebe7d8"), ("twigs", "잔가지", "8a6640")):
    b = blank(); r = rng(n)
    for _ in range(7):
        y, x = r.integers(2, 13, 2); rect(b, y, x, y+int(r.integers(1, 3)), x+int(r.integers(2, 4)), mul(c, r.uniform(.8, 1.1)))
    put(n, b); B(n, kn, shape="flat", hardness=0, sound="stone", soil="any", flat_icon=True, drop="", loot=n, **na)
loot.update(pebbles=[base.L("cobble", 0, 1), base.L("flint", 1, 1, .4)], seashells=[base.L("shell", 1, 2)], bone_pile=[base.L("bone", 1, 3)], twigs=[base.L("stick", 1, 3)])
tags["coal"] = ["coal", "charcoal"]
