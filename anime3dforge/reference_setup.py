"""Scene reset, reference inspection and (render-hidden) reference board for manual comparison."""
import bpy, json, os
from PIL import Image
import config as C
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.unit_settings.system = "METRIC"; s.render.fps = C.FPS
    print("[reference] Blender", bpy.app.version_string)
def silhouette(x0, x1, y0=112, y1=708):
    """Per-row extents of a figure on the sheet (flat pale background)."""
    im = Image.open(C.REF).convert("RGB"); w = im.crop((x0, y0, x1, y1)); px = w.load(); out = []
    for y in range(w.height):
        xs = [x for x in range(w.width) if abs(px[x, y][0]-221) + abs(px[x, y][1]-225) + abs(px[x, y][2]-229) > 60]
        out.append((y0+y, x0+min(xs), x0+max(xs)) if xs else (y0+y, None, None))
    return out
def specification():
    im = Image.open(C.REF); sil = silhouette(30, 290); head = 206-116; spec = {
        "sheet_px": im.size, "metres_per_px": C.PX, "height_m": C.HEIGHT, "head_to_body": round(595/head, 2),
        "front_extent_px": [min(a for _, a, _ in sil if a), max(b for _, _, b in sil if b)],
        "face": {"eye_line_rel_chin": C.EYE["z"], "eye_spacing": 2*C.EYE["x"], "mouth_rel_chin": C.MOUTH["z"]},
        "palette": {k: v[0] for k, v in C.PALETTE.items()},
        "ambiguities": ["Left/right profile eyes are drawn grey/teal; the violet-blue of the front and portraits is used.",
            "Hair is untinted in profiles but violet-tipped in portraits; portraits win.",
            "The left upper arm under the cape is never visible; mirrored from the right sleeve without emblem.",
            "Pouch count/shape differs between front and back views; one pouch per hip is modelled.",
            "Finger ring / choker prop (sheet, right column) is not worn in any full-body view; interpreted as wrist cuff motif, not added.",
            "Inner thigh and underside of the coat are not shown; lining colour from the visible inner panels is used."]}
    json.dump(spec, open(os.path.join(C.OUT, "character_spec.json"), "w"), indent=1, ensure_ascii=False); return spec
def board():
    img = bpy.data.images.load(C.REF, check_existing=True); e = bpy.data.objects.new("Reference_Sheet", None); e.empty_display_type = "IMAGE"; e.data = img; e.empty_display_size = 1344*C.PX
    e.location = ((672-159)*C.PX, 1.5, (705-378)*C.PX); e.rotation_euler = (1.5708, 0, 0); e.hide_render = True
    from meshlib import collection; collection("Reference").objects.link(e); collection("Reference").hide_render = True
