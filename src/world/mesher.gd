class_name Mesher
## Builds render arrays for one 16x32x16 section from a padded neighbourhood.
## Hidden faces are removed, equal faces are merged into strips (1-D greedy),
## and vertices carry light: COLOR = (sky, block light, shade*AO, tint index / 255).

const W := 18
const PH := Chunk.SEC_H + 2
const LAYER_SZ := W * W
# faces: +x -x +y -y +z -z
const DELTA := [1, -1, LAYER_SZ, -LAYER_SZ, W, -W]
const SHADE := [0.80, 0.80, 1.0, 0.55, 0.68, 0.68]
# corner positions per face, ordered counter-clockwise as seen from outside starting at uv (0,1)
const CORNERS := [
	[Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1)],
	[Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1)],
	[Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0)]]
# index deltas (u axis, v axis) inside the face plane; u grows from corner 0 to 1, v from 0 to 3
const DU := [-W, W, 1, 1, 1, -1]
const DV := [LAYER_SZ, LAYER_SZ, -W, W, LAYER_SZ, LAYER_SZ]

class Out:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		return a

## bl/li: 9 neighbour arrays, index (dz+1)*3+(dx+1). Returns [opaque, cutout, translucent] array sets ([] if empty).
static func build(bl: Array, li: Array, biomes: PackedByteArray, sec: int, max_y: int, smooth: bool) -> Array:
	var reg_shape := Reg.t_shape
	var reg_opaque := Reg.t_opaque
	var reg_layer := Reg.t_layer
	var reg_tex := Reg.t_tex
	var reg_level := Reg.t_level
	var reg_fluid := Reg.t_fluid
	var reg_flag := Reg.t_flag
	var reg_tint := Reg.t_tint
	var reg_ctm := Reg.t_ctm
	var y0 := sec * Chunk.SEC_H
	if y0 > max_y: return [[], [], []]
	var pb := PackedInt32Array()
	var pl := PackedByteArray()
	pb.resize(LAYER_SZ * PH)
	pl.resize(LAYER_SZ * PH)
	pl.fill(0xF0)
	# --- copy padded volume
	for dz in 3:
		for dx in 3:
			var sb: PackedInt32Array = bl[dz * 3 + dx]
			var sl: PackedByteArray = li[dz * 3 + dx]
			if sb.is_empty(): continue
			var xa := 15 if dx == 0 else 0
			var xb := 0 if dx == 2 else 15
			var za := 15 if dz == 0 else 0
			var zb := 0 if dz == 2 else 15
			var ox := (dx - 1) * 16 + 1
			var oz := (dz - 1) * 16 + 1
			for py in PH:
				var y := y0 + py - 1
				if y > max_y + 1 and y < Chunk.H and dx == 1 and dz == 1: continue
				if y < 0: continue
				if y >= Chunk.H: continue
				for z in range(za, zb + 1):
					var s := (y << 8) | (z << 4)
					var d := py * LAYER_SZ + (z + oz) * W + ox
					for x in range(xa, xb + 1):
						pb[d + x] = sb[s | x]
						pl[d + x] = sl[s | x]
	var outs: Array[Out] = [Out.new(), Out.new(), Out.new()]
	var run_i := PackedInt32Array([-9, -9, -9, -9, -9, -9])      # last mergeable cell per face
	var run_key := PackedInt64Array([0, 0, 0, 0, 0, 0])
	var run_v := PackedInt32Array([0, 0, 0, 0, 0, 0])            # first vertex index of that quad
	var top := mini(Chunk.SEC_H, max_y - y0 + 1)
	var lit := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	for y in top:
		for z in 16:
			var idx := (y + 1) * LAYER_SZ + (z + 1) * W + 1
			for x in 16:
				var id := pb[idx]
				if id == 0:
					idx += 1
					continue
				var shape := reg_shape[id]
				var tint := 1.0
				if reg_tint[id] > 0 and not biomes.is_empty(): tint = (biomes[(z << 4) | x] * 3 + reg_tint[id] - 1) / 255.0
				if shape == 1:
					var self_layer := reg_layer[id]
					var out := outs[self_layer]
					var glow := reg_flag[id]
					for f in 6:
						if y0 == 0 and f == 3 and y == 0: continue
						var ni: int = idx + DELTA[f]
						var nid := pb[ni]
						if reg_opaque[nid] == 1 or (nid == id and self_layer == 2): continue
						var tex := reg_tex[id * 6 + f]
						# smooth light + ambient occlusion from the 8 cells around the face
						var du: int = DU[f]
						var dv: int = DV[f]
						if reg_ctm[id] == 1:
							tex += (1 if pb[idx - du] == id else 0) | (2 if pb[idx + du] == id else 0) | (4 if pb[idx - dv] == id else 0) | (8 if pb[idx + dv] == id else 0)
						var l0 := pl[ni]
						var key: int
						var uniform := true
						var shade: float = SHADE[f]
						if smooth:
							var a := ni - du
							var b := ni + du
							var c := ni - dv
							var d := ni + dv
							var oa := reg_opaque[pb[a]]
							var ob := reg_opaque[pb[b]]
							var oc := reg_opaque[pb[c]]
							var od := reg_opaque[pb[d]]
							var o0 := reg_opaque[pb[a - dv]]
							var o1 := reg_opaque[pb[b - dv]]
							var o2 := reg_opaque[pb[b + dv]]
							var o3 := reg_opaque[pb[a + dv]]
							var la := l0 if oa else pl[a]
							var lb := l0 if ob else pl[b]
							var lc := l0 if oc else pl[c]
							var ld := l0 if od else pl[d]
							var e0 := l0 if (oa and oc) or o0 else pl[a - dv]
							var e1 := l0 if (ob and oc) or o1 else pl[b - dv]
							var e2 := l0 if (ob and od) or o2 else pl[b + dv]
							var e3 := l0 if (oa and od) or o3 else pl[a + dv]
							if oa + ob + oc + od + o0 + o1 + o2 + o3 == 0 and la == l0 and lb == l0 and lc == l0 and ld == l0 and e0 == l0 and e1 == l0 and e2 == l0 and e3 == l0:
								pass
							else:
								uniform = false
								var s0 := l0 >> 4
								var g0 := l0 & 15
								lit[0] = (s0 + (la >> 4) + (lc >> 4) + (e0 >> 4)) / 60.0
								lit[1] = (g0 + (la & 15) + (lc & 15) + (e0 & 15)) / 60.0
								lit[2] = (s0 + (lb >> 4) + (lc >> 4) + (e1 >> 4)) / 60.0
								lit[3] = (g0 + (lb & 15) + (lc & 15) + (e1 & 15)) / 60.0
								lit[4] = (s0 + (lb >> 4) + (ld >> 4) + (e2 >> 4)) / 60.0
								lit[5] = (g0 + (lb & 15) + (ld & 15) + (e2 & 15)) / 60.0
								lit[6] = (s0 + (la >> 4) + (ld >> 4) + (e3 >> 4)) / 60.0
								lit[7] = (g0 + (la & 15) + (ld & 15) + (e3 & 15)) / 60.0
								var a0 := 3 if oa and oc else oa + oc + o0
								var a1 := 3 if ob and oc else ob + oc + o1
								var a2 := 3 if ob and od else ob + od + o2
								var a3 := 3 if oa and od else oa + od + o3
								var base := out.v.size()
								var org := Vector3(x, y + y0, z)
								var cs: Array = CORNERS[f]
								out.v.append(org + cs[0]); out.v.append(org + cs[1]); out.v.append(org + cs[2]); out.v.append(org + cs[3])
								out.uv.append(Vector2(0, 1)); out.uv.append(Vector2(1, 1)); out.uv.append(Vector2(1, 0)); out.uv.append(Vector2(0, 0))
								var t2 := Vector2(tex, glow)
								out.uv2.append(t2); out.uv2.append(t2); out.uv2.append(t2); out.uv2.append(t2)
								out.c.append(Color(lit[0], lit[1], shade * (1.0 - a0 * 0.17), tint))
								out.c.append(Color(lit[2], lit[3], shade * (1.0 - a1 * 0.17), tint))
								out.c.append(Color(lit[4], lit[5], shade * (1.0 - a2 * 0.17), tint))
								out.c.append(Color(lit[6], lit[7], shade * (1.0 - a3 * 0.17), tint))
								if a0 + a2 > a1 + a3: out.i.append_array(PackedInt32Array([base + 1, base + 3, base + 2, base + 1, base, base + 3]))
								else: out.i.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
						if uniform:
							key = (id << 16) | (int(tint * 255.0) << 8) | l0
							if f >= 2 and reg_ctm[id] == 0 and run_i[f] == idx - 1 and run_key[f] == key and x > 0:
								# extend the previous quad by one block along +x
								var rv := run_v[f]
								var far0 := rv + (0 if f == 5 else 1)
								var far1 := rv + (3 if f == 5 else 2)
								var p := out.v[far0]; p.x += 1.0; out.v[far0] = p
								p = out.v[far1]; p.x += 1.0; out.v[far1] = p
								for q in ([rv + 1, rv + 2]):
									var u := out.uv[q]; u.x += 1.0; out.uv[q] = u
								run_i[f] = idx
								continue
							var base2 := out.v.size()
							var org2 := Vector3(x, y + y0, z)
							var cs2: Array = CORNERS[f]
							out.v.append(org2 + cs2[0]); out.v.append(org2 + cs2[1]); out.v.append(org2 + cs2[2]); out.v.append(org2 + cs2[3])
							out.uv.append(Vector2(0, 1)); out.uv.append(Vector2(1, 1)); out.uv.append(Vector2(1, 0)); out.uv.append(Vector2(0, 0))
							var t3 := Vector2(tex, glow)
							out.uv2.append(t3); out.uv2.append(t3); out.uv2.append(t3); out.uv2.append(t3)
							var col := Color((l0 >> 4) / 15.0, (l0 & 15) / 15.0, shade, tint)
							out.c.append(col); out.c.append(col); out.c.append(col); out.c.append(col)
							out.i.append_array(PackedInt32Array([base2, base2 + 2, base2 + 1, base2, base2 + 3, base2 + 2]))
							run_i[f] = idx
							run_key[f] = key
							run_v[f] = base2
				elif shape == 2:
					_cross(outs[1], x, y + y0, z, reg_tex[id * 6], pl[idx], reg_flag[id], tint)
				elif shape == 3:
					_box(outs[reg_layer[id]], x, y + y0, z, id, idx, pb, pl, reg_tex, reg_opaque, reg_flag[id], tint)
				elif shape == 4:
					_fluid(outs[reg_layer[id]], x, y + y0, z, id, idx, pb, pl, reg_tex, reg_opaque, reg_level, reg_fluid, reg_flag[id], tint)
				idx += 1
	var res := []
	for o in outs: res.append(o.arrays() if o.i.size() > 0 else [])
	return res

static func _quad(o: Out, p: Array, uvs: Array, tex: float, flag: float, col: Color) -> void:
	var b := o.v.size()
	for k in 4:
		o.v.append(p[k])
		o.uv.append(uvs[k])
		o.uv2.append(Vector2(tex, flag))
		o.c.append(col)
	o.i.append_array(PackedInt32Array([b, b + 2, b + 1, b, b + 3, b + 2]))

const UVS := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]

static func _cross(o: Out, x: int, y: int, z: int, tex: int, l: int, glow: float, tint: float) -> void:
	var h := (x * 7 + z * 13 + y * 5) & 3                      # small deterministic offset so rows look natural
	var org := Vector3(x + (h & 1) * .08 - .04, y, z + (h >> 1) * .08 - .04)
	var col := Color((l >> 4) / 15.0, (l & 15) / 15.0, 0.95, tint)
	_quad(o, [org + Vector3(.1, 0, .1), org + Vector3(.9, 0, .9), org + Vector3(.9, 1, .9), org + Vector3(.1, 1, .1)], UVS, tex, glow, col)
	_quad(o, [org + Vector3(.1, 0, .9), org + Vector3(.9, 0, .1), org + Vector3(.9, 1, .1), org + Vector3(.1, 1, .9)], UVS, tex, glow, col)

static func _box(o: Out, x: int, y: int, z: int, id: int, idx: int, pb: PackedInt32Array, pl: PackedByteArray, rt: PackedInt32Array, ro: PackedByteArray, glow: float, tint: float) -> void:
	var l := pl[idx]
	var ls := (l >> 4) / 15.0
	var lb := (l & 15) / 15.0
	var base := Vector3(x, y, z)
	var m: PackedFloat32Array
	var c := Reg.t_conn[id]
	if c > 0:
		m = PackedFloat32Array()
		for g in 5:
			if g > 0 and not Reg.joins(c, pb[idx + [1, -1, W, -W][g - 1]]): continue
			for q: Array in Shapes.CONN[c][g]: m.append_array([q[0], q[1], q[2], q[3], q[4], q[5], 0, 0, 0])
	else: m = Reg.models[id]
	for k in range(0, m.size(), 9):
		var a := Vector3(m[k], m[k + 1], m[k + 2])
		var s := Vector3(m[k + 3], m[k + 4], m[k + 5]) - a
		var org := base + a
		var qa := a - Vector3(m[k + 6], m[k + 7], m[k + 8])
		for f in 6:
			var flush: bool
			match f:
				0: flush = a.x + s.x > .99
				1: flush = a.x < .01
				2: flush = a.y + s.y > .99
				3: flush = a.y < .01
				4: flush = a.z + s.z > .99
				_: flush = a.z < .01
			if flush and ro[pb[idx + DELTA[f]]] == 1: continue
			var p := []
			var uv := []
			for v in 4:
				var cn: Vector3 = CORNERS[f][v]
				p.append(org + cn * s)
				var q := qa + cn * s
				match f:
					0: uv.append(Vector2(1.0 - q.z, 1.0 - q.y))
					1: uv.append(Vector2(q.z, 1.0 - q.y))
					2, 3: uv.append(Vector2(q.x, q.z))
					4: uv.append(Vector2(q.x, 1.0 - q.y))
					_: uv.append(Vector2(1.0 - q.x, 1.0 - q.y))
			_quad(o, p, uv, rt[id * 6 + f], glow, Color(ls, lb, SHADE[f], tint))

static func _fluid(o: Out, x: int, y: int, z: int, id: int, idx: int, pb: PackedInt32Array, pl: PackedByteArray, rt: PackedInt32Array, ro: PackedByteArray, rlv: PackedByteArray, rf: PackedByteArray, flag: float, tint: float) -> void:
	var kind := rf[id]
	var full := rf[pb[idx + LAYER_SZ]] == kind
	var h := 1.0 if full else rlv[id] / 9.0
	var org := Vector3(x, y, z)
	for f in 6:
		var nid := pb[idx + DELTA[f]]
		var nh := 0.0
		if rf[nid] == kind:
			if f == 2 or f == 3: continue
			nh = 1.0 if rf[pb[idx + DELTA[f] + LAYER_SZ]] == kind else rlv[nid] / 9.0
			if nh >= h - 0.01: continue
		elif ro[nid] == 1 and (f != 2 or full): continue
		var l := pl[idx + DELTA[f]] if ro[nid] == 0 else pl[idx]
		var p := []
		for k in 4:
			var c: Vector3 = CORNERS[f][k]
			p.append(org + Vector3(c.x, h if c.y > 0 else nh, c.z))
		_quad(o, p, UVS, rt[id * 6 + f], flag, Color((l >> 4) / 15.0, (l & 15) / 15.0, SHADE[f], tint))
