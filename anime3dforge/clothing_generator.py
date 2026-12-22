"""Outfit as separate closed, UV-mapped, layered garments. Trims/embroidery are raised geometry on the same surfaces."""
import numpy as np
import config as C
from meshlib import *
import body_generator as B
D = np.radians; lin = np.linspace

def loop(fn, z, off, n=64, wob=None):
    a = np.arange(n)/n*2*np.pi; zz = np.full(n, z, float) if np.isscalar(z) else z(a); return fn(a, zz, off), outward(fn, a, zz, off)
def on_torso(x, z, off=0., back=False):
    p = torso_xz(x, z, off, back); return torso(p, np.asarray(z, float), off), outward(torso, p, np.asarray(z, float), off)
def path_xz(pts, n, off, back=False, smooth=False):
    q = curve(pts, n) if smooth else poly(pts, n); return on_torso(q[:, 0], q[:, 1], off, back)
def uvpath(P, pts, n=30, smooth=True, off=0.):
    """Curve drawn in a sheet's (u,v) space -> 3D points + normals on that sheet."""
    q = curve(pts, n) if smooth else poly(pts, n); nu, nv = P.shape[:2]; N = grid_normals(P, False, sheet_ref(P)); u = np.clip(q[:, 0], 0, 1)*(nu-1); v = np.clip(q[:, 1], 0, 1)*(nv-1)
    i = np.minimum(u.astype(int), nu-2); j = np.minimum(v.astype(int), nv-2); a = (u-i)[:, None]; b = (v-j)[:, None]
    f = lambda A: A[i, j]*(1-a)*(1-b)+A[i+1, j]*a*(1-b)+A[i, j+1]*(1-a)*b+A[i+1, j+1]*a*b; nn = unit(f(N)); return f(P)+nn*off, nn
def sheet_ref(P): c = P.reshape(-1, 3).mean(0); return V(0, .01, c[2]) if P.shape else c
def neckline(z):
    """Half-angle of the open V: closed below z=1.25, widening to the collar."""
    return D(3) + D(47)*sstep(1.235, 1.385, z)**.8 + D(12)*sstep(1.38, 1.44, z)

def jacket():
    m = Mesh(); zs = np.r_[lin(1.018, 1.24, 12), lin(1.255, 1.425, 14)]; nu = 72; u = lin(0, 1, nu); P = np.zeros((nu, len(zs), 3))
    for j, z in enumerate(zs): h = neckline(z); P[:, j] = torso(h + u*(2*np.pi-2*h), np.full(nu, z), .002 + .0015*np.sin(u*9*np.pi)*sstep(1.16, 1.05, z))
    sheet(m, P, .005, "white", "lining", ref=V(0, 0, 1.2))
    # centre placket closes the lower front
    zz = lin(1.018, 1.262, 14); Q = np.stack([on_torso(np.full(14, x), zz, .0045)[0] for x in lin(-.020, .020, 7)]); sheet(m, Q, .004, "white", ref=V(0, 0, 1.15))
    ob = m.build("Jacket", "Clothing", "torso"); t = Mesh()
    for x in (-.0155, .0155): ribbon(t, *path_xz([(x, 1.022), (x, 1.245)], 20, .0046), .0035, .0012)
    for x in (-.070, .070): ribbon(t, *path_xz([(x*1.02, 1.022), (x, 1.12), (x*1.05, 1.30)], 28, .0032), .0032, .0012)
    for x in (-.079, .079): ribbon(t, *path_xz([(x*1.02, 1.022), (x, 1.12), (x*1.05, 1.29)], 28, .0032), .0016, .0010)
    ribbon(t, *path_xz([(0, 1.022), (0, 1.27)], 18, .0034, True), .0028, .0010)          # rear centre seam
    for x in (-.078, .078): ribbon(t, *path_xz([(x, 1.022), (x*1.02, 1.14)], 14, .0034, True), .0022, .0010)
    # frog closures
    for z in (1.184, 1.132):
        for s in (1, -1):
            ribbon(t, *path_xz([(s*.002, z), (s*.012, z+.006), (s*.026, z+.0065), (s*.041, z), (s*.026, z-.0065), (s*.012, z-.006), (s*.002, z)], 26, .0052, smooth=True), .0042, .0030, "metal")
            ribbon(t, *path_xz([(s*.012, z), (s*.036, z)], 8, .0052), .0040, .0026, "metal", taper=.4)
        p, n = on_torso(np.array([0.]), np.array([z]), .006); t.merge(ball(.0058, (0, 0, .001), sq=(1, 1, .7)), frame(p[0], n[0]))
    # upper-back scrollwork
    for s in (1, -1):
        for pts in ([(0, 1.355), (.018, 1.372), (.040, 1.380), (.062, 1.392)], [(.010, 1.350), (.030, 1.358), (.046, 1.370), (.040, 1.382), (.030, 1.374)], [(0, 1.392), (.016, 1.386), (.030, 1.392), (.050, 1.402)]):
            ribbon(t, *path_xz([(s*x, z) for x, z in pts], 22, .0032, True, True), .0030, .0012, taper=.25)
    t.build("Jacket_Trim", "Clothing", "torso", outline=.0005); return ob

def shirt():
    m = Mesh(); zs = lin(1.17, 1.430, 18); a = lin(D(-72), D(72), 41); P = torso(a[:, None], zs[None], -.0055); sheet(m, P, .004, "shirt", ref=V(0, 0, 1.3))
    # stand collar, open at the throat
    a = lin(D(3.5), D(356.5), 61); r = []
    for t in lin(0, 1, 6):
        fr = np.cos(a)*.5+.5; z = 1.408 + .010*(1-fr) + t*(.050 + .010*(1-fr) + .006*np.exp(-((np.abs(np.pi-a)-np.pi)/.5)**2)); w = .0590-.0115*t**.6
        r.append(np.stack([w*np.sin(a), .026-(w+.005*np.cos(a))*np.cos(a)+.006*t*0, z], -1))
    Q = np.stack(r, 1); sheet(m, Q, .003, "shirt", ref=V(0, .026, 1.44)); m.build("Shirt", "Clothing", "torso", outline=.0005)
    t = Mesh(); N = grid_normals(Q, False, V(0, .026, 1.44)); e = 5
    ribbon(t, np.vstack([Q[0, :e], Q[:, e], Q[-1, e-1::-1]]), np.vstack([N[0, :e], N[:, e], N[-1, e-1::-1]]), .0055, .0020, "metal")
    for s in (1, -1): ribbon(t, *path_xz([(s*.004, 1.405), (s*.015, 1.398), (s*.022, 1.388)], 10, -.0045), .003, .001, taper=.4)
    t.build("Shirt_Trim", "Clothing", "torso", outline=.0006)

def collar():
    """Tall popped collar: stand -> fold -> pointed wings that flare past the neck."""
    m = Mesh(); K = np.array([   # columns front->back, rows stand base / fold / wing edge
        [(.054, -.092, 1.366), (.090, -.078, 1.406), (.124, -.064, 1.438)],
        [(.060, -.048, 1.402), (.080, -.036, 1.450), (.121, -.040, 1.446)],
        [(.064, .020, 1.414), (.072, .014, 1.475), (.112, .018, 1.440)],
        [(.046, .072, 1.420), (.054, .068, 1.478), (.082, .092, 1.430)],
        [(.000, .088, 1.422), (.000, .084, 1.478), (.000, .118, 1.424)]], float)
    K = np.vstack([K, (K[-2::-1]*V(-1, 1, 1))]); nu, nv = 65, 15; A = np.stack([curve(K[:, r], nu) for r in range(3)], 1); P = np.stack([curve(A[i], nv) for i in range(nu)])
    N = grid_normals(P, False, V(0, .02, 1.40)); N = sheet(m, P, .0040, "white", "white", ref=V(0, .02, 1.40)); m.build("Coat_Collar", "Clothing", "torso")
    t = Mesh(); i = 1; e = nv-2
    q = lambda A: np.vstack([A[i, 1:e+1], A[i:-i, e], A[-1-i, e:0:-1]]); ribbon(t, q(P), q(N), .0045, .0014); ribbon(t, q(P)-q(N)*.004, -q(N), .0045, .0014); t.build("Collar_Trim", "Clothing", "torso", outline=.0005)

def lapels():
    m, t = Mesh(), Mesh()
    def flap(inner, outer, off0, off1, n=22, k=9, trim=("o",)):
        a, b = poly(inner, n), poly(outer, n); c = min(len(a), len(b)); a, b = curve(a, n), curve(b, n); S = lin(0, 1, k); P = np.stack([on_torso(a[:, 0]*(1-s)+b[:, 0]*s, a[:, 1]*(1-s)+b[:, 1]*s, off0+(off1-off0)*np.sin(s*np.pi*.5)+.004*np.sin(s*np.pi))[0] for s in S], 1)
        N = sheet(m, P, .0035, "white", ref=V(0, .02, P[..., 2].mean())); q = lambda A: np.vstack([A[0, :-1], A[:, -1], A[-1, -2::-1]]); ribbon(t, q(P), q(N), .0075, .0016); return P, N
    # character-right lapel: notched wing folded on the chest
    P, N = flap([(-.060, 1.385), (-.050, 1.330), (-.026, 1.275), (.004, 1.238)], [(-.112, 1.352), (-.106, 1.318), (-.078, 1.262), (-.030, 1.222)], .006, .012)
    scroll = lambda P, S: [ribbon(t, *uvp(P, s, 24), .0026, .0012, taper=.25) for s in S]
    def uvp(P, pts, n): q = curve(pts, n); return uvpath(P, pts, n, off=.0002)
    scroll(P, [[(.12, .30), (.20, .62), (.34, .70), (.40, .48), (.32, .36), (.26, .50)], [(.36, .72), (.48, .42), (.60, .46), (.62, .70), (.54, .72)], [(.60, .40), (.72, .62), (.84, .50), (.92, .60)], [(.10, .62), (.18, .80), (.32, .84)]])
    # character-left lapel sweeps across the centre to the right side
    P, N = flap([(.060, 1.385), (.052, 1.330), (.026, 1.272), (-.010, 1.232), (-.060, 1.204)], [(.094, 1.362), (.084, 1.300), (.050, 1.240), (.004, 1.206), (-.066, 1.188)], .009, .014, 30)
    scroll(P, [[(.22, .3), (.28, .7), (.38, .62), (.36, .36), (.44, .3)], [(.46, .7), (.54, .32), (.64, .4), (.62, .7), (.74, .6)], [(.72, .35), (.82, .6), (.92, .5)]])
    # raised navy-lined collar facing along the V opening
    m.build("Lapels", "Clothing", "torso"); t.build("Lapel_Trim", "Clothing", "torso", outline=.0005)

def straps():
    m = Mesh(); n = 40
    a = lin(0, 1, n); phi = curve([(-24, 1.190), (-60, 1.172), (-95, 1.172), (-125, 1.195), (-155, 1.250), (-180, 1.306)], n); P = torso(D(phi[:, 0]), phi[:, 1], .0065); ribbon(m, P, outward(torso, D(phi[:, 0]), phi[:, 1]), .0215, .0032, "leather", sink=.004)
    phi = curve([(-180, 1.306), (-152, 1.338), (-128, 1.372), (-108, 1.392)], 22); ribbon(m, torso(D(phi[:, 0]), phi[:, 1], .0065), outward(torso, D(phi[:, 0]), phi[:, 1]), .021, .0032, "leather", sink=.004)
    # dark yoke on the character-right shoulder
    A = lin(D(-143), D(-32), 26); S = lin(0, 1, 9); lo = 1.386 + .020*np.abs(np.cos(A*1.0)); lo = np.where(np.abs(A+D(88)) < D(60), 1.383 - .012*(1-np.abs(A+D(88))/D(60)), 1.383)
    Q = np.stack([torso(A, lo+(1.428-lo)*s, .0065) for s in S], 1); N = sheet(m, Q, .004, "shirt", ref=V(0, .02, 1.38)); m.build("Straps", "Clothing", "torso")
    t = Mesh(); q = lambda A: np.vstack([A[0, ::-1], A[1:, 0], A[-1, 1:]]); ribbon(t, q(Q), q(N), .0065, .0018); t.build("Yoke_Trim", "Clothing", "torso", outline=.0005)

ARM_T = np.array([0, .10, .22, .36, .46, .55, .66, .78, .88])
def sleeve_s():
    S0 = limb(B.arm_path(), [(0, .050, .054), (.10, .050, .055), (.22, .046, .050), (.38, .043, .046), (.52, .042, .045), (.62, .044, .046), (.74, .043, .045), (.80, .036, .038), (1, .031, .034)]); return S0
def dome(P, t, S):
    """Close the sleeve head into the armhole: rings shrink and lean into the torso."""
    k = sstep(.115, 0., t); c = S(np.array([t]), np.array([0.]))*.5 + S(np.array([t]), np.array([np.pi]))*.5
    return c + (P-c)*np.sqrt(1-(.93*k)**2) + V(-.034, 0, .010)*k
def sleeves():
    S = sleeve_s(); nk, na = 44, 40; a = np.arange(na)/na*2*np.pi
    for nm, s in SIDES:
        m = Mesh(); tr = Mesh(); R = []
        for t in lin(-.0, .775, nk):
            f = .0022*np.sin(3*a+t*26)*sstep(.36, .46, t)*sstep(.66, .52, t) + .0022*np.sin(2*a-t*40)*sstep(.60, .70, t) - .0015*np.sin(4*a+t*60)*np.exp(-((t-.52)/.07)**2); tuck = -.012*sstep(.05, 0, t); R.append(side(dome(S(np.full(na, t), a, f+tuck*0-.001), t, S), s))
        loft(m, R, "white")
        # short over-sleeve, flares at the arm band
        T = lin(.0, .315, 20); P = np.stack([side(dome(S(np.full(na, t), a, .0035 + .0075*sstep(.12, .315, t)), t, S), s) for t in T], 1); sheet(m, P, .003, "white", cu=True, ref=side(S(np.array([.16]), np.array([0.]), -.05)[0], s)); m.build("Sleeve."+nm, "Clothing", "arm."+nm)
        band = Mesh(); 
        def ring(t0, off, w, h, mat, mb): ribbon(mb, side(S(np.full(na, t0), a, off), s), side(limb_n(S, np.full(na, t0), a), s), w, h, mat, closed=True, sink=.003)
        ring(.330, .0085, .024, .0028, "leather", band); band.build("ArmBand."+nm, "Clothing", "arm."+nm)
        line = lambda pts, w=.0028, off=.0036, mt="trim", n=24: (lambda q: ribbon(tr, side(S(q[:, 0], D(q[:, 1]), off), s), side(limb_n(S, q[:, 0], D(q[:, 1])), s), w, .0013, mt, taper=.22))(curve(pts, n))
        off2 = lambda t: .0035 + .0075*sstep(.12, .315, t) + .0004
        if s < 0:   # leaf emblem on the exposed right shoulder (outer side)
            for k in (1, -1):
                for pts, w in (([(.085, 90), (.13, 90+k*16), (.18, 90+k*22), (.225, 90+k*10), (.25, 90)], .0050), ([(.115, 90), (.15, 90+k*8), (.185, 90+k*10), (.215, 90)], .0030), ([(.27, 90), (.235, 90+k*26), (.20, 90+k*50), (.225, 90+k*54), (.262, 90+k*34), (.272, 90+k*8)], .0045), ([(.29, 90), (.285, 90+k*28), (.268, 90+k*46), (.292, 90+k*44), (.300, 90+k*14)], .0036)):
                    q = curve(pts, 26); ribbon(tr, side(S(q[:, 0], D(q[:, 1]), off2(q[:, 0])), s), side(limb_n(S, q[:, 0], D(q[:, 1])), s), w, .0022, "trim", taper=.15)
        for k in (1, -1):      # forearm embroidery
            line([(.47, 90+k*4), (.53, 90+k*16), (.58, 90+k*6), (.63, 90+k*22), (.70, 90+k*12), (.745, 90+k*30)]); line([(.62, 90), (.655, 90+k*10), (.69, 90+k*30), (.665, 90+k*36), (.65, 90+k*24)], .0022); line([(.40, 90+k*2), (.50, 90+k*5), (.60, 90)], .0018)
        tr.build("Sleeve_Trim."+nm, "Clothing", "arm."+nm, outline=.0004)
        # bracer: leather cuff, metal bands, hooked outer guard, dark under-glove
        g = Mesh(); T = lin(.755, .955, 10); P = np.stack([side(S(np.full(na, t), a, .0042+.002*np.cos((t-.755)*31)), s) for t in T], 1); sheet(g, P, .003, "cuff", cu=True, ref=side(S(np.array([.85]), np.array([0.]), -.034)[0], s))
        for t in (.760, .800, .950): ring(t, .0062, .0055 if t != .80 else .007, .002, "metal" if t == .8 else "cuff", g)
        gl = []; 
        for t in lin(.93, 1.0, 5): gl.append(side(S(np.full(na, t), a, .0012), s))
        w, Dv, W, N = B.hand_frame()
        for l, ex in ((.010, .0), (.020, .3), (.026, .6)):
            c = w + Dv*l; sw = np.cos(a); sn = np.sin(a); pt = c + np.outer(sw*(.0315+l*.12), W) + np.outer(sn*.0225, N) + np.outer(ex*.020*np.clip(sn, 0, 1)**2, Dv); gl.append(side(pt, s))
        loft(g, gl, "shirt"); g.build("Bracer."+nm, "Clothing", "arm."+nm)
        gd = Mesh(); u = lin(-1, 1, 15); v = lin(0, 1, 16); hw = np.interp(v, [0, .06, .25, .5, .75, 1], [3, 26, 50, 50, 56, 50]); t0 = .655+.315*v
        ang = 90 + u[:, None]*hw[None]; tt = t0[None] + .030*(1-u[:, None]**2)*0 - .02*np.abs(u[:, None])**2*(v > .9); offg = .011 + .006*np.cos(u*np.pi/2)[:, None] + .010*sstep(.22, 0, v)[None]
        P = side(S(tt, D(ang), offg), s); N_ = sheet(gd, P, .0035, "cuff", "cuff", ref=side(S(np.array([.8]), np.array([0.]), -.034)[0], s)); q = lambda A: np.vstack([A[7:, 0], A[-1, 1:], A[-2::-1, -1], A[0, -2:0:-1], A[:7, 0]]); ribbon(gd, q(P), q(N_), .0075, .0030, "metal", closed=True)
        dr = lambda pts, w=.0038: (lambda z: ribbon(gd, *z, w, .0020, "metal", taper=.2))(uvs(P, N_, pts))
        def uvs(P, N_, pts, n=24): q = curve(pts, n); i = q[:, 0]*(P.shape[0]-1); j = q[:, 1]*(P.shape[1]-1); I = np.minimum(i.astype(int), P.shape[0]-2); J = np.minimum(j.astype(int), P.shape[1]-2); fa, fb = (i-I)[:, None], (j-J)[:, None]; F = lambda A: A[I, J]*(1-fa)*(1-fb)+A[I+1, J]*fa*(1-fb)+A[I, J+1]*(1-fa)*fb+A[I+1, J+1]*fa*fb; return F(P), unit(F(N_))
        for k in (1, -1): dr([(.5+k*.04, .97), (.5+k*.05, .70), (.5+k*.22, .52), (.5+k*.38, .36), (.5+k*.30, .28)]); dr([(.5+k*.40, .90), (.5+k*.30, .78), (.5+k*.18, .86), (.5+k*.26, .93)], .003); dr([(.5, .10), (.5+k*.16, .26), (.5, .46)], .0032)
        p, n = uvs(P, N_, [(.5, .27), (.5, .275)], 2); gd.merge(gem(.0075, .017, .005, "crystal", z=.0015), frame(p[0], n[0])); gd.build("Guard."+nm, "Clothing", "arm."+nm)

def skirts():
    """Coat tails: six lined panels with slits plus two short front points."""
    def panel(name, a0, a1, ztop, hem, gap0=0., gap1=0., off=0., nu=22, nv=26, fold=.006, mat="coat", dz=0):
        m = Mesh(); u = lin(0, 1, nu); v = lin(0, 1, nv); P = np.zeros((nu, nv, 3)); h = np.array([hem(x) for x in u])
        for j, q in enumerate(v):
            z = ztop + (h-ztop)*(1-q); dn = 1-q; A = D(a0 + gap0*dn**1.2 + u*((a1-gap1*dn**1.2) - (a0+gap0*dn**1.2))); P[:, j] = skirt(A, z, off + fold*np.cos(u*2*np.pi)*dn)
        c = P.reshape(-1, 3).mean(0); N = sheet(m, P, .0045, mat, "lining", ref=V(0, .02, c[2])); return m, P, N
    out = []; T = 1.045
    def trim(P, N, name, sides=(1, 1), tails=True, w=.009, art=(), start=0):
        t = Mesh(); q = []
        if sides[0]: q.append((P[0, :0:-1], N[0, :0:-1]))
        q.append((P[:, 0], N[:, 0])); 
        if sides[1]: q.append((P[-1, 1:], N[-1, 1:]))
        ribbon(t, np.vstack([x[0] for x in q]), np.vstack([x[1] for x in q]), w, .0018)
        for pts, ww in art:
            c = curve(pts, 26); i = np.clip(c[:, 0], 0, 1)*(P.shape[0]-1); j = np.clip(c[:, 1], 0, 1)*(P.shape[1]-1); I = np.minimum(i.astype(int), P.shape[0]-2); J = np.minimum(j.astype(int), P.shape[1]-2); fa, fb = (i-I)[:, None], (j-J)[:, None]; F = lambda A: A[I, J]*(1-fa)*(1-fb)+A[I+1, J]*fa*(1-fb)+A[I, J+1]*(1-fa)*fb+A[I+1, J+1]*fa*fb; ribbon(t, F(P), unit(F(N)), ww, .0014, taper=.2)
        t.build(name, "Clothing", "skirt", outline=.0004)
    def fl(c, w, h=1.):      # interlaced ogival leaves, symmetric about c
        o = []
        for k in (1, -1): o += [([(c, .36*h), (c+k*w*.42, .22*h), (c+k*w*.10, .12*h), (c-k*w*.38, .035)], .0046), ([(c, .25*h), (c+k*w*.20, .165*h), (c, .075*h)], .0032), ([(c+k*w*.74, .27*h), (c+k*w*.40, .15*h), (c+k*w*.66, .05)], .0040), ([(c+k*w*.74, .27*h), (c+k*w*.82, .15*h), (c+k*w*.66, .05)], .0030)]
        return o
    side_hem = lambda x: .400 + (.530-.400)*min(x/.34, 1)**.85 - .035*max(0, (x-.45)/.55)
    back_hem = lambda x: .495 - .055*x**1.2
    for nm, s in SIDES:
        for tag, a0, a1, hem, g0, g1, art in (("Side", 44, 147, side_hem, 0, 5, fl(.17, .16, 1.1) + fl(.80, .16, .85)), ("Back", 147, 180, back_hem, 3, 4, fl(.52, .42, 1.))):
            m, P, N = panel("", a0, a1, T, hem, g0, g1); 
            if s < 0: 
                for i, v in enumerate(m.v): m.v[i] = side(v, -1)
                P, N = side(P, -1), side(N, -1)
            m.build(f"Coat_{tag}.{nm}", "Clothing", "skirt"); trim(P, N, f"Coat_{tag}_Trim.{nm}", art=art)
        m, P, N = panel("", 1.5, 40, T, lambda x: .985 - .150*sstep(0, .48, x) + .040*sstep(.48, 1, x), off=-.006, nu=18, nv=14, fold=.002, mat="white")
        if s < 0:
            for i, v in enumerate(m.v): m.v[i] = side(v, -1)
            P, N = side(P, -1), side(N, -1)
        m.build(f"Coat_Point.{nm}", "Clothing", "skirt"); trim(P, N, f"Coat_Point_Trim.{nm}", w=.008, art=[([(.42, .10), (.36, .30), (.44, .44), (.50, .30), (.46, .16)], .003), ([(.52, .12), (.64, .22), (.60, .36)], .003), ([(.36, .12), (.26, .24), (.30, .36)], .003)])
    d = Mesh()        # navy diamonds capping the slits
    for a, z, w, h in ((180, .905, .017, .036), (147, .840, .013, .028), (-147, .840, .013, .028)):
        p = skirt(D(a), z, .003); n = outward(skirt, np.array([D(a)]), np.array([z]))[0]; M = frame(p, n); d.merge(gem(w*.62, h*.66, .004, "crystal"), M); d.merge(gem(w*.95, h*.95, .0022, "navy"), M); d.merge(bezel(w, h, .0075, .004), M)
    d.build("Coat_Diamonds", "Accessories", "skirt", outline=.0006)

def cape():
    """Half-cape on the character-left shoulder: collar line -> over deltoid -> pointed hems."""
    K = np.array([   # rows top->bottom, columns front->back
        [(.030, -.052, 1.402), (.062, -.030, 1.428), (.078, .024, 1.437), (.062, .074, 1.430), (.004, .098, 1.395)],
        [(.058, -.100, 1.352), (.128, -.066, 1.402), (.158, .026, 1.419), (.126, .092, 1.398), (.022, .118, 1.335)],
        [(.066, -.120, 1.290), (.158, -.086, 1.335), (.216, .024, 1.348), (.166, .114, 1.325), (.028, .126, 1.262)],
        [(.072, -.126, 1.210), (.160, -.102, 1.255), (.246, .020, 1.278), (.184, .130, 1.240), (.034, .138, 1.175)],
        [(.080, -.131, 1.124), (.164, -.116, 1.190), (.268, .014, 1.212), (.200, .146, 1.180), (.046, .156, 1.086)]], float)
    nu, nv = 44, 26; A = np.stack([curve(r, nu) for r in K]); P = np.stack([curve(A[:, i], nv)[::-1] for i in range(nu)]); u = lin(0, 1, nu)[:, None]; v = lin(0, 1, nv)[None]
    c = V(.10, .02, 1.30); N = grid_normals(P, False, c); P = P + N*(.0085*(np.abs(np.sin(u*5.5*np.pi+.4))**.8*2-1)*(1-v)**1.1)[..., None]
    m = Mesh(); N = sheet(m, P, .004, "cape", "violet", ref=c); m.build("Cape", "Clothing", "cape")
    t = Mesh()
    for ins, w in ((0, .0055), (1.6, .003)):
        I = lin(0, nu-1, 60); f = lambda A, i, j: (lambda a, b, fa, fb: A[a, b]*(1-fa)*(1-fb)+A[a+1, b]*fa*(1-fb)+A[a, b+1]*(1-fa)*fb+A[a+1, b+1]*fa*fb)(min(int(i), nu-2), min(int(j), nv-2), i-min(int(i), nu-2), j-min(int(j), nv-2))
        q = [(ins, j) for j in lin(nv-1, ins, 24)] + [(i, ins) for i in lin(ins, nu-1-ins, 60)][1:] + [(nu-1-ins, j) for j in lin(ins, nv-1, 24)][1:]
        ribbon(t, np.array([f(P, *x) for x in q]), unit(np.array([f(N, *x) for x in q])), w, .0014, "navy" if ins == 0 else "trim")
    t.build("Cape_Trim", "Clothing", "cape", outline=.0004)
    # gathered roll along the neckline
    r = Mesh(); T = curve([(.050, -.092, 1.372), (.070, -.040, 1.428), (.088, .024, 1.442), (.066, .086, 1.420), (.012, .118, 1.342)], 34); tt = unit(np.gradient(T, axis=0)); n = unit(T - V(.03, .02, 1.36)); n = unit(n - np.sum(n*tt, -1, keepdims=True)*tt); b = np.cross(tt, n); a = np.arange(16)/16*2*np.pi
    loft(r, [T[i] + np.outer(np.cos(a)*(.017+.002*np.cos(3*a+i*.35)), b[i]) + np.outer(np.sin(a)*(.010+.0025*np.cos(3*a+i*.35)), n[i]) for i in range(34)], "navy"); r.build("Cape_Roll", "Clothing", "cape")

def belts():
    m = Mesh(); n = 72; a = np.arange(n)/n*2*np.pi
    def hoop(z, off, w, h, mat): 
        zz = z(a) if callable(z) else np.full(n, z); fn = skirt; ribbon(m, fn(a, zz, off), outward(fn, a, zz), w, h, mat, closed=True, sink=.004)
    hoop(1.038, .0050, .064, .0030, "navy"); hoop(1.038, .0090, .043, .0034, "leather")
    for s in (1, -1): hoop(lambda a: .957 - s*.050*np.sin(a), .0095 + .0045*(s > 0), .027, .0034, "leather")
    m.build("Belts", "Clothing", "belt")

def legs_extra():
    t = Mesh(); S = B.leg_s(); n = 40
    for s in (1, -1):
        q = np.c_[lin(.12, .60, 30), np.zeros(30)]; ribbon(t, side(S(q[:, 0], q[:, 1], .0045), s), side(limb_n(S, q[:, 0], q[:, 1]), s), .0022, .0009, "shirt")
    t.build("Trouser_Seams", "Clothing", "legs", outline=0); m = Mesh(); a = np.arange(n)/n*2*np.pi; tt = .185
    for dt, w, h, mat in ((0, .044, .003, "leather"), (-.022, .006, .0048, "cuff"), (.022, .006, .0048, "cuff")): ribbon(m, S(np.full(n, tt+dt), a, .0065), limb_n(S, np.full(n, tt+dt), a), w, h, mat, closed=True, sink=.004)
    m.build("Thigh_Strap", "Clothing", "leg.L")

BOOT = [ # z centre, y centre, pitch(deg), half width, half depth  (rings tilt from the shaft into the foot)
    (.440, .012, 0, .0520, .0560), (.390, .012, 0, .0500, .0545), (.320, .017, 0, .0480, .0535), (.240, .022, 0, .0425, .0480), (.170, .026, 0, .0375, .0430), (.130, .027, 4, .0375, .0440),
    (.103, .031, 14, .0385, .0530), (.079, .030, 32, .0400, .0630), (.061, .021, 51, .0420, .0650), (.054, -.018, 76, .0440, .0480), (.046, -.055, 90, .0470, .0380), (.038, -.092, 94, .0465, .0300), (.031, -.122, 98, .0390, .0230), (.026, -.142, 100, .0240, .0150)]
def boots():
    cx = C.LEG["ankle"][0]+.002; K = np.array(BOOT); k = np.arange(len(K)); n = 32; a = np.arange(n)/n*2*np.pi
    def F(t, a, off=0.):
        z, y, p, w, d = np.moveaxis(spline(k, K, np.asarray(t, float)), -1, 0); p = D(p); c, s = np.cos(a), np.sin(a); toe = .006*sstep(8, 12, t); q = np.abs(c)**.92*np.sign(c)
        return np.stack([cx + (w+off)*s + toe, y - (d+off)*q*np.cos(p), z + (d+off)*q*np.sin(p)], -1)
    def FN(t, a, off=0.):
        e = 1e-2; nrm = unit(np.cross(F(t, a+e, off)-F(t, a-e, off), F(np.asarray(t)+e, a, off)-F(np.asarray(t)-e, a, off))); o = F(t, a, off+.01)-F(t, a, off); return np.where(np.sum(nrm*o, -1, keepdims=True) < 0, -nrm, nrm)
    for nm, s in SIDES:
        m = Mesh(); T = np.r_[lin(0, 5, 18), lin(5.3, 13, 22)]; R = [side(F(np.full(n, t), a), s) for t in T]; e = R[-1]; c = e.mean(0); loft(m, R + [c+(e-c)*.55+V(0, -.005, 0)], "boot")
        ob = m.build("Boot."+nm, "Clothing", "leg."+nm); d = Mesh(); ref = side(V(cx, .02, .06), s)
        def shell(t0, t1, aw, off, mat, nt=12, na=28, th=.003, edge=None, full=False, e0=None, e1=None):
            A = lin(-aw, aw, na); B0 = np.array([t0 + (e0(x) if e0 else 0) for x in A/aw]); B1 = np.array([t1 + (e1(x) if e1 else 0) for x in A/aw]); q = lin(0, 1, nt)[None]; tt = B0[:, None]*(1-q)+B1[:, None]*q; AA = np.repeat(A[:, None], nt, 1); P = side(F(tt, AA, off), s); N = side(FN(tt, AA, off), s)
            Q = P - N*th; nv = P.shape[1]; tmp = Mesh(); sheet(tmp, P, th, mat, ref=P.mean(0) - N.reshape(-1, 3).mean(0)*.2); d.merge(tmp)
            if edge: ribbon(d, *( (P[:, 0], N[:, 0]) if edge[0] == 0 else (P[:, -1], N[:, -1])), edge[1], .0016, edge[2])
            return P, N
        shell(7.0, 9.7, D(172), .0016, "cuff", 14, 36, e0=lambda x: -.25+.5*abs(x))                                  # dark vamp
        shell(9.5, 12.9, D(150), .0036, "boot", 12, 30, e0=lambda x: .9*abs(x)**1.0 - .75*np.exp(-(x/.16)**2)+.3, edge=(0, .003, "trim"))   # toe cap
        A = lin(D(118), D(242), 18); H = np.stack([side(F(np.full(18, t), A, .0034), s) for t in lin(6.6, 9.2, 9)], 1); sheet(d, H, .003, "boot", ref=side(V(cx, -.02, .07), s))                                # heel cup
        P, N = shell(7.75, 8.65, D(92), .0062, "boot", 8, 30); [ribbon(d, P[:, j], N[:, j], .003, .0015, "trim") for j in (0, -1)]                      # instep strap
        for x in (-.86, .86): p = side(F(np.array([8.1]), np.array([x*D(92)]), .0065), s)[0]; q = side(FN(np.array([8.1]), np.array([x*D(92)])), s)[0]; d.merge(ball(.0045, (0, 0, 0), sq=(1, 1, .6)), frame(p, q))
        shell(4.35, 6.0, D(179), .0050, "boot", 8, 40, e1=lambda x: -.35+.55*abs(x)**1.0 if abs(x) < .9 else .15, edge=(1, .0035, "trim"))                                                      # greave flare
        # greave emblem + ridge
        def art(pts, w, h=.0016, off=.0006): q = curve(pts, 28); ribbon(d, side(F(q[:, 0], D(q[:, 1]), off), s), side(FN(q[:, 0], D(q[:, 1])), s), w, h, "trim", taper=.1)
        art([(2.75, 0), (3.5, 0), (4.8, 0)], .0024)
        for k_ in (1, -1): art([(1.0, k_*14), (1.25, k_*22), (1.6, k_*10), (1.9, k_*17), (2.3, k_*5), (2.5, k_*9), (2.85, 0)], .0036); art([(.9, k_*3), (1.15, k_*10), (1.42, 0)], .0036); art([(1.5, 0), (1.85, k_*8), (2.2, 0)], .0028); art([(.8, k_*32), (1.8, k_*36), (3.4, k_*62), (4.4, k_*70)], .0016)
        # folded cuff, split at the front with drooping points
        A = lin(D(11), D(349), 46); U = lin(0, 1, 10); fr = np.exp(-(np.minimum(A, 2*np.pi-A)-D(11))/D(38)); zt = np.full(46, .447); zb = .374 - .038*fr; P = np.stack([np.stack([cx+(.0585+.009*np.sin(q*np.pi*.6))*np.sin(A), .012-(.0625+.009*np.sin(q*np.pi*.6)+.005*fr*q)*np.cos(A), zt+(zb-zt)*q], -1) for q in U], 1); P = side(P, s)
        N = sheet(d, P, .0055, "cuff", ref=side(V(cx, .012, .41), s)); q = lambda X: np.vstack([X[0, :], X[1:, -1], X[-1, -2::-1]]); ribbon(d, q(P), q(N), .0075, .0020, "trim")
        for i in (3, -4): d.merge(gem(.0035, .0055, .0025, "metal"), frame(P[i, 7]+N[i, 7]*.001, N[i, 7]))
        # sole + stacked heel
        for y0, y1, z0, z1, off in ((-.152, .082, .0085, .0165, .003), (.022, .083, .0, .0095, .001)):
            o = []; Y = np.r_[lin(y0, y1, 18)]; hw = np.interp(Y, [-.152, -.146, -.128, -.09, -.05, 0, .05, .074, .082], [.004, .020, .037, .0475, .046, .037, .037, .028, .010]); 
            if y0 > 0: hw = np.interp(Y, [.022, .03, .06, .076, .083], [.034, .036, .0355, .026, .010])
            o = np.vstack([np.c_[cx+.004+hw+off, Y], np.c_[cx+.004-hw-off, Y][::-1]]); lift = lambda z: z + .006*sstep(-.09, -.15, o[:, 1])*(y0 < 0)
            loft(d, [side(np.c_[cx+(o[:, 0]-cx)*k_, o[:, 1]*1., lift(z)], s) for z, k_ in ((z0, .96), (z0+.0015, 1), (z1-.001, 1), (z1, .97))], "cuff" if y0 > 0 else "trim")
        d.build("Boot_Detail."+nm, "Clothing", "leg."+nm, outline=.0007)

def build():
    B.trousers(); shirt(); jacket(); lapels(); collar(); straps(); sleeves(); skirts(); cape(); belts(); legs_extra(); boots()
