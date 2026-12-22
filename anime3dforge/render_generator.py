"""EEVEE toon stage, reference-matched cameras, inspection renders, animation preview."""
import bpy, os, math, time, subprocess, sys
from mathutils import Vector
import config as C
def stage():
    s = bpy.context.scene; s.render.engine = "BLENDER_EEVEE"; s.view_settings.view_transform = "Standard"; s.eevee.taa_render_samples = 16
    s.eevee.use_shadows = True; s.eevee.shadow_ray_count = 1; s.eevee.shadow_step_count = 6
    w = bpy.data.worlds.new("World"); s.world = w; bg = w.node_tree.nodes.get("Background") or w.node_tree.nodes.new("ShaderNodeBackground")
    out = next((n for n in w.node_tree.nodes if n.type == "OUTPUT_WORLD"), None) or w.node_tree.nodes.new("ShaderNodeOutputWorld"); w.node_tree.links.new(bg.outputs[0], out.inputs[0]); bg.inputs[0].default_value = C.srgb("#dde2e6"); bg.inputs[1].default_value = 1
    col = bpy.data.collections.new("Stage"); s.collection.children.link(col)
    # the sun rides with the camera azimuth (set in cam) so the lit side is comparable in every view
    l = bpy.data.lights.new("Key", "SUN"); l.energy = 2.6; l.angle = .0; o = bpy.data.objects.new("Key", l); col.objects.link(o)
    c = bpy.data.cameras.new("Camera"); co = bpy.data.objects.new("Camera", c); col.objects.link(co); s.camera = co; w["ambient"] = .12; ambient(.12)
def ambient(v):
    """Camera sees the pale backdrop; surfaces receive a weak ambient so the cel ramp stays predictable."""
    nt = bpy.context.scene.world.node_tree; bg = nt.nodes["Background"]; lp = nt.nodes.new("ShaderNodeLightPath"); b2 = nt.nodes.new("ShaderNodeBackground"); b2.inputs[0].default_value = (1, 1, 1, 1); b2.inputs[1].default_value = v; mx = nt.nodes.new("ShaderNodeMixShader"); o = next(n for n in nt.nodes if n.type == "OUTPUT_WORLD")
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); nt.links.new(b2.outputs[0], mx.inputs[1]); nt.links.new(bg.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], o.inputs[0])
def cam(az=0, el=0, target=(0, 0, .875), ortho=1.95, res=(900, 1350), lens=None, dist=6, light=(-24, 40)):
    if -math.pi < math.radians(az) and math.sin(math.radians(az)) < -.02: light = (-light[0], light[1])     # keep the face side lit
    s = bpy.context.scene; c = s.camera; a, e = math.radians(az), math.radians(el); d = Vector((math.sin(a)*math.cos(e), -math.cos(a)*math.cos(e), math.sin(e))); t = Vector(target); c.location = t + d*dist; c.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    c.data.type = "PERSP" if lens else "ORTHO"; c.data.ortho_scale = ortho
    if lens: c.data.lens = lens
    s.render.resolution_x, s.render.resolution_y = res; a2, e2 = math.radians(az+light[0]), math.radians(light[1]); k = Vector((math.sin(a2)*math.cos(e2), -math.cos(a2)*math.cos(e2), math.sin(e2))); bpy.data.objects["Key"].rotation_euler = (-k).to_track_quat("-Z", "Y").to_euler()
def shot(name, **k):
    t = time.time(); cam(**k); s = bpy.context.scene; s.render.image_settings.file_format = "PNG"; s.render.filepath = os.path.join(C.OUT, name) if not os.path.isabs(name) else name; bpy.ops.render.render(write_still=True); print(f"[render] {name} {time.time()-t:.1f}s", flush=True)
HEAD = dict(target=(0, 0, 1.585), ortho=.40, res=(900, 900))
VIEWS = {"preview_front.png": dict(az=0), "preview_side.png": dict(az=90), "preview_side_right.png": dict(az=-90), "preview_back.png": dict(az=180), "preview_portrait.png": dict(az=28, **HEAD), "preview_portrait_front.png": dict(az=0, **HEAD), "preview_portrait_profile.png": dict(az=90, **HEAD)}
def outlines():
    for o in bpy.data.objects:                # cel look: no jittered hair shadow across the face (restored for the PBR render)
        if o.name.startswith("Hair"): o.visible_shadow = False
    from material_generator import get
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.get("outline"): continue
        o.data.materials.append(get("outline")); m = o.modifiers.new("Outline", "SOLIDIFY"); m.thickness = -o["outline"]; m.offset = -1; m.use_rim = False; m.use_flip_normals = True; m.material_offset = len(o.data.materials)-1
        if "outline_w" in o.vertex_groups: m.vertex_group = "outline_w"
def turnaround(names=None):
    for n, k in VIEWS.items():
        if not names or n in names: shot(n, **k)
def beauty():
    import animation_generator as AG
    AG.activate("Presentation"); s = bpy.context.scene; s.frame_set(50); s.eevee.taa_render_samples = 32; nt = s.world.node_tree; bg = nt.nodes["Background"]; old = tuple(bg.inputs[0].default_value)
    tc = nt.nodes.new("ShaderNodeTexCoord"); sp = nt.nodes.new("ShaderNodeSeparateXYZ"); r = nt.nodes.new("ShaderNodeValToRGB"); nt.links.new(tc.outputs["Window"], sp.inputs[0]); nt.links.new(sp.outputs["Y"], r.inputs[0]); l = nt.links.new(r.outputs[0], bg.inputs[0])
    e = r.color_ramp.elements; e[0].color = C.srgb("#aeb6d6"); e[1].color = C.srgb("#edf0f7"); e[1].position = .75
    shot("preview_beauty.png", az=-16, el=4, target=(-.05, 0, .885), lens=108, dist=5.4, res=(1200, 1700)); nt.links.remove(l); bg.inputs[0].default_value = old; s.eevee.taa_render_samples = 16; AG.rest(); s.frame_set(1)
def wireframe():
    m = bpy.data.materials.new("INSPECT_Wire"); nt = m.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial"); e = nt.nodes.new("ShaderNodeEmission"); w = nt.nodes.new("ShaderNodeWireframe"); w.use_pixel_size = True; w.inputs[0].default_value = .9; x = nt.nodes.new("ShaderNodeMix"); x.data_type = "RGBA"; x.inputs[6].default_value = C.srgb("#dfe3ea"); x.inputs[7].default_value = C.srgb("#26304f"); nt.links.new(w.outputs[0], x.inputs[0]); nt.links.new(x.outputs[2], e.inputs[0]); nt.links.new(e.outputs[0], o.inputs[0])
    mods = [q for ob in bpy.data.objects if ob.type == "MESH" for q in ob.modifiers if q.type in ("SOLIDIFY", "SUBSURF")]
    for q in mods: q.show_render = False
    s = bpy.context.scene; s.view_layers[0].material_override = m; shot("preview_wireframe.png", res=(1400, 2100)); shot("preview_wireframe_head.png", az=20, **{**HEAD, "res": (1400, 1400)}); s.view_layers[0].material_override = None
    for q in mods: q.show_render = True
    bpy.data.materials.remove(m)
def materials():
    """Physically based inspection through the second material output (Cycles)."""
    s = bpy.context.scene; s.render.engine = "CYCLES"; [setattr(o, "visible_shadow", True) for o in bpy.data.objects if o.name.startswith("Hair")]; s.cycles.samples = 40; s.cycles.use_denoising = True; s.cycles.device = "CPU"; k = bpy.data.objects["Key"].data; e = k.energy; k.energy = 2.2; k.angle = .15; lp = [n for n in s.world.node_tree.nodes if n.type == "BACKGROUND" and n.name != "Background"][0]; v = lp.inputs[1].default_value; lp.inputs[1].default_value = .65
    mods = [q for ob in bpy.data.objects if ob.type == "MESH" for q in ob.modifiers if q.name == "Outline"]
    for q in mods: q.show_render = False
    shot("preview_materials.png", az=18, target=(0, 0, 1.18), ortho=1.25, res=(1000, 1300))
    for q in mods: q.show_render = True
    lp.inputs[1].default_value = v; k.energy = e; k.angle = 0; s.render.engine = "BLENDER_EEVEE"; [setattr(o, "visible_shadow", False) for o in bpy.data.objects if o.name.startswith("Hair")]
def expressions():
    from PIL import Image, ImageDraw
    sk = bpy.data.objects["Head"].data.shape_keys.key_blocks; names = ["Neutral"] + list(C.EXPRESSIONS)[:11]; W = Image.new("RGB", (4*360, 3*360))
    for i, n in enumerate(names):
        for k in sk[1:]: k.value = float(k.name == n)
        f = os.path.join(C.OUT, "frames", f"ex_{i}.png"); shot(f, az=12, target=(0, 0, 1.55), ortho=.235, res=(360, 360)); im = Image.open(f).convert("RGB"); ImageDraw.Draw(im).text((10, 8), n, fill=(30, 30, 50)); W.paste(im, (i % 4*360, i//4*360))
    for k in sk[1:]: k.value = 0
    W.save(os.path.join(C.OUT, "preview_expressions.png"))
SEQ = [("Idle", 72, dict(az=0)), ("Blink", 48, dict(az=20, target=(0, 0, 1.56), ortho=.62)), ("Walk", 56, dict(az=50)), ("Run", 54, dict(az=62)), ("Turn", 72, dict(az=0)), ("Presentation", 96, dict(az=-12))]
def frames(part, parts, step=2):
    """Render every `step`-th frame ("on twos"); split over worker processes."""
    import animation_generator as AG
    s = bpy.context.scene; s.eevee.taa_render_samples = 8; s.render.use_persistent_data = True; d = os.path.join(C.OUT, "frames"); os.makedirs(d, exist_ok=True); i = done = 0
    for name, n, k in SEQ:
        AG.activate(name); L = AG.CLIPS[name][1]
        for f in range(0, n, step):
            p = os.path.join(d, f"f_{i:04d}.png")
            if i % parts == part and not os.path.exists(p): s.frame_set(1+f % L); shot(p, **{"res": (480, 720), "target": (0, 0, .90), "ortho": 2.0, **k}); done += 1
            if done >= 24: return
            i += 1
def encode(step=2):
    d = os.path.join(C.OUT, "frames"); out = os.path.join(C.OUT, "animation_preview.mp4"); subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(C.FPS//step), "-i", os.path.join(d, "f_%04d.png"), "-r", str(C.FPS), "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out], check=True)
