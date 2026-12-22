class_name SettingsPanel

static func open() -> void:
	var m := App.modal("설정", 700)
	var s := Kit.scroll(minf(470, m[0].get_viewport_rect().size.y - 190))
	m[1].add_child(s[0])
	var v: VBoxContainer = s[1]
	var line := func(t: String, c: Control) -> void:
		var l := Kit.label(t, 17)
		l.custom_minimum_size.x = 220
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(Kit.row([l, c]))
	var head := func(t: String) -> void: v.add_child(Kit.label(t, 20, Color("c9adff")))
	var slide := func(t: String, k: String, a: float, b: float, st: float, fmt: String) -> void:
		var h := HSlider.new()
		h.min_value = a
		h.max_value = b
		h.step = st
		h.value = Settings.g(k)
		h.custom_minimum_size = Vector2(0, 40)
		var l := Kit.label(fmt % h.value, 16, Kit.DIM)
		l.custom_minimum_size.x = 70
		h.value_changed.connect(func(x: float) -> void: l.text = fmt % x)
		h.drag_ended.connect(func(_c: bool) -> void: Settings.put(k, int(h.value) if Settings.g(k) is int else h.value))
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.call(t, Kit.row([h, l]))
	var check := func(t: String, k: String) -> void:
		var c := CheckButton.new()
		c.button_pressed = Settings.g(k)
		c.text = "켜짐" if c.button_pressed else "꺼짐"
		c.toggled.connect(func(on: bool) -> void: c.text = "켜짐" if on else "꺼짐"; Settings.put(k, on))
		line.call(t, c)
	head.call("플레이어")
	var nm := Kit.edit("닉네임", Settings.g("name"), 16)
	nm.text_changed.connect(func(t: String) -> void: if t.strip_edges() != "": Settings.put("name", t.strip_edges()))
	line.call("닉네임", nm)
	for e: Array in [["피부", "skin"], ["머리/모자", "hair"], ["상의", "shirt"], ["하의", "pants"]]:
		var c := ColorPickerButton.new()
		c.custom_minimum_size = Vector2(80, 40)
		c.color = Color.from_string(Settings.g("skin")[e[1]], Color.WHITE)
		c.edit_alpha = false
		c.popup_closed.connect(func() -> void:
			var sk: Dictionary = Settings.g("skin").duplicate()
			sk[e[1]] = c.color.to_html(false)
			Settings.put("skin", sk))
		line.call("스킨 · " + e[0], c)
	head.call("그래픽")
	line.call("프리셋", Kit.option(Settings.PRESETS.keys(), Settings.g("preset"), func(p: String) -> void: Settings.set_preset(p); m[0].queue_free(); open()))
	slide.call("시야 거리 (청크)", "view", 3, 10, 1, "%d")
	slide.call("렌더 해상도", "scale", .5, 1, .05, "%.2f")
	slide.call("시야각", "fov", 55, 100, 1, "%d")
	line.call("최대 FPS", Kit.option([30, 60, 120, 0], int(Settings.g("fps")), func(x: int) -> void: Settings.put("fps", x)))
	check.call("부드러운 조명", "smooth")
	check.call("입자 효과", "particles")
	check.call("생물 그림자", "shadows")
	check.call("느릴 때 시야 자동 축소", "auto_quality")
	check.call("화면 흔들림", "view_bob")
	check.call("FPS 표시", "show_fps")
	slide.call("UI 크기", "ui_scale", .7, 1.6, .05, "%.2f")
	head.call("조작")
	slide.call("마우스 감도", "sens", .2, 3, .05, "%.2f")
	slide.call("컨트롤러 감도", "pad_sens", .2, 3, .05, "%.2f")
	slide.call("터치 감도", "touch_sens", .2, 3, .05, "%.2f")
	line.call("터치 조작", Kit.option(["자동", "켜기", "끄기"], Settings.g("touch"), func(x: String) -> void: Settings.put("touch", x)))
	check.call("자동 점프", "auto_jump")
	check.call("시점 상하 반전", "invert_y")
	head.call("소리")
	slide.call("전체 음량", "volume", 0, 1, .05, "%.2f")
	slide.call("음악", "music", 0, 1, .05, "%.2f")
	v.add_child(Kit.label("키보드: WASD 이동 · Space 점프 · Shift 웅크리기 · Ctrl/R 달리기 · E 인벤토리 · 1~9 핫바 · Q 버리기 · T 채팅 · F/스페이스 두 번 비행 · G 월드 편집 · F2 스크린샷 · F3 정보 · F5 시점\n컨트롤러: 왼쪽 스틱 이동 · 오른쪽 스틱 시점 · A 점프 · B 웅크리기 · RT 공격/채굴 · LT 사용 · LB/RB 핫바 · Y 인벤토리 · X 버리기 · 시작 일시 정지 (메뉴: 방향키 이동, A 선택, X 절반)", 14, Kit.DIM, true))
	m[1].add_child(Kit.button("닫기", m[0].queue_free))
