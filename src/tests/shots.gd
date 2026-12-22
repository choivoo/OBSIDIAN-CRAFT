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
	await until(func() -> bool: return g.ready_ and g.world.dirty_chunks.is_empty() or g.ready_ and g.renderer.stats.pending < 4 and g.renderer.stats.meshes > 60, 9)
	await wait(.6)
## Stages (--only=menu,world,biomes,mobs) are independent so they can run in parallel.
func on(stage: String) -> bool: return not App.args.has("only") or (App.args.only as String).split(",").has(stage)
func run() -> void:
	Settings.data.merge({"view": 5, "scale": 0.5, "volume": 0.0, "name": "선돼지"}, true)
	App.go_menu()
	if on("hd"):                                     # the 32 px example pack over the whole world
		print("install ", Addons.install("res://assets/examples/sharp_32.ocpack"))
		Settings.data.resource_packs = ["sharp_32"]
	if on("menu"):
		await wait(6)
		await shot("01_menu")
		App.menu.new_world()
		await wait(.3)
		await shot("02_new_world")
		App.menu.multiplayer_page(); await wait(.3); await shot("03_multi")
		App.show_settings(); await wait(.3); await shot("04_settings")
		for c in App._layer.get_children(): c.queue_free()
		for pr: String in ["선돼지", "숲지기"]:
			Settings.data.skin = SkinEditor.clean(SkinEditor.PRESETS[pr])
			SkinEditor.open(App._layer); await wait(.6); await shot("07_skin_" + pr)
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
	# --only=tour --tour=b:plains,s:pyramid,v:hanok  visits biomes, structures and village styles
	for spec: String in str(App.args.get("tour", "")).split(",", false) if on("tour") else PackedStringArray():
		var want := spec.substr(2)
		var at := Vector3.INF
		if spec[0] == "b":
			for i in 40000:
				var a := i * .13
				var x := int(cos(a) * i * .35)
				var z := int(sin(a) * i * .35)
				if Reg.biomes[gen.biome_at(x, z)].id == want: at = Vector3(x, maxi(gen.height(x, z), 48) + 14, z); break
			g.yaw = 2.3; g.pitch = -.32
		else:
			for r in 40:
				for gz in range(-r, r + 1):
					for gx in range(-r, r + 1):
						if maxi(absi(gx), absi(gz)) != r or at != Vector3.INF: continue
						for q: Dictionary in ([gen.village_in(gx, gz)] if spec[0] == "v" else [gen.landmark_in(gx, gz), gen.under_in(gx, gz), gen.sky_in(gx, gz)]):
							if q.is_empty() or (q.style if spec[0] == "v" else q.kind) != want: continue
							if spec[0] == "v": at = Vector3(q.x + 30, q.y + 22, q.z + 30)
							elif q.s.place == "under": at = Vector3(q.x0 + q.w * .75, q.y + 2, q.z0 + q.d * .75)
							else: at = Vector3(q.x + q.w * .5 + 8, q.y + q.h * .6 + 3, q.z + q.d * .5 + 8)
				if at != Vector3.INF: break
			g.yaw = .78; g.pitch = -.42
		if at == Vector3.INF: print("NOT FOUND ", spec); continue
		s.teleport(p, at); g.flying = true
		await settle(); await shot("tour_%s_%s" % [spec[0], want])
	if on("gallery"):
		# every creature model, 24 per page, far above the ground
		s.teleport(p, Vector3(p.pos.x, 118, p.pos.z)); g.flying = true
		await wait(1.5)
		s.players[1].mode = "spectator"
		var ids := Reg.entities.keys()
		g.yaw = 0; g.pitch = 0; g.hud.hidden = true
		var from := int(App.args.get("from", 0))
		for page in range(from, mini(ids.size(), from + 48), 24):
			for i in 24:
				if page + i >= ids.size(): break
				var t: String = ids[page + i]
				var k := 900000 + i
				if g.ents.list.has(k): g.ents.remove(k)
				g.ents.add(k, t, Reg.entities[t].name, {"title": Reg.entities[t].name})
				var v: EntityViews.View = g.ents.list[k]
				var sc := 1.0 / maxf(1.0, maxf(v.height, v.half * 1.6) / 1.5)
				v.node.scale = Vector3.ONE * sc
				v.from = g.pos + Vector3((i % 8 - 3.5) * 2.3, 3.0 - (i / 8) * 2.7, -9)
				v.to = v.from; v.t = 1.0; v.fresh = false; v.yaw = PI + .6; v.to_yaw = PI + .6
			await wait(.8); await shot("gal_%03d" % page)
	if on("touch"):
		Settings.put("touch", "켜기"); await wait(.4); await shot("30_touch")
		# real multi-touch events: hold the joystick, look and jump at the same time
		var from := g.pos
		var yaw0 := g.yaw
		var t := func(i: int, at: Vector2, down: bool) -> void:
			var e := InputEventScreenTouch.new(); e.index = i; e.position = at; e.pressed = down; Input.parse_input_event(e)
		var c: Vector2 = g.touch._stick_c
		t.call(0, c + Vector2(0, -50), true); t.call(1, Vector2(700, 300), true)
		for i in 10:
			var d := InputEventScreenDrag.new(); d.index = 1; d.position = Vector2(700 + i * 12, 300); d.relative = Vector2(12, 0); Input.parse_input_event(d)
			await wait(.05)
		t.call(1, Vector2(820, 300), false)
		t.call(2, g.touch.buttons.jump.pos, true); await wait(1.0); t.call(2, g.touch.buttons.jump.pos, false); t.call(0, c, false)
		print("CHECK joystick ", "PASS" if g.pos.distance_to(from) > .8 else "FAIL", " look ", "PASS" if absf(g.yaw - yaw0) > .2 else "FAIL")
		t.call(3, g.touch.buttons.inv.pos, true); t.call(3, g.touch.buttons.inv.pos, false); await wait(.6)
		print("CHECK inventory ", "PASS" if g.hud._screen != null else "FAIL"); await shot("31_touch_inv")
		Settings.put("touch", "자동")
	if on("night"):
		s.time = .75; s.sync_time(); await wait(1.0); await shot("32_night")
	if on("screens"):
		p.mode = "survival"; s.to(p, ["mode", "survival"]); g.flying = false
		for i: Array in [["iron_sword", 1], ["iron_ingot", 6], ["amethyst_dust", 9], ["book", 3], ["coal", 20], ["raw_beef", 5]]: Inv.add(p.inv, Inv.make(i[0], i[1]))
		s.send_inv(p); s.fx.apply(p, "speed", 90, 1); s.fx.apply(p, "poison", 20, 0)
		var at := Vector3i(p.pos.floor()) + Vector3i(2, 0, 0)
		for t: String in ["workbench", "chest", "furnace", "anvil", "altar", "crusher"]:
			var id := Reg.bid(t)
			if id <= 0:
				for b: Dictionary in Reg.blocks: if b.get("station", "") == t: id = b.num; break
			if id <= 0: print("NOT FOUND ", t); continue
			s.world.set_block(at.x, at.y, at.z, id)
			await wait(.4)
			s.handle(1, ["use", at, Vector3i.UP, Vector3(at) + Vector3(.5, 1, .5)])
			await wait(.6); await shot("20_" + t)
			g.hud.close_screen(); await wait(.2)
		p.mode = "creative"; s.to(p, ["mode", "creative"]); await wait(.2)
		g.open_inventory(); await wait(.6); await shot("21_creative"); g.hud.close_screen()
	if on("mobs"):
		# creatures at dusk
		s.teleport(p, Vector3(s.world_spawn) + Vector3(0, 0, 0)); await settle()
		g.flying = false
		await wait(1)
		var i := 0
		for t: String in Reg.entities.keys().filter(func(k: String) -> bool: return not Reg.entities[k].get("boss", false)).slice(int(App.args.get("from", 0)), int(App.args.get("from", 0)) + 26):
			var a := g.yaw + (i % 13 - 6) * .1
			var d := Vector3(-sin(a), 0, -cos(a)) * (8.0 + (i / 13) * 4)
			var px := p.pos + d
			s.mobs.spawn(t, Vector3(px.x, s.world.top_y(floori(px.x), floori(px.z)) + 1.1, px.z)); i += 1
		g.pitch = -.12
		await wait(.7); await shot("11_mobs")
		s.time = .62; s.sync_time(); g.hud.open_edit(); await wait(.4); await shot("12_night_edit"); g.hud.close_screen()
		msg(["edit", "load", "오두막"]); msg(["edit", "paste", ""]); await wait(1.0); await shot("13_night_house")
		s.time = .1; s.sync_time(); Settings.put("touch", "켜기"); g.third = 1; await wait(.7); await shot("14_touch_third")
		Settings.put("touch", "자동"); g.third = 0; g.pause(); await wait(.3); await shot("15_pause")
	App.leave_game(); await wait(1.0); App.menu.worlds(); await wait(.4); await shot("16_worlds")
	App._teardown()
	get_tree().quit()
