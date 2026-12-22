"""Fully 3D anime head. All facial features are real edge loops in one quad grid.

A regular (phi, row) grid is relaxed (screened Laplace solve) so rectangular holes conform exactly to
the eyelid and lip contours. Every expression re-solves the same topology with other contour
parameters -> shape keys that slide lids and lips along the head surface.
"""
import numpy as np, bpy
from functools import lru_cache
import config as C
from meshlib import *
R = np.array(C.HEAD_ROWS); K = np.arange(len(R), dtype=float); SKULL_Y = .012

def base(phi, v):
    """Head surface without nose/lips. Tilted, tapered cross sections; front/back use separate depths."""
    zf, zs, zb, w, yf, yb, q = np.moveaxis(spline(K, R, v), -1, 0); c = np.cos(phi); s = np.sin(phi); f = c >= 0
    ym = np.where(True, .5*(yf+yb)*.6 + SKULL_Y*.4, 0)
    y = np.where(f, ym - (ym - yf) * np.abs(c)**q, ym + (yb - ym) * np.abs(c)**.95)
    z = np.where(f, zf + (zs - zf) * np.abs(s)**(1.25 + .45*sstep(5.5, 9, v)), zb + (zs - zb) * np.abs(s)**1.5)
    return np.stack([w * s, y, z], -1)
def features(P, pucker=0.):
    x, y, z = np.moveaxis(P, -1, 0); g = lambda d, s: np.exp(-(d/s)**2); fr = sstep(.0, -.04, y); d = np.zeros_like(P)
    # nose: soft bridge, pointed tip, quick undercut
    up = np.where(z > .0635, g(z-.0635, .0165), g(z-.0635, .0062)); wn = .0062 + .0030*g(z-.060, .008)
    nose = .0195*up*np.exp(-np.abs(x/wn)**1.6) + .0045*g(z-.092, .020)*g(x, .0075)
    lips = .0030*g(z-(C.MOUTH["z"]+.0045), .0042)*g(x, .012) + .0034*g(z-(C.MOUTH["z"]-.0045), .0045)*g(x, .010) - .0016*g(z-.024, .005)*g(x, .013)
    d[..., 1] -= fr*(nose + lips + pucker*g(z-C.MOUTH["z"], .012)*g(x, .013))
    d[..., 1] += fr*.0022*g(np.abs(x)-.042, .020)*g(z-.106, .012)     # shallow socket under the brow
    d[..., 1] -= fr*.0015*g(np.abs(x)-.040, .020)*g(z-.066, .016)     # cheek
    return P + d
def surf(phi, v, **k): return features(base(phi, v), **k)

def front_uv(x, z):
    """Invert the base surface: (x, z) seen from the front -> (phi, v)."""
    x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float)); phi = np.clip(x/.08, -1.2, 1.2); v = np.interp(z, R[:, 0], K); v = np.clip(v, 5, 13)
    for _ in range(30):
        p = base(phi, v); e = 1e-4; a = (base(phi+e, v)-p)/e; b = (base(phi, v+e)-p)/e; rx, rz = x-p[..., 0], z-p[..., 2]
        D = a[..., 0]*b[..., 2]-a[..., 2]*b[..., 0]; phi = np.clip(phi + .8*(rx*b[..., 2]-rz*b[..., 0])/D, -1.5, 1.5); v = np.clip(v + .8*(a[..., 0]*rz-a[..., 2]*rx)/D, 4.2, 14)
    return np.stack([phi, v], -1)
def front(x, z, off=0., **k):
    q = front_uv(x, z); e = 1e-3; p = surf(q[..., 0], q[..., 1], **k)
    n = unit(np.cross(base(q[..., 0]+e, q[..., 1])-base(q[..., 0]-e, q[..., 1]), base(q[..., 0], q[..., 1]+e)-base(q[..., 0], q[..., 1]-e)))
    n = np.where(n[..., 1:2] > 0, -n, n); return p + n*np.asarray(off, float)[..., None], n

# ---- grid layout ----
NF, NB = 72, 24
PHI = np.r_[np.linspace(-np.pi/2, np.pi/2, NF+1), np.pi/2 + np.arange(1, NB)/NB*np.pi]; NC = len(PHI); MID = NF//2
def _rows():
    zf = np.interp(np.linspace(0, len(K)-1, 4000), K, R[:, 0]); vv = np.linspace(0, len(K)-1, 4000)
    low = np.array([0, .5, 1, 1.5, 2, 2.5, 3, 3.5, 4]); mid = [np.interp(z, zf[vv >= 4], vv[vv >= 4]) for z in np.arange(.0024, .146, .0033)]
    return np.r_[low, mid, np.linspace(mid[-1], len(K)-1, 17)[1:]]
VR = _rows(); NR = len(VR)
def _hole(x0, x1, z0, z1):
    q = lambda x, z: front_uv(x, z); i0 = int(np.argmin(abs(PHI - q(x0, (z0+z1)/2)[0]))); i1 = int(np.argmin(abs(PHI - q(x1, (z0+z1)/2)[0])))
    j0 = int(np.argmin(abs(VR - q((x0+x1)/2, z0)[1]))); j1 = int(np.argmin(abs(VR - q((x0+x1)/2, z1)[1]))); return i0, i1, j0, max(j1, j0+1)
E, M = C.EYE, C.MOUTH
_e = _hole(E["x"]-E["a"]*.86, E["x"]+E["a"]*.86, E["z"]-E["bot"]*.80, E["z"]+E["top"]*.80)
HOLES = {"L": _e, "R": (2*MID-_e[1], 2*MID-_e[0], _e[2], _e[3])}
_m = _hole(-M["a"], M["a"], M["z"]-.0004, M["z"]+.0004); HOLES["M"] = (_m[0], _m[1], _m[2], _m[2]+1)
def rim(h):
    i0, i1, j0, j1 = h
    return [(i, j1) for i in range(i0, i1)] + [(i1, j) for j in range(j1, j0, -1)] + [(i, j0) for i in range(i1, i0, -1)] + [(i0, j) for j in range(j0, j1)]

def eye_curve(t, s, k):
    """Upper and lower lid height at t in [-1 (inner), 1 (outer)] in front-view metres."""
    b = max(k.get("blink", 0), k.get("blink_l" if s > 0 else "blink_r", 0)); t = np.asarray(t, float); a = np.abs(t)
    cl = E["tilt"]*t; up = cl + (E["top"] + k.get("lid_up", 0))*(1-a**2.6)*(1 - .10*t); lo = cl - (E["bot"] - k.get("lid_low", 0))*(1-a**2.3)*(1 + .10*t)
    if k.get("brow_ang", 0) > .1: up = up - .0022*np.clip(.6 - t, 0, 1.6)*(1-a**4)
    if k.get("brow_ang", 0) < -.1: up = up - .0024*np.clip(t + .5, 0, 1.5)*(1-a**4)
    shut = cl - E["bot"]*.52*(1-a**2.2); return up*(1-b) + (shut+.0002)*b, lo*(1-b) + (shut-.0002)*b
def mouth_curve(t, k):
    t = np.asarray(t, float); a = np.abs(t); o = k.get("open", 0); c = k.get("mouth_corner", 0)*a**1.7
    rest = .0008*(1-a**2)*0 + c; return rest + .00022 + o*.28*(1-a**2.4), rest - .00022 - o*.95*(1-a**2.6)

def contour(name, k):
    h = HOLES[name]; i0, i1, j0, j1 = h; out = []
    for i, j in rim(h):
        ti = 2*(i-i0)/(i1-i0)-1; tj = 2*(j-j0)/(j1-j0)-1
        if name == "M":
            up, lo = mouth_curve(ti, k); out.append((ti*M["a"]*k.get("mouth_w", 1), M["z"] + (up if j == j1 else lo)))
        else:
            s = 1 if name == "L" else -1; t = ti*s
            if abs(abs(ti)-1) < 1e-9:      # lateral cells wrap around the lid corners
                t = np.sign(t)*(1 - .055*tj*tj); up, lo = eye_curve(t, s, k); z = (up+lo)/2 + (up-lo)/2*tj
            else: t = t*.945; up, lo = eye_curve(t, s, k); z = up if j == j1 else lo
            out.append((s*(E["x"] + t*E["a"]), E["z"] + z))
    return np.array(out)

G0 = np.stack(np.meshgrid(PHI, VR, indexing="ij"), -1)
def solve(k, it=900):
    fix = np.zeros((NC, NR), bool); D = np.zeros((NC, NR, 2))
    for n in "LRM":
        c = contour(n, k); q = front_uv(c[:, 0], c[:, 1])
        for (i, j), t in zip(rim(HOLES[n]), q): fix[i, j] = True; D[i, j] = t - G0[i, j]
    F = D.copy(); fx = fix[..., None]
    for _ in range(it):
        A = (np.roll(D, 1, 0) + np.roll(D, -1, 0)); A[:, 1:-1] += D[:, 2:] + D[:, :-2]; A /= 4*1.012; A[:, 0] = A[:, -1] = 0; D = np.where(fx, F, A)
    return G0 + D
_cache = {}
def lash(s, k):
    """Tapered upper lash wing, lower lash line, lid crease, brow: closed 3D strips on the surface."""
    parts = []
    def strip(x, z, w, off, h, n=None):
        P, N = front(s*(E["x"]+x), E["z"]+z, off); T = unit(np.gradient(P, axis=0)); S = unit(np.cross(N, T)); S = np.where(S[..., 2:] < 0, -S, S)
        parts.append(np.stack([P, P + S*(w*.5)[:, None] + N*h, P + S*w[:, None], P + S*(w*.5)[:, None] - N*.0012], 1))
    t = np.linspace(-.99, 1.0, 26); up, lo = eye_curve(t, s, k); a = E["a"]
    wing = sstep(.80, 1., t); x = t*a + wing*.0030; z = up + wing*.0018
    strip(x, z - .0006, .0009 + .0030*sstep(-1, .2, t)*(1-.55*wing) , .0010, .0012)
    # two outer lash points
    for u0, L, dz in ((.82, .0042, .0016), (.94, .0052, .0010)):
        q = np.linspace(0, 1, 8); uu, _ = eye_curve(np.array(u0), s, k); strip(u0*a + q*L, uu + .001 + dz*q**1.5, .0026*(1-q)+.0002, .0013 + .001*q, .0008)
    t = np.linspace(.05, .97, 16); up, lo = eye_curve(t, s, k); strip(t*a, lo - .0011, .0002 + .0010*np.sin(np.pi*t**1.4), .0008, .0005)
    t = np.linspace(-.72, .92, 18); up, _ = eye_curve(t, s, {**k, "blink": k.get("blink", 0)*.45, "blink_l": k.get("blink_l", 0)*.45, "blink_r": k.get("blink_r", 0)*.45})
    strip(t*a, up + .0054, .0001 + .0006*np.sin(np.pi*(t+.72)/1.64), .0004, .0004)
    # brow
    t = np.linspace(-1, 1, 20); an = k.get("brow_ang", 0); bz = .0258 + .0030*t - .0022*t*t + k.get("brow", 0) + an*.0130*(t+.2)
    strip(t*.0205 + .0015, bz, .0004 + .0022*np.sin(np.pi*np.clip((t+1.06)/2.12, 0, 1))**.7*(1-.35*t), .0010, .0010)
    return parts

def face_vertices(k):
    G = solve(k); P = surf(G[..., 0], G[..., 1], pucker=k.get("pucker", 0)); j = k.get("jaw", 0)
    def jaw(p): 
        if not j: return p
        p = p.copy(); w = sstep(M["z"]-.001, M["z"]-.017, p[..., 2])*sstep(.045, -.045, p[..., 1])*sstep(-.012, .000, p[..., 2]); p[..., 2] -= j*w; p[..., 1] += j*.25*w; return p
    P = jaw(P); out = [P[:, :-1].reshape(-1, 3), P[:, -1].mean(0)[None], P[:, 0].mean(0)[None]]
    for n in "LR":                                  # lid thickness: rim folds inward
        Q = np.array([P[i, jj] for i, jj in rim(HOLES[n])]); c = Q.mean(0)
        out += [Q + V(0, .0025, 0) + (c-Q)*V(.02, 0, .02), Q + V(0, .0085, 0) - (c-Q)*V(.06, 0, .06)]
    Q = np.array([P[i, jj] for i, jj in rim(HOLES["M"])]); c = Q.mean(0)   # mouth bag
    for dy, sx, sz, g in ((.0035, .98, 1.0, .0004), (.012, .95, 1.1, .004), (.026, .80, 1.0, .006)):
        q = (Q-c)*V(sx, 1, sz); q[:, 2] += np.sign(Q[:, 2]-c[2])*g*(1-(np.abs(Q[:, 0])/np.abs(Q[:, 0]).max())**4); q[:, 1] = Q[:, 1]+dy - (Q[:, 1]-Q[:, 1].min())*min(1, dy/.012); out.append(q + c*V(1, 0, 1))
    out.append((c + V(0, .028, 0))[None])
    for s in (1, -1): out += [p.reshape(-1, 3) for p in lash(s, k)]
    return np.vstack(out)

def topology():
    nr = NR-1; idx = lambda i, j: (i % NC)*nr + j; F, U, Mt = [], [], []; top = NC*nr; bot = top+1; n = top+2
    uv = lambda i, j: (np.interp(i, [0, NF, NC], [.1, .8, 1.1]), j/(NR-1))
    skip = {(i, j) for h in HOLES.values() for i in range(h[0], h[1]) for j in range(h[2], h[3])}
    for i in range(NC):
        for j in range(nr-1):
            if (i, j) in skip: continue
            F.append([idx(i, j), idx(i+1, j), idx(i+1, j+1), idx(i, j+1)]); U.append([uv(i, j), uv(i+1, j), uv(i+1, j+1), uv(i, j+1)]); Mt.append("skin")
        F.append([idx(i, nr-1), idx(i+1, nr-1), top]); U.append([uv(i, nr-1), uv(i+1, nr-1), uv(i+.5, nr)]); Mt.append("skin")
        F.append([idx(i+1, 0), idx(i, 0), bot]); U.append([uv(i+1, 0), uv(i, 0), (.5, .0)][:2] + [(uv(i, 0)[0], .001+.01)]); Mt.append("skin")
    strip = lambda a, b, m, c: [(F.append([a[x], b[x], b[(x+1) % len(a)], a[(x+1) % len(a)]]), U.append([(c+.004*np.cos(q), c+.004*np.sin(q)) for q in (0, 1.57, 3.14, 4.71)]), Mt.append(m)) for x in range(len(a))]
    for name in "LR":
        r = [idx(*p) for p in rim(HOLES[name])]; L = len(r); a = list(range(n, n+L)); b = list(range(n+L, n+2*L)); n += 2*L; strip(r, a, "skin", .3); strip(a, b, "skin", .3)
    r = [idx(*p) for p in rim(HOLES["M"])]; L = len(r)
    for q in range(3): a = list(range(n, n+L)); n += L; strip(r, a, "mouth", .3); r = a
    F += [[r[x], n, r[(x+1) % L]] for x in range(L)]; U += [[(.3, .3), (.31, .3), (.3, .31)]]*L; Mt += ["mouth"]*L; n += 1
    lashes = n
    for s in (1, -1):
        for p in lash(s, {}):
            a, b = p.shape[:2]; f = grid_faces(a, b, False, True, n) + [[n, n+1, n+2, n+3], [n+(a-1)*b+q for q in (3, 2, 1, 0)]]
            F += f; U += [[(.1, .1), (.11, .1), (.11, .11), (.1, .11)]]*len(f); Mt += ["lash"]*len(f); n += a*b
    return F, U, Mt, lashes

def build():
    F, U, Mt, nl = topology(); v0 = face_vertices({}); origin = V(0, 0, C.Z0)
    mb = Mesh(); mb.v = [v0 + origin]; mb.f = F; mb.uv = U; mb.m = ["head_skin" if m == "skin" else m for m in Mt]; mb.sharp = [False]*len(F); mb.n = len(v0)
    used = np.unique(np.concatenate([np.array(f) for f in F])); remap = np.full(len(v0), -1); remap[used] = np.arange(len(used))      # drop grid points inside the eye/mouth openings
    mb.v = [(v0+origin)[used]]; mb.f = [[int(remap[i]) for i in f] for f in F]; mb.n = len(used)
    ob = mb.build("Head", "Head", "head", outline=.0009, recalc=False); me = ob.data
    # orientation: grid faces must look away from the head centre
    p = me.polygons[NC//4*3]; 
    if np.dot(np.array(p.normal), np.array(p.center) - V(0, .01, C.Z0+.1)) < 0: me.flip_normals()
    # smooth proxy normals: toon shading ignores the tiny lip/nose relief, silhouettes keep it
    G = solve({}); e = 1e-3; g = G[:, :-1]; n = unit(np.cross(base(g[..., 0]+e, g[..., 1])-base(g[..., 0]-e, g[..., 1]), base(g[..., 0], np.minimum(g[..., 1]+e, K[-1]))-base(g[..., 0], g[..., 1]-e)))
    P = base(g[..., 0], g[..., 1]); n = np.where(np.sum(n*(P-V(0, .012, .10)), -1, keepdims=True) < 0, -n, n)
    ell = unit((P - V(0, .03, .10))*V(.62, .9, .55)); n = unit(n*.22 + ell*.78)
    N = np.array([x.vector[:] for x in me.vertex_normals]); ng = int((used < NC*(NR-1)).sum()); N[:ng] = n.reshape(-1, 3)[used[:ng]]; me.normals_split_custom_set_from_vertices(N.tolist())
    ob.shape_key_add(name="Neutral", from_mix=False)
    for name, k in C.EXPRESSIONS.items():
        key = ob.shape_key_add(name=name, from_mix=False); key.data.foreach_set("co", (face_vertices(k)+origin)[used].ravel()); key.value = 0
    g = ob.vertex_groups.new(name="outline_w"); g.add(range(ng+2), 1, "REPLACE"); ears(); mouth_parts(); return ob

def ears():
    a = np.arange(28)/28*2*np.pi; X = np.cos(a); Zz = np.sin(a)
    out = np.c_[.0135*X*(1+.25*Zz)+.002*Zz, .0265*Zz - .004*X*0]; out[:, 0] += .004*np.clip(Zz, 0, 1)
    for n, s in SIDES:
        rings = []
        for r, h in ((.92, -.010), (1.0, -.003), (1.0, .0030), (.90, .0052), (.76, .0040), (.62, -.0004), (.40, -.0022), (.18, -.0010)):
            y = out[:, 0]*r + .0015*(1-r); z = out[:, 1]*r + .002*(1-r); h2 = h - .003*sstep(.004, -.012, y)*(r > .7); rings.append(np.c_[h2, y, z])
        q = np.array(rings); th = np.radians(24); x, y = q[..., 0], q[..., 1]; X2 = x*np.cos(th)+(y+.012)*np.sin(th); Y2 = -x*np.sin(th)*.4+y*np.cos(th)
        P = np.stack([s*(.0800+X2), .024+Y2, C.Z0+.083+q[..., 2]], -1); m = Mesh(); loft(m, P, "skin"); m.build("Ear."+n, "Head", "rigid:head", outline=.0008)

def mouth_parts():
    m = Mesh(); a = np.linspace(-1, 1, 15); P = np.stack([np.stack([a*.0150, -.0665+.010*a*a, np.full(15, z)], -1) for z in (.0385, .0425, .046)], 1) + V(0, 0, C.Z0)
    sheet(m, P, .0025, "teeth", ref=V(0, .1, C.Z0+.04)); m.build("Teeth", "Head", "rigid:head", outline=0)
    m = Mesh(); t = ball(.0105, (0, -.0585, C.Z0+.0245), "mouth", 14, (1, .32, 1.1)); m.merge(t); m.build("Tongue", "Head", "rigid:jaw", outline=0)
