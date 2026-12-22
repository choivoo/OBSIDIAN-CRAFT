class_name WorldRenderer
extends Node3D
## Turns dirty chunk sections into meshes. One RenderingServer instance per
## 16x32x16 section - no scene nodes per block.

var world: World
var center := Vector2i.ZERO
var view := 6
var mats: Array[ShaderMaterial] = []
var stats := {"meshes": 0, "mesh_us": 0, "sections": 0, "pending": 0}
var budget_us := 9000

var _sections := {}                       # Vector2i -> Array[4] of [RID instance, ArrayMesh] or null
var _busy := {}                           # Vector3i(cx, sec, cz) -> true
var _results: Array = []
var _mutex := Mutex.new()
var _tasks := {}
var _max := clampi(OS.get_processor_count() - 1, 1, 4)

func setup(w: World) -> void:
	world = w
	for n in ["opaque", "cutout", "translucent"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://src/client/block_%s.gdshader" % n)
		mats.append(m)
	refresh_textures()
	world.chunk_unloaded.connect(_drop)

func refresh_textures() -> void:
	# tint index = biome * 3 + (grass, foliage, water); 255 = untinted
	var tints := PackedVector3Array()
	tints.resize(256)
	tints.fill(Vector3.ONE)
	for i in mini(84, Reg.biomes.size()):
		for k in 3:
			var c: Array = Reg.biomes[i].get("tint", [])
			if k < c.size(): tints[i * 3 + k] = Vector3(c[k][0], c[k][1], c[k][2])
	for m in mats:
		m.set_shader_parameter("tiles", Reg.tile_array)
		m.set_shader_parameter("tile_px", float(Reg.tile_size))
		m.set_shader_parameter("tints", tints)
func param(k: String, v: Variant) -> void:
	for m in mats: m.set_shader_parameter(k, v)

func _exit_tree() -> void:
	for id: int in _tasks: WorkerThreadPool.wait_for_task_completion(id)
	for k: Vector2i in _sections.keys(): _drop(k)

func _drop(k: Vector2i) -> void:
	for s: Variant in _sections.get(k, []):
		if s != null: RenderingServer.free_rid(s[0])
	_sections.erase(k)

func rebuild_all() -> void:
	for k: Vector2i in world.chunks: world._dirty_all(k)

func _process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_collect()
	var todo: Array = []
	for k: Vector2i in world.dirty_chunks:
		var d := (k - center).length_squared()
		if d <= (view + 0.5) * (view + 0.5) + 1: todo.append([d, k])
	stats.pending = todo.size()
	todo.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in todo:
		if world.use_threads and _tasks.size() >= _max * 2: break
		var k: Vector2i = e[1]
		var bl := []
		var li := []
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c: Chunk = world.chunks.get(k + Vector2i(dx, dz))
				if c == null or c.state != Chunk.LIT: break
				bl.append(c)
		if bl.size() < 9: continue
		var ch: Chunk = world.chunks[k]
		var cs := bl
		bl = []
		for c: Chunk in cs:
			bl.append(c.blocks.duplicate())
			li.append(c.light.duplicate())
		for s in Chunk.SECS:
			var key := Vector3i(k.x, s, k.y)
			if ch.dirty & (1 << s) == 0 or _busy.has(key): continue
			ch.dirty &= ~(1 << s)
			_busy[key] = true
			var job := _job.bind(key, bl, li, ch.biomes, ch.max_y, bool(Settings.g("smooth")))
			if world.use_threads: _tasks[WorkerThreadPool.add_task(job, e[0] <= 2)] = true
			else:
				job.call()
				_collect()
				if Time.get_ticks_usec() - t0 > budget_us: break
		if ch.dirty == 0: world.dirty_chunks.erase(k)
		if Time.get_ticks_usec() - t0 > budget_us: break
	# hide chunks outside the view radius
	for k: Vector2i in _sections.keys():
		if (k - center).length_squared() > (view + 2) * (view + 2):
			_drop(k)
			world._dirty_all(k)

func _job(key: Vector3i, bl: Array, li: Array, biomes: PackedByteArray, max_y: int, smooth: bool) -> void:
	var t := Time.get_ticks_usec()
	var r := Mesher.build(bl, li, biomes, key.y, max_y, smooth)
	_mutex.lock()
	_results.append([key, r, Time.get_ticks_usec() - t])
	_mutex.unlock()

func _collect() -> void:
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)
	_mutex.lock()
	var rs := _results
	_results = []
	_mutex.unlock()
	for r: Array in rs:
		var key: Vector3i = r[0]
		_busy.erase(key)
		stats.meshes += 1
		stats.mesh_us += r[2]
		var k := Vector2i(key.x, key.z)
		if world.chunks.has(k): _commit(k, key.y, r[1])

func _commit(k: Vector2i, sec: int, surf: Array) -> void:
	if not _sections.has(k): _sections[k] = [null, null, null, null]
	var slot: Array = _sections[k]
	var mesh := ArrayMesh.new()
	for i in 3:
		if surf[i].is_empty(): continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf[i])
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[i])
	if mesh.get_surface_count() == 0:
		if slot[sec] != null: RenderingServer.free_rid(slot[sec][0])
		slot[sec] = null
		return
	if slot[sec] == null:
		var rid := RenderingServer.instance_create2(mesh.get_rid(), get_world_3d().scenario)
		RenderingServer.instance_set_transform(rid, Transform3D(Basis(), Vector3(k.x * 16, 0, k.y * 16)))
		RenderingServer.instance_geometry_set_cast_shadows_setting(rid, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		slot[sec] = [rid, mesh]
	else:
		RenderingServer.instance_set_base(slot[sec][0], mesh.get_rid())
		slot[sec][1] = mesh

func has_mesh(k: Vector2i) -> bool: return _sections.has(k)

## A unit cube / cross mesh for held and previewed blocks.
func block_mesh(id: int) -> ArrayMesh:
	var bl := []
	var li := []
	var l := PackedByteArray()
	l.resize(Chunk.SIZE)
	l.fill(0xF0)
	for i in 9:
		var b := PackedInt32Array()
		b.resize(Chunk.SIZE)
		if i == 4: b[(1 << 8) | (1 << 4) | 1] = id
		bl.append(b)
		li.append(l)
	var r := Mesher.build(bl, li, PackedByteArray(), 0, 1, false)
	var m := ArrayMesh.new()
	for i in 3:
		if r[i].is_empty(): continue
		var v: PackedVector3Array = r[i][Mesh.ARRAY_VERTEX]
		for q in v.size(): v[q] -= Vector3(1.5, 1.5, 1.5)
		r[i][Mesh.ARRAY_VERTEX] = v
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r[i])
		m.surface_set_material(m.get_surface_count() - 1, mats[i])
	return m
