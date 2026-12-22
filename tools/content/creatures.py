"""Creatures: archetype box models with pixel-pattern skins, behaviour data and drops."""
from .items2 import *
from .items2 import _ids

PATTERNS = ["plain", "fur", "spots", "stripes", "scales", "wool", "plates", "cloth", "stone", "feather", "glow", "patch"]
def pattern_sheet():
    """12 greyscale/mask tiles: R = brightness, G = blend towards the second colour."""
    im = np.zeros((16, 16*len(PATTERNS), 4), np.uint8); im[..., 3] = 255
    for k, n in enumerate(PATTERNS):
        r = rng("pat"+n); t = np.ones((16, 16)); m = np.zeros((16, 16)); g = r.random((16, 16)); s4 = smooth(rng("ps"+n), 4)
        Y, X = np.mgrid[0:16, 0:16]
        if n == "plain": t = .94+.1*g
        if n == "fur": t = .8+.26*g*(1-.4*(Y % 4 == 3)); m = (g > .9)*.3
        if n == "spots": t = .93+.1*g; m = (s4 > np.quantile(s4, .72))*1.
        if n == "stripes": t = .93+.1*g; m = (((X+(Y//3 % 2)) % 5) < 2)*1.
        if n == "scales": t = .82+.24*(((X+(Y//2 % 2)*2) % 4) > 0)*(Y % 2 == 0)+.06*g; m = (g > .85)*.6
        if n == "wool": t = .82+.2*(s4 > .5)+.08*g
        if n == "plates": t = np.where((X % 8 == 7) | (Y % 8 == 7), .62, 1.)*(.94+.08*g); m = ((X % 8 == 1) & (Y % 8 == 1))*.8
        if n == "cloth": t = .9+.12*((X+Y) % 2); m = ((Y % 8 == 6))*1.
        if n == "stone": t = .72+.34*s4+.08*g; m = (g > .93)*1.
        if n == "feather": t = .84+.18*((X+Y % 4) % 3 > 0)+.05*g; m = ((Y % 5 == 4) & (X % 2 == 0))*.7
        if n == "glow": t = .9+.25*s4; m = (s4 > .62)*.7
        if n == "patch": t = .92+.1*g; m = (s4 > np.quantile(s4, .55))*1.
        im[:, k*16:k*16+16, 0] = np.clip(t*200, 0, 255); im[:, k*16:k*16+16, 1] = np.clip(m*255, 0, 255)
    return im

ents = {e["id"]: e for e in base.ents}
def P_(sz, pos, col, anim="", pat="plain", c2=None):
    d = dict(size=[round(float(v), 3) for v in sz], pos=[round(float(v), 3) for v in pos], color=col, anim=anim, pat=pat)
    if c2: d["color2"] = c2
    return d
def eye(x, y, z, c="1a1a20", s=.07, white=True):
    o = []
    for q in (1, -1):
        if white: o.append(P_([s*1.7, s*1.3, .02], [q*(x+s*.3), y, z], "f4f4f0", "head"))
        o.append(P_([s, s*1.3, .03], [q*x, y, z-.005], c, "head"))
    return o
def quadr(c, c2, pat, bw=.6, bh=.5, bl=.9, lh=.3, hs=(.44, .42, .42), snout=None, sc=None, legc=None, legw=.17, ear=None, tail=None, horn=None, neck=0, e="1a1a20", mane=None, extra=()):
    lx, lz = bw/2-legw/2, bl/2-legw*.7; o = [P_([bw, bh, bl], [0, lh+bh/2, 0], c, "", pat, c2)]
    for sx in (1, -1):
        for sz in (1, -1): o += [P_([legw, lh, legw], [sx*lx, lh/2, sz*lz], legc or mul(c, .8), "leg_a" if sx*sz > 0 else "leg_b", pat, c2)]
    hy = lh+bh*.85+neck; hz = -bl/2-hs[2]*.35
    if neck: o.append(P_([bw*.4, neck+.2, bw*.4], [0, lh+bh*.7+neck/2, -bl/2+.02], c, "", pat, c2))
    o.append(P_(hs, [0, hy, hz], c, "head", pat, c2)); fz = hz-hs[2]/2
    if snout: o.append(P_(snout, [0, hy-hs[1]*.2, fz-snout[2]/2], sc or c2, "head")); o.append(P_([snout[0]*.5, .05, .02], [0, hy-hs[1]*.14, fz-snout[2]-.005], mul(sc or c2, .4), "head"))
    o += eye(hs[0]*.3, hy+hs[1]*.12, fz-.005, e, .06)
    if ear:
        for q in (1, -1): o.append(P_(ear, [q*(hs[0]/2-ear[0]*.3), hy+hs[1]/2+ear[1]*.4, hz+.04], c2, "head", pat))
    if tail: o.append(P_(tail, [0, lh+bh*.8-tail[1]*.2, bl/2+tail[2]/2], c2, "tail", pat, c))
    if horn == "straight":
        for q in (1, -1): o.append(P_([.07, .26, .07], [q*hs[0]*.36, hy+hs[1]/2+.12, hz], "e8dcc0", "head"))
    if horn == "curl":
        for q in (1, -1): o += [P_([.1, .1, .28], [q*(hs[0]/2+.05), hy+.12, hz+.05], "c8b48c", "head", "stripes", "8a7450"), P_([.1, .22, .1], [q*(hs[0]/2+.05), hy-.02, hz+.18], "c8b48c", "head", "stripes", "8a7450")]
    if horn == "antler":
        for q in (1, -1): o += [P_([.05, .36, .05], [q*.13, hy+hs[1]/2+.18, hz], "a8845c", "head"), P_([.22, .05, .05], [q*.22, hy+hs[1]/2+.2, hz], "a8845c", "head"), P_([.05, .16, .05], [q*.32, hy+hs[1]/2+.28, hz], "a8845c", "head")]
    if horn == "tusk":
        for q in (1, -1): o.append(P_([.05, .05, .2], [q*.16, hy-hs[1]*.3, fz-.1], "f0ead8", "head"))
    if mane: o.append(P_([hs[0]+.16, hs[1]+.16, .16], [0, hy, hz+hs[2]*.35], mane, "head", "fur", mul(mane, .7)))
    return o+list(extra)
def biped(skin, shirt, pants, pat="cloth", c2="d0c090", h=1.8, w=1.0, hat=None, e="1a1a20", robe=False, nose=None, armsfwd=False, spat="plain", extra=()):
    k = h/1.8; o = [P_([.5*w, .74*k, .28*w], [0, 1.05*k, 0], shirt, "", pat, c2), P_([.44, .44, .44], [0, 1.64*k, 0], skin, "head", spat, mul(skin, .8))]
    if robe: o.append(P_([.54*w, .62*k, .34*w], [0, .42*k, 0], mul(shirt, .85), "", pat, c2))
    for q, a, l in ((1, "arm_a", "leg_a"), (-1, "arm_b", "leg_b")):
        o.append(P_([.17*w, .7*k, .2*w], [q*(.25*w+.09*w), 1.05*k, -.12 if armsfwd else 0], mul(shirt, .88), a, pat, c2)); o.append(P_([.17*w, .13, .2*w], [q*(.25*w+.09*w), .66*k, -.12 if armsfwd else 0], skin, a))
        o.append(P_([.2*w, .68*k, .22*w], [q*.12*w, .34*k, 0], pants, l, "plain", c2))
    if nose: o.append(P_([.1, .16, .1], [0, 1.58*k, -.26], nose, "head"))
    o += eye(.11, 1.68*k, -.225, e, .06, e == "1a1a20")
    if hat == "straw": o += [P_([.76, .05, .76], [0, 1.87*k, 0], "d8b858", "head", "stripes", "b89438"), P_([.4, .14, .4], [0, 1.95*k, 0], "d8b858", "head", "stripes", "b89438")]
    elif hat == "gat": o += [P_([.8, .04, .8], [0, 1.87*k, 0], "1c1c22", "head"), P_([.36, .26, .36], [0, 2.0*k, 0], "24242c", "head")]
    elif hat == "helm": o += [P_([.5, .26, .5], [0, 1.8*k, 0], "9aa4b0", "head", "plates", "6a7480"), P_([.06, .2, .06], [0, 1.99*k, 0], "c83030", "head")]
    elif hat == "hood": o += [P_([.52, .5, .5], [0, 1.68*k, .05], mul(shirt, .75), "head", "cloth", c2)]
    elif hat == "wizard": o += [P_([.62, .05, .62], [0, 1.87*k, 0], mul(shirt, .7), "head"), P_([.36, .24, .36], [0, 2.0*k, 0], shirt, "head", "cloth", c2), P_([.2, .24, .2], [.04, 2.2*k, 0], shirt, "head", "cloth", c2)]
    elif hat == "crown": o += [P_([.48, .1, .48], [0, 1.88*k, 0], "f3c53c", "head")]+[P_([.08, .12, .08], [a*.18, 1.98*k, b*.18], "f3c53c", "head") for a in (1, -1) for b in (1, -1)]
    elif hat == "hair": o += [P_([.48, .16, .48], [0, 1.84*k, 0], "4a3020", "head", "fur"), P_([.48, .34, .12], [0, 1.68*k, .2], "4a3020", "head", "fur")]
    elif hat == "cap": o += [P_([.48, .14, .48], [0, 1.84*k, 0], shirt, "head"), P_([.3, .04, .18], [0, 1.8*k, -.3], shirt, "head")]
    return o+list(extra)
def birdy(c, c2, beak="f0a020", s=1.0, crest=None, tail=None, wing=None, legs=True, e="1a1a20", neck=0, pat="feather"):
    o = [P_([.3*s, .3*s, .44*s], [0, .36*s, 0], c, "", pat, c2), P_([.22*s, .24*s+neck, .2*s], [0, .6*s+neck/2, -.22*s], c, "head", pat, c2), P_([.1*s, .07*s, .13*s], [0, .6*s+neck, -.38*s], beak, "head")]+eye(.08*s, .66*s+neck, -.325*s, e, .035*s+.01)
    for q, a in ((1, "wing_a"), (-1, "wing_b")): o.append(P_([.05*s, .22*s, .34*s] if not wing else wing, [q*(.17*s+(wing[0]/2 if wing else 0)), .42*s, .02], c2, a, pat, c))
    if legs:
        for q, a in ((1, "leg_a"), (-1, "leg_b")): o.append(P_([.05*s, .22*s, .05*s], [q*.08*s, .11*s, 0], beak, a))
    if crest: o.append(P_([.05*s, .12*s, .16*s], [0, .78*s+neck, -.2*s], crest, "head"))
    if tail: o.append(P_([.2*s, .05*s, tail], [0, .46*s, .2*s+tail/2], c2, "tail", pat, c))
    return o
def fishy(c, c2, L=.6, H=.26, W=.16, pat="scales", e="101014", dorsal=None, jaw=False):
    o = [P_([W, H, L], [0, H/2+.08, 0], c, "", pat, c2), P_([W*.86, H*.8, L*.22], [0, H/2+.08, -L*.58], c, "head", pat, c2), P_([.03, H*.95, L*.28], [0, H/2+.08, L*.62], c2, "fin", "stripes", c)]+[P_([.04, .05, .04], [q*W*.44, H*.66+.08, -L*.6], e, "head") for q in (1, -1)]
    o.append(P_([.03, dorsal or H*.35, L*.34], [0, H+.08+(dorsal or H*.35)/2, 0], c2))
    for q in (1, -1): o.append(P_([.14, .03, .12], [q*(W/2+.06), H*.3+.08, -L*.14], c2, "fin"))
    if jaw: o += [P_([W*.8, H*.16, L*.2], [0, .1, -L*.62], mul(c2, 1.1), "head"), P_([W*.7, .03, L*.18], [0, H*.2+.09, -L*.62], "ffffff", "head", "stripes", c)]
    return o
def spidr(c, c2, s=1.0, pat="fur", e="e02030", crystal=None):
    o = [P_([.7*s, .42*s, .72*s], [0, .48*s, .34*s], c, "", pat, c2), P_([.44*s, .34*s, .4*s], [0, .44*s, -.28*s], mul(c, .85), "head", pat, c2)]
    for x, y in ((.12, .5), (.05, .54), (.16, .42)):
        for q in (1, -1): o.append(P_([.05*s, .05*s, .02], [q*x*s, y*s, -.49*s], e, "head"))
    for i, z in enumerate((-.22, -.05, .12, .28)):
        for q in (1, -1): o.append(P_([.56*s, .07*s, .07*s], [q*.55*s, .32*s, z*s], mul(c, .6), "leg_a" if (i+(q > 0)) % 2 else "leg_b", "stripes", c2))
    if crystal: o += [P_([.16*s, .32*s, .16*s], [x*s, .82*s, z*s], crystal, "", "glow", "ffffff") for x, z in ((0, .3), (.2, .45), (-.18, .2))]
    return o
def slimy(c, c2, s=.8, e="1a1a20", hat=None):
    o = [P_([s, s*.85, s], [0, s*.45, 0], c, "squash", "glow", c2), P_([s*.55, s*.5, s*.55], [0, s*.4, 0], c2, "squash")]+[P_([s*.14, s*.18, .03], [q*s*.2, s*.56, -s*.505], e, "squash") for q in (1, -1)]+[P_([s*.3, s*.06, .03], [0, s*.3, -s*.505], e, "squash")]
    if hat: o.append(P_([s*.6, s*.2, s*.6], [0, s*.95, 0], hat, "squash", "spots", "ffffff"))
    return o
def snaky(c, c2, n=6, w=.2, pat="stripes", e="f0d020", hood=0):
    o = [P_([w*1.2, w, w*1.4], [0, w*.6+(.25 if hood else 0), -n*w*.7], c, "head", pat, c2)]+eye(w*.4, w*.8+(.25 if hood else 0), -n*w*.7-w*.71, e, .04, False)
    if hood: o.append(P_([hood, .34, .06], [0, .26, -n*w*.62], c, "head", pat, c2))
    for i in range(n): k = 1-.55*i/n; o.append(P_([w*k, w*.9*k, w*1.3], [(.07 if i % 2 else -.07), w*.45, -n*w*.4+i*w*1.2], c, "tail" if i > n//2 else ("fin" if i % 2 else ""), pat, c2))
    return o
def ghosty(c, c2, h=1.6, e="1a1a20", pat="glow", arms=True, extra=()):
    o = [P_([.56, h*.52, .36], [0, h*.5, 0], c, "bob", pat, c2), P_([.46, .44, .44], [0, h*.88, 0], c, "bob", pat, c2), P_([.4, h*.16, .26], [0, h*.18, 0], c2, "bob", pat, c), P_([.22, h*.1, .16], [0, h*.06, 0], c2, "bob")]+[P_([.1, .12, .03], [q*.1, h*.9, -.23], e, "bob") for q in (1, -1)]
    if arms: o += [P_([.14, h*.36, .14], [q*.36, h*.52, -.12], c2, "arm_a" if q > 0 else "arm_b", pat, c) for q in (1, -1)]
    return o+list(extra)
def golemy(c, c2, core, s=1.0, pat="stone", extra=()):
    o = [P_([1.1*s, 1.1*s, .7*s], [0, 1.6*s, 0], c, "", pat, c2), P_([.55*s, .5*s, .5*s], [0, 2.4*s, 0], mul(c, 1.15), "head", pat, c2), P_([.3*s, .3*s, .06], [0, 1.7*s, -.36*s], core, "", "glow", "ffffff")]
    for q, a, l in ((1, "arm_a", "leg_a"), (-1, "arm_b", "leg_b")): o += [P_([.4*s, 1.2*s, .42*s], [q*.77*s, 1.4*s, 0], mul(c, .9), a, pat, c2), P_([.42*s, 1.05*s, .46*s], [q*.28*s, .52*s, 0], mul(c, .8), l, pat, c2)]
    return o+eye(.13*s, 2.44*s, -.26*s, core, .1*s, False)+list(extra)
def wyrm(c, c2, belly, s=1.0, fire="f0781f"):
    o = [P_([.9*s, .8*s, 1.8*s], [0, 1.1*s, .1*s], c, "", "scales", c2), P_([.7*s, .3*s, 1.6*s], [0, .66*s, .1*s], belly, "", "stripes", mul(belly, .8)), P_([.4*s, .9*s, .4*s], [0, 1.75*s, -.9*s], c, "", "scales", c2), P_([.56*s, .46*s, .7*s], [0, 2.3*s, -1.15*s], c, "head", "scales", c2), P_([.4*s, .22*s, .4*s], [0, 2.18*s, -1.65*s], c, "head", "scales", c2)]
    for q in (1, -1):
        o += [P_([.08*s, .1*s, .03], [q*.17*s, 2.4*s, -1.51*s], fire, "head"), P_([.08*s, .34*s, .08*s], [q*.2*s, 2.65*s, -.95*s], "e8dcc0", "head"), P_([1.9*s, .07*s, 1.1*s], [q*1.35*s, 1.6*s, .1*s], c2, "wing_a" if q > 0 else "wing_b", "stripes", c)]
        for z, a in ((-.55, "leg_a" if q > 0 else "leg_b"), (.7, "leg_b" if q > 0 else "leg_a")): o.append(P_([.28*s, .75*s, .32*s], [q*.36*s, .37*s, z*s], mul(c, .85), a, "scales", c2))
    for i in range(4): o += [P_([(.44-.09*i)*s, (.4-.08*i)*s, .55*s], [0, (1.1-.06*i)*s, (1.25+.5*i)*s], c, "tail", "scales", c2)]
    return o+[P_([.08*s, .22*s, .22*s], [0, 1.6*s, z*s], fire) for z in (-.5, 0, .5)]

def E(id, name, hp, w, h, speed, parts, kind, biomes=(), weight=8, **k):
    """kind: passive neutral hostile aquatic flying boss npc"""
    assert id not in ents or k.pop("patch", False), id
    d = ents.get(id, {}); d.update(id=id, name=name, hp=hp, width=w, height=h, speed=speed, parts=parts, kind=kind, biomes=list(biomes), weight=weight, loot=k.pop("loot_id", id), **k)
    if kind in ("hostile", "boss"): d["hostile"] = True
    ents[id] = d
def LT(id, *rows): loot[id] = [base.L(*r) for r in rows]

GR = ["plains", "forest", "meadow", "flower_field", "sunflower_field", "maple_forest", "cherry_grove", "birch_forest", "mahogany_jungle", "bamboo_jungle", "willow_wetland", "highland", "autumn_valley", "acacia_savanna", "orchard", "steppe"]
CO = ["snow", "taiga", "frozen_peaks", "ice_spikes", "frozen_ocean", "snowy_plains", "glacier", "heath", "frost_grotto"]; HO = ["desert", "red_desert", "badlands", "acacia_savanna", "dunes", "salt_flat", "oasis"]; WE = ["swamp", "willow_wetland", "mangrove_swamp", "bog"]; JU = ["mahogany_jungle", "bamboo_jungle", "mangrove_swamp", "palm_coast"]
SE = ["ocean", "deep_ocean", "warm_ocean", "coral_reef", "cold_ocean", "frozen_ocean", "kelp_forest"]; RV = ["river", "frozen_river", "swamp", "willow_wetland", "mangrove_swamp", "lake"]; VO = ["volcano", "ash_waste", "ember_forest", "basalt_fields", "magma_caves"]; FA = ["ghost_forest", "ebony_grove", "crystal_fields", "spore_forest", "mushroom_island", "moon_valley"]
MO = ["mountains", "highland", "jagged_peaks", "frozen_peaks", "moon_valley", "basalt_fields"]

# ---------------------------------------------------------- upgrade the first creatures with textured models
for e, pat, c2 in (("pig", "plain", "e08c94"), ("sunpig", "glow", "fff0a0"), ("cow", "patch", "e8e0d0"), ("sheep", "wool", "ffffff"), ("chicken", "feather", "dcd8cc"), ("villager", "cloth", "c8b080"), ("shade", "glow", "5a3a90"), ("crawler", "plates", "7ff0ff"), ("emberling", "glow", "ffd060"), ("bogling", "spots", "8ac060"), ("golem", "stone", "553a92")):
    for i, p in enumerate(ents[e]["parts"]):
        if max(p["size"]) > .3: p["pat"] = pat; p["color2"] = c2
        else: p.setdefault("pat", "plain")
for e, k in (("pig", "passive"), ("sunpig", "passive"), ("cow", "passive"), ("sheep", "passive"), ("chicken", "passive"), ("villager", "npc"), ("shade", "hostile"), ("crawler", "hostile"), ("emberling", "hostile"), ("bogling", "hostile"), ("golem", "boss")): ents[e]["kind"] = k
for e in ("pig", "cow", "sheep", "chicken"): ents[e]["biomes"] = GR+(["snow", "taiga"] if e == "sheep" else [])
ents["cow"]["milk"] = True; ents["sheep"]["shear"] = "wool_white"; ents["chicken"].update(lays="egg", slow_fall=True); ents["golem"].update(weight=0, boss=True); ents["sunpig"]["biomes"] = GR; ents["bogling"]["biomes"] = WE; ents["emberling"]["min_depth"] = 40; ents["shade"]["undead"] = True

# ---------------------------------------------------------- passive & neutral animals
E("rabbit", "토끼", 4, .4, .5, 2.6, quadr("b89a78", "e8dcc8", "fur", .24, .22, .36, .1, (.2, .2, .2), legw=.08, ear=[.05, .24, .04], tail=[.1, .1, .08]), "passive", GR+CO, 8, food="carrot", hops=True, sound="cluck", flees=True); LT("rabbit", ("raw_rabbit", 1, 1), ("fur", 0, 1))
E("fox", "여우", 10, .6, .7, 2.8, quadr("d8702c", "f8f0e4", "fur", .34, .3, .6, .24, (.32, .28, .28), [.14, .12, .16], "f8f0e4", "2a1c18", .1, [.1, .14, .05], [.16, .16, .44]), "neutral", ["forest", "taiga", "birch_forest", "maple_forest", "autumn_valley"], 5, damage=3, food="strawberry", tame="raw_chicken", hunts=["rabbit", "chicken"], sound="hiss"); LT("fox", ("fur", 1, 2))
E("deer", "사슴", 14, .8, 1.5, 3.0, quadr("a8764a", "f0e4d0", "spots", .5, .48, .9, .7, (.28, .28, .36), [.18, .14, .14], "5a4030", legw=.1, ear=[.08, .16, .04], tail=[.1, .16, .08], horn="antler", neck=.3), "passive", ["forest", "birch_forest", "maple_forest", "meadow", "taiga", "cherry_grove"], 7, food="apple", flees=True, sound="moo"); LT("deer", ("raw_venison", 1, 3), ("leather", 0, 2), ("horn", 0, 1, .3))
E("goat", "염소", 12, .7, 1.1, 2.0, quadr("dcd8d0", "8a8070", "fur", .46, .48, .8, .45, (.3, .32, .34), [.18, .14, .12], "b8b0a0", legw=.12, horn="curl", tail=[.08, .12, .08]), "neutral", MO+["heath"], 8, damage=2, food="wheat", milk=True, charges=True, sound="baa"); LT("goat", ("raw_goat", 1, 2), ("horn", 0, 1, .4))
E("horse", "말", 24, 1.0, 1.7, 3.6, quadr("7a4a2a", "3a2214", "plain", .62, .6, 1.2, .8, (.3, .34, .56), [.24, .2, .12], "5a3420", legw=.15, ear=[.07, .14, .05], tail=[.12, .5, .12], neck=.42, mane="2a180e"), "passive", ["plains", "meadow", "steppe", "acacia_savanna", "sunflower_field"], 5, food="apple", tame="golden_carrot", ride=7.0, sound="moo"); LT("horse", ("leather", 1, 3))
E("donkey", "당나귀", 20, .9, 1.4, 2.6, quadr("8a8480", "d8d0c8", "fur", .54, .52, 1.0, .62, (.28, .32, .48), [.22, .2, .1], "e0d8d0", legw=.13, ear=[.08, .3, .05], tail=[.08, .4, .08], neck=.3), "passive", ["steppe", "highland", "badlands", "acacia_savanna"], 4, food="wheat", tame="carrot", ride=5.0, sound="moo"); LT("donkey", ("leather", 1, 2))
E("camel", "낙타", 28, 1.1, 2.2, 2.6, quadr("d0a468", "a87c44", "fur", .7, .7, 1.3, 1.0, (.3, .32, .5), [.24, .18, .12], "c09058", legw=.16, ear=[.07, .1, .05], tail=[.08, .4, .08], neck=.6, extra=[P_([.4, .34, .5], [0, 1.85, .1], "c09458", "", "fur", "a87c44")]), "passive", HO, 6, food="cactus", tame="melon_slice", ride=6.0, sound="moo"); LT("camel", ("leather", 1, 3))
E("llama", "라마", 18, .8, 1.7, 2.0, quadr("e8dcc4", "b88c5c", "wool", .56, .56, .9, .6, (.28, .3, .34), [.16, .14, .12], "c8b498", legw=.13, ear=[.06, .18, .05], neck=.56, tail=[.12, .16, .1]), "neutral", MO, 5, damage=1, food="wheat", tame="corn", shear="wool_brown", ranged="snowball", sound="baa"); LT("llama", ("leather", 0, 2), ("wool_brown", 1, 1))
E("wolf", "늑대", 16, .6, .9, 3.2, quadr("8a8c92", "d8dadc", "fur", .4, .38, .8, .4, (.34, .32, .32), [.16, .14, .18], "c8cacc", legw=.11, ear=[.09, .13, .05], tail=[.12, .12, .4], mane="6a6c72"), "neutral", ["forest", "taiga", "snow", "snowy_plains", "highland"], 6, damage=4, food="cooked_beef", tame="bone", hunts=["sheep", "rabbit", "deer"], pack=True, sound="growl"); LT("wolf", ("fur", 0, 2), ("fang", 0, 1, .3))
E("cat", "고양이", 10, .4, .6, 2.6, quadr("d8984c", "f4ecdc", "stripes", .26, .24, .5, .2, (.26, .24, .22), [.1, .08, .06], "f4ecdc", legw=.08, ear=[.08, .1, .04], tail=[.06, .06, .4], e="3aa040"), "passive", [], 0, food="sardine", tame="salmon", flees=True, sound="cluck", scares=["shade"]); LT("cat", ("string", 0, 1))
E("bear", "곰", 34, 1.2, 1.5, 2.6, quadr("5a3a24", "3a2414", "fur", .86, .8, 1.3, .5, (.54, .5, .46), [.28, .22, .2], "a8845c", legw=.26, ear=[.14, .13, .07]), "neutral", ["forest", "taiga", "maple_forest", "autumn_valley", "highland"], 3, damage=6, food="honeycomb", sound="growl"); LT("bear", ("raw_bear", 1, 3), ("fur", 1, 3), ("claw", 0, 2, .5))
E("polar_bear", "북극곰", 38, 1.3, 1.5, 2.8, quadr("f0f0ec", "d8dcdc", "fur", .9, .84, 1.4, .5, (.5, .46, .48), [.26, .22, .2], "e0dcd4", legw=.28, ear=[.12, .1, .07]), "neutral", CO, 4, damage=7, food="salmon", swims=True, sound="growl"); LT("polar_bear", ("raw_bear", 1, 3), ("fur", 2, 4), ("claw", 0, 2, .5))
E("panda", "판다", 24, 1.0, 1.3, 1.4, quadr("f4f2ec", "1c1c20", "patch", .8, .74, 1.1, .4, (.6, .52, .46), [.22, .16, .12], "f4f2ec", "1c1c20", .26, [.16, .14, .07]), "neutral", ["bamboo_jungle"], 8, damage=4, food="bamboo", sound="oink"); LT("panda", ("bamboo", 1, 3), ("fur", 0, 1))
E("boar", "멧돼지", 18, .9, 1.0, 2.6, quadr("5a4636", "3a2c20", "fur", .62, .56, 1.0, .34, (.46, .44, .44), [.24, .2, .16], "a87c6c", legw=.16, ear=[.1, .14, .05], horn="tusk", mane="3a2c20"), "neutral", ["forest", "mahogany_jungle", "maple_forest", "autumn_valley", "orchard"], 6, damage=4, charges=True, food="brown_cap", sound="oink"); LT("boar", ("raw_pork", 1, 3), ("leather", 0, 1), ("fang", 0, 2, .4))
E("tiger", "호랑이", 32, 1.0, 1.2, 3.6, quadr("e88c28", "1c1410", "stripes", .6, .58, 1.3, .48, (.46, .42, .4), [.24, .18, .14], "f8f0e0", legw=.18, ear=[.12, .1, .06], tail=[.1, .1, .8], e="e0c020"), "neutral", JU, 3, damage=7, tame="raw_beef", hunts=["deer", "boar", "goat"], sound="growl"); LT("tiger", ("fur", 2, 4), ("fang", 1, 2, .7), ("claw", 0, 2))
E("lion", "사자", 32, 1.0, 1.3, 3.4, quadr("d8a850", "8a5a24", "fur", .62, .6, 1.3, .5, (.46, .42, .4), [.24, .18, .14], "f0dcb0", legw=.18, tail=[.08, .08, .8], mane="7a4418", e="c08020"), "neutral", ["acacia_savanna", "steppe"], 3, damage=7, hunts=["deer", "ostrich"], pack=True, sound="growl"); LT("lion", ("fur", 2, 3), ("fang", 1, 2, .7), ("claw", 0, 2))
E("elephant", "코끼리", 60, 1.9, 2.6, 1.6, quadr("8a8c94", "72747c", "stone", 1.4, 1.3, 2.0, 1.0, (.9, .84, .7), legw=.42, tail=[.08, .7, .08], extra=[P_([.7, .8, .08], [q*.75, 2.1, -1.1], "7c7e86", "ear", "stone") for q in (1, -1)]+[P_([.24, 1.3, .26], [0, 1.45, -1.72], "82848c", "trunk", "stripes", "72747c")]+[P_([.1, .1, .6], [q*.28, 1.72, -1.8], "f4ecd8", "head") for q in (1, -1)]), "neutral", ["acacia_savanna", "mahogany_jungle"], 2, damage=9, kb_resist=.9, food="banana", tame="melon", ride=4.0, sound="rumble"); LT("elephant", ("leather", 3, 6), ("horn", 1, 2))
E("frog", "개구리", 5, .4, .4, 2.0, [P_([.36, .22, .4], [0, .2, 0], "5aa040", "", "spots", "3a7028"), P_([.34, .14, .2], [0, .28, -.22], "68b04c", "head", "spots", "3a7028")]+[P_([.1, .1, .1], [q*.12, .39, -.2], "f0e060", "head") for q in (1, -1)]+[P_([.12, .14, .22], [q*.2, .08, .1], "4a8a34", "leg_a" if q > 0 else "leg_b") for q in (1, -1)], "passive", WE+JU+["river", "lake"], 8, hops=True, swims=True, food="spider_eye", sound="squish"); LT("frog", ("raw_frog", 1, 2), ("slime_gel", 0, 1, .3))
E("turtle", "거북", 20, .9, .6, .7, [P_([.8, .34, .9], [0, .34, 0], "4a7a44", "", "plates", "2a5028"), P_([.7, .1, .8], [0, .15, 0], "d8c890"), P_([.24, .22, .28], [0, .3, -.56], "7aa060", "head", "spots", "4a7040")]+eye(.07, .36, -.705, s=.04)+[P_([.24, .12, .26], [sx*.42, .1, sz*.32], "7aa060", "leg_a" if sx*sz > 0 else "leg_b", "spots", "4a7040") for sx in (1, -1) for sz in (1, -1)], "passive", ["beach", "warm_ocean", "coral_reef", "palm_coast", "lake"], 6, swims=True, food="seagrass", sound="squish"); LT("turtle", ("scale", 1, 2), ("seagrass", 0, 2))
E("crab", "게", 8, .6, .4, 1.6, [P_([.5, .2, .36], [0, .24, 0], "e05a2c", "", "plates", "b83c18")]+[P_([.05, .12, .05], [q*.12, .4, -.12], "1a1a20", "head") for q in (1, -1)]+[P_([.2, .14, .2], [q*.36, .28, -.26], "f07840", "arm_a" if q > 0 else "arm_b") for q in (1, -1)]+[P_([.2, .05, .05], [q*.32, .12, z], "c84c20", "leg_a" if (q > 0) == (z > 0) else "leg_b") for q in (1, -1) for z in (-.1, .05, .16)], "neutral", ["beach", "palm_coast", "mangrove_swamp"], 8, damage=2, swims=True, food="kelp_leaf", sound="click"); LT("crab", ("raw_crab", 1, 2), ("crab_shell", 0, 1, .5))
E("duck", "오리", 5, .45, .7, 1.4, birdy("3a7a4a", "c8b898", "e8a820", 1.0, tail=.12), "passive", ["river", "lake", "willow_wetland", "swamp", "plains"], 7, swims=True, slow_fall=True, food="bread", lays="egg", sound="cluck"); LT("duck", ("raw_duck", 1, 1), ("feather", 1, 2))
E("ostrich", "타조", 16, .8, 2.0, 4.0, [P_([.6, .56, .8], [0, 1.15, 0], "2a2624", "", "feather", "e8e4dc"), P_([.14, .8, .14], [0, 1.6, -.4], "d8b098"), P_([.22, .2, .3], [0, 2.0, -.46], "d8b098", "head"), P_([.12, .07, .16], [0, 1.96, -.66], "e0a050", "head"), P_([.12, .95, .12], [.16, .47, 0], "d8b098", "leg_a"), P_([.12, .95, .12], [-.16, .47, 0], "d8b098", "leg_b"), P_([.4, .3, .24], [0, 1.3, .48], "f0ece4", "tail", "feather")]+eye(.09, 2.04, -.615, s=.05), "neutral", ["acacia_savanna", "steppe", "badlands"], 5, damage=3, food="corn", tame="barley", ride=8.0, sound="cluck"); LT("ostrich", ("raw_ostrich", 1, 3), ("feather", 2, 4))
E("peacock", "공작", 8, .6, 1.0, 1.4, birdy("1c5ab0", "20a080", "e8c060", 1.3, "40d0b0", .3)+[P_([1.2, .9, .05], [0, .95, .42], "20a078", "tail", "spots", "f0c030")], "passive", ["mahogany_jungle", "bamboo_jungle", "cherry_grove"], 4, food="barley_seeds", slow_fall=True, sound="cluck"); LT("peacock", ("feather", 2, 5), ("dye_sky", 0, 1))
E("penguin", "펭귄", 8, .5, .95, 1.1, [P_([.4, .62, .34], [0, .42, 0], "20242e", "", "plain"), P_([.3, .54, .04], [0, .4, -.175], "f8f8f4"), P_([.32, .28, .3], [0, .86, 0], "20242e", "head"), P_([.1, .06, .14], [0, .84, -.2], "f0a020", "head"), P_([.06, .44, .2], [.23, .46, 0], "20242e", "arm_a"), P_([.06, .44, .2], [-.23, .46, 0], "20242e", "arm_b"), P_([.14, .08, .2], [.1, .04, -.04], "f0a020", "leg_a"), P_([.14, .08, .2], [-.1, .04, -.04], "f0a020", "leg_b")]+eye(.09, .9, -.155, s=.045), "passive", CO, 9, swims=True, food="cod", sound="cluck"); LT("penguin", ("feather", 0, 2), ("cod", 0, 1))
E("hedgehog", "고슴도치", 5, .4, .35, 1.0, [P_([.32, .24, .4], [0, .18, .02], "6a5240", "", "stripes", "d8c8a8"), P_([.2, .16, .16], [0, .13, -.24], "d8b898", "head"), P_([.05, .05, .04], [0, .13, -.33], "1a1a20", "head")]+eye(.06, .17, -.325, s=.03, white=False)+[P_([.07, .06, .07], [sx*.1, .03, sz*.12], "b89878", "leg_a" if sx*sz > 0 else "leg_b") for sx in (1, -1) for sz in (1, -1)], "passive", ["forest", "maple_forest", "orchard", "meadow"], 5, thorns=2, food="brown_cap", sound="cluck"); LT("hedgehog", ("string", 0, 1))
E("sloth", "나무늘보", 12, .5, .8, .5, quadr("8a7a5c", "b8a888", "fur", .4, .36, .56, .24, (.34, .3, .28), [.16, .12, .08], "d8c8a8", legw=.12), "passive", ["mahogany_jungle"], 4, climbs=True, food="mahogany_leaves", sound="oink"); LT("sloth", ("fur", 0, 1))
E("bee", "벌", 6, .4, .4, 2.6, [P_([.26, .24, .4], [0, .3, 0], "f0b820", "bob", "stripes", "2a1c10"), P_([.36, .02, .22], [.2, .46, 0], "d8ecf8", "wing_a"), P_([.36, .02, .22], [-.2, .46, 0], "d8ecf8", "wing_b"), P_([.04, .04, .1], [0, .28, .24], "2a1c10", "bob")]+[P_([.07, .08, .02], [q*.08, .34, -.21], "1a1a20", "bob") for q in (1, -1)], "neutral", ["flower_field", "meadow", "sunflower_field", "orchard", "cherry_grove"], 9, damage=2, flies=True, effect=["poison", 4, 0], pack=True, food="daisy", sound="hum"); LT("bee", ("honeycomb", 0, 1, .4))
E("butterfly", "나비", 2, .3, .3, 1.6, [P_([.05, .05, .24], [0, .2, 0], "2a2024", "bob"), P_([.26, .02, .26], [.15, .22, 0], "5a9af0", "wing_a", "spots", "f8e060"), P_([.26, .02, .26], [-.15, .22, 0], "5a9af0", "wing_b", "spots", "f8e060")], "flying", ["flower_field", "meadow", "cherry_grove", "sunflower_field", "mahogany_jungle"], 8, flies=True, day=True, sound=""); LT("butterfly", ("dye_sky", 0, 1, .3))
E("firefly", "반딧불이", 2, .2, .2, 1.2, [P_([.08, .08, .14], [0, .2, 0], "2a2a20", "bob"), P_([.09, .09, .08], [0, .2, .1], "e0ff60", "bob", "glow", "ffffff"), P_([.12, .01, .08], [.08, .26, 0], "c8d8c8", "wing_a"), P_([.12, .01, .08], [-.08, .26, 0], "c8d8c8", "wing_b")], "flying", WE+["forest", "ghost_forest", "meadow"], 7, flies=True, night=True, glow=True, sound=""); LT("firefly", ("dye_yellow", 0, 1, .4))
E("parrot", "앵무새", 6, .4, .6, 2.6, birdy("d82c2c", "2868d8", "2a2620", .8, tail=.3, wing=[.34, .04, .26]), "flying", JU, 6, flies=True, food="sesame", tame="corn_seeds", sound="cluck"); LT("parrot", ("feather", 1, 2))
E("eagle", "독수리", 14, .7, .8, 4.2, birdy("5a3c24", "3a2414", "f0b020", 1.3, tail=.3, wing=[.8, .05, .36])+[P_([.3, .22, .27], [0, .86, -.29], "f8f4ec", "head", "feather")], "neutral", MO+["badlands"], 5, flies=True, damage=4, hunts=["rabbit"], tame="trout", sound="cluck"); LT("eagle", ("feather", 1, 4), ("claw", 0, 1, .4))
E("owl", "부엉이", 10, .5, .8, 3.0, birdy("8a6a48", "d8c4a0", "d8a040", 1.1, wing=[.5, .05, .3], e="f0a010"), "flying", ["taiga", "forest", "ebony_grove", "ghost_forest"], 5, flies=True, night=True, food="raw_rabbit", tame="raw_rabbit", sound="hum"); LT("owl", ("feather", 1, 3))
E("bat", "박쥐", 4, .4, .4, 3.4, [P_([.16, .2, .14], [0, .3, 0], "3a2c34", "bob", "fur"), P_([.18, .16, .16], [0, .46, -.02], "3a2c34", "bob", "fur"), P_([.4, .22, .02], [.27, .34, 0], "5a4048", "wing_a", "stripes", "3a2c34"), P_([.4, .22, .02], [-.27, .34, 0], "5a4048", "wing_b", "stripes", "3a2c34")]+[P_([.05, .1, .03], [q*.06, .57, 0], "5a4048", "bob") for q in (1, -1)], "flying", [], 5, flies=True, cave=True, sound="cluck"); LT("bat", ("leather", 0, 1, .2))
E("snail", "달팽이", 6, .4, .5, .35, [P_([.18, .1, .56], [0, .05, 0], "d8c090", "", "plain"), P_([.2, .36, .36], [0, .28, .06], "a8643c", "", "stripes", "f0d8a8"), P_([.04, .16, .04], [.05, .18, -.24], "d8c090", "head"), P_([.04, .16, .04], [-.05, .18, -.24], "d8c090", "head")], "passive", WE+["mushroom_island", "forest"], 5, food="lettuce", sound="squish"); LT("snail", ("slime_gel", 0, 1), ("shell", 0, 1, .4))
E("spirit_deer", "정령 사슴", 40, .8, 1.6, 3.6, quadr("a8f0e0", "ffffff", "glow", .5, .48, .9, .7, (.28, .28, .36), [.18, .14, .14], "ffffff", legw=.1, ear=[.08, .16, .04], tail=[.1, .16, .08], horn="antler", neck=.3, e="50a0ff"), "passive", ["ghost_forest", "moon_valley", "cherry_grove"], 2, glow=True, food="moonflower", tame="golden_apple", ride=9.0, rare=True, sound="hum", heals=True); LT("spirit_deer", ("nature_core", 1, 1), ("ectoplasm", 1, 3))
E("mooshroom", "버섯소", 14, .9, 1.35, 1.2, quadr("b02c28", "f4ece0", "spots", .8, .7, 1.2, .55, (.5, .5, .4), [.34, .2, .1], "e8d8c8", legw=.18, horn="straight", extra=[P_([.3, .12, .3], [x, 1.42, z], "d83830", "", "spots", "ffffff") for x, z in ((.1, .3), (-.15, -.1))]), "passive", ["mushroom_island", "spore_forest"], 9, food="mushroom", milk=True, stew=True, sound="moo"); LT("mooshroom", ("raw_beef", 1, 3), ("crimson_cap", 1, 3))
E("crystal_snail", "수정 달팽이", 14, .6, .8, .5, [P_([.3, .14, .8], [0, .07, 0], "b8d8f0", "", "glow", "ffffff"), P_([.4, .5, .5], [0, .4, .1], "70a0f0", "", "glow", "e0c0ff"), P_([.12, .34, .12], [0, .75, .1], "c0a0ff", "", "glow", "ffffff"), P_([.05, .2, .05], [.08, .24, -.36], "b8d8f0", "head"), P_([.05, .2, .05], [-.08, .24, -.36], "b8d8f0", "head")], "passive", ["crystal_fields", "crystal_caves"], 6, cave=True, glow=True, food="glowshroom", sound="squish"); LT("crystal_snail", ("crystal", 0, 1, .5), ("amethyst", 0, 1, .4))
# ---------------------------------------------------------- aquatic
for n, kn, c, c2, L, bi, lo, wt in (("salmon_mob", "연어", "e87858", "a04838", .6, RV+["cold_ocean"], "salmon", 9), ("trout_mob", "송어", "9ab0a0", "c87858", .5, RV, "trout", 8), ("cod_mob", "대구", "b8a888", "8a7858", .6, SE, "cod", 10), ("clown_mob", "흰동가리", "f07828", "ffffff", .32, ["coral_reef", "warm_ocean"], "clownfish", 9), ("tuna_mob", "참치", "4868a8", "c8d0d8", .95, ["deep_ocean", "ocean"], "tuna", 5), ("goldfish_mob", "금붕어", "f8a820", "fff0c0", .28, ["lake", "willow_wetland", "oasis"], "goldfish", 6), ("cavefish_mob", "동굴고기", "e8e0f0", "c0b0e0", .36, [], "cavefish", 5), ("icefish_mob", "얼음고기", "b8e0f8", "ffffff", .4, ["frozen_ocean", "frozen_river"], "icefish", 8)):
    E(n, kn, 4, .35, .4, 2.4, fishy(c, c2, L, L*.42, L*.26, "stripes" if n in ("clown_mob",) else "scales"), "aquatic", bi, wt, **({"cave": True} if n == "cavefish_mob" else {}), sound="", flees=True); LT(n, (lo, 1, 1), ("bone", 0, 1, .2))
E("pufferfish_mob", "복어", 6, .5, .5, 1.2, [P_([.4, .4, .42], [0, .28, 0], "e8d048", "squash", "spots", "8a6a20"), P_([.03, .2, .16], [0, .28, .28], "c8a830", "fin")]+eye(.13, .34, -.215, s=.05), "aquatic", ["warm_ocean", "coral_reef"], 5, thorns=3, effect=["poison", 6, 0], sound="squish"); LT("pufferfish_mob", ("pufferfish", 1, 1))
E("squid", "오징어", 10, .7, .9, 1.6, [P_([.5, .7, .5], [0, .75, 0], "5a4a78", "bob", "spots", "8a78a8")]+[P_([.09, .5, .09], [x, .22, z], "4a3a68", "arm_a" if (x+z) > 0 else "arm_b") for x in (-.17, 0, .17) for z in (-.17, .17)]+[P_([.12, .14, .03], [q*.14, .62, -.26], "f8f8f0", "bob") for q in (1, -1)]+[P_([.06, .1, .04], [q*.14, .62, -.265], "101014", "bob") for q in (1, -1)], "aquatic", SE, 6, ink=True, sound="squish"); LT("squid", ("raw_squid", 1, 2), ("ink_sac", 1, 2))
E("jellyfish", "해파리", 6, .6, .9, .6, [P_([.5, .3, .5], [0, .75, 0], "f0a0d8", "squash", "glow", "ffffff")]+[P_([.05, .55, .05], [x, .36, z], "e8b8e8", "fin", "glow") for x in (-.15, .15) for z in (-.15, .15)], "aquatic", ["warm_ocean", "deep_ocean", "ocean"], 6, glow=True, thorns=2, effect=["poison", 4, 0], sound=""); LT("jellyfish", ("slime_gel", 1, 2))
E("dolphin", "돌고래", 20, .8, .8, 4.4, fishy("6a88a8", "e0e8ee", 1.5, .5, .42, "plain", dorsal=.24)+[P_([.18, .14, .26], [0, .26, -1.12], "6a88a8", "head")], "aquatic", SE, 4, damage=3, neutral=True, food="cod", helps=True, sound="cluck"); LT("dolphin", ("cod", 0, 2))
E("shark", "상어", 36, 1.0, .9, 4.0, fishy("5a6a78", "d8dce0", 2.2, .64, .56, "plain", e="000000", dorsal=.44, jaw=True), "aquatic", ["ocean", "deep_ocean", "warm_ocean"], 3, damage=6, hostile=True, sound="growl"); LT("shark", ("fang", 1, 4), ("raw_squid", 0, 1), ("scale", 0, 2))
E("piranha_mob", "피라냐", 6, .4, .4, 3.4, fishy("a83030", "5a6a70", .4, .28, .14, "scales", "f8f020", jaw=True), "aquatic", ["mangrove_swamp", "swamp"], 7, damage=3, hostile=True, pack=True, sound="squish"); LT("piranha_mob", ("piranha", 1, 1))
E("angler", "심해아귀", 24, .9, .8, 2.0, fishy("3a2c40", "5a4460", 1.0, .7, .6, "spots", "c8ffff", jaw=True)+[P_([.04, .3, .04], [0, .95, -.4], "5a4460", "head"), P_([.12, .12, .12], [0, 1.1, -.5], "a0ffe0", "head", "glow", "ffffff")], "aquatic", ["deep_ocean"], 6, damage=5, hostile=True, glow=True, sound="growl"); LT("angler", ("pearl", 0, 1, .5), ("fang", 1, 2))
# ---------------------------------------------------------- hostile
HA = []
E("skeleton", "해골 궁수", 20, .6, 1.85, 2.1, biped("e8e4d8", "d8d4c8", "d0ccc0", "stripes", "5a564c", w=.62, e="c02020", spat="stone"), "hostile", HA, 10, damage=3, ranged="arrow", xp=6, sun_burn=True, undead=True, sound="click"); LT("skeleton", ("bone", 0, 3), ("arrow", 0, 4), ("bow", 1, 1, .05))
E("zombie", "시체 병사", 22, .6, 1.85, 1.7, biped("7a9a5c", "4a6a7a", "3a3a5a", "cloth", "2a3a44", e="d0e040", armsfwd=True, spat="spots"), "hostile", HA, 12, damage=3, xp=5, sun_burn=True, undead=True, sound="growl", breaks_doors=True); LT("zombie", ("bone", 0, 2), ("potato", 0, 1, .2), ("iron_nugget", 0, 3, .4))
E("husk", "사막 미라", 26, .6, 1.9, 1.9, biped("d8c498", "d0b888", "c0a878", "stripes", "a08858", e="40d0c0", armsfwd=True, spat="stripes"), "hostile", HO, 14, damage=4, xp=6, undead=True, effect=["weakness", 8, 0], sound="growl"); LT("husk", ("cloth", 0, 2), ("ancient_coin", 0, 1, .3), ("bone", 0, 1))
E("frostbone", "서리 해골", 22, .6, 1.85, 2.0, biped("b8dcf0", "a0c8e0", "8ab4d0", "stripes", "5a80a0", w=.62, e="ffffff", spat="glow"), "hostile", CO, 14, damage=3, ranged="frost_orb", xp=7, undead=True, sound="click"); LT("frostbone", ("bone", 0, 2), ("frostberry", 0, 2), ("frost_core", 1, 1, .08))
E("drowned", "익사자", 22, .6, 1.85, 1.8, biped("4a8a8a", "2a5a5a", "1c3a4a", "scales", "70b0a0", e="a0ffe0", armsfwd=True, spat="spots"), "hostile", SE+RV, 8, damage=4, swims=True, xp=6, undead=True, in_water=True, sound="growl"); LT("drowned", ("kelp_leaf", 0, 2), ("pearl", 1, 1, .12), ("copper_nugget", 0, 4))
E("cave_spider", "동굴거미", 14, .8, .6, 3.2, spidr("3a3440", "c02848", .8), "hostile", HA, 8, damage=2, climbs=True, min_depth=45, effect=["poison", 5, 0], xp=5, sound="hiss"); LT("cave_spider", ("string", 0, 2), ("spider_eye", 0, 1, .4), ("venom_gland", 1, 1, .15))
E("tarantula", "거대 타란툴라", 26, 1.3, 1.0, 2.8, spidr("5a3a20", "e08020", 1.3), "hostile", JU+["badlands"], 6, damage=4, climbs=True, leaps=True, xp=8, sound="hiss"); LT("tarantula", ("string", 1, 3), ("spider_eye", 0, 2), ("silk", 0, 2))
E("frost_spider", "눈거미", 16, 1.0, .8, 3.0, spidr("d8ecf8", "70b0e0", 1.0, "wool", "2060c0", "a0e0ff"), "hostile", CO, 8, damage=3, climbs=True, effect=["slow", 4, 0], xp=6, sound="hiss"); LT("frost_spider", ("string", 0, 2), ("silk", 0, 1))
E("bomb_beetle", "폭탄벌레", 14, .7, .7, 2.6, [P_([.56, .42, .7], [0, .36, .06], "8a2820", "", "plates", "f0a020"), P_([.36, .3, .26], [0, .32, -.4], "2a1c18", "head"), P_([.12, .12, .12], [0, .62, .1], "ffd040", "squash", "glow", "ffffff")]+[P_([.26, .06, .06], [q*.36, .14, z], "2a1c18", "leg_a" if (q > 0) == (z > 0) else "leg_b") for q in (1, -1) for z in (-.15, .05, .25)], "hostile", HA, 7, damage=9, explodes=2.6, xp=7, sound="hiss"); LT("bomb_beetle", ("sulfur_dust", 1, 3), ("coal", 0, 1))
E("wraith", "망령", 18, .6, 1.7, 2.6, ghosty("c8f0e8", "80c0b8", e="103030"), "hostile", ["ghost_forest", "ebony_grove", "moon_valley"], 10, damage=4, flies=True, undead=True, phases=True, effect=["blindness", 4, 0], glow=True, xp=8, sound="hum"); LT("wraith", ("ectoplasm", 1, 2), ("shadow_essence", 0, 1, .4))
E("banshee", "울음귀", 24, .6, 1.8, 2.2, ghosty("e8d8f8", "a878d0", e="d01040", extra=[P_([.5, .7, .2], [0, 1.35, .2], "3a2850", "bob", "fur")]), "hostile", ["ghost_forest", "ebony_grove"], 5, damage=3, ranged="void_bolt", flies=True, undead=True, xp=9, sound="hiss"); LT("banshee", ("ectoplasm", 1, 3), ("silk", 0, 2))
E("void_walker", "공허 방랑자", 40, .6, 2.6, 3.2, [P_([.44, .8, .24], [0, 1.75, 0], "14101c", "", "glow", "6030a0"), P_([.42, .4, .42], [0, 2.38, 0], "14101c", "head", "glow", "6030a0")]+[P_([.12, 1.3, .12], [q*.29, 1.5, 0], "1c1628", "arm_a" if q > 0 else "arm_b") for q in (1, -1)]+[P_([.13, 1.35, .13], [q*.12, .68, 0], "1c1628", "leg_a" if q > 0 else "leg_b") for q in (1, -1)]+[P_([.12, .06, .02], [q*.1, 2.4, -.22], "e060ff", "head") for q in (1, -1)], "hostile", ["ebony_grove", "crystal_fields", "obsidian_wastes"], 6, damage=6, teleports=True, xp=12, sound="hum"); LT("void_walker", ("shadow_essence", 1, 3), ("void_core", 1, 1, .1))
E("mud_brute", "진흙 덩치", 34, 1.1, 1.8, 1.4, golemy("6a5038", "4a3422", "a0c040", .68, "wool"), "hostile", WE, 6, damage=5, kb_resist=.7, effect=["slow", 3, 0], xp=9, sound="squish"); LT("mud_brute", ("mud", 1, 3), ("clay", 1, 3), ("slime_gel", 0, 2))
E("sand_scarab", "모래 풍뎅이", 12, .7, .5, 3.0, [P_([.56, .34, .7], [0, .26, .05], "2a80a0", "", "plates", "f0c040"), P_([.34, .24, .24], [0, .22, -.4], "1c3a48", "head"), P_([.06, .06, .22], [.1, .28, -.58], "f0c040", "head"), P_([.06, .06, .22], [-.1, .28, -.58], "f0c040", "head")]+[P_([.24, .05, .05], [q*.36, .1, z], "1c3a48", "leg_a" if (q > 0) == (z > 0) else "leg_b") for q in (1, -1) for z in (-.15, .05, .25)], "hostile", HO, 10, damage=3, pack=True, burrows=True, xp=5, sound="click"); LT("sand_scarab", ("ancient_coin", 0, 1, .25), ("gold_nugget", 0, 2), ("scale", 0, 1, .3))
E("scorpion", "전갈", 18, .9, .7, 2.8, [P_([.5, .26, .8], [0, .28, 0], "7a4a20", "", "plates", "3a2010")]+[P_([.12, .12, .22], [0, y, z], "8a5628", "tail", "plates", "3a2010") for y, z in ((.4, .5), (.58, .62), (.76, .6), (.88, .46))]+[P_([.07, .16, .07], [0, .84, .32], "c02020", "tail")]+[P_([.22, .16, .3], [q*.36, .28, -.5], "8a5628", "arm_a" if q > 0 else "arm_b", "plates", "3a2010") for q in (1, -1)]+[P_([.28, .05, .05], [q*.36, .14, z], "5a3416", "leg_a" if (q > 0) == (z > 0) else "leg_b") for q in (1, -1) for z in (-.2, 0, .2)]+eye(.1, .36, -.41, "e0e040", .04, False), "hostile", HO, 9, damage=3, effect=["poison", 7, 0], xp=7, sound="hiss"); LT("scorpion", ("venom_gland", 0, 1, .5), ("scale", 0, 1, .3))
E("snake", "독사", 10, .5, .4, 2.4, snaky("4a8a3a", "d8d040"), "neutral", JU+WE+["forest"], 6, damage=2, effect=["poison", 6, 0], sound="hiss"); LT("snake", ("scale", 0, 1), ("venom_gland", 0, 1, .4))
E("cobra", "코브라", 16, .6, .7, 2.6, snaky("c8a050", "4a3018", 6, .22, "scales", "e03030", .5), "hostile", HO, 6, damage=3, effect=["poison", 9, 0], xp=6, sound="hiss"); LT("cobra", ("scale", 1, 2), ("venom_gland", 0, 1, .6))
E("magma_slime", "용암 덩이", 20, .9, .9, 1.9, slimy("d84818", "ffc040", .9, "2a0c08"), "hostile", VO, 12, damage=4, hops=True, fireproof=True, effect=["burning", 3, 0], glow=True, splits="magma_slimelet", xp=6, sound="squish"); LT("magma_slime", ("ember_dust", 1, 2), ("fire_core", 1, 1, .06))
E("magma_slimelet", "작은 용암 덩이", 6, .45, .45, 2.2, slimy("d84818", "ffc040", .45, "2a0c08"), "hostile", [], 0, damage=2, hops=True, fireproof=True, glow=True, xp=2, sound="squish"); LT("magma_slimelet", ("ember_dust", 0, 1))
E("frost_slime", "얼음 덩이", 18, .9, .9, 1.7, slimy("90d0f8", "ffffff", .9), "hostile", CO, 8, damage=3, hops=True, effect=["slow", 4, 1], xp=5, sound="squish"); LT("frost_slime", ("snowball", 1, 4), ("frost_core", 1, 1, .06))
E("spore_slime", "포자 덩이", 18, .9, .9, 1.7, slimy("40b0a8", "c0fff0", .9, hat="8050c0"), "hostile", ["spore_forest", "mushroom_island", "spore_caves"], 9, damage=3, hops=True, effect=["poison", 5, 0], glow=True, xp=5, sound="squish"); LT("spore_slime", ("glowshroom", 0, 2), ("slime_gel", 1, 2))
E("fire_imp", "불도깨비", 16, .6, 1.2, 2.8, biped("d83818", "8a2010", "4a1408", "glow", "ffa040", 1.2, .8, e="ffff80", extra=[P_([.07, .2, .07], [q*.14, 1.42, 0], "2a0c08", "head") for q in (1, -1)]), "hostile", VO, 9, damage=3, ranged="ember", fireproof=True, glow=True, xp=7, sound="ember"); LT("fire_imp", ("ember_dust", 1, 3), ("horn", 0, 1, .2), ("fire_core", 1, 1, .08))
E("lava_serpent", "용암 뱀", 34, .9, .6, 3.0, snaky("3a1410", "ff8020", 8, .34, "glow", "ffff60"), "hostile", VO, 4, damage=6, effect=["burning", 5, 0], fireproof=True, glow=True, xp=12, sound="hiss"); LT("lava_serpent", ("dragon_scale", 0, 1, .3), ("fire_core", 0, 1, .3), ("scale", 1, 2))
E("crystal_golem", "수정 골렘", 50, 1.0, 2.0, 1.6, golemy("7a90c8", "c0e0ff", "ff80f0", .78, "glow"), "hostile", ["crystal_fields", "crystal_caves"], 4, damage=7, kb_resist=.8, glow=True, xp=15, sound="rumble"); LT("crystal_golem", ("crystal", 1, 3), ("amethyst", 0, 2), ("golem_heart", 1, 1, .1))
E("mimic", "보물 흉내쟁이", 28, .9, .9, 2.8, [P_([.86, .46, .86], [0, .24, 0], "8a5a30", "", "stripes", "5a3818"), P_([.86, .34, .86], [0, .68, 0], "9a683a", "head", "stripes", "5a3818"), P_([.76, .08, .04], [0, .5, -.42], "f8f8f0", "head", "stripes", "3a1010"), P_([.4, .05, .5], [0, .5, -.3], "d03050", "head")]+eye(.2, .72, -.435, "f0d020", .09, False), "hostile", [], 0, damage=6, leaps=True, xp=12, sound="chest"); LT("mimic", ("gold_ingot", 1, 4), ("emerald", 0, 2, .5), ("ancient_coin", 1, 3))
E("cultist", "공허 신도", 24, .6, 1.85, 2.2, biped("c8a890", "3a2060", "20103a", "cloth", "c040f0", hat="hood", robe=True, e="d060ff"), "hostile", ["ebony_grove", "obsidian_wastes"], 4, damage=4, ranged="void_bolt", xp=10, sound="hum"); LT("cultist", ("rune_stone", 0, 2), ("shadow_essence", 0, 2), ("tome_sharp_1", 1, 1, .04))
E("bandit", "산적", 22, .6, 1.85, 2.5, biped("d8a880", "7a3a2a", "3a3028", "cloth", "d8b048", hat="hair", extra=[P_([.46, .14, .46], [0, 1.55, 0], "a02828", "head", "cloth")]), "hostile", ["badlands", "steppe", "highland", "autumn_valley"], 5, damage=4, xp=8, day=True, sound="hurt"); LT("bandit", ("ancient_coin", 0, 3), ("iron_ingot", 0, 1), ("bread", 0, 2))
E("bandit_archer", "산적 궁수", 18, .6, 1.85, 2.3, biped("d8a880", "4a5a2a", "3a3028", "cloth", "a08850", hat="hood"), "hostile", ["badlands", "steppe", "highland", "autumn_valley"], 4, damage=3, ranged="arrow", xp=8, day=True, sound="hurt"); LT("bandit_archer", ("arrow", 1, 6), ("ancient_coin", 0, 2), ("short_bow", 1, 1, .06))
E("stone_gargoyle", "석상 괴물", 30, .9, 1.4, 3.0, biped("7a7e86", "6a6e76", "5a5e66", "stone", "9aa0a8", 1.3, 1.0, e="ff5020", spat="stone", extra=[P_([.8, .5, .05], [q*.55, 1.05, .2], "5a5e66", "wing_a" if q > 0 else "wing_b", "stone") for q in (1, -1)]), "hostile", MO, 4, damage=5, flies=True, kb_resist=.4, xp=10, sound="rumble"); LT("stone_gargoyle", ("flint", 0, 2), ("rune_stone", 0, 1, .4))
E("cave_lurker", "동굴 잠복자", 28, .9, 1.0, 3.2, quadr("4a4854", "8a7a98", "spots", .6, .44, 1.0, .36, (.5, .34, .5), [.34, .12, .2], "2a2830", legw=.14, tail=[.12, .12, .8], e="ffffff"), "hostile", HA, 5, damage=5, min_depth=30, leaps=True, climbs=True, xp=9, sound="growl"); LT("cave_lurker", ("claw", 0, 2), ("raw_iron", 0, 2, .5))
E("knight", "저주받은 기사", 40, .7, 1.95, 2.0, biped("3a3a44", "6a7480", "4a525c", "plates", "2a3038", 1.9, 1.1, hat="helm", e="ff3040"), "hostile", ["obsidian_wastes"], 3, damage=7, kb_resist=.5, undead=True, armor=6, xp=14, sound="click"); LT("knight", ("steel_ingot", 0, 2), ("steel_sword", 1, 1, .04), ("iron_plate", 0, 2))
E("harpy", "하피", 20, .7, 1.4, 3.6, biped("e8c0a0", "a86a90", "e0a840", "feather", "f0d0e0", 1.4, .8, hat="hair", extra=[P_([.9, .5, .06], [q*.7, 1.0, .1], "b87aa0", "wing_a" if q > 0 else "wing_b", "feather", "f0d0e0") for q in (1, -1)]), "hostile", MO+["cloud_isles"], 5, damage=4, flies=True, day=True, xp=8, sound="hiss"); LT("harpy", ("feather", 1, 4), ("claw", 0, 1))
# ---------------------------------------------------------- bosses
def BO(id, kn, hp, w, h, sp, parts, dmg, bcolor, **k): E(id, kn, hp, w, h, sp, parts, "boss", [], 0, damage=dmg, boss=True, kb_resist=1.0, xp=120, bar=bcolor, **k)
BO("pharaoh", "모래의 파라오", 220, .9, 2.4, 2.0, biped("c8a868", "e8d0a0", "d0b070", "stripes", "2060b0", 2.4, 1.25, hat="crown", e="40f0e0", spat="stripes"), 8, "e8c860", summons="husk", ranged="ember", undead=True, sound="growl"); LT("pharaoh", ("ancient_coin", 8, 16), ("gold_block", 1, 3), ("rune_stone", 2, 4), ("golden_apple", 1, 2), ("tome_loot_3", 1, 1, .5))
BO("frost_queen", "서리 여왕", 240, .8, 2.3, 2.4, biped("d8f0ff", "80c0f0", "60a0e0", "glow", "ffffff", 2.2, 1.0, hat="crown", robe=True, e="2050ff", spat="glow"), 7, "80d0ff", summons="frostbone", ranged="frost_orb", effect=["freezing", 5, 0], glow=True, sound="hum"); LT("frost_queen", ("frost_core", 2, 4), ("sapphire", 3, 6), ("frost_ring", 1, 1, .5), ("blue_ice", 4, 8))
BO("spider_empress", "거미 여제", 200, 2.4, 1.8, 3.0, spidr("2a1830", "e02860", 2.4, "spots", "60ff60"), 8, "e02860", summons="cave_spider", climbs=True, leaps=True, effect=["poison", 8, 1], sound="hiss"); LT("spider_empress", ("silk", 8, 16), ("venom_gland", 3, 6), ("spider_eye", 3, 6), ("shadow_bow", 1, 1, .15))
BO("forest_guardian", "숲의 수호자", 260, 1.5, 3.0, 1.6, golemy("5a4428", "4a8a3a", "a0ff60", 1.15, "patch", [P_([1.3, .3, .9], [0, 2.4, 0], "3a7a30", "", "wool", "60b040")]), 10, "60c040", summons="snake", regen=1, sound="rumble"); LT("forest_guardian", ("nature_core", 2, 4), ("golem_heart", 1, 1), ("oak_log", 10, 20), ("nature_staff", 1, 1, .3))
BO("tide_colossus", "심해 거인", 280, 1.6, 3.0, 2.2, golemy("2a5a6a", "60c0b0", "ffe080", 1.15, "scales"), 10, "40a0c0", summons="drowned", swims=True, ranged="frost_orb", sound="rumble"); LT("tide_colossus", ("pearl", 4, 8), ("sea_amulet", 1, 1, .6), ("scale", 6, 12), ("sponge", 2, 4))
BO("flame_titan", "화염 거신", 320, 1.7, 3.2, 2.0, golemy("2a1210", "f06018", "ffe060", 1.25, "glow"), 12, "ff6020", summons="fire_imp", ranged="ember", fireproof=True, effect=["burning", 6, 0], glow=True, sound="rumble"); LT("flame_titan", ("fire_core", 3, 5), ("ruby", 4, 8), ("obsidium_ingot", 1, 3), ("ember_staff", 1, 1, .4))
BO("storm_drake", "폭풍 비룡", 300, 2.2, 2.6, 5.0, wyrm("3a4a6a", "f0e050", "a0b0c8", .9, "f0f060"), 10, "f0e050", flies=True, ranged="spark_orb", sound="thunder"); LT("storm_drake", ("storm_core", 2, 4), ("dragon_scale", 4, 8), ("topaz", 4, 8))
BO("obsidian_dragon", "흑요룡", 500, 2.8, 3.2, 5.5, wyrm("1c1230", "7a40d8", "3a2860", 1.15, "e060ff"), 14, "a050ff", flies=True, ranged="void_bolt", summons="void_walker", glow=False, sound="rumble"); LT("obsidian_dragon", ("dragon_scale", 10, 18), ("void_core", 3, 5), ("obsidium_ingot", 4, 8), ("hero_cape", 1, 1, .5), ("tome_sharp_3", 1, 1))
BO("golden_boar", "황금 멧돼지 왕", 260, 1.8, 2.0, 3.6, quadr("f3c53c", "fff0a0", "plates", 1.4, 1.2, 2.1, .7, (1.0, .94, .9), [.5, .4, .3], "ec8cab", legw=.4, ear=[.2, .28, .1], horn="tusk", mane="c08a1b"), 11, "f3c53c", charges=True, summons="boar", sound="oink"); LT("golden_boar", ("gold_block", 2, 5), ("piggy_charm", 1, 1), ("cooked_pork", 4, 8), ("tome_treasure_2", 1, 1, .6))
ents["golem"].update(hp=160, xp=80, bar="46c7de", kb_resist=1.0); loot["golem"] = base.loot["golem"]+[base.L("golem_heart", 1, 1)]
# ---------------------------------------------------------- people with trades: [cost id, n, result id, n]
def N(id, kn, parts, trades, **k): E(id, kn, 20, .6, 1.85, 1.1, parts, "npc", [], 0, trades=trades, sound="hum", **k); LT(id, ("ancient_coin", 0, 2))
C_ = "ancient_coin"; sk = "d8a880"
N("farmer", "농부", biped(sk, "8a7a4a", "5a4a34", hat="straw", nose="c89470"), [["wheat", 16, C_, 1], ["potato", 14, C_, 1], [C_, 1, "bread", 6], [C_, 2, "golden_carrot", 1], [C_, 1, "strawberry", 6], [C_, 1, "tomato_seeds", 6], [C_, 1, "corn_seeds", 6]])
N("smith_npc", "대장장이", biped(sk, "5a5a62", "3a3230", c2="d08040", hat="hair", nose="c89470", extra=[P_([.44, .7, .03], [0, .95, -.155], "6a4428")]), [["coal", 14, C_, 1], ["raw_iron", 6, C_, 1], [C_, 6, "iron_pickaxe", 1], [C_, 14, "steel_sword", 1], [C_, 10, "iron_chestplate", 1], [C_, 3, "gear", 2]])
N("librarian", "사서", biped(sk, "e8e0d0", "5a3a5a", c2="8a3040", hat="gat", robe=True, nose="c89470"), [["paper", 20, C_, 1], ["book", 4, C_, 1], [C_, 8, "tome_efficiency_1", 1], [C_, 8, "tome_unbreaking_1", 1], [C_, 14, "tome_protection_2", 1], [C_, 24, "tome_fortune_2", 1], [C_, 3, "map_paper", 2]])
N("cook_npc", "요리사", biped(sk, "f4f0ea", "4a4a52", c2="d04040", nose="c89470", extra=[P_([.44, .3, .44], [0, 1.98, 0], "ffffff", "head", "cloth", "e8e4dc")]), [["raw_beef", 8, C_, 1], ["egg", 12, C_, 1], [C_, 2, "bibimbap", 1], [C_, 2, "bulgogi", 1], [C_, 1, "gimbap", 3], [C_, 1, "tteokbokki", 1], [C_, 3, "strawberry_cake", 1]])
N("fisher", "어부", biped(sk, "3a6a8a", "3a4a5a", c2="e8d8a0", hat="cap", nose="c89470"), [["cod", 10, C_, 1], ["string", 16, C_, 1], [C_, 3, "fishing_rod", 1], [C_, 10, "steel_rod", 1], [C_, 4, "pearl", 1], [C_, 12, "tome_lure_2", 1]])
N("alchemist", "연금술사", biped(sk, "5a3a8a", "3a2458", c2="70f0c0", hat="wizard", robe=True, nose="c89470"), [["glowshroom", 10, C_, 1], ["venom_gland", 2, C_, 1], [C_, 3, "potion_healing", 1], [C_, 4, "potion_speed", 1], [C_, 4, "potion_night_vision", 1], [C_, 5, "potion_strength", 1], [C_, 2, "awkward_potion", 2]])
N("mason", "석공", biped(sk, "a08a70", "5a5048", c2="6a5a48", hat="cap", nose="c89470"), [["clay", 16, C_, 1], ["granite", 24, C_, 1], [C_, 1, "marble_bricks", 12], [C_, 1, "roof_black", 16], [C_, 1, "glazed_blue", 8], [C_, 6, "jade_vase", 1]])
N("tailor_npc", "재봉사", biped(sk, "d870a0", "7a3a6a", c2="ffe0f0", hat="hair", robe=True, nose="c89470"), [["cotton", 14, C_, 1], ["wool_white", 12, C_, 1], [C_, 8, "travel_cape", 1], [C_, 3, "cloth", 4], [C_, 2, "banner_red", 1], [C_, 4, "sofa_red", 1]])
N("wanderer", "떠돌이 상인", biped(sk, "2a5a9a", "c89a3a", c2="f0c040", hat="hood", robe=True, nose="c89470", extra=[P_([.5, .7, .3], [0, 1.1, .3], "8a6a40", "", "cloth", "5a4028")]), [[C_, 2, "seeker_scroll", 1], [C_, 3, "recall_scroll", 1], [C_, 5, "name_tag", 1], [C_, 12, "crystal", 2], [C_, 6, "cherry_sapling", 1], [C_, 6, "ghostwood_sapling", 1], [C_, 20, "feather_cape", 1], ["emerald", 1, C_, 8], ["ruby", 1, C_, 8]], roams=True)
N("guard", "마을 경비병", biped(sk, "8a94a2", "4a525c", "plates", "c83030", hat="helm", nose="c89470"), [["bone", 16, C_, 1], ["shadow_essence", 2, C_, 1], [C_, 4, "iron_sword", 1], [C_, 2, "arrow", 16], [C_, 6, "iron_shield", 1]], defends=True, damage=6)
N("elder", "촌장", biped("d0a078", "f0ece0", "c8c0b0", c2="a03030", hat="gat", robe=True, nose="c08c68", extra=[P_([.3, .34, .08], [0, 1.42, -.24], "f0f0f0", "head", "fur")]), [[C_, 10, "emerald", 1], [C_, 30, "golden_apple", 1], [C_, 18, "warpstone", 1], ["golem_heart", 1, C_, 30], ["dragon_scale", 1, C_, 12]])
N("pigfolk", "돼지족 상인", biped("f0a5a8", "a07020", "5a4020", c2="f3c53c", hat=None, extra=[P_([.22, .16, .1], [0, 1.58, -.26], "d97c84", "head")]+[P_([.12, .14, .06], [q*.18, 1.9, -.05], "d97c84", "head") for q in (1, -1)]), [["gold_ingot", 2, C_, 3], [C_, 4, "obsidian", 2], [C_, 8, "speed_ring", 1], [C_, 16, "piggy_charm", 1], ["apple", 12, C_, 1]], roams=True)
ents["villager"].update(trades=[["wheat", 20, C_, 1], ["apple", 8, C_, 1], [C_, 1, "apple", 6], [C_, 1, "torch", 12], [C_, 4, "iron_axe", 1], [C_, 3, "lantern", 2]])
for e in list(ents.values()):
    if e["kind"] in ("npc",): continue
    c = e["parts"][0]["color"]; c2 = e["parts"][0].get("color2") or mix(c, "ffffff", .5)
    if e["kind"] == "boss" or e["id"] == "magma_slimelet": continue
    I("spawn_"+e["id"], e["name"]+" 소환 구슬", EGGS, {**ramp(c), "1": c2}, spawn=e["id"], creative=True, category="소환", stack=16)
for b_ in [e for e in ents.values() if e["kind"] == "boss"]:
    src = {"golem": ["obsidian_shard", "iron_block"], "pharaoh": ["ancient_coin", "sandstone"], "frost_queen": ["frost_core", "blue_ice"], "spider_empress": ["spider_eye", "silk"], "forest_guardian": ["nature_core", "oak_log"], "tide_colossus": ["pearl", "sponge"], "flame_titan": ["fire_core", "magma"], "storm_drake": ["storm_core", "topaz_block"], "obsidian_dragon": ["void_core", "dragon_scale"], "golden_boar": ["gold_block", "truffle"]}[b_["id"]]
    I("totem_"+b_["id"], b_["name"]+"의 토템", ["..aaaa..", ".adddca.", ".a1cc1a.", ".accccb.", ".ab11ba.", "..abba..", ".aaccaa.", "..acca..", "..abba..", "..aaaa.."], {**ramp(b_["bar"]), "1": "1a1020"}, totem=b_["id"], stack=1, category="소환", desc="사용하면 보스가 나타난다")
    RP("totem_"+b_["id"], 1, ["XRX", "RYR", "XRX"], {"X": src[0], "Y": src[1], "R": "rune_stone"}, "altar")
