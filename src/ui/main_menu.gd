class_name MainMenu
extends Node3D
## Title screen over a live, slowly turning voxel landscape.

var ui := CanvasLayer.new()
var root := Control.new()
var _world := World.new()
var _rend := WorldRenderer.new()
var _sky := SkyView.new()
var _cam := Camera3D.new()
var _focus := Vector3.ZERO
var _t := 0.0
var _page: Control
var _rooms := {}
var _room_box: VBoxContainer
var _refresh := Callable()

func _ready() -> void:
	name = "Menu"
	Addons.apply([], [])
	_world.gen = WorldGenerator.new(20240, Reg.worldgen)
	add_child(_world)
	add_child(_rend)
	_rend.setup(_world)
	_rend.view = 4 if not OS.has_feature("web") else 3
	_sky.renderer = _rend
	add_child(_sky)
	add_child(_cam)
	_cam.make_current()
	var sp: Vector3i = _world.gen.find_spawn()
	_focus = Vector3(sp) + Vector3(0, 16, 0)
	_world.tickets = [[Vector2i(sp.x >> 4, sp.z >> 4), _rend.view + 1]]
	_rend.center = Vector2i(sp.x >> 4, sp.z >> 4)
	add_child(ui)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Kit.theme()
	ui.add_child(root)
	Net.room_found.connect(_on_room)
	home()
	print("[OC] menu ready, %d ms" % Time.get_ticks_msec())

func close() -> void:
	Net.listen(false)
	_world.close()
	queue_free()

func _process(dt: float) -> void:
	_t += dt
	var a := _t * .035
	_cam.position = _focus + Vector3(cos(a) * 14, 5, sin(a) * 14)
	_cam.rotation = Vector3(-.32, -a - PI / 2 + PI * .9, 0)
	_sky.update(dt, _cam.position, .07, "clear", _rend.view, 0, false, false)

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _page and _page.name == "Home": get_tree().quit()
		else: home()

func _show(p: Control) -> void:
	if _page: _page.queue_free()
	_page = p
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(p)
	Net.listen(false)
	_room_box = null

# ------------------------------------------------------------------ home
func home() -> void:
	var c := Control.new()
	c.name = "Home"
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show(c)
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(.06, .03, .12, .85))
	g.gradient.set_color(1, Color(.06, .03, .12, 0))
	g.fill_to = Vector2(1, 0)
	shade.texture = g
	shade.anchor_bottom = 1
	shade.anchor_right = .55
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c.add_child(shade)
	var v := VBoxContainer.new()
	v.anchor_bottom = 1
	v.offset_left = 60
	v.offset_right = 470
	v.offset_top = 24
	v.offset_bottom = -20
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(v)
	var ic := TextureRect.new()
	ic.texture = load("res://assets/icon.png")
	ic.custom_minimum_size = Vector2(92, 92)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_child(Kit.label("OBSIDIAN CRAFT", 38, Color.WHITE))
	tv.add_child(Kit.label("옵시디언 크래프트  ·  BY 선돼지", 18, Color("c9adff")))
	v.add_child(Kit.row([ic, tv]))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	for e: Array in [["플레이", worlds], ["새로운 월드", new_world], ["멀티플레이", multiplayer_page], ["서버", servers], ["애드온", addons_page.bind(false)], ["리소스팩", addons_page.bind(true)], ["설정", App.show_settings], ["제작진", credits]]:
		var b := Kit.button(e[0], e[1])
		b.custom_minimum_size = Vector2(340, 48)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		v.add_child(b)
	var ver := Kit.label("v%s · %s" % [Addons.GAME_VERSION, Settings.g("name")], 14, Kit.DIM)
	v.add_child(ver)

func _panel(title: String, w := 860.0) -> VBoxContainer:
	var m := Kit.modal(title, w, 0, .45)
	_show(m[0])
	return m[1]
func _list_height() -> float: return clampf(root.size.y - 250, 180, 460)
static func ago(t: int) -> String:
	if t == 0: return "-"
	return Time.get_datetime_string_from_unix_time(t + Time.get_time_zone_from_system().bias * 60, true).left(16)

# ------------------------------------------------------------------ worlds
const MODES := {"survival": "생존", "creative": "크리에이티브", "adventure": "모험"}
func worlds() -> void:
	var v := _panel("월드 선택")
	var s := Kit.scroll(_list_height())
	v.add_child(s[0])
	var list := WorldStore.list()
	if list.is_empty(): s[1].add_child(Kit.label("아직 월드가 없습니다. '새로운 월드'를 만들어 보세요!", 18, Kit.DIM))
	for w: Dictionary in list:
		var m: Dictionary = w.meta
		var t := TextureRect.new()
		t.custom_minimum_size = Vector2(128, 72)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var tp := WorldStore.ROOT.path_join(w.id).path_join("thumb.png")
		var im := Image.load_from_file(tp) if FileAccess.file_exists(tp) else null
		t.texture = ImageTexture.create_from_image(im) if im else load("res://assets/icon.png")
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if im else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		info.add_child(Kit.label(m.name, 20))
		if m.get("broken", false): info.add_child(Kit.label("손상된 월드 — 백업에서 복구할 수 있습니다", 14, Kit.WARN))
		else:
			info.add_child(Kit.label("%s · %d일차 · 시드 %s" % [MODES.get(m.mode, m.mode), m.day, str(m.seed)], 14, Kit.DIM))
			info.add_child(Kit.label("마지막 플레이 %s%s" % [ago(m.played), " · 애드온 %d" % m.addons.size() if m.addons.size() > 0 else ""], 13, Kit.DIM))
		var play := Kit.button("플레이", App.start_world.bind(w.id), 100)
		play.disabled = m.get("broken", false)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", Kit.box(Color("150e26"), Color("3c2a68"), 1, 8))
		pc.add_child(Kit.row([t, info, play, Kit.button("관리", manage.bind(w), 80)]))
		s[1].add_child(pc)
	v.add_child(Kit.row([Kit.button("새로운 월드", new_world), Kit.button("월드 가져오기", _import_world), Kit.button("여러 월드 내보내기", _export_many), Kit.button("예제 월드", _example_world), Kit.spacer(), Kit.button("뒤로", home)]))

func _import_world() -> void:
	App.pick_file("월드 가져오기", PackedStringArray(["*.ocworld", "*.ocworlds"]), func(p: String) -> void:
		var e := import_any(p)
		worlds()
		App.dialog("월드 가져오기", e))
static func import_any(p: String) -> String:
	if p.ends_with(".ocworlds"):
		var r := WorldStore.import_many(p)
		return "월드 %d개를 가져왔습니다.%s" % [r[0], "" if r[1].is_empty() else "\n\n실패:\n" + "\n".join(r[1])]
	var r := WorldStore.import_from(p)
	return r[1] if r[1] != "" else "월드를 가져왔습니다."
func _example_world() -> void:
	App.dialog("예제 월드", import_any("res://assets/examples/example_world.ocworld"))
	worlds()
func _export_many() -> void:
	var m := App.modal("여러 월드 내보내기", 520)
	var s := Kit.scroll(280)
	m[1].add_child(Kit.label("선택한 월드를 하나의 .ocworlds 파일로 묶습니다.", 15, Kit.DIM))
	m[1].add_child(s[0])
	var sel := {}
	for w: Dictionary in WorldStore.list():
		if w.meta.get("broken", false): continue
		sel[w.id] = true
		var c := CheckBox.new()
		c.text = w.meta.name
		c.button_pressed = true
		c.toggled.connect(func(on: bool) -> void:
			if on: sel[w.id] = true
			else: sel.erase(w.id))
		s[1].add_child(c)
	var ad := CheckBox.new()
	ad.text = "월드에 쓰인 애드온도 함께 저장"
	ad.button_pressed = true
	m[1].add_child(ad)
	m[1].add_child(Kit.row([Kit.button("내보내기", func() -> void:
		var tmp := "user://export.ocworlds"
		var e := WorldStore.export_many(sel.keys(), tmp, ad.button_pressed) if not sel.is_empty() else ERR_INVALID_PARAMETER
		m[0].queue_free()
		if e == OK: App.save_file("obsidian_worlds.ocworlds", tmp)
		else: App.dialog("내보내기 실패", "저장 공간이 부족하거나 선택한 월드가 없습니다.")), Kit.button("취소", m[0].queue_free)]))

func manage(w: Dictionary) -> void:
	var m := App.modal("월드 관리 — " + w.meta.name, 560)
	var v: VBoxContainer = m[1]
	var done := func() -> void: m[0].queue_free(); worlds()
	var broken: bool = w.meta.get("broken", false)
	if not broken:
		var n := Kit.edit("월드 이름", w.meta.name, 32)
		v.add_child(Kit.row([n, Kit.button("이름 변경", func() -> void: if n.text.strip_edges() != "": WorldStore.rename(w.id, n.text.strip_edges()); done.call())]))
		v.add_child(Kit.button("애드온 설정", func() -> void: m[0].queue_free(); world_addons(w)))
		v.add_child(Kit.button("지금 백업", func() -> void:
			var p := WorldStore.backup(w.id)
			App.dialog("백업", "백업을 만들었습니다." if p != "" else "백업에 실패했습니다.")
			done.call()))
		v.add_child(Kit.button("파일로 내보내기 (.ocworld)", func() -> void:
			var tmp := "user://export.ocworld"
			if WorldStore.export_to(w.id, tmp) == OK: App.save_file((w.meta.name as String).validate_filename() + ".ocworld", tmp)))
	var bs := WorldStore.backups(w.id)
	v.add_child(Kit.label("백업 (최근 5개까지 보관)" if not bs.is_empty() else "백업 없음", 15, Kit.DIM))
	for b: String in bs:
		v.add_child(Kit.row([Kit.label(b.get_basename().replace("T", " "), 15), Kit.spacer(), Kit.button("복원", func() -> void:
			App.confirm("백업 복원", "현재 월드를 이 백업으로 덮어씁니다. 계속할까요?", "복원", func() -> void:
				var e := WorldStore.restore(w.id, b)
				App.dialog("복원", "복원했습니다." if e == "" else e)
				done.call()))]))
	v.add_child(Kit.button("월드 삭제", func() -> void:
		App.confirm("월드 삭제", "'%s' 월드를 삭제합니다.\n이 작업은 되돌릴 수 없습니다." % w.meta.name, "삭제", func() -> void: WorldStore.delete(w.id); done.call())))
	v.add_child(Kit.button("닫기", m[0].queue_free))

func world_addons(w: Dictionary) -> void:
	var m := App.modal("월드 애드온 — " + w.meta.name, 600)
	var sel := {}
	for a: String in w.meta.addons: sel[a] = true
	_addon_checks(m[1], sel)
	m[1].add_child(Kit.label("애드온을 끄면 그 블록은 '알 수 없는 블록'으로 보존되며 다시 켜면 돌아옵니다. 변경 전에 자동으로 백업합니다.", 14, Kit.DIM, true))
	m[1].add_child(Kit.row([Kit.button("저장", func() -> void:
		var r := Addons.resolve(sel.keys(), Addons.installed())
		if not r.errors.is_empty(): return App.dialog("의존성 문제", "\n".join(r.errors))
		var st := WorldStore.open(w.id)
		if st == null: return
		WorldStore.backup(w.id)
		st.meta.addons = r.order.map(func(x: Dictionary) -> String: return x.id)
		st.write("level.dat", st.meta)
		m[0].queue_free()
		worlds()), Kit.button("취소", m[0].queue_free)]))

func _addon_checks(v: VBoxContainer, sel: Dictionary) -> void:
	var inst := Addons.installed()
	if inst.is_empty(): v.add_child(Kit.label("설치된 애드온이 없습니다.", 15, Kit.DIM))
	for a: Dictionary in inst:
		var c := CheckBox.new()
		c.text = "%s %s" % [a.name, a.get("version", "")]
		c.button_pressed = sel.has(a.id)
		c.disabled = a.error != ""
		c.toggled.connect(func(on: bool) -> void:
			if on: sel[a.id] = true
			else: sel.erase(a.id))
		v.add_child(c)

## Seeds verified by tools (src/tests/seed_scan.gd): [name, seed, type index, what is near the start]
func seeds(sd: LineEdit, type: OptionButton, n: LineEdit) -> void:
	var m := App.modal("추천 시드", 640)
	var s := Kit.scroll(360)
	m[1].add_child(s[0])
	for e: Dictionary in Reg.read_json("res://data/seeds.json"):
		var l := VBoxContainer.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(Kit.label(e.name, 18))
		l.add_child(Kit.label("%s  ·  시드 %s" % [e.desc, str(e.seed)], 13, Kit.DIM, true))
		s[1].add_child(Kit.row([l, Kit.button("사용", func() -> void:
			sd.text = str(e.seed)
			type.select(["normal", "flat", "sky", "islands", "amplified"].find(e.type))
			n.text = e.name
			m[0].queue_free(), 80)]))
	m[1].add_child(Kit.button("닫기", m[0].queue_free))

func new_world() -> void:
	var v := _panel("새로운 월드", 640)
	var n := Kit.edit("월드 이름", "새로운 월드", 32)
	var sd := Kit.edit("시드 (비우면 무작위)")
	var mode := Kit.option(["생존", "크리에이티브", "모험"], "생존")
	var type := Kit.option(["일반", "평지", "하늘섬 (한 블록 생존)", "군도", "거대 지형"], "일반")
	var diff := Kit.option(["평화로움", "쉬움", "보통", "어려움"], "보통")
	for e: Array in [["이름", n], ["시드", sd], ["게임 모드", mode], ["지형", type], ["난이도", diff]]:
		var l := Kit.label(e[0], 17)
		l.custom_minimum_size.x = 120
		e[1].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(Kit.row([l, e[1]]))
	v.add_child(Kit.button("추천 시드 둘러보기", func() -> void: seeds(sd, type, n)))
	var sel := {}
	v.add_child(Kit.label("이 월드에서 사용할 애드온", 15, Kit.DIM))
	_addon_checks(v, sel)
	v.add_child(Kit.row([Kit.button("월드 만들기", func() -> void:
		var r := Addons.resolve(sel.keys(), Addons.installed())
		if not r.errors.is_empty(): return App.dialog("의존성 문제", "\n".join(r.errors))
		var st := WorldStore.create(n.text.strip_edges() if n.text.strip_edges() != "" else "새로운 월드", sd.text.strip_edges(), ["survival", "creative", "adventure"][mode.selected],
			{"type": ["normal", "flat", "sky", "islands", "amplified"][type.selected], "difficulty": diff.selected, "addons": r.order.map(func(x: Dictionary) -> String: return x.id)})
		App.start_world(st.dir.get_file())), Kit.spacer(), Kit.button("뒤로", home)]))

# ------------------------------------------------------------------ multiplayer
func multiplayer_page() -> void:
	var v := _panel("멀티플레이")
	var web := OS.has_feature("web")
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	v.add_child(body)
	var a := VBoxContainer.new()
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(a)
	a.add_child(Kit.label("방 만들기", 20, Color("c9adff")))
	if web: a.add_child(Kit.label("브라우저에서는 방을 열 수 없습니다. PC 또는 Android 앱에서 연 방이나 전용 서버에 접속할 수 있습니다.", 15, Kit.DIM, true))
	else:
		var list := WorldStore.list().filter(func(w: Dictionary) -> bool: return not w.meta.get("broken", false))
		var o := OptionButton.new()
		for w: Dictionary in list: o.add_item(w.meta.name)
		o.custom_minimum_size.y = 44
		var n := Kit.edit("방 이름", "%s의 방" % Settings.g("name"))
		var pw := Kit.edit("비밀번호 (선택)")
		var mx := Kit.option([2, 4, 6, 8], 8)
		var port := Kit.edit("포트", str(Net.PORT), 5)
		for c: Control in [o, n, pw, Kit.row([Kit.label("최대 인원"), mx, port])]: a.add_child(c)
		var b := Kit.button("방 열고 시작", func() -> void: App.start_world(list[o.selected].id, {"port": int(port.text), "name": n.text, "password": pw.text, "max": int(mx.text)}))
		b.disabled = list.is_empty()
		a.add_child(b)
		if list.is_empty(): a.add_child(Kit.label("먼저 월드를 만들어 주세요.", 14, Kit.DIM))
	var c2 := VBoxContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(c2)
	c2.add_child(Kit.label("직접 접속", 20, Color("c9adff")))
	var ad := Kit.edit("주소 (예: 192.168.0.5:24680)", "", 120)
	var p2 := Kit.edit("비밀번호 (있다면)")
	c2.add_child(ad)
	c2.add_child(p2)
	c2.add_child(Kit.button("접속", func() -> void: if ad.text.strip_edges() != "": App.join_server(ad.text.strip_edges(), p2.text)))
	c2.add_child(Kit.label("같은 네트워크의 방", 17, Kit.DIM))
	var box := VBoxContainer.new()
	c2.add_child(box)
	v.add_child(Kit.row([Kit.spacer(), Kit.button("뒤로", home)]))
	_room_box = box
	_rooms = {}
	Net.listen(true)
	box.add_child(Kit.label("브라우저에서는 검색할 수 없습니다" if web else "방을 찾는 중…", 14, Kit.DIM))

func _on_room(i: Dictionary) -> void:
	if _room_box == null: return
	var sig := str(i)
	if _rooms.get(i.address) == sig: return
	_rooms[i.address] = sig
	_rooms[i.address + "#"] = i
	for c in _room_box.get_children(): c.queue_free()
	for k: String in _rooms:
		if not k.ends_with("#"): continue
		var r: Dictionary = _rooms[k]
		_room_box.add_child(Kit.button("%s%s  (%d/%d)" % ["[잠김] " if r.lock else "", r.name, r.players, r.max], _join_ask.bind(r.address, r.lock)))

func _join_ask(addr: String, lock: bool) -> void:
	if not lock: return App.join_server(addr, "")
	var m := App.modal("비밀번호", 420)
	var e := Kit.edit("비밀번호")
	m[1].add_child(e)
	m[1].add_child(Kit.row([Kit.button("접속", func() -> void: m[0].queue_free(); App.join_server(addr, e.text)), Kit.button("취소", m[0].queue_free)]))

func servers() -> void:
	var v := _panel("서버 목록")
	var s := Kit.scroll(_list_height() - 60)
	v.add_child(s[0])
	var list: Array = Settings.g("servers")
	if list.is_empty(): s[1].add_child(Kit.label("저장된 서버가 없습니다. 아래에서 추가하세요.", 17, Kit.DIM))
	for i in list.size():
		var e: Dictionary = list[i]
		var l := VBoxContainer.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(Kit.label(e.name, 19))
		l.add_child(Kit.label(e.address, 14, Kit.DIM))
		s[1].add_child(Kit.row([l, Kit.button("접속", _join_ask.bind(e.address, e.get("lock", false)), 90), Kit.button("삭제", func() -> void: list.remove_at(i); Settings.put("servers", list); servers(), 80)]))
	var n := Kit.edit("서버 이름", "", 30)
	var a := Kit.edit("주소:포트 또는 wss://…", "", 120)
	var lk := CheckBox.new()
	lk.text = "비밀번호"
	v.add_child(Kit.row([n, a, lk, Kit.button("추가", func() -> void:
		if a.text.strip_edges() == "": return
		list.append({"name": n.text if n.text != "" else a.text, "address": a.text.strip_edges(), "lock": lk.button_pressed})
		Settings.put("servers", list)
		servers())]))
	v.add_child(Kit.row([Kit.spacer(), Kit.button("뒤로", home)]))

# ------------------------------------------------------------------ add-ons / resource packs
func addons_page(packs: bool) -> void:
	var v := _panel("리소스팩" if packs else "애드온")
	var s := Kit.scroll(_list_height())
	v.add_child(s[0])
	var inst := Addons.installed(packs)
	if inst.is_empty(): s[1].add_child(Kit.label("설치된 항목이 없습니다. '파일에서 설치'를 누르거나 파일을 창에 끌어다 놓으세요.", 17, Kit.DIM, true))
	for a: Dictionary in inst:
		var l := VBoxContainer.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_constant_override("separation", 2)
		l.add_child(Kit.label("%s  v%s" % [a.name, a.get("version", "?")], 19))
		l.add_child(Kit.label(str(a.get("description", "")), 14, Kit.DIM, true))
		if a.error != "": l.add_child(Kit.label(a.error, 14, Kit.WARN, true))
		var pr: Array = a.get("permissions", [])
		if not pr.is_empty(): l.add_child(Kit.label("스크립트 권한: " + ", ".join(pr.map(func(p: String) -> String: return ScriptHost.PERMISSIONS.get(p, p))), 13, Color("ffd08a"), true))
		if not a.get("dependencies", {}).is_empty(): l.add_child(Kit.label("필요: " + ", ".join(a.dependencies.keys().map(func(d: String) -> String: return "%s %s" % [d, a.dependencies[d]])), 13, Kit.DIM))
		var r := Kit.row([l])
		if packs:
			var on: bool = (Settings.g("resource_packs") as Array).has(a.id)
			r.add_child(Kit.button("사용 중" if on else "사용", func() -> void:
				var cur: Array = Settings.g("resource_packs")
				if on: cur.erase(a.id)
				else: cur.append(a.id)
				Settings.put("resource_packs", cur)
				App.go_menu(), 100))
		r.add_child(Kit.button("제거", func() -> void:
			App.confirm("제거", "'%s'을(를) 제거할까요?" % a.name, "제거", func() -> void:
				Addons.uninstall(a.id, packs)
				if packs:
					var cur: Array = Settings.g("resource_packs")
					cur.erase(a.id)
					Settings.put("resource_packs", cur)
				addons_page(packs)), 80))
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", Kit.box(Color("150e26"), Color("3c2a68"), 1, 10))
		pc.add_child(r)
		s[1].add_child(pc)
	if not packs: v.add_child(Kit.label("애드온은 월드마다 켜고 끕니다: 새로운 월드 또는 월드 관리 → 애드온 설정. 같은 id를 다시 설치하면 업데이트됩니다.", 14, Kit.DIM, true))
	else: v.add_child(Kit.label("Bedrock 형식(.mcpack)은 리소스 팩의 블록·아이템 PNG 텍스처 일부만 변환합니다.", 14, Kit.DIM, true))
	var filters := PackedStringArray(["*.ocpack", "*.mcpack", "*.zip"]) if packs else PackedStringArray(["*.ocaddon", "*.zip"])
	v.add_child(Kit.row([Kit.button("파일에서 설치 / 업데이트", func() -> void: App.pick_file("설치", filters, func(p: String) -> void: _install(p, packs))), Kit.button("예제 설치", _install_examples.bind(packs)), Kit.button("도움말", _addon_help), Kit.spacer(), Kit.button("뒤로", home)]))

func _install_examples(packs: bool) -> void:
	var done: Array[String] = []
	for f: String in ["ruby_frontier.ocaddon", "lucky_pig.ocaddon"] if not packs else ["sharp_32.ocpack", "pastel_32.ocpack"]:
		var e := Addons.install("res://assets/examples/" + f)
		done.append("%s — %s" % [f, e if e != "" else "설치됨"])
	addons_page(packs)
	App.dialog("예제 설치", "\n".join(done))
func _addon_help() -> void:
	App.dialog("애드온 도움말", "애드온(.ocaddon)은 manifest.json이 든 ZIP 파일입니다.\n\n넣을 수 있는 것: 블록, 아이템, 조합법, 생물, 전리품, 태그, 기계, 바이옴, 구조물, 광석 생성, 텍스처, 소리, 스크립트.\n\n1. 파일에서 설치합니다. 형식이 잘못되면 어느 파일의 무엇이 문제인지 알려 줍니다.\n2. 새로운 월드를 만들 때, 또는 월드 관리 → 애드온 설정에서 켭니다.\n3. 스크립트는 표시된 권한만 쓸 수 있고 파일·네트워크·운영체제에는 접근할 수 없습니다.\n4. 친구와 함께하려면 모두 같은 버전을 설치해야 합니다.\n\n만드는 방법: docs/ADDON_GUIDE.md")

func _install(p: String, packs: bool) -> void:
	var e := Addons.install(p)
	App.dialog("설치 실패" if e != "" else "설치 완료", e if e != "" else "설치했습니다.")
	addons_page(packs)

func dropped(files: PackedStringArray) -> void:
	for f in files:
		if f.get_extension() in ["ocworld", "ocworlds"]:
			App.dialog("월드 가져오기", import_any(f))
			worlds()
		elif f.get_extension() in ["ocaddon", "ocpack", "mcpack", "zip"]: _install(f, f.get_extension() in ["ocpack", "mcpack"])

func credits() -> void:
	var v := _panel("제작진", 640)
	for t: String in ["기획 · 총괄 — 선돼지", "프로그래밍 · 그래픽 · 소리 — Claude Code로 제작", "모든 텍스처, 생물, 효과음, 음악은 이 프로젝트를 위해 코드로 생성한 오리지널입니다.", "엔진: Godot Engine 4 (MIT 라이선스) — godotengine.org/license", "글꼴: 나눔스퀘어라운드 — © NAVER Corp. (SIL Open Font License 1.1)", "이 게임은 독립 제작물이며 Mojang 또는 Microsoft와 관련이 없습니다."]:
		v.add_child(Kit.label(t, 17, Kit.TEXT, true))
	v.add_child(Kit.button("뒤로", home))
