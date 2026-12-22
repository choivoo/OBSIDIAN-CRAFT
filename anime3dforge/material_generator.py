"""Dual-path materials: EEVEE output = cel-shaded NPR, Cycles output = PBR (also what glTF/FBX export reads).
All image textures are authored here procedurally (Pillow) - no third-party assets."""
import bpy, os, math, random, numpy as np
from PIL import Image, ImageDraw, ImageFilter
import config as C

def _hex(h): return tuple(int(h.lstrip("#")[i:i+2], 16) for i in (0, 2, 4))
def _lerp(a, b, t): return np.asarray(a, float) + (np.asarray(b, float)-np.asarray(a, float))*np.asarray(t)[..., None]
def _save(a, n):
    p = os.path.join(C.TEX, n); (a if isinstance(a, Image.Image) else Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))).save(p); return p

def make_textures():
    rnd = random.Random(3); st = lambda a, b, x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a), 0, 1))
    # iris: dark limbal ring + upper shade, violet body, luminous lower crescent, radial fibres
    n = 512; y, x = np.mgrid[0:n, 0:n]; X = (x-n/2+.5)/(n/2); Y = -(y-n/2+.5)/(n/2); r = np.hypot(X, Y); a = np.arctan2(Y, X)
    c = _lerp(_hex("#4d4ea6"), _hex("#aab9ff"), st(.25, -.75, Y)); c = _lerp(c, _hex("#34336f"), st(.05, .75, Y)*.85)
    fib = (np.sin(a*46)+np.sin(a*29+1.3))*.5; c = c*(1+.07*(fib*st(.30, .5, r)*st(.95, .7, r))[..., None])
    c = _lerp(c, _hex("#cfdcff"), .55*st(.16, .0, np.hypot(X*.75, Y+.60)-.12)); c = _lerp(c, _hex("#2b2a5c"), st(.80, .93, r)); _save(c, "iris.png")
    # hair: u = azimuth, v = height; violet tips, jagged highlight band
    W, H = 2048, 1024; v = 1-np.arange(H)/(H-1); z = v*.36-.06; base = _lerp(_hex("#5c5792"), _hex("#484d6d"), st(-.03, .075, z)); im = np.repeat(base[:, None], W, 1)
    im *= (1 + .012*np.sin(np.arange(W)*.55 + 3*np.sin(np.arange(W)*.013)))[None, :, None]; im = Image.fromarray(np.clip(im, 0, 255).astype(np.uint8)); m = Image.new("L", (W, H), 0); d = ImageDraw.Draw(m)
    xx = 0
    while xx < W:        # each tooth is a small vertical diamond/flame, grouped with gaps like the sheet
        w = rnd.randint(10, 26); zc = .177 + .006*math.sin(xx*.021) + rnd.uniform(-.004, .004); h1, h2 = rnd.uniform(.004, .015), rnd.uniform(.006, .021); Yp = lambda q: (1-(q+.06)/.36)*H
        if math.sin(xx*.026+1) > -.55: d.polygon([(xx, Yp(zc)), (xx+w*.5, Yp(zc+h1)), (xx+w, Yp(zc+.002)), (xx+w*.55, Yp(zc-h2))], fill=215)
        xx += int(w*.72)
    _save(Image.composite(Image.new("RGB", (W, H), _hex("#8d90c6")), im, m.filter(ImageFilter.GaussianBlur(1.6))), "hair.png")
    # skin with cheek / ear / nose-tip warmth painted in the head UV
    n = 1024; y, x = np.mgrid[0:n, 0:n]; U = x/n; Vv = 1-y/n; c = np.ones((n, n, 3))*_hex(C.PALETTE["skin"][0])
    import face_generator as FG
    for sx in (1, -1):
        q = FG.front_uv(sx*.045, .064); uu = np.interp(np.interp(q[0], FG.PHI, range(FG.NC)), [0, FG.NF, FG.NC], [.1, .8, 1.1]); vv = np.interp(q[1], FG.VR, range(FG.NR))/(FG.NR-1)
        c = _lerp(c, _hex("#f7b7a8"), .42*np.exp(-((U-uu)/.055)**2-((Vv-vv)/.048)**2))
    _save(c, "skin.png")
    # coat: white satin, cool gradient to the hem, faint woven seams
    n = 1024; y, x = np.mgrid[0:n, 0:n]; U = x/n; Vv = 1-y/n; c = _lerp(np.ones((n, n, 3))*_hex("#f7f7fb"), _hex("#d6d8ea"), .6*st(.55, .0, Vv)); im = Image.fromarray(c.astype(np.uint8)); d = ImageDraw.Draw(im)
    for q in (.33, .66): d.line([(n*q, 0), (n*q, n*.62)], fill=_hex("#d5d6e4"), width=3)
    _save(im, "coat.png")
    # cape: navy, violet lift towards the hem, filigree line-work
    c = _lerp(np.ones((n, n, 3))*_hex("#363659"), _hex("#45427a"), .8*st(.45, .0, Vv)); im = Image.fromarray(c.astype(np.uint8)); d = ImageDraw.Draw(im)
    P = lambda u, w: (n*u, n*(1-w)); gl, sv = _hex("#7c84cf"), _hex("#a5a4b6")
    def leaf(u, w, L, a0, bend, c, wd):      # tapered S-curve pair forming a leaf
        for s in (1, -1): d.line([P(u + math.sin(a0+bend*t)*L*t + s*.018*math.sin(math.pi*t)*math.cos(a0), w + math.cos(a0+bend*t)*L*t*1.3 - s*.018*math.sin(math.pi*t)*math.sin(a0)) for t in np.linspace(0, 1, 26)], fill=c, width=wd, joint="curve")
    for u0, s in ((.05, 1), (.95, -1)):         # corner sprays
        for L, a0, b_, c, w in ((.30, .10, .15, gl, 6), (.24, .55, .3, sv, 5), (.20, .95, .35, gl, 5), (.15, 1.25, .2, sv, 5)): leaf(u0+s*.01, .10, L, s*a0, s*b_, c, w)
    for k in range(5):
        u0 = .30 + .10*k
        for s in (1, -1): leaf(u0, .115, .055, s*.95, -s*.5, sv, 4)
        leaf(u0, .115, .085, 0, 0, gl, 4)
    _save(im, "cape.png")
    # tiling twill normal map (PBR path)
    n = 256; y, x = np.mgrid[0:n, 0:n]; h = np.sin((x+y)*2*np.pi/16)*.5+np.sin((x-y)*2*np.pi/8)*.25; gy, gx = np.gradient(h); N = np.stack([-gx, gy, np.ones_like(h)*2.2], -1); N /= np.linalg.norm(N, axis=-1, keepdims=True); _save(N*127.5+127.5, "fabric_normal.png")
    n = 512; y, x = np.mgrid[0:n, 0:n]; rng = np.random.default_rng(5); b = np.array(Image.fromarray((rng.random((64, 64))*255).astype(np.uint8)).resize((n, n), 3), float); c = np.ones((n, n, 3))*_hex(C.PALETTE["leather"][0]); _save(c*(.92+.16*b[..., None]/255), "leather.png")

# name -> (palette key, texture, kind, roughness, metallic)
SPEC = {
    "skin": ("skin", None, "skin", .55, 0), "head_skin": ("skin", "skin.png", "skin", .55, 0), "hair": ("hair", "hair.png", "hair", .38, 0), "hair_under": ("hair", None, "hair", .6, 0),
    "white": ("white", None, "cloth", .7, 0), "coat": ("white", "coat.png", "cloth", .65, 0), "navy": ("navy", None, "cloth", .8, 0), "cape": ("navy", "cape.png", "cloth", .75, 0), "lining": ("lining", None, "cloth", .6, 0),
    "shirt": ("shirt", None, "cloth", .75, 0), "pants": ("pants", None, "cloth", .8, 0), "leather": ("leather", "leather.png", "gloss", .5, 0), "cuff": ("cuff", None, "gloss", .5, 0), "violet": ("violet", None, "gloss", .4, 0),
    "metal": ("metal", None, "metal", .28, 1), "boot": ("boot", None, "metal", .42, .35), "trim": ("trim", None, "metal", .4, .7), "crystal": ("crystal", None, "crystal", .05, 0),
    "iris": (None, "iris.png", "flat", .2, 0), "sclera": ("teeth", None, "sclera", .3, 0), "pupil": ("lash", None, "flat", .2, 0), "glint": ("teeth", None, "flat", .1, 0),
    "lash": ("lash", None, "flat", .8, 0), "mouth": ("mouth", None, "flat", .6, 0), "teeth": ("teeth", None, "flat", .3, 0), "outline": ("outline", None, "outline", 1, 0),
}
def _dark(h, k): return "#%02x%02x%02x" % tuple(int(v*k) for v in _hex(h))

def get(name):
    m = bpy.data.materials.get("M_"+name)
    if m: return m
    key, tex, kind, rough, metal = SPEC[name]; m = bpy.data.materials.new("M_"+name)
    lit, sha = C.PALETTE[key] if key else ("#6a6fc8", "#4d4ea6"); nt = m.node_tree; nt.nodes.clear(); N, L = nt.nodes, nt.links
    m.diffuse_color = C.srgb(lit); m.roughness = rough; m.metallic = metal
    def node(t, x, y, **k):
        n = N.new("ShaderNode"+t); n.location = (x, y)
        for a, b in k.items(): setattr(n, a, b)
        return n
    def mix(x, y, a, b, f=None, mode="MIX", fac=1.):
        n = node("Mix", x, y, data_type="RGBA", blend_type=mode); n.inputs[0].default_value = fac
        if f: L.new(f, n.inputs[0])
        for s, v in ((6, a), (7, b)): 
            if hasattr(v, "links"): L.new(v, n.inputs[s])
            else: n.inputs[s].default_value = v
        return n.outputs[2]
    eo = node("OutputMaterial", 1100, 200, target="EEVEE", name="Out_Toon"); co = node("OutputMaterial", 1100, -300, target="CYCLES", name="Out_PBR"); em = node("Emission", 900, 200); L.new(em.outputs[0], eo.inputs[0]); eo.is_active_output = False; co.is_active_output = True      # exporters follow the PBR output
    p = node("BsdfPrincipled", 600, -300); L.new(p.outputs[0], co.inputs[0]); p.inputs["Roughness"].default_value = rough; p.inputs["Metallic"].default_value = metal; col = C.srgb(lit)
    p.inputs["Base Color"].default_value = col; src = None
    if tex:
        t = node("TexImage", -500, -100); t.image = bpy.data.images.load(os.path.join(C.TEX, tex), check_existing=True); L.new(t.outputs[0], p.inputs["Base Color"]); src = t.outputs[0]
    if kind == "cloth":
        ti = node("TexImage", -500, -500); ti.image = bpy.data.images.load(os.path.join(C.TEX, "fabric_normal.png"), check_existing=True); ti.image.colorspace_settings.name = "Non-Color"
        mp = node("Mapping", -700, -500); mp.inputs["Scale"].default_value = (24, 24, 24); L.new(node("TexCoord", -900, -500).outputs["UV"], mp.inputs[0]); L.new(mp.outputs[0], ti.inputs[0]); nm = node("NormalMap", -200, -500); nm.inputs[0].default_value = .35; L.new(ti.outputs[0], nm.inputs[1]); L.new(nm.outputs[0], p.inputs["Normal"])
        p.inputs["Sheen Weight"].default_value = .25
    if kind == "skin": p.inputs["Subsurface Weight"].default_value = .12; p.inputs["Subsurface Radius"].default_value = (.01, .004, .002)
    if kind == "crystal": p.inputs["Transmission Weight"].default_value = .55; p.inputs["IOR"].default_value = 1.6; p.inputs["Emission Color"].default_value = C.srgb("#7f96ff"); p.inputs["Emission Strength"].default_value = .35
    base = src or col
    if kind == "outline":
        m.use_backface_culling = True; m.use_backface_culling_shadow = True; em.inputs[0].default_value = col
        g = node("NewGeometry", 500, -500); tr = node("BsdfTransparent", 500, -650); mx = node("MixShader", 850, -400); em2 = node("Emission", 600, -650); em2.inputs[0].default_value = col; L.new(g.outputs["Backfacing"], mx.inputs[0]); L.new(em2.outputs[0], mx.inputs[1]); L.new(tr.outputs[0], mx.inputs[2]); L.new(mx.outputs[0], co.inputs[0]); return m
    if kind == "flat":
        if src: L.new(src, em.inputs[0])
        else: em.inputs[0].default_value = col
        return m
    if name == "hair_under": em.inputs[0].default_value = C.srgb("#2a2d4e"); return m
    d = node("BsdfDiffuse", -500, 500); d.inputs[0].default_value = (1, 1, 1, 1); s = node("ShaderToRGB", -300, 500); L.new(d.outputs[0], s.inputs[0]); r = node("ValToRGB", -100, 500); L.new(s.outputs[0], r.inputs[0]); e = r.color_ramp.elements
    lo, hi = {"skin": (.24, .32), "sclera": (.05, .30), "hair": (.34, .44)}.get(kind, (.36, .43)); e[0].position, e[1].position = lo, hi; e[0].color = (0, 0, 0, 1); e[1].color = (1, 1, 1, 1)
    ratio = [a/max(b, .003) for a, b in zip(C.srgb(sha)[:3], C.srgb(lit)[:3])] + [1]
    if kind == "sclera": ratio = [.60, .62, .80, 1]
    dark = mix(-100, 200, base, ratio, mode="MULTIPLY"); c = mix(150, 300, dark, base, r.outputs[0])
    if kind in ("metal", "crystal", "gloss"):         # banded pseudo-reflection keyed on the view-space normal
        g = node("NewGeometry", -900, 800); vt = node("VectorTransform", -700, 800, vector_type="NORMAL", convert_from="WORLD", convert_to="CAMERA"); L.new(g.outputs["Normal"], vt.inputs[0]); xy = node("VectorMath", -500, 800, operation="DOT_PRODUCT"); xy.inputs[1].default_value = (-.35, .80, 0) if kind != "crystal" else (-.6, .6, .2); L.new(vt.outputs[0], xy.inputs[0]); q = node("ValToRGB", -300, 800); ma = node("MapRange", -400, 700); ma.inputs[1].default_value = -1; ma.inputs[2].default_value = 1; L.new(xy.outputs["Value"], ma.inputs[0]); L.new(ma.outputs[0], q.inputs[0]); cr = q.color_ramp
        bands = {"metal": [(0, "#8c8d9c"), (.34, "#9c9daa"), (.42, "#d6d7dc"), (.60, "#dcdde2"), (.68, "#ffffff"), (.80, "#ffffff"), (.86, "#e2e3e8")], "gloss": [(0, "#b0aebc"), (.62, "#d8d8dc"), (.72, "#ffffff"), (.80, "#ffffff"), (.84, "#e0e0e4")], "crystal": [(0, "#5663d6"), (.35, "#7f92f7"), (.5, "#a9bcff"), (.62, "#f3f8ff"), (.74, "#b9ccff"), (1, "#dfe9ff")]}[kind]
        while len(cr.elements) < len(bands): cr.elements.new(.5)
        for el, (ps, h) in zip(cr.elements, bands): el.position = ps; el.color = C.srgb(h)
        c = mix(350, 300, base, q.outputs[0], fac=.88) if kind == "crystal" else mix(350, 300, c, q.outputs[0], mode="MULTIPLY", fac=.85)
        if kind != "crystal": c = mix(500, 300, c, (1.22 if kind == "metal" else 1.12,)*3+(1,), mode="MULTIPLY")
    if kind in ("cloth", "hair", "skin"):             # soft rim keeps dark cloth readable
        lw = node("LayerWeight", 150, 700); lw.inputs[0].default_value = .35; rr = node("ValToRGB", 300, 700); L.new(lw.outputs["Facing"], rr.inputs[0]); rr.color_ramp.elements[0].position = .72; rr.color_ramp.elements[1].position = .82; rr.color_ramp.elements[1].color = (.10,)*3+(1,)
        if kind != "skin": c = mix(700, 300, c, rr.outputs[0], mode="ADD", fac=.35 if name in ("white", "coat") else .8)
    L.new(c, em.inputs[0]); return m
