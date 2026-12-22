extends Node
## Application flow: menu <-> game, dialogs, loading screen, import/export glue,
## dedicated-server entry point.

var game: GameClient
var server: GameServer
var world_node: Node                      # owns World when connected remotely
var menu: MainMenu
var thumb: Image
var _layer := CanvasLayer.new()
var _loading: Control
var _load_label: Label
var _load_bar: ProgressBar
var _dialogs := 0
var _remote := []                         # [address, password] of the active connection
var _retry := 0
var _file_cb: Callable
var _js_cb: JavaScriptObject
var args := {}

func _ready() -> void:
	_layer.layer = 50
	add_child(_layer)
	for d in [WorldStore.ROOT, WorldStore.BACKUPS, Addons.DIR, Addons.PACK_DIR]: DirAccess.make_dir_recursive_absolute(d)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if OS.has_feature("web") and JavaScriptBridge.eval("new URLSearchParams(location.search).has('uitest')", true): args.uitest = "1"
	Net.joined.connect(_on_joined)
	Net.failed.connect(_on_failed)
	get_tree().root.files_dropped.connect(func(f: PackedStringArray) -> void: if menu: menu.dropped(f))

## Called by main.tscn once autoloads are up.
func boot() -> void:
	if args.has("server"): return _dedicated()
	go_menu()
	if OS.has_feature("web"):                  # invitation link: index.html?join=wss://host/path
		var q: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('join') || ''", true)
		if q is String and q != "" and q.length() < 200: return confirm("서버 접속", "'%s' 서버에 접속할까요?\n모르는 사람이 보낸 링크라면 취소하세요." % q, "접속", func() -> void: join_server(q, ""))
	if args.has("smoke"): _smoke.call_deferred()
	if args.has("join"): join_server(args.join, args.get("password", ""))

# ------------------------------------------------------------------ menu
func go_menu(message := "") -> void:
	_teardown()
	menu = MainMenu.new()
	get_tree().root.add_child.call_deferred(menu)
	if message != "": dialog("알림", message)

func _teardown() -> void:
	hide_loading()
	if game: game.queue_free(); game = null
	if server:
		server.shutdown()
		server.queue_free()
		server = null
	if world_node:
		(world_node as World).close()
		world_node.queue_free()
		world_node = null
	Net.close()
	if menu: menu.close(); menu = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func leave_game() -> void:
	_remote = []
	_retry = 99
	if server and thumb: thumb.save_png(server.store.dir.path_join("thumb.png"))
	go_menu()

# ------------------------------------------------------------------ single player / host
func start_world(id: String, host := {}) -> void:
	var st := WorldStore.open(id)
	if st == null: return dialog("월드를 열 수 없습니다", "월드 정보 파일이 손상되었거나 지원하지 않는 버전입니다.\n월드 목록의 '백업/복구'에서 이전 백업을 불러올 수 있습니다.")
	set_loading("월드를 준비하는 중…", 0)
	await get_tree().process_frame
	await get_tree().process_frame
	_teardown()
	set_loading("월드를 준비하는 중…", 0)
	server = GameServer.new()
	server.name = "Server"
	get_tree().root.add_child(server)
	server.setup(st)
	Net.attach(server)
	if not host.is_empty():
		var e := Net.host(host.port, host.name, host.password, host.max)
		if e != OK:
			go_menu("방을 열 수 없습니다. 포트 %d이(가) 이미 사용 중일 수 있습니다." % host.port)
			return
	_spawn_client(server.world, server)
	var view := int(Settings.g("view"))
	server.join(1, (Settings.g("token") as String).sha256_text(), Settings.g("name"), Settings.g("skin"), view)
	var warn: Array[String] = Addons.resolve(st.meta.get("addons", []), Addons.installed()).errors
	if not warn.is_empty(): dialog("애드온 문제", "\n".join(warn) + "\n\n없는 블록은 임시 블록으로 보존됩니다.")
	if not st.recovered.is_empty(): dialog("손상 복구됨", "다음 파일이 손상되어 직전 저장본으로 복구했습니다:\n" + "\n".join(st.recovered))
	elif not st.damaged.is_empty(): dialog("저장 파일 손상", "복구할 수 없는 파일이 있습니다. 백업 복원을 권장합니다:\n" + "\n".join(st.damaged))

func _spawn_client(w: World, s: GameServer) -> void:
	game = GameClient.new()
	game.name = "Game"
	get_tree().root.add_child(game)
	game.setup(w, s)
	Net.client = game.on_message
	_layer.layer = 50

func open_to_lan(port: int, name_: String, password: String, max_: int) -> bool:
	return Net.host(port, name_, password, max_) == OK

## --smoke=picture.png : self test of an exported build. Plays a throw-away world (or the
## server given by --join) for a few seconds, saves a screenshot and exits with 0 or 1.
func _smoke() -> void:
	var id := ""
	if not args.has("join"):
		id = WorldStore.create("자가 점검", "4022", "survival").dir.get_file()
		start_world(id)
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 90000 and not (is_instance_valid(game) and game.ready_): await get_tree().create_timer(.2).timeout
	var good := is_instance_valid(game) and game.ready_
	if good: await get_tree().create_timer(6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.smoke)
	print("[OC] smoke %s, %d fps, %s" % ["ok" if good else "FAILED", Engine.get_frames_per_second(), RenderingServer.get_video_adapter_name()])
	go_menu()
	if id != "": WorldStore.delete(id)
	await get_tree().create_timer(.5).timeout
	get_tree().quit(0 if good else 1)

# ------------------------------------------------------------------ remote play
func join_server(address: String, password: String) -> void:
	_teardown()
	_remote = [address, password]
	set_loading("%s 에 접속하는 중…" % address, 0)
	if Settings.g("key") == "":                  # creating the key takes a moment on phones and in browsers
		set_loading("처음 접속: 플레이어 신원을 만드는 중…", 0)
		await get_tree().process_frame
		await get_tree().process_frame
	Net.join(address, password)

func _on_joined() -> void:
	var info := Net.welcome
	var ids := []
	var have := {}
	for m: Dictionary in Addons.installed(): have[m.id] = m.get("version", "")
	var missing: Array[String] = []
	for a: Array in info.get("addons", []):
		ids.append(a[0])
		if have.get(a[0], "") != a[1]: missing.append("%s %s (설치됨: %s)" % [a[0], a[1], have.get(a[0], "없음")])
	if not missing.is_empty():
		_retry = 99
		go_menu("이 서버에 접속하려면 같은 버전의 애드온이 필요합니다:\n" + "\n".join(missing))
		return
	Addons.apply(ids, info.palette)
	var w := World.new()
	world_node = w
	get_tree().root.add_child(w)
	_spawn_client(w, null)
	_retry = 0
	Net.ready_to_play(int(Settings.g("view")))

func _on_failed(reason: String) -> void:
	var lost := reason.contains("끊어졌습니다") or reason.contains("연결할 수 없습니다")
	if lost and game or (_retry > 0 and _retry < 4 and lost):          # was playing: reconnect with back-off
		_retry += 1
		var r := _remote.duplicate()
		var n := _retry
		_teardown()
		if n <= 4 and r.size() == 2:
			set_loading("연결이 끊어졌습니다. 다시 접속하는 중… (%d/4)" % n, 0)
			await get_tree().create_timer(1.5 * n).timeout
			if _remote == r and game == null and menu == null:
				_remote = r
				Net.join(r[0], r[1])
			return
	_retry = 0
	go_menu(reason)

# ------------------------------------------------------------------ dedicated server
func _dedicated() -> void:
	var name_: String = args.get("world", "server")
	var id := ""
	for w: Dictionary in WorldStore.list(): if w.id == name_ or w.meta.name == name_: id = w.id
	if id == "":
		var ids: Array = Array((args.get("addons", "") as String).split(",", false))
		id = WorldStore.create(name_, args.get("seed", ""), args.get("mode", "survival"), {"addons": ids, "type": args.get("type", "normal"), "difficulty": int(args.get("difficulty", "2"))}).dir.get_file()
	server = GameServer.new()
	server.local_pid = 0
	add_child(server)
	server.setup(WorldStore.open(id))
	Net.attach(server)
	var port := int(args.get("port", str(Net.PORT)))
	var e := Net.host(port, args.get("name", name_), args.get("password", ""), int(args.get("max", "8")))
	if e != OK:
		printerr("포트 %d 를 열 수 없습니다 (%s)" % [port, error_string(e)])
		get_tree().quit(1)
		return
	Net.room.public_host = (args.get("public-host", "") as String).to_lower()
	for u: String in (args.get("ops", "") as String).split(",", false): if not server.store.meta.ops.has(u): server.store.meta.ops.append(u)
	print("[Obsidian Craft] 서버 시작 — 월드 '%s', 포트 %d, 최대 %d명" % [name_, port, Net.room.max])

# ------------------------------------------------------------------ dialogs / loading
func dialog_open() -> bool: return _dialogs > 0
func modal(title: String, w := 560.0, h := 0.0) -> Array:
	var m := Kit.modal(title, w, h)
	_layer.add_child(m[0])
	_dialogs += 1
	m[0].tree_exited.connect(func() -> void: _dialogs -= 1)
	return m
func dialog(title: String, text: String, buttons := {"확인": Callable()}) -> void:
	var m := modal(title, 520)
	var l := Kit.label(text, 17, Kit.TEXT, true)
	l.custom_minimum_size.x = 480
	m[1].add_child(l)
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	for b: String in buttons:
		r.add_child(Kit.button(b, func() -> void:
			m[0].queue_free()
			if buttons[b].is_valid(): buttons[b].call(), 130))
	m[1].add_child(r)
func confirm(title: String, text: String, yes: String, cb: Callable) -> void: dialog(title, text, {yes: cb, "취소": Callable()})

func set_loading(text: String, f: float) -> void:
	if text == "": return hide_loading()
	if _loading == null:
		_loading = ColorRect.new()
		_loading.color = Kit.BG
		_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
		_loading.theme = Kit.theme()
		var cc := CenterContainer.new()
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		_loading.add_child(cc)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		cc.add_child(v)
		var ic := TextureRect.new()
		ic.texture = load("res://assets/icon.png")
		ic.custom_minimum_size = Vector2(170, 170)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		v.add_child(ic)
		_load_label = Kit.label("", 20)
		_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_load_label)
		_load_bar = ProgressBar.new()
		_load_bar.custom_minimum_size = Vector2(380, 16)
		_load_bar.show_percentage = false
		_load_bar.max_value = 1
		_load_bar.step = .01
		v.add_child(_load_bar)
		var tips := ["팁: 밤에는 그림자가 나타납니다. 횃불로 주변을 밝히세요.", "팁: 용암 근원에 물이 닿으면 흑요석이 됩니다.", "팁: 황금빛 선돼지를 만나면 행운이 찾아온다고 합니다.", "팁: 침대에서 자면 리스폰 지점이 바뀝니다."]
		v.add_child(Kit.label(tips[randi() % tips.size()], 15, Kit.DIM))
		v.add_child(Kit.button("취소", leave_game, 120))
		_layer.add_child(_loading)
	_load_label.text = text
	_load_bar.value = f
func hide_loading() -> void:
	if _loading: _loading.queue_free()
	_loading = null

func show_settings() -> void: SettingsPanel.open()
func show_host_dialog() -> void:
	var m := modal("멀티플레이로 열기", 480)
	var n := Kit.edit("방 이름", server.store.meta.name)
	var pw := Kit.edit("비밀번호 (선택)")
	var port := Kit.edit("포트", str(Net.PORT), 5)
	for c: Control in [n, pw, port]: m[1].add_child(c)
	m[1].add_child(Kit.row([Kit.button("열기", func() -> void:
		m[0].queue_free()
		if open_to_lan(int(port.text), n.text, pw.text, 8):
			game.hud.close_pause()
			dialog("방이 열렸습니다", "같은 네트워크의 친구는 '멀티플레이'에서 방을 볼 수 있습니다.\n직접 접속 주소:\n" + "\n".join(local_addresses(int(port.text))))
		else: dialog("오류", "포트를 열 수 없습니다.")), Kit.button("취소", m[0].queue_free)]))
static func local_addresses(port: int) -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127."): out.append("%s:%d" % [a, port])
	return out

# ------------------------------------------------------------------ screenshots
func capture_thumb() -> void:
	if server == null or DisplayServer.get_name() == "headless": return
	var im := get_viewport().get_texture().get_image()
	var s := im.get_size()
	var h := s.x * 9 / 16
	if h < s.y: im = im.get_region(Rect2i(0, (s.y - h) / 2, s.x, h))
	im.resize(256, 144, Image.INTERPOLATE_BILINEAR)
	thumb = im
func screenshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var p := "user://screenshots/%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	get_viewport().get_texture().get_image().save_png(p)
	if game: game.hud.toast("스크린샷 저장: " + ProjectSettings.globalize_path(p))

# ------------------------------------------------------------------ files in / out
func pick_file(title: String, filters: PackedStringArray, cb: Callable) -> void:
	if OS.has_feature("web"): return _web_pick(filters, cb)
	_file_dialog(title, filters, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, FileDialog.FILE_MODE_OPEN_FILE, "", cb)
func save_file(suggest: String, src: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(src), suggest, "application/octet-stream")
		return
	_file_dialog("내보내기", PackedStringArray(["*." + suggest.get_extension()]), DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, FileDialog.FILE_MODE_SAVE_FILE, suggest, func(p: String) -> void:
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f == null: return dialog("오류", "파일을 저장할 수 없습니다.")
		f.store_buffer(FileAccess.get_file_as_bytes(src))
		f.close()
		dialog("내보내기 완료", p))

func _file_dialog(title: String, filters: PackedStringArray, native_mode: int, mode: int, name_: String, cb: Callable) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(title, "", name_, false, native_mode, filters if not OS.has_feature("android") else PackedStringArray(), func(ok: bool, paths: PackedStringArray, _i: int) -> void:
			if ok and paths.size() > 0: cb.call(paths[0]))
		return
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = mode
	d.title = title
	d.filters = filters
	d.current_file = name_
	d.theme = Kit.theme()
	d.file_selected.connect(func(p: String) -> void: cb.call(p); d.queue_free())
	d.canceled.connect(d.queue_free)
	_layer.add_child(d)
	d.popup_centered_ratio(.75)

func _web_pick(filters: PackedStringArray, cb: Callable) -> void:
	_file_cb = cb
	_js_cb = JavaScriptBridge.create_callback(func(a: Array) -> void:
		var bytes := JavaScriptBridge.js_buffer_to_packed_byte_array(a[1])
		DirAccess.make_dir_recursive_absolute("user://tmp")
		var p := "user://tmp/" + str(a[0]).get_file().validate_filename()
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
		_file_cb.call(p))
	JavaScriptBridge.get_interface("window").ocPicked = _js_cb
	var acc := ",".join(Array(filters).map(func(f: String) -> String: return f.trim_prefix("*")))
	JavaScriptBridge.eval("(()=>{const i=document.createElement('input');i.type='file';i.accept='%s';i.onchange=()=>{const f=i.files[0];if(f)f.arrayBuffer().then(b=>window.ocPicked(f.name,b));};i.click();})()" % acc, true)

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST:
		if server: capture_thumb(); leave_game_sync()
		get_tree().quit()
func leave_game_sync() -> void:
	if thumb: thumb.save_png(server.store.dir.path_join("thumb.png"))
	server.shutdown()
