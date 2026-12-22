class_name World
extends Node
## Voxel data + streaming pipeline (generate/load -> self light -> merged light).
## Knows nothing about rendering, players or networking. The same class backs the
## authoritative world and the replica kept by remote clients.

signal block_changed(x: int, y: int, z: int, old: int, id: int)
signal chunk_loaded(key: Vector2i, spawns: Array)
signal chunk_unloaded(key: Vector2i)

var chunks := {}                       # Vector2i -> Chunk
var gen: RefCounted                    # null on remote replicas
var store: WorldStore                  # null on remote replicas
var tickets: Array = []                # [Vector2i centre, radius] areas kept alive
var dirty_chunks := {}                 # Vector2i -> true, consumed by the renderer
var use_threads := OS.has_feature("threads") or not OS.has_feature("web")
var budget_us := 9000                  # per-frame time slice when running single threaded
var stats := {"gen": 0, "gen_us": 0, "light": 0, "light_us": 0}

var _results: Array = []
var _mutex := Mutex.new()
var _tasks := {}                       # task id -> true
var _inflight := 0
var _max_inflight := clampi(OS.get_processor_count() - 1, 2, 6)
var _wanted: Array[Vector2i] = []
var _wanted_sig := 0
var _pending := {}                     # keys currently generating
var _scan := 0.0
var _closing := false

func chunk_at(x: int, z: int) -> Chunk: return chunks.get(Vector2i(x >> 4, z >> 4))
func is_loaded(x: int, z: int) -> bool:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return c != null and not c.blocks.is_empty()
func is_lit(x: int, z: int) -> bool:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return c != null and c.state == Chunk.LIT

func get_block(x: int, y: int, z: int) -> int:
	if y < 0 or y >= Chunk.H: return 0
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.blocks.is_empty(): return 0
	return c.blocks[(y << 8) | ((z & 15) << 4) | (x & 15)]
func biome_at(x: int, z: int) -> int:
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	return c.biomes[((z & 15) << 4) | (x & 15)] if c != null and not c.biomes.is_empty() else 0
func get_blockv(p: Vector3i) -> int: return get_block(p.x, p.y, p.z)
func get_light(x: int, y: int, z: int) -> int:
	if y >= Chunk.H: return 0xF0
	if y < 0: return 0
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null or c.light.is_empty(): return 0xF0
	return c.light[(y << 8) | ((z & 15) << 4) | (x & 15)]
func top_y(x: int, z: int) -> int:
	var c := chunk_at(x, z)
	if c == null or c.blocks.is_empty(): return 0
	var i := (c.max_y << 8) | ((z & 15) << 4) | (x & 15)
	while i >= 0 and Reg.t_shape[c.blocks[i]] in [0, 2]: i -= 256
	return i >> 8 if i >= 0 else 0

# ------------------------------------------------------------------ streaming
func _process(dt: float) -> void: pump(dt)

func pump(dt: float) -> void:
	if _closing: return
	var t0 := Time.get_ticks_usec()
	_drain()
	_scan -= dt
	var sig := tickets.hash()
	if sig != _wanted_sig or _scan <= 0:
		_wanted_sig = sig
		_scan = 0.4
		_plan()
	while _inflight < _max_inflight if use_threads else Time.get_ticks_usec() - t0 < budget_us:
		if not _launch_next(): break
		if not use_threads: _drain()

func _plan() -> void:
	var seen := {}
	for t: Array in tickets:
		var r: int = t[1] + 1
		var c: Vector2i = t[0]
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var d := dx * dx + dz * dz
				if d > (r + 0.5) * (r + 0.5) + 1: continue
				var k := c + Vector2i(dx, dz)
				if not seen.has(k) or seen[k] > d: seen[k] = d
	_wanted.assign(seen.keys())
	_wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return seen[a] < seen[b])
	for k: Vector2i in chunks.keys():
		if seen.has(k): continue
		var keep := false
		for t: Array in tickets:
			var c: Vector2i = t[0]
			if maxi(absi(k.x - c.x), absi(k.y - c.y)) <= t[1] + 3: keep = true
		if not keep and not chunks[k].busy: _unload(k)

func _unload(k: Vector2i) -> void:
	var c: Chunk = chunks[k]
	if store and c.modified: store.put_chunk(k, c.blocks)
	chunks.erase(k)
	dirty_chunks.erase(k)
	chunk_unloaded.emit(k)

func _launch_next() -> bool:
	for k in _wanted:
		var c: Chunk = chunks.get(k)
		if c == null:
			if gen == null or _pending.has(k): continue
			_pending[k] = true
			var saved := store.get_chunk(k) if store else PackedByteArray()
			_run(_job_generate.bind(k, saved))
			return true
		if c.busy or c.state == Chunk.LIT: continue
		if c.state == Chunk.GENERATING:
			c.busy = true
			_run(_job_self_light.bind(k, c.rev, c.blocks.duplicate(), c.max_y))
			return true
		# READY: needs all four neighbours to have self light
		var nb := []
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Chunk = chunks.get(k + d)
			if n == null or n.state == Chunk.GENERATING: break
			nb.append(n.light.duplicate())
		if nb.size() < 4: continue
		c.busy = true
		_run(_job_merge.bind(k, c.rev, c.blocks.duplicate(), c.light.duplicate(), c.max_y, nb))
		return true
	return false

func _run(job: Callable) -> void:
	_inflight += 1
	if use_threads: _tasks[WorkerThreadPool.add_task(job)] = true
	else: job.call()

func _push(r: Array) -> void:
	_mutex.lock()
	_results.append(r)
	_mutex.unlock()

func _job_generate(k: Vector2i, saved: PackedByteArray) -> void:
	var t := Time.get_ticks_usec()
	var blocks: PackedInt32Array
	var spawns := []
	var bio: PackedByteArray
	var maxy := Chunk.H - 1
	var mod := false
	if not saved.is_empty(): blocks = WorldStore.unpack_blocks(saved)
	if blocks.size() == Chunk.SIZE:
		mod = true
		bio = gen.biome_map(k.x, k.y)
		maxy = highest(blocks)
	else:
		var g: Dictionary = gen.generate(k.x, k.y)
		blocks = g.blocks
		maxy = g.max_y
		spawns = g.spawns
		bio = g.biomes
	var light := Lighting.compute(blocks, maxy, Reg.t_opacity, Reg.t_light)
	var special := PackedInt32Array()
	var ts := Reg.t_special
	for i in (maxy + 1) * 256:
		var id := blocks[i]
		if id and ts[id]: special.append(i)
	_push(["gen", k, 0, blocks, light, maxy, spawns, mod, Time.get_ticks_usec() - t, bio, special])

func _job_self_light(k: Vector2i, rev: int, blocks: PackedInt32Array, maxy: int) -> void:
	_push(["self", k, rev, Lighting.compute(blocks, maxy, Reg.t_opacity, Reg.t_light)])

func _job_merge(k: Vector2i, rev: int, blocks: PackedInt32Array, light: PackedByteArray, maxy: int, nb: Array) -> void:
	var t := Time.get_ticks_usec()
	Lighting.merge(blocks, light, maxy, nb, Reg.t_opacity)
	_push(["merge", k, rev, light, Time.get_ticks_usec() - t])

static func highest(b: PackedInt32Array) -> int:
	for i in range(b.size() - 1, -1, -1):
		if b[i] != 0: return i >> 8
	return 0

func _drain() -> void:
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)
	_mutex.lock()
	var rs := _results
	_results = []
	_mutex.unlock()
	for r: Array in rs:
		_inflight -= 1
		var k: Vector2i = r[1]
		if r[0] == "gen":
			_pending.erase(k)
			var c := Chunk.new()
			c.cx = k.x
			c.cz = k.y
			c.blocks = r[3]
			c.light = r[4]
			c.max_y = r[5]
			c.modified = r[7]
			c.biomes = r[9]
			c.special = r[10]
			c.state = Chunk.READY
			chunks[k] = c
			stats.gen += 1
			stats.gen_us += r[8]
			chunk_loaded.emit(k, r[6])
			continue
		var c: Chunk = chunks.get(k)
		if c == null: continue
		c.busy = false
		if c.rev != r[2]: continue                     # edited while the job ran: redo
		c.light = r[3]
		if r[0] == "self": c.state = Chunk.READY
		else:
			c.state = Chunk.LIT
			stats.light += 1
			stats.light_us += r[4]
			for dz in range(-1, 2):
				for dx in range(-1, 2): _dirty_all(k + Vector2i(dx, dz))

func _dirty_all(k: Vector2i) -> void:
	var c: Chunk = chunks.get(k)
	if c:
		c.dirty = (1 << Chunk.SECS) - 1
		dirty_chunks[k] = true

## Installs a chunk received from the server.
func insert_remote(k: Vector2i, blocks: PackedInt32Array, biomes := PackedByteArray()) -> void:
	var c := Chunk.new()
	c.cx = k.x
	c.cz = k.y
	c.blocks = blocks
	c.biomes = biomes if biomes.size() == 256 else PackedByteArray()
	c.max_y = highest(blocks)
	c.state = Chunk.GENERATING
	chunks[k] = c

## Also covers quitting: script data is freed right after the tree, workers must be done by then.
func _exit_tree() -> void: close()
func close() -> void:
	_closing = true
	for id: int in _tasks: WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()

func area_ready(center: Vector3, r: int) -> bool:
	var c := Vector2i(floori(center.x) >> 4, floori(center.z) >> 4)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var ch: Chunk = chunks.get(c + Vector2i(dx, dz))
			if ch == null or ch.state != Chunk.LIT: return false
	return true

func save_modified() -> void:
	for k: Vector2i in chunks:
		var c: Chunk = chunks[k]
		if c.modified and c.dirty_save:
			store.put_chunk(k, c.blocks)
			c.dirty_save = false

# ------------------------------------------------------------------ editing
func set_block(x: int, y: int, z: int, id: int) -> bool:
	if y < 0 or y >= Chunk.H: return false
	var c := chunk_at(x, z)
	if c == null or c.blocks.is_empty(): return false
	var i := (y << 8) | ((z & 15) << 4) | (x & 15)
	var old := c.blocks[i]
	if old == id: return true
	c.blocks[i] = id
	c.rev += 1
	c.modified = true
	c.dirty_save = true
	if id != 0 and y > c.max_y: c.max_y = y
	if c.state != Chunk.LIT:
		c.state = Chunk.GENERATING
	elif Reg.t_opacity[old] != Reg.t_opacity[id] or Reg.t_light[old] != Reg.t_light[id]:
		_relight(x, y, z, id)
	mark_dirty(x, y, z)
	block_changed.emit(x, y, z, old, id)
	return true

## Large edits skip incremental lighting and re-run the chunk pipeline instead.
func set_bulk(cells: Array) -> void:            # [Vector3i, id]
	var touched := {}
	for e: Array in cells:
		var p: Vector3i = e[0]
		var c := chunk_at(p.x, p.z)
		if c == null or c.blocks.is_empty() or p.y < 0 or p.y >= Chunk.H: continue
		c.blocks[(p.y << 8) | ((p.z & 15) << 4) | (p.x & 15)] = e[1]
		c.max_y = maxi(c.max_y, p.y)
		c.modified = true
		c.dirty_save = true
		touched[Vector2i(p.x >> 4, p.z >> 4)] = true
	var all := {}
	for k: Vector2i in touched:
		for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]: all[k + d] = true
	for k: Vector2i in all:
		var c: Chunk = chunks.get(k)
		if c:
			c.rev += 1
			c.state = Chunk.GENERATING

func mark_dirty(x: int, y: int, z: int) -> void:
	var lx := x & 15
	var lz := z & 15
	var m := 1 << (y >> 5)
	var ly := y & 31
	if ly == 0 and y > 0: m |= 1 << ((y >> 5) - 1)
	elif ly == 31 and y < Chunk.H - 1: m |= 1 << ((y >> 5) + 1)
	var k := Vector2i(x >> 4, z >> 4)
	_mark(k, m)
	var dx := -1 if lx == 0 else (1 if lx == 15 else 0)
	var dz := -1 if lz == 0 else (1 if lz == 15 else 0)
	if dx != 0: _mark(k + Vector2i(dx, 0), m)
	if dz != 0: _mark(k + Vector2i(0, dz), m)
	if dx != 0 and dz != 0: _mark(k + Vector2i(dx, dz), m)
func _mark(k: Vector2i, m: int) -> void:
	var c: Chunk = chunks.get(k)
	if c:
		c.dirty |= m
		dirty_chunks[k] = true

# ---- incremental light: classic remove / re-add flood, crossing chunk borders
const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]

func _set_l(x: int, y: int, z: int, shift: int, v: int) -> void:
	var c := chunk_at(x, z)
	if c == null or c.light.is_empty(): return
	var i := (y << 8) | ((z & 15) << 4) | (x & 15)
	c.light[i] = (c.light[i] & (0x0F if shift == 4 else 0xF0)) | (v << shift)
	if c.busy: c.rev += 1
	mark_dirty(x, y, z)

func _relight(x: int, y: int, z: int, id: int) -> void:
	for shift: int in [4, 0]:
		var add: Array[Vector3i] = []
		var rem: Array = []
		var cur := (get_light(x, y, z) >> shift) & 15
		if cur > 0:
			_set_l(x, y, z, shift, 0)
			rem.append([Vector3i(x, y, z), cur])
		var h := 0
		while h < rem.size():
			var p: Vector3i = rem[h][0]
			var l: int = rem[h][1]
			h += 1
			for d in 6:
				var n: Vector3i = p + DIRS[d]
				if n.y < 0 or n.y >= Chunk.H: continue
				var nl := (get_light(n.x, n.y, n.z) >> shift) & 15
				if nl == 0: continue
				if nl < l or (shift == 4 and d == 5 and l == 15 and nl == 15):
					_set_l(n.x, n.y, n.z, shift, 0)
					rem.append([n, nl])
					if shift == 0 and Reg.t_light[get_blockv(n)] > 1:
						_set_l(n.x, n.y, n.z, 0, Reg.t_light[get_blockv(n)])
						add.append(n)
				else: add.append(n)
		if shift == 0 and Reg.t_light[id] > 0:
			_set_l(x, y, z, 0, Reg.t_light[id])
			add.append(Vector3i(x, y, z))
		if shift == 4 and y == Chunk.H - 1 and Reg.t_opacity[id] == 0:
			_set_l(x, y, z, 4, 15)
			add.append(Vector3i(x, y, z))
		for d: Vector3i in DIRS:
			if y + d.y >= 0 and y + d.y < Chunk.H: add.append(Vector3i(x, y, z) + d)
		h = 0
		while h < add.size():
			var p := add[h]
			h += 1
			var l := (get_light(p.x, p.y, p.z) >> shift) & 15
			if l < 2 or not is_loaded(p.x, p.z): continue
			for d in 6:
				var n: Vector3i = p + DIRS[d]
				if n.y < 0 or n.y >= Chunk.H: continue
				var o := Reg.t_opacity[get_blockv(n)]
				if o >= 15 or not is_loaded(n.x, n.z): continue
				var v := 15 if shift == 4 and d == 5 and l == 15 and o == 0 else l - maxi(1, o)
				if v > ((get_light(n.x, n.y, n.z) >> shift) & 15):
					_set_l(n.x, n.y, n.z, shift, v)
					add.append(n)

# ------------------------------------------------------------------ queries
## Voxel DDA. Returns {} or {pos, normal, id, dist, point}.
func raycast(from: Vector3, dir: Vector3, max_d: float, fluids := false) -> Dictionary:
	var p := Vector3i(from.floor())
	var step := Vector3i(signi(int(signf(dir.x))), signi(int(signf(dir.y))), signi(int(signf(dir.z))))
	var td := Vector3(absf(1.0 / dir.x) if dir.x != 0 else INF, absf(1.0 / dir.y) if dir.y != 0 else INF, absf(1.0 / dir.z) if dir.z != 0 else INF)
	var tm := Vector3.ZERO
	for a in 3:
		if step[a] == 0: tm[a] = INF
		else: tm[a] = ((p[a] + 1 - from[a]) if step[a] > 0 else (from[a] - p[a])) * td[a]
	var n := Vector3i.ZERO
	var d := 0.0
	while d <= max_d:
		var id := get_blockv(p)
		if id != 0:
			var sh := Reg.t_shape[id]
			if sh == Reg.Shape.CUBE or (sh == Reg.Shape.FLUID and fluids and Reg.t_level[id] == 8):
				return {"pos": p, "normal": n, "id": id, "dist": d, "point": from + dir * d}
			if sh == Reg.Shape.BOX or sh == Reg.Shape.CROSS:
				var bbs: Array[AABB] = [AABB(Vector3(p) + Vector3(.15, 0, .15), Vector3(.7, .8, .7))]
				if sh == Reg.Shape.BOX: bbs = block_boxes(id, p)
				var best := INF
				var res := {}
				for bb in bbs:
					var hit: Variant = bb.intersects_segment(from, from + dir * max_d)
					if hit == null or from.distance_to(hit) >= best: continue
					var q: Vector3 = hit
					best = from.distance_to(q)
					var nn := n
					for a in 3:
						if absf(q[a] - bb.position[a]) < 0.001 and dir[a] > 0: nn = Vector3i.ZERO; nn[a] = -1
						elif absf(q[a] - bb.end[a]) < 0.001 and dir[a] < 0: nn = Vector3i.ZERO; nn[a] = 1
					res = {"pos": p, "normal": nn, "id": id, "dist": best, "point": q}
				if not res.is_empty(): return res
		var ax := 0 if tm.x < tm.y and tm.x < tm.z else (1 if tm.y < tm.z else 2)
		p[ax] += step[ax]
		d = tm[ax]
		tm[ax] += td[ax]
		n = Vector3i.ZERO
		n[ax] = -step[ax]
	return {}

func conn_mask(id: int, p: Vector3i) -> int:
	var c := Reg.t_conn[id]
	if c == 0: return 0
	var m := 0
	for k in 4: if Reg.joins(c, get_blockv(p + Shapes.CDIR[k])): m |= 1 << k
	return m
## World-space boxes of a non-cube block.
func block_boxes(id: int, p: Vector3i, collide := false) -> Array[AABB]:
	var out := Reg.boxes(id, conn_mask(id, p), collide)
	for i in out.size(): out[i].position += Vector3(p)
	return out
func block_box(id: int, p: Vector3i) -> AABB:
	var bs := block_boxes(id, p)
	var a := bs[0]
	for i in range(1, bs.size()): a = a.merge(bs[i])
	return a
