"""All parts are unwrapped at creation (grid / loft / height-azimuth UVs). This pass audits and repairs faces with collapsed UVs."""
import bpy, bmesh, numpy as np
def uv_areas(me):
    uv = np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2); out = np.zeros(len(me.polygons))
    for i, p in enumerate(me.polygons): q = uv[p.loop_start:p.loop_start+p.loop_total]; r = np.roll(q, -1, 0); out[i] = abs(np.sum(q[:, 0]*r[:, 1]-q[:, 1]*r[:, 0]))/2
    return out, uv
def repair():
    fixed = 0
    for ob in [o for o in bpy.data.objects if o.type == "MESH"]:
        me = ob.data; a, _ = uv_areas(me); bad = np.nonzero(a < 1e-9)[0]; L = me.uv_layers[0].data
        for i in bad.tolist():            # tiny planar island around the collapsed location -> same texel colour, valid tangent
            p = me.polygons[i]; c = L[p.loop_start].uv.copy(); n = p.loop_total
            for k in range(n): t = 2*np.pi*k/n; L[p.loop_start+k].uv = (c[0]+.0015*np.cos(t), c[1]+.0015*np.sin(t))
        fixed += len(bad)
    print("[uv] repaired faces:", fixed); return fixed
