"""Separate eyeballs: sclera shell, dished iris, pupil and highlight geometry (no flat portrait)."""
import numpy as np
import config as C
from meshlib import *
import face_generator as FG
AX = V(.0275, .013, .0185)      # flattened anime eyeball radii

def build():
    obs = []; D = .0040
    def place(q, s):       # q = (x, z, depth): the eyeball front follows the face curvature, D behind the lids
        x, z, d = np.moveaxis(q, -1, 0); p, n = FG.front(s*(C.EYE["x"]+x), C.EYE["z"]+z); P0 = FG.base(*np.moveaxis(FG.front_uv(s*(C.EYE["x"]+x), C.EYE["z"]+z), -1, 0))
        return P0 + V(0, 1, 0)*(D + d)[:, None] + V(0, 0, C.Z0)
    on = lambda x, z, off: np.stack([x, z, -off*np.ones_like(x)], -1)
    for nm, s in SIDES:
        m = Mesh(); a = np.arange(32)/32*2*np.pi; b = np.linspace(.06, np.pi*.80, 14)
        rings = [place(np.stack([AX[0]*np.sin(t)*np.cos(a), AX[2]*np.sin(t)*np.sin(a), np.full(32, max(0, AX[1]*(1-1.6*np.cos(t)))*(t > .9))], -1), s) for t in b]; loft(m, rings, "sclera")
        def disc(cx, cz, rx, rz, off, mat, rr=(1, .8, .55, .3, .1), dish=0., k=32, sq=1.):
            w = np.arange(k)/k*2*np.pi; vs = []; uv = []
            for r in rr:
                x = cx + rx*r*np.cos(w); z = cz + rz*r*np.sign(np.sin(w))*np.abs(np.sin(w))**sq; q = on(x, z, off); vs.append(place(q, s)); uv.append(np.c_[.5+.5*r*np.cos(w)*s, .5+.5*r*np.sin(w)])
            F = grid_faces(len(rr), k, False, True); nn = len(rr)*k
            if s > 0: F = [f[::-1] for f in F]
            F.append(list(range(nn-k, nn))[::(1 if s < 0 else -1)][::-1]); m.add(np.vstack(vs), F, np.vstack(uv), mat)
        gx = -.0015          # gaze slightly converged
        disc(gx, .0006, .0134, .0146, .0005, "iris", dish=.0001)
        disc(gx, .0012, .0046, .0058, .0009, "pupil")
        disc(gx - s*.0042, .0066, .0030, .0036, .0014, "glint", sq=.9)
        disc(gx + s*.0050, -.0052, .0016, .0019, .0014, "glint")
        obs.append(m.build("Eye."+nm, "Head", "rigid:eye."+nm, outline=0, recalc=False))
    return obs
