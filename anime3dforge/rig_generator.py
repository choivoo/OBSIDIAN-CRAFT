"""Humanoid armature + analytic automatic weights.

All garments and the body sample ONE continuous weight field, so stacked layers receive identical
weights at identical positions and cannot shear through each other at the joints."""
import bpy, numpy as np
import config as C, body_generator as B
from meshlib import *
BL = {}   # name -> (head, tail, parent)
SK = (65, 115, 163)
def layout():
    BL.clear(); add = lambda n, h, t, p=None: BL.__setitem__(n, (V(*h), V(*t), p))
    add("root", (0, 0, 0), (0, .15, 0)); add("hips", (0, .006, .930), (0, .004, 1.020), "root"); add("spine", (0, .004, 1.020), (0, .002, 1.140), "hips"); add("chest", (0, .002, 1.140), (0, .018, 1.400), "spine")
    add("neck", (0, .026, 1.415), (0, .024, 1.490), "chest"); add("head", (0, .024, 1.490), (0, .024, 1.725), "neck"); z = C.Z0
    add("jaw", (0, .010, z+.052), (0, -.060, z+.008), "head"); add("hair_front", (0, -.085, z+.20), (0, -.118, z+.10), "head"); add("hair_back", (0, .115, z+.14), (0, .100, z), "head"); add("ahoge", (.02, -.045, z+.25), (-.02, -.055, z+.285), "head")
    for n, s in SIDES:
        sd = lambda p: V(p[0]*s, p[1], p[2]); a, l = C.ARM, C.LEG
        add("eye."+n, sd((C.EYE["x"], -.045, z+C.EYE["z"])), sd((C.EYE["x"], -.085, z+C.EYE["z"])), "head"); add("hair_side."+n, sd((.112, 0, z+.13)), sd((.105, 0, z+.03)), "head")
        add("clavicle."+n, sd((.022, .020, 1.385)), sd(a["shoulder"]), "chest"); add("upper_arm."+n, sd(a["shoulder"]), sd(a["elbow"]), "clavicle."+n); add("forearm."+n, sd(a["elbow"]), sd(a["wrist"]), "upper_arm."+n); J = B.finger_joints()
        add("hand."+n, sd(a["wrist"]), sd(J["middle"][0]), "forearm."+n)
        for f, p in J.items():
            for k in range(3): add(f"{f}{k+1}.{n}", sd(p[k]), sd(p[k+1]), "hand."+n if k == 0 else f"{f}{k}.{n}")
        add("thigh."+n, sd(l["hip"]), sd(l["knee"]), "hips"); add("shin."+n, sd(l["knee"]), sd(l["ankle"]), "thigh."+n); add("foot."+n, sd(l["ankle"]), sd(l["ball"]), "shin."+n); add("toe."+n, sd(l["ball"]), sd(l["toe"]), "foot."+n)
        for k, an in enumerate(SK):
            p = [skirt(np.radians(an*s), q) for q in (.985, .72, .47)]; add(f"skirt{k+1}a.{n}", p[0], p[1], "hips"); add(f"skirt{k+1}b.{n}", p[1], p[2], f"skirt{k+1}a.{n}")
        x = .085 if s > 0 else .092; add("pendant."+n, (x*s, -.118, 1.01), (x*s, -.14, .85), "hips")
    add("pauldron", (.10, .024, 1.39), (.20, .024, 1.33), "chest"); add("cape_front", (.075, -.110, 1.34), (.080, -.131, 1.13), "chest"); add("cape_side", (.17, .02, 1.39), (.262, .015, 1.21), "chest"); add("cape_back", (.05, .115, 1.34), (.055, .152, 1.10), "chest")

def chain(p, names, radii):
    """Partition of unity along a bone chain; joint k blends over radii[k] along the bisector direction."""
    W = {}; rem = np.ones(len(p))
    for k in range(len(names)):
        if k == len(names)-1: h = np.zeros(len(p))
        else:
            j = BL[names[k+1]][0]; d = unit(unit(BL[names[k]][1]-BL[names[k]][0]) + unit(BL[names[k+1]][1]-BL[names[k+1]][0])); h = sstep(-radii[k], radii[k], (p-j) @ d)
        W[names[k]] = rem*(1-h); rem = rem*h
    return W
def acc(W, o, f): 
    for k, v in o.items(): W[k] = W.get(k, 0) + v*f
def w_torso(p):
    z = p[:, 2]; W = {}; a, b, c = sstep(.985, 1.055, z), sstep(1.095, 1.185, z), sstep(1.425, 1.475, z); W["hips"] = 1-a; W["spine"] = a*(1-b); ch = b*(1-c); W["neck"] = b*c
    for n, s in SIDES: k = .55*sstep(.075, .150, p[:, 0]*s)*sstep(1.27, 1.36, z); W["clavicle."+n] = ch*k; ch = ch - W["clavicle."+n]
    W["chest"] = ch; return W
def w_arm(p, n): return chain(p, ["clavicle."+n, "upper_arm."+n, "forearm."+n, "hand."+n], (.045, .050, .024))
def w_legs(p, only=None):
    W = {}; z = p[:, 2]; bw = .002+.034*sstep(.79, .87, z); r = {"L": sstep(-1, 1, p[:, 0]/bw)}; r["R"] = 1-r["L"]; h = sstep(.985, .80, z)*(1-.55*np.exp(-(p[:, 0]/.035)**2)*sstep(.70, .84, z)*(not only))
    for n, s in SIDES:
        m = r[n] if not only else np.full(len(p), float(only == n)); q = chain(p, ["thigh."+n, "shin."+n, "foot."+n, "toe."+n], (.085, .035, .022)); acc(W, q, m*h)
    W["hips"] = 1-h; return W
def w_skirt(p):
    a = np.degrees(np.arctan2(p[:, 0], -(p[:, 1]-.03))); z = p[:, 2]; W = {}; hip = sstep(.90, .985, z); lo = sstep(.79, .65, z); nodes = [(-SK[2]-34, None)] + []; ks = [(s*an, k, n) for n, s in SIDES for k, an in enumerate(SK)]; ks.sort(); A = np.array([q[0] for q in ks], float)
    ext = np.r_[A[-1]-360, A, A[0]+360]; i = np.clip(np.searchsorted(ext, a, "right")-1, 0, len(ext)-2); f = np.clip((a-ext[i])/(ext[i+1]-ext[i]), 0, 1); f = f*f*(3-2*f)
    cross = (np.abs(a) < 65); f = np.where(cross, (a > 0).astype(float), f)          # front opening: sides never mix
    cross = (np.abs(a) > SK[2]); f = np.where(cross, (np.where(a > 0, 0., 1.)), f)    # rear slit likewise
    for off, w in ((0, 1-f), (1, f)):
        for q, (_, k, n) in enumerate(ks):
            m = ((i+off-1) % len(ks) == q)*w*(1-hip)
            if m.any(): acc(W, {f"skirt{k+1}a.{n}": 1-lo, f"skirt{k+1}b.{n}": lo}, m)
    W["hips"] = hip; return W
def w_cape(p):
    W = {}; low = sstep(1.375, 1.20, p[:, 2])*.9; t = w_torso(p); acc(W, t, 1-low); fr = sstep(.02, -.10, p[:, 1]); bk = sstep(.04, .12, p[:, 1]); sd_ = np.clip(1-fr-bk, 0, 1); q = fr+bk+sd_; arm = .45*sstep(.12, .22, p[:, 0])
    acc(W, {"cape_front": fr/q, "cape_back": bk/q, "cape_side": sd_/q}, low*(1-arm)); acc(W, {"upper_arm.L": 1.}, low*arm); return W
def w_hair(p):
    q = p - V(0, .01, C.Z0); W = {}; az = np.degrees(np.arctan2(q[:, 0], -q[:, 1])); t = .85*sstep(.115, .0, q[:, 2]); f = {"hair_side.L": sstep(20, 70, az)*sstep(165, 115, az), "hair_side.R": sstep(-20, -70, az)*sstep(-165, -115, az), "hair_back": sstep(115, 165, np.abs(az)), "hair_front": sstep(70, 20, np.abs(az))}; s = sum(f.values())
    acc(W, {k: v/s for k, v in f.items()}, t); ah = sstep(.262, .280, q[:, 2]); W["ahoge"] = ah; W["head"] = (1-t)-ah; return W
def w_head(p):
    q = p - V(0, 0, C.Z0); nk = sstep(.012, -.030, q[:, 2])*sstep(-.055, -.02, q[:, 1]); jw = sstep(C.MOUTH["z"]-.001, C.MOUTH["z"]-.017, q[:, 2])*sstep(.045, -.045, q[:, 1])*sstep(-.012, 0, q[:, 2])*(1-nk); return {"neck": nk, "jaw": jw, "head": 1-nk-jw}
def w_body(p):
    W = {}; ax = np.abs(p[:, 0]); arm = sstep(.128, .150, ax)*sstep(.93, .99, p[:, 2] + (ax > .2)*.3); leg = (1-arm)*sstep(.95, .90, p[:, 2])
    acc(W, w_torso(p), (1-arm)*(1-leg)); acc(W, w_legs(p), leg)
    for n, s in SIDES:
        m = arm*(p[:, 0]*s > 0); q = w_arm(p, n); hand = q.pop("hand."+n); acc(W, q, m); hand = hand*m
        d = {}         # nearest finger chain for vertices past the palm
        for f in B.FINGERS.keys() | {"thumb"}:
            best = np.full(len(p), 9.)
            for k in range(1, 4): a, b, _ = BL[f"{f}{k}.{n}"]; t = np.clip((p-a) @ (b-a)/((b-a) @ (b-a)), 0, 1); best = np.minimum(best, np.linalg.norm(p-a-t[:, None]*(b-a), axis=1))
            d[f] = best
        F = sorted(d); near = np.argmin(np.stack([d[f] for f in F]), 0); used = np.zeros(len(p))
        for i, f in enumerate(F):
            j, t, _ = BL[f"{f}1.{n}"]; g = sstep(-.006, .008, (p-j) @ unit(t-j))*(near == i)*(d[f] < .020); acc(W, chain(p, [f"{f}{k}.{n}" for k in (1, 2, 3)], (.006, .005)), g*hand); used += g
        acc(W, {"hand."+n: 1.}, hand*(1-used))
    return W
def field(rule, p):
    if rule.startswith("rigid:"): return {rule[6:]: np.ones(len(p))}
    if rule.startswith("arm."): return w_arm(p, rule[4:])
    if rule.startswith("leg."): return w_legs(p, rule[4:])
    return {"torso": w_torso, "belt": lambda q: {"hips": np.ones(len(q))}, "legs": w_legs, "skirt": w_skirt, "cape": w_cape, "hair": w_hair, "head": w_head, "body": w_body}[rule](p)

def build():
    layout(); arm = bpy.data.armatures.new("Rig"); ob = bpy.data.objects.new("Character_Rig", arm); collection("Rig").objects.link(ob); bpy.context.view_layer.objects.active = ob; bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, p) in BL.items():
        b = arm.edit_bones.new(n); b.head, b.tail = h, t; b.use_deform = n != "root"
        if p: b.parent = arm.edit_bones[p]; b.use_connect = bool(np.linalg.norm(h-BL[p][1]) < 1e-6)
    bpy.ops.object.mode_set(mode="OBJECT"); ob.show_in_front = True; arm.display_type = "STICK"
    for name, test in (("Body", lambda n: True), ("Hair", lambda n: "hair" in n or n == "ahoge"), ("Cloth", lambda n: n.startswith(("skirt", "cape", "pendant", "pauldron"))), ("Fingers", lambda n: n[:-3] in ("index", "middle", "ring", "pinky", "thumb"))):
        c = arm.collections.new(name)
        for b in arm.bones: 
            if test(b.name): c.assign(b)
    for b in ob.pose.bones: b.rotation_mode = "QUATERNION"
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.get("bind")]:
        me = o.data; p = np.empty(len(me.vertices)*3); (me.shape_keys.key_blocks[0].data if me.shape_keys else me.vertices).foreach_get("co", p); p = p.reshape(-1, 3); W = field(o["bind"], p); names = list(W); M = np.clip(np.stack([np.broadcast_to(W[n], len(p)) for n in names], 1), 0, None)
        if M.shape[1] > 4: M[M < np.sort(M, 1)[:, -4][:, None]] = 0             # game-ready: max 4 influences
        M[M < .004] = 0; M /= M.sum(1, keepdims=True)
        for k, n in enumerate(names):
            idx = np.nonzero(M[:, k])[0]
            if not len(idx): continue
            g = o.vertex_groups.get(n) or o.vertex_groups.new(name=n); w = np.round(M[idx, k], 3); full = idx[w >= .999]
            if len(full): g.add(full.tolist(), 1., "REPLACE")
            for i, x in zip(idx[w < .999].tolist(), w[w < .999].tolist()): g.add((i,), x, "REPLACE")
        o.parent = ob; m = o.modifiers.new("Armature", "ARMATURE"); m.object = ob; o.modifiers.move(len(o.modifiers)-1, 0)
    return ob
