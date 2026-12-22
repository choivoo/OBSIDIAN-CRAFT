extends Node
## Automated game tests. Drives the real GameServer with scripted players and
## writes reports/test_results.json.

var results := []
var _name := ""
var _fails := []
var sv: GameServer
var out := {}                              # pid -> [messages]
var p: GameServer.PState
var made := []

func ok(cond: bool, what: String) -> void: if not cond: _fails.append(what)
func eq(a: Variant, b: Variant, what: String) -> void: if a != b: _fails.append("%s: %s != %s" % [what, str(a).left(120), str(b).left(120)])

func _ready() -> void:
	var only := []
	var shard := [0, 1]
	var k := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
		elif a.begins_with("--shard="): shard = Array(a.trim_prefix("--shard=").split("/")).map(func(x: String) -> int: return int(x))
	for m: Dictionary in get_method_list():
		var n: String = m.name
		if not n.begins_with("test_") or (not only.is_empty() and not only.any(func(o: String) -> bool: return n.contains(o))): continue
		k += 1
		if k % shard[1] != shard[0]: continue
		_name = n.trim_prefix("test_")
		_fails = []
		var t := Time.get_ticks_msec()
		await call(n)
		close_world()
		results.append({"test": _name, "ok": _fails.is_empty(), "ms": Time.get_ticks_msec() - t, "failures": _fails})
		print("%s %-26s %6d ms  %s" % ["PASS" if _fails.is_empty() else "FAIL", _name, Time.get_ticks_msec() - t, "\n     - ".join([""] + _fails.slice(0, 14)) if _fails else ""])
	for id: String in made: WorldStore.delete(id); WorldStore.remove_tree(WorldStore.BACKUPS.path_join(id))
	var bad := results.filter(func(r: Dictionary) -> bool: return not r.ok).size()
	print("RESULT %d/%d passed" % [results.size() - bad, results.size()])
	if only.is_empty():
		var f := FileAccess.open("res://reports/test_part_%d.json" % shard[0], FileAccess.WRITE)
		f.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "platform": OS.get_name(), "date": Time.get_datetime_string_from_system(true), "passed": results.size() - bad, "total": results.size(), "tests": results}, "\t"))
		f.close()
	get_tree().quit(1 if bad else 0)

# ------------------------------------------------------------------ helpers
func open_world(opts := {}, mode := "survival", id := "") -> void:
	close_world()
	if id == "":
		var st := WorldStore.create("test", str(opts.get("seed", "4711")), mode, opts)
		id = st.dir.get_file()
		made.append(id)
		for k: String in opts.get("meta", {}): st.meta[k] = opts.meta[k]
		if opts.has("meta"): st.write("level.dat", st.meta)
	sv = GameServer.new()
	sv.set_process(false)
	add_child(sv)
	sv.set_process(false)
	sv.send = func(pid: int, m: Array) -> void: out.get_or_add(pid, []).append(m)
	sv.kick_cb = func(_pid: int, _r: String) -> void: pass
	sv.setup(WorldStore.open(id))
	sv.rules.mobs = false
	sv.rng.seed = 5
	p = sv.join(1, "u1", "시험", {}, 2)
	wait_area(p.pos)
func close_world() -> void:
	if sv:
		sv.shutdown()
		sv.free()
		sv = null
	out.clear()
func wait_area(c: Vector3, r := 1) -> bool:
	for i in 3000:
		if sv.world.area_ready(c, r): return true
		sv.tick()
		sv.world.pump(.05)
		OS.delay_msec(2)
	_fails.append("지형 준비 시간 초과")
	return false
func run(secs: float) -> void:
	for i in ceili(secs / GameServer.TICK): sv.tick(); if i % 10 == 0: sv.world.pump(.5)
func yield_() -> void: await get_tree().process_frame       # lets deferred support checks run
func do(msg: Array, q := p) -> void: q.use_cd = 0; q.use_credit = 4; q.attack_cd = 0; sv.handle(q.pid, msg)
func put(v: Vector3i, id: String, st := 0) -> void: sv.world.set_block(v.x, v.y, v.z, Reg.with_state(Reg.bid(id), st))
func at(v: Vector3i) -> String: return Reg.bname(sv.world.get_blockv(v))
func hold(id: String, n := 1, q := p) -> void: q.sel = 0; q.inv[0] = Inv.make(id, n) if id != "" else null
func stand(v: Vector3i, yaw := 0.0) -> void: p.pos = Vector3(v) + Vector3(.5, 0, .5); p.fall_y = p.pos.y; p.yaw = yaw; p.pitch = 0
func last(kind: String, pid := 1) -> Array:
	var l: Array = out.get(pid, [])
	for i in range(l.size() - 1, -1, -1): if l[i][0] == kind: return l[i]
	return []
func total(id: String) -> int:                 # every copy of an item known to the server
	var n := 0
	for q: GameServer.PState in sv.players.values():
		for s: Variant in q.inv + q.armor + q.grid + q.vault + q.bag + [q.cursor]: if s != null and s.id == id: n += s.n
	for be: Dictionary in sv.block_ents.values(): for s: Variant in be.get("s", []): if s != null and s.id == id: n += s.n
	for e: Mobs.Ent in sv.mobs.list.values(): if e.stack != null and e.stack.id == id: n += e.stack.n
	return n
func flat() -> Vector3i:                        # clears a working area on a flat world, returns floor level + 1
	open_world({"type": "flat"})
	var b := Vector3i(p.pos.floor())
	b.y = sv.world.top_y(b.x, b.z) + 1
	for x in range(-7, 8): for z in range(-7, 8): for y in range(0, 6): sv.world.set_block(b.x + x, b.y + y, b.z + z, 0)
	stand(b)
	return b

# ------------------------------------------------------------------ content
func test_content_integrity() -> void:
	Addons.apply([], [])
	ok(Reg.missing_textures.is_empty(), "없는 텍스처: %s" % str(Reg.missing_textures).left(200))
	var ids := {}
	for id in Reg.item_order:
		ok(not ids.has(id), "중복 id " + id)
		ids[id] = true
	ok(Reg.blocks.filter(func(b: Dictionary) -> bool: return b.state == 0).size() >= 1200, "블록 1200종 미만")
	for b: Dictionary in Reg.blocks:
		if b.id == "air": continue
		ok(b.get("name", "") != "", b.id + " 이름 없음")
		if Reg.t_shape[b.num] == Reg.Shape.BOX: ok(not Reg.boxes(b.num, 0).is_empty(), b.id + " 상자 없음")
	var empty := []
	for id in Reg.item_order:
		var im: Image = Reg.icon_image(id) if Reg.has_method("icon_image") else Reg.icon(id).get_image()
		if im == null or im.is_empty() or im.is_invisible(): empty.append(id)
	ok(empty.is_empty(), "빈 아이콘 %s" % str(empty).left(200))
	for r: Dictionary in Reg.recipes: for k: String in r["in"]: ok(Reg.tags.has(k.substr(1)) if k.begins_with("#") else Reg.items.has(k), "조합 재료 없음 " + r.id)
	for t: String in Reg.loot: for e: Dictionary in Reg.loot[t]: ok(Reg.items.has(e.item), "전리품 %s: %s" % [t, e.item])

func test_item_serialization() -> void:
	Addons.apply([], [])
	for id in Reg.item_order:
		var st := {"id": id, "n": Inv.cap(id), "d": 3, "e": {"sharp": 2}, "nm": "이름"}
		var back: Variant = bytes_to_var(var_to_bytes([st]))[0]
		var c: Variant = Inv.clean(back)
		if c != st: ok(false, "직렬화 " + id); return
	eq(Inv.sanitize([{"id": "x", "n": -3}, {"n": 2}, "bad", {"id": "stone", "n": 9999}], 4)[3].n, 64, "수량 제한")

func test_creature_models() -> void:
	Addons.apply([], [])
	for id: String in Reg.entities:
		var root := Node3D.new()
		var parts := []
		EntityViews.build_parts(root, Reg.entities[id].parts, Reg.entities[id].get("animations", {}), null, parts)
		ok(parts.size() >= 1 and Reg.entities[id].parts.size() >= 2, id + " 부품 부족")
		for pt: Dictionary in Reg.entities[id].parts: ok(pt.get("anim", "") == "" or EntityViews.ANIMS.has(pt.anim), "%s 애니메이션 %s" % [id, pt.get("anim")])
		root.free()

# ------------------------------------------------------------------ add-ons
func _pack(files: Dictionary, name_ := "t") -> String:
	var path := "user://%s.ocaddon" % name_
	var z := ZIPPacker.new()
	z.open(path)
	for f: String in files:
		z.start_file(f)
		z.write_file((files[f] if files[f] is String else JSON.stringify(files[f])).to_utf8_buffer())
		z.close_file()
	z.close()
	return path
func _wipe_addons() -> void: for a: Dictionary in Addons.installed(): Addons.uninstall(a.id)

func test_addon_examples() -> void:
	_wipe_addons()
	for f in ["ruby_frontier.ocaddon", "lucky_pig.ocaddon", "pastel_32.ocpack", "sharp_32.ocpack"]: eq(Addons.install("res://assets/examples/" + f), "", f)
	open_world({"addons": ["ruby_frontier", "lucky_pig"]})
	ok(Addons.active.size() == 2, "애드온 2개 활성")
	ok(Reg.missing_textures.is_empty(), "애드온 텍스처 %s" % str(Reg.missing_textures))
	for id in ["ruby_frontier:ruby_brick", "ruby_frontier:ruby_pick", "ruby_frontier:polisher", "ruby_frontier:bright_ruby"]: ok(Reg.items.has(id), "항목 " + id)
	eq(Reg.by_station.get("ruby_frontier:polisher", []).size(), 1, "전용 기계 조합법")
	ok(Reg.recipes.filter(func(r: Dictionary) -> bool: return r.id.begins_with("ruby_frontier")).size() == 6, "애드온 조합법 6개 전부 등록")
	ok(not Reg.icon_image("ruby_frontier:ruby_pick").is_invisible() if Reg.has_method("icon_image") else true, "아이콘")
	ok(sv.scripts.runners.size() == 1 and sv.scripts.errors.is_empty(), "스크립트 실행 %s" % str(sv.scripts.errors))
	ok(out.get(1, []).any(func(m: Array) -> bool: return m[0] == "chat" and str(m[1]).contains("어서 와")), "접속 인사")
	# machine from the add-on really runs
	var b := Vector3i(p.pos.floor()) + Vector3i(2, 1, 0)
	put(b, "ruby_frontier:polisher")
	stand(b - Vector3i(1, 0, 0))
	hold("")
	do(["use", b, Vector3i.UP, Vector3(b) + Vector3(.5, 1, .5)])
	eq(p.station, "box", "연마기 열기")
	var s: Array = sv.block_ents[b].s
	s[0] = Inv.make("ruby_frontier:ruby_dust", 2)
	s[1] = Inv.make("coal", 1)
	run(8)
	ok(s[-1] != null and s[-1].id == "ruby_frontier:bright_ruby", "연마 결과")
	# world generation uses the new biome and structure
	var bi := -1
	for i in Reg.biomes.size(): if Reg.biomes[i].id == "ruby_frontier:ruby_fields": bi = i
	var found := false
	for i in 30000:
		if sv.world.gen.biome_at(i * 37 % 20011 - 10000, i * 91 % 20021 - 10000) == bi: found = true; break
	ok(found, "바이옴 생성")
	var tmpl := false
	for gz in range(-20, 20): for gx in range(-20, 20): if sv.world.gen.landmark_in(gx, gz).get("kind", "") == "ruby_frontier:ruby_temple": tmpl = true
	ok(tmpl, "구조물 생성")
	var id: String = sv.store.dir.get_file()
	sv.save()
	# without the add-on its blocks stay as placeholders and return afterwards
	close_world()
	Addons.uninstall("ruby_frontier")
	open_world({}, "survival", id)
	eq(at(b), "ruby_frontier:polisher", "제거 후 블록 이름 보존")
	ok(Reg.blocks[sv.world.get_blockv(b)].name.contains("알 수 없는"), "임시 블록")
	close_world()
	eq(Addons.install("res://assets/examples/ruby_frontier.ocaddon"), "", "재설치")
	open_world({}, "survival", id)
	eq(Reg.blocks[sv.world.get_blockv(b)].name, "연마기", "재설치 후 복귀")
	close_world()
	_wipe_addons()
	Addons.apply([], [])

func test_addon_validation() -> void:
	var m := {"id": "bad_one", "name": "x", "version": "1.0.0"}
	var bad := {
		"매니페스트 없음": {"blocks.json": []}, "잘못된 id": {"manifest.json": m.merged({"id": "../x"}, true)}, "잘못된 버전": {"manifest.json": m.merged({"version": "1"}, true)},
		"미래 게임 버전": {"manifest.json": m.merged({"game_version": ">=99.0.0"}, true)}, "모르는 권한": {"manifest.json": m.merged({"permissions": ["os.exec"]}, true)},
		"깨진 JSON": {"manifest.json": m, "blocks.json": "{oops"}, "이름 없는 블록": {"manifest.json": m, "blocks.json": [{"id": "a"}]},
		"모르는 작업대": {"manifest.json": m, "recipes.json": [{"out": "stone", "in": {"dirt": 1}, "station": "nowhere"}]},
		"기계 조합 없음": {"manifest.json": m, "machines.json": {"z": {"name": "z"}}}, "바이옴 종류": {"manifest.json": m, "biomes.json": [{"id": "q", "name": "q", "kind": "moon"}]},
		"구조물 행 길이": {"manifest.json": m, "structures.json": [{"id": "s", "name": "s", "biomes": ["plains"], "key": {"#": "stone"}, "layers": [["##", "#"]]}]},
		"구조물 문자": {"manifest.json": m, "structures.json": [{"id": "s", "name": "s", "biomes": ["plains"], "key": {}, "layers": [["?"]]}]},
		"부품 없는 생물": {"manifest.json": m, "entities.json": [{"id": "e", "name": "e"}]}, "스크립트 문법": {"manifest.json": m, "scripts/a.ocs": "on x(e) { let }"}, "가짜 PNG": {"manifest.json": m, "textures/a.png": "nope"}}
	for k: String in bad: ok(Addons.install(_pack(bad[k])) != "", "거부해야 함: " + k)
	var f := FileAccess.open("user://junk.ocaddon", FileAccess.WRITE)
	f.store_string("not a zip")
	f.close()
	ok(Addons.install("user://junk.ocaddon") != "", "ZIP 아님")
	# dependency resolution
	var a := [{"id": "aa", "version": "1.0.0", "dependencies": {"bb": "^2.0.0"}}, {"id": "bb", "version": "2.3.0"}, {"id": "cc", "version": "1.0.0", "dependencies": {"dd": "*"}}, {"id": "dd", "version": "1.0.0", "dependencies": {"cc": "*"}}, {"id": "ee", "version": "1.0.0", "dependencies": {"bb": "<2.0.0"}}]
	eq(Addons.resolve(["aa"], a).order.map(func(x: Dictionary) -> String: return x.id), ["bb", "aa"], "의존성 순서")
	for q in ["cc", "ee", "zz"]: ok(not Addons.resolve([q], a).errors.is_empty(), "의존성 오류 " + q)

func test_script_sandbox() -> void:
	open_world({"type": "flat"})
	for src: String in ["on t(e) { OS.execute(1) }", "on t(e) { load_file(\"user://x\") }", "on t(e) { eval(\"1\") }", "on t(e) { while 1 == 1 { let a = 1 } }", "fn f() { return f() } on t(e) { f() }", "on t(e) { let s = \"aaaaaaaa\" while 1 == 1 { s = s + s } }", "on t(e) { give(e.player, \"stone\", 1) }", "on t(e) { set_block(1, 2, 3, \"stone\") }"]:
		var h := ScriptHost.new(sv)
		h.add("evil", src, ["chat"])
		var t := Time.get_ticks_msec()
		h.fire("t", {"player": p.name})
		ok(not h.errors.is_empty() and h.runners.is_empty(), "막아야 함: " + src)
		ok(Time.get_ticks_msec() - t < 500, "시간 제한: " + src)
	eq(total("stone"), 0, "권한 없는 지급 차단")
	var good := ScriptHost.new(sv)
	good.add("nice", "on t(e) { give(e.player, \"stone\", 3) store(\"n\", 7) }", ["player", "storage"])
	good.fire("t", {"player": p.name})
	eq([total("stone"), good.storage.nice.n, good.errors.size()], [3, 7, 0], "허용된 스크립트")

func test_world_bundle() -> void:
	eq(WorldStore.import_from("res://assets/examples/example_world.ocworld")[1], "", "예제 월드 가져오기")
	var ids := []
	for w: Dictionary in WorldStore.list(): if w.meta.name == "선돼지의 공방": ids.append(w.id); made.append(w.id)
	ok(not ids.is_empty(), "예제 월드 목록")
	if ids.is_empty(): return
	open_world({}, "survival", ids[0])
	ok(sv.block_ents.size() > 25, "예제 월드 기계·표지판 %d" % sv.block_ents.size())
	close_world()
	var st := WorldStore.create("묶음", "3", "survival")
	made.append(st.dir.get_file())
	eq(WorldStore.export_many([ids[0], st.dir.get_file()], "user://b.ocworlds"), OK, "묶어 내보내기")
	var before := WorldStore.list().size()
	var r := WorldStore.import_many("user://b.ocworlds")
	eq([r[0], r[1].size(), WorldStore.list().size()], [2, 0, before + 2], "묶음 가져오기")
	for w: Dictionary in WorldStore.list(): made.append(w.id)

func test_lighting() -> void:
	var b := flat()
	for x in range(-3, 4): for z in range(-3, 4): for y in range(0, 5): if maxi(absi(x), absi(z)) == 3 or y == 4: put(b + Vector3i(x, y, z), "stone")
	sv.world.pump(1)
	run(1)
	eq(sv.world.get_light(b.x, b.y + 1, b.z), 0, "밀폐된 방은 어두움")
	put(b + Vector3i(1, 0, 0), "torch")
	run(1)
	var l := sv.world.get_light(b.x, b.y, b.z) & 15
	ok(l >= 12, "횃불 옆 밝기 %d" % l)
	ok((sv.world.get_light(b.x - 2, b.y, b.z) & 15) < l, "거리에 따라 감소")
	put(b + Vector3i(1, 0, 0), "air")
	put(b + Vector3i(0, 4, 0), "air")
	run(1)
	eq(sv.world.get_light(b.x, b.y, b.z), 15 << 4, "천장 구멍으로 햇빛, 횃불 빛 제거")

# ------------------------------------------------------------------ world
func test_block_save_load() -> void:
	open_world({"type": "flat"}, "creative")
	var id: String = sv.store.dir.get_file()
	var b := Vector3i(p.pos.floor())
	b.y = 80
	var base := Vector2i(b.x >> 4, b.z >> 4)
	var n := 0
	for i in range(1, Reg.blocks.size()):
		sv.world.set_block(base.x * 16 + (n & 15), 40 + (n >> 8), base.y * 16 + ((n >> 4) & 15), i)
		n += 1
	var names := {}
	for i in n:
		var v := Vector3i(base.x * 16 + (i & 15), 40 + (i >> 8), base.y * 16 + ((i >> 4) & 15))
		names[v] = Reg.blocks[sv.world.get_blockv(v)].id
	eq(sv.save(), OK, "저장")
	open_world({}, "", id)
	var bad := 0
	var raw := WorldStore.unpack_blocks(WorldStore.open(id).get_chunk(base))
	for v: Vector3i in names: if Reg.blocks[raw[(v.y << 8) | ((v.z & 15) << 4) | (v.x & 15)]].id != names[v]: bad += 1
	eq(bad, 0, "블록 %d개 저장/불러오기" % n)

func test_generation_determinism() -> void:
	Addons.apply([], [])
	for t in ["normal", "flat", "sky", "islands", "amplified"]:
		var m := {"seed": 99, "type": t, "gen_version": 2, "worldgen": Reg.worldgen}
		var a := WorldGenerator.create(m)
		var c := WorldGenerator.create(m)
		for k: Vector2i in [Vector2i(0, 0), Vector2i(-31, 12)]: ok(a.generate(k.x, k.y).blocks == c.generate(k.x, k.y).blocks, "%s 결정성 %s" % [t, k])

func test_recovery_and_backup() -> void:
	open_world({"type": "flat"})
	var id: String = sv.store.dir.get_file()
	p.inv[5] = Inv.make("diamond" if Reg.items.has("diamond") else "stone", 7)
	sv.save()
	sv.save()
	close_world()
	var f := FileAccess.open(WorldStore.ROOT.path_join(id).path_join("players.dat"), FileAccess.READ_WRITE)
	f.seek(60)
	f.store_buffer(PackedByteArray([1, 2, 3, 4, 5, 6, 7]))
	f.close()
	var s := WorldStore.open(id)
	ok(s.read("players.dat") is Dictionary and s.recovered.has("players.dat"), "손상 파일 복구")
	ok(WorldStore.backup(id) != "", "백업")
	eq(WorldStore.restore(id, WorldStore.backups(id)[0]), "", "복원")
	ok(WorldStore.open(id) != null, "복원된 월드 열기")
	eq(WorldStore.export_to(id, "user://t.ocworld"), OK, "내보내기")
	var r := WorldStore.import_from("user://t.ocworld")
	eq(r[1], "", "가져오기")
	made.append(r[0])

func test_old_world_compat() -> void:
	open_world({"type": "normal", "meta": {"gen_version": 1}})
	ok(sv.world.gen is WorldGeneratorV1, "1세대 지형 생성기 사용")
	var k := Vector2i(int(p.pos.x) >> 4, int(p.pos.z) >> 4)
	ok(sv.world.chunks[k].blocks == sv.world.gen.generate(k.x, k.y).blocks or sv.world.chunks[k].modified, "지형 동일")
	sv.saved_players["old"] = {"name": "옛", "pos": p.pos, "yaw": 0.0, "hp": 11.0, "food": 9.0, "sat": 1.0, "xp": 40, "inv": [{"id": "stone", "n": 5, "d": 0}], "armor": [null, {"id": "iron_chestplate", "n": 1, "d": 4}, null, null], "cursor": null, "sel": 2, "mode": "survival", "spawn": null, "dead": false}
	var q := sv.join(2, "old", "옛", {}, 2)
	eq(q.inv[0].n, 5, "옛 인벤토리")
	eq(q.armor.size(), 6, "장비 칸 확장")
	eq(q.armor[1].id, "iron_chestplate", "옛 갑옷")
	sv.block_ents[Vector3i(1, 70, 1)] = {"t": "furnace", "s": [null, null, null], "burn": 0.0, "max": 1.0, "prog": 0.0}
	run(1)

func test_placement() -> void:
	var b := flat()
	stand(b + Vector3i(0, 0, 3))
	var floor_ := b + Vector3i.DOWN
	hold("oak_slab", 2)
	do(["use", floor_, Vector3i.UP, Vector3(floor_) + Vector3(.5, 1, .5)])
	do(["use", b, Vector3i.UP, Vector3(b) + Vector3(.5, .5, .5)])
	eq(Reg.blocks[sv.world.get_blockv(b)].state, 2, "반블록 합치기")
	hold("oak_door")
	do(["use", floor_ + Vector3i(2, 0, 0), Vector3i.UP, Vector3(floor_) + Vector3(2.5, 1, .5)])
	var d := b + Vector3i(2, 0, 0)
	ok(at(d) == "oak_door" and at(d + Vector3i.UP) == "oak_door", "문 두 칸")
	do(["use", d, Vector3i(0, 0, 1), Vector3(d)])
	ok(Placement.is_open(sv.world.get_blockv(d)) and Placement.is_open(sv.world.get_blockv(d + Vector3i.UP)), "문 열기")
	await yield_()
	sv.world.set_block(d.x, d.y + 1, d.z, 0)
	await yield_()
	eq(at(d), "air", "반쪽 문 제거")
	eq(total("oak_door"), 1, "문 1개만 떨어짐")
	hold("oak_log")
	do(["use", b, Vector3i(1, 0, 0), Vector3(b) + Vector3(1, .5, .5)])
	eq(Reg.blocks[sv.world.get_blockv(b + Vector3i(1, 0, 0))].state, 1, "통나무 가로 방향")
	hold("torch")
	do(["use", b + Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3(b) + Vector3(1.5, .5, 1)])
	eq(at(b + Vector3i(1, 0, 1)), "torch", "벽 횃불")
	hold("oak_planks", 3)
	do(["use", floor_ + Vector3i(0, 0, 3), Vector3i.UP, Vector3(b) + Vector3(.5, 0, 3.5)])
	eq(at(b + Vector3i(0, 0, 3)), "air", "자기 몸 속에 설치 금지")
	do(["use", floor_ + Vector3i(0, 0, 30), Vector3i.UP, Vector3(b)])
	eq(p.inv[0].n, 3, "먼 거리 설치 거부")

func test_break_and_tools() -> void:
	var b := flat()
	stand(b)
	var t := b + Vector3i(2, 0, 0)
	put(t, "stone")
	hold("iron_pickaxe")
	do(["break", t])
	eq(at(t), "stone", "채굴 시간 없이 부수기 거부")
	do(["dig", t])
	run(3)
	do(["break", t])
	eq(at(t), "air", "채굴")
	eq(total("cobble"), 1, "전리품")
	p.inv[0].e = {"silk": 1}
	put(t, "stone")
	do(["dig", t]); run(3); do(["break", t])
	eq(total("stone"), 1, "섬세한 손길")
	ok(Reg.break_time(Reg.bid("stone"), "iron_pickaxe", false, Reg.dig_bonus(5, 0)) < Reg.break_time(Reg.bid("stone"), "iron_pickaxe"), "효율")

# ------------------------------------------------------------------ inventory & crafting
func test_inventory_no_duplication() -> void:
	var b := flat()
	stand(b)
	put(b + Vector3i(1, 0, 0), "chest")
	put(b + Vector3i(-1, 0, 0), "workbench")
	put(b + Vector3i(0, 0, 2), "furnace")
	p.inv[0] = Inv.make("oak_log", 40)
	p.inv[9] = Inv.make("coal", 33)
	p.inv[12] = Inv.make("oak_log", 7)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var spots := [["use", b + Vector3i(1, 0, 0), Vector3i.UP, Vector3(b)], ["use", b + Vector3i(-1, 0, 0), Vector3i.UP, Vector3(b)], ["use", b + Vector3i(0, 0, 2), Vector3i.UP, Vector3(b)], ["close"]]
	for i in 6000:
		var w: String = ["inv", "inv", "box", "grid", "armor", "out"][r.randi() % 6]
		do(["click", w, r.randi_range(-2, 38), r.randi() % 2, r.randf() < .3])
		if i % 60 == 0: do(spots[r.randi() % 4])
		if total("oak_log") != 47 or total("coal") > 33: ok(false, "단계 %d %s 에서 수량 변화: 통나무 %d, 석탄 %d" % [i, w, total("oak_log"), total("coal")]); return
	do(["close"])
	eq(total("coal"), 33, "석탄 수량 보존")

func test_crafting_grid() -> void:
	var b := flat()
	stand(b)
	p.inv.fill(null)
	p.grid[0] = Inv.make("oak_log", 3)
	sv.send_inv(p)
	var res: Variant = last("inv")[5]
	eq(res.id if res else "", "oak_planks", "2×2 결과 미리보기")
	do(["click", "craft", 0, 0, true])
	eq(total("oak_log"), 0, "재료 소비")
	eq(total("oak_planks"), 12, "연속 제작")
	put(b + Vector3i(1, 0, 0), "workbench")
	do(["use", b + Vector3i(1, 0, 0), Vector3i.UP, Vector3(b)])
	eq(p.station, "workbench", "제작대 열기")
	var made_ := 0
	for r: Dictionary in Reg.recipes:
		if not r.station in ["hand", "workbench"]: continue
		p.inv.fill(null)
		p.grid.fill(null)
		for k: String in r["in"]:
			var id := k if not k.begins_with("#") else str(Reg.tags[k.substr(1)][0])
			var left := int(r["in"][k])
			while left > 0: Inv.add(p.inv, Inv.make(id, mini(left, Inv.cap(id)))); left -= Inv.cap(id)
		sv._fill_grid(p, r.id)
		var m := sv.grid_match(p)
		if not m.is_empty() and m.out != r.out and str(r["in"].keys()).contains("#") and m.out.begins_with(r.out + "_"): continue      # the exact variant wins over the generic one
		if m.is_empty() or m.out != r.out: _fails.append("격자 조합 불일치 %s → %s" % [r.id, m.get("out", "-")])
		else: made_ += 1
		if _fails.size() > 12: break
	ok(made_ > 900, "격자 조합 %d개" % made_)
	p.grid.fill(null)

func test_stations() -> void:
	var b := flat()
	stand(b)
	var seen := {}
	for bl: Dictionary in Reg.blocks:
		if bl.get("use", "") != "station" or bl.state != 0: continue
		var s: String = bl.station
		seen[s] = true
		put(b + Vector3i(1, 0, 0), bl.id)
		do(["use", b + Vector3i(1, 0, 0), Vector3i.UP, Vector3(b)])
		eq(sv.craft_station(p), s, bl.id + " 열기")
		var l: Array = Reg.by_station.get(s, [])
		if l.is_empty(): continue
		var r: Dictionary = l[0]
		p.inv.fill(null)
		for k: String in r["in"]: Inv.add(p.inv, Inv.make(k if not k.begins_with("#") else str(Reg.tags[k.substr(1)][0]), int(r["in"][k])))
		do(["craft", r.id, 1])
		ok(Inv.count(p.inv, r.out) >= int(r.count), "%s 제작 %s" % [s, r.id])
		do(["close"])
		p.inv.fill(null)
		do(["craft", r.id, 1])
		eq(Inv.count(p.inv, r.out), 0, s + " 없이 제작 거부")
	for r: Dictionary in Reg.recipes: ok(r.station in ["hand", "workbench"] or seen.has(r.station) or Reg.machines.values().any(func(m: Dictionary) -> bool: return m.get("recipes", []).has(r.station)) or Reg.machines.has(r.station), "작업대가 없는 조합 " + r.id)

func test_machines() -> void:
	var b := flat()
	for bl: Dictionary in Reg.blocks:
		if bl.state != 0 or not bl.get("use", "") in ["furnace", "machine"] or bl.id == "furnace_lit": continue
		var c := b + Vector3i(2, 0, 0)
		put(c, bl.id)
		var be := sv.machines.ensure(c)
		var kind := Machines.kind_of(be)
		var def := Machines.def_of(be)
		var rs := []
		for st: String in def.get("recipes", [kind]): for r: Dictionary in Reg.by_station.get(st, []): if not def.has("group") or r.get("group", "") == def.group: rs.append(r)
		ok(not rs.is_empty(), kind + " 조합 없음")
		if rs.is_empty(): continue
		var r: Dictionary = rs[0]
		var i := 0
		for k: String in r["in"]:
			be.s[i] = Inv.make(k if not k.begins_with("#") else str(Reg.tags[k.substr(1)][0]), int(r["in"][k]))
			i += 1
		if Machines.fuel_slot(be) >= 0: be.s[Machines.fuel_slot(be)] = Inv.make(def.fuel if def.fuel is String else "coal", 8)
		for t in 400: sv.machines.process(.5)
		var o: Variant = be.s[-1]
		ok(o != null and o.id == r.out and o.n == int(r.count), "%s: %s 결과 %s" % [kind, r.id, o])
		put(c, "air")
		for e: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(e)

func test_automation_and_signals() -> void:
	var b := flat()
	stand(b)
	# hopper: chest above -> hopper -> chest below
	put(b + Vector3i(3, 0, 0), "chest"); put(b + Vector3i(3, 1, 0), "hopper"); put(b + Vector3i(3, 2, 0), "chest")
	sv.machines.ensure(b + Vector3i(3, 2, 0)).s[4] = Inv.make("stone", 5)
	run(8)
	eq(Inv.count(sv.machines.ensure(b + Vector3i(3, 0, 0)).s, "stone"), 5, "깔때기 이동")
	eq(total("stone"), 5, "자동화 복제 없음")
	# lever -> wire -> lamp, door
	put(b + Vector3i(-3, 0, 0), "lever")
	for i in 3: put(b + Vector3i(-3, 0, 1 + i), "wire")
	put(b + Vector3i(-3, 0, 4), "lamp_white")
	put(b + Vector3i(-4, 0, 2), "oak_door"); put(b + Vector3i(-4, 1, 2), "oak_door", 8)
	run(.2)
	do(["use", b + Vector3i(-3, 0, 0), Vector3i.UP, Vector3(b)])
	run(.2)
	ok(Placement.is_lit(sv.world.get_blockv(b + Vector3i(-3, 0, 4))), "신호로 조명 켜기")
	ok(Placement.is_open(sv.world.get_blockv(b + Vector3i(-4, 1, 2))), "신호로 문 열기")
	do(["use", b + Vector3i(-3, 0, 0), Vector3i.UP, Vector3(b)])
	run(.2)
	ok(not Placement.is_lit(sv.world.get_blockv(b + Vector3i(-3, 0, 4))), "신호 끄기")
	# button releases, dropper drops
	put(b + Vector3i(0, 0, -3), "oak_button"); put(b + Vector3i(0, 0, -4), "dropper")
	sv.machines.ensure(b + Vector3i(0, 0, -4)).s[0] = Inv.make("bone", 3)
	do(["use", b + Vector3i(0, 0, -3), Vector3i.UP, Vector3(b)])
	run(2)
	eq(Inv.count(sv.machines.ensure(b + Vector3i(0, 0, -4)).s, "bone"), 2, "투하기 1회 작동")
	ok(Reg.blocks[sv.world.get_blockv(b + Vector3i(0, 0, -3))].state < 6, "버튼 복귀")
	eq(total("bone"), 3, "투하기 복제 없음")
	# inverter
	put(b + Vector3i(4, 0, 4), "signal_inverter")
	run(.6)
	ok(Placement.is_lit(sv.world.get_blockv(b + Vector3i(4, 0, 4))), "반전기 기본 켜짐")
	# harvester
	put(b + Vector3i(6, 0, -2), "harvester")
	var f := sv.machines.front(b + Vector3i(6, 0, -2))
	var c := b + Vector3i(6, 0, -2) + f * 3
	put(c + Vector3i.DOWN, "farmland")
	var crop := ""
	for bl: Dictionary in Reg.blocks: if bl.has("src") and bl.src.has("stages") and bl.get("soil", "") == "farmland" and not bl.src.has("stem"): crop = bl.base; break
	put(c, crop, int(Reg.blocks[Reg.bid(crop)].src.stages) - 1)
	run(2)
	ok(sv.machines.ensure(b + Vector3i(6, 0, -2)).s.any(func(s: Variant) -> bool: return s != null), "수확기 (%s)" % crop)
	ok(not Reg.is_ripe(sv.world.get_blockv(c)), "작물 되심기")

func test_farming() -> void:
	var b := flat()
	stand(b)
	var g := b + Vector3i(2, -1, 0)
	put(g, "dirt")
	hold("iron_hoe")
	do(["use", g, Vector3i.UP, Vector3(g)])
	eq(at(g), "farmland", "밭 갈기")
	var n := 0
	for id in Reg.item_order:
		var it := Reg.item(id)
		if not it.has("places") or not Reg.block_ids.has(it.places) or Reg.blocks[Reg.bid(it.places)].get("soil", "") != "farmland": continue
		put(g + Vector3i.UP, "air")
		hold(id, 2)
		do(["use", g, Vector3i.UP, Vector3(g) + Vector3(.5, 1, .5)])
		var pid := sv.world.get_blockv(g + Vector3i.UP)
		if pid == 0: _fails.append(id + " 심기 실패"); continue
		var c := g + Vector3i.UP
		for i in 12:
			if not sv.growth.has(c): break
			sv.growth.erase(c)
			sv._grow(c)
		ok(Reg.is_ripe(sv.world.get_blockv(c)) or Reg.blocks[pid].src.has("stem"), id + " 다 자라지 않음: " + Reg.blocks[sv.world.get_blockv(c)].id)
		n += 1
	ok(n >= 12, "작물 %d종" % n)

func test_consumables_effects() -> void:
	var b := flat()
	stand(b)
	p.food = 5
	for id in Reg.item_order:
		var it := Reg.item(id)
		if not (it.has("food") or it.has("heal")) or it.has("throw"): continue
		hold(id, 1)
		p.food = 5; p.hp = 20; p.fx.clear()
		do(["eat"])
		if p.inv[0] != null and p.inv[0].id == id: _fails.append(id + " 소비 안 됨")
		if it.has("effect") and not it.effect[0] in Fx.INSTANT and not p.fx.has(it.effect[0]): _fails.append(id + " 효과 없음")
		if _fails.size() > 10: return
	p.fx.clear()
	p.hp = 10
	sv.fx.apply(p, "regen", 6, 1)
	p.food = 10
	run(4)
	ok(p.hp > 11, "재생 %f" % p.hp)
	sv.fx.apply(p, "poison", 5)
	run(6)
	ok(not p.fx.has("poison"), "효과 만료")
	p.armor[4] = Inv.make(Reg.item_order.filter(func(i: String) -> bool: return int(Reg.item(i).get("armor_slot", -1)) == 4 and Reg.item(i).has("passive"))[0])
	sv.fx.refresh_passive(p)
	ok(not p.pas.is_empty(), "장신구 지속 효과")

func test_combat_gear() -> void:
	var b := flat()
	stand(b)
	var e := sv.mobs.spawn("shade", Vector3(b) + Vector3(2.5, 0, .5))
	hold("iron_sword")
	var hp := e.hp
	do(["attack", e.id])
	ok(e.hp < hp, "근접 공격")
	var d1 := hp - e.hp
	var e2 := sv.mobs.spawn("shade", Vector3(b) + Vector3(2.5, 0, .5))
	p.inv[0].e = {"sharp": 5}
	do(["attack", e2.id])
	ok(hp - e2.hp > d1 or not sv.mobs.list.has(e2.id), "예리 각인")
	for q: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(q)
	# every ranged weapon, thrown item and staff
	for id in Reg.item_order:
		var it := Reg.item(id)
		if not (it.get("bow", false) or it.has("throw") or it.has("staff")): continue
		hold(id, 1)
		p.inv[1] = Inv.make("arrow", 5)
		var n := sv.mobs.list.size()
		if it.get("bow", false): do(["shoot", 1.0])
		else: do(["use_air"])
		ok(sv.mobs.list.size() > n or it.get("staff", "") == "heal", id + " 발사 안 됨")
		for q: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(q)
	for id in Reg.item_order:
		if not Reg.item(id).has("ammo"): continue
		var t := sv.mobs.spawn("cow", Vector3(b) + Vector3(.5, 0, -4))
		hold("bow")
		p.inv[1] = Inv.make(id, 1)
		p.yaw = 0; p.pitch = -.12
		t.hp = 10
		do(["shoot", 1.0])
		run(1)
		ok(not sv.mobs.list.has(t.id) or t.hp < 10 or not t.fx.is_empty() or p.pos.distance_to(Vector3(b)) > 2, id + " 명중 효과 없음")
		for q: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(q)
		stand(b)
	# shield
	p.hp = 20; p.armor.fill(null)
	sv.hurt(p, 10, "", Vector3(0, 0, 5))
	var raw := 20 - p.hp
	p.hp = 20; p.hurt_cd = 0
	hold("iron_shield")
	sv.handle(1, ["move", p.pos, 0.0, 0.0, 8])
	sv.hurt(p, 10, "", Vector3(0, 0, 5))
	ok(20 - p.hp < raw, "방패 방어 %f/%f" % [20 - p.hp, raw])

func test_anvil_altar() -> void:
	var b := flat()
	stand(b)
	p.xp = 5000
	put(b + Vector3i(1, 0, 0), "anvil"); put(b + Vector3i(-1, 0, 0), "altar")
	hold("iron_sword")
	p.inv[0].d = 100
	p.inv[1] = Inv.make("tome_sharp_1")
	p.inv[2] = Inv.make(Reg.item("iron_sword").mat, 3)
	do(["station", "engrave", 0, 1, ""])
	ok(not p.inv[0].has("e"), "모루 없이 각인 거부")
	do(["use", b + Vector3i(1, 0, 0), Vector3i.UP, Vector3(b)])
	do(["station", "engrave", 0, 1, ""])
	eq(Inv.eng(p.inv[0], "sharp"), 1, "각인")
	do(["station", "repair", 0, 0, ""])
	ok(p.inv[0].d < 100, "수리")
	do(["station", "rename", 0, 0, "불꽃 검"])
	eq(p.inv[0].get("nm"), "불꽃 검", "이름")
	do(["close"])
	p.sel = 8
	do(["use", b + Vector3i(-1, 0, 0), Vector3i.UP, Vector3(b)])
	p.inv[3] = Inv.make("iron_pickaxe")
	p.inv[4] = Inv.make("amethyst_dust", 6)
	do(["station", "random", 3, 0, ""])
	ok(p.inv[3].has("e"), "제단 각인")
	var id: String = sv.store.dir.get_file()
	open_world({}, "", id)
	eq(p.inv[0].get("nm"), "불꽃 검", "이름 저장")
	eq(Inv.eng(p.inv[0], "sharp"), 1, "각인 저장")

# ------------------------------------------------------------------ creatures
func test_all_creatures() -> void:
	var b := flat()
	sv.difficulty = 3
	sv.time = .7
	for id: String in Reg.entities:
		for x in range(-7, 8): for z in range(-7, 8): put(b + Vector3i(x, -1, z), "stone"); put(b + Vector3i(x, 0, z), "air")   # explosions damage the arena
		stand(b)
		p.dead = false; p.hp = 1000; p.food = 20; p.fx.clear()
		var d: Dictionary = Reg.entities[id]
		var e := sv.mobs.spawn(id, Vector3(b) + Vector3(4.5, 1.5 if d.get("flies", false) else 0.0, .5))
		run(2.5)
		if e.hp > 0 and sv.mobs.list.has(e.id) and not is_finite(e.pos.length()): _fails.append(id + " 위치 오류")
		if d.get("hostile", false) and not d.get("phases", false) and p.hp >= 1000: run(14)
		if d.get("hostile", false) and p.hp >= 1000 and not d.get("in_water", false) and d.get("kind", "") != "aquatic": _fails.append(id + " 공격하지 않음")
		if sv.mobs.list.has(e.id):
			e.hurt_t = 0
			e.baby = 0
			sv.mobs.damage(e, 99999, Vector3.ZERO, 1)
			ok(not sv.mobs.list.has(e.id), id + " 처치 안 됨")
		for q: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(q)

func test_husbandry() -> void:
	var b := flat()
	stand(b)
	var bred := 0
	for id: String in Reg.entities:
		var d: Dictionary = Reg.entities[id]
		if not d.has("food") or d.get("kind", "") == "aquatic": continue
		var x := sv.mobs.spawn(id, Vector3(b) + Vector3(1.8, .1, .5))
		var y := sv.mobs.spawn(id, Vector3(b) + Vector3(1.8, .1, 1.8))
		if d.food == d.get("tame", ""): x.owner = "u1"; y.owner = "u1"
		p.yaw = PI
		hold(d.food, 4)
		do(["use_ent", x.id]); do(["use_ent", y.id])
		hold("")
		run(8)
		if sv.mobs.list.values().any(func(e: Mobs.Ent) -> bool: return e.type == id and e.baby > 0): bred += 1
		else: _fails.append(id + " 번식 실패")
		for q: Mobs.Ent in sv.mobs.list.values(): sv.mobs.remove(q)
	ok(bred > 5, "번식 %d종" % bred)
	var h := sv.mobs.spawn("horse", Vector3(b) + Vector3(2, 0, .5))
	for i in 40:
		if h.owner != "": break
		hold(Reg.entities.horse.tame)
		do(["use_ent", h.id])
	eq(h.owner, "u1", "말 길들이기")
	hold("")
	do(["use_ent", h.id])
	eq(p.mount, h.id, "말 타기")
	do(["dismount"])
	eq(p.mount, 0, "내리기")
	var saved := sv.mobs.save()
	ok(saved.any(func(s: Dictionary) -> bool: return s.get("o", "") == "u1"), "길들인 동물 저장")

func test_fishing_trading_misc() -> void:
	var b := flat()
	stand(b)
	for x in range(-2, 3): for z in range(-6, -2): put(b + Vector3i(x, -1, z), "water")
	hold("fishing_rod")
	p.yaw = 0; p.pitch = -.5
	var got := 0
	for t in 6:
		do(["use_air"])
		ok(sv.mobs.list.has(p.bobber), "찌 던지기")
		for i in 1200:
			sv.tick()
			var e: Mobs.Ent = sv.mobs.list.get(p.bobber)
			if e == null: break
			if e.bite > 0: do(["use_air"]); got += 1; break
		run(2)
	ok(got >= 4, "낚시 입질 %d" % got)
	var v := sv.mobs.spawn("villager", Vector3(b) + Vector3(2, 0, .5))
	hold("wheat", 40)
	do(["use_ent", v.id])
	eq(p.station, "trade", "거래 창")
	do(["trade", 0]); do(["trade", 0]); do(["trade", 0])
	eq(Inv.count(p.inv, "ancient_coin"), 2, "거래 결과")
	eq(Inv.count(p.inv, "wheat"), 0, "거래 대가")
	do(["close"])
	# waypoint, sign, seat, elevator, sort
	put(b + Vector3i(1, 0, 2), "waypoint"); put(b + Vector3i(-2, 0, 2), "waypoint")
	do(["use", b + Vector3i(1, 0, 2), Vector3i.UP, Vector3(b)]); do(["close"])
	do(["use", b + Vector3i(-2, 0, 2), Vector3i.UP, Vector3(b)])
	do(["warp", 0])
	ok(p.pos.distance_to(Vector3(b) + Vector3(1.5, 1, 2.5)) < .5, "이정표 이동")
	stand(b)
	put(b + Vector3i(2, 0, 1), "oak_sign")
	do(["sign", b + Vector3i(2, 0, 1), "안녕"])
	eq(last("sign")[2] if last("sign") else "", "안녕", "표지판")
	put(b + Vector3i(2, 0, -1), "oak_chair")
	hold("")
	do(["use", b + Vector3i(2, 0, -1), Vector3i.UP, Vector3(b)])
	eq(p.mount, -1, "의자 앉기")
	do(["dismount"])
	stand(b)
	put(b + Vector3i.DOWN, "elevator"); put(b + Vector3i(0, 5, 0), "elevator")
	do(["elev", 1])
	eq(int(p.pos.y), b.y + 6, "승강기")
	# all creative screens / interactive blocks accept a click without errors
	for bl: Dictionary in Reg.blocks:
		if bl.has("use") and bl.state == 0 and bl.use != "bed":
			stand(b)
			put(b + Vector3i(1, 0, -1), bl.id)
			do(["use", b + Vector3i(1, 0, -1), Vector3i.UP, Vector3(b)])
			do(["dismount"]); do(["close"])

func test_sky_world() -> void:
	open_world({"type": "sky"})
	p.pos = Vector3(8.5, 66, 8.5)
	wait_area(p.pos)
	var c := Vector3i(8, 64, 8)
	var kinds := {}
	hold("iron_pickaxe")
	for i in 70:
		kinds[at(c)] = true
		do(["dig", c]); run(4); do(["break", c])
		await yield_()
		p.pos = Vector3(8.5, 65.1, 8.5)
	ok(kinds.size() >= 5, "한 블록 하늘섬 블록 종류 %d" % kinds.size())
	ok(int(sv.store.meta.sky_count) >= 60, "진행 횟수 %s" % sv.store.meta.get("sky_count"))

func test_message_fuzz() -> void:
	flat()
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var q := sv.join(7, "fuzz", "공격자", {}, 2)
	var keys := GameServer.SIG.keys()
	for i in 4000:
		var k: String = keys[r.randi() % keys.size()]
		if k == "chat": continue
		var m := [k]
		for t: int in GameServer.SIG[k]:
			match t:
				TYPE_INT: m.append([-1, 0, 5, 1 << 40, -(1 << 40)][r.randi() % 5])
				TYPE_FLOAT: m.append([0.0, NAN, INF, -1e9][r.randi() % 4])
				TYPE_STRING: m.append(["", "inv", "box", "../../x", "stone", "a".repeat(400)][r.randi() % 6])
				TYPE_BOOL: m.append(r.randi() % 2 == 0)
				TYPE_VECTOR3: m.append([Vector3.ZERO, Vector3(NAN, 0, 0), Vector3(1e9, 1e9, 1e9), q.pos][r.randi() % 4])
				TYPE_VECTOR3I: m.append([Vector3i.ZERO, Vector3i(1 << 30, -5, 9), Vector3i(q.pos.floor()) + Vector3i(r.randi_range(-3, 3), r.randi_range(-3, 3), r.randi_range(-3, 3))][r.randi() % 3])
		if r.randf() < .1: m.append(null)
		sv.handle(7, m)
		if i % 100 == 0: sv.tick()
	sv.handle(7, ["creative", "obsidian", 3])
	ok(q.inv[2] == null or q.inv[2].id != "obsidian", "생존 모드의 크리에이티브 요청 거부")
	ok(at(Vector3i(p.pos.floor()) + Vector3i(0, -1, 0)) != "", "월드 유지")

## Natural blocks that normally drop something else must still be obtainable in survival.
func test_survival_sources() -> void:
	var tools := ["shears"]
	for t: String in ["pickaxe", "axe", "shovel", "hoe"]:
		var best := ""
		for i: String in Reg.items: if Reg.items[i].get("tool", "") == t and (best == "" or int(Reg.items[i].tier) > int(Reg.items[best].tier)): best = i
		tools.append(best)
	var r := RandomNumberGenerator.new()
	var bad := []
	var n := 0
	for id: String in Reg.block_ids:
		var b: Dictionary = Reg.blocks[Reg.bid(id)]
		if b.get("hidden", false) or b.base != id or not Reg.items.has(id) or b.get("category", "자연") != "자연" or b.get("creative", false): continue
		n += 1
		var got := false
		for t: String in tools:
			for silk in [false, true]:
				for d: Dictionary in Reg.block_drops(Reg.bid(id), t, r, 0, silk): got = got or d.id == id
		if not got and not Reg.recipes.any(func(q: Dictionary) -> bool: return q.out == id): bad.append(id)
	ok(n > 100 and bad.is_empty(), "채집할 수 없는 자연 블록 (%d종 검사): %s" % [n, bad])

## Bunched packets are accepted, flooding is not.
func test_use_rate_limit() -> void:
	open_world({"type": "flat"})
	p.mode = "creative"
	p.inv[0] = Inv.make("stone", 64)
	p.sel = 0
	var f := Vector3i(p.pos.floor()) + Vector3i(2, -1, -2)
	var n := func() -> int:
		var c := 0
		for i in 9: if at(f + Vector3i(i % 3, 1, i / 3)) == "stone": c += 1
		return c
	for i in 20: sv.tick()
	for i in 9: sv.world.set_block(f.x + i % 3, f.y + 1, f.z + i / 3, 0)
	for i in 9: sv.handle(p.pid, ["use", f + Vector3i(i % 3, 0, i / 3), Vector3i.UP, Vector3(f) + Vector3(.5, 1, .5)])
	eq(n.call(), 4, "한꺼번에 온 요청은 4개까지")

func test_claim_old_player() -> void:
	open_world({"type": "flat"})
	sv.kick_cb = func(pid: int, _r: String) -> void: sv.leave(pid)
	var q := sv.join(7, "old_id", "친구", {}, 2)
	Inv.add(q.inv, Inv.make("iron_ingot", 9))
	sv.store.meta.ops.append("old_id")
	sv.leave(7)
	q = sv.join(8, "new_id", "친구", {}, 2)
	eq(q.inv.count(null), 36, "새 신원은 빈손")
	sv.handle(8, ["chat", "/이어받기 친구"])
	ok(sv.players.has(8), "관리자가 아니면 거부")
	sv.handle(1, ["chat", "/이어받기 친구"])
	ok(not sv.players.has(8) and not sv.saved_players.has("old_id") and not sv.saved_players.has("claimed"), "옮기고 재접속 요청")
	q = sv.join(9, "new_id", "친구", {}, 2)
	eq(q.inv[0].n if q.inv[0] != null else 0, 9, "인벤토리 이어받기")
	ok(not sv.is_op(q), "관리자 권한은 옮기지 않음")

func test_skins() -> void:
	var c := SkinEditor.clean({"skin": "zzz", "hair": 5, "style": "../x", "extra": "pig", "junk": "a".repeat(9999)})
	eq(c.skin, "d8a880", "잘못된 색")
	eq(c.style, "short", "잘못된 모양")
	eq(c.extra, "pig", "올바른 값 유지")
	ok(not c.has("junk"), "모르는 항목 제거")
	for st: String in SkinEditor.CHOICES[0][2].values(): for ex: String in SkinEditor.CHOICES[2][2].values():
		for helm in ["", "iron_helmet"]:
			var m := Node3D.new()
			EntityViews.build_parts(m, EntityViews.player_parts({"style": st, "extra": ex}, [helm, "", "", "", "", ""]), {}, null, [])
			ok(m.get_child_count() > 0, "모델 %s %s" % [st, ex])
			m.free()

func test_performance_budget() -> void:
	open_world({"seed": "77"})
	sv.rules.mobs = true
	sv.time = .6
	var t := Time.get_ticks_usec()
	for i in 600: sv.tick()
	var ms := (Time.get_ticks_usec() - t) / 600000.0
	print("     서버 틱 평균 %.2f ms, 생물 %d" % [ms, sv.mobs.list.size()])
	ok(ms < 25, "서버 틱 %.1f ms" % ms)
