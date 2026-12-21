extends Node
## Visual smoke test: drives the real game and saves screenshots.
## godot res://src/tests/shots.tscn -- --out=/dir [--only=a,b]
var out := "user://shots"
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n, " fps=", Engine.get_frames_per_second())
func wait(s: float) -> void: await get_tree().create_timer(s).timeout
func msg(a: Array) -> void: Net.request(a)
func until(f: Callable, limit := 40.0) -> bool:
	var t := 0.0
	while t < limit:
		if f.call(): return true
		await wait(.1)
		t += .1
	print("TIMEOUT")
	return false
func _ready() -> void:
	out = App.args.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()
func settle() -> void:
	var g := App.game
	await until(func() -> bool: return g.ready_ and g.world.dirty_chunks.is_empty() or g.ready_ and g.renderer.stats.pending < 4 and g.renderer.stats.meshes > 100, 25)
	await wait(.6)
## Stages (--only=menu,world,biomes,mobs) are independent so they can run in parallel.
func on(stage: String) -> bool: return not App.args.has("only") or (App.args.only as String).split(",").has(stage)
func run() -> void:
	Settings.data.merge({"view": 5, "scale": 0.5, "volume": 0.0, "name": "선돼지"}, true)
	App.go_menu()
	if on("menu"):
		await wait(6)
		await shot("01_menu")
		App.menu.new_world()
		await wait(.3)
		await shot("02_new_world")
		App.menu.multiplayer_page(); await wait(.3); await shot("03_multi")
		App.show_settings(); await wait(.3); await shot("04_settings")
		for c in App._layer.get_children(): c.queue_free()
	for w: Dictionary in WorldStore.list(): if w.meta.name == "샷": WorldStore.delete(w.id)
	var st := WorldStore.create("샷", App.args.get("seed", "선돼지"), "survival")
	App.start_world(st.dir.get_file())
	await wait(1)
	var g := App.game
	await until(func() -> bool: return g.ready_)
	await settle()
	await shot("05_spawn")
	var s := App.server
	var p: GameServer.PState = s.players[1]
	for i: Array in [["iron_pickaxe", 1], ["oak_log", 20], ["cobble", 40], ["torch", 16], ["bread", 5], ["crystal", 4], ["bow", 1], ["grass", 30], ["obsidian", 12], ["stick", 8], ["iron_chestplate", 1]]: Inv.add(p.inv, Inv.make(i[0], i[1]))
	s.send_inv(p)
	await wait(.2)
	g.open_inventory(); await wait(.4); await shot("06_inventory")
	g.hud.close_screen()
	# find structures and biomes
	var gen := s.world.gen
	p.mode = "creative"; s.to(p, ["mode", "creative"]); g.flying = true
	if on("world"):
		var found := {}
		for r in range(0, 14):
			for gz in range(-r, r + 1):
				for gx in range(-r, r + 1):
					if maxi(absi(gx), absi(gz)) != r: continue
					for k in 3:
						var q := gen.structure_in(gx, gz, k)
						if q.is_empty(): continue
						var key: String = q.kind + ("_boss" if q.get("boss", false) else "")
						if not found.has(key): found[key] = q
		print(found)
		if found.has("village"):
			s.teleport(p, Vector3(found.village.x + 24, found.village.y + 17, found.village.z + 24)); g.yaw = .78; g.pitch = -.5
			await settle(); await shot("07_village")
		if found.has("ruin"):
			s.teleport(p, Vector3(found.ruin.x + 9, found.ruin.y + 7, found.ruin.z + 9)); g.yaw = .78; g.pitch = -.5
			await settle(); await shot("08_ruin")
		if found.has("dungeon_boss"):
			s.teleport(p, Vector3(found.dungeon_boss.x + 4.5, found.dungeon_boss.y + 2, found.dungeon_boss.z + 4.5)); g.yaw = .78; g.pitch = 0
			await settle(); await shot("09_dungeon")
	if on("biomes"):
		var seen := {}
		for i in 6000:
			var a := i * .13
			var x := int(cos(a) * i * .7)
			var z := int(sin(a) * i * .7)
			var b := gen.biome_at(x, z)
			if not seen.has(b): seen[b] = Vector3(x, maxi(gen.height(x, z), 48) + 14, z)
		print("biomes ", seen.keys().map(func(b: int) -> String: return WorldGenerator.BIOME_NAMES[b]))
		for b: int in seen:
			s.teleport(p, seen[b]); g.yaw = 2.3; g.pitch = -.32
			await settle(); await shot("10_biome_" + WorldGenerator.BIOME_KEYS[b])
	if on("mobs"):
		# creatures at dusk
		s.teleport(p, Vector3(s.world_spawn) + Vector3(0, 0, 0)); await settle()
		g.flying = false
		await wait(1)
		var i := 0
		for t: String in Reg.entities:
			var a := g.yaw + (i - 5) * .16
			var d := Vector3(-sin(a), 0, -cos(a)) * 7.0
			var px := p.pos + d
			s.mobs.spawn(t, Vector3(px.x, s.world.top_y(floori(px.x), floori(px.z)) + 1.1, px.z)); i += 1
		g.pitch = -.12
		await wait(.7); await shot("11_mobs")
		s.time = .62; s.sync_time(); g.open_edit(); await wait(.4); await shot("12_night_edit"); g.hud.close_screen()
		msg(["edit", "load", "오두막"]); msg(["edit", "paste", ""]); await wait(1.0); await shot("13_night_house")
		s.time = .1; s.sync_time(); Settings.put("touch", "켜기"); g.third = 1; await wait(.7); await shot("14_touch_third")
		Settings.put("touch", "자동"); g.third = 0; g.pause(); await wait(.3); await shot("15_pause")
	App.leave_game(); await wait(1.0); App.menu.worlds(); await wait(.4); await shot("16_worlds")
	App._teardown()
	get_tree().quit()
