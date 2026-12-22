extends Node
## Builds assets/examples/example_world.ocworld by driving the real server.
## godot --headless res://src/tests/make_example_world.tscn
func _ready() -> void: run.call_deferred()
func run() -> void:
	for w: Dictionary in WorldStore.list(): if w.meta.name == "선돼지의 공방": WorldStore.delete(w.id)
	var st := WorldStore.create("선돼지의 공방", "20240", "survival", {"type": "flat"})
	st.meta.seed = 20240
	st.write("level.dat", st.meta)
	var sv := GameServer.new()
	add_child(sv)
	sv.send = func(_p: int, _m: Array) -> void: pass
	sv.kick_cb = func(_p: int, _r: String) -> void: pass
	sv.setup(st)
	sv.join(1, "builder", "공방지기", {}, 4)
	for i in 400:
		await get_tree().process_frame
		if sv.world.is_loaded(sv.world_spawn.x + 40, sv.world_spawn.z + 40) and sv.world.is_loaded(sv.world_spawn.x - 40, sv.world_spawn.z - 40): break
	var o := Vector3i(sv.world_spawn.x, 51, sv.world_spawn.z)
	var set_ := func(x: int, y: int, z: int, id: String) -> void:
		if not Reg.block_ids.has(id): push_error("no block " + id); return
		sv.world.set_block(o.x + x, o.y + y, o.z + z, Reg.bid(id))
	# plaza, ring of lanterns
	for z in range(-9, 10):
		for x in range(-9, 10):
			var r := Vector2(x, z).length()
			if r < 9.4: set_.call(x, -1, z, "stone_bricks" if int(r) % 3 != 0 else "bricks")
	for a in 8: set_.call(roundi(cos(a * PI / 4) * 8), 0, roundi(sin(a * PI / 4) * 8), "lantern")
	# workshops: every machine and station with a sign, in two rows
	var i := 0
	var seen := {}
	for b: Dictionary in Reg.blocks:
		if b.state != 0 or not (b.has("machine") or b.has("station")) or seen.has(b.id): continue
		seen[b.id] = true
		var side := -1 if i % 2 == 0 else 1
		var z := 12 + (i / 2) * 2
		set_.call(side * 3, 0, z, b.id)
		var p := o + Vector3i(side * 3, 1, z)
		set_.call(side * 3, 1, z, "oak_sign")
		sv.block_ents[p] = {"t": "sign", "s": [], "text": b.name}
		i += 1
	for z in range(10, 14 + i): for x in range(-1, 2): set_.call(x, -1, z, "path")
	# real templates from the structure library, one of each village style
	var gen := sv.world.gen
	var n := 0
	for s: Dictionary in Reg.structures.values():
		if s.get("role", "") != "house" or n >= 6 or s.id.contains("_house_s"): continue
		var spot := o + Vector3i(-26 + (n % 3) * 26, 0, -22 - (n / 3) * 20)
		var pl: Dictionary = gen._place(s, spot.x, spot.y, spot.z, 0, 7)
		for cz in range((pl.z0 >> 4), ((pl.z0 + pl.d) >> 4) + 1):
			for cx in range((pl.x0 >> 4), ((pl.x0 + pl.w) >> 4) + 1):
				var tmp := PackedInt32Array(); tmp.resize(Chunk.SIZE); tmp.fill(-1)
				gen._stamp(tmp, cx, cz, pl, [])
				for k in tmp.size(): if tmp[k] >= 0 and sv.world.is_loaded(cx * 16, cz * 16): sv.world.set_block(cx * 16 + (k & 15), k >> 8, cz * 16 + ((k >> 4) & 15), tmp[k])
		n += 1
	# farm
	for z in 7:
		for x in 7:
			var wet := x == 3
			set_.call(12 + x, -1, -3 + z, "water" if wet else "farmland")
			if not wet: set_.call(12 + x, 0, -3 + z, "wheat_%d" % ((x + z) % 4))
	set_.call(0, 0, 4, "chest")
	var box := Inv.empty(27)
	var gifts := [["iron_pickaxe", 1], ["iron_sword", 1], ["bread", 16], ["torch", 32], ["oak_planks", 64], ["coal", 32], ["iron_ingot", 24], ["wheat_seeds", 16]]
	for g in gifts.size(): box[g] = Inv.make(gifts[g][0], gifts[g][1])
	sv.block_ents[o + Vector3i(0, 0, 4)] = {"t": "chest", "s": box}
	sv.saved_players = {}
	sv.players.clear()
	for f in 20: await get_tree().process_frame
	sv.shutdown()
	print("export ", WorldStore.export_to(st.dir.get_file(), "res://assets/examples/example_world.ocworld"), " machines ", i, " houses ", n)
	get_tree().quit()
