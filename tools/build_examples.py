#!/usr/bin/env python3
"""Generates the example add-ons / resource pack (examples/) and packs them into assets/examples/."""
import json, os, zipfile, io, shutil
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "examples"); OUT = os.path.join(ROOT, "assets/examples"); os.makedirs(OUT, exist_ok=True)

def hexc(h): return np.array([int(h[i:i+2], 16) for i in (0, 2, 4)], float)
def noise(seed, cols, w=None):
    r = np.random.default_rng(seed); c = np.array([hexc(x) for x in cols])
    im = np.zeros((16, 16, 4), np.uint8); im[..., :3] = c[r.choice(len(cols), (16, 16), p=w)]; im[..., 3] = 255
    return im
def art(rows, pal):
    im = np.zeros((16, 16, 4), np.uint8); off = (16-len(rows))//2
    for y, row in enumerate(rows):
        for x, ch in enumerate(row.ljust(16)):
            if ch in pal: im[y+off, x] = [*hexc(pal[ch]).astype(int), 255]
    return im
def write(name, files):
    d = os.path.join(SRC, name); shutil.rmtree(d, ignore_errors=True)
    for p, v in files.items():
        f = os.path.join(d, p); os.makedirs(os.path.dirname(f), exist_ok=True)
        if isinstance(v, np.ndarray): Image.fromarray(v, "RGBA").save(f)
        else: open(f, "w").write(v if isinstance(v, str) else json.dumps(v, ensure_ascii=False, indent=1))
    ext = "ocpack" if files["manifest.json"].get("type") == "resourcepack" else "ocaddon"
    with zipfile.ZipFile(os.path.join(OUT, f"{files['manifest.json']['id']}.{ext}"), "w", zipfile.ZIP_DEFLATED) as z:
        for p in sorted(files):
            zi = zipfile.ZipInfo(p, (2026, 1, 1, 0, 0, 0)); zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, open(os.path.join(d, p), "rb").read())

R = {"d": "7a1030", "r": "c8203c", "l": "f06070", "w": "ffd0d8", "s": "6a4a2c", "S": "8a6640"}
lamp = noise(4, ["e04858", "f07080", "ffb0b8"], [.4, .4, .2]); lamp[[0, 15], :] = [90, 20, 40, 255]; lamp[:, [0, 15]] = [90, 20, 40, 255]
brick = noise(5, ["a02038", "b02840", "8c1a30"]); brick[[3, 7, 11, 15], :] = [92, 40, 50, 255]
for y0, x0 in ((0, 7), (4, 3), (8, 7), (12, 3)): brick[y0:y0+3, [x0, (x0+8) % 16]] = [92, 40, 50, 255]
pol_side = noise(6, ["55505c", "605a68", "4a4650"]); pol_side[3:12, 3:13] = noise(7, ["2a2630", "322d3a"])[3:12, 3:13]
pol_front = pol_side.copy(); pol_front[5:10, 5:11] = lamp[5:10, 5:11]
gem = art(["     dddd", "    drlwrd", "   drllwrrd", "   drllrrrd", "   drrlrrdd", "    drrrrd", "     drrd", "      dd"], R)
dust = art(["      l", "    r rl", "   rlrrwr", "  drrlrrlrd", " ddrrdrrdrdd"], R)
pick = art(["    dddddd", "   drlllrrdd", "    dd SsdrrD", "       Ss drrd", "      Ss   drd", "     Ss     d", "    Ss", "   Ss", "  Ss", "  s"], R)
flower = art(["     rr rr", "    rllrllr", "     rlwlr", "    rllrllr", "     rr rr", "       g", "    g  g", "     ggg  g", "       ggg", "       g", "       g"], {**R, "g": "3c8a3a"})
O = "ruby_brick"
def room(y):
    if y == 0: return ["#########"]*9
    if y in (1, 2): return ["#########" if z in (0, 8) else "#.......#" for z in range(9)] if y == 2 else ["####.####"]+["#.......#"]*3+["#...C...#"]+["#.......#"]*3+["#########"]
    if y == 3: return ["#L#####L#"]+["#.......#"]*7+["#L#####L#"]
    k = y-3; return ["".join("#" if (min(x, z, 8-x, 8-z) == k-1) else (" " if min(x, z, 8-x, 8-z) < k-1 else ".") for x in range(9)) for z in range(9)]
write("ruby_frontier", {
 "manifest.json": {"id": "ruby_frontier", "name": "루비 개척지", "version": "1.1.0", "description": "루비 결정 블록, 도구, 연마기, 붉은 들판 바이옴, 루비 사원, 루비 여우를 추가하는 종합 예제", "author": "선돼지", "game_version": ">=0.2.0"},
 "blocks.json": [
  {"id": "ruby_brick", "name": "루비 벽돌", "hardness": 2.5, "tool": "pickaxe", "tier": 1, "sound": "stone", "category": "건축"},
  {"id": "ruby_lamp", "name": "루비 등불", "hardness": 1, "light": 14, "sound": "glass", "category": "건축"},
  {"id": "ruby_soil", "name": "붉은 흙", "hardness": .6, "tool": "shovel", "sound": "dirt", "category": "자연"},
  {"id": "ruby_bloom", "name": "루비꽃", "shape": "cross", "solid": False, "hardness": 0, "sound": "grass", "category": "자연"},
  {"id": "polisher", "name": "연마기", "tex": {"top": "polisher_side", "side": "polisher_side", "bottom": "polisher_side", "front": "polisher_front"}, "orient": "facing", "use": "machine", "machine": "polisher", "hardness": 3, "tool": "pickaxe", "tier": 1, "sound": "stone", "category": "기능", "desc": "루비 가루를 루비로 다듬는다"}],
 "items.json": [
  {"id": "ruby_dust", "name": "루비 가루", "category": "재료"}, {"id": "bright_ruby", "name": "빛나는 루비", "category": "재료"},
  {"id": "ruby_pick", "name": "개척자의 루비 곡괭이", "tool": "pickaxe", "tier": 4, "speed": 9, "damage": 5, "durability": 900, "stack": 1, "category": "도구", "mat": "ruby"}],
 "machines.json": {"polisher": {"name": "연마기", "inputs": 1, "fuel": True, "recipes": ["polisher"], "speed": 1}},
 "recipes.json": [
  {"out": "ruby_brick", "count": 8, "in": {"cobble": 8, "ruby_dust": 1}, "station": "workbench", "pattern": ["CCC", "CDC", "CCC"], "key": {"C": "cobble", "D": "ruby_dust"}},
  {"out": "ruby_lamp", "count": 2, "in": {"bright_ruby": 1, "torch": 1}, "station": "hand"},
  {"out": "ruby_dust", "count": 3, "in": {"ruby_bloom": 1}, "station": "hand"},
  {"out": "polisher", "in": {"stone": 5, "iron_ingot": 3}, "station": "workbench"},
  {"out": "bright_ruby", "in": {"ruby_dust": 2}, "station": "polisher", "time": 6},
  {"out": "ruby_pick", "in": {"bright_ruby": 3, "stick": 2}, "station": "workbench", "pattern": ["RRR", " S ", " S "], "key": {"R": "bright_ruby", "S": "stick"}}],
 "biomes.json": [{"id": "ruby_fields", "name": "루비 들판", "kind": "land", "t": .35, "h": -.1, "w": .35, "tint": [[1.3, .62, .6], [1.25, .6, .6], [1, 1, 1]], "top": "grass", "fill": "ruby_soil", "trees": [["maple", 2], ["oak", 1]], "tree_density": 4, "plants": [["tall_grass", 6], ["ruby_bloom", 2]], "plant_density": 22, "flowers": ["poppy", "ruby_bloom"], "flower_density": 4, "ambient": "petals_rare"}],
 "structures.json": [{"id": "ruby_temple", "name": "루비 사원", "place": "surface", "base": 1, "biomes": ["ruby_fields", "plains", "meadow", "savanna"], "weight": 12, "foundation": "ruby_brick", "loot": "temple", "entities": [["ruby_fox", 2, 1, 6]],
   "key": {"#": "ruby_brick", "L": "ruby_lamp", "C": "chest"}, "layers": [room(y) for y in range(8)]}],
 "entities.json": [{"id": "ruby_fox", "name": "루비 여우", "hp": 16, "width": .6, "height": .7, "speed": 3, "kind": "passive", "biomes": ["ruby_fields"], "weight": 6, "food": "ruby_bloom", "tame": "ruby_dust", "loot": "ruby_fox", "parts": [
   {"size": [.36, .32, .7], "pos": [0, .42, 0], "color": "c02038", "color2": "ffd0d8", "pat": "fur"}, {"size": [.34, .3, .3], "pos": [0, .6, -.45], "color": "c02038", "color2": "ffd0d8", "pat": "fur", "anim": "head"},
   {"size": [.14, .12, .16], "pos": [0, .53, -.66], "color": "ffe8ea", "anim": "head"}, {"size": [.06, .07, .02], "pos": [.09, .65, -.61], "color": "201018", "anim": "head"}, {"size": [.06, .07, .02], "pos": [-.09, .65, -.61], "color": "201018", "anim": "head"},
   {"size": [.1, .14, .05], "pos": [.11, .82, -.42], "color": "8a1028", "anim": "head"}, {"size": [.1, .14, .05], "pos": [-.11, .82, -.42], "color": "8a1028", "anim": "head"},
   {"size": [.1, .28, .1], "pos": [.12, .14, -.25], "color": "601020", "anim": "leg_a"}, {"size": [.1, .28, .1], "pos": [-.12, .14, -.25], "color": "601020", "anim": "leg_b"}, {"size": [.1, .28, .1], "pos": [.12, .14, .25], "color": "601020", "anim": "leg_b"}, {"size": [.1, .28, .1], "pos": [-.12, .14, .25], "color": "601020", "anim": "leg_a"},
   {"size": [.16, .16, .45], "pos": [0, .5, .55], "color": "d83048", "color2": "ffffff", "pat": "fur", "anim": "tail"}]}],
 "loot.json": {"ruby_fox": [{"item": "ruby_dust", "min": 1, "max": 2, "chance": .7}], "temple": [{"item": "ruby_dust", "min": 2, "max": 8, "chance": 1}, {"item": "bright_ruby", "min": 1, "max": 2, "chance": .4}, {"item": "bread", "min": 1, "max": 3, "chance": .6}]},
 "worldgen.json": {"ores": [{"block": "ruby_soil", "min": 30, "max": 60, "veins": 1, "size": 14}]},
 "textures/ruby_brick.png": brick, "textures/ruby_lamp.png": lamp, "textures/ruby_soil.png": noise(3, ["7a3a34", "8a463e", "682e2a"]), "textures/ruby_bloom.png": flower,
 "textures/polisher_side.png": pol_side, "textures/polisher_front.png": pol_front, "textures/ruby_dust.png": dust, "textures/bright_ruby.png": gem, "textures/ruby_pick.png": pick})

write("lucky_pig", {
 "manifest.json": {"id": "lucky_pig", "name": "행운의 돼지 방문", "version": "1.0.0", "description": "스크립트 예제: 접속 인사, 블록을 캘 때 가끔 보너스, 하루 한 번 돼지 방문", "author": "선돼지", "game_version": ">=0.2.0", "permissions": ["chat", "player", "entity", "world.read", "storage"]},
 "scripts/main.ocs": '''let bonus = ["coal", "iron_ingot", "bread"]

on player_join(e) {
  tell(e.player, "선돼지: 어서 와, " + e.player + "! 돌을 캐다 보면 좋은 일이 생길지도 몰라.")
}
on block_break(e) {
  if e.block == "stone" and random(1, 40) == 1 {
    let item = bonus[random(0, 2)]
    give(e.player, item, 1)
    tell(e.player, "행운의 돼지가 선물을 주었습니다!")
  }
}
on tick_second(e) {
  if load("last_day") != day() and time() > 0.2 {
    store("last_day", day())
    for p in players() {
      let c = player_pos(p)
      if c != null { spawn("pig", c[0] + 3, c[1] + 1, c[2]) }
    }
    broadcast("행운의 돼지가 찾아왔습니다!")
  }
}
'''})

# resource pack: smooth 32x32 re-interpretation of common natural tiles
atlas = np.array(Image.open(os.path.join(ROOT, "assets/textures/atlas.png")).convert("RGBA")); meta = json.load(open(os.path.join(ROOT, "data/atlas.json")))
tiles = {}
for n in ["grass_top", "dirt", "stone", "cobble", "sand", "gravel", "oak_planks", "oak_log_side", "oak_log", "oak_log_top", "birch_planks", "spruce_planks", "stone_bricks", "bricks", "snow", "ice", "sandstone", "clay", "obsidian", "glass"]:
    if n not in meta["names"]: continue
    i = meta["names"].index(n); y, x = i//meta["columns"]*16, i % meta["columns"]*16; t = atlas[y:y+16, x:x+16].astype(float)
    big = np.array(Image.fromarray(np.tile(t, (3, 3, 1)).astype(np.uint8), "RGBA").resize((96, 96), Image.BICUBIC))[32:64, 32:64].astype(float)
    rgb = big[..., :3]; g = rgb.mean(-1, keepdims=True); rgb = np.clip((g+(rgb-g)*.85)*.8+52, 0, 255)
    a = np.repeat(np.repeat(t[..., 3], 2, 0), 2, 1); tiles[f"textures/{n}.png"] = np.dstack([rgb, a]).astype(np.uint8)
write("pastel_32", {"manifest.json": {"id": "pastel_32", "type": "resourcepack", "name": "파스텔 32", "version": "1.0.0", "description": "기본 블록을 부드러운 32×32 파스텔 톤으로 바꾸는 예제 리소스팩", "author": "선돼지"}, **tiles})

# resource pack: every tile at 32x32 - edge-preserving Scale2x plus a fine per-texel grain
def scale2x(t):
    B, D, F, H = np.roll(t, 1, 0), np.roll(t, 1, 1), np.roll(t, -1, 1), np.roll(t, -1, 0)
    if (t[..., 3] == 0).any(): B[0], D[:, 0], F[:, -1], H[-1] = t[0], t[:, 0], t[:, -1], t[-1]      # plants and sprites do not wrap around
    eq = lambda a, b: (a == b).all(-1)[..., None]
    ok = ~eq(B, H) & ~eq(D, F); o = np.zeros((32, 32, 4), np.uint8)
    o[::2, ::2] = np.where(ok & eq(D, B), D, t); o[::2, 1::2] = np.where(ok & eq(B, F), F, t); o[1::2, ::2] = np.where(ok & eq(D, H), D, t); o[1::2, 1::2] = np.where(ok & eq(H, F), F, t); return o
hd = {}; gr = np.random.default_rng(32)
for i, n in enumerate(meta["names"]):
    y, x = i//meta["columns"]*16, i % meta["columns"]*16; t = atlas[y:y+16, x:x+16]; o = scale2x(t).astype(float); lum = o[..., :3].mean(-1)
    relief = np.clip(lum-np.roll(np.roll(lum, 1, 0), 1, 1), -40, 40)[..., None]*.18; o[..., :3] = np.clip(o[..., :3]+relief+gr.normal(0, 3.2, (32, 32, 1)), 0, 255); hd[f"textures/{n}.png"] = o.astype(np.uint8)
write("sharp_32", {"manifest.json": {"id": "sharp_32", "type": "resourcepack", "name": "선명한 32", "version": "1.0.0", "description": "모든 블록을 32×32로 다듬은 고해상도 리소스팩 (메모리를 4배 사용)", "author": "선돼지"}, **hd})
print("examples built:", {f: os.path.getsize(os.path.join(OUT, f)) for f in sorted(os.listdir(OUT))}, "pack tiles", len(tiles))
