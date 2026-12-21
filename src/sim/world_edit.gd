class_name WorldEdit
extends RefCounted
## Creative-mode world editing and structure library (runs on the server).

const LIMIT := 60000
const DIR := "user://structures"
var sv: GameServer

func _init(s: GameServer) -> void:
	sv = s
	DirAccess.make_dir_recursive_absolute(DIR)

func _box(p: GameServer.PState) -> Array:
	if p.sel1 == null or p.sel2 == null: return []
	var a: Vector3i = p.sel1
	var b: Vector3i = p.sel2
	return [Vector3i(mini(a.x, b.x), mini(a.y, b.y), mini(a.z, b.z)), Vector3i(maxi(a.x, b.x), maxi(a.y, b.y), maxi(a.z, b.z))]

func run(p: GameServer.PState, op: String, arg: String) -> void:
	if p.mode != "creative": return sv.say(p, "크리에이티브 모드에서만 사용할 수 있습니다.")
	match op:
		"pos1", "pos2":
			var v := Vector3i(p.pos.floor()) + Vector3i(0, -1, 0)
			if op == "pos1": p.sel1 = v
			else: p.sel2 = v
			sv.to(p, ["sel", p.sel1, p.sel2])
			return
		"undo":
			if p.undo.is_empty(): return sv.say(p, "되돌릴 작업이 없습니다.")
			var cells: Array = p.undo.pop_back()
			_apply(cells)
			return sv.say(p, "%d개 블록을 되돌렸습니다." % cells.size())
		"paste":
			if p.clip.is_empty(): return sv.say(p, "먼저 구조물을 복사하거나 선택하세요.")
			return _paste(p, p.clip)
		"load":
			var s := load_structure(arg)
			if s.is_empty(): return sv.say(p, "구조물을 찾을 수 없습니다: " + arg)
			p.clip = s
			return sv.say(p, "구조물 '%s' 선택됨. 붙여넣기로 배치하세요." % arg)
		"rotate":
			if not p.clip.is_empty(): p.clip = rotate(p.clip)
			return sv.say(p, "구조물을 90도 회전했습니다.")
		"list": return sv.to(p, ["structs", names()])
	var bx := _box(p)
	if bx.is_empty(): return sv.say(p, "건축 지팡이로 두 지점을 먼저 선택하세요 (부수기=지점1, 놓기=지점2).")
	var a: Vector3i = bx[0]
	var b: Vector3i = bx[1]
	var size := b - a + Vector3i.ONE
	if size.x * size.y * size.z > LIMIT: return sv.say(p, "영역이 너무 큽니다 (최대 %d 블록)." % LIMIT)
	match op:
		"copy", "save":
			var cells := []
			for y in size.y:
				for z in size.z:
					for x in size.x: cells.append([x, y, z, Reg.bname(sv.world.get_block(a.x + x, a.y + y, a.z + z))])
			var s := {"size": [size.x, size.y, size.z], "cells": cells}
			p.clip = s
			if op == "save":
				var n := arg.validate_filename().left(32)
				if n == "": return sv.say(p, "구조물 이름을 입력하세요.")
				var f := FileAccess.open(DIR.path_join(n + ".ocs"), FileAccess.WRITE)
				f.store_string(JSON.stringify(encode(s)))
				f.close()
				sv.to(p, ["structs", names()])
				return sv.say(p, "구조물 '%s' 저장 완료." % n)
			sv.say(p, "%d개 블록을 복사했습니다." % cells.size())
		"fill", "replace", "walls":
			var parts := arg.split(" ", false)
			var id := Reg.bid(parts[-1]) if parts.size() > 0 else 0
			if parts.size() > 0 and id == 0 and parts[-1] != "air": return sv.say(p, "알 수 없는 블록: " + parts[-1])
			var only := Reg.bid(parts[0]) if op == "replace" and parts.size() > 1 else -1
			var cells := []
			for y in range(a.y, b.y + 1):
				for z in range(a.z, b.z + 1):
					for x in range(a.x, b.x + 1):
						if op == "walls" and x != a.x and x != b.x and z != a.z and z != b.z: continue
						var cur := sv.world.get_block(x, y, z)
						if op == "replace" and (cur == 0 if only < 0 else cur != only): continue
						if cur != id: cells.append([Vector3i(x, y, z), id])
			_commit(p, cells)

func _paste(p: GameServer.PState, s: Dictionary) -> void:
	var o := Vector3i(p.pos.floor()) - Vector3i(int(s.size[0]) / 2, 0, int(s.size[2]) / 2) + Vector3i((Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * (maxi(s.size[0], s.size[2]) / 2.0 + 2)).round())
	var cells := []
	for c: Array in s.cells: cells.append([o + Vector3i(c[0], c[1], c[2]), Reg.bid(c[3])])
	_commit(p, cells)

func _commit(p: GameServer.PState, cells: Array) -> void:
	var old := []
	for c: Array in cells:
		if sv.world.is_loaded(c[0].x, c[0].z): old.append([c[0], sv.world.get_blockv(c[0])])
	p.undo.append(old)
	if p.undo.size() > 8: p.undo.pop_front()
	_apply(cells)
	sv.say(p, "%d개 블록을 변경했습니다." % cells.size())

func _apply(cells: Array) -> void:
	sv.world.set_bulk(cells)
	sv.broadcast_bulk(cells)

static func rotate(s: Dictionary) -> Dictionary:
	var out := {"size": [s.size[2], s.size[1], s.size[0]], "cells": []}
	for c: Array in s.cells:
		var n: String = c[3]
		if n.begins_with("door_x"): n = "door_z" + n.substr(6)
		elif n.begins_with("door_z"): n = "door_x" + n.substr(6)
		out.cells.append([int(s.size[2]) - 1 - int(c[2]), c[1], c[0], n])
	return out

## Compact file form: palette + run-length encoded indices in y,z,x order.
static func encode(s: Dictionary) -> Dictionary:
	var pal := []
	var rle := []
	for c: Array in s.cells:
		var i := pal.find(c[3])
		if i < 0: i = pal.size(); pal.append(c[3])
		if rle.size() > 0 and rle[-1][0] == i: rle[-1][1] += 1
		else: rle.append([i, 1])
	return {"format": 1, "size": s.size, "palette": pal, "data": rle}
static func decode(d: Variant) -> Dictionary:
	if not d is Dictionary or not d.has_all(["size", "palette", "data"]) or not d.size is Array or d.size.size() != 3: return {}
	var sx := int(d.size[0])
	var sy := int(d.size[1])
	var sz := int(d.size[2])
	if sx < 1 or sy < 1 or sz < 1 or sx * sy * sz > LIMIT: return {}
	var cells := []
	var k := 0
	for r: Array in d.data:
		for n in int(r[1]):
			if k >= sx * sy * sz or int(r[0]) >= d.palette.size(): return {}
			cells.append([k % sx, k / (sx * sz), k / sx % sz, str(d.palette[int(r[0])])])
			k += 1
	return {"size": [sx, sy, sz], "cells": cells}

const BUILTIN := ["참나무", "자작나무", "소나무", "오두막", "감시탑", "흑요석 아치"]
static func names() -> Array:
	var out: Array = BUILTIN.duplicate()
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".ocs"): out.append(f.trim_suffix(".ocs"))
	return out
static func load_structure(n: String) -> Dictionary:
	if BUILTIN.has(n): return _builtin(n)
	var path := DIR.path_join(n.validate_filename() + ".ocs")
	if not FileAccess.file_exists(path): return {}
	return decode(JSON.parse_string(FileAccess.get_file_as_string(path)))

static func _builtin(n: String) -> Dictionary:
	var m := {}
	match n:
		"참나무", "자작나무", "소나무":
			for t: Array in WorldGenerator.tree_blocks({"참나무": "oak", "자작나무": "birch", "소나무": "pine"}[n], 12345678): m[Vector3i(t[0], t[1], t[2])] = t[3]
		"오두막":
			for x in 7:
				for z in 7:
					for y in 5:
						var e := x == 0 or z == 0 or x == 6 or z == 6
						var cor := (x == 0 or x == 6) and (z == 0 or z == 6)
						m[Vector3i(x, y, z)] = "cobble" if y == 0 else ("oak_log" if cor else ("glass" if e and y == 2 and (x == 3 or z == 3) else ("oak_planks" if e else "air")))
					for lay in 4:
						if mini(mini(x, 6 - x), mini(z, 6 - z)) == lay: m[Vector3i(x, 5 + lay, z)] = "pine_planks"
			m[Vector3i(3, 1, 0)] = "door_x"; m[Vector3i(3, 2, 0)] = "door_x"; m[Vector3i(1, 1, 5)] = "bed"; m[Vector3i(5, 1, 5)] = "chest"; m[Vector3i(1, 3, 1)] = "lantern"
		"감시탑":
			for y in 14:
				for x in 7:
					for z in 7:
						var r := Vector2(x - 3, z - 3).length()
						if r < 3.4 and y < 12: m[Vector3i(x, y, z)] = "stone_bricks" if r > 2.4 or y == 0 or y == 11 else "air"
						elif r < 3.4 and r > 2.4 and y == 12 and (x + z) % 2 == 0: m[Vector3i(x, y, z)] = "stone_bricks"
			for y in range(1, 12): m[Vector3i(3, y, 5)] = "vine_ladder"
			m[Vector3i(3, 1, 0)] = "door_x"; m[Vector3i(3, 2, 0)] = "door_x"; m[Vector3i(3, 12, 3)] = "lantern"
		"흑요석 아치":
			for x in 9:
				for y in 8:
					if x < 2 or x > 6 or y > 5: m[Vector3i(x, y, 0)] = "obsidian_bricks" if (x + y) % 3 else "obsidian"
			m[Vector3i(4, 5, 0)] = "lantern"
	var a := Vector3i(99, 99, 99)
	var b := -a
	for k: Vector3i in m:
		a = Vector3i(mini(a.x, k.x), mini(a.y, k.y), mini(a.z, k.z))
		b = Vector3i(maxi(b.x, k.x), maxi(b.y, k.y), maxi(b.z, k.z))
	var cells := []
	for k: Vector3i in m: cells.append([k.x - a.x, k.y - a.y, k.z - a.z, m[k]])
	return {"size": [b.x - a.x + 1, b.y - a.y + 1, b.z - a.z + 1], "cells": cells}
