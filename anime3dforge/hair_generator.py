"""Layered hair: scalp under-volume + individually controllable tapered clumps + secondary strands."""
import numpy as np, bpy, random
import config as C
from meshlib import *
S = C.SHELL

def shell(az, z, off=0.):
    """Hair envelope. az in degrees, 0 front; z relative to chin."""
    az, z = np.broadcast_arrays(np.radians(np.asarray(az, float)), np.asarray(z, float)); t = z - S["cz"]
    up = np.sqrt(np.clip(1 - (t/S["c"])**2, .0009, 1)); lo = 1 - (.30 + .17*sstep(.1, -.4, np.cos(az)))*np.clip(-t/.15, 0, 1.3)**1.6; r = np.where(t > 0, up, lo)
    back = np.where(np.cos(az) < 0, 1 - .16*sstep(.10, -.02, z)*-np.cos(az), 1)
    k = sstep(.17, .262, z); return np.stack([(S["a"]*r+off)*np.sin(az) + S["crown"][0]*k, S["cy"] - (S["b"]*r*back+off)*np.cos(az) + S["crown"][1]*k, z], -1)

def lock(mb, keys, width, thick, twist=0, n=26, prof=None, mat="hair", world=None):
    """Tapered, ridged clump along a spline. width/taper/curvature/rotation/placement all come from `keys`."""
    if world is None:
        k = np.array(keys, float); q = shell(k[:, 0], k[:, 1], k[:, 2])
        if k[0, 1] > .24:                # major clumps radiate from the whorl
            a0 = np.radians(k[0, 0]); q[0] = V(S['crown'][0] + .010*np.sin(a0), S['cy'] + S['crown'][1] - .010*np.cos(a0), .2585 + min(k[0, 2], .002)); q = np.insert(q, 1, shell(k[0, 0], .249, .001), 0)
        P = curve(q, n); C0 = V(0, S["cy"], .10)
        N = unit((P - C0)*V(1/S["a"]**2, 1/S["b"]**2, .8/S["c"]**2))
    else: P = curve(world, n); N = unit(P - V(0, .02, .16))
    T = unit(np.gradient(P, axis=0)); N = unit(N - np.sum(N*T, -1, keepdims=True)*T); B = np.cross(T, N); t = np.linspace(0, 1, n)
    if twist: a = np.radians(twist)*t; N, B = N*np.cos(a)[:, None]+B*np.sin(a)[:, None], B*np.cos(a)[:, None]-N*np.sin(a)[:, None]
    w = (prof(t) if prof else (.22 + .78*sstep(0, .42, t))*np.clip(1-((t-.42)/.58).clip(0, 1)**2.1, 0, 1))*width/2 + .0002
    h = thick*(.55 + .45*sstep(0, .4, t))*np.clip(1-t**3.5, 0, 1) + .0002
    # cross-section: arched outside with two soft ridges, shallow inside
    cs = [(-1, -.18), (-.74, .30), (-.38, .47), (0, .55), (.38, .47), (.74, .30), (1, -.18), (.45, -.22), (0, -.25), (-.45, -.22)]
    bend = lambda x: -(x*w)**2/.20       # follow skull curvature across the width
    R = np.stack([P + B*(w*x)[:, None] + N*(h*y + bend(x))[:, None] for x, y in cs], 1); st = len(mb.uv); loft(mb, R + V(0, 0, C.Z0), mat)
    for f in range(st, len(mb.uv)):       # hair texture is addressed by azimuth / height => highlight band lines up
        U = np.array([mb.v[-1][i - (mb.n - len(mb.v[-1]))] for i in mb.f[f]]) - V(0, 0, C.Z0); az = np.arctan2(U[:, 0], -(U[:, 1]-S["cy"]))/(2*np.pi)
        az = np.where(az - az[0] > .5, az-1, np.where(az - az[0] < -.5, az+1, az)); mb.uv[f] = list(np.c_[az+.5, (U[:, 2]+.06)/.36])
    return P

def build():
    rnd = random.Random(7); guides = []
    m = Mesh(); a = np.arange(48)/48*360; zs = np.r_[np.linspace(.250, .13, 14), np.linspace(.115, .046, 5)]
    rings = []
    for z in zs:
        p = shell(a, np.full(48, z), -.013); face = np.cos(np.radians(a)) > .25      # hairline: keep the face opening clear
        lift = sstep(.62, .25, np.cos(np.radians(a))) if z < .185 else 1; q = p.copy()
        if z < .185: q[:, 1] = np.where(np.cos(np.radians(a)) > -.55, np.maximum(p[:, 1], np.minimum(-.055 + 1.7*(.185-z), .062)), p[:, 1]); q[:, 0] *= np.where(np.cos(np.radians(a)) > .05, 1-.25*np.clip((.185-z)/.12, 0, 1), 1)
        q[:, 0] *= 1 - .22*np.clip((.11-z)/.09, 0, 1); rings.append(q)
    loft(m, np.array(rings) + V(0, 0, C.Z0), "hair_under"); scalp = m.build("Hair_Scalp", "Hair", "rigid:head", outline=0)
    groups = {"Hair_Front": Mesh(), "Hair_Side": Mesh(), "Hair_Back": Mesh(), "Hair_Strands": Mesh()}
    for name, w, th, keys, tw in C.HAIR:
        g = "Hair_Front" if name.startswith("bang") else "Hair_Back" if name.startswith(("back", "nape")) else "Hair_Side"
        guides.append((name, lock(groups[g], keys, w, th, tw), w))
        if name[:4] in ("bang", "side", "flic", "back") and not name.startswith("back_m"):      # secondary strand hugging each major clump
            j = rnd.choice((-1, 1)); k2 = [(az + j*(5 + 4*i/len(keys)), z + (.012*i/len(keys)), o + .0035 + (.002 if i == len(keys)-1 else 0)) for i, (az, z, o) in enumerate(keys)]
            lock(groups["Hair_Strands"], k2, w*rnd.uniform(.20, .30), th*.55)
    # ahoge: crown -> arcs up and sweeps to the character's right (viewer's left)
    aho = [(.020, -.045, .247), (.026, -.050, .268), (.010, -.056, .284), (-.022, -.060, .284), (-.052, -.062, .266)]
    guides.append(("ahoge", lock(groups["Hair_Strands"], None, .020, .010, world=aho, prof=lambda t: np.sin(np.pi*np.clip(t*.80+.20, 0, 1))**.8), .02))
    obs = [scalp] + [g.build(n, "Hair", "rigid:hair_front" if n == "Hair_Front" else "hair", outline=.0011) for n, g in groups.items()]
    # editable guide curves (hidden): same centre-lines, radius = clump width
    col = collection("HairGuides")
    for name, P, w in guides:
        cu = bpy.data.curves.new("Guide_"+name, "CURVE"); cu.dimensions = "3D"; sp = cu.splines.new("NURBS"); q = P[::5]; sp.points.add(len(q)-1); sp.use_endpoint_u = True
        for i, p in enumerate(q): sp.points[i].co = (*(p+V(0, 0, C.Z0)), 1); sp.points[i].radius = w*50*(1-i/len(q))
        o = bpy.data.objects.new("Guide_"+name, cu); col.objects.link(o); o.hide_render = True
    col.hide_render = True; bpy.context.view_layer.layer_collection.children["HairGuides"].hide_viewport = True
    return obs
