class_name Hud
extends CanvasLayer
## In-game overlay: bars, hotbar, chat, inventory/crafting/container screens, pause.

var game: GameClient
var debug := false
var hidden := false
var _root := Control.new()
var _bars := Control.new()
var _chat_box := VBoxContainer.new()
var _chat_edit: LineEdit
var _toast := Kit.label("", 20)
var _toast_t := 0.0
var _screen: Control                     # open inventory-like screen
var _station := ""
var _box := {}
var _slots := {}                         # "where:i" -> SlotView
var _cursor := Control.new()
var _tip := Kit.label("", 15)
var _pause: Control
var _death: Control
var _sleep: ColorRect
var _hurt := 0.0
var _debug := Kit.label("", 14)
var _icons := {}
var _craft_list: VBoxContainer
var _craft_search := ""
var _craft_only := true
var _quick := false
var _creative_cat := "전체"
var _creative_search := ""
var _creative_tab := "아이템"
var _structs: VBoxContainer
var _furnace_bars: Array = []
var _name_t := 0.0
var _boss := []
var _last_sel := ""
var _box_sig := ""

func _ready() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Kit.theme()
	add_child(_root)
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bars.draw.connect(_draw_bars)
	_root.add_child(_bars)
	_chat_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_box.position = Vector2(14, -330)
	_chat_box.size = Vector2(560, 190)
	_chat_box.alignment = BoxContainer.ALIGNMENT_END
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_chat_box)
	_chat_edit = Kit.edit("메시지 또는 /명령어 (Enter로 전송)", "", 200)
	_chat_edit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_edit.position = Vector2(14, -130)
	_chat_edit.size = Vector2(560, 44)
	_chat_edit.visible = false
	_chat_edit.text_submitted.connect(func(t: String) -> void:
		if t.strip_edges() != "": Net.request(["chat", t])
		close_chat())
	_root.add_child(_chat_edit)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-300, -150)
	_toast.size = Vector2(600, 30)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_root.add_child(_toast)
	_debug.position = Vector2(10, 10)
	_debug.add_theme_constant_override("outline_size", 5)
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_root.add_child(_debug)
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cursor.z_index = 50
	_cursor.draw.connect(func() -> void: if game.cursor != null: SlotView.draw_cell(_cursor, Rect2(-23, -23, 46, 46), game.cursor, false, false, "", false))
	_root.add_child(_cursor)
	_tip.z_index = 51
	_tip.add_theme_stylebox_override("normal", Kit.box(Color("0d0819f0"), Kit.EDGE, 1, 7, 4))
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	_root.add_child(_tip)
	for d: Array in [["heart", [".oo.oo.", "oxxoxxo", "oxxxxxo", "oxxxxxo", ".oxxxo.", "..oxo..", "...o..."]], ["food", ["...ooo.", "..oxxxo", "..oxxxo", "..oxxo.", ".oxoo..", "oxo....", ".o....."]],
			["armor", ["ooooooo", "oxxxxxo", "oxxxxxo", "oxxxxxo", "oxxxxxo", ".oxxxo.", "..ooo.."]], ["air", ["..ooo..", ".oxxxo.", "oxxxxxo", "oxxxxxo", "oxxxxxo", ".oxxxo.", "..ooo.."]]]:
		_icons[d[0]] = d[1]

# ------------------------------------------------------------------ frame
func _process(dt: float) -> void:
	_toast_t -= dt
	_toast.modulate.a = clampf(_toast_t * 2, 0, 1)
	_hurt = maxf(0, _hurt - dt * 2.5)
	_name_t -= dt
	var h := game.held_id()
	if h + str(game.sel) != _last_sel:
		_last_sel = h + str(game.sel)
		if h != "": toast(Reg.item_name(h), 1.6)
	for c: Label in _chat_box.get_children():
		var age: float = c.get_meta("t") - dt
		c.set_meta("t", age)
		c.visible = age > 0 or typing()
		c.modulate.a = 1.0 if typing() else clampf(age, 0, 1)
	var fo := get_viewport().gui_get_focus_owner()
	_cursor.position = fo.global_position + fo.size * .7 if fo is SlotView and SlotView.pad_used else _root.get_local_mouse_position()
	_cursor.visible = _screen != null
	if _tip.visible: _tip.position = (_cursor.position + Vector2(18, 12)).min(_root.size - _tip.size)
	_bars.visible = game.ready_ and not hidden
	_bars.queue_redraw()
	_debug.visible = debug or Settings.g("show_fps")
	if debug: _debug.text = _debug_text()
	if debug: _debug.text += "\n" + _prof_text()
	elif Settings.g("show_fps"): _debug.text = "%d FPS" % Engine.get_frames_per_second()

func _debug_text() -> String:
	var p := game.pos
	var w := game.world
	var l := w.get_light(floori(p.x), clampi(floori(p.y + 1), 0, 127), floori(p.z))
	var rs := game.renderer.stats
	var s := "Obsidian Craft %s · %d FPS · 드로우콜 %d\n" % [Addons.GAME_VERSION, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	s += "위치 %.1f / %.1f / %.1f · 청크 %d,%d\n빛 하늘 %d 블록 %d · 시간 %.2f · %d일차 · %s\n" % [p.x, p.y, p.z, floori(p.x) >> 4, floori(p.z) >> 4, l >> 4, l & 15, game.time, game.day, game.weather]
	s += "청크 %d · 메시 %d (평균 %.1fms, 대기 %d) · 엔티티 %d\n" % [w.chunks.size(), rs.meshes, rs.mesh_us / 1000.0 / maxi(1, rs.meshes), rs.pending, game.ents.list.size()]
	if game.server: s += "생성 평균 %.1fms · 조명 %.1fms · 서버 틱 %.2fms · 바이옴 %s\n" % [w.stats.gen_us / 1000.0 / maxi(1, w.stats.gen), w.stats.light_us / 1000.0 / maxi(1, w.stats.light), game.server.tick_us / 1000.0, Reg.biomes[w.biome_at(floori(p.x), floori(p.z))].name]
	else: s += "핑 %dms\n" % game.ping_ms
	if not game.target.is_empty(): s += "대상 %s %s" % [Reg.blocks[game.target.id].name, game.target.pos]
	return s

func _prof_text() -> String:
	var f := game.profile()
	if f.is_empty(): return ""
	return "프레임 평균 %.1fms · 95%% %.1fms · 하위1%% %d FPS · 메모리 %dMB · 비디오 %dMB" % [f.avg_ms, f.p95_ms, int(f.low1_fps), int(f.static_mb), int(f.video_mb)]
func set_boss(n: String, frac: float, col: String) -> void: _boss = [n, frac, Color.from_string(col, Color.PURPLE)] if n != "" else []

func _hot_rect(i: int) -> Rect2:
	var s := _root.size
	var c := 50.0
	return Rect2(s.x / 2 - c * 4.5 + i * c, s.y - c - 8, c, c)
func slot_at(p: Vector2) -> int:
	for i in 9: if _hot_rect(i).has_point(p): return i
	return -1

func _pixel(name_: String, at: Vector2, fill: float, col: Color, px := 2.6) -> void:
	var rows: Array = _icons[name_]
	for y in rows.size():
		for x in rows[y].length():
			var c: String = rows[y][x]
			if c == ".": continue
			var k := Color("0c0716")
			if c == "x": k = col.lightened(.25) if x + y < 4 and x / 7.0 < fill else (col if x / 7.0 < fill else Color("2a2038"))
			_bars.draw_rect(Rect2(at + Vector2(x, y) * px, Vector2(px + .3, px + .3)), k)

func _draw_bars() -> void:
	var s := _root.size
	if _hurt > 0: _bars.draw_rect(Rect2(Vector2.ZERO, s), Color(.8, 0, .05, _hurt * .3))
	if game.world.is_loaded(floori(game.cam.position.x), floori(game.cam.position.z)):
		var med := Reg.t_fluid[game.world.get_blockv(Vector3i(game.cam.position.floor()))]
		if med: _bars.draw_rect(Rect2(Vector2.ZERO, s), Color(.1, .25, .7, .22) if med == 1 else Color(.95, .3, .02, .55))
	for i in 9: SlotView.draw_cell(_bars, _hot_rect(i), game.inv[i], i == game.sel, false)
	if _screen == null and game.third == 0:
		var c := s / 2
		_bars.draw_rect(Rect2(c - Vector2(9, 1), Vector2(18, 2)), Color(1, 1, 1, .8))
		_bars.draw_rect(Rect2(c - Vector2(1, 9), Vector2(2, 18)), Color(1, 1, 1, .8))
	if debug and not game.frames.is_empty():        # frame-time graph: full height = 50 ms
		for i in game.frames.size():
			var ms := game.frames[i]
			_bars.draw_rect(Rect2(12 + i * 1.5, 262 - minf(50, ms), 1.5, minf(50, ms)), Color.GREEN if ms < 17.5 else (Color.YELLOW if ms < 34 else Color.RED))
	if not _boss.is_empty():
		_bars.draw_string_outline(Kit.font(), Vector2(s.x / 2 - 250, 34), _boss[0], HORIZONTAL_ALIGNMENT_CENTER, 500, 20, 6, Color.BLACK)
		_bars.draw_string(Kit.font(), Vector2(s.x / 2 - 250, 34), _boss[0], HORIZONTAL_ALIGNMENT_CENTER, 500, 20)
		_bars.draw_rect(Rect2(s.x / 2 - 252, 42, 504, 14), Color("0c0716"))
		_bars.draw_rect(Rect2(s.x / 2 - 250, 44, 500 * _boss[1], 10), _boss[2])
	var fy := 96.0 if not Settings.is_touch() else 170.0
	for k: String in game.fx:
		var e: Dictionary = Reg.effects[k]
		var col := Color(e.color)
		var rc := Rect2(s.x - 176, fy, 164, 26)
		_bars.draw_rect(rc, Color(.05, .03, .1, .72))
		_bars.draw_rect(Rect2(rc.position, Vector2(5, 26)), col)
		_bars.draw_rect(Rect2(rc.position + Vector2(10, 7), Vector2(12, 12)), col)
		_bars.draw_string(Kit.font(), rc.position + Vector2(28, 18), "%s %s  %d:%02d" % [e.name, ROMAN[mini(5, int(game.fx[k][1]) + 1)], int(game.fx[k][0]) / 60, int(game.fx[k][0]) % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("d8ffd8") if e.good else Color("ffc8c8"))
		fy += 29
	if game.mode == "creative": return
	var x0 := s.x / 2 - 225
	var y := s.y - 100
	var st: Array = game.stats
	var hearts := ceili(st[1] / 2.0)
	for i in hearts: _pixel("heart", Vector2(x0 + i % 10 * 21, y - i / 10 * 22), clampf((st[0] - i * 2) / 2.0, 0, 1), Color("e0304a"))
	for i in 10: _pixel("food", Vector2(s.x / 2 + 205 - i * 21, y), clampf((st[2] - i * 2) / 2.0, 0, 1), Color("c98a3c"))
	if st[5] > 0:
		for i in 10: _pixel("armor", Vector2(x0 + i * 21, y - 22 - (hearts - 1) / 10 * 22), clampf((st[5] - i * 2) / 2.0, 0, 1), Color("9db0c8"))
	if st[3] < 9.9:
		for i in ceili(st[3]): _pixel("air", Vector2(s.x / 2 + 205 - i * 21, y - 22), 1, Color("6cc6ff"))
	var xp: int = st[4]
	var lv := int(sqrt(xp / 7.0))
	var f := (xp - lv * lv * 7.0) / ((lv + 1) * (lv + 1) * 7.0 - lv * lv * 7.0)
	_bars.draw_rect(Rect2(s.x / 2 - 225, s.y - 72, 450, 7), Color("0c0716"))
	_bars.draw_rect(Rect2(s.x / 2 - 224, s.y - 71, 448 * f, 5), Kit.ACCENT)
	if lv > 0:
		_bars.draw_string_outline(Kit.font(), Vector2(s.x / 2 - 30, s.y - 76), str(lv), HORIZONTAL_ALIGNMENT_CENTER, 60, 18, 6, Color.BLACK)
		_bars.draw_string(Kit.font(), Vector2(s.x / 2 - 30, s.y - 76), str(lv), HORIZONTAL_ALIGNMENT_CENTER, 60, 18, Color("c9adff"))

# ------------------------------------------------------------------ small things
func blocking() -> bool: return _screen != null or typing() or _pause != null or _death != null or game.sleeping
func typing() -> bool: return _chat_edit.visible
func hurt() -> void: _hurt = 1.0
func toast(t: String, dur := 2.5) -> void:
	_toast.text = t
	_toast_t = dur
func chat(t: String) -> void:
	var l := Kit.label(t, 17, Color.WHITE, true)
	l.custom_minimum_size.x = 560
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, .9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta("t", 9.0)
	_chat_box.add_child(l)
	if _chat_box.get_child_count() > 9: _chat_box.get_child(0).free()
func open_chat(prefix := "") -> void:
	if _screen or _pause or _death: return
	_chat_edit.visible = true
	_chat_edit.text = prefix
	_chat_edit.grab_focus()
	_chat_edit.caret_column = prefix.length()
	game.capture(false)
	game.touch.reset()
func close_chat() -> void:
	_chat_edit.visible = false
	_chat_edit.release_focus()
	if not blocking(): game.capture(true)
func refresh_stats() -> void: pass

func _input(e: InputEvent) -> void:
	if App.dialog_open(): return
	if e is InputEventJoypadButton: SlotView.pad_used = true
	elif e is InputEventMouse: SlotView.pad_used = false
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_Y]:
		if _screen: close_screen()
		elif _pause: close_pause()
		else: return
		get_viewport().set_input_as_handled()
	if e is InputEventKey and e.pressed and not e.echo:
		var esc: bool = e.physical_keycode == KEY_ESCAPE
		if typing():
			if esc: close_chat(); get_viewport().set_input_as_handled()
			return
		var f := get_viewport().gui_get_focus_owner()
		if _screen and (esc or (e.physical_keycode in [KEY_E, KEY_TAB] and not f is LineEdit)):
			close_screen()
			get_viewport().set_input_as_handled()
		elif _pause and esc:
			close_pause()
			get_viewport().set_input_as_handled()

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST:
		if typing(): close_chat()
		elif _screen: close_screen()
		elif _pause: close_pause()
		elif game.ready_: open_pause()
	elif w == NOTIFICATION_APPLICATION_PAUSED and game and game.server: game.server.save()

# ------------------------------------------------------------------ inventory screens
const TITLES := {"": "인벤토리", "workbench": "제작대", "vault": "공허 상자", "bag": "가방", "trade": "거래", "waypoint": "이정표", "sign": "표지판"}
const ARMOR_SLOTS := ["투구", "흉갑", "각반", "장화", "장신구", "망토"]
const CATS := ["전체", "자연", "건축", "기능", "도구", "전투", "재료", "음식", "장식", "물약", "각인", "소환"]
var _data := {}                           # payload of the open station
var _craft_all := false
var _count := {}                          # ingredient -> amount in the inventory (cache for one refresh)
var _pick_a := -1                         # anvil / altar: chosen gear slot
var _pick_b := -1
var _panel_box: VBoxContainer
var _status: Label
var _grid: ItemGrid

func open_inventory() -> void:
	if blocking(): return
	_station = ""
	_build()
func open_edit() -> void:
	_creative_tab = "구조물"
	open_inventory()
func open_station(kind: String, d: Dictionary) -> void:
	if _screen: _screen.queue_free(); _screen = null
	_slots.clear()
	_station = kind
	_data = d
	_box = d if kind in ["box", "vault", "bag"] else {}
	_pick_a = -1
	_pick_b = -1
	_craft_search = ""
	if kind in ["sign", "waypoint", "trade"]: _build_small()
	else: _build()
func station_closed() -> void:
	if _screen and _station != "": _free_screen()
func update_box(b: Dictionary) -> void:
	if not _station in ["box", "vault", "bag"]: return
	_box = b
	refresh()
func close_screen() -> void:
	Net.request(["close"])
	_free_screen()
func _free_screen() -> void:
	if _screen: _screen.queue_free()
	_screen = null
	_station = ""
	_slots.clear()
	_craft_list = null
	_panel_box = null
	_grid = null
	_structs = null
	_tip.visible = false
	if not blocking(): game.capture(true)

func _slot(where: String, i: int, size_ := 46.0) -> SlotView:
	var s := SlotView.new(size_)
	s.clicked.connect(func(b: int, sh: bool) -> void: Net.request(["click", where, i, b, sh or _quick]))
	s.dragged.connect(func(p: Vector2) -> void:           # drag & drop: pick up here, put down there
		for o: SlotView in _slots.values():
			if o != s and o.is_visible_in_tree() and o.get_global_rect().has_point(p):
				Net.request(["click", where, i, 0, false])
				o.clicked.emit(0, false)
				if game.cursor != null: s.clicked.emit(0, false)
				return)
	s.hovered.connect(_hover)
	_slots["%s:%d" % [where, i]] = s
	return s
func _hover(s: Control, on: bool) -> void:
	_tip.visible = on and s.stack != null
	if not _tip.visible: return
	_tip.text = describe(s.stack)
	_tip.reset_size()

const ROMAN := ["", "I", "II", "III", "IV", "V"]
static func describe(st: Dictionary) -> String:
	var it := Reg.item(st.id)
	var t: String = st.get("nm", it.get("name", st.id))
	if st.has("nm"): t += " (%s)" % it.get("name", "")
	for k: String in st.get("e", {}): t += "\n◆ %s %s" % [Reg.engravings[k].name, ROMAN[int(st.e[k])]]
	if it.has("damage"): t += "\n공격력 %s · 공격 간격 %.1f초" % [str(it.damage), float(it.get("cooldown", .3))]
	if it.has("speed") and it.has("tool"): t += "\n채굴 속도 %s · 등급 %d" % [str(it.speed), int(it.get("tier", 0))]
	if it.has("bow"): t += "\n활 위력 %s" % str(it.get("power", 1))
	if it.has("armor"): t += "\n방어력 %s" % str(it.armor)
	if it.has("shield"): t += "\n막기 %d%%" % int(float(it.shield) * 100)
	if it.has("food"): t += "\n배고픔 +%s · 포만 +%s" % [str(it.food), str(it.get("sat", 0))]
	if it.has("heal"): t += "\n체력 +%s" % str(it.heal)
	if it.has("effect"): t += "\n%s %s (%d초)" % [Reg.effects[it.effect[0]].name, ROMAN[int(it.effect[2]) + 1], int(it.effect[1])]
	for k: String in it.get("passive", {}): t += "\n착용 시: %s %s" % [Reg.effects[k].name, ROMAN[int(it.passive[k])]]
	if it.has("set") and Reg.armor_sets.has(it.set): t += "\n4부위 세트: " + ", ".join(Reg.armor_sets[it.set].keys().map(func(k: String) -> String: return Reg.effects[k].name))
	if it.has("engrave"): t += "\n적용: " + ", ".join(Reg.engravings[it.engrave[0]].on.map(func(o: String) -> String: return {"sword": "근접 무기", "tool": "도구", "any": "모든 장비", "armor": "방어구", "bow": "활", "rod": "낚싯대"}[o]))
	if it.get("mat", "") != "" and it.has("durability"): t += "\n수리 재료: " + Reg.ingredient_name(it.mat)
	if it.has("durability"): t += "\n내구도 %d/%d" % [int(it.durability) - int(st.get("d", 0)), int(it.durability)]
	if it.get("desc", "") != "": t += "\n" + it.desc
	return t

func _frame() -> HBoxContainer:
	game.capture(false)
	game.touch.reset()
	var creative := game.mode == "creative" and _station == ""
	var bg := ColorRect.new()
	bg.color = Color(.03, .02, .06, .5)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and game.cursor != null:
			if creative: Net.request(["creative", game.cursor.id, -1])
			else: Net.request(["click", "out", 0, 0 if e.button_index == MOUSE_BUTTON_LEFT else 1, false]))
	_screen = bg
	_root.add_child(bg)
	_root.move_child(_cursor, -1)
	_root.move_child(_tip, -1)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add_child(h)
	return h

func _build() -> void:
	var h := _frame()
	var creative := game.mode == "creative" and _station == ""
	var gear: bool = _station == "station" and _data.station in ["anvil", "altar"]
	if creative: h.add_child(_creative_panel())
	elif _station in ["", "workbench", "station"]: if not gear: h.add_child(_craft_panel())
	var v := VBoxContainer.new()
	h.add_child(v)
	var quick := CheckButton.new()
	quick.text = "빠른 이동"
	quick.button_pressed = _quick
	quick.toggled.connect(func(on: bool) -> void: _quick = on)
	var bar: Array = [Kit.label(str(_box.get("name", _data.get("name", ""))) if _station in ["box", "station", "vault", "bag"] else TITLES[_station], 22, Color("d8c4ff")), Kit.spacer(), quick]
	bar.append(Kit.button("정렬", func() -> void: Net.request(["sort", "box" if _box.get("t", "") == "chest" else "inv"]), 60))
	v.add_child(Kit.row(bar + [Kit.button("X", close_screen, 44)]))
	if _box.get("t", "") == "chest":
		var g := GridContainer.new()
		g.columns = 9
		for i in _box.s.size(): g.add_child(_slot("box", i, 46 if _box.s.size() <= 27 else 38))
		v.add_child(g)
		v.add_child(Kit.label("인벤토리", 16, Kit.DIM))
	elif _station == "box": v.add_child(_machine_panel())
	elif gear: v.add_child(_gear_panel())
	else:
		if _station in ["", "workbench"] and not creative: v.add_child(_grid_panel())
		if _station == "":
			var a := HBoxContainer.new()
			for i in 6:
				var s := _slot("armor", i)
				s.ghost = ARMOR_SLOTS[i]
				a.add_child(s)
			_status = Kit.label("", 14, Kit.DIM)
			a.add_child(_status)
			v.add_child(a)
	for part: Array in [range(9, 36), range(9)]:
		var g := GridContainer.new()
		g.columns = 9
		for i: int in part: g.add_child(_slot("inv", i))
		v.add_child(g)
	v.add_child(Kit.label("길게 눌러 절반 · 끌어서 옮기기 · 바깥을 눌러 버리기" if Settings.is_touch() else "좌클릭 이동 · 우클릭 절반/하나 · 끌어서 옮기기 · Shift+클릭 빠른 이동 · 바깥 클릭 버리기", 13, Kit.DIM))
	refresh()
	if not Input.get_connected_joypads().is_empty() and _slots.has("inv:0"): _slots["inv:0"].grab_focus.call_deferred()

func _grid_panel() -> Control:
	var w := 3 if _station == "workbench" else 2
	var g := GridContainer.new()
	g.columns = w
	for i in w * w: g.add_child(_slot("grid", i))
	var o := _slot("craft", 0, 60)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ar := Kit.label("→", 34, Kit.ACCENT)
	var r := Kit.row([g, ar, o])
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	return r

func refresh() -> void:
	if _screen == null: return
	for i in 36: if _slots.has("inv:%d" % i):
		_slots["inv:%d" % i].selected = i == (game.sel if _pick_a < 0 else _pick_a)
		_slots["inv:%d" % i].put(game.inv[i])
	for i in 6: if _slots.has("armor:%d" % i): _slots["armor:%d" % i].put(game.armor[i] if i < game.armor.size() else null)
	for i in 9: if _slots.has("grid:%d" % i): _slots["grid:%d" % i].put(game.grid[i])
	if _slots.has("craft:0"): _slots["craft:0"].put(game.craft_out)
	if _status and is_instance_valid(_status):
		var st: Array = game.stats
		_status.text = " %s\n 레벨 %d · 방어 %d" % [game.pname, int(sqrt(st[4] / 7.0)), int(st[5])]
	if _box.has("s"):
		for i in _box.s.size(): if _slots.has("box:%d" % i): _slots["box:%d" % i].put(_box.s[i])
		if _box.t in ["furnace", "machine"] and _furnace_bars.size() == 2 and is_instance_valid(_furnace_bars[0]):
			_furnace_bars[0].value = _box.get("burn", 0.0) / maxf(.1, _box.get("max", 1.0))
			_furnace_bars[1].value = _box.get("prog", 0.0)
	_cursor.queue_redraw()
	if _craft_list: _fill_crafts()
	if _panel_box: _fill_gear()

func _bar() -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = 1
	p.step = .01
	p.show_percentage = false
	p.custom_minimum_size = Vector2(110, 20)
	return p
func _machine_panel() -> Control:
	var d := Machines.def_of(_box)
	var kind := Machines.kind_of(_box)
	var n := int(d.inputs)
	var g := GridContainer.new()
	g.columns = mini(3, n)
	for i in n:
		var s := _slot("box", i, 52)
		s.ghost = "재료"
		g.add_child(s)
	var l := VBoxContainer.new()
	l.add_child(g)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_furnace_bars = [_bar(), _bar()]
	if Machines.fuel_slot(_box) >= 0:
		var f := _slot("box", n, 52)
		f.ghost = "연료"
		l.add_child(f)
		col.add_child(Kit.label("연료" if not d.fuel is String else Reg.item_name(d.fuel), 13, Kit.DIM))
		col.add_child(_furnace_bars[0])
	col.add_child(Kit.label("진행", 13, Kit.DIM))
	col.add_child(_furnace_bars[1])
	var o := _slot("box", _box.s.size() - 1, 60)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := Kit.row([l, col, o])
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	var v := VBoxContainer.new()
	v.add_child(r)
	# what this machine can make: hover for the ingredients
	var s := Kit.scroll(104)
	var gr := GridContainer.new()
	gr.columns = 10
	s[1].add_child(gr)
	var shown := {}
	for st: String in d.get("recipes", [kind]):
		for rc: Dictionary in Reg.by_station.get(st, []):
			if d.has("group") and rc.get("group", "") != d.group or gr.get_child_count() >= 200: continue
			var c := SlotView.new(38)
			c.stack = Inv.make(rc.out, int(rc.count))
			c.modulate.a = 1.0 if rc["in"].keys().any(func(k: String) -> bool: return _have(k) > 0) else .45
			c.hovered.connect(func(_s: Control, on: bool) -> void:
				_tip.visible = on
				_tip.text = "%s ×%d\n%s\n%.0f초" % [Reg.item_name(rc.out), int(rc.count), _needs(rc), float(rc.get("time", 8)) / Reg.machine_speed(kind, rc)]
				_tip.reset_size())
			gr.add_child(c)
	v.add_child(s[0])
	return v

func _have(k: String) -> int:
	if not _count.has(k): _count[k] = Inv.count(game.inv, k)
	return _count[k]
func _needs(r: Dictionary) -> String:
	var need: Array[String] = []
	for k: String in r["in"]: need.append("%s %d/%d" % [Reg.ingredient_name(k), _have(k), int(r["in"][k])])
	return ", ".join(need)

func _craft_panel() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 390
	v.add_child(Kit.row([Kit.label("조합법", 22, Color("d8c4ff")), Kit.spacer(), Kit.label("클릭: 바로 제작 · 우클릭: 격자에 놓기", 12, Kit.DIM)]))
	var e := Kit.edit("조합법 검색…", _craft_search)
	e.text_changed.connect(func(t: String) -> void: _craft_search = t; _fill_crafts())
	var o := CheckButton.new()
	o.text = "가능"
	o.button_pressed = _craft_only
	o.toggled.connect(func(on: bool) -> void: _craft_only = on; _fill_crafts())
	var a := CheckButton.new()
	a.text = "전체"
	a.button_pressed = _craft_all
	a.toggled.connect(func(on: bool) -> void: _craft_all = on; _fill_crafts())
	v.add_child(Kit.row([e, o, a]))
	var s := Kit.scroll(380)
	v.add_child(s[0])
	_craft_list = s[1]
	return v

static func station_name(s: String) -> String:
	if s == "hand": return "손"
	if s == "workbench": return "제작대"
	if Reg.machines.has(s): return Reg.machines[s].name
	for b: Dictionary in Reg.blocks: if b.get("station", "") == s: return b.name
	return s
func _fill_crafts() -> void:
	var sig := str(game.inv) + _craft_search + str(_craft_only) + _station + str(_craft_all)
	if _craft_list.get_meta("sig", "") == sig: return
	_craft_list.set_meta("sig", sig)
	_count.clear()
	for c in _craft_list.get_children(): c.queue_free()
	var here := ["hand"]
	if _station == "workbench": here = ["workbench", "hand"]
	elif _station == "station": here = [_data.station]
	var pool: Array = Reg.recipes if _craft_all else []
	if not _craft_all: for st: String in here: pool = pool + Reg.by_station.get(st, [])
	var n := 0
	for r: Dictionary in pool:
		if _craft_search != "" and not Reg.item_name(r.out).contains(_craft_search): continue
		var can := true
		for k: String in r["in"]: if _have(k) < int(r["in"][k]): can = false; break
		if can and r["in"].size() > 1: can = Inv.craftable(game.inv, r, 1) > 0
		if _craft_only and not can: continue
		n += 1
		if n > 90: continue
		var ok: bool = can and r.station in here
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 54)
		b.disabled = not ok
		b.pressed.connect(func() -> void: Net.request(["craft", r.id, 64 if Input.is_key_pressed(KEY_SHIFT) or _quick else 1]))
		b.gui_input.connect(func(ev: InputEvent) -> void: if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT: Net.request(["fill", r.id]))
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 0)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(Kit.label(Reg.item_name(r.out) + (" ×%d" % int(r.count) if r.count > 1 else "") + ("  [%s]" % station_name(r.station) if _craft_all else ""), 16, Kit.TEXT if ok else Kit.DIM))
		t.add_child(Kit.label(_needs(r), 12, Kit.DIM))
		row.add_child(_icon(r.out, 38))
		row.add_child(t)
		b.add_child(row)
		_craft_list.add_child(b)
	if n == 0: _craft_list.add_child(Kit.label("만들 수 있는 조합법이 없습니다.\n'가능'을 끄면 전체가 보입니다." + ("\n더 많은 조합법은 제작대와 전용 작업대에서!" if _station == "" else ""), 14, Kit.DIM))
	elif n > 90: _craft_list.add_child(Kit.label("%d개 더 있습니다. 검색으로 좁혀 보세요." % (n - 90), 14, Kit.DIM))

# ---- anvil & altar
func _gear_panel() -> Control:
	_panel_box = VBoxContainer.new()
	_panel_box.custom_minimum_size = Vector2(430, 190)
	return _panel_box
func _picker(label: String, f: Callable, cur: int, set_: Callable) -> Control:
	var g := GridContainer.new()
	g.columns = 9
	for i in 36:
		if game.inv[i] == null or not f.call(game.inv[i]): continue
		var s := SlotView.new(40)
		s.stack = game.inv[i]
		s.selected = i == cur
		s.hovered.connect(_hover)
		s.clicked.connect(func(_b: int, _s: bool) -> void: set_.call(i); refresh())
		g.add_child(s)
	var v := VBoxContainer.new()
	v.add_child(Kit.label(label if g.get_child_count() > 0 else label + " — 인벤토리에 없습니다", 14, Kit.DIM))
	v.add_child(g)
	return v
func _fill_gear() -> void:
	for c in _panel_box.get_children(): c.queue_free()
	var is_gear := func(s: Dictionary) -> bool: return float(Reg.item(s.id).get("durability", 0)) > 0
	if _pick_a >= 0 and (game.inv[_pick_a] == null or not is_gear.call(game.inv[_pick_a])): _pick_a = -1
	_panel_box.add_child(_picker("① 장비 선택", is_gear, _pick_a, func(i: int) -> void: _pick_a = i))
	var send := func(op: String, text := "") -> void: if _pick_a < 0: toast("장비를 먼저 고르세요") else: Net.request(["station", op, _pick_a, _pick_b, text])
	if _data.station == "anvil":
		_panel_box.add_child(_picker("② 각인서 선택", func(s: Dictionary) -> bool: return Reg.item(s.id).has("engrave"), _pick_b, func(i: int) -> void: _pick_b = i))
		var n := Kit.edit("새 이름", str(game.inv[_pick_a].get("nm", "")) if _pick_a >= 0 else "", 24)
		_panel_box.add_child(Kit.row([Kit.button("수리", send.bind("repair")), Kit.button("각인", send.bind("engrave")), n, Kit.button("이름", func() -> void: send.call("rename", n.text))]))
		_panel_box.add_child(Kit.label("수리: 재료 1개 + 경험치 5 · 각인: 단계당 경험치 15 · 이름: 3   (보유 %d)" % game.stats[4], 13, Kit.DIM))
	else:
		_panel_box.add_child(Kit.row([Kit.button("무작위 각인", send.bind("random")), Kit.button("각인을 책으로 추출", send.bind("extract"))]))
		_panel_box.add_child(Kit.label("각인: 자수정 가루 3 + 경험치 30 (주변 책장이 많을수록 강력) · 추출: 책 1 + 경험치 10   (보유 %d)" % game.stats[4], 13, Kit.DIM, true))

# ---- trade / waypoint / sign
func _build_small() -> void:
	var h := _frame()
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 520
	h.add_child(v)
	v.add_child(Kit.row([Kit.label(_data.get("name", TITLES[_station]), 22, Color("d8c4ff")), Kit.spacer(), Kit.button("X", close_screen, 44)]))
	match _station:
		"trade":
			v.add_child(Kit.label("“%s”" % _data.talk, 15, Kit.DIM, true))
			var s := Kit.scroll(330)
			v.add_child(s[0])
			for i in _data.trades.size():
				var t: Array = _data.trades[i]
				var b := Kit.button("%s ×%d   →   %s ×%d" % [Reg.ingredient_name(t[0]), int(t[1]), Reg.item_name(t[2]), int(t[3])], func() -> void: Net.request(["trade", i]))
				b.icon = Reg.icon(t[2])
				b.expand_icon = true
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.custom_minimum_size.y = 50
				b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				s[1].add_child(b)
		"waypoint":
			v.add_child(Kit.label("방문한 이정표로 순간이동합니다.", 15, Kit.DIM))
			var s := Kit.scroll(300)
			v.add_child(s[0])
			for i in _data.marks.size():
				var m: Array = _data.marks[i]
				var b := Kit.button("%s%s" % [m[1], "  (현재 위치)" if m[0] == _data.here else "  — %d블록" % int(Vector3(m[0]).distance_to(game.pos))], func() -> void: Net.request(["warp", i]))
				b.disabled = m[0] == _data.here
				s[1].add_child(b)
		"sign":
			var e := Kit.edit("표지판에 쓸 내용 (80자)", _data.text, 80)
			var done := func(_t := "") -> void: Net.request(["sign", _data.pos, e.text]); close_screen()
			e.text_submitted.connect(done)
			v.add_child(e)
			v.add_child(Kit.button("완료", done))
			e.grab_focus.call_deferred()

func _icon(id: String, s: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Reg.icon(id)
	t.custom_minimum_size = Vector2(s, s)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

# ---- creative
func _creative_panel() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 440
	v.add_child(Kit.row([Kit.button("아이템", func() -> void: _creative_tab = "아이템"; _reopen()), Kit.button("구조물 · 월드 편집", func() -> void: _creative_tab = "구조물"; _reopen())]))
	if _creative_tab == "구조물":
		v.add_child(_edit_panel())
		return v
	var e := Kit.edit("아이템 검색…", _creative_search)
	e.text_changed.connect(func(t: String) -> void: _creative_search = t; _fill_creative())
	v.add_child(Kit.row([e, Kit.option(CATS, _creative_cat, func(c: String) -> void: _creative_cat = c; _fill_creative())]))
	_grid = ItemGrid.new()
	_grid.hovered.connect(_hover)
	_grid.picked.connect(func(id: String, sh: bool) -> void:
		if game.cursor != null: Net.request(["creative", id, -1])
		elif sh or _quick or Settings.is_touch(): Net.request(["creative", id, game.sel + 1])
		else: Net.request(["creative", id, 0]))
	v.add_child(_grid.scroller(Vector2(0, 380)))
	_fill_creative()
	return v
func _reopen() -> void:
	_screen.queue_free()
	_screen = null
	_slots.clear()
	_grid = null
	_structs = null
	_build()
func _fill_creative() -> void:
	var ids: Array[String] = []
	var q := _creative_search.to_lower().replace(" ", "")
	for id in Reg.item_order:
		var it := Reg.item(id)
		if it.get("hidden", false) or (_creative_cat != "전체" and it.category != _creative_cat): continue
		if q != "" and not str(it.name).replace(" ", "").contains(q) and not id.contains(q): continue
		ids.append(id)
	_grid.show_items(ids)

func _edit_panel() -> Control:
	var v := VBoxContainer.new()
	var ed := func(op: String, arg := "") -> void: Net.request(["edit", op, arg])
	v.add_child(Kit.label("건축 지팡이: 부수기=지점1, 놓기=지점2. 결과는 바라보는 앞쪽에 배치됩니다.", 13, Kit.DIM, true))
	v.add_child(Kit.row([Kit.button("발밑=지점1", ed.bind("pos1")), Kit.button("발밑=지점2", ed.bind("pos2")), Kit.button("되돌리기", ed.bind("undo"))]))
	v.add_child(Kit.row([Kit.button("복사", ed.bind("copy")), Kit.button("붙여넣기", ed.bind("paste")), Kit.button("90° 회전", ed.bind("rotate"))]))
	var held := func() -> String: return game.held_id() if Reg.block_ids.has(game.held_id()) else ""
	var fill := func(op: String) -> void:
		var b: String = held.call()
		if b == "": toast("채울 블록을 손에 들어주세요")
		else: ed.call(op, b)
	v.add_child(Kit.row([Kit.button("채우기(손)", fill.bind("fill")), Kit.button("벽(손)", fill.bind("walls")), Kit.button("교체(손)", fill.bind("replace")), Kit.button("지우기", ed.bind("fill", "air"))]))
	var n := Kit.edit("구조물 이름", "", 24)
	v.add_child(Kit.row([n, Kit.button("선택 영역 저장", func() -> void: ed.call("save", n.text))]))
	var s := Kit.scroll(150)
	_structs = s[1]
	v.add_child(s[0])
	ed.call_deferred("list")
	return v
func structures(names: Array) -> void:
	if _structs == null: return
	for c in _structs.get_children(): c.queue_free()
	for n: String in names:
		_structs.add_child(Kit.button(n, func() -> void:
			Net.request(["edit", "load", n])
			Net.request(["edit", "paste", ""])))

# ------------------------------------------------------------------ pause / death / sleep
func open_pause() -> void:
	if _pause or _death: return
	if _screen: close_screen()
	game.capture(false)
	game.touch.reset()
	App.capture_thumb()
	var m := Kit.modal("일시 정지", 420)
	_pause = m[0]
	var v: VBoxContainer = m[1]
	var cont := Kit.button("계속하기", close_pause)
	v.add_child(cont)
	cont.grab_focus.call_deferred()
	v.add_child(Kit.button("설정", func() -> void: App.show_settings()))
	if game.server and not OS.has_feature("web") and not Net.hosting: v.add_child(Kit.button("멀티플레이로 열기", func() -> void: App.show_host_dialog()))
	elif Net.hosting: v.add_child(Kit.label("방 '%s' 열림 — 포트 %d" % [Net.room.name, Net.room.port], 14, Kit.DIM))
	var pl: Array[String] = []
	for p: Array in game.players_list: pl.append(p[0] + (" ★" if p[2] else ""))
	v.add_child(Kit.label("접속자 (%d): %s" % [pl.size(), ", ".join(pl)], 14, Kit.DIM, true))
	v.add_child(Kit.label("도움말: 채팅창에 /도움말", 13, Kit.DIM))
	v.add_child(Kit.button("저장하고 나가기" if game.server else "나가기", func() -> void: App.leave_game()))
	_root.add_child(_pause)
func close_pause() -> void:
	if _pause: _pause.queue_free()
	_pause = null
	if not blocking(): game.capture(true)
func show_death(why: String) -> void:
	hide_death()
	if _screen: _free_screen()
	_boss = []
	close_chat()
	game.capture(false)
	game.touch.reset()
	var m := Kit.modal("쓰러졌습니다", 420, 0, .35)
	_death = m[0]
	_death.color = Color(.35, 0, .05, .5)
	var l := Kit.label(why, 18, Kit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m[1].add_child(l)
	m[1].add_child(Kit.button("부활하기", func() -> void: Net.request(["respawn"])))
	m[1].add_child(Kit.button("메인 메뉴로", func() -> void: App.leave_game()))
	_root.add_child(_death)
func hide_death() -> void:
	if _death: _death.queue_free()
	_death = null
	if not blocking(): game.capture(true)
func show_sleep(on: bool) -> void:
	if _sleep: _sleep.queue_free(); _sleep = null
	if on:
		_sleep = ColorRect.new()
		_sleep.color = Color(.02, .01, .06, .85)
		_sleep.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sleep.theme = Kit.theme()
		var cc := CenterContainer.new()
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		var v := VBoxContainer.new()
		v.add_child(Kit.label("잠자는 중… 모두 잠들면 아침이 됩니다", 24))
		v.add_child(Kit.button("일어나기", func() -> void:
			Net.request(["wake"])
			game.sleeping = false
			show_sleep(false)))
		cc.add_child(v)
		_sleep.add_child(cc)
		_root.add_child(_sleep)
		game.capture(false)
	elif not blocking(): game.capture(true)
