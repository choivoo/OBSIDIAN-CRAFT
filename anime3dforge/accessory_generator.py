"""Metal and crystal ornaments: brooches, pauldron, buckles, chains, pendants, pouches."""
import numpy as np
import config as C
from meshlib import *
import clothing_generator as K
D = np.radians
def put(m, part, p, n, up=(0, 0, 1)): m.merge(part, frame(p, n, up))
def chain(m, p0, n, items):
    """Hanging assembly in a local frame at p0; items = list of (kind, params) stacked downwards. Returns length."""
    M = frame(p0, n); y = 0.
    for kind, *a in items:
        if kind == "link": 
            for i in range(a[0]): m.merge(link(.0032, .0016, (0, y-.0045, .003), turn=i % 2 == 1), M); y -= .0078
        elif kind == "bead": m.merge(ball(a[0], (0, y-a[0], .003), a[1] if len(a) > 1 else "metal"), M); y -= 2*a[0]
        elif kind == "shard": m.merge(shard(a[0], a[1], a[0]*.75), M @ frame((0, y, .004), (0, 0, 1), (0, 1, 0))); y -= a[1]
        elif kind == "diamond": m.merge(gem(a[0]*.62, a[1]*.62, .004, a[2], z=.002), M @ frame((0, y-a[1], .002), (0, 0, 1), (0, 1, 0))); m.merge(bezel(a[0]*.9, a[1]*.9, a[0]*.36, .0045), M @ frame((0, y-a[1], .002), (0, 0, 1), (0, 1, 0))); y -= 2*a[1]
        elif kind == "ribbon":
            v = np.linspace(0, 1, 12); w = a[0]; P = np.stack([np.stack([np.full(12, x)*(1), y - a[1]*v - (.5-abs(x)/w)*.012*(v > .95), .003+.0015*np.sin(v*7+x*200)], -1) for x in np.linspace(-w/2, w/2, 5)]); t = Mesh(); sheet(t, P, .002, "violet", ref=V(0, y-a[1]/2, -.1)); m.merge(t, M); y -= a[1]
    return y

def build():
    # --- chest: throat star and cape brooch ---
    m = Mesh(); p, n = K.on_torso(np.array([0.]), np.array([1.368]), -.004); put(m, star(.090, .092, pend=False), p[0], V(0, -1, .22)); q, n2 = K.on_torso(np.array([0.]), np.array([1.312]), -.003)
    put(m, spike(.052, .011, .005, -90), q[0], n2[0]); put(m, bezel(.0075, .011, .003, .003), q[0]+V(0, -.001, .006), n2[0]); m.build("Brooch_Throat", "Accessories", "rigid:chest", outline=.0007)
    m = Mesh(); put(m, star(.084, .104), V(.082, -.129, 1.306), V(.22, -1, .10)); chain(m, V(.084, -.128, 1.246), V(.1, -1, 0), [("bead", .0045, "teeth"), ("bead", .0035, "teeth")]); m.build("Brooch_Cape", "Accessories", "rigid:chest", outline=.0007)
    m = Mesh(); p, n = K.on_torso(np.array([0.]), np.array([1.306]), .016, True); put(m, star(.084, .096), p[0]+V(0, .012, 0), V(0, 1, .05)); m.build("Brooch_Back", "Accessories", "rigid:chest", outline=.0007)
    # --- pauldron: two layered embossed plates over the cape ---
    m = Mesh(); c = V(.146, .024, 1.330); ax = unit(V(1, 0, .55)); up = unit(np.cross(V(0, 1, 0), ax)); up = up if up[2] > 0 else -up; fw = V(0, -1, 0)
    def plate(outline, R, off, mat="metal", th=.004, nr=12, na=64):
        o = np.array(outline, float); a = np.linspace(-180, 180, na, endpoint=False); r = np.interp(a, o[:, 0], o[:, 1]); P = np.zeros((na, nr, 3))
        for j, q in enumerate(np.linspace(.02, 1, nr)):
            x, y = r*q*np.cos(D(a)), r*q*np.sin(D(a)); d = np.sqrt(np.clip(1-(x/R[0])**2-(y/R[1])**2, .02, 1))*R[2]; ridge = .006*np.exp(-(x/.010)**2)*(1-q*.5); P[:, j] = c + np.outer(x, fw) + np.outer(y, up) + np.outer(d+off+ridge, ax)
        t = Mesh(); N = sheet(t, P[:, ::-1], th, mat, cu=True, ref=c-ax*.05); m.merge(t); return P, N[:, ::-1]
    lower = [(-180, .056), (-160, .066), (-140, .060), (-120, .070), (-105, .088), (-90, .104), (-75, .088), (-60, .070), (-40, .060), (-20, .066), (0, .056), (30, .046), (90, .040), (150, .046), (180, .056)]
    upper = [(-180, .058), (-165, .050), (-140, .036), (-110, .034), (-90, .048), (-70, .034), (-40, .036), (-15, .050), (0, .058), (25, .058), (55, .066), (78, .080), (90, .102), (102, .080), (125, .066), (155, .058), (180, .058)]
    for o, off, w in ((lower, .010, .0055), (upper, .0185, .0060)):
        P, N = plate(o, (.082, .113, .088), off); ribbon(m, P[:, -1], N[:, -1], w, .0032, "metal", closed=True)
        def draw(pts, ww):
            q = curve(pts, 26); a = (q[:, 0]+180)/360*P.shape[0]; j = q[:, 1]*(P.shape[1]-1); i = np.floor(a).astype(int); f = (a-i)[:, None]; J = np.minimum(j.astype(int), P.shape[1]-2); g = (j-J)[:, None]; i0, i1 = i % P.shape[0], (i+1) % P.shape[0]; F = lambda A: (A[i0, J]*(1-f)+A[i1, J]*f)*(1-g)+(A[i0, J+1]*(1-f)+A[i1, J+1]*f)*g; ribbon(m, F(P), unit(F(N)), ww, .0022, "trim", taper=.15)
        for k in (1, -1):
            if o is lower: draw([(-90+k*3, .92), (-90+k*18, .74), (-90+k*42, .70), (-90+k*62, .86)], .004); draw([(-90+k*3, .76), (-90+k*22, .60), (-90+k*50, .56), (-90+k*72, .74)], .003); draw([(-90+k*2, .60), (-90+k*30, .46), (-90+k*66, .46)], .003)
            else: draw([(90+k*3, .86), (90+k*20, .62), (90+k*48, .55), (90+k*70, .78)], .004); draw([(90+k*2, .60), (90+k*34, .40), (90+k*80, .50)], .003)
    m.build("Pauldron", "Accessories", "rigid:pauldron", outline=.0011)
    # --- right arm band crystal, buckle ---
    S = K.sleeve_s()
    for nm, s in SIDES:
        m = Mesh(); p = side(S(np.array([.318]), np.array([D(90)]), .013), s)[0]; n = side(limb_n(S, np.array([.33]), np.array([D(90)])), s)[0]; put(m, gem(.0115, .024, .007), p, n); put(m, bezel(.0145, .030, .0065, .0050), p, n)
        p = side(S(np.array([.33]), np.array([D(20)]), .0115), s)[0]; n = side(limb_n(S, np.array([.33]), np.array([D(20)])), s)[0]; t = Mesh(); q = poly([(-.007, .011), (.007, .011), (.007, -.011), (-.007, -.011)], 20, True); ribbon(t, np.c_[q, 0*q[:, 0]], (0, 0, 1), .003, .002, "metal", closed=True); put(m, t, p, n); m.build("ArmBand_Crystal."+nm, "Accessories", "arm."+nm, outline=.0006)
    # --- belt hardware ---
    at = lambda x, z, off=.014: (lambda a: (skirt(a, z, off), outward(skirt, np.array([a]), np.array([z]))[0]))(float(np.arcsin(x/skirt(np.pi/2, z, off)[0])))
    m = Mesh(); p, n = at(-.060, 1.037, .0135); put(m, bezel(.027, .029, .010, .005), p, n); put(m, spike(.046, .010, .004, 0, .010), p, n); put(m, spike(.034, .007, .003, 180, -.006), p, n); put(m, spike(.018, .016, .004, 0, .040), p, n)
    p, n = at(.080, 1.037, .0135); put(m, gem(.013, .017, .004, "navy", z=.002), p, n); put(m, gem(.004, .005, .003, "metal", z=.006), p, n); put(m, bezel(.018, .023, .008, .005), p, n)
    for x in (-.105, -.092, .010, .030, .108, .118): p, n = at(x, 1.037, .0128); put(m, ball(.0030, (0, 0, 0), sq=(1, 1, .6)), p, n)
    p = skirt(np.pi+D(-22), 1.037, .0135); n = outward(skirt, np.array([np.pi+D(-22)]), np.array([1.037]))[0]; put(m, bezel(.024, .027, .008, .004), p, n)
    for a in (-34, -40): put(m, ball(.003, (0, 0, 0), sq=(1, 1, .6)), skirt(np.pi+D(a), 1.037, .0128), outward(skirt, np.array([np.pi+D(a)]), np.array([1.037]))[0])
    m.build("Belt_Hardware", "Accessories", "rigid:hips", outline=.0007)
    m = Mesh(); p, n = at(.082, 1.018, .020); chain(m, p, V(.35, -1, .25), [("link", 2), ("diamond", .0165, .026, "navy"), ("link", 2), ("shard", .013, .062), ("bead", .0025), ("shard", .0085, .036)]); m.build("Pendant.L", "Accessories", "rigid:pendant.L", outline=.0006)
    m = Mesh(); p, n = at(-.090, 1.010, .020); chain(m, p, V(-.35, -1, .22), [("link", 3), ("diamond", .012, .018, "metal"), ("ribbon", .018, .150), ("bead", .0035), ("bead", .0045), ("shard", .0095, .050)]); m.build("Pendant.R", "Accessories", "rigid:pendant.R", outline=.0006)
    for nm, s in SIDES:         # pouches and hip crystals
        m = Mesh(); a = D(96)*s; z = .925; n = outward(skirt, np.array([a]), np.array([z]))[0]; n = unit(n*V(1, 1, .2)); p = skirt(a, z, .031)
        def box(w, h, d, c, mat, r=.007):
            k = []; 
            for zz, f in ((-d, .86), (-d*.7, 1), (d*.6, 1), (d, .84)):
                q = np.array([(sx*(w*f-r)+r*np.cos(t), sy*(h*f-r)+r*np.sin(t)) for sx, sy, t0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)) for t in D(t0+np.array([0, 30, 60, 90]))]); k.append(np.c_[q[:, 0]+c[0], q[:, 1]+c[1], np.full(16, zz+c[2])])
            t = Mesh(); loft(t, k, mat); return t
        put(m, box(.031, .045, .018, (0, 0, 0), "leather"), p, n); put(m, box(.034, .021, .021, (0, .029, .001), "leather"), p, n); put(m, gem(.007, .010, .004, "metal", z=.022), p-V(0, 0, -.012), n); m.build("Pouch."+nm, "Accessories", "belt", outline=.0009)
        m = Mesh(); chain(m, skirt(a, .895, .030)+V(0, -.016, -.012), unit(V(s, -.6, .1)), [("link", 3), ("shard", .012, .060)]); m.build("Hip_Crystal."+nm, "Accessories", "rigid:pendant."+nm, outline=.0006)
    # thigh strap diamond
    import body_generator as B
    S = B.leg_s(); p = S(np.array([.185]), np.array([D(8)]), .010)[0]; n = limb_n(S, np.array([.185]), np.array([D(8)]))[0]; m = Mesh(); put(m, gem(.011, .015, .004, "navy", z=.001), p, n); put(m, gem(.004, .0055, .003, "metal", z=.005), p, n); put(m, bezel(.018, .025, .0085, .005), p, n)
    for x in (-1, 1): put(m, spike(.016, .006, .002, 90-90*x, .019), p, n)
    m.build("Thigh_Diamond", "Accessories", "leg.L", outline=.0007)
