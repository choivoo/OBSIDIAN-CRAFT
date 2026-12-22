"""Procedural pixel-art toolkit used by the expansion modules (all art is original)."""
import colorsys, math, zlib
import numpy as np
from .base import tiles, rng, hexc, blank, noise, paint, S, smooth, outlined

def hx(c): return "%02x%02x%02x" % tuple(int(max(0, min(255, round(v)))) for v in c)
def mul(h, k): return hx(hexc(h) * k)
def mix(a, b, t): return hx(hexc(a) * (1-t) + hexc(b) * t)
def pal(h, n=4, lo=.80, hi=1.14, warm=.04):
    """Tone ramp with a slight hue shift: shadows cooler, lights warmer."""
    out = []
    for i in range(n):
        k = lo + (hi-lo) * i / (n-1); c = hexc(h) * k; w = (k-1) * warm * 255
        out.append(hx(c + np.array([w, w*.4, -w])))
    return out
def px(im, y, x, c, a=255):
    if 0 <= y < S and 0 <= x < S: im[y, x] = [*hexc(c), a]
def rect(im, y0, x0, y1, x1, c, a=255): im[max(0, y0):y1, max(0, x0):x1] = [*hexc(c), a]
def frame(im, dark, light=None):
    im[[0, -1], :, :3] = hexc(dark); im[:, [0, -1], :3] = hexc(dark)
    if light: im[1, 1:-1, :3] = im[1, 1:-1, :3]*.4 + hexc(light)*.6; im[1:-1, 1, :3] = im[1:-1, 1, :3]*.4 + hexc(light)*.6
def shade(im, k): im[..., :3] = np.clip(im[..., :3].astype(float)*k, 0, 255).astype(np.uint8); return im
def put(name, im): tiles[name] = im; return im
def cp(name): return tiles[name].copy()
def avg(name): im = tiles[name]; m = im[..., 3] > 0; return hx(im[m][:, :3].mean(0))

# --------------------------------------------------- derived masonry
def polished(name, src):
    b = cp(src); f = b[..., :3].astype(float); m = f.mean((0, 1)); b[..., :3] = np.clip(m + (f-m)*.45, 0, 255)
    a = avg(src); frame(b, mul(a, .78), mul(a, 1.2)); put(name, b)
def brick(name, src, bw=8, bh=4, dark=.62):
    b = cp(src); a = avg(src); r = rng(name)
    for y in range(S):
        off = (y//bh % 2)*(bw//2)
        for x in range(S):
            k = 1 + ((zlib.crc32(b"%d%d" % (y//bh, (x+off)//bw)) % 100)/100-.5)*.16
            v = b[y, x, :3]*k
            if y % bh == bh-1 or (x+off) % bw == bw-1: v = hexc(mul(a, dark))
            elif y % bh == 0: v = v*1.1
            b[y, x, :3] = np.clip(v, 0, 255)
    put(name, b)
def tile4(name, src):
    b = cp(src); a = avg(src)
    for y in range(S):
        for x in range(S):
            q = ((y//8)+(x//8)) % 2; k = 1.1 if q else .92
            v = b[y, x, :3]*k
            if y % 8 == 7 or x % 8 == 7: v = hexc(mul(a, .66))
            b[y, x, :3] = np.clip(v, 0, 255)
    put(name, b)
def pillar(name, src):
    b = cp(src); a = avg(src)
    for x in range(S): b[:, x, :3] = np.clip(b[:, x, :3]*(1.14 if x % 4 == 1 else (.76 if x % 4 == 3 else 1)), 0, 255)
    rect_rows = [0, 15]; b[rect_rows, :, :3] = hexc(mul(a, .7)); b[[1, 14], :, :3] = hexc(mul(a, 1.18)); put(name, b)
    t = cp(src); frame(t, mul(a, .75), mul(a, 1.15)); t[4:12, 4:12, :3] = hexc(mul(a, .82)); t[5:11, 5:11, :3] = hexc(mul(a, 1.08)); put(name+"_top", t)
GLYPHS = [["..XXXX..", ".X....X.", "X..XX..X", "X.X..X.X", "X.X..X.X", "X..XX..X", ".X....X.", "..XXXX.."], ["X..XX..X", ".X.XX.X.", "..XXXX..", "XXX..XXX", "XXX..XXX", "..XXXX..", ".X.XX.X.", "X..XX..X"],
          ["XXXXXXXX", "X......X", "X.XXXX.X", "X.X..X.X", "X.X.XX.X", "X.X....X", "X.XXXXXX", "X......."], ["...XX...", "..X..X..", ".X.XX.X.", "X.X..X.X", "X.X..X.X", ".X.XX.X.", "..X..X..", "...XX..."]]
def chiseled(name, src):
    polished(name, src); b = tiles[name]; a = avg(src); g = GLYPHS[zlib.crc32(name.encode()) % len(GLYPHS)]
    for y in range(8):
        for x in range(8):
            if g[y][x] == "X": b[4+y, 4+x, :3] = hexc(mul(a, .62)); 
            elif y and g[y-1][x] == "X": b[4+y, 4+x, :3] = hexc(mul(a, 1.22))
def cracked(name, src):
    b = cp(src); a = avg(src); r = rng(name)
    for _ in range(4):
        y, x = r.integers(0, S, 2)
        for _ in range(8): px(b, y % S, x % S, mul(a, .48)); y += r.integers(0, 2); x += r.integers(-1, 2)
    put(name, b)
def mossy(name, src, col="5c8038"):
    b = cp(src); m = smooth(rng(name), 5) + rng(name+"g").random((S, S))*.3
    p = pal(col, 3); sel = m > np.quantile(m, .6)
    for y, x in np.argwhere(sel): b[y, x, :3] = hexc(p[int(m[y, x]*10) % 3])
    put(name, b)
def strata(name, colors):
    r = rng(name); im = blank(); y = 0; i = 0
    while y < S:
        h = int(r.integers(1, 4)); c = pal(colors[i % len(colors)], 3)
        for k in range(h):
            if y+k < S:
                for x in range(S): px(im, y+k, x, c[int(r.integers(0, 3))])
        y += h; i += 1
    put(name, im)
def speckle(name, base, dots, n=26, grain=.4, cells=5):
    noise(name, pal(base), cells, grain); r = rng(name+"s")
    for _ in range(n): px(tiles[name], int(r.integers(0, S)), int(r.integers(0, S)), dots[int(r.integers(0, len(dots)))])
def veins(name, base, vein, n=3):
    noise(name, pal(base, 4, .92, 1.06), 4, .25); r = rng(name+"v")
    for _ in range(n):
        x = float(r.integers(0, S)); d = r.uniform(-.8, .8)
        for y in range(S): px(tiles[name], y, int(x) % S, vein if r.random() < .75 else mix(base, vein, .5)); x += d + r.uniform(-.7, .7)

# --------------------------------------------------- wood products
def wood_set(n, bark, wood):
    a, w = avg(n+"_log"), avg(n+"_planks")
    s = blank(); r = rng(n+"strip"); cols = np.convolve(r.random(S+2), np.ones(3)/3, "valid"); p = pal(wood[1], 4, .88, 1.1)
    for x in range(S):
        for y in range(S): px(s, y, x, p[int(np.clip((cols[x]+r.random()*.12)*4, 0, 3))])
    put(n+"_stripped", s); t = cp(n+"_log_top"); t[[0, -1], :, :3] = hexc(p[0]); t[:, [0, -1], :3] = hexc(p[0]); put(n+"_stripped_top", t)
    pn = cp(n+"_planks"); d, l = mul(w, .62), mul(w, 1.18)
    panel = pn.copy(); frame(panel, d, l); rect(panel, 3, 3, 13, 13, d); panel[4:12, 4:12] = shade(pn.copy(), 1.08)[4:12, 4:12]; put(n+"_panel", panel)
    mos = pn.copy()
    for y in range(S):
        for x in range(S):
            if ((x//4)+(y//4)) % 2: mos[y, x, :3] = mos[y, x, :3]*.84
            if y % 4 == 3 or x % 4 == 3: mos[y, x, :3] = hexc(d)
    put(n+"_mosaic", mos)
    lo = pn.copy(); frame(lo, d); up = lo.copy(); rect(lo, 3, 3, 13, 7, d); rect(lo, 3, 9, 13, 13, d); lo[4:12, 4:6] = pn[4:12, 4:6]; lo[4:12, 10:12] = pn[4:12, 10:12]
    rect(lo, 7, 13, 9, 14, "d9c15a")
    k = zlib.crc32(n.encode()) % 3
    if k == 0: up[3:8, 3:7] = up[3:8, 9:13] = [190, 225, 240, 255]; up[5, 3:13, :3] = hexc(d)
    elif k == 1: rect(up, 3, 3, 13, 13, d); up[4:12:2, 4:12] = pn[4:12:2, 4:12]
    else: up[3:9, 5:11] = [190, 225, 240, 255]; up[3:9, 7:9, :3] = hexc(d); rect(up, 11, 4, 12, 12, d)
    put(n+"_door", lo); put(n+"_door_up", up)
    td = pn.copy(); frame(td, d, l); 
    for y in (4, 8, 12): td[y, 2:14, :3] = hexc(d)
    if k: td[2:14, 8, :3] = hexc(d)
    put(n+"_trapdoor", td)
    sg = pn.copy(); frame(sg, d); put(n+"_sign", sg)
    lad = blank(); rect(lad, 0, 2, 16, 4, mul(w, .8)); rect(lad, 0, 12, 16, 14, mul(w, .8))
    for y in (2, 6, 10, 14): rect(lad, y-1, 2, y+1, 14, w); rect(lad, y, 3, y+1, 13, d)
    put(n+"_ladder", lad)
    cr = pn.copy(); frame(cr, d)
    for i in range(2, 14): cr[i, i, :3] = hexc(d); cr[i, 15-i, :3] = hexc(d)
    put(n+"_crate", cr)
    ba = pn.copy()
    for x in range(S): ba[:, x, :3] = ba[:, x, :3]*(1.08-abs(x-7.5)*.035)
    ba[:, ::4, :3] = hexc(d); ba[[2, 3, 12, 13], :, :3] = hexc("6d737b"); put(n+"_barrel", ba)
    bt = cp(n+"_log_top"); bt[[0, 15], :, :3] = hexc("6d737b"); bt[:, [0, 15], :3] = hexc("6d737b"); bt[1:15, 5, :3] = hexc(d); bt[1:15, 10, :3] = hexc(d); put(n+"_barrel_top", bt)
    sh = pn.copy(); rect(sh, 1, 1, 7, 15, mul(w, .4)); rect(sh, 9, 1, 15, 15, mul(w, .4)); r = rng(n+"books")
    for y0 in (1, 9):
        x = 2
        while x < 14:
            c = ["a8423a", "3d6db0", "4f9950", "d0a33a", "7a4a9c", "c8c0ac"][int(r.integers(0, 6))]; bw = int(r.integers(1, 3)); h = int(r.integers(4, 6)); rect(sh, y0+6-h, x, y0+6, min(14, x+bw), c); x += bw + int(r.random() < .2)
    put(n+"_shelf", sh)
    dr = pn.copy(); frame(dr, d); rect(dr, 7, 1, 8, 15, d); 
    for y in (4, 11): rect(dr, y, 6, y+1, 10, "d9c15a")
    put(n+"_drawer", dr)

# --------------------------------------------------- metals
def plate(name, c):
    noise(name, pal(c, 3, .94, 1.06), 3, .12); b = tiles[name]; frame(b, mul(c, .68), mul(c, 1.2))
    for y, x in ((2, 2), (2, 13), (13, 2), (13, 13)): px(b, y, x, mul(c, .55)); px(b, y-1, x-1, mul(c, 1.25))
def cutplate(name, c):
    noise(name, pal(c, 3, .94, 1.06), 3, .12); b = tiles[name]
    b[[7, 15], :, :3] = hexc(mul(c, .66)); b[:, [7, 15], :3] = hexc(mul(c, .66)); b[[0, 8], :, :3] = hexc(mul(c, 1.16))
def grate(name, c):
    b = blank()
    for y in range(S):
        for x in range(S):
            if y % 4 < 2 or x % 4 < 2: px(b, y, x, mul(c, 1.12 if y % 4 == 0 or x % 4 == 0 else .82))
    put(name, b)
def bars(name, c):
    b = blank()
    for x in (1, 5, 9, 13): rect(b, 0, x, 16, x+1, mul(c, 1.1)); rect(b, 0, x+1, 16, x+2, mul(c, .7))
    for y in (2, 12): rect(b, y, 0, y+1, 16, c); rect(b, y+1, 0, y+2, 16, mul(c, .65))
    put(name, b)
def chain(name, c):
    b = blank()
    for y in range(S):
        k = y % 6
        if k in (0, 3): rect(b, y, 7, y+1, 9, c)
        elif k in (1, 2): px(b, y, 6, mul(c, 1.15)); px(b, y, 9, mul(c, .7))
        else: rect(b, y, 7, y+1, 8, mul(c, .8)); rect(b, y, 8, y+1, 9, mul(c, 1.1))
    put(name, b)
def metal_door(n, c):
    noise(n+"_door", pal(c, 3, .94, 1.06), 3, .12); b = tiles[n+"_door"]; frame(b, mul(c, .6), mul(c, 1.2)); u = b.copy()
    rect(b, 4, 3, 5, 13, mul(c, .65)); rect(b, 10, 3, 11, 13, mul(c, .65)); rect(b, 6, 12, 9, 14, "3a3d49"); rect(u, 3, 3, 9, 13, mul(c, .5))
    for x in (5, 8, 11): rect(u, 3, x, 9, x+1, mul(c, 1.05))
    rect(u, 11, 3, 12, 13, mul(c, .65)); put(n+"_door_up", u)
def lantern(name, c, glow):
    b = blank(); b[...] = [*hexc(glow), 255]; rect(b, 6, 6, 10, 10, mix(glow, "ffffff", .6)); d = mul(c, .7)
    rect(b, 0, 0, 3, 16, c); rect(b, 13, 0, 16, 16, c); rect(b, 0, 0, 16, 3, c); rect(b, 0, 13, 16, 16, c); rect(b, 2, 2, 3, 14, d); rect(b, 13, 2, 14, 14, d); rect(b, 3, 7, 13, 9, mix(c, glow, .4)); put(name, b)
def ore2(name, base, colors, shape=0):
    b = cp(base); r = rng(name); p = [hexc(c) for c in colors]
    forms = [((0,0,2),(1,0,1),(0,1,1),(-1,0,0),(0,-1,2),(1,1,0)), ((0,0,2),(0,-1,2),(0,1,1),(0,2,0),(1,1,1)), ((0,0,1),(1,0,2),(2,0,2),(-1,0,0),(3,0,1)), ((0,0,2),(1,1,1),(-1,1,1),(1,-1,1),(-1,-1,0)), ((0,0,2),(1,0,1),(0,1,1),(1,1,0))][shape % 5]
    for cx, cy in ((3, 3), (11, 4), (6, 8), (13, 11), (3, 12), (9, 13)):
        cx += int(r.integers(-1, 2)); cy += int(r.integers(-1, 2))
        for dx, dy, c in forms: b[(cy+dy) % S, (cx+dx) % S, :3] = p[c]
    put(name, b)
def gemblock(name, c):
    noise(name, pal(c, 4, .8, 1.25), 3, .1); b = tiles[name]; frame(b, mul(c, .6), mix(c, "ffffff", .5))
    for i in range(3, 13): px(b, i, 15-i, mix(c, "ffffff", .35)); 
    for i in range(5, 11): px(b, i, 13-i+3, mix(c, "ffffff", .6))
def cluster(name, c):
    b = blank()
    for x0, h, w, lean in ((3, 6, 2, -.12), (6, 11, 3, 0), (10, 8, 3, .12), (13, 4, 1, .2), (1, 3, 1, -.2)):
        for y in range(h):
            for w_ in range(w if y < h-2 else 1): px(b, 15-y, int(x0+w_+y*lean), [mul(c, .75), c, mix(c, "ffffff", .55)][(w_+(y > h-3)) % 3])
    put(name, b)

# --------------------------------------------------- plants
def flower(name, head, center, form=0, stem="4c8f3c", h=9):
    b = blank(); r = rng(name); x = 8
    for y in range(15, 15-h, -1): px(b, y, x, mul(stem, .8+(y % 3)*.12)); x += int(r.random() < .15)*int(r.choice([-1, 1]))
    for dy, s in ((12, -1), (10, 1)):
        px(b, dy, 8+s, stem); px(b, dy-1, 8+2*s, mul(stem, 1.15))
    y0 = 15-h; hd, lt, dk = head, mix(head, "ffffff", .3), mul(head, .74)
    F = [[".LH.", "LCCH", "HCCD", ".HD."], [".L.L.", "LHHHD", ".HCH.", "LHHHD", ".D.D."], ["LLH", "LHH", "HHD", ".D."], ["L.H.D", "HHHHD", "HHCHD", ".HHD."], [".L.", "LCH", ".H.", "LCD", ".H.", "HCD"], ["..L..", ".LHH.", "LHCHD", ".HHD.", "..D.."], ["LHHHHD", "LHCCHD", ".HHHD."], ["L...D", ".L.D.", "..C..", ".H.D.", "H...D"]][form % 8]
    for i, row in enumerate(F):
        for j, c in enumerate(row):
            if c != ".": px(b, y0-len(F)//2+i, x-len(row)//2+j, {"L": lt, "H": hd, "D": dk, "C": center}[c])
    put(name, b)
def bush(name, leaf, berry=None, dens=.8):
    b = blank(); r = rng(name); p = pal(leaf, 4, .7, 1.2)
    for y in range(3, 16):
        half = 7.5*math.sin((y-1)/15*math.pi*.62)
        for x in range(S):
            if abs(x-7.5) < half and r.random() < dens: px(b, y, x, p[int(r.integers(0, 4))])
    if berry:
        for _ in range(8):
            y, x = int(r.integers(5, 14)), int(r.integers(3, 13)); px(b, y, x, berry); px(b, y-1, x, mix(berry, "ffffff", .45))
    put(name, b)
def shroom(name, cap, spot, stem="e0d8c8", tall=6, w=4):
    b = blank()
    for y in range(15, 15-tall, -1): px(b, y, 7, stem); px(b, y, 8, mul(stem, .82))
    t = 15-tall
    for i in range(4):
        ww = [w-2, w-1, w, w][i]
        for x in range(8-ww, 8+ww): px(b, t-3+i, x, mix(cap, "ffffff", .18) if i == 0 else (cap if i < 3 else mul(cap, .72)))
    for y, x in ((t-2, 6), (t-1, 9), (t-1, 5)): px(b, y, x, spot)
    put(name, b)
def blades(name, col, dens=1, hmin=5, hmax=13, tip=None):
    b = blank(); r = rng(name)
    for x in range(1, 15, 1 if dens else 2):
        h = int(r.integers(hmin, hmax)); cx = float(x); lean = r.uniform(-.25, .25)
        for y in range(h): px(b, 15-y, int(cx) % S, tip if tip and y > h-3 else mul(col, .75+.4*y/h)); cx += lean
    put(name, b)
def crop(name, leaf, fruit, form):
    """4 growth stages. form: 0 grain, 1 root, 2 fruit bush, 3 vine/pole, 4 leafy head"""
    for s in range(4):
        b = blank(); r = rng(name); h = [4, 7, 10, 13][s]
        if form == 0:
            for x in range(1, 15, 2):
                for y in range(h-(x % 3)): px(b, 15-y, x+(y > 8), mix(leaf, fruit, s/3*.6) if y < h-4 else (fruit if s > 1 else leaf))
                if s == 3: px(b, 15-h+2, x+2, fruit); px(b, 15-h+4, x, mul(fruit, .8))
        elif form == 1:
            for x0 in (3, 8, 13):
                for k in range(3):
                    cx = x0
                    for y in range(max(2, h-4-k)): px(b, 15-y, int(cx), mul(leaf, .8+.06*y)); cx += (k-1)*.35
                if s == 3: rect(b, 14, x0-1, 16, x0+1, fruit); px(b, 14, x0-1, mix(fruit, "ffffff", .4))
        elif form == 4:
            for x0 in (4, 11):
                w = [1, 2, 3, 3][s]
                for y in range(w*2):
                    for x in range(-w, w+1):
                        if abs(x) <= w-abs(y-w)*.5: px(b, 15-y, x0+x, mix(leaf, fruit, .8 if s > 1 and abs(x) < w-1 and y > 1 else 0) if (x+y) % 3 else mul(leaf, .8))
        else:
            for x0 in ((4, 11) if form == 2 else (3, 8, 12)):
                cx = x0
                for y in range(h):
                    px(b, 15-y, int(cx), mul(leaf, .7)); 
                    if y > 1 and r.random() < .75: px(b, 15-y, int(cx)-1, leaf); px(b, 15-y, int(cx)+1, mul(leaf, 1.15))
                    cx += r.uniform(-.3, .3)
                if s >= 2:
                    for q in range(3):
                        y = 13-q*3-(x0 % 2); c = fruit if s == 3 else mix(leaf, fruit, .35); rect(b, y, x0+(q % 2)*2-1, y+2, x0+(q % 2)*2+1, c); px(b, y, x0+(q % 2)*2-1, mix(c, "ffffff", .4))
        put("%s_%d" % (name, s), b)

# --------------------------------------------------- item sprites from templates
def draw(name, rows, colors, outline=True, base=None):
    im = blank() if base is None else cp(base); oy = (S-len(rows))//2; ox = (S-max(map(len, rows)))//2
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in colors: px(im, y+oy, x+ox, colors[c])
    tiles[name] = im
    if outline: outlined(name)
    return tiles[name]
def ramp(c, extra=None):
    d = {"a": mul(c, .62), "b": mul(c, .82), "c": c, "d": mix(c, "ffffff", .28), "e": mix(c, "ffffff", .62)}
    if extra: d.update(extra)
    return d
