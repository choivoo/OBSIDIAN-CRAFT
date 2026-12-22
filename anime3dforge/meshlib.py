"""Shared geometry kernel: numpy surfaces -> closed quad meshes -> Blender objects."""
import bpy, bmesh, numpy as np
from math import radians
import config as C

V = lambda *a: np.array(a, float)
def unit(a):
    a = np.asarray(a, float); return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def sstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def spline(keys, vals, x):
    """Monotone-ish C1 cubic (finite-difference tangents) through keys; vectorised."""
    k = np.asarray(keys, float); y = np.asarray(vals, float); x = np.clip(np.asarray(x, float), k[0], k[-1])
    s = np.diff(y, axis=0) / np.diff(k).reshape((-1,) + (1,) * (y.ndim - 1))
    m = np.empty_like(y); m[0] = s[0]; m[-1] = s[-1]
    h = np.diff(k)
    for i in range(1, len(k) - 1): m[i] = (s[i-1] * h[i] + s[i] * h[i-1]) / (h[i-1] + h[i])
    i = np.clip(np.searchsorted(k, x, "right") - 1, 0, len(k) - 2)
    hh = h[i]; t = (x - k[i]) / hh; e = lambda q: q.reshape(q.shape + (1,) * (y.ndim - 1))
    t, hh = e(t), e(hh)
    return (2*t**3-3*t**2+1)*y[i] + (t**3-2*t**2+t)*hh*m[i] + (-2*t**3+3*t**2)*y[i+1] + (t**3-t**2)*hh*m[i+1]

def curve(pts, n):
    """n samples of a chord-length C1 spline through points."""
    p = np.asarray(pts, float); d = np.r_[0, np.cumsum(np.maximum(np.linalg.norm(np.diff(p, axis=0), axis=1), 1e-9))]
    return spline(d / d[-1], p, np.linspace(0, 1, n))

def poly(pts, n, closed=False):
    """n samples along a polyline, keeping the corners."""
    p = np.asarray(pts, float)
    if closed: p = np.vstack([p, p[:1]])
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    seg = np.maximum(1, np.round(np.diff(d) / d[-1] * n).astype(int))
    out = [p[i] + (p[i+1] - p[i]) * t for i in range(len(p)-1) for t in np.arange(seg[i])[:, None] / seg[i]]
    return np.array(out if closed else out + [p[-1]])

def islands(bm):
    seen = set(); 
    for f in bm.faces:
        if f in seen: continue
        st, g = [f], []; seen.add(f)
        while st:
            q = st.pop(); g.append(q)
            for e in q.edges:
                for h in e.link_faces:
                    if h not in seen: seen.add(h); st.append(h)
        yield g
def volume(faces):
    v = 0.; o = faces[0].verts[0].co.copy()
    for f in faces:
        c = [x.co - o for x in f.verts]
        for i in range(1, len(c)-1): v += c[0].dot(c[i].cross(c[i+1]))
    return v / 6
def orient(bm):
    """recalc_face_normals can guess wrong on thin curved plates: flip every island with negative volume."""
    for g in list(islands(bm)):
        if volume(g) < 0: bmesh.ops.reverse_faces(bm, faces=g)

class Mesh:
    """Accumulates parts (verts, faces, per-face uvs, material names)."""
    def __init__(self): self.v, self.f, self.uv, self.m, self.sharp, self.n = [], [], [], [], [], 0
    def add(self, verts, faces, uvs=None, mat="metal", flat=False):
        verts = np.asarray(verts, float); 
        if uvs is None:
            lo, hi = verts.min(0), verts.max(0); ax = np.argsort(hi - lo)[::-1][:2]
            uvs = (verts[:, ax] - lo[ax]) / np.maximum(hi[ax] - lo[ax], 1e-6)
        uvs = np.asarray(uvs, float)
        for k, f in enumerate(faces):
            self.f.append([i + self.n for i in f]); self.uv.append([uvs[i] for i in f])
            self.m.append(mat if isinstance(mat, str) else mat[k]); self.sharp.append(flat)
        self.v.append(verts); self.n += len(verts)
    def merge(self, o, tf=None):
        for v in o.v: self.v.append(v if tf is None else v @ tf[:3, :3].T + tf[:3, 3])
        self.f += [[i + self.n for i in f] for f in o.f]; self.uv += o.uv; self.m += o.m; self.sharp += o.sharp; self.n += o.n
        return self
    def build(self, name, coll, bind, outline=.0011, recalc=True, subsurf=0, bevel=0):
        import material_generator as M
        me = bpy.data.meshes.new(name); me.from_pydata(np.vstack(self.v).tolist(), [], self.f)
        names = list(dict.fromkeys(self.m))
        for n in names: me.materials.append(M.get(n))
        me.polygons.foreach_set("material_index", [names.index(n) for n in self.m])
        me.polygons.foreach_set("use_smooth", [not s for s in self.sharp])
        uv = me.uv_layers.new(name="UVMap"); uv.data.foreach_set("uv", np.array([c for f in self.uv for c in f]).ravel())
        if recalc:
            bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); orient(bm); bm.to_mesh(me); bm.free()
        me.update()
        ob = bpy.data.objects.new(name, me); collection(coll).objects.link(ob)
        ob["bind"] = bind; ob["part"] = coll
        if subsurf:
            s = ob.modifiers.new("Subdivision", "SUBSURF"); s.levels = s.render_levels = subsurf
        if bevel:
            b = ob.modifiers.new("Bevel", "BEVEL"); b.width = bevel; b.segments = 2; b.limit_method = "ANGLE"; b.angle_limit = radians(40)
            ob.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL").keep_sharp = True
        ob["outline"] = outline
        return ob

def collection(name):
    c = bpy.data.collections.get(name)
    if not c:
        c = bpy.data.collections.new(name); bpy.context.scene.collection.children.link(c)
    return c

def grid_faces(nu, nv, cu=False, cv=False, base=0):
    """Quads of a nu x nv vertex grid (index = i*nv+j)."""
    return [[base + i*nv+j, base + ((i+1) % nu)*nv+j, base + ((i+1) % nu)*nv+(j+1) % nv, base + i*nv+(j+1) % nv]
            for i in range(nu if cu else nu-1) for j in range(nv if cv else nv-1)]

def grid_normals(P, cu=False, ref=None):
    if cu: Q = np.concatenate([P[-1:], P, P[:1]]); du = (Q[2:] - Q[:-2])
    else: du = np.gradient(P, axis=0)
    n = unit(np.cross(du, np.gradient(P, axis=1)))
    ref = P.reshape(-1, 3).mean(0) if ref is None else ref
    d = np.sum(n * (P - ref), axis=-1)
    return n if d.sum() > 0 else -n

def sheet(mb, P, thick, mat="white", inner=None, cu=False, ref=None, uv=None):
    """Closed cloth/plate solid from an outer grid P[u,v]; `ref` lies on the inner side."""
    nu, nv = P.shape[:2]; N = grid_normals(P, cu, ref); Q = P - N * thick; n = nu * nv
    if uv is None:
        u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv), indexing="ij"); uv = np.stack([u, v], -1)
    uv = uv.reshape(-1, 2); A = grid_faces(nu, nv, cu); B = [[i + n for i in f[::-1]] for f in A]
    R = []
    for i in range(nu if cu else nu - 1):
        k = (i + 1) % nu; R += [[i*nv, i*nv+n, k*nv+n, k*nv], [i*nv+nv-1, k*nv+nv-1, k*nv+nv-1+n, i*nv+nv-1+n]]
    if not cu:
        for j in range(nv - 1): 
            e = (nu-1)*nv; R += [[j, j+1, j+1+n, j+n], [e+j, e+j+n, e+j+1+n, e+j+1]]
    # the thin rim samples a small constant-width strip so its UV area is not zero
    uv2 = uv + [0.004, 0.004]
    mb.add(np.vstack([P.reshape(-1, 3), Q.reshape(-1, 3)]), A + B + R, np.vstack([uv, uv2]),
           [mat]*len(A) + [inner or mat]*len(B) + [mat]*len(R))
    if cu:  # unwrap the wrap-around column
        k0 = len(mb.uv) - len(A) - len(B) - len(R)
        for k in range(k0, len(mb.uv)):
            U = np.array(mb.uv[k])
            if np.ptp(U[:, 0]) > .5: U[U[:, 0] < .5, 0] += nu / (nu - 1); mb.uv[k] = list(U)
    return N

def loft(mb, rings, mat="white", cap=(True, True)):
    """Tube through rings[k, i, 3]; capped with a centre fan => watertight."""
    R = np.asarray(rings, float); nk, ni = R.shape[:2]
    u, v = np.meshgrid(np.linspace(.02, .98, nk), np.arange(ni) / ni, indexing="ij")
    F = grid_faces(nk, ni, False, True); vs = [R.reshape(-1, 3)]; uv = [np.stack([v, u], -1).reshape(-1, 2)]; n = nk * ni
    for c, k in ((cap[0], 0), (cap[1], nk - 1)):
        if c:
            vs.append(R[k].mean(0)[None]); uv.append([[.5, 0 if k == 0 else 1]])
            F += [[k*ni+i, k*ni+(i+1) % ni, n] for i in range(ni)]; n += 1
    st = len(mb.uv); mb.add(np.vstack(vs), F, np.vstack(uv), mat)
    for k in range(st, len(mb.uv)):
        U = np.array(mb.uv[k])
        if np.ptp(U[:, 0]) > .6 and len(U) == 4: U[U[:, 0] < .4, 0] += 1; mb.uv[k] = list(U)

def ribbon(mb, P, N, width, height, mat="trim", closed=False, taper=0., sink=.0015):
    """Raised bevelled strip following P with surface normals N (piping, straps, embroidery)."""
    P = np.asarray(P, float); n = len(P); N = unit(np.broadcast_to(N, P.shape))
    E = unit((np.roll(P, -1, 0) - P) if closed else np.diff(P, axis=0))
    a = np.roll(E, 1, 0) if closed else np.vstack([E[:1], E]); b = E if closed else np.vstack([E, E[-1:]])
    T = unit(a + b); S = unit(np.cross(N, T)); mit = 1 / np.clip(np.sum(unit(np.cross(N, b)) * S, -1), .55, 1)
    w = np.broadcast_to(np.asarray(width, float), (n,)) * .5 * mit
    if taper: 
        t = np.linspace(0, 1, n); w = w * np.clip(np.minimum(t, 1 - t) / taper, .06, 1)
    pr = [(-1, -sink), (-.86, height*.75), (0, height), (.86, height*.75), (1, -sink)]
    R = np.stack([P + S * (w * x)[:, None] + N * h for x, h in pr], 1)
    if closed: 
        F = grid_faces(n, 5, True, True); vs = R.reshape(-1, 3)
        uv = np.stack(np.meshgrid(np.arange(n)/n, np.arange(5)/5, indexing="ij"), -1).reshape(-1, 2); mb.add(vs, F, uv, mat)
    else: loft(mb, R, mat)

def frame(p, n, up=(0, 0, 1)):
    """4x4: local x=right, y=up, z=outward normal."""
    n = unit(n); r = unit(np.cross(up, n)); u = np.cross(n, r); M = np.eye(4)
    M[:3, 0], M[:3, 1], M[:3, 2], M[:3, 3] = r, u, n, p; return M

# ---------- jewellery primitives in local (x right, y up, z out) ----------
def gem(w, h, d, mat="crystal", z=0):
    m = Mesh(); o = np.array([[0, h], [w*.5, h*.5], [w, 0], [w*.5, -h*.5], [0, -h], [-w*.5, -h*.5], [-w, 0], [-w*.5, h*.5]])
    o = o + unit(o) * 0; n = 8
    vs = np.vstack([np.c_[o, np.full(n, z)], np.c_[o*.52, np.full(n, z+d)], np.c_[o*.5, np.full(n, z-d*.8)], [[0, 0, z+d*1.12], [0, 0, z-d]]])
    F = []
    for i in range(n):
        k = (i+1) % n; F += [[i, k, n+k, n+i], [k, i, 2*n+i, 2*n+k], [n+i, n+k, 3*n], [2*n+k, 2*n+i, 3*n+1]]
    m.add(vs, F, None, mat, flat=True); return m

def shard(w, h, d, mat="crystal"):
    """Free-hanging elongated bipyramid crystal, top at origin."""
    m = Mesh(); k = 6; a = np.arange(k)/k*2*np.pi; ring = np.c_[np.cos(a)*w, np.full(k, -h*.36), np.sin(a)*d]
    m.add(np.vstack([ring, [[0, 0, 0], [0, -h, 0]]]), [[i, (i+1) % k, k] for i in range(k)] + [[(i+1) % k, i, k+1] for i in range(k)], None, mat, flat=True)
    return m

def bezel(w, h, width, height, mat="metal", z=0):
    m = Mesh(); p = poly([(0, h), (w, 0), (0, -h), (-w, 0)], 24, True)
    ribbon(m, np.c_[p, np.full(len(p), z)], (0, 0, 1), width, height, mat, closed=True, sink=.002); return m

def spike(l, w, d, ang, base=0, mat="metal", z=0):
    """Ridged leaf blade starting `base` from the centre toward `ang` degrees."""
    m = Mesh(); a = radians(ang); D = V(np.cos(a), np.sin(a), 0); S = V(-np.sin(a), np.cos(a), 0); O = D*base + V(0, 0, z)
    vs = [O, O+D*l*.35+S*w/2, O+D*l, O+D*l*.35-S*w/2, O+D*l*.35+V(0, 0, d), O+D*l*.35-V(0, 0, d*.6)]
    m.add(vs, [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [1, 0, 5], [2, 1, 5], [3, 2, 5], [0, 3, 5]], None, mat, flat=True); return m

def ball(r, p, mat="metal", n=10, sq=(1, 1, 1)):
    m = Mesh(); a = np.arange(n)/n*2*np.pi; b = np.linspace(0, np.pi, n//2+2)[1:-1]
    loft(m, [np.c_[np.cos(a)*np.sin(t)*r*sq[0]+p[0], np.full(n, np.cos(t)*r*sq[1])+p[1], np.sin(a)*np.sin(t)*r*sq[2]+p[2]] for t in b], mat); return m

def link(r, wire, p, mat="metal", turn=False, sy=1.5):
    m = Mesh(); a = np.arange(12)/12*2*np.pi
    c = np.c_[np.cos(a)*r, np.sin(a)*r*sy, 0*a]; c = c[:, [2, 1, 0]] if turn else c
    ribbon(m, c + np.asarray(p), (1, 0, 0) if turn else (0, 0, 1), wire, wire*.5, mat, closed=True, sink=wire*.5); return m

def star(w, h, mat="metal", pend=True):
    """The sheet's signature brooch: faceted diamond, interlaced bezel, radiating blades, drop."""
    m = Mesh(); m.merge(gem(w*.27, h*.33, w*.10, z=w*.04)); m.merge(bezel(w*.31, h*.38, w*.085, w*.10))
    m.merge(bezel(w*.22, h*.46, w*.05, w*.06, z=-w*.02))
    for a, l, b in ((0, .34, .26), (180, .34, .26), (42, .36, .28), (138, .36, .28), (-42, .32, .27), (-138, .32, .27), (22, .2, .3), (158, .2, .3), (-22, .2, .3), (-158, .2, .3), (90, .26, .36*h/w)):
        m.merge(spike(w*l, w*.13, w*.06, a, w*b, mat))
    if pend: m.merge(gem(w*.09, h*.13, w*.05, z=w*.02), frame((0, -h*.56, 0), (0, 0, 1), (0, 1, 0))); m.merge(bezel(w*.11, h*.16, w*.035, w*.04), frame((0, -h*.56, 0), (0, 0, 1), (0, 1, 0)))
    return m

# ---------- analytic character surfaces ----------
def ring_surface(rows, phi, z, off=0., q=.9):
    """phi in radians: 0 = front (-Y), +90deg = character left."""
    R = np.array(rows)[::(1 if rows[0][0] < rows[-1][0] else -1)]
    phi, z = np.broadcast_arrays(np.asarray(phi, float), np.asarray(z, float)); w, yf, yb = np.moveaxis(spline(R[:, 0], R[:, 1:], z), -1, 0)
    yc = (yf + yb) / 2; c = np.cos(phi); r = np.sign(c) * np.abs(c) ** q
    return np.stack([(w + off) * np.sin(phi), yc - ((yb - yf) / 2 + off) * r, z], -1)
def torso(phi, z, off=0.): return ring_surface(C.TORSO_ROWS, phi, z, off)
def skirt(phi, z, off=0.): return ring_surface(C.SKIRT_ROWS, phi, z, off, 1.)
def outward(fn, phi, z, off=0.):
    e = 1e-3; a = fn(phi+e, z, off) - fn(phi-e, z, off); b = fn(phi, z+e, off) - fn(phi, z-e, off); return unit(np.cross(a, b))
def torso_xz(x, z, off=0., back=False):
    x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float)); w = torso(np.pi/2, z, off)[..., 0]
    p = np.arcsin(np.clip(x / w, -.999, .999)); return np.pi - p if back else p

def limb(path, radii, n=20, m=40, flat=None, phase=0.):
    """Rings around a smooth centreline. Returns callable S(t, a, off) and samples."""
    path = np.asarray(path, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; d /= d[-1]
    rk = np.asarray(radii, float)
    def S(t, a, off=0.):
        t, a = np.broadcast_arrays(np.asarray(t, float), np.asarray(a, float)); c = spline(d, path, t)
        T = unit(spline(d, path, np.minimum(t + .01, 1)) - spline(d, path, np.maximum(t - .01, 0)))
        F = unit(np.cross(T, np.broadcast_to(V(1, 0, 0) if abs(T[..., 0]).mean() < .8 else V(0, 0, 1), T.shape)))
        F = np.where((F[..., 1:2] > 0), -F, F)            # a=0 faces front (-Y)
        L = unit(np.cross(F, T)); L = np.where(L[..., :1] < 0, -L, L)   # a=90 faces +X
        r = spline(rk[:, 0], rk[:, 1:], t); o = np.asarray(off, float); o = o[..., None] if o.ndim else o; rx = r[..., :1] + o; ry = r[..., -1:] + o
        return c + L * rx * np.sin(a)[..., None] + F * ry * np.cos(a)[..., None]
    return S
def limb_n(S, t, a, off=0.):
    e = 2e-3; n = unit(np.cross(S(t, a+e, off) - S(t, a-e, off), S(np.asarray(t)+e, a, off) - S(np.asarray(t)-e, a, off)))
    c = S(t, a, off) - (S(t, a, off) + S(t, np.asarray(a)+np.pi, off))/2
    return np.where(np.sum(n*c, -1, keepdims=True) < 0, -n, n)
def side(p, s): p = np.array(p, float); p[..., 0] *= s; return p
SIDES = (("L", 1), ("R", -1))
