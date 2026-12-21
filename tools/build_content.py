#!/usr/bin/env python3
"""Generates ALL original content of the core pack: data/*.json, texture atlas, icon, sounds.
Everything is synthesised by code - no third-party art is used. Usage: python3 tools/build_content.py"""
import json, os, math, zlib, wave
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
S = 16
tiles = {}

def rng(name): return np.random.default_rng(zlib.crc32(name.encode()))
def hexc(h): h = h.lstrip("#"); return np.array([int(h[i:i+2], 16) for i in (0, 2, 4)], float)
def blank(): return np.zeros((S, S, 4), np.uint8)

def smooth(r, cells):
    g = r.random((cells, cells)); out = np.zeros((S, S))
    for y in range(S):
        for x in range(S):
            fx, fy = x / S * cells, y / S * cells
            x0, y0 = int(fx), int(fy); tx, ty = fx - x0, fy - y0
            a = g[y0 % cells, x0 % cells] * (1-tx) + g[y0 % cells, (x0+1) % cells] * tx
            b = g[(y0+1) % cells, x0 % cells] * (1-tx) + g[(y0+1) % cells, (x0+1) % cells] * tx
            out[y, x] = a * (1-ty) + b * ty
    return out

def paint(name, pal, idx, alpha=None):
    pal = np.array([hexc(p) for p in pal])
    idx = np.clip(idx, 0, len(pal)-1).astype(int)
    im = np.zeros((S, S, 4), np.uint8); im[..., :3] = pal[idx]
    im[..., 3] = 255 if alpha is None else alpha
    tiles[name] = im; return im

def noise(name, pal, cells=5, grain=.45):
    r = rng(name); v = smooth(r, cells) * (1-grain) + r.random((S, S)) * grain
    v = (v - v.min()) / (v.max() - v.min() + 1e-6)
    return paint(name, pal, v * len(pal) * .999)

def ore(name, base, pal):
    im = tiles[base].copy(); r = rng(name); p = [hexc(c) for c in pal]
    for _ in range(6):
        cx, cy = r.integers(2, 14, 2)
        for dx, dy, c in ((0,0,2),(1,0,1),(0,1,1),(-1,0,0),(0,-1,2),(1,1,0)):
            if r.random() < .85: im[(cy+dy) % S, (cx+dx) % S, :3] = p[c]
    tiles[name] = im

def bricks(name, pal, mortar, bw=8, bh=4):
    r = rng(name); im = noise(name, pal, 6, .5); m = hexc(mortar)
    for y in range(S):
        off = (y // bh % 2) * (bw // 2)
        for x in range(S):
            if y % bh == bh-1 or (x + off) % bw == bw-1: im[y, x, :3] = m
            elif y % bh == 0: im[y, x, :3] = np.clip(im[y, x, :3] * 1.1, 0, 255)
def planks(name, pal):
    r = rng(name); idx = np.zeros((S, S))
    for b in range(4):
        base = r.integers(1, 3); row = r.random(S)
        for y in range(4):
            streak = np.convolve(r.random(S+4), np.ones(5)/5, "valid")
            idx[b*4+y] = base + (streak > .55) * 1
        idx[b*4+3] = 0
        idx[b*4:b*4+3, (b*7+3) % S] = 0
    paint(name, pal, idx)
def log_side(name, pal):
    r = rng(name); cols = np.convolve(r.random(S+2), np.ones(3)/3, "valid")
    v = np.tile(cols, (S, 1)) + r.random((S, S)) * .35
    v = (v-v.min())/(v.max()-v.min()); paint(name, pal, v*len(pal)*.999)
def log_top(name, bark, wood):
    idx = np.zeros((S, S))
    for y in range(S):
        for x in range(S):
            d = max(abs(x-7.5), abs(y-7.5)) * .6 + math.hypot(x-7.5, y-7.5) * .4
            idx[y, x] = 0 if max(abs(x-7.5), abs(y-7.5)) > 7 else 1 + int(d*1.1) % 3
    paint(name, [bark]+wood, idx)
def leaves(name, pal, holes=.22):
    im = noise(name, pal, 6, .7); r = rng(name+"h"); im[r.random((S, S)) < holes, 3] = 0
def sprite(name, rows, pal):
    im = blank()
    oy, ox = (S-len(rows))//2 if len(rows) < S else 0, (S-max(map(len, rows)))//2
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in pal: im[y+oy, x+ox, :3] = hexc(pal[c]); im[y+oy, x+ox, 3] = 255
    tiles[name] = im; return im

# ---------------------------------------------------------------- block tiles
noise("stone", ["6d7078", "777a83", "81858d", "8b8f97"], 5, .4)
noise("deepstone", ["33353f", "3b3e49", "444753", "4c505d"], 4, .35)
noise("voidrock", ["15121d", "1c1826", "241f31", "2d273d"], 4, .4)
noise("dirt", ["5f432c", "6d4d33", "7a583b", "876344"], 6, .6)
noise("grass_top", ["4c8b3a", "559a41", "60a84a", "6cb554"], 6, .6)
noise("snow", ["dfe9f2", "e8f0f7", "f2f7fb", "ffffff"], 4, .3)
noise("sand", ["d3bd82", "dcc78d", "e4d199", "ecdba6"], 5, .5)
noise("mud", ["3d372c", "474033", "51493a", "5b5342"], 5, .4)
noise("gravel", ["5f5c5c", "75706e", "8b8582", "a19a96"], 9, .6)
noise("clay", ["8d96a6", "959eae", "9ea7b6", "a6afbd"], 4, .2)
noise("bedrock", ["0d0d10", "1d1d23", "33333c", "4c4c57"], 7, .6)
noise("obsidian", ["130b22", "1b1030", "26183f", "3a2560"], 5, .4)
for i in range(4): tiles["obsidian"][3+i, 4+i, :3] = hexc("6d4bb0"); tiles["obsidian"][11-i, 10+i//2, :3] = hexc("543792")
for side, top in (("grass_side", "grass_top"), ("snow_side", "snow")):
    im = tiles["dirt"].copy(); r = rng(side)
    for x in range(S):
        h = 3 + int(r.integers(0, 3)); im[:h, x] = tiles[top][:h, x]
    tiles[side] = im
def ssand():
    r = rng("ss"); idx = np.zeros((S, S))
    for y in range(S): idx[y] = (y//3) % 3 + (r.random(S) < .25)
    paint("sandstone", ["c4ab6e", "d0b97c", "dbc68b", "e5d39b"], idx)
ssand()
for n, c in (("coal", ["17171b", "26262d", "3b3b45"]), ("iron", ["a5744f", "c98f66", "e6b792"]),
             ("gold", ["c08a1b", "e8b62c", "ffe169"]), ("crystal", ["2790a8", "46c7de", "b0f5ff"]), ("ember", ["9c2a12", "ee5a1f", "ffc05a"])):
    ore(n+"_ore", "stone", c); ore("deep_"+n+"_ore", "deepstone", c)
noise("cobble", ["56585f", "6b6e76", "80838b", "979aa1"], 8, .35)
bricks("stone_bricks", ["767983", "7f828c", "898c95"], "4f525a", 8, 8)
bricks("deep_bricks", ["3a3d49", "434654", "4c4f5e"], "23252d", 8, 8)
bricks("obsidian_bricks", ["1f1335", "281a42", "342253"], "0c0716", 8, 4)
bricks("bricks", ["8f4231", "9c4a37", "a95440"], "b9aca0", 8, 4)
bricks("mossy_bricks", ["6b7a62", "6f8a5b", "828a86"], "46513f", 8, 8)
for n, bark, wood, leaf in (
    ("oak", ["4a3420", "5a4028", "6a4d31", "79593a"], ["9b7644", "ad8650", "bd955c"], ["2f6e27", "38802e", "439237", "50a342"]),
    ("birch", ["cfcabd", "dedacf", "ebe8df", "f4f2ec"], ["c6b27c", "d4c18b", "e0cf9b"], ["5b8f3c", "699f46", "78af52", "87bd5f"]),
    ("pine", ["33241a", "3f2d20", "4b3627", "573f2e"], ["72502f", "825d38", "916a42"], ["1c4a38", "235743", "2b654f", "34735b"])):
    log_side(n+"_log", bark); log_top(n+"_log_top", bark[1], wood); planks(n+"_planks", [bark[1] if n != "birch" else "b09c68"]+wood); leaves(n+"_leaves", leaf)
r = rng("birchspots")
for _ in range(9):
    y, x = r.integers(0, S), r.integers(0, S-3); tiles["birch_log"][y, x:x+int(r.integers(2, 4)), :3] = hexc("3c3a36")
noise("cactus_side", ["2f7032", "39813b", "459245"], 6, .3); tiles["cactus_side"][:, ::4, :3] = hexc("24592a"); tiles["cactus_side"][2::5, 2::4, :3] = hexc("dfe6b8")
noise("cactus_top", ["4b9c4b", "57aa55"], 5, .3)
noise("ice", ["8fbdf0", "9cc8f5", "abd3f9"], 4, .3); tiles["ice"][..., 3] = 200
noise("water", ["2f62bd", "3569c4", "3c71cb", "4479d2"], 4, .15); tiles["water"][..., 3] = 165
noise("lava", ["c43a08", "e35a0c", "f8851d", "ffc046"], 4, .2)
im = blank(); im[..., :3] = hexc("cfe8f0"); im[..., 3] = 38
im[[0, -1], :, :] = [*hexc("e6f5fa"), 255]; im[:, [0, -1], :] = [*hexc("e6f5fa"), 255]
for i in range(4): im[3+i, 6-i, 3] = 200; im[9+i, 12-i, 3] = 150
tiles["glass"] = im
def craft_tiles():
    p = tiles["oak_planks"].copy(); p[[0, -1], :, :3] = hexc("4a3420"); p[:, [0, -1], :3] = hexc("4a3420"); s = p.copy()
    p[4:12, [5, 10], :3] = hexc("5a4028"); p[[5, 10], 4:12, :3] = hexc("5a4028"); tiles["workbench_top"] = p
    s[4:12, 4, :3] = hexc("59402a"); s[3:6, 3:6, :3] = hexc("9aa0aa"); s[4:9, 10:12, :3] = hexc("9aa0aa"); s[9:12, 10, :3] = hexc("59402a"); tiles["workbench_side"] = s
    f = tiles["cobble"].copy(); f[[0, -1], :, :3] = hexc("4a4c53"); f[:, [0, -1], :3] = hexc("4a4c53"); tiles["furnace_top"] = f
    g = f.copy(); g[8:14, 4:12, :3] = hexc("1b1b20"); g[3:5, 4:12, :3] = hexc("33353b"); tiles["furnace_side"] = g
    l = g.copy(); l[11:14, 4:12, :3] = hexc("f07a1c"); l[12:14, 6:10, :3] = hexc("ffd052"); l[9:11, [5, 8, 10], :3] = hexc("d84e12"); tiles["furnace_lit"] = l
    c = tiles["oak_planks"].copy(); c[..., :3] = (c[..., :3]*.88).astype(np.uint8); c[[0, -1], :, :3] = hexc("3a2817"); c[:, [0, -1], :3] = hexc("3a2817"); tiles["chest_top"] = c
    d = c.copy(); d[6, :, :3] = hexc("3a2817"); d[5:9, 7:9, :3] = hexc("e8b62c"); tiles["chest_side"] = d
    e = d.copy(); e[..., 0] = np.clip(e[..., 0]*.75, 0, 255); e[..., 2] = np.clip(e[..., 2]*1.5+20, 0, 255); tiles["loot_chest_side"] = e
    k = tiles["oak_planks"].copy(); b = [("a8423a", 1, 4), ("3d6db0", 4, 7), ("4f9950", 7, 9), ("d0a33a", 9, 12), ("7a4a9c", 12, 15)]
    for y0 in (1, 9):
        for col, a, z in b: k[y0:y0+6, a:z, :3] = hexc(col); k[y0:y0+6, z-1, :3] = hexc(col)*.7
    tiles["bookshelf"] = k
    w = noise("bed_top", ["a03040", "ac3848", "b84252"], 4, .3); w[:5] = [240, 240, 235, 255]; w[4] = [200, 200, 200, 255]
    bs = tiles["oak_planks"].copy(); bs[:11] = tiles["bed_top"][5:16]; tiles["bed_side"] = bs
    t = blank(); t[:, :] = tiles["oak_planks"]; t[:3] = [255, 214, 96, 255]; t[3] = [240, 120, 30, 255]; tiles["torch"] = t
    dr = tiles["oak_planks"].copy(); dr[[0, -1], :, :3] = hexc("4a3420"); dr[:, [0, -1], :3] = hexc("4a3420"); dr[4:7, 4:12, :3] = hexc("6a4d31"); dr[8:10, 12:14, :3] = hexc("d9c15a"); tiles["door"] = dr
    ln = blank(); ln[...] = [255, 226, 130, 255]; ln[[0, 1, -1, -2], :, :3] = hexc("3a3d49"); ln[:, [0, 1, -1, -2], :3] = hexc("3a3d49"); ln[7:9, :, :3] = hexc("4c4f5e"); tiles["lantern"] = ln
    fm = tiles["dirt"].copy(); fm[::3, :, :3] = (fm[::3, :, :3]*.65).astype(np.uint8); tiles["farmland"] = fm
    sp = tiles["voidrock"].copy(); sp[3:13, 3:13, :3] = hexc("120d1c"); sp[5:11, 5:11, :3] = hexc("8a2be2"); sp[7:9, 7:9, :3] = hexc("f0c0ff"); tiles["spawner"] = sp
    a = tiles["obsidian_bricks"].copy(); a[6:10, 6:10, :3] = hexc("46c7de"); a[7:9, 7:9, :3] = hexc("d8fbff"); a[[2, 13], 2:14, :3] = hexc("6d4bb0"); tiles["warpstone"] = a
craft_tiles()
noise("coal_block", ["17171b", "202026", "2a2a32"], 5, .4)
def metal(name, pal):
    im = noise(name, pal, 3, .15); im[[0, -1], :, :3] = hexc(pal[0])*.8; im[:, [0, -1], :3] = hexc(pal[0])*.8; im[1, 1:-1, :3] = 255*.4+hexc(pal[-1])*.6
metal("iron_block", ["c4c8ce", "d0d4d9", "dce0e4"]); metal("gold_block", ["e0ac28", "ecbd3b", "f7d055"]); metal("crystal_block", ["3fb9d2", "59d0e6", "82e4f5"]); metal("ember_block", ["d8501a", "ef7426", "ffa043"])
noise("moss", ["3f6b2c", "497a33", "54883c"], 7, .5); noise("path", ["9a7d4d", "a68857", "b19462"], 6, .5)
WOOL = {"white": ("하얀", "e9ecec"), "red": ("빨간", "a92e2a"), "orange": ("주황", "ee7c1d"), "yellow": ("노란", "f3c62c"), "green": ("초록", "57752a"),
        "blue": ("파란", "3a44a2"), "purple": ("보라", "7b32ad"), "black": ("검은", "1d1d22"), "pink": ("분홍", "ec8cab"), "cyan": ("청록", "1a8a92")}
for k, (_, c) in WOOL.items():
    b = hexc(c); noise("wool_"+k, ["%02x%02x%02x" % tuple(int(min(255, v*m)) for v in b) for m in (.85, .93, 1, 1.07)], 8, .5)
def plant(name, stems, heads=None, seed=0):
    im = blank(); r = rng(name)
    for x, h, col in stems:
        cx = x
        for y in range(S-1, S-1-h, -1):
            im[y, int(cx) % S] = [*(hexc(col)*r.uniform(.85, 1.1)).clip(0, 255), 255]; cx += r.uniform(-.35, .35)
    for x, y, rad, col in heads or []:
        for dy in range(-rad, rad+1):
            for dx in range(-rad, rad+1):
                if abs(dx)+abs(dy) <= rad and 0 <= y+dy < S and 0 <= x+dx < S: im[y+dy, x+dx] = [*hexc(col), 255]
    tiles[name] = im
plant("tall_grass", [(x, 6+(x*7) % 8, "569a40") for x in range(1, 15)]); plant("snow_grass", [(x, 4+(x*5) % 6, "9fc0b0") for x in range(1, 15, 2)])
plant("flower_red", [(8, 9, "3f8a35"), (6, 4, "3f8a35")], [(8, 5, 2, "d9303a"), (8, 5, 0, "ffd84a")])
plant("flower_yellow", [(8, 9, "3f8a35"), (10, 4, "3f8a35")], [(8, 5, 2, "f3cf2e"), (8, 5, 0, "b06a14")])
plant("flower_blue", [(7, 9, "3f8a35"), (10, 7, "3f8a35")], [(7, 5, 2, "4a6ee0"), (10, 8, 1, "7c9af5")])
plant("dead_bush", [(8, 8, "7a5530"), (6, 9, "8a6238"), (10, 10, "7a5530"), (4, 6, "8a6238"), (12, 7, "7a5530")])
plant("mushroom", [(8, 6, "e0d8c8"), (7, 6, "e0d8c8")], [(8, 8, 3, "a8402f"), (7, 7, 0, "f4e6da"), (9, 8, 0, "f4e6da")])
plant("glowshroom", [(8, 6, "9fe0d8"), (4, 3, "9fe0d8")], [(8, 8, 2, "35d6c0"), (4, 12, 1, "35d6c0"), (8, 7, 0, "d8fff8")])
plant("reed", [(x, 15, "7fae4e") for x in (3, 7, 8, 12)]+[(5, 11, "93bd60"), (10, 13, "93bd60")])
plant("sapling_oak", [(8, 7, "6a4d31")], [(8, 7, 4, "439237"), (6, 6, 1, "50a342")]); plant("sapling_birch", [(8, 7, "ebe8df")], [(8, 7, 4, "78af52")]); plant("sapling_pine", [(8, 6, "4b3627")], [(8, 9, 4, "2b654f"), (8, 6, 3, "34735b"), (8, 3, 2, "34735b")])
plant("vine_ladder", [(3, 16, "6a4d31"), (12, 16, "6a4d31")]);
for y in (2, 6, 10, 14): tiles["vine_ladder"][y, 3:13] = [*hexc("8a6238"), 255]
for i in range(4):
    plant("wheat_%d" % i, [(x, 3+i*3+(x % 3), ["5fa03f", "78a83f", "a8ad45", "dcb94a"][i]) for x in range(1, 16, 2)])
    plant("yam_%d" % i, [(x, 2+i*2+(x % 2), "4c8f3c") for x in range(2, 15, 2)], [] if i < 3 else [(4, 13, 1, "a8455a"), (11, 13, 1, "a8455a"), (8, 8, 1, "b98ad8")])

# ---------------------------------------------------------------- item sprites
def outlined(name):
    im = tiles[name]; a = im[..., 3] > 0; out = im.copy()
    for y in range(S):
        for x in range(S):
            if not a[y, x]:
                nb = [(y+dy, x+dx) for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)) if 0 <= y+dy < S and 0 <= x+dx < S and a[y+dy, x+dx]]
                if nb: out[y, x] = [*(im[nb[0]][:3]*.35).astype(int), 255]
    tiles[name] = out
TOOLS = {
 "pickaxe": ["..HHHHH..", ".HhhhhhH.", ".....SshH", "....Ss.hH", "...Ss..hH", "..Ss...hH", ".Ss....H.", "Ss.......", "s........"],
 "axe": ["...HHH...", "..HhhhH..", "..HhhSs..", "..HhSs...", "...Ss....", "..Ss.....", ".Ss......", "Ss.......", "s........"],
 "shovel": [".....HHH.", "....HhhH.", "....HhhH.", "....SHH..", "...Ss....", "..Ss.....", ".Ss......", "Ss.......", "s........"],
 "hoe": ["..HHHH...", "..hhhSs..", "....Ss...", "...Ss....", "..Ss.....", ".Ss......", "Ss.......", "s........"],
 "sword": [".........HH", "........HhH", ".......HhH.", "......HhH..", ".....HhH...", "S...HhH....", "SS.HhH.....", ".SSHH......", "..SS.......", ".Ss.S......", "Ss........."]}
MAT = {"wood": ("나무", "a8834f", "7d5c33"), "stone": ("돌", "9a9da5", "6f727a"), "iron": ("철", "e2e6ea", "a8adb4"), "crystal": ("수정", "8ff0ff", "36b4cc"), "obsidian": ("흑요석", "7b55c7", "2b1a4a")}
KT = {"pickaxe": "곡괭이", "axe": "도끼", "shovel": "삽", "hoe": "괭이", "sword": "검"}
items = []
def item(id, name, **k): items.append(dict(id=id, name=name, **k))
TIER = {"wood": (1, 60, 2), "stone": (2, 132, 4), "iron": (3, 260, 6), "crystal": (4, 900, 8), "obsidian": (5, 1800, 10)}
for m, (kn, a, b) in MAT.items():
    for t, rows in TOOLS.items():
        n = m+"_"+t; sprite(n, rows, {"H": b, "h": a, "S": "6a4d31", "s": "8a6640"}); outlined(n)
        tier, dur, sp = TIER[m]
        item(n, kn+" "+KT[t], tool=t, tier=tier, durability=dur, speed=sp, damage={"sword": 3+tier, "axe": 2+tier, "pickaxe": 1+tier, "shovel": 1+tier*.5, "hoe": 1}[t], stack=1, category="도구" if t != "sword" else "전투")
ARM = {"head": ["AAAAAAAA", "AaaaaaaA", "Aa....aA", "Aa....aA", "AA....AA"], "chest": ["AA....AA", "AaAAAAaA", "AaaaaaaA", ".AaaaaA.", ".AaaaaA.", ".AaaaaA.", ".AAAAAA."],
       "legs": ["AAAAAAAA", "AaaaaaaA", "AaA..AaA", "AaA..AaA", "AaA..AaA", "AAA..AAA"], "feet": ["AaA..AaA", "AaA..AaA", "AaA..AaA", "AAA..AAA"]}
KA = {"head": "투구", "chest": "흉갑", "legs": "각반", "feet": "장화"}
for m, kn, a, b, pts, dur in (("leather", "가죽", "a8693c", "6b3f20", (1, 3, 2, 1), 80), ("iron", "철", "dfe3e7", "8f959d", (2, 6, 5, 2), 220), ("obsidian", "흑요석", "7b55c7", "24153f", (3, 8, 6, 3), 700)):
    for i, (sl, rows) in enumerate(ARM.items()):
        n = m+"_"+{"head": "helmet", "chest": "chestplate", "legs": "leggings", "feet": "boots"}[sl]
        sprite(n, rows, {"A": b, "a": a}); item(n, kn+" "+KA[sl], armor=pts[i], armor_slot=i, durability=dur, stack=1, category="전투")
def simple(id, name, rows, pal, **k): sprite(id, rows, pal); outlined(id); item(id, name, **k)
lump = ["...AAA..", "..AabbA.", ".AabbcbA", ".AabbbbA", "AaabbbA.", ".AAaaA.."]; ingot = ["....AAAAAA", "...AbbbbcA", "..AbbbbcA.", ".AaaaaaA..", ".AAAAAAA.."]
gem = ["...AA...", "..AcbA..", ".AcbbaA.", "AcbbbaaA", ".AbbaaA.", "..AbaA..", "...AA..."]
P = lambda a, b, c, d: {"A": a, "a": b, "b": c, "c": d}
simple("stick", "막대기", ["......s", ".....sS", "....sS.", "...sS..", "..sS...", ".sS....", "sS....."], {"s": "8a6640", "S": "6a4d31"}, fuel=5)
simple("coal", "석탄", lump, P("0e0e12", "1d1d23", "2e2e37", "56565f"), fuel=80); simple("charcoal", "숯", lump, P("1a120c", "2a1e15", "3b2c20", "5a4736"), fuel=80)
simple("raw_iron", "철 원석", lump, P("7d5238", "a5744f", "d09c76", "f0cdb0")); simple("raw_gold", "금 원석", lump, P("8f6412", "c08a1b", "e8b62c", "ffe88a"))
simple("iron_ingot", "철 주괴", ingot, P("7d838b", "aab0b7", "d4d9de", "ffffff")); simple("gold_ingot", "금 주괴", ingot, P("9c6e10", "cf9a20", "f3c53c", "fff0a0"))
simple("crystal", "수정", gem, P("1d7488", "2ea6bf", "5cdcf0", "d8fcff")); simple("ember_dust", "잿불 가루", ["..a..b..", ".b.c..a.", "a.cbc.b.", ".bcccba.", "abcbcbcb"], P("9c2a12", "c8421a", "f0781f", "ffd060"), fuel=40)
simple("obsidian_shard", "흑요석 조각", ["....AA", "...AcA", "..AcbA", ".AcbaA", ".AbaA.", "AbaA..", "AaA...", "AA...."], P("0c0716", "26183f", "553a92", "b99cf5"))
simple("leather", "가죽", ["AA...AA", "AbAAAbA", ".AbbbA.", ".AbabA.", "AbbbbbA", "AA.A.AA"], P("5b3519", "80502a", "a8693c", "c08a5a")); simple("feather", "깃털", ["....bb", "...bbA", "..bbA.", ".bbA..", ".bA...", "A....."], P("9aa3ad", "0", "eef2f6", "0") | {"a": "cccccc"})
simple("string", "실", ["..bbb..", ".b...b.", "b..b..b", "b.b.b.b", ".b..b.b", "..bb..b"], {"b": "e4e6ea"}); simple("bone", "뼈", ["....bb.", "....bbb", "...bbb.", "..bb...", "bbb....", "bbb....", ".b....."], {"b": "ebe7d8"})
simple("shadow_essence", "그림자 정수", gem, P("1c0b30", "3b1a63", "6b34a8", "d6a8ff")); simple("slime_gel", "늪 점액", lump, P("2c5a2a", "3f7d3a", "62ab55", "b8eca4"))
simple("wheat", "밀", ["b.b.b.b", "ababab.", ".bababa", "..aaa..", "...a...", "..aaa..", ".a.a.a."], {"a": "c69c34", "b": "edcb5e"}); simple("wheat_seeds", "밀 씨앗", ["..b...", "b...b.", "...b..", ".b...b", "...b.."], {"b": "7fae3e"}, places="wheat_0", soil="farmland")
simple("yam", "고구마", ["....AA.", "..AAbbA", ".AbbbaA", "AbcbaA.", "AbbaA..", ".AAA..."], P("5f2036", "84304a", "a8455a", "cf7a8a"), food=2, sat=1, places="yam_0", soil="farmland"); simple("baked_yam", "군고구마", ["....AA.", "..AAccA", ".AcccaA", "AbccaA.", "AbbaA..", ".AAA..."], P("4a1a22", "a8455a", "c98a30", "ffd35e"), food=6, sat=7)
simple("bread", "빵", ["...AAAA", "..AbcbbA", ".AbbcbaA", "AbcbbaA.", "AbbbaA..", ".AAAA..."], P("7a4a18", "a86c28", "cf9040", "efbf78"), food=5, sat=6)
simple("apple", "사과", ["....S...", "...S.gg.", ".AAAAAA.", "AbcbbbbA", "AbcbbbaA", "AbbbbaaA", ".AbbaaA.", "..AAAA.."], P("7c1418", "a81e22", "d63034", "ff9a90") | {"S": "5a4028", "g": "50a342"}, food=4, sat=3)
def meat(id, n, a, b, c, d, **k): simple(id, n, ["..AAAA..", ".AbbbbA.", "AbccbbaA", "AbcbbbaA", ".AbbbaA.", "..AAAAww", "......ww"], P(a, b, c, d) | {"w": "f0ebdc"}, **k)
meat("raw_pork", "생돼지고기", "a04a50", "cc6d72", "ec9a9c", "ffc9c8", food=2, sat=1); meat("cooked_pork", "구운 돼지고기", "5a3214", "8a5426", "b87a3e", "dca468", food=8, sat=10)
meat("raw_beef", "생소고기", "7a1c20", "a02a2e", "c8484a", "f09a94", food=2, sat=1); meat("cooked_beef", "구운 소고기", "3f2412", "643c20", "865430", "b0794c", food=8, sat=11)
meat("raw_chicken", "생닭고기", "b08a70", "d8b098", "f0d2bc", "fff0e2", food=2, sat=1); meat("cooked_chicken", "구운 닭고기", "7a4a18", "a86c28", "d09448", "f0c07c", food=6, sat=7)
meat("raw_mutton", "생양고기", "8a2c36", "b4444e", "d86a70", "f8b0ae", food=2, sat=1); meat("cooked_mutton", "구운 양고기", "4a2a14", "704422", "96622f", "c08c50", food=7, sat=9)
item("mushroom_stew", "버섯 스튜", food=7, sat=8, stack=16); sprite("mushroom_stew", ["..rbrr..", "AAAAAAAA", "AbbbbbaA", ".AbbbaA.", "..AAAA.."], {"A": "4a3420", "b": "8a6640", "a": "6a4d31", "r": "c8563f"}); outlined("mushroom_stew")
bucket = ["AAAAAAAA", "AffffffA", "AbffffaA", ".AbbbaA.", ".AbbbaA.", "..AAAA.."]
for n, k, f in (("bucket", "양동이", "4c5058"), ("water_bucket", "물 양동이", "3c71cb"), ("lava_bucket", "용암 양동이", "f8851d")):
    simple(n, k, bucket, {"A": "6d737b", "b": "d4d9de", "a": "a0a6ad", "f": f}, stack=16 if n == "bucket" else 1, category="도구", **({"fuel": 800} if n[0] == "l" else {}))
simple("bow", "활", ["..SSS...", "..s.SS..", "..s..SS.", "..s...S.", "..s...S.", "..s..SS.", "..s.SS..", "..SSS..."], {"S": "7a5530", "s": "e4e6ea"}, stack=1, durability=300, category="전투", bow=True)
simple("arrow", "화살", ["......hh", "......hh", ".....s..", "....s...", "...s....", "w.s.....", "ww......", ".ww....."], {"h": "b8bdc4", "s": "8a6640", "w": "eef2f6"}, category="전투")
simple("ember_orb", "잿불 구슬", gem, P("7c1c08", "c8421a", "f0781f", "ffe080"), category="전투", throw="ember")
simple("edit_wand", "건축 지팡이", ["......cc", ".....cbc", ".....bcb", "....Sbb.", "...Ss...", "..Ss....", ".Ss.....", "Ss......"], {"c": "8ff0ff", "b": "a06cf0", "S": "e8b62c", "s": "c08a1b"}, stack=1, category="도구", creative=True)
simple("healing_salve", "치유 연고", [".AAAAAA.", "..AbbA..", ".AbccbA.", "AbcbbbaA", "AbbbbaaA", ".AAAAAA."], P("3a5a48", "2f9a64", "4fd08c", "d0ffe6"), heal=8, stack=16)
simple("shears", "가위", ["b.....b.", "bb...bb.", ".bb.bb..", "..bbb...", "..rbr...", ".r.r.r..", ".rr.rr.."], {"b": "d4d9de", "r": "a92e2a"}, stack=1, durability=200, tool="shears", category="도구")
simple("piggy_charm", "선돼지 부적", [".AA..AA.", ".AbAAbA.", "AbbbbbbA", "AbkbbkbA", "AbbppbbA", "AbppppbA", ".AbbbbA.", "..AAAA.."], {"A": "9c6e10", "b": "f3c53c", "k": "1d1d22", "p": "ec8cab"}, stack=1)

# ---------------------------------------------------------------- blocks
blocks = []
def B(id, name, tex=None, **k):
    tex = tex or id
    if isinstance(tex, tuple): tex = dict(zip(("top", "side", "bottom"), tex))
    blocks.append(dict(id=id, name=name, tex=tex, **k))
st = dict(tool="pickaxe", tier=1, sound="stone"); wd = dict(tool="axe", sound="wood"); di = dict(tool="shovel", sound="dirt")
B("stone", "돌", hardness=1.5, drop="cobble", **st); B("deepstone", "심층암", hardness=2.6, **st); B("voidrock", "공허암", hardness=4, tool="pickaxe", tier=3, sound="stone")
B("dirt", "흙", hardness=.5, **di); B("grass", "잔디 블록", ("grass_top", "grass_side", "dirt"), hardness=.6, drop="dirt", tool="shovel", sound="grass")
B("snow_grass", "눈 덮인 잔디", ("snow", "snow_side", "dirt"), hardness=.6, drop="dirt", tool="shovel", sound="snow"); B("snow", "눈 블록", hardness=.3, tool="shovel", sound="snow")
B("sand", "모래", hardness=.5, gravity=True, tool="shovel", sound="sand"); B("sandstone", "사암", hardness=.9, **st); B("gravel", "자갈", hardness=.6, gravity=True, tool="shovel", sound="sand")
B("mud", "진흙", hardness=.6, **di); B("clay", "점토", hardness=.6, **di); B("bedrock", "기반암", hardness=-1, sound="stone")
B("obsidian", "흑요석", hardness=18, tool="pickaxe", tier=4, sound="stone")
for n, k, t, d, xp in (("coal", "석탄", 1, "coal", 1), ("iron", "철", 2, "raw_iron", 1), ("gold", "금", 3, "raw_gold", 2), ("crystal", "수정", 3, "crystal", 5), ("ember", "잿불", 2, "ember_dust", 3)):
    e = {"light": 5} if n == "ember" else {}
    B(n+"_ore", k+" 광석", hardness=3, tool="pickaxe", tier=t, sound="stone", drop=d, xp=xp, category="자연", **e); B("deep_"+n+"_ore", "심층 "+k+" 광석", hardness=4, tool="pickaxe", tier=t, sound="stone", drop=d, xp=xp, category="자연", **e)
W = {"oak": "참나무", "birch": "자작나무", "pine": "소나무"}
for n, k in W.items():
    B(n+"_log", k+" 통나무", (n+"_log_top", n+"_log", n+"_log_top"), hardness=2, fuel=15, **wd); B(n+"_leaves", k+" 잎", hardness=.2, opacity=1, cutout=True, sound="grass", drop="", loot="leaves_"+n)
    B(n+"_planks", k+" 판자", hardness=2, fuel=15, category="건축", **wd); B(n+"_sapling", k+" 묘목", "sapling_"+n, shape="cross", hardness=0, sound="grass", soil="ground", grows="tree_"+n, fuel=5)
bc = dict(category="건축"); B("cobble", "조약돌", hardness=2, **st, **bc); B("stone_bricks", "석재 벽돌", hardness=1.8, **st, **bc); B("deep_bricks", "심층암 벽돌", hardness=3, **st, **bc); B("mossy_bricks", "이끼 낀 석재 벽돌", hardness=1.8, **st, **bc)
B("obsidian_bricks", "흑요석 벽돌", hardness=15, tool="pickaxe", tier=4, sound="stone", **bc); B("bricks", "벽돌", hardness=2, **st, **bc); B("glass", "유리", hardness=.3, translucent=True, opacity=0, sound="glass", drop="", **bc)
B("ice", "얼음", hardness=.5, translucent=True, opacity=1, sound="glass", drop="", slippery=True)
slab = [0, 0, 0, 1, .5, 1]
for s, k, t in (("oak_slab", "참나무 반 블록", "oak_planks"), ("birch_slab", "자작나무 반 블록", "birch_planks"), ("pine_slab", "소나무 반 블록", "pine_planks")): B(s, k, t, shape="box", box=slab, hardness=1.5, **wd, **bc)
B("stone_slab", "석재 반 블록", "stone_bricks", shape="box", box=slab, hardness=1.5, **st, **bc); B("cobble_slab", "조약돌 반 블록", "cobble", shape="box", box=slab, hardness=1.5, **st, **bc)
for k, (kn, _) in WOOL.items(): B("wool_"+k, kn+"색 양털" if kn not in ("하얀",) else "하얀 양털", hardness=.6, sound="wool", tool="shears", **bc)
for m, k in (("coal", "석탄"), ("iron", "철"), ("gold", "금"), ("crystal", "수정"), ("ember", "잿불")): B(m+"_block", k+" 블록", hardness=4, **st, **bc, **({"light": 13} if m == "ember" else {}), **({"fuel": 800} if m == "coal" else {}))
fn = dict(category="기능"); B("workbench", "제작대", ("workbench_top", "workbench_side", "oak_planks"), hardness=2, use="workbench", **wd, **fn); B("furnace", "화로", ("furnace_top", "furnace_side", "furnace_top"), hardness=3, use="furnace", **st, **fn)
B("furnace_lit", "타는 화로", ("furnace_top", "furnace_lit", "furnace_top"), hardness=3, use="furnace", drop="furnace", light=13, hidden=True, **st)
cb = [.0625, 0, .0625, .9375, .875, .9375]; B("chest", "상자", ("chest_top", "chest_side", "chest_top"), shape="box", box=cb, hardness=2, use="chest", **wd, **fn)
for l, k in (("village", "마을"), ("ruin", "유적"), ("dungeon", "던전")): B("loot_chest_"+l, k+" 보물 상자", ("chest_top", "loot_chest_side", "chest_top"), shape="box", box=cb, hardness=2, use="chest", drop="chest", hidden=True, **wd)
B("bed", "침대", ("bed_top", "bed_side", "oak_planks"), shape="box", box=[0, 0, 0, 1, .5625, 1], hardness=.4, use="bed", sound="wood", **fn)
B("torch", "횃불", shape="box", box=[.4375, 0, .4375, .5625, .625, .5625], solid=False, hardness=0, light=14, sound="wood", **fn); B("lantern", "등불", shape="box", box=[.25, 0, .25, .75, .625, .75], hardness=1, light=15, sound="glass", **fn)
for ax, box in (("x", [0, 0, 0, 1, 1, .1875]), ("z", [0, 0, 0, .1875, 1, 1])):
    o = "z" if ax == "x" else "x"
    B("door_"+ax, "나무 문", "door", shape="box", box=box, hardness=2, use="door", toggles="door_"+ax+"_open", drop="door_x", hidden=ax == "z", **wd, **fn)
for ax, box in (("x", [0, 0, 0, .1875, 1, 1]), ("z", [0, 0, 0, 1, 1, .1875])): B("door_"+ax+"_open", "열린 문", "door", shape="box", box=box, hardness=2, use="door", toggles="door_"+ax, drop="door_x", hidden=True, **wd)
B("vine_ladder", "사다리", shape="cross", climb=True, hardness=.4, **wd, **fn); B("bookshelf", "책장", ("oak_planks", "bookshelf", "oak_planks"), hardness=1.5, **wd, **bc)
B("spawner", "소환석", hardness=5, tool="pickaxe", tier=1, sound="stone", drop="", xp=20, light=6, **fn); B("warpstone", "귀환석", hardness=5, use="warpstone", light=9, tool="pickaxe", tier=1, sound="stone", **fn)
B("farmland", "경작지", ("farmland", "dirt", "dirt"), shape="box", box=[0, 0, 0, 1, .9375, 1], hardness=.6, drop="dirt", hidden=True, **di); B("path", "흙길", ("path", "dirt", "dirt"), hardness=.6, drop="dirt", **di); B("moss", "이끼 블록", hardness=.3, tool="hoe", sound="grass")
B("cactus", "선인장", ("cactus_top", "cactus_side", "cactus_top"), shape="box", box=[.0625, 0, .0625, .9375, 1, .9375], hardness=.4, sound="wool", contact_damage=1, soil="sand")
pl = dict(shape="cross", hardness=0, sound="grass", soil="ground"); B("tall_grass", "풀", loot="grass", drop="", replace=True, **pl); B("frost_grass", "서리풀", "snow_grass", drop="", replace=True, **pl); B("dead_bush", "마른 덤불", drop="stick", **{**pl, "soil": "any"})
for c, k in (("red", "붉은 꽃"), ("yellow", "노란 꽃"), ("blue", "푸른 꽃")): B("flower_"+c, k, **pl)
B("mushroom", "버섯", **{**pl, "soil": "any"}); B("glowshroom", "빛버섯", light=9, **{**pl, "soil": "any"}); B("reed", "갈대", **{**pl, "soil": "any"})
for i in range(4):
    B("wheat_%d" % i, "밀 작물", shape="cross", hardness=0, sound="grass", soil="farmland", hidden=True, drop="wheat_seeds" if i < 3 else "", **({"grows": "wheat_%d" % (i+1)} if i < 3 else {"loot": "wheat"}))
    B("yam_%d" % i, "고구마 작물", shape="cross", hardness=0, sound="grass", soil="farmland", hidden=True, drop="yam" if i < 3 else "", **({"grows": "yam_%d" % (i+1)} if i < 3 else {"loot": "yam"}))
for f, k, n, l, o in (("water", "물", 7, 0, 2), ("lava", "용암", 3, 15, 3)):
    for i in range(n+1): B(f if i == 0 else "%s_f%d" % (f, i), k, f, shape="fluid", fluid=f, level=8 if i == 0 else 8-i, hardness=-1, hidden=True, solid=False, opacity=o, light=l, drop="", replace=True, translucent=f == "water")
B("missing", "알 수 없는 블록", "bedrock", hardness=1, hidden=True, drop="")

# ---------------------------------------------------------------- recipes (station: hand / workbench / furnace)
rec = []
def R(out, n, ing, station="workbench", **k): rec.append(dict(id=out+("_"+str(len(rec)) if any(r["id"] == out for r in rec) else ""), out=out, count=n, **{"in": ing}, station=station, **k))
for w in W: R(w+"_planks", 4, {w+"_log": 1}, "hand"); R(w+"_slab", 6, {w+"_planks": 3})
R("stick", 4, {"#planks": 2}, "hand"); R("workbench", 1, {"#planks": 4}, "hand"); R("torch", 4, {"stick": 1, "#coal": 1}, "hand")
R("furnace", 1, {"#stone": 8}); R("chest", 1, {"#planks": 8}); R("door_x", 2, {"#planks": 6}); R("vine_ladder", 3, {"stick": 7}); R("bed", 1, {"#wool": 3, "#planks": 3}); R("lantern", 1, {"iron_ingot": 1, "torch": 1, "glass": 1}); R("bookshelf", 1, {"#planks": 6, "leather": 3})
R("warpstone", 1, {"obsidian": 4, "crystal": 1, "shadow_essence": 2}); R("stone_slab", 6, {"stone_bricks": 3}); R("cobble_slab", 6, {"cobble": 3})
MI = {"wood": "#planks", "stone": "#stone", "iron": "iron_ingot", "crystal": "crystal", "obsidian": "obsidian_shard"}; C = {"pickaxe": 3, "axe": 3, "shovel": 1, "hoe": 2, "sword": 2}
for m, i in MI.items():
    for t, c in C.items():
        ing = {i: c, "stick": 1 if t == "sword" else 2}
        if m == "obsidian": ing["crystal"] = 1
        R(m+"_"+t, 1, ing)
for m, i in (("leather", "leather"), ("iron", "iron_ingot"), ("obsidian", "obsidian_shard")):
    for p, c in (("helmet", 5), ("chestplate", 8), ("leggings", 7), ("boots", 4)): R(m+"_"+p, 1, {i: c})
R("obsidian_shard", 4, {"obsidian": 1}); R("obsidian_bricks", 4, {"obsidian": 4}); R("stone_bricks", 4, {"stone": 4}); R("deep_bricks", 4, {"deepstone": 4}); R("mossy_bricks", 1, {"stone_bricks": 1, "moss": 1}); R("bricks", 1, {"clay": 4}, "furnace", time=10)
R("bow", 1, {"stick": 3, "string": 3}); R("arrow", 4, {"stick": 1, "feather": 1, "#stone": 1}); R("ember_orb", 2, {"ember_dust": 2, "coal": 1}); R("bucket", 1, {"iron_ingot": 3}); R("shears", 1, {"iron_ingot": 2})
R("bread", 1, {"wheat": 3}, "hand"); R("mushroom_stew", 1, {"mushroom": 3}, "hand"); R("healing_salve", 1, {"glowshroom": 2, "slime_gel": 1}, "hand"); R("wool_white", 1, {"string": 4}, "hand"); R("sandstone", 1, {"sand": 4}, "hand"); R("path", 1, {"dirt": 1, "gravel": 1}, "hand")
for m, i in (("coal", "coal"), ("iron", "iron_ingot"), ("gold", "gold_ingot"), ("crystal", "crystal"), ("ember", "ember_dust")): R(m+"_block", 1, {i: 9}); R(i, 9, {m+"_block": 1}, "hand")
DY = {"red": "flower_red", "yellow": "flower_yellow", "blue": "flower_blue", "green": "cactus", "black": "coal", "orange": "ember_dust", "purple": "shadow_essence"}
for c, d in DY.items(): R("wool_"+c, 4, {"wool_white": 4, d: 1}, "hand")
R("wool_pink", 2, {"wool_white": 1, "wool_red": 1}, "hand"); R("wool_cyan", 2, {"wool_blue": 1, "wool_green": 1}, "hand"); R("piggy_charm", 1, {"gold_ingot": 8, "apple": 1})
for o, i, x in (("iron_ingot", "raw_iron", .7), ("gold_ingot", "raw_gold", 1), ("stone", "cobble", .1), ("glass", "sand", .1), ("charcoal", "#logs", .2), ("cooked_pork", "raw_pork", .4), ("cooked_beef", "raw_beef", .4), ("cooked_chicken", "raw_chicken", .4), ("cooked_mutton", "raw_mutton", .4), ("baked_yam", "yam", .4)):
    R(o, 1, {i: 1}, "furnace", time=8, xp=x)
tags = {"planks": [w+"_planks" for w in W], "logs": [w+"_log" for w in W], "stone": ["cobble", "deepstone"], "coal": ["coal", "charcoal"], "wool": ["wool_"+c for c in WOOL]}

# ---------------------------------------------------------------- loot
L = lambda i, a, b, ch=1.0: dict(item=i, min=a, max=b, chance=ch)
loot = {"grass": [L("wheat_seeds", 1, 1, .15)], "wheat": [L("wheat", 1, 2), L("wheat_seeds", 1, 3)], "yam": [L("yam", 2, 4)],
 "leaves_oak": [L("oak_sapling", 1, 1, .08), L("apple", 1, 1, .05), L("stick", 1, 2, .08)], "leaves_birch": [L("birch_sapling", 1, 1, .08), L("stick", 1, 2, .08)], "leaves_pine": [L("pine_sapling", 1, 1, .08), L("stick", 1, 2, .08)],
 "loot_chest_village": [L("bread", 2, 5, .9), L("wheat_seeds", 2, 6, .6), L("yam", 1, 4, .6), L("iron_ingot", 1, 3, .5), L("apple", 1, 4, .6), L("wool_white", 1, 4, .4), L("iron_pickaxe", 1, 1, .12), L("oak_sapling", 1, 3, .4)],
 "loot_chest_ruin": [L("raw_gold", 1, 4, .6), L("crystal", 1, 2, .35), L("obsidian_shard", 1, 4, .5), L("bone", 1, 4, .6), L("arrow", 3, 10, .6), L("shadow_essence", 1, 2, .4), L("bow", 1, 1, .2)],
 "loot_chest_dungeon": [L("iron_ingot", 2, 6, .8), L("crystal", 1, 4, .5), L("gold_ingot", 1, 4, .6), L("ember_orb", 2, 6, .5), L("healing_salve", 1, 3, .5), L("obsidian_shard", 2, 6, .5), L("piggy_charm", 1, 1, .08), L("crystal_sword", 1, 1, .08)],
 "pig": [L("raw_pork", 1, 3)], "cow": [L("raw_beef", 1, 3), L("leather", 0, 2)], "chicken": [L("raw_chicken", 1, 1), L("feather", 0, 2)], "sheep": [L("raw_mutton", 1, 2), L("wool_white", 1, 1)],
 "shade": [L("shadow_essence", 1, 1, .35), L("bone", 0, 2)], "crawler": [L("string", 0, 2), L("crystal", 1, 1, .04)], "emberling": [L("ember_dust", 1, 3), L("coal", 0, 1)], "bogling": [L("slime_gel", 1, 2), L("mud", 0, 1)],
 "golem": [L("obsidian", 3, 6), L("obsidian_shard", 3, 8), L("crystal", 1, 3)], "sunpig": [L("piggy_charm", 1, 1), L("gold_ingot", 1, 3)], "villager": []}

# ---------------------------------------------------------------- entities: original box models. part = [name, size xyz, offset xyz(centre), colour, anim]
def E(id, name, hp, w, h, speed, parts, **k): return dict(id=id, name=name, hp=hp, width=w, height=h, speed=speed, parts=[dict(size=p[0], pos=p[1], color=p[2], anim=p[3] if len(p) > 3 else "") for p in parts], loot=id, **k)
def quad(body, col, legc, bw, bh, bl, lh, extra):
    lx, lz = bw/2-.08, bl/2-.12
    return [([bw, bh, bl], [0, lh+bh/2, 0], col)]+[([.18, lh, .18], [sx*lx, lh/2, sz*lz], legc, "leg_a" if sx*sz > 0 else "leg_b") for sx in (1, -1) for sz in (1, -1)]+extra
def eyes(x, y, z, c="1a1a20", s=.07): return [([s, s, .03], [sx*x, y, z], c, "head") for sx in (1, -1)]
G = ["plains", "forest", "swamp"]
def pig(c, sn): return quad("p", c, sn, .6, .5, .9, .28, [([.5, .46, .4], [0, .68, -.58], c, "head"), ([.24, .16, .08], [0, .6, -.81], sn, "head"), ([.12, .14, .06], [.17, .94, -.5], sn, "head"), ([.12, .14, .06], [-.17, .94, -.5], sn, "head"), ([.08, .08, .14], [0, .7, .5], sn)]+eyes(.15, .75, -.79))
ents = [
 E("pig", "돼지", 10, .8, .9, 1.4, pig("f0a5a8", "d97c84"), biomes=G+["mountains"], weight=10, food="yam", sound="oink"),
 E("sunpig", "선돼지", 40, .8, .9, 2.4, pig("f3c53c", "ec8cab")+[([.1, .22, .1], [0, 1.02, -.6], "7b55c7", "head")], biomes=["plains"], weight=1, food="yam", sound="oink", glow=True),
 E("cow", "소", 10, .9, 1.35, 1.2, quad("c", "5b3a28", "3f281b", .8, .7, 1.2, .55, [([.5, .5, .4], [0, 1.2, -.75], "6b4630", "head"), ([.34, .2, .1], [0, 1.05, -.98], "d8c0a8", "head"), ([.08, .2, .08], [.27, 1.5, -.7], "e8e0c8", "head"), ([.08, .2, .08], [-.27, 1.5, -.7], "e8e0c8", "head"), ([.5, .3, .5], [0, 1.02, .22], "ece4d8")]+eyes(.18, 1.28, -.96)), biomes=G+["snow"], weight=8, food="wheat", sound="moo"),
 E("sheep", "양", 8, .9, 1.2, 1.3, quad("s", "e9ecec", "4a4440", .8, .7, 1.05, .42, [([.42, .42, .42], [0, 1.05, -.65], "4a4440", "head"), ([.5, .2, .4], [0, 1.28, -.6], "e9ecec", "head")]+eyes(.13, 1.08, -.87, "f4f4e0")), biomes=G+["mountains", "snow"], weight=8, food="wheat", sound="baa"),
 E("chicken", "닭", 4, .45, .7, 1.2, [([.32, .32, .42], [0, .38, 0], "f4f2ec"), ([.22, .3, .2], [0, .68, -.22], "f4f2ec", "head"), ([.12, .07, .1], [0, .66, -.36], "f0a020", "head"), ([.06, .1, .14], [0, .87, -.22], "c8302c", "head"), ([.05, .22, .3], [.18, .4, 0], "dcd8cc", "arm_a"), ([.05, .22, .3], [-.18, .4, 0], "dcd8cc", "arm_b"), ([.05, .22, .05], [.08, .11, 0], "f0a020", "leg_a"), ([.05, .22, .05], [-.08, .11, 0], "f0a020", "leg_b")]+eyes(.08, .72, -.33, s=.04), biomes=G, weight=8, food="wheat_seeds", sound="cluck", slow_fall=True),
 E("villager", "주민", 20, .6, 1.8, 1.1, [([.52, .75, .32], [0, 1.05, 0], "7a5a8c"), ([.46, .46, .46], [0, 1.62, 0], "d8a880", "head"), ([.6, .1, .6], [0, 1.85, 0], "3a3026", "head"), ([.34, .16, .34], [0, 1.95, 0], "3a3026", "head"), ([.18, .65, .2], [.35, 1.1, 0], "684c78", "arm_a"), ([.18, .65, .2], [-.35, 1.1, 0], "684c78", "arm_b"), ([.2, .68, .22], [.12, .34, 0], "4a3a2c", "leg_a"), ([.2, .68, .22], [-.12, .34, 0], "4a3a2c", "leg_b")]+eyes(.11, 1.65, -.24), weight=0, sound="hum", talks=["안녕하세요, 모험가님!", "밤에는 그림자가 돌아다녀요. 조심하세요.", "땅속 깊은 곳에는 흑요석이 잠들어 있대요.", "황금빛 선돼지를 본 적 있나요? 행운의 상징이래요.", "침대에서 자면 아침이 온답니다."]),
 E("shade", "그림자", 20, .6, 1.85, 2.3, [([.5, .8, .28], [0, 1.05, 0], "2a1c40"), ([.44, .44, .44], [0, 1.65, 0], "1c1230", "head"), ([.16, .8, .16], [.34, 1.05, -.1], "3a2858", "arm_a"), ([.16, .8, .16], [-.34, 1.05, -.1], "3a2858", "arm_b"), ([.18, .65, .18], [.13, .32, 0], "1c1230", "leg_a"), ([.18, .65, .18], [-.13, .32, 0], "1c1230", "leg_b")]+eyes(.11, 1.68, -.23, "d060ff", .09), hostile=True, damage=3, weight=10, xp=5, sun_burn=True, sound="growl"),
 E("crawler", "수정거미", 16, 1.1, .7, 3.0, [([.7, .4, .7], [0, .45, .3], "2b6f80"), ([.45, .35, .4], [0, .42, -.3], "215866", "head"), ([.2, .35, .2], [0, .8, .3], "7ff0ff"), ([.14, .25, .14], [.2, .72, .45], "5cdcf0")]+[([.5, .08, .08], [sx*.55, .3, z], "1b4550", "leg_a" if (i+(sx > 0)) % 2 else "leg_b") for i, z in enumerate((-.25, 0, .25, .5)) for sx in (1, -1)]+eyes(.12, .47, -.51, "ff4060", .08), hostile=True, damage=2, weight=8, xp=5, climbs=True, sound="hiss"),
 E("emberling", "잿불정령", 14, .6, 1.4, 1.8, [([.4, .5, .4], [0, .85, 0], "c8421a"), ([.36, .36, .36], [0, 1.3, 0], "f0781f", "head"), ([.12, .3, .12], [.38, .9, 0], "ffc05a", "arm_a"), ([.12, .3, .12], [-.38, .9, 0], "ffc05a", "arm_b"), ([.24, .3, .24], [0, .42, 0], "7c1c08"), ([.12, .2, .12], [0, .16, 0], "3a0e04")]+eyes(.09, 1.32, -.19, "fff0b0", .07), hostile=True, damage=3, weight=4, xp=8, ranged="ember", glow=True, min_depth=40, sound="hiss"),
 E("bogling", "늪도깨비", 18, .8, .9, 1.7, [([.8, .7, .8], [0, .4, 0], "4f8f48", "squash"), ([.5, .2, .5], [0, .82, 0], "6b4a2c", "squash")]+eyes(.18, .5, -.41, "f8f0a0", .12), hostile=True, damage=2, weight=8, xp=4, biomes=["swamp", "forest"], hops=True, sound="squish"),
 E("golem", "흑요 골렘", 80, 1.3, 2.6, 1.5, [([1.1, 1.1, .7], [0, 1.6, 0], "1b1030"), ([.55, .5, .5], [0, 2.4, 0], "26183f", "head"), ([.4, 1.2, .4], [.78, 1.4, 0], "26183f", "arm_a"), ([.4, 1.2, .4], [-.78, 1.4, 0], "26183f", "arm_b"), ([.4, 1.05, .45], [.28, .52, 0], "130b22", "leg_a"), ([.4, 1.05, .45], [-.28, .52, 0], "130b22", "leg_b"), ([.3, .3, .06], [0, 1.7, -.36], "46c7de")]+eyes(.13, 2.42, -.26, "46f0ff", .1), hostile=True, damage=8, weight=0, xp=60, kb_resist=.8, sound="rumble")]
for e in ents:
    if e.get("hostile"): e.setdefault("biomes", [])
worldgen = {"trees": 1.0, "caves": 1.0, "height": 1.0, "ores": [
 dict(block="coal_ore", min=20, max=110, veins=14, size=9), dict(block="iron_ore", min=6, max=70, veins=10, size=6), dict(block="gold_ore", min=4, max=32, veins=4, size=5),
 dict(block="crystal_ore", min=3, max=18, veins=3, size=4), dict(block="ember_ore", min=3, max=30, veins=4, size=5), dict(block="gravel", min=10, max=80, veins=3, size=20), dict(block="dirt", min=30, max=90, veins=3, size=20)]}

def dump(n, d):
    with open(os.path.join(ROOT, "data", n), "w", encoding="utf-8") as f: json.dump(d, f, ensure_ascii=False, indent=1)
dump("blocks.json", blocks); dump("items.json", items); dump("recipes.json", rec); dump("tags.json", tags); dump("loot.json", loot); dump("entities.json", ents); dump("worldgen.json", worldgen)

# ---------------------------------------------------------------- validation + atlas
ids = {b["id"] for b in blocks} | {i["id"] for i in items}
for r_ in rec:
    assert r_["out"] in ids, r_
    for k in r_["in"]: assert (k[1:] in tags if k[0] == "#" else k in ids), r_
for t, es in loot.items():
    for e in es: assert e["item"] in ids, (t, e)
for b in blocks:
    t = b["tex"]
    for x in ([t] if isinstance(t, str) else t.values()): assert x in tiles, x
    if b.get("drop"): assert b["drop"] in ids, b
for i in items: assert i["id"] in tiles, i["id"]
names = list(tiles); cols = 16; rows = math.ceil(len(names)/cols)
atlas = Image.new("RGBA", (cols*S, rows*S))
for i, n in enumerate(names): atlas.paste(Image.fromarray(tiles[n], "RGBA"), (i % cols*S, i//cols*S))
atlas.save(os.path.join(ROOT, "assets/textures/atlas.png")); dump("atlas.json", dict(tile=S, columns=cols, names=names))

# icon: isometric obsidian cube with pig snout
def icon(sz, pad):
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0)); px = im.load(); c = sz/2; r = sz*(.5-pad)
    for y in range(sz):
        for x in range(sz):
            u, v = (x+.5-c)/r, (y+.5-c)/r
            a, b = u/.866, v
            if abs(u) <= .866 and abs(v)+abs(u)*.577 <= 1.0:
                if b < -abs(a)*-.0 - 0 and b <= -abs(u)*.577+0 and True and v+abs(u)*.577 <= 0: # top
                    p = (v+1)+u*.577; q = (v+1)-u*.577; t = tiles["obsidian"]; m = 1.5; tx, ty = int(p*16) % 16, int(q*16) % 16
                elif u < 0: t = tiles["obsidian_bricks"]; m = 1.15; tx = int((u+.866)/.866*16) % 16; ty = int((v-u*-.577)*16) % 16
                else: t = tiles["obsidian_bricks"]; m = .85; tx = int(u/.866*16) % 16; ty = int((v+u*.577)*16) % 16
                col = np.clip(t[ty, tx, :3]*m+18*m, 0, 255).astype(int)
                px[x, y] = (*map(int, col), 255)
    sn = Image.fromarray(tiles["piggy_charm"], "RGBA").resize((int(r*.95),)*2, Image.NEAREST); im.alpha_composite(sn, (int(c-r*.475), int(c-r*.35)))
    return im
icon(512, .04).save(os.path.join(ROOT, "assets/icon.png")); fg = icon(432, .2); fg.save(os.path.join(ROOT, "assets/icon_fg.png"))
bg = Image.new("RGBA", (432, 432), (58, 37, 96, 255)); bg.save(os.path.join(ROOT, "assets/icon_bg.png"))

# ---------------------------------------------------------------- sounds
SR = 22050
def save(name, d, vol=.6):
    d = np.asarray(d); d = d/(np.abs(d).max()+1e-9)*vol
    with wave.open(os.path.join(ROOT, "assets/sounds", name+".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((d*32767).astype("<i2").tobytes())
def T(s): return np.arange(int(SR*s))/SR
def lp(x, k): # one-pole low-pass
    y = np.empty_like(x); a = 0.
    for i, v in enumerate(x): a += k*(v-a); y[i] = a
    return y
for m, k, dec, tone in (("stone", .5, 28, 180), ("wood", .25, 24, 140), ("dirt", .15, 26, 70), ("grass", .6, 30, 0), ("sand", .8, 24, 0), ("snow", .35, 22, 0), ("wool", .08, 24, 60), ("glass", .95, 18, 2400)):
    for kind, l in (("step", .12), ("dig", .2)):
        for v in range(2):
            r = rng(m+kind+str(v)); t = T(l); x = lp(r.uniform(-1, 1, len(t)), k)*np.exp(-t*dec*(1 if kind == "dig" else 1.6))
            if tone: x = x/np.abs(x).max()+.5*np.sin(2*np.pi*tone*(1+v*.12)*t)*np.exp(-t*dec*1.4)
            save("%s_%s%d" % (kind, m, v), x, .5 if kind == "dig" else .22)
def sweep(f0, f1, l, dec=6, shape="sin", nz=0, vib=0):
    t = T(l); f = f0+(f1-f0)*t/l+vib*np.sin(2*np.pi*18*t); p = 2*np.pi*np.cumsum(f)/SR
    x = np.sin(p) if shape == "sin" else np.sign(np.sin(p))*.5+np.sin(p)*.5
    return (x+nz*rng(str(f0)).uniform(-1, 1, len(t)))*np.exp(-t*dec)*np.minimum(1, t*200)
save("click", sweep(900, 700, .06, 50), .3); save("pop", sweep(400, 900, .1, 22), .35); save("hurt", sweep(320, 150, .28, 9, "sq", .3), .5); save("eat", np.concatenate([sweep(200, 120, .09, 30, "sin", 1.5)]*3), .4); save("break_tool", sweep(1200, 200, .3, 10, "sq", .8), .5)
save("level", np.concatenate([sweep(f, f, .13, 8) for f in (523, 659, 784, 1047)]), .4); save("xp", sweep(1100, 1500, .12, 18), .25); save("splash", lp(rng("sp").uniform(-1, 1, int(SR*.5)), .3)*np.exp(-T(.5)*7)[:int(SR*.5)], .4); save("bow", sweep(500, 120, .2, 14, "sin", .4), .4); save("ember", sweep(260, 90, .45, 6, "sin", .9), .45)
save("door", np.concatenate([sweep(150, 260, .12, 9, "sq", .5), sweep(110, 90, .1, 25, "sin", .8)]), .35); save("chest", sweep(120, 240, .3, 7, "sq", .3), .3)
save("oink", np.concatenate([sweep(260, 170, .13, 6, "sq", .3, 30), sweep(220, 140, .16, 7, "sq", .3, 30)]), .35); save("moo", sweep(150, 105, .9, 1.8, "sq", .05, 4), .35); save("baa", sweep(330, 290, .6, 3, "sq", .05, 45), .3); save("cluck", np.concatenate([sweep(700, 500, .07, 20, "sq"), sweep(900, 600, .1, 18, "sq")]), .25)
save("hum", sweep(190, 230, .3, 5, "sq", 0, 6), .3); save("growl", sweep(95, 60, .8, 2.5, "sq", .5, 14), .45); save("hiss", lp(rng("hi").uniform(-1, 1, int(SR*.5)), .9)*np.exp(-T(.5)*5)[:int(SR*.5)], .3); save("squish", sweep(180, 420, .2, 12, "sin", .6, 40), .35); save("rumble", sweep(55, 38, 1.1, 2, "sq", .9), .5)
th = lp(rng("th").uniform(-1, 1, int(SR*2.6)), .05)*np.exp(-T(2.6)*1.6)[:int(SR*2.6)]; save("thunder", th, .8)
rn = lp(rng("rn").uniform(-1, 1, SR*3), .4); n = SR//4; w_ = np.linspace(0, 1, n); rn[:n] = rn[:n]*w_+rn[-n:]*(1-w_); save("rain", rn[:-n], .18)
def music(name, scale, bpm, seed, bars):
    r = rng(seed); beat = 60/bpm; L_ = int(SR*beat*4*bars); out = np.zeros(L_+SR*4)
    def note(f, at, l, a):
        t = T(l); x = (np.sin(2*np.pi*f*t)+.35*np.sin(4*np.pi*f*t)*np.exp(-t*2)+.12*np.sin(6*np.pi*f*t)*np.exp(-t*4))*np.exp(-t*1.4)*np.minimum(1, t*60)*a; i = int(at*SR); out[i:i+len(x)] += x[:len(out)-i]
    chords = [(0, 2, 4), (3, 5, 7), (4, 6, 8), (2, 4, 6)]
    f = lambda d: scale[d % len(scale)]*2**(d//len(scale))
    for b in range(bars):
        ch = chords[(b+int(b > bars/2)) % 4]
        for i, c in enumerate(ch): note(f(c)/2, b*4*beat+i*.04, 4, .35)
        for q in range(8):
            if r.random() < .5: note(f(int(r.choice(ch))+int(r.choice([0, 5, 5, 6]))), (b*4+q/2)*beat, 2.4, .3*r.uniform(.6, 1))
    d = .28*SR; i = int(d); out[i:] += .3*out[:-i]
    save(name, out, .4)
music("music_day", [261.6, 293.7, 329.6, 392, 440], 72, "a1", 16); music("music_night", [220, 261.6, 293.7, 329.6, 392], 56, "b2", 12)
print(len(blocks), "blocks", len(items), "items", len(rec), "recipes", len(names), "tiles")
