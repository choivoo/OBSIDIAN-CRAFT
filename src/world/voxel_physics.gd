class_name VoxelPhysics
## Swept AABB movement against voxels; used by players and creatures alike.

static func boxes(w: World, area: AABB) -> Array[AABB]:
	var out: Array[AABB] = []
	var a := Vector3i(area.position.floor())
	var b := Vector3i(area.end.floor())
	for z in range(a.z, b.z + 1):
		for x in range(a.x, b.x + 1):
			var loaded := w.is_loaded(x, z)
			for y in range(a.y - 1, b.y + 1):
				if not loaded:
					out.append(AABB(Vector3(x, y, z), Vector3.ONE))
					continue
				var id := w.get_block(x, y, z)
				if id == 0 or Reg.t_solid[id] == 0: continue
				if Reg.t_shape[id] == Reg.Shape.CUBE: out.append(AABB(Vector3(x, y, z), Vector3.ONE))
				else: out.append_array(w.block_boxes(id, Vector3i(x, y, z), true))
	return out

static func overlaps(w: World, pos: Vector3, half: float, height: float) -> bool:
	var bb := AABB(pos + Vector3(-half + .02, .02, -half + .02), Vector3(half * 2 - .04, height - .04, half * 2 - .04))
	for b in boxes(w, bb):
		if b.intersects(bb): return true
	return false

## Returns {pos, ground, wall, ceil}. `pos` is the feet centre.
static func move(w: World, pos: Vector3, half: float, height: float, motion: Vector3, step := 0.0, on_ground := false) -> Dictionary:
	var bb := AABB(pos - Vector3(half, 0, half), Vector3(half * 2, height, half * 2))
	var bs := boxes(w, bb.merge(AABB(bb.position + motion + Vector3(0, step, 0), bb.size)).merge(AABB(bb.position + motion, bb.size)))
	var r := _sweep(bb, bs, motion)
	var wall: bool = r[1].x != motion.x or r[1].z != motion.z
	if wall and step > 0 and on_ground:
		# try again from a raised position, then settle back down
		var up := _axis(bb, bs, 1, step)
		var hb := AABB(bb.position + Vector3(0, up, 0), bb.size)
		var r2 := _sweep(hb, bs, Vector3(motion.x, 0, motion.z))
		var down := _axis(r2[0], bs, 1, -up)
		if Vector2(r2[1].x, r2[1].z).length_squared() > Vector2(r[1].x, r[1].z).length_squared() + 1e-6:
			var fb: AABB = r2[0]
			fb.position.y += down
			return {"pos": fb.position + Vector3(half, 0, half), "ground": true, "wall": r2[1].x != motion.x or r2[1].z != motion.z, "ceil": false}
	return {"pos": r[0].position + Vector3(half, 0, half), "ground": motion.y < 0 and r[1].y > motion.y, "wall": wall, "ceil": motion.y > 0 and r[1].y < motion.y}

static func _sweep(bb: AABB, bs: Array[AABB], m: Vector3) -> Array:
	var d := Vector3.ZERO
	d.y = _axis(bb, bs, 1, m.y)
	bb.position.y += d.y
	d.x = _axis(bb, bs, 0, m.x)
	bb.position.x += d.x
	d.z = _axis(bb, bs, 2, m.z)
	bb.position.z += d.z
	return [bb, d]

static func _axis(bb: AABB, bs: Array[AABB], ax: int, m: float) -> float:
	if m == 0: return 0.0
	var u := (ax + 1) % 3
	var v := (ax + 2) % 3
	var out := m
	for b in bs:
		if b.end[u] <= bb.position[u] + 1e-5 or b.position[u] >= bb.end[u] - 1e-5: continue
		if b.end[v] <= bb.position[v] + 1e-5 or b.position[v] >= bb.end[v] - 1e-5: continue
		if m > 0:
			var g := b.position[ax] - bb.end[ax]
			if g > -1e-3 and g < out: out = maxf(0, g - 1e-4)
		else:
			var g2 := b.end[ax] - bb.position[ax]
			if g2 < 1e-3 and g2 > out: out = minf(0, g2 + 1e-4)
	return out
