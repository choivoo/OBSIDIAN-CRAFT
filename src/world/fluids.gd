class_name Fluids
extends RefCounted
## Cellular fluid simulation (server only). Water reaches 7 blocks, lava 3.

var world: World
var queue := {}                     # Vector3i -> due tick
var tick := 0
const MAX_PER_TICK := 120
const SIDES := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
var _busy := false

func _init(w: World) -> void:
	world = w
	w.block_changed.connect(_on_change)

func _on_change(x: int, y: int, z: int, _o: int, _n: int) -> void:
	var p := Vector3i(x, y, z)
	for d: Vector3i in [Vector3i.ZERO, Vector3i.UP, Vector3i.DOWN] + SIDES:
		var f := Reg.t_fluid[world.get_blockv(p + d)]
		if f: queue[p + d] = tick + (5 if f == 1 else 18)

func step() -> void:
	tick += 1
	if queue.is_empty(): return
	var n := 0
	for p: Vector3i in queue.keys():
		if queue[p] > tick: continue
		queue.erase(p)
		_update(p)
		n += 1
		if n >= MAX_PER_TICK: break

func _id(kind: int, level: int) -> int:
	var b := "water" if kind == 1 else "lava"
	return Reg.bid(b if level == 8 else "%s_f%d" % [b, 8 - level])

func _update(p: Vector3i) -> void:
	var id := world.get_blockv(p)
	var kind := Reg.t_fluid[id]
	if kind == 0 or not world.is_loaded(p.x, p.z): return
	var level := Reg.t_level[id]
	var low := 1 if kind == 1 else 5
	# contact reactions
	for d: Vector3i in SIDES + [Vector3i.UP, Vector3i.DOWN]:
		var o := world.get_blockv(p + d)
		if Reg.t_fluid[o] and Reg.t_fluid[o] != kind:
			var lp := p if kind == 2 else p + d
			world.set_block(lp.x, lp.y, lp.z, Reg.bid("obsidian" if Reg.t_level[world.get_blockv(lp)] == 8 else "cobble"))
			if kind == 2: return
	if level < 8:
		var want := 0
		var sources := 0
		if Reg.t_fluid[world.get_blockv(p + Vector3i.UP)] == kind: want = 7
		for d: Vector3i in SIDES:
			var o := world.get_blockv(p + d)
			if Reg.t_fluid[o] != kind: continue
			if Reg.t_level[o] == 8: sources += 1
			if Reg.t_level[o] == 8 or not _open(world.get_blockv(p + d + Vector3i.DOWN), kind): want = maxi(want, Reg.t_level[o] - 1)
		var below := world.get_blockv(p + Vector3i.DOWN)
		if kind == 1 and sources >= 2 and (Reg.t_solid[below] or Reg.t_level[below] == 8): want = 8
		if want < low: want = 0
		if want != level:
			world.set_block(p.x, p.y, p.z, 0 if want == 0 else _id(kind, want))
			if want == 0: return
			level = want
	var dn := p + Vector3i.DOWN
	if dn.y >= 0 and _open(world.get_blockv(dn), kind):
		_flow(dn, kind, 7)
		if level < 8: return
	if dn.y >= 0 and Reg.t_fluid[world.get_blockv(dn)] == kind and level < 8: return
	if level - 1 < low: return
	for d: Vector3i in SIDES:
		var o := world.get_blockv(p + d)
		if _open(o, kind) or (Reg.t_fluid[o] == kind and Reg.t_level[o] < level - 1): _flow(p + d, kind, level - 1)

## Can the fluid replace this block (air, plants, torches...)?
func _open(id: int, kind: int) -> bool:
	return Reg.t_fluid[id] == 0 and (id == 0 or Reg.t_solid[id] == 0)

func _flow(p: Vector3i, kind: int, level: int) -> void:
	if world.is_loaded(p.x, p.z): world.set_block(p.x, p.y, p.z, _id(kind, level))
