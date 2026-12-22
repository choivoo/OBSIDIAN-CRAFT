"""One continuous, watertight, all-quad humanoid (torso, legs, feet, arms, hands, separate fingers)."""
import numpy as np, bpy
import config as C
from meshlib import *

BODY_ROWS = [(.840, .128, -.082, .100), (.880, .134, -.088, .104), (.920, .134, -.092, .100)] + list(C.TORSO_ROWS)
LEG_R = [(0, .070, .076), (.10, .069, .075), (.28, .062, .066), (.46, .052, .054), (.53, .048, .050), (.62, .047, .052), (.74, .043, .048), (.90, .033, .036), (1, .030, .034)]
ARM_R = [(0, .047, .050), (.15, .044, .047), (.35, .037, .038), (.52, .032, .033), (.65, .032, .033), (.85, .025, .027), (1, .020, .026)]
def leg_path(): 
    L = C.LEG; return [V(*L["hip"]) + V(.0, 0, -.06), (V(*L["hip"])+V(*L["knee"]))/2 + V(.001, -.006, 0), V(*L["knee"]), (V(*L["knee"])+V(*L["ankle"]))/2 + V(.002, .014, 0), V(*L["ankle"])]
def arm_path():
    A = C.ARM; s, e, w = (V(*A[k]) for k in ("shoulder", "elbow", "wrist")); return [s, (s+e)/2 + V(.003, 0, .002), e, (e+w)/2 + V(.001, -.001, 0), w]
def leg_s(): return limb(leg_path(), LEG_R)
def arm_s(): return limb(arm_path(), ARM_R)

class Shell:
    def __init__(s): s.v, s.f = [], []
    def pts(s, P): i = len(s.v); s.v += [tuple(p) for p in np.asarray(P).reshape(-1, 3)]; return list(range(i, len(s.v)))
    def compact(s):
        u = sorted({i for f in s.f for i in f}); r = {k: i for i, k in enumerate(u)}; s.v = [s.v[k] for k in u]; s.f = [[r[i] for i in f] for f in s.f]
    def bridge(s, a, b):
        n = len(a); s.f += [[a[i], a[(i+1) % n], b[(i+1) % n], b[i]] for i in range(n)]
    def match(s, ring, P):
        """Reorder candidate ring P (k,3) to minimise twist against existing ring; returns order."""
        A = np.array([s.v[i] for i in ring]); n = len(P); best = None; A = A - A.mean(0); Q = P - P.mean(0)
        for d in (1, -1):
            for r in range(n):
                o = [(r + d*i) % n for i in range(n)]; e = np.sum((A - Q[o])**2)
                if best is None or e < best[0]: best = (e, o)
        return best[1]

def legs(sh, ring, off, tmax=1., rows=16, feet=False):
    """Split a 32-vertex pelvis ring into two 24-vertex legs through a shared crotch strip."""
    P = np.array([sh.v[i] for i in ring]); a, b = P[0], P[16]; t = np.linspace(0, 1, 9)[1:-1][:, None]
    cr = a + (b - a) * t; cr[:, 2] -= .020 * np.sin(np.pi * t[:, 0]); cr[:, 0] = 0; crotch = sh.pts(cr)
    S = leg_s()
    for s in (1, -1):
        half = ring[0:17] if s > 0 else [ring[0]] + ring[:15:-1]
        loop = half + crotch[::-1]; ang = np.arange(24)/24*2*np.pi; o = None; prev = loop
        for k, tt in enumerate(np.linspace(.07, tmax, rows)):
            R = side(S(np.full(24, tt), ang, off), s)
            if k == 0: o = sh.match(loop, R)
            R = R[o]
            if k < 2:   # blend out of the pelvis shape, keep legs apart
                L = np.array([sh.v[i] for i in loop]); R[:, 0] = s*np.maximum(R[:, 0]*s, .004); R[:, 2] = np.minimum(R[:, 2], L[:, 2]-.012*(k+1))
            cur = sh.pts(R); sh.bridge(prev, cur); prev = cur
        if feet: foot(sh, prev, s)
        else: yield prev

FOOT = [(-.010, .078, .012, .040), (-.052, .066, .008, .036), (-.092, .046, .008, .039), (-.122, .034, .009, .034), (-.140, .026, .012, .020)]
def foot(sh, ring, s):
    A = np.array([sh.v[i] for i in ring]); c = A.mean(0); d = A - c; ax = np.arctan2(d[:, 0]*s, -d[:, 1])   # 0 = front
    ca, sa = np.cos(ax), np.sin(ax); cx = c[0]
    R = np.c_[cx + s*sa*.032, .036 + -ca*.044, .066 + ca*.012]; cur = sh.pts(R); sh.bridge(ring, cur); prev = cur
    R = np.c_[cx + s*sa*.033, .032 - ca*.052, .040 + ca*.034]; cur = sh.pts(R); sh.bridge(prev, cur); prev = cur
    for y, top, bot, w in FOOT:
        R = np.c_[cx + s*(sa*w + .004), np.full(24, y) + .012*(1-ca), (top+bot)/2 + ca*(top-bot)/2]; cur = sh.pts(R); sh.bridge(prev, cur); prev = cur
    m = sh.pts([R.mean(0) + V(0, -.004, 0)])[0]; sh.f += [[prev[i], prev[i+1], prev[(i+2) % 24], m] for i in range(0, 24, 2)]

def hand_frame():
    A = C.ARM; w, t = V(*A["wrist"]), V(*A["tip"]); D = unit(t - w); N = unit(V(1, -.10, 0) - D*np.dot(V(1, -.10, 0), D)); return w, D, unit(np.cross(D, N)) * (1 if np.cross(D, N)[1] < 0 else -1), N
FINGERS = dict(index=(.060, .026), middle=(.067, .009), ring=(.062, -.009), pinky=(.049, -.025)); PALM = .072
def finger_joints():
    """Joint positions (left hand) shared with the rig."""
    w, D, W, N = hand_frame(); out = {}
    for f, (L, x) in FINGERS.items():
        b = w + D*(PALM - .004*abs(x)/.03) + W*x*.98; spread = W*x*.10; pts = [b]
        for k, l in enumerate((.42, .31, .27)):
            g = np.radians(8 + 13*k); pts.append(pts[-1] + unit(D*np.cos(g) - N*np.sin(g) + spread*3) * L*l)
        out[f] = pts
    b = w + D*.026 + W*.024 - N*.003; pts = [b]
    for d, l in ((D*.62 + W*.72 - N*.28, .026), (D*.86 + W*.42 - N*.24, .023), (D*.96 + W*.16 - N*.2, .019)): pts.append(pts[-1] + unit(d)*l)
    out["thumb"] = pts; return out

def digit(sh, ring, pts, r, s):
    """8-vertex loft along finger joints, anchored on ring (corner,mid,corner,...)."""
    A = np.array([sh.v[i] for i in ring]); A = side(A, s); pts = np.array(pts); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]; d /= d[-1]
    off = A - A.mean(0); prev = ring; T0 = unit(pts[1]-pts[0]); base = unit(off - np.outer(off @ T0, T0)); m0 = np.linalg.norm(off, axis=1)
    for t, k in ((.10, 1.0), (.30, .97), (.42, .99), (.55, .93), (.70, .93), (.82, .88), (.93, .74), (.985, .45)):
        c = spline(d, pts, np.array(t)); T = unit(spline(d, pts, np.array(min(t+.02, 1))) - spline(d, pts, np.array(t-.02)))
        q = unit(base - np.outer(base @ T, T)); blend = max(0, 1 - t/.25); R = c + q * (r*k*(1-blend) + m0*.96*blend)[:, None]
        cur = sh.pts(side(R, s)); sh.bridge(prev, cur); prev = cur
    m = sh.pts(side(pts[-1][None], s))[0]; sh.f += [[m, prev[i-1], prev[i], prev[i+1]] for i in (2, 4, 6)] + [[m, prev[7], prev[0], prev[1]]]

def arms(sh, holes):
    ang = np.pi/2 + (4 - np.arange(20))*np.pi/10; S = arm_s(); w, D, W, N = hand_frame(); J = finger_joints()
    for s, hole in holes.items():
        prev = None
        for t in (.06, .14, .24, .35, .43, .49, .55, .62, .72, .82, .92, 1.0):
            R = side(S(np.full(20, t), ang), s); cur = sh.pts(R)
            if prev is None:
                o = sh.match(cur, np.array([sh.v[i] for i in hole])); sh.bridge(cur, [hole[i] for i in o])
            else: sh.bridge(prev, cur)
            prev = cur
        x = np.r_[np.linspace(-1, 1, 9), 1.13, np.linspace(1, -1, 9), -1.13]; y = np.r_[np.ones(9), 0, -np.ones(9), 0]; y = y * (1 - .30*np.abs(x)**4*(np.abs(x) <= 1))
        rings = [prev]
        for l, hw, ht in ((.012, .0235, .0165), (.024, .0275, .0155), (.040, .0315, .0140), (.056, .0335, .0125), (.070, .0340, .0105)):
            c = w + D*l; R = c + np.outer(x*hw, W) + np.outer(y*ht, N) - N*.004*(l/.07) + np.outer(-.006*np.abs(x)**2*(l/.07), D); rings.append(sh.pts(side(R, s)))
        for i in range(5):
            a, b = rings[i], rings[i+1]
            for k in range(20):
                if i in (2, 3) and k in (8, 9): continue        # thumb opening
                sh.f.append([a[k], a[(k+1) % 20], b[(k+1) % 20], b[k]])
        a, b, c = rings[2], rings[3], rings[4]
        digit(sh, [a[8], a[9], a[10], b[10], c[10], c[9], c[8], b[8]], J["thumb"], .0088, s)
        e = rings[5]; top = lambda i: e[i]; bot = lambda i: e[18-i]
        mids = {0: e[19], 8: e[9]}
        for i in (2, 4, 6): mids[i] = sh.pts([(np.array(sh.v[top(i)]) + np.array(sh.v[bot(i)]))/2])[0]
        for k, f in enumerate(("pinky", "ring", "middle", "index")):
            i = 2*k; digit(sh, [top(i), top(i+1), top(i+2), mids[i+2], bot(i+2), bot(i+1), bot(i), mids[i]], J[f], {"pinky": .0070, "index": .0080, "middle": .0082, "ring": .0079}[f], s)

def build():
    sh = Shell(); n = 32; phi = np.arange(n)/n*2*np.pi
    zs = [1.462, 1.448, 1.432, 1.415, 1.398, 1.370, 1.342, 1.314, 1.286, 1.25, 1.21, 1.17, 1.13, 1.09, 1.05, 1.01, .97, .93, .89, .855]
    rows = []
    for z in zs: rows.append(sh.pts(ring_surface(BODY_ROWS, phi, np.full(n, z), -.013 if z < 1.43 else -.013 + .012*(z-1.43)/.03)))
    holes = {}
    for i in range(len(rows)-1):
        for k in range(n):
            if 4 <= i < 8 and (5 <= k < 11 or 21 <= k < 27): continue
            sh.f.append([rows[i][k], rows[i][(k+1) % n], rows[i+1][(k+1) % n], rows[i+1][k]])
    for s, k0 in ((1, 5), (-1, 21)):
        holes[s] = [rows[4][k] for k in range(k0, k0+6)] + [rows[r][k0+6] for r in range(4, 8)] + [rows[8][k] for k in range(k0+6, k0, -1)] + [rows[r][k0] for r in range(8, 4, -1)]
    top = sh.pts([np.mean([sh.v[i] for i in rows[0]], axis=0)])[0]; sh.f += [[rows[0][i], rows[0][i+1], rows[0][(i+2) % n], top] for i in range(0, n, 2)]
    list(legs(sh, rows[-1], -.004, feet=True)); arms(sh, holes)
    sh.compact(); v = np.array(sh.v); mb = Mesh(); uv = np.c_[v[:, 0]*.5+.5, v[:, 2]/1.8] + np.c_[v[:, 1]*.25, 0*v[:, 1]]
    mb.add(v, sh.f, uv, "skin"); ob = mb.build("Body", "Body", "body", outline=.0009, subsurf=1)
    # only hands, wrists stay unmasked: hidden skin can never poke through the outfit
    g = ob.vertex_groups.new(name="visible_skin"); w = V(*C.ARM["wrist"])
    g.add([i for i, p in enumerate(v) if abs(p[0]) > .27 and p[2] < .935], 1, "REPLACE")
    m = ob.modifiers.new("HideUnderClothes", "MASK"); m.vertex_group = "visible_skin"; ob.modifiers.move(1, 0)
    return ob

def trousers():
    sh = Shell(); n = 32; phi = np.arange(n)/n*2*np.pi
    rows = [sh.pts(ring_surface(BODY_ROWS, phi, np.full(n, z), -.006)) for z in (1.03, 1.0, .97, .93, .89, .855)]
    for a, b in zip(rows, rows[1:]): sh.bridge(a, b)
    ends = list(legs(sh, rows[-1], .004, tmax=.62, rows=16))
    for r in [rows[0]] + ends:
        c = sh.pts([np.mean([sh.v[i] for i in r], axis=0)])[0]; sh.f += [[r[i], r[i+1], r[(i+2) % len(r)], c] for i in range(0, len(r), 2)]
    v = np.array(sh.v); mb = Mesh(); mb.add(v, sh.f, np.c_[v[:, 0]*2+.5 + v[:, 1], v[:, 2]*2], "pants")
    return mb.build("Trousers", "Clothing", "legs", subsurf=1)
