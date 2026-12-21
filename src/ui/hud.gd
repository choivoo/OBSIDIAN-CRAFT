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
var _creative_grid: GridContainer
var _creative_cat := "전체"
var _creative_search := ""
var _creative_tab := "아이템"
var _structs: VBoxContainer
var _furnace_bars: Array = []
var _name_t := 0.0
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
	_cursor.position = _root.get_local_mouse_position()
	_cursor.visible = _screen != null
	if _tip.visible: _tip.position = (_cursor.position + Vector2(18, 12)).min(_root.size - _tip.size)
	_bars.visible = game.ready_ and not hidden
	_bars.queue_redraw()
	_debug.visible = debug or Settings.g("show_fps")
	if debug: _debug.text = _debug_text()
	elif Settings.g("show_fps"): _debug.text = "%d FPS" % Engine.get_frames_per_second()

func _debug_text() -> String:
	var p := game.pos
	var w := game.world
	var l := w.get_light(floori(p.x), clampi(floori(p.y + 1), 0, 127), floori(p.z))
	var rs := game.renderer.stats
	var s := "Obsidian Craft %s · %d FPS · 드로우콜 %d\n" % [Addons.GAME_VERSION, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	s += "위치 %.1f / %.1f / %.1f · 청크 %d,%d\n빛 하늘 %d 블록 %d · 시간 %.2f · %d일차 · %s\n" % [p.x, p.y, p.z, floori(p.x) >> 4, floori(p.z) >> 4, l >> 4, l & 15, game.time, game.day, game.weather]
	s += "청크 %d · 메시 %d (평균 %.1fms, 대기 %d) · 엔티티 %d\n" % [w.chunks.size(), rs.meshes, rs.mesh_us / 1000.0 / maxi(1, rs.meshes), rs.pending, game.ents.list.size()]
	if game.server: s += "생성 평균 %.1fms · 조명 %.1fms · 서버 틱 %.2fms · 바이옴 %s\n" % [w.stats.gen_us / 1000.0 / maxi(1, w.stats.gen), w.stats.light_us / 1000.0 / maxi(1, w.stats.light), game.server.tick_us / 1000.0, WorldGenerator.BIOME_NAMES[w.gen.biome_at(floori(p.x), floori(p.z))]]
	else: s += "핑 %dms\n" % game.ping_ms
	if not game.target.is_empty(): s += "대상 %s %s" % [Reg.blocks[game.target.id].name, game.target.pos]
	return s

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
func open_inventory() -> void:
	if blocking(): return
	_station = ""
	_build()
func open_edit() -> void:
	_creative_tab = "구조물"
	open_inventory()
func open_station(kind: String, box: Dictionary) -> void:
	_station = kind
	_box = box
	if _screen: _screen.queue_free(); _screen = null
	_build()
func station_closed() -> void:
	if _screen and _station != "": _free_screen()
func update_box(b: Dictionary) -> void:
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
	_creative_grid = null
	_structs = null
	_tip.visible = false
	if not blocking(): game.capture(true)

func _slot(where: String, i: int, size_ := 46.0) -> SlotView:
	var s := SlotView.new(size_)
	s.clicked.connect(func(b: int, sh: bool) -> void: Net.request(["click", where, i, b, sh or _quick]))
	s.hovered.connect(_hover)
	_slots["%s:%d" % [where, i]] = s
	return s
func _hover(s: SlotView, on: bool) -> void:
	_tip.visible = on and s.stack != null
	if not _tip.visible: return
	var it := Reg.item(s.stack.id)
	var t: String = it.get("name", s.stack.id)
	if it.has("damage"): t += "\n공격력 %s" % str(it.damage)
	if it.has("armor"): t += "\n방어력 %s" % str(it.armor)
	if it.has("food"): t += "\n배고픔 +%s" % str(it.food)
	if it.has("durability"): t += "\n내구도 %d/%d" % [int(it.durability) - int(s.stack.get("d", 0)), int(it.durability)]
	_tip.text = t
	_tip.reset_size()

func _build() -> void:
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
	if creative: h.add_child(_creative_panel())
	elif _station in ["", "workbench"]: h.add_child(_craft_panel())
	var v := VBoxContainer.new()
	h.add_child(v)
	var quick := CheckButton.new()
	quick.text = "빠른 이동"
	quick.button_pressed = _quick
	quick.toggled.connect(func(on: bool) -> void: _quick = on)
	v.add_child(Kit.row([Kit.label({"": "인벤토리", "workbench": "인벤토리", "chest": "상자", "furnace": "화로"}[_station], 22, Color("d8c4ff")), Kit.spacer(), quick, Kit.button("✕", close_screen, 44)]))
	if _station == "chest":
		var g := GridContainer.new()
		g.columns = 9
		for i in 27: g.add_child(_slot("box", i))
		v.add_child(g)
		v.add_child(Kit.label("인벤토리", 16, Kit.DIM))
	elif _station == "furnace": v.add_child(_furnace_panel())
	elif not creative or true:
		var a := HBoxContainer.new()
		var names := ["투구", "흉갑", "각반", "장화"]
		for i in 4:
			var s := _slot("armor", i)
			s.ghost = names[i]
			a.add_child(s)
		var st: Array = game.stats
		a.add_child(Kit.label("  %s · 레벨 %d · 방어 %d" % [game.pname, int(sqrt(st[4] / 7.0)), int(st[5])], 15, Kit.DIM))
		v.add_child(a)
	var g2 := GridContainer.new()
	g2.columns = 9
	for i in range(9, 36): g2.add_child(_slot("inv", i))
	v.add_child(g2)
	var g3 := GridContainer.new()
	g3.columns = 9
	for i in 9: g3.add_child(_slot("inv", i))
	v.add_child(g3)
	v.add_child(Kit.label("길게 눌러 절반 · 바깥을 눌러 버리기" if Settings.is_touch() else "좌클릭 이동 · 우클릭 절반/하나 · Shift+클릭 빠른 이동 · 바깥 클릭 버리기", 13, Kit.DIM))
	refresh()

func refresh() -> void:
	if _screen == null: return
	for i in 36: if _slots.has("inv:%d" % i):
		_slots["inv:%d" % i].selected = i == game.sel
		_slots["inv:%d" % i].put(game.inv[i])
	for i in 4: if _slots.has("armor:%d" % i): _slots["armor:%d" % i].put(game.armor[i])
	if _box.has("s"):
		for i in _box.s.size(): if _slots.has("box:%d" % i): _slots["box:%d" % i].put(_box.s[i])
		if _station == "furnace" and _furnace_bars.size() == 2 and is_instance_valid(_furnace_bars[0]):
			_furnace_bars[0].value = _box.burn / maxf(.1, _box.max)
			_furnace_bars[1].value = _box.prog
	_cursor.queue_redraw()
	if _craft_list: _fill_crafts()

func _furnace_panel() -> Control:
	var v := VBoxContainer.new()
	var a := _slot("box", 0, 52)
	a.ghost = "재료"
	var b := _slot("box", 1, 52)
	b.ghost = "연료"
	var c := _slot("box", 2, 60)
	_furnace_bars = []
	for i in 2:
		var p := ProgressBar.new()
		p.max_value = 1
		p.step = .01
		p.show_percentage = false
		p.custom_minimum_size = Vector2(110, 20)
		_furnace_bars.append(p)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	for x: Control in [Kit.label("불꽃", 13, Kit.DIM), _furnace_bars[0], Kit.label("제련", 13, Kit.DIM), _furnace_bars[1]]: col.add_child(x)
	var l := VBoxContainer.new()
	l.add_child(a)
	l.add_child(b)
	var r := Kit.row([l, col, c])
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(r)
	return v

func _craft_panel() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 380
	v.add_child(Kit.label("제작대 제작" if _station == "workbench" else "손 제작", 22, Color("d8c4ff")))
	var e := Kit.edit("조합법 검색…", _craft_search)
	e.text_changed.connect(func(t: String) -> void: _craft_search = t; _fill_crafts())
	var o := CheckButton.new()
	o.text = "가능"
	o.button_pressed = _craft_only
	o.toggled.connect(func(on: bool) -> void: _craft_only = on; _fill_crafts())
	v.add_child(Kit.row([e, o]))
	var s := Kit.scroll(330)
	v.add_child(s[0])
	_craft_list = s[1]
	return v

func _fill_crafts() -> void:
	var sig := str(game.inv) + _craft_search + str(_craft_only) + _station
	if _craft_list.get_meta("sig", "") == sig: return
	_craft_list.set_meta("sig", sig)
	for c in _craft_list.get_children(): c.queue_free()
	var n := 0
	for r: Dictionary in Reg.recipes:
		if r.station == "furnace" or (r.station == "workbench" and _station != "workbench"): continue
		if _craft_search != "" and not Reg.item_name(r.out).contains(_craft_search): continue
		var can := Inv.craftable(game.inv, r, 1)
		if _craft_only and can < 1: continue
		n += 1
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 54)
		b.disabled = can < 1
		b.pressed.connect(func() -> void: Net.request(["craft", r.id, 64 if Input.is_key_pressed(KEY_SHIFT) or _quick else 1]))
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := _icon(r.out, 38)
		var need: Array[String] = []
		for k: String in r["in"]: need.append("%s %d/%d" % [Reg.ingredient_name(k), Inv.count(game.inv, k), int(r["in"][k])])
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 0)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(Kit.label(Reg.item_name(r.out) + (" ×%d" % int(r.count) if r.count > 1 else ""), 16, Kit.TEXT if can else Kit.DIM))
		t.add_child(Kit.label(", ".join(need), 12, Kit.DIM))
		row.add_child(icon)
		row.add_child(t)
		b.add_child(row)
		_craft_list.add_child(b)
	if n == 0: _craft_list.add_child(Kit.label("만들 수 있는 조합법이 없습니다.\n'가능'을 끄면 전체가 보입니다." + ("" if _station == "workbench" else "\n더 많은 조합법은 제작대에서!"), 14, Kit.DIM))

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
	v.add_child(Kit.row([e, Kit.option(["전체", "자연", "건축", "기능", "도구", "전투", "재료", "음식"], _creative_cat, func(c: String) -> void: _creative_cat = c; _fill_creative())]))
	var s := ScrollContainer.new()
	s.custom_minimum_size = Vector2(0, 340)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_creative_grid = GridContainer.new()
	_creative_grid.columns = 8
	s.add_child(_creative_grid)
	v.add_child(s)
	_fill_creative()
	return v
func _reopen() -> void:
	_screen.queue_free()
	_screen = null
	_slots.clear()
	_creative_grid = null
	_structs = null
	_build()
func _fill_creative() -> void:
	for c in _creative_grid.get_children(): c.queue_free()
	for id in Reg.item_order:
		var it := Reg.item(id)
		if it.get("hidden", false) or (_creative_cat != "전체" and it.category != _creative_cat): continue
		if _creative_search != "" and not it.name.contains(_creative_search) and not id.contains(_creative_search.to_lower()): continue
		var s := SlotView.new(48)
		s.stack = {"id": id, "n": 1, "d": 0}
		s.hovered.connect(_hover)
		s.clicked.connect(func(_b: int, sh: bool) -> void:
			if game.cursor != null: Net.request(["creative", id, -1])
			elif sh or _quick or Settings.is_touch(): Net.request(["creative", id, game.sel + 1])
			else: Net.request(["creative", id, 0]))
		_creative_grid.add_child(s)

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
	v.add_child(Kit.button("계속하기", close_pause))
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
