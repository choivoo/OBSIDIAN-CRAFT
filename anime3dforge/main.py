"""ANIME 3D FORGE pipeline.   python main.py [build|stills|inspect|animate|export|validate|all]"""
import sys, os, time, subprocess; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, config as C
BLEND = os.path.join(C.OUT, "character_final.blend"); os.makedirs(os.path.join(C.OUT, "frames"), exist_ok=True)
def build():
    import reference_setup as RS, material_generator as M, render_generator as R, body_generator as B, face_generator as F, eye_generator as E, hair_generator as H, clothing_generator as K, accessory_generator as A, rig_generator as G, animation_generator as AN, uv_generator as U
    t = time.time(); RS.reset(); print("[spec]", RS.specification()["head_to_body"]); M.make_textures(); R.stage(); B.build(); F.build(); E.build(); H.build(); K.build(); A.build(); U.repair(); G.build(); AN.build(); R.outlines(); RS.board()
    AN.rest(); AN.activate("Idle"); R.cam(); bpy.context.scene.frame_set(1); bpy.context.preferences.filepaths.save_version = 0; bpy.ops.file.pack_all(); bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True); print(f"[build] saved {BLEND} in {time.time()-t:.0f}s")
def load(rest=True):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    if rest: import animation_generator as AN; AN.rest(); bpy.context.scene.frame_set(1)
def stills(): load(); import render_generator as R; R.turnaround(); R.beauty()
def inspect(): load(); import render_generator as R; R.wireframe(); R.materials(); R.expressions()
def frames(i, n): load(False); import render_generator as R; R.frames(int(i), int(n))
def beauty(): load(); import render_generator as R; R.beauty()
def animate(n=2):
    import glob
    for f in glob.glob(os.path.join(C.OUT, "frames", "f_*.png")): os.remove(f)
    resume(n)
def resume(n=2):
    """Render missing frames. Workers handle short batches: software Vulkan can segfault in long-running processes."""
    import render_generator as R, glob
    from PIL import Image
    total = sum(len(range(0, q[1], 2)) for q in R.SEQ); have = lambda: glob.glob(os.path.join(C.OUT, "frames", "f_*.png")); stuck = 0
    while len(have()) < total:
        before = len(have()); p = [subprocess.Popen([sys.executable, __file__, "frames", str(i), str(n)]) for i in range(n)]; rc = [q.wait() for q in p]
        if any(rc): print("[animate] worker exit codes", rc, "- resuming", flush=True)
        for f in have():
            try: Image.open(f).load()
            except Exception: os.remove(f)          # truncated by a crash
        stuck = stuck+1 if len(have()) <= before else 0
        if stuck >= 3: raise SystemExit("no progress rendering frames")
    R.encode()
def export():
    """Exports use a temporary, modifier-applied state; the .blend on disk stays fully editable."""
    load(); import animation_generator as AN
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        for m in list(o.modifiers):
            if m.type == "SOLIDIFY": o.modifiers.remove(m)
        i = o.data.materials.find("M_outline")
        if i >= 0: o.data.materials.pop(index=i)
        if "outline_w" in o.vertex_groups: o.vertex_groups.remove(o.vertex_groups["outline_w"])
        bpy.context.view_layer.objects.active = o
        for m in [m.name for m in o.modifiers if m.type in ("MASK", "SUBSURF")]: bpy.ops.object.modifier_apply(modifier=m)
        if "visible_skin" in o.vertex_groups: o.vertex_groups.remove(o.vertex_groups["visible_skin"])
    for m in bpy.data.materials:                    # exporters must see only the PBR graph
        if m.node_tree and "Out_Toon" in m.node_tree.nodes: m.node_tree.nodes.remove(m.node_tree.nodes["Out_Toon"]); m.node_tree.nodes["Out_PBR"].target = "ALL"
    rig = bpy.data.objects["Character_Rig"]; sk = bpy.data.objects["Head"].data.shape_keys
    for d in (rig.animation_data, sk.animation_data):
        for t in d.nla_tracks: t.mute = False
    bpy.ops.object.select_all(action="DESELECT"); rig.select_set(True); [o.select_set(True) for o in bpy.data.objects if o.type == "MESH"]; bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(C.OUT, "character_final.glb"), export_format="GLB", use_selection=True, export_apply=False, export_animations=True, export_animation_mode="NLA_TRACKS", export_morph=True, export_morph_normal=False, export_skins=True, export_yup=True, export_image_format="AUTO")
    bpy.ops.export_scene.fbx(filepath=os.path.join(C.OUT, "character_final.fbx"), use_selection=True, object_types={"ARMATURE", "MESH"}, add_leaf_bones=False, bake_anim=True, bake_anim_use_nla_strips=True, bake_anim_use_all_actions=False, bake_anim_simplify_factor=.5, path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE", use_mesh_modifiers=False)
def validate():
    load(); import validation as VAL
    bad = VAL.run(); print("[validate] FAIL:", bad)
if __name__ == "__main__":
    a = sys.argv[1:] or ["all"]
    if a[0] == "frames": frames(*a[1:])
    elif a[0] == "all":
        for s in ("build", "stills", "inspect", "animate", "export", "validate"): subprocess.run([sys.executable, __file__, s], check=True)
    else: [globals()[s]() for s in a]
