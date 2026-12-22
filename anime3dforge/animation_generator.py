"""Looping clips authored as periodic functions; pelvis height is solved from foot contact (no floating)."""
import bpy, math, numpy as np
from mathutils import Quaternion, Matrix, Vector
import config as C
S, Co, pi2 = math.sin, math.cos, 2*math.pi
bump = lambda p, c, w: math.exp(-((((p-c+.5) % 1)-.5)/w)**2)
def keyed(p, ks):
    p %= 1.; x = [k[0] for k in ks]; i = max(j for j in range(len(ks)) if x[j] <= p + 1e-9); i = min(i, len(ks)-2); t = (p-x[i])/(x[i+1]-x[i]); t = t*t*(3-2*t); return ks[i][1]*(1-t)+ks[i+1][1]*t

def ground(P):
    """Lowest contact point of both feet in the sagittal plane -> pelvis offset that puts it on z=0."""
    L = C.LEG; lo = 9
    for n in "LR":
        a = [math.radians(P.get(b+"."+n, (0, 0, 0))[0]) for b in ("thigh", "shin", "foot")]; h = math.radians(P.get("hips", (0, 0, 0))[0]); rot = lambda v, q: (v[0]*Co(q)-v[1]*S(q), v[0]*S(q)+v[1]*Co(q))
        o = (L["hip"][1], L["hip"][2]); k = (L["knee"][1]-o[0], L["knee"][2]-o[1]); f = (L["ankle"][1]-L["knee"][1], L["ankle"][2]-L["knee"][2]); base = o[1]+rot(k, a[0]+h)[1]+rot(f, a[0]+a[1]+h)[1]
        for c in ((.078, 0.), (-.080, .006)): lo = min(lo, base + rot((c[0]-L["ankle"][1], c[1]-L["ankle"][2]), sum(a)+h)[1])
        tb = math.radians(P.get("toe."+n, (0, 0, 0))[0]); b = rot((L["ball"][1]-L["ankle"][1], L["ball"][2]-L["ankle"][2]), sum(a)+h); lo = min(lo, base + b[1] + rot((-.152-L["ball"][1], .008-L["ball"][2]), sum(a)+h+tb)[1])
    return -lo
def cloth(P, t, lift=0., sway=0., side=0.):
    """Coat, cape, hair and pendants react to the legs with a small phase lag."""
    for n, s in (("L", 1), ("R", -1)):
        th = P.get("thigh."+n, (0, 0, 0))[0]; f, b = min(th, 0), max(th, 0)
        P["skirt1a."+n] = (f*.42+lift*.25, -s*(abs(f)*.10+lift*.25), 0); P["skirt1b."+n] = (f*.12+lift*.35+sway*S(pi2*t+1.0), 0, 0); P["skirt2a."+n] = (b*.40+f*.12+lift*.55, -s*(2+abs(th)*.10+lift*.12), 0); P["skirt2b."+n] = (lift*.5+sway*S(pi2*t+1.4), 0, 0); P["skirt3a."+n] = (b*.62+lift*.8, 0, 0); P["skirt3b."+n] = (lift*.45+sway*1.3*S(pi2*t+1.9), side, 0)
        P["pendant."+n] = (sway*.8*S(pi2*t+s)+f*.25, 0, 0); P["hair_side."+n] = (sway*.35*S(pi2*t+2), side*.6, 0)
    P["hair_back"] = (sway*.5*S(pi2*t+2.2)+lift*.25, side*.4, 0); P["hair_front"] = (sway*.12*S(pi2*t+2), 0, 0); P["ahoge"] = (sway*.9*S(2*pi2*t+1), sway*.6*S(pi2*t), 0)
    P["cape_back"] = (sway*S(pi2*t+1.5)+lift*.7, 0, 0); P["cape_side"] = (lift*.25, -2-lift*.15, 0); P["cape_front"] = (sway*.25*S(pi2*t+1)-1, 0, 0); return P
def fingers(P, curl, n=None):
    for m, s in (("L", 1), ("R", -1)):
        if n and m != n: continue
        for f, k in (("index", .8), ("middle", 1), ("ring", 1.1), ("pinky", 1.2)):
            for j in (1, 2, 3): P[f"{f}{j}.{m}"] = (0, s*curl*k*(.8 if j == 1 else 1), 0)
        P[f"thumb2.{m}"] = (0, s*curl*.4, 0)
    return P

def idle(t):
    b = S(pi2*t); P = {"spine": (-.6*b, 0, 0), "chest": (-1.3*b, 0, .6*S(pi2*t+.6)), "neck": (.6*b, 0, 0), "head": (.7*b+.5, 1.0*S(pi2*t+.8), 1.6*S(pi2*t)), "clavicle.L": (0, -1.1*b, 0), "clavicle.R": (0, 1.1*b, 0), "upper_arm.L": (1, 1.5+.9*b, 0), "upper_arm.R": (1, -1.5-.9*b, 0), "forearm.L": (-7-1.2*b, 0, 0), "forearm.R": (-7-1.2*b, 0, 0)}
    return cloth(fingers(P, 9), t, 0, 1.6), (0, 0, 0), {"Blink": blink(t, (.22, .74), 72)}
def blink(t, at, n): 
    v = 0
    for c in at:
        f = (t-c)*n; v = max(v, 0 if f < -2 or f > 5 else (f+2)/2 if f < 0 else 1 if f < 1 else 1-(f-1)/4)
    return v
def blinking(t):
    P, l, _ = idle(t); return P, l, {"Blink": blink(t, (.18, .52, .62), 48)}
def gait(t, thigh, bias, knee, foot, arm, elbow, twist, lean, flight=0.):
    P = {}
    for n, s, p in (("L", 1, t % 1), ("R", -1, (t+.5) % 1)):
        th = -(thigh*Co(pi2*p)+bias); k = knee(p); P["thigh."+n] = (th, 0, 0); P["shin."+n] = (k, 0, 0); P["foot."+n] = (foot(p)-th-k-lean*.0, 0, 0); P["toe."+n] = (-22*bump(p, .54, .07), 0, 0)
        P["upper_arm."+n] = (arm*Co(pi2*p)+2, s*(-5), 0); P["forearm."+n] = (-elbow[0]+elbow[1]*Co(pi2*p), 0, 0); P["clavicle."+n] = (0, 0, s*2.5*Co(pi2*p))
    c = Co(pi2*t); P["hips"] = (0, 1.6*S(pi2*t), twist*.6*c); P["spine"] = (lean*.45, -1.2*S(pi2*t), -twist*.8*c); P["chest"] = (lean*.55, 0, -twist*.9*c); P["neck"] = (-lean*.4, 0, twist*.5*c); P["head"] = (-lean*.45, 0, twist*.6*c)
    return P
def walk(t):
    P = gait(t, 23, 3, lambda p: 5+54*bump(p, .73, .125)+9*bump(p, .13, .08), lambda p: keyed(p, [(0, -17), (.09, 0), (.40, 0), (.58, 36), (.72, 30), (.90, -12), (1, -17)]), 19, (17, 7), 6, 2.5); cloth(P, 2*t, 5, 3.0); fingers(P, 14)
    return P, (.012*S(pi2*t), 0, ground(P)), {"Blink": blink(t, (.4,), 56)}
def run(t):
    P = gait(t, 37, 10, lambda p: 16+68*bump(p, .70, .15)+22*bump(p, .12, .09), lambda p: keyed(p, [(0, -6), (.08, 4), (.24, 8), (.40, 48), (.62, 62), (.88, 2), (1, -6)]), 34, (78, 12), 9, 11); cloth(P, 2*t, 17, 4.5); fingers(P, 48)
    return P, (0, 0, ground(P) + .050*max(0, S(2*pi2*(t-.30)))), {}
def turn(t):
    """Quarter turn to the character's left and back, two steps each way; the head leads, the coat trails."""
    e = lambda x, a, b: (lambda q: q*q*(3-2*q))(min(max((x-a)/(b-a), 0), 1)); yaw = lambda x: 90*(e(x, .10, .42)-e(x, .58, .90)); y = yaw(t); lead = yaw(t+.055)-y; lag = yaw(t-.05)-y; P, _, _ = idle(t)
    for n, c in (("L", (.18, .66)), ("R", (.33, .82))):
        u = max(bump(t, c[0], .055), bump(t, c[1], .055)); P["thigh."+n] = (-24*u, 0, 0); P["shin."+n] = (42*u, 0, 0); P["foot."+n] = (-18*u+12*u, 0, 0)
    P["head"] = (0, 0, lead*.75); P["chest"] = (1, 0, lead*.30); P["spine"] = (0, 0, lead*.2); cloth(P, t, abs(lag)*.22, 2, 0)
    for k in P:
        if k.startswith(("skirt", "cape", "hair")): r = P[k]; P[k] = (r[0], r[1], r[2]+lag*(.30 if k[:4] != "hair" else .15))
    P["root"] = (0, 0, y); return P, (0, 0, ground(P)), {"Blink": blink(t, (.14, .62), 72)}
def present(t):
    """Greeting: settle into contrapposto, open the right hand to the viewer, smile, return."""
    e = lambda x, a, b: (lambda q: q*q*(3-2*q))(min(max((x-a)/(b-a), 0), 1)); k = e(t, .06, .30)*(1-e(t, .76, .97)); b = S(pi2*t*2); P, _, _ = idle(t)
    def ad(n, r): q = P.get(n, (0, 0, 0)); P[n] = tuple(a+c*k for a, c in zip((*q, 0), (*r, 0)[:4]))
    ad("hips", (0, 2.5, 5)); ad("spine", (0, -2.5, -3)); ad("chest", (-2, -1.5, -5)); ad("head", (3, -5, 5)); ad("clavicle.R", (0, 4, 0)); ad("upper_arm.R", (-16, 17, 0)); ad("forearm.R", (-58, 0, -34, -34)); ad("hand.R", (10, 0, 0, -38)); ad("upper_arm.L", (6, -5, 0)); ad("forearm.L", (-12, 0, 0)); ad("thigh.R", (-7, 1, 0)); ad("shin.R", (12, 0, 0)); ad("foot.R", (-5, 0, 0)); fingers(P, 9-6*k, "R")
    return P, (0, 0, ground(P)), {"Smile": k, "Blink": blink(t, (.27, .60), 96)}
CLIPS = {"Idle": (idle, 72), "Blink": (blinking, 48), "Walk": (walk, 28), "Run": (run, 18), "Turn": (turn, 72), "Presentation": (present, 96)}

def apply(rig, head, fn, t):
    P, loc, face = fn(t); 
    for b in rig.pose.bones:
        r = P.get(b.name, (0, 0, 0)); Q = Matrix.Rotation(math.radians(r[2]), 3, "Z") @ Matrix.Rotation(math.radians(r[1]), 3, "Y") @ Matrix.Rotation(math.radians(r[0]), 3, "X") @ Matrix.Rotation(math.radians(r[3] if len(r) > 3 else 0), 3, "Z"); R = b.bone.matrix_local.to_3x3(); q = (R.inverted() @ Q @ R).to_quaternion()
        b.rotation_quaternion = q; b.location = (R.inverted() @ Vector(loc)) if b.name == "hips" else (0, 0, 0)
    for k in head.data.shape_keys.key_blocks[1:]: k.value = min(1, max(0, face.get(k.name, 0)))
    return P, face
def build():
    rig = bpy.data.objects["Character_Rig"]; head = bpy.data.objects["Head"]; sk = head.data.shape_keys; rig.animation_data_create(); sk.animation_data_create(); start = 1
    for name, (fn, n) in CLIPS.items():
        a = bpy.data.actions.new(name); f = bpy.data.actions.new(name+"_Face"); a.use_fake_user = f.use_fake_user = True; rig.animation_data.action = a; sk.animation_data.action = f; step = 1 if n <= 28 else 2; prev = {}
        used = set(); [used.update(fn(i/16)[0].keys()) for i in range(16)]
        for i in range(0, n+1, step):
            apply(rig, head, fn, (i % n)/n)
            for b in rig.pose.bones:
                if b.name not in used and b.name != "hips": continue
                if b.name in prev and prev[b.name].dot(b.rotation_quaternion) < 0: b.rotation_quaternion.negate()
                prev[b.name] = b.rotation_quaternion.copy(); b.keyframe_insert("rotation_quaternion", frame=1+i)
                if b.name == "hips": b.keyframe_insert("location", frame=1+i)
        for i in range(0, n+1):
            fc = fn((i % n)/n)[2]
            for k in sk.key_blocks[1:]:
                if k.name in ("Blink", "Smile"): k.value = fc.get(k.name, 0); k.keyframe_insert("value", frame=1+i)
        a.use_cyclic = f.use_cyclic = True; a.use_frame_range = f.use_frame_range = True; a.frame_start = f.frame_start = 1; a.frame_end = f.frame_end = 1+n
        for d, act in ((rig.animation_data, a), (sk.animation_data, f)):
            slot = d.action_slot; d.action = None; t = d.nla_tracks.new(); t.name = name; s = t.strips.new(name, 1, act); s.action_slot = slot; t.mute = True
    for b in rig.pose.bones: b.rotation_quaternion = (1, 0, 0, 0); b.location = (0, 0, 0)
    for k in sk.key_blocks[1:]: k.value = 0
    activate("Idle")
def activate(name):
    """Make one clip the active action on rig and face."""
    rig = bpy.data.objects["Character_Rig"]; sk = bpy.data.objects["Head"].data.shape_keys
    for d, a in ((rig.animation_data, bpy.data.actions[name]), (sk.animation_data, bpy.data.actions[name+"_Face"])): d.action = a; d.action_slot = a.slots[0]
    bpy.context.scene.frame_start = 1; bpy.context.scene.frame_end = CLIPS[name][1]
def rest():
    rig = bpy.data.objects["Character_Rig"]; sk = bpy.data.objects["Head"].data.shape_keys; rig.animation_data.action = None; sk.animation_data.action = None
    for b in rig.pose.bones: b.rotation_quaternion = (1, 0, 0, 0); b.location = (0, 0, 0)
    for k in sk.key_blocks[1:]: k.value = 0
