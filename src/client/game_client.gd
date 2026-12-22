class_name GameClient
extends Node3D
## Local player: input, movement prediction, targeting, view and server messages.

const EYE := 1.62
const HALF := 0.3
const HEIGHT := 1.8
const GRAVITY := 27.0

var world: World
var server: GameServer                    # null when connected to a remote host
var renderer := WorldRenderer.new()
var sky := SkyView.new()
var ents := EntityViews.new()
var cam := Camera3D.new()
var hud: Hud
var touch: TouchControls

var ready_ := false                       # welcome received and surroundings loaded
var welcomed := false
var pos := Vector3(8, 80, 8)
var vel := Vector3.ZERO
var yaw := 0.0
var _pose_t := 0.0
var pitch := 0.0
var ground := false
var flying := false
var mode := "survival"
var op := false
var eid := 0
var dead := false
var sleeping := false
var pname := ""
var inv: Array = Inv.empty(36)
var armor: Array = Inv.empty(6)
var grid: Array = Inv.empty(9)
var craft_out: Variant = null
var fx := {}                              # id -> [seconds, level]
var pas := {}                             # passive bonuses
var mount := 0                            # creature id, -1 = seat
var mount_speed := 0.0
var mount_h := 0.0
var push := Vector3.ZERO
var pad_sneak := false
var signs := {}
var frames := PackedFloat32Array()        # recent frame times in ms
var runtime_view := 0
var cursor: Variant = null
var sel := 0
var stats := [20.0, 20.0, 20.0, 10.0, 0, 0.0]
var time := 0.05
var day := 1
var weather := "clear"
var players_list: Array = []
var sel1: Variant = null
var sel2: Variant = null
var target := {}
var target_ent := []
var dig_t := 0.0
var dig_pos: Variant = null
var third := 0
var gens := 0
var ping_ms := 0
var auto_input := {}                      # used by automated tests

var _send_t := 0.0
var _use_hold := -1.0
var _attack_t := 0.0
var _place_t := 0.0
var _jump_tap := 0.0
var _bob := 0.0
var _step := 0.0
var _swing := 0.0
var _hand := Node3D.new()
var _hand_id := "?"
var _outline := MeshInstance3D.new()
var _sel_box := MeshInstance3D.new()
var _crack := MeshInstance3D.new()
var _crack_mat := ShaderMaterial.new()
var _fx: Array[CPUParticles3D] = []
var _fxi := 0
var _body := Node3D.new()
var _body_parts: Array = []
var _body_mat := ShaderMaterial.new()
var _shake := 0.0
var _ping_t := 0.0
var _load_t := 0.0

func setup(w: World, s: GameServer) -> void:
	world = w
	server = s
	add_child(renderer)
	renderer.setup(world)
	sky.renderer = renderer
	add_child(sky)
	ents.world = world
	ents.sky = sky
	add_child(ents)
	cam.near = 0.05
	cam.far = 400
	add_child(cam)
	cam.make_current()
	cam.add_child(_hand)
	_outline.mesh = _wire(Color(0, 0, 0, .75))
	_outline.visible = false
	add_child(_outline)
	_sel_box.mesh = _wire(Color(.4, 1, 1, 1))
	_sel_box.visible = false
	add_child(_sel_box)
	var bm := BoxMesh.new()
	_crack.mesh = bm
	_crack_mat.shader = load("res://src/client/crack.gdshader")
	_crack.material_override = _crack_mat
	_crack.visible = false
	add_child(_crack)
	for i in 14:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = .95
		p.amount = 14
		p.lifetime = .6
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3.ONE * .35
		p.initial_velocity_min = 1
		p.initial_velocity_max = 3
		p.spread = 180
		p.gravity = Vector3(0, -12, 0)
		p.scale_amount_min = .5
		var m := BoxMesh.new()
		m.size = Vector3.ONE * .11
		var mt := StandardMaterial3D.new()
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material = mt
		p.mesh = m
		add_child(p)
		_fx.append(p)
	_body_mat = EntityViews.make_material()
	EntityViews.build_parts(_body, EntityViews.player_parts(Settings.g("skin"), []), {}, _body_mat, _body_parts)
	_body.visible = false
	add_child(_body)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	touch = TouchControls.new()
	touch.game = self
	hud.add_child(touch)
	hud.move_child(touch, 0)
	touch.visible = false
	Settings.changed.connect(_settings)
	_settings()

func _settings() -> void:
	renderer.view = int(Settings.g("view"))
	runtime_view = renderer.view
	cam.fov = float(Settings.g("fov"))
	touch.visible = Settings.is_touch()
	if server and server.players.has(server.local_pid): server.players[server.local_pid].view = renderer.view
	renderer.rebuild_all()

static func _wire(c: Color) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = c
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_begin(Mesh.PRIMITIVE_LINES, mt)
	for a in 8:
		for ax in 3:
			if a & (1 << ax) == 0:
				im.surface_add_vertex(Vector3(a & 1, (a >> 1) & 1, (a >> 2) & 1))
				var b := a | (1 << ax)
				im.surface_add_vertex(Vector3(b & 1, (b >> 1) & 1, (b >> 2) & 1))
	im.surface_end()
	return im

# ------------------------------------------------------------------ server messages
func on_message(m: Array) -> void:
	match m[0]:
		"welcome":
			var d: Dictionary = m[1]
			eid = d.eid
			pos = d.pos
			yaw = d.yaw
			mode = d.mode
			sel = d.sel
			op = d.op
			pname = d.name
			flying = false
			welcomed = true
			App.set_loading("지형을 불러오는 중…", 0)
		"chunk":
			if m[1] is Vector2i and m[2] is PackedByteArray:
				var b := WorldStore.unpack_blocks(m[2])
				if b.size() == Chunk.SIZE: world.insert_remote(m[1], b, m[3] if m.size() > 3 and m[3] is PackedByteArray else PackedByteArray())
		"unchunk":
			if world.chunks.has(m[1]) and not world.chunks[m[1]].busy: world._unload(m[1])
		"blocks":
			var a: PackedInt32Array = m[1]
			for i in range(0, a.size() - 3, 4): if a[i + 3] >= 0 and a[i + 3] < Reg.blocks.size(): world.set_block(a[i], a[i + 1], a[i + 2], a[i + 3])
		"e+": ents.add(m[1], m[2], m[3], m[4])
		"e-":
			for id: int in m[1]: ents.remove(id)
		"es": ents.sync(m[1])
		"inv":
			inv = m[1]
			armor = m[2]
			cursor = m[3]
			grid = m[4]
			craft_out = m[5]
			hud.refresh()
		"fx":
			fx = m[1]
			pas = m[2]
		"mount":
			mount = m[1]
			mount_speed = m[2]
			mount_h = m[3]
			pos = m[4]
			vel = Vector3.ZERO
			if ents.list.has(mount): ents.list[mount].node.visible = true
		"push": push += m[1]
		"toast": hud.toast(m[1])
		"boss": hud.set_boss(m[1], m[2], m[3])
		"note":
			Sfx.note(m[1], m[2])
			burst(m[1] + Vector3(0, .6, 0), Color.from_hsv(m[2] / 25.0, .7, 1), 3)
		"music": Sfx.play_music(m[1])
		"sign": _sign(m[1], m[2])
		"fx_at": _effect(m[1], m[2])
		"stats":
			stats = m.slice(1)
			hud.refresh_stats()
		"time":
			time = m[1]
			day = m[2]
			weather = m[3]
			Sfx.night = DayCycle.is_night(time)
		"mode":
			mode = m[1]
			if mode != "creative": flying = false
			hud.refresh()
		"op": op = m[1]
		"players": players_list = m[1]
		"chat": hud.chat(m[1])
		"tp":
			pos = m[1]
			vel = Vector3.ZERO
			ready_ = false
		"ouch":
			vel += m[1]
			if m[1] != Vector3.ZERO: vel.y = maxf(vel.y, 4.0)
			_shake = 1.0
			hud.hurt()
			Sfx.ui("hurt")
		"dead":
			dead = true
			hud.show_death(m[1])
		"alive":
			dead = false
			vel = Vector3.ZERO
			hud.hide_death()
		"sleep":
			sleeping = true
			hud.show_sleep(true)
		"wake":
			sleeping = false
			hud.show_sleep(false)
		"open": hud.open_station(m[1], m[2])
		"box": hud.update_box(m[1])
		"closed": hud.station_closed()
		"snd": Sfx.at(m[1], m[2])
		"brk":
			burst(Vector3(m[1]) + Vector3.ONE * .5, block_color(m[2]))
			Sfx.block("dig", m[2], Vector3(m[1]) + Vector3.ONE * .5)
		"put": Sfx.block("dig", m[2], Vector3(m[1]) + Vector3.ONE * .5)
		"hurt": ents.hurt(m[1])
		"swing": ents.swing(m[1])
		"poof": burst(m[1] + Vector3(0, .6, 0), Color(.85, .8, .95))
		"heart": burst(m[1], Color(1, .3, .45))
		"thunder":
			sky.flash()
			Sfx.ui("thunder")
		"sel":
			sel1 = m[1]
			sel2 = m[2]
			_update_sel()
		"structs": hud.structures(m[1])
		"pong": ping_ms = Time.get_ticks_msec() - m[1]

func _update_sel() -> void:
	_sel_box.visible = sel1 != null or sel2 != null
	if not _sel_box.visible: return
	var a := Vector3(sel1 if sel1 != null else sel2)
	var b := Vector3(sel2 if sel2 != null else sel1)
	_sel_box.position = a.min(b) - Vector3.ONE * .02
	_sel_box.scale = (a - b).abs() + Vector3.ONE * 1.04

func block_color(id: int) -> Color:
	var im := Reg._tile(id, 4)
	return im.get_pixel(im.get_width() / 2, im.get_height() * 3 / 4) if im else Color.GRAY
func _sign(b: Vector3i, text: String) -> void:
	if signs.has(b): signs[b].queue_free(); signs.erase(b)
	if text == "": return
	var l := Label3D.new()
	l.text = text
	l.font = Kit.font()
	l.font_size = 30
	l.outline_size = 0
	l.modulate = Color("1c120a")
	l.pixel_size = .0042
	l.width = 200
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.double_sided = false
	var d := Reg.blocks[world.get_blockv(b)]
	var box := world.block_box(d.num, b) if d.num else AABB(Vector3(b), Vector3.ONE)
	var f: int = d.state & 3
	var n := Vector3(Shapes.FDIR[f])
	l.position = box.get_center() + n * (absf(box.size.dot(n)) * .5 + .012)
	if d.state < 4: l.position.y = b.y + .72
	l.rotation.y = atan2(n.x, n.z)
	add_child(l)
	signs[b] = l

func _effect(kind: String, p: Vector3) -> void:
	match kind:
		"splash": burst(p, Color("7ab8f0"), 14)
		"flame": burst(p, Color("ff9030"), 12)
		"sparkle": burst(p, Color("a0ffb0"), 10)
		"spark": burst(p, Color("fff37a"), 14)
		"smoke":
			for i in 4: burst(p + Vector3(randf_range(-2, 2), randf_range(0, 2), randf_range(-2, 2)), Color("8a8a90"), 14)
		"boom", "slam":
			for i in 5: burst(p + Vector3(randf_range(-1.6, 1.6), randf_range(0, 1.4), randf_range(-1.6, 1.6)), [Color("ffb040"), Color("6a6460"), Color("ff6020")][i % 3] if kind == "boom" else Color("8a7a68"), 14)
			_shake = maxf(_shake, 1.6 - pos.distance_to(p) * .08)
		"bolt":
			sky.flash()
			Sfx.at("thunder", p)
			for i in 10: burst(p + Vector3(randf_range(-.3, .3), i * 2.2, randf_range(-.3, .3)), Color("e8f0ff"), 14)

func burst(p: Vector3, c: Color, n := 14) -> void:
	if not Settings.g("particles") or p.distance_squared_to(cam.position) > 1600: return
	_fxi = (_fxi + 1) % _fx.size()
	var f := _fx[_fxi]
	f.position = p
	if f.amount != n: f.amount = n
	((f.mesh as BoxMesh).material as StandardMaterial3D).albedo_color = c * maxf(.15, sky.brightness)
	f.restart()

# ------------------------------------------------------------------ input
func ui_open() -> bool: return hud.blocking() or App.dialog_open()
func look(d: Vector2) -> void:
	yaw = wrapf(yaw - d.x, -PI, PI)
	pitch = clampf(pitch - d.y * (-1 if Settings.g("invert_y") else 1), -1.55, 1.55)
var _cap_t := 0
func capture(on: bool) -> void:
	if Settings.is_touch() or DisplayServer.get_name() == "headless": return
	if on and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: _cap_t = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
func select(i: int) -> void:
	sel = wrapi(i, 0, 9)
	Net.request(["sel", sel])
	_use_hold = -1
	hud.refresh()
func open_inventory() -> void: hud.open_inventory()
func pause() -> void: hud.open_pause()

func _unhandled_input(e: InputEvent) -> void:
	if not ready_ or ui_open(): return
	if e is InputEventJoypadButton: _pad_button(e.button_index, e.pressed)
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# browsers report the jump to the centre as movement: ignore it
		if Time.get_ticks_msec() - _cap_t > 200 and e.relative.length() < 400: look(e.relative * .0025 * float(Settings.g("sens")))
	elif e is InputEventMouseButton and e.pressed and not Settings.is_touch():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			capture(true)
			return
		match e.button_index:
			MOUSE_BUTTON_LEFT: attack_pressed()
			MOUSE_BUTTON_RIGHT: use_pressed()
			MOUSE_BUTTON_WHEEL_UP: select(sel - 1)
			MOUSE_BUTTON_WHEEL_DOWN: select(sel + 1)
			MOUSE_BUTTON_MIDDLE:
				if not target.is_empty() and mode == "creative": Net.request(["creative", _pick_id(target.id), sel + 1])
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT: use_released()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		if k >= KEY_1 and k <= KEY_9: select(k - KEY_1)
		match k:
			KEY_E, KEY_TAB: open_inventory()
			KEY_ESCAPE: pause()
			KEY_T, KEY_ENTER: hud.open_chat.call_deferred()
			KEY_SLASH: hud.open_chat.call_deferred("/")
			KEY_Q: Net.request(["drop", e.ctrl_pressed])
			KEY_F5: third = (third + 1) % 3
			KEY_F3: hud.debug = not hud.debug
			KEY_F2: App.screenshot()
			KEY_G: if mode == "creative": hud.open_edit()
			KEY_SPACE: jump_tap()
			KEY_F: if mode == "creative": flying = not flying

## Game pads: everything outside menus. Menus use Godot's focus navigation.
func _pad_button(b: int, down: bool) -> void:
	match b:
		JOY_BUTTON_A: if down: jump_tap()
		JOY_BUTTON_B: if down: pad_sneak = not pad_sneak
		JOY_BUTTON_X: if down: Net.request(["drop", false])
		JOY_BUTTON_Y: if down: open_inventory()
		JOY_BUTTON_START: if down: pause()
		JOY_BUTTON_LEFT_SHOULDER: if down: select(sel - 1)
		JOY_BUTTON_RIGHT_SHOULDER: if down: select(sel + 1)
		JOY_BUTTON_DPAD_UP: if down: third = (third + 1) % 3
		JOY_BUTTON_LEFT_STICK: if down: _pad_sprint = not _pad_sprint
var _pad_sprint := false
var _pad_l := false
var _pad_r := false
func _pad(dt: float) -> void:
	if Input.get_connected_joypads().is_empty() or ui_open(): _pad_l = false; _pad_r = false; return
	var lk := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if lk.length() > .15: look(lk * lk.length() * dt * 3.2 * float(Settings.g("pad_sens")))
	var l := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > .4
	var r := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > .4
	if r and not _pad_r: attack_pressed()
	if l and not _pad_l: use_pressed()
	if _pad_l and not l: use_released()
	_pad_l = l
	_pad_r = r
func pad_move() -> Vector2:
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	return v if v.length() > .18 else Vector2.ZERO

func _pick_id(id: int) -> String:
	var b := Reg.blocks[id]
	return b.get("drop", b.id) if b.get("hidden", false) and Reg.items.has(b.get("drop", "")) else b.id
func jump_tap() -> void:
	var now := Time.get_ticks_msec() * .001
	if mode == "creative" and now - _jump_tap < .3: flying = not flying; vel.y = 0; _jump_tap = 0.0
	else: _jump_tap = now
func held_id() -> String: return inv[sel].id if inv[sel] != null else ""

func attack_pressed() -> void:
	if dead: return
	_swing = 1.0
	Net.request(["swing"])
	if not target_ent.is_empty(): Net.request(["attack", target_ent[0]]); _attack_t = .35
func _holdable(it: Dictionary) -> bool: return it.has("food") or it.has("heal") or it.get("bow", false) or it.has("shield") or it.get("zoom", false)
func use_pressed() -> void:
	if dead: return
	if mount == -1: return Net.request(["dismount"])
	var it := Reg.item(held_id())
	if not target_ent.is_empty():
		Net.request(["use_ent", target_ent[0]])
		_swing = 1.0
		return
	if not target.is_empty() and (Reg.blocks[target.id].has("use") and not sneaking() or not _holdable(it) or it.has("places")):
		_send_look()
		Net.request(["use", target.pos, target.normal, target.point])
		_swing = 1.0
		_place_t = .22 if mode != "creative" else .16
		if it.has("food") and it.has("places") and not Reg.bname(target.id) == "farmland": _use_hold = 0.0
		return
	if _holdable(it): _use_hold = 0.0
	else:
		_send_look()
		Net.request(["use_air"])
		_swing = 1.0
func use_released() -> void:
	if _use_hold > .15 and Reg.item(held_id()).get("bow", false):
		_send_look()
		Net.request(["shoot", minf(1, _use_hold * float(Reg.item(held_id()).get("draw", 1)))])
	_use_hold = -1
func tap() -> void:
	if not target_ent.is_empty(): attack_pressed()
	else:
		use_pressed()
		if _use_hold >= 0: hud.toast("'놓기' 버튼을 길게 눌러 사용하세요"); _use_hold = -1
func sneaking() -> bool: return (pad_sneak or Input.is_physical_key_pressed(KEY_SHIFT) or touch.sneak or auto_input.get("sneak", false)) and not hud.typing()
func _using() -> bool: return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Settings.is_touch() or touch.held("use") or _pad_l or auto_input.get("use", false)
func _digging() -> bool: return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or (touch.visible and touch.digging()) or _pad_r or auto_input.get("dig", false)

# ------------------------------------------------------------------ frame
func eye_pos() -> Vector3: return pos + Vector3(0, (mount_h if mount > 0 else (-.55 if mount == -1 else 0.0)) + EYE - (.18 if sneaking() and not flying else 0.0), 0)
func look_dir() -> Vector3: return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))

func _process(dt: float) -> void:
	dt = minf(dt, .1)
	if not welcomed: return
	if App.args.has("uitest"):                  # lets the device test see what its touches did
		_pose_t -= dt
		if _pose_t <= 0:
			_pose_t = 1.0
			print("[OC] pose %.2f %.2f %.2f %.3f ui=%s fps=%d" % [pos.x, pos.y, pos.z, yaw, ui_open(), Engine.get_frames_per_second()])
	_monitor(dt)
	_pad(dt)
	time = fposmod(time + dt / DayCycle.DAY_SECONDS, 1.0)
	var cc := Vector2i(floori(pos.x) >> 4, floori(pos.z) >> 4)
	renderer.center = cc
	if server == null: world.tickets = [[cc, renderer.view + 1]]
	world.budget_us = 9000 if ready_ else 40000
	renderer.budget_us = world.budget_us
	if not ready_:
		_load_t += dt
		var n := 0
		for dz in range(-1, 2):
			for dx in range(-1, 2): if renderer.has_mesh(cc + Vector2i(dx, dz)): n += 1
		App.set_loading("지형을 불러오는 중…", n / 9.0)
		if world.area_ready(pos, 1) and n >= 9:
			ready_ = true; print("[OC] world ready, meshes ", renderer.stats.meshes, ", ", Time.get_ticks_msec(), " ms")
			if VoxelPhysics.overlaps(world, pos, HALF, HEIGHT) and mode != "creative" and not dead:
				for i in 60:
					if not VoxelPhysics.overlaps(world, pos, HALF, HEIGHT): break
					pos.y = floorf(pos.y) + 1
			App.set_loading("", 1)
			if not ui_open() and not OS.has_feature("web"): capture(true)      # browsers need a click first
	else:
		if not dead and not sleeping and mount != -1: _move(dt)
		elif mount == -1 and not ui_open() and (sneaking() or Input.is_physical_key_pressed(KEY_SPACE) or touch.held("jump")): Net.request(["dismount"])
		_interact(dt)
	_camera(dt)
	_send_t -= dt
	if _send_t <= 0 and ready_ and not dead: _send_look()
	_ping_t -= dt
	if _ping_t <= 0:
		_ping_t = 2.0
		Net.request(["ping", Time.get_ticks_msec()])

## Frame-time history for the F3 overlay, plus automatic view reduction on slow devices.
var _slow := 0.0
func _monitor(dt: float) -> void:
	frames.append(dt * 1000)
	if frames.size() > 240: frames = frames.slice(1)
	for k: String in fx.keys():
		fx[k][0] -= dt
		if fx[k][0] <= 0: fx.erase(k)
	sky.gamma = lerpf(sky.gamma, .55 if fx.has("night_vision") or pas.has("night_vision") else 0.0, minf(1, dt * 3))
	sky.blind = 1.0 if fx.has("blindness") else 0.0
	if not ready_ or not Settings.g("auto_quality") or App.args.has("out"): return
	_slow = _slow + dt if dt > .045 else maxf(0, _slow - dt * 2)
	if _slow > 8 and renderer.view > 3:
		_slow = 0
		renderer.view -= 1
		hud.toast("프레임이 낮아 시야 거리를 %d(으)로 줄였습니다." % renderer.view)
		if server and server.players.has(server.local_pid): server.players[server.local_pid].view = renderer.view
func profile() -> Dictionary:
	var a := frames.duplicate()
	a.sort()
	if a.is_empty(): return {}
	var sum := 0.0
	for x in a: sum += x
	return {"avg_ms": sum / a.size(), "p95_ms": a[int(a.size() * .95)], "max_ms": a[-1], "low1_fps": 1000.0 / maxf(.1, a[int(a.size() * .99)]), "static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), "primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}
func fxl(k: String) -> int: return (int(fx[k][1]) + 1 if fx.has(k) else 0) + int(pas.get(k, 0))

func _send_look() -> void:
	_send_t = .06
	Net.request(["move", pos, yaw, pitch, (1 if sneaking() else 0) | (2 if _sprinting else 0) | (4 if flying else 0) | (8 if _use_hold >= 0 and Reg.item(held_id()).has("shield") else 0)])

var _sprinting := false
func _move(dt: float) -> void:
	var wish := Vector2.ZERO
	var up := false
	var down := false
	var sprint := false
	if not ui_open():
		wish = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		up = Input.is_physical_key_pressed(KEY_SPACE) or touch.held("jump")
		down = Input.is_physical_key_pressed(KEY_SHIFT) or touch.held("down")
		sprint = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_R) or touch.sprint
		if touch.visible: wish += touch.move
		if not Input.get_connected_joypads().is_empty():
			wish += pad_move()
			up = up or Input.is_joy_button_pressed(0, JOY_BUTTON_A)
			down = down or pad_sneak and flying
			sprint = sprint or _pad_sprint
	if not auto_input.is_empty():
		wish += auto_input.get("move", Vector2.ZERO)
		up = up or auto_input.get("jump", false)
		sprint = sprint or auto_input.get("sprint", false)
	wish = wish.limit_length(1)
	if mount > 0 and sneaking(): Net.request(["dismount"]); mount = 0; pad_sneak = false; touch.sneak = false
	var sn := sneaking() and not flying
	_sprinting = sprint and wish.y < -.3 and not sn and (stats[2] > 6 or mode == "creative")
	var feet := world.get_block(floori(pos.x), floori(pos.y + .3), floori(pos.z))
	var fluid := Reg.t_fluid[feet]
	var climb: bool = Reg.blocks[feet].get("climb", false)
	var dir := (Basis(Vector3.UP, yaw) * Vector3(wish.x, 0, wish.y))
	var spd := 4.4
	if flying: spd = 20.0 if _sprinting else 10.5
	elif sn: spd = 1.6
	elif _sprinting: spd = 5.9
	if fluid: spd *= .55
	var fb := Reg.blocks[feet]
	var ub := Reg.blocks[world.get_block(floori(pos.x), floori(pos.y - .1), floori(pos.z))] if ground else Reg.blocks[0]
	if not flying:
		spd *= (1.0 + .2 * fxl("speed")) * maxf(.3, 1.0 - .18 * fxl("slow"))
		if _use_hold >= 0 and Reg.item(held_id()).has("shield"): spd *= .45
		if fb.has("slow"): spd *= float(fb.slow)
		if ub.has("step_slow"): spd *= float(ub.step_slow)
	if mount > 0: spd = mount_speed if not fluid else mount_speed * .4
	if ub.get("auto", "") == "elevator" and not ui_open() and _place_t <= 0 and (up or sn):
		_place_t = .5
		Net.request(["elev", 1 if up else -1])
		return
	var acc := 12.0 if ground or flying else (5.0 if fluid else 3.2)
	if ub.get("slippery", false): acc = 1.5
	var k := minf(1, dt * acc)
	vel.x = lerpf(vel.x, dir.x * spd, k)
	vel.z = lerpf(vel.z, dir.z * spd, k)
	if flying: vel.y = lerpf(vel.y, (float(up) - float(down)) * 9.0, minf(1, dt * 10))
	elif fluid:
		vel.y = lerpf(vel.y, 3.4 if up else (-3.0 if down else -1.2), minf(1, dt * 6))
	elif climb and not ground or climb and (up or wish.y < -.3):
		vel.y = 3.0 if up or wish.y < -.3 else (0.0 if sn else -2.0)
	else:
		vel.y = maxf(vel.y - GRAVITY * dt, -3.2 if fxl("slow_fall") else -50.0)
		if up and ground: vel.y = (8.6 + 1.5 * fxl("jump")) * (1.12 if mount > 0 else 1.0)
	if fb.has("slow") and not flying: vel.y = clampf(vel.y, -2.5, 5.0)
	if ub.get("auto", "") == "jump_pad" and not sn: vel.y = 15.0
	push *= maxf(0, 1 - dt * 4)
	var m := (vel + push) * dt
	if ub.has("belt"): m += Vector3(Shapes.FDIR[ub.state & 3]) * float(ub.belt) * dt
	if sn and ground:                                     # do not walk off edges while sneaking
		for ax: int in [0, 2]:
			var t := Vector3.ZERO
			t[ax] = m[ax]
			if not VoxelPhysics.overlaps(world, pos + t - Vector3(0, .6, 0), HALF, .55): m[ax] = 0; vel[ax] = 0
	var r := VoxelPhysics.move(world, pos, HALF, HEIGHT, m, .55, ground)
	var was := pos
	if ground and not r.ground and vel.y > 0: pass
	pos = r.pos
	if r.wall and ground and wish != Vector2.ZERO and not sn and not flying and Settings.g("auto_jump"):
		if not VoxelPhysics.overlaps(world, pos + Vector3(0, 1.05, 0) + dir * .4, HALF, HEIGHT): vel.y = 8.6
	if fluid and r.wall and wish != Vector2.ZERO: vel.y = maxf(vel.y, 5.5)
	if r.ground and vel.y < -3 and not flying:
		var lb := Reg.blocks[world.get_block(floori(pos.x), floori(pos.y - .1), floori(pos.z))]
		vel.y = -vel.y * float(lb.bounce) if lb.has("bounce") and not sn else 0.0
	elif r.ground and vel.y < 0 or r.ceil: vel.y = 0
	if r.ground and flying and down: flying = false
	ground = r.ground
	var h := Vector2(pos.x - was.x, pos.z - was.z).length()
	if ground:
		_bob += h * 2.1
		_step += h
		if _step > 2.1:
			_step = 0
			var b := world.get_block(floori(pos.x), floori(pos.y - .1), floori(pos.z))
			if b: Sfx.block("step", b, pos)

func _interact(dt: float) -> void:
	var d := look_dir()
	var o := eye_pos()
	target = world.raycast(o, d, 5.0) if not dead else {}
	target_ent = ents.pick(o, d, float(Reg.item(held_id()).get("reach", 4.0))) if not dead else []
	if not target_ent.is_empty() and target_ent[0] == mount: target_ent = []
	_ambient(dt)
	if not target_ent.is_empty() and not target.is_empty() and target.dist < target_ent[1]: target_ent = []
	_outline.visible = not target.is_empty() and target_ent.is_empty()
	if _outline.visible:
		var bb := world.block_box(target.id, target.pos) if Reg.t_shape[target.id] == Reg.Shape.BOX else AABB(Vector3(target.pos), Vector3.ONE)
		_outline.position = bb.position - Vector3.ONE * .004
		_outline.scale = bb.size + Vector3.ONE * .008
	_attack_t -= dt
	_place_t -= dt
	_crack.visible = false
	var busy := ui_open() and auto_input.is_empty()
	if busy or dead: _use_hold = -1; dig_pos = null; return
	if _digging() and target_ent.is_empty() and not target.is_empty():
		_dig(dt)
	else:
		if dig_pos != null: Net.request(["dig_stop"])
		dig_pos = null
		if _digging() and not target_ent.is_empty() and _attack_t <= 0 and touch.visible: attack_pressed()
	if _using():
		if _use_hold >= 0:
			_use_hold += dt
			var it := Reg.item(held_id())
			if it.has("food") or it.has("heal"):
				if fmod(_use_hold, .3) < dt: Sfx.ui("eat", -8)
				if _use_hold > 1.2: _use_hold = 0.0; Net.request(["eat"])
		elif _place_t <= 0 and not target.is_empty() and Reg.item(held_id()).has("block") and not Reg.blocks[target.id].has("use"): use_pressed()

## Torches, fires, lava and machines near the camera puff particles now and then.
var _amb_t := 0.0
func _ambient(dt: float) -> void:
	_amb_t -= dt
	if _amb_t > 0: return
	_amb_t = .12
	var c := Vector3i(pos.floor())
	sky.set_ambient(str(Reg.biomes[world.biome_at(c.x, c.z)].get("ambient", "")) if pos.y > world.top_y(c.x, c.z) - 3 else "")
	if not Settings.g("particles"): return
	var made := 0
	for i in 90:
		var q := c + Vector3i(randi_range(-9, 9), randi_range(-4, 5), randi_range(-9, 9))
		var id := world.get_blockv(q)
		if id == 0: continue
		var b := Reg.blocks[id]
		var p := Vector3(q) + Vector3(.5, .8, .5)
		if b.get("particles", "") == "smoke" and (not b.src.has("lit") or b.get("lit_on", false)): burst(p + Vector3(0, .5, 0), Color("77727a"), 3)
		elif b.base.ends_with("torch"): burst(p, Color("ffb040"), 2)
		elif Reg.t_level[id] == 8 and Reg.t_fluid[id] == 2 and world.get_blockv(q + Vector3i.UP) == 0: burst(p + Vector3(0, .3, 0), Color("ff7020"), 3)
		else: continue
		made += 1
		if made > 1: return

func _dig(dt: float) -> void:
	if dig_pos != target.pos:
		dig_pos = target.pos
		dig_t = 0
		Net.request(["dig", dig_pos])
	if _attack_t > 0: return
	dig_t += dt
	if _swing <= .3:
		_swing = 1.0
		Net.request(["swing"])
		if mode != "creative": Sfx.block("step", target.id, Vector3(target.pos))
	var need := Reg.break_time(target.id, held_id(), Reg.t_fluid[world.get_blockv(Vector3i(eye_pos().floor()))] == 1, Reg.dig_bonus(Inv.eng(inv[sel], "efficiency"), fxl("haste"))) if mode != "creative" else 0.0
	if mode == "adventure": return
	if need != INF and need > 0:
		_crack.visible = true
		_crack.position = Vector3(target.pos) + Vector3.ONE * .5
		_crack.scale = Vector3.ONE * 1.006
		_crack_mat.set_shader_parameter("progress", clampf(dig_t / need, 0, 1))
	if dig_t >= need:
		_send_look()
		Net.request(["break", target.pos])
		dig_pos = null
		_attack_t = .18 if mode == "creative" else .05

func _camera(dt: float) -> void:
	_shake = maxf(0, _shake - dt * 4)
	_swing = maxf(0, _swing - dt * 4.5)
	var e := eye_pos()
	var bob := Vector3.ZERO
	if Settings.g("view_bob") and third == 0: bob = Vector3(sin(_bob) * .03, absf(cos(_bob)) * .04 - .04, 0)
	cam.rotation = Vector3(pitch, yaw, _shake * .06)
	cam.position = e + cam.basis * bob
	if third > 0:
		var b := cam.basis.z * (1 if third == 1 else -1)
		var h := world.raycast(e, b, 4.0)
		cam.position = e + b * (maxf(.3, h.dist - .2) if not h.is_empty() else 4.0)
		if third == 2: cam.rotation = Vector3(-pitch, yaw + PI, 0)
	cam.fov = lerpf(cam.fov, float(Settings.g("fov")) * (1.1 if _sprinting else 1.0) - (15 * clampf(_use_hold, 0, 1) if Reg.item(held_id()).get("bow", false) else (55.0 if _use_hold >= 0 and Reg.item(held_id()).get("zoom", false) else 0.0)), minf(1, dt * 8))
	var cp := cam.position
	var cell := Vector3i(cp.floor())
	var med := Reg.t_fluid[world.get_blockv(cell)]
	var top := world.top_y(cell.x, cell.z)
	var snow := false
	snow = Reg.biomes[world.biome_at(cell.x, cell.z)].get("cold", false)
	sky.set_meta("snow", snow)
	sky.update(dt, cp, time, weather, renderer.view, med, snow, cell.y >= top - 1)
	var l := world.get_light(cell.x, clampi(cell.y, 0, 127), cell.z)
	var br := clampf(maxf(sky.gamma, maxf(pow((l >> 4) / 15.0, 2) * sky.brightness, pow((l & 15) / 15.0, 2))), .08, 1)
	_hand.visible = third == 0 and not dead and not hud.hidden
	_update_hand(br)
	var s := sin(_swing * PI)
	_hand.position = Vector3(.34 + sin(_bob) * .008, -.3 - absf(cos(_bob)) * .01 + (.05 * sin(_use_hold * 20) if _use_hold > 0 and not Reg.item(held_id()).get("bow", false) else 0.0), -.52) + Vector3(-.12, .06, -.08) * s
	_hand.rotation = Vector3(-s * .9, s * .35, 0)
	if _use_hold >= 0 and Reg.item(held_id()).has("shield"): _hand.position += Vector3(-.2, .1, 0); _hand.rotation.y += .6
	_body.visible = third > 0 and not dead
	if _body.visible:
		_body.position = pos
		_body.rotation.y = yaw
		_body_mat.set_shader_parameter("light", br)
		_body_mat.set_shader_parameter("fog_start", 500.0)
		_body_mat.set_shader_parameter("fog_end", 600.0)
		EntityViews.animate(_body_parts, _bob, minf(1, Vector2(vel.x, vel.z).length() / 3), pitch, _swing)

func _update_hand(br: float) -> void:
	var id := held_id()
	if id != _hand_id:
		_hand_id = id
		for c in _hand.get_children(): c.queue_free()
		var it := Reg.item(id)
		if id == "":
			var m := MeshInstance3D.new()
			m.mesh = EntityViews.box_mesh(Vector3(.085, .085, .34), Color.from_string(SkinEditor.clean(Settings.g("skin")).skin, Color.TAN))
			var mt := EntityViews.make_material()
			mt.set_shader_parameter("fog_start", 500.0)
			mt.set_shader_parameter("fog_end", 600.0)
			m.material_override = mt
			m.rotation = Vector3(.5, .35, 0)
			m.position = Vector3(.02, -.03, .06)
			_hand.add_child(m)
		elif it.has("block") and Reg.t_shape[it.block] in [Reg.Shape.CUBE, Reg.Shape.BOX]:
			var m := MeshInstance3D.new()
			m.mesh = renderer.block_mesh(it.block)
			m.scale = Vector3.ONE * .17
			m.rotation = Vector3(.05, .75, 0)
			_hand.add_child(m)
		else:
			var s := Sprite3D.new()
			s.texture = Reg.icon(id)
			s.pixel_size = .26 / s.texture.get_width()
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.rotation = Vector3(-.15, -.7, .1)
			_hand.add_child(s)
	if _hand.get_child_count() == 0: return
	var c := _hand.get_child(-1)
	if c is Sprite3D: c.modulate = Color(br, br, br)
	elif c is MeshInstance3D and c.material_override: c.material_override.set_shader_parameter("light", br)
