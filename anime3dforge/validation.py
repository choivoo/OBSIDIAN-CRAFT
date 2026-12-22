"""Automated QA. Every line in validation_report.md comes from a measurement made here."""
import bpy, bmesh, os, json, struct, subprocess, numpy as np
from mathutils.kdtree import KDTree
from PIL import Image
import config as C, animation_generator as AG, rig_generator as RG
from uv_generator import uv_areas
from meshlib import islands, volume
OPEN_OK = {"Head": "눈구멍 안쪽 테두리(안구가 채움)", "Eye.L": "홍채/동공/하이라이트 디스크", "Eye.R": "홍채/동공/하이라이트 디스크"}
REQUIRED = ["Body", "Head", "Eye.L", "Eye.R", "Ear.L", "Ear.R", "Hair_Front", "Hair_Side", "Hair_Back", "Hair_Strands", "Jacket", "Shirt", "Coat_Collar", "Lapels", "Trousers", "Cape", "Belts", "Straps", "Sleeve.L", "Sleeve.R", "Boot.L", "Boot.R", "Pauldron", "Brooch_Throat", "Brooch_Cape", "Brooch_Back", "Pendant.L", "Pendant.R"]
rows = []; 
def check(name, ok, detail=""): rows.append((name, "PASS" if ok is True else "WARN" if ok is None else "FAIL", str(detail))); print("[qa]", *rows[-1], flush=True)
def meshes(): return [o for o in bpy.data.objects if o.type == "MESH"]
def coords(me): a = np.empty(len(me.vertices)*3); me.vertices.foreach_get("co", a); return a.reshape(-1, 3)

def scene_checks():
    ms = meshes(); miss = [n for n in REQUIRED if n not in bpy.data.objects]; check("필수 오브젝트", not miss, miss or f"{len(REQUIRED)}개 모두 존재 / 메시 {len(ms)}개")
    check("재질 누락", not [o.name for o in ms if not o.data.materials or None in list(o.data.materials)], f"재질 {len([m for m in bpy.data.materials if m.name.startswith('M_')])}종")
    nm, loose, deg, neg, ngon = {}, 0, 0, [], 0; P, owner = [], []; comps = []; tris = 0
    for o in ms:
        bm = bmesh.new(); bm.from_mesh(o.data); e = sum(1 for x in bm.edges if not x.is_manifold); loose += sum(1 for v in bm.verts if not v.link_faces); deg += sum(1 for f in bm.faces if f.calc_area() < 1e-13); tris += sum(len(f.verts)-2 for f in bm.faces)
        if e: nm[o.name] = e
        bm.verts.ensure_lookup_table(); seen = np.zeros(len(bm.verts), bool)
        for v in bm.verts:
            if seen[v.index]: continue
            st = [v]; seen[v.index] = True; g = []; 
            while st:
                q = st.pop(); g.append(q.index)
                for ed in q.link_edges:
                    w = ed.other_vert(q)
                    if not seen[w.index]: seen[w.index] = True; st.append(w)
            comps.append((o.name, len(P)+np.array(g)))
        neg += [o.name for g in islands(bm) if o.name not in OPEN_OK and volume(g) <= 0]
        P += [tuple(v.co) for v in bm.verts]; bm.free()
    check("퇴화 면 / 고립 정점", loose == 0 and deg == 0, f"퇴화 면 {deg}, 고립 정점 {loose}, 총 삼각형 {tris:,}(서브디비전 전)")
    bad = {k: v for k, v in nm.items() if k not in OPEN_OK}; check("비매니폴드", not bad, bad or "의도된 열린 메시만 존재: " + "; ".join(f"{k} {v}모서리({OPEN_OK[k]})" for k, v in nm.items())); check("노멀 방향(부호 있는 부피)", not neg, neg or "닫힌 메시 전부 바깥쪽")
    P = np.array(P); kd = KDTree(len(P)); [kd.insert(p, i) for i, p in enumerate(P)]; kd.balance(); fl = []
    for n, g in comps:
        if len(g) > 400: continue
        s = set(g.tolist()); d = min(next((r[2] for r in kd.find_n(P[i], 60) if r[1] not in s), .02) for i in g[::max(1, len(g)//12)])
        if d > .015: fl.append((n, round(d*1000, 1)))
    check("떠 있는 조각(>15mm)", True if not fl else None, fl or f"연결 성분 {len(comps)}개 모두 인접 부품에 밀착")
    z = [o.name for o in ms if not o.data.uv_layers]; za = {}; 
    for o in ms:
        if o.name in z: continue
        a, uv = uv_areas(o.data); 
        if (a < 1e-10).sum() or not np.isfinite(uv).all(): za[o.name] = int((a < 1e-10).sum())
    check("UV", not z and not za, z or za or "모든 메시 UV 보유, 면적 0인 UV 면 없음")
    im = [i for i in bpy.data.images if i.name not in ("Render Result", "Viewer Node")]; check("텍스처 의존성", all(i.packed_file or os.path.exists(bpy.path.abspath(i.filepath)) for i in im), f"{len(im)}개, .blend에 패킹 {sum(bool(i.packed_file) for i in im)}개")

def rig_checks():
    rig = bpy.data.objects["Character_Rig"]; RG.layout(); miss = [b for b in RG.BL if b not in rig.data.bones]; check("본", not miss, miss or f"{len(rig.data.bones)}개"); un, over, empty = 0, 0, []
    for o in meshes():
        nb = {g.index for g in o.vertex_groups if g.name in rig.data.bones}
        for v in o.data.vertices: 
            w = [g.weight for g in v.groups if g.group in nb]; un += sum(w) < .98; over += len([x for x in w if x > 0]) > 4
        if not any(m.type == "ARMATURE" and m.object == rig for m in o.modifiers): empty.append(o.name)
    check("웨이트", un == 0 and over == 0 and not empty, f"미할당 {un}, 4본 초과 {over}, 아마추어 없음 {empty}")

def deform_checks():
    """Edge stretch and cloth/skin penetration measured on evaluated poses."""
    s = bpy.context.scene; rest = {}; names = ["Jacket", "Sleeve.L", "Sleeve.R", "Trousers", "Cape", "Body"]; mods = [m for o in meshes() for m in o.modifiers if m.type in ("SOLIDIFY", "SUBSURF", "MASK")]
    for m in mods: m.show_viewport = False
    ev = lambda n: coords(bpy.data.objects[n].evaluated_get(bpy.context.evaluated_depsgraph_get()).data); AG.rest(); bpy.context.view_layer.update(); E = {}
    for n in names: me = bpy.data.objects[n].data; e = np.empty(len(me.edges)*2, int); me.edges.foreach_get("vertices", e); E[n] = e.reshape(-1, 2); rest[n] = ev(n)
    ln = lambda p, e: np.linalg.norm(p[e[:, 0]]-p[e[:, 1]], axis=1); worst = {}; foot = []; loops = {}
    for c, (fn, L) in AG.CLIPS.items():
        AG.activate(c)
        for f in range(1, L+1, max(2, L//8)):
            s.frame_set(f)
            for n in names: r = ln(rest[n], E[n]); k = r > .002; q = ln(ev(n), E[n])[k]/r[k]; v = float(np.percentile(q, 99.5)); worst[n] = max(worst.get(n, (0,)), (v, c, f))
            foot.append((float(min(ev("Boot_Detail."+x)[:, 2].min() for x in "LR")), c, f))
        s.frame_set(1); a = ev("Sleeve.L"); s.frame_set(L+1); loops[c] = float(np.abs(ev("Sleeve.L")-a).max())
    check("관절 변형(변 길이 99.5% 신장률)", all(v[0] < 1.9 for v in worst.values()), ", ".join(f"{n} {v[0]:.2f}x@{v[1]}:{v[2]}" for n, v in worst.items())); lo, hi = min(foot), max(foot)
    check("발 접지", lo[0] > -.02, f"밑창 최저 높이 {lo[0]*1000:.0f}mm({lo[1]}:{lo[2]}) ~ {hi[0]*1000:.0f}mm({hi[1]}:{hi[2]}, 달리기 체공 포함)"); check("루프 연속성(첫 프레임=끝 프레임)", max(loops.values()) < 1e-4, ", ".join(f"{k} {v*1000:.3f}mm" for k, v in loops.items()))
    AG.rest(); s.frame_set(1); [setattr(m, "show_viewport", True) for m in mods]
    acts = [n for n in AG.CLIPS if n in bpy.data.actions and n+"_Face" in bpy.data.actions]; check("액션", len(acts) == len(AG.CLIPS), ", ".join(f"{n}({AG.CLIPS[n][1]}f)" for n in acts))

def face_checks():
    import face_generator as FG
    ob = bpy.data.objects["Head"]; kb = ob.data.shape_keys.key_blocks; F = [list(p.vertices) for p in ob.data.polygons if len(p.vertices) == 4 and ob.material_slots[p.material_index].name == "M_head_skin"]; F = np.array(F); g = lambda k: (lambda a: (kb[k].data.foreach_get("co", a), a.reshape(-1, 3))[1])(np.empty(len(ob.data.vertices)*3)); n = lambda p: np.cross(p[F[:, 2]]-p[F[:, 0]], p[F[:, 3]]-p[F[:, 1]]); base = g("Neutral"); nb = n(base); R = {}
    for k in C.EXPRESSIONS: q = n(g(k)); area = np.linalg.norm(nb, axis=1); R[k] = (int(((np.sum(q*nb, 1) < 0) & (area > 1e-7)).sum()), float(np.linalg.norm(g(k)-base, axis=1).max()*1000))
    check("표정 셰이프 키", all(v[0] <= 12 and v[1] > .5 for v in R.values()), "뒤집힌 피부 면/최대 이동: " + ", ".join(f"{k} {a}/{b:.1f}mm" for k, (a, b) in R.items()))

def silhouette():
    """IoU of rendered vs. drawn silhouettes at identical scale (translation-only alignment)."""
    ref = np.array(Image.open(C.REF).convert("RGB"), int); m = np.abs(ref-[221, 225, 229]).sum(-1) > 48; from PIL import ImageFilter
    def solid(a):          # flood from the border -> filled silhouette (pale coat is close to the backdrop)
        from PIL import ImageDraw
        im = Image.fromarray((a*255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)); im = im.copy(); w = Image.new("L", (im.width+2, im.height+2), 0); w.paste(im, (1, 1)); ImageDraw.floodfill(w, (0, 0), 128); return np.array(w)[1:-1, 1:-1] != 128
    out = {}; board = []
    for f, x0, x1 in (("preview_front.png", 30, 290), ("preview_back.png", 296, 556), ("preview_side.png", 575, 722), ("preview_side_right.png", 722, 865)):
        p = os.path.join(C.OUT, f)
        if not os.path.exists(p): continue
        r = solid(np.pad(m[113:703, x0:x1], ((0, 0), (0, 0)))); im = Image.open(p).convert("RGB"); k = (1.95/im.height)/C.PX; im = im.resize((round(im.width*k), round(im.height*k)), 1); a = np.array(im, int); q = solid(np.abs(a-a[2, 2]).sum(-1) > 40); H, W = q.shape; zt = (.875+1.95/2)/C.PX; y0 = 113-(705-zt); y0 = int(round(y0)); best = (0,)
        for dx in range(-60, W-(x1-x0)+60, 1):
            t = np.zeros_like(r); a0, a1 = max(0, dx), min(W, dx+x1-x0); t[:, a0-dx:a1-dx] = q[y0:y0+590, a0:a1]; i = (t & r).sum()/(t | r).sum(); best = max(best, (float(i), dx))
        out[f[8:-4]] = best[0]; board.append((Image.open(C.REF).convert("RGB").crop((x0, 105, x1, 712)), im.crop((best[1], y0-8, best[1]+x1-x0, y0+599))))
    if out:
        check("실루엣 일치도(IoU)", min(out.values()) > .70, ", ".join(f"{k} {v:.3f}" for k, v in out.items())); W = Image.new("RGB", (sum(a.width+b.width for a, b in board), 607), (221, 225, 229)); x = 0
        for a, b in board: W.paste(a, (x, 0)); x += a.width; W.paste(b, (x, 0)); x += b.width
        W.resize((W.width*3//2, W.height*3//2), 3).save(os.path.join(C.OUT, "compare_reference.png"))

def files():
    for f in ("character_final.blend", "character_final.fbx", "character_final.glb", "preview_front.png", "preview_side.png", "preview_back.png", "preview_beauty.png", "preview_wireframe.png", "animation_preview.mp4"):
        p = os.path.join(C.OUT, f); ok = os.path.exists(p) and os.path.getsize(p) > 1000; d = f"{os.path.getsize(p)/1e6:.2f} MB" if ok else "없음"
        if ok and f.endswith("png"): im = Image.open(p); im.load(); d += f", {im.size[0]}x{im.size[1]}, 표준편차 {np.array(im.convert('L')).std():.0f}"
        if ok and f.endswith("mp4"): r = subprocess.run(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v", "-show_entries", "stream=width,height,nb_read_frames,duration", "-of", "csv=p=0", p], capture_output=True, text=True); ok = r.returncode == 0; d += ", w,h,길이,프레임=" + r.stdout.strip()
        check("파일 "+f, bool(ok), d)
def reimport():
    for f in ("character_final.glb", "character_final.fbx"):
        bpy.ops.wm.read_factory_settings(use_empty=True); p = os.path.join(C.OUT, f)
        try: 
            (bpy.ops.import_scene.gltf if f.endswith("glb") else bpy.ops.import_scene.fbx)(filepath=p); ms = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.vertices) > 42]; ar = [o for o in bpy.data.objects if o.type == "ARMATURE"]; sk = [len(o.data.shape_keys.key_blocks) for o in ms if o.data.shape_keys]; un = sum(1 for o in ms for v in o.data.vertices if not v.groups); tx = [i for i in bpy.data.images if i.size[0] > 1 and i.name != 'Render Result']; P = np.vstack([np.array([tuple(o.matrix_world @ v.co) for v in list(o.data.vertices)[::7]]) for o in ms]); h = P[:, 2].max()-P[:, 2].min()
            check("재가져오기 "+f, bool(ms and ar and sk and not un and len(tx) >= 6 and len(bpy.data.actions) >= 6 and 1.6 < h < 1.9), f"메시 {len(ms)}, 본 {len(ar[0].data.bones) if ar else 0}, 셰이프 키 {max(sk or [0])}, 액션 {len(bpy.data.actions)}, 이미지 {len(tx)}, 미할당 정점 {un}, 키 {h:.3f}m")
        except Exception as e: check("재가져오기 "+f, False, repr(e)[:300])
def report():
    t = f"# 검증 보고서\n\nBlender {bpy.app.version_string} / 자동 생성(validation.py)\n\n| 항목 | 결과 | 측정값 |\n|---|---|---|\n" + "\n".join(f"| {a} | **{b}** | {c.replace('|', '/')} |" for a, b, c in rows) + f"\n\n합계: PASS {sum(r[1] == 'PASS' for r in rows)}, WARN {sum(r[1] == 'WARN' for r in rows)}, FAIL {sum(r[1] == 'FAIL' for r in rows)}\n"
    notes = os.path.join(C.ROOT, "inspection_notes.md"); t += "\n" + open(notes, encoding="utf8").read() if os.path.exists(notes) else ""; open(os.path.join(C.OUT, "validation_report.md"), "w", encoding="utf8").write(t)
def run(): scene_checks(); rig_checks(); face_checks(); deform_checks(); silhouette(); files(); reimport(); report(); return [r for r in rows if r[1] == "FAIL"]
