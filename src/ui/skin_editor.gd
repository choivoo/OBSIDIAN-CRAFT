class_name SkinEditor
extends RefCounted
## Player look editor with a live 3D preview.

const COLORS := [["피부", "skin", "d8a880"], ["머리카락", "hair", "3a2418"], ["눈", "eyes", "1a1a20"], ["상의", "shirt", "6b3fb0"], ["무늬 색", "accent", "f0c84a"], ["하의", "pants", "2f3550"], ["신발", "shoes", "2a2024"]]
const CHOICES := [["머리 모양", "style", {"짧은 머리": "short", "긴 머리": "long", "묶은 머리": "tail", "뾰족 머리": "spiky", "민머리": "none"}],
	["옷 무늬", "wear", {"민무늬": "cloth", "줄무늬": "stripes", "점무늬": "spots", "조각 무늬": "patch", "털옷": "fur", "비늘": "scales"}],
	["장식", "extra", {"없음": "none", "돼지 코와 귀": "pig", "안경": "glasses", "모자": "hat", "배낭": "pack", "뿔": "horns", "수염": "beard"}]]
const PRESETS := {
	"모험가": {},
	"선돼지": {"skin": "f2a7b5", "hair": "e88a9c", "eyes": "3a1a24", "shirt": "6b3fb0", "accent": "f0c84a", "pants": "3a2a5c", "shoes": "5a2f3c", "style": "none", "wear": "stripes", "extra": "pig"},
	"광부": {"skin": "c98f68", "hair": "5a3a20", "shirt": "c8772a", "accent": "e8d050", "pants": "3a4a6a", "shoes": "3a2a1c", "style": "short", "wear": "stripes", "extra": "hat"},
	"숲지기": {"skin": "e8c09a", "hair": "8a4a1c", "eyes": "2a5a2a", "shirt": "3f7a3a", "accent": "8ab84a", "pants": "5a4226", "shoes": "3a2814", "style": "tail", "wear": "patch", "extra": "pack"},
	"용암술사": {"skin": "8a5a44", "hair": "f06a20", "eyes": "f8c030", "shirt": "2a1c24", "accent": "e84a18", "pants": "1c1820", "shoes": "501810", "style": "spiky", "wear": "scales", "extra": "horns"},
	"학자": {"skin": "f0d0b0", "hair": "d8d8e0", "eyes": "3a5a9a", "shirt": "2f4a7a", "accent": "e0e0f0", "pants": "3a3a44", "shoes": "1c1c20", "style": "long", "wear": "cloth", "extra": "glasses"}}

static func defaults() -> Dictionary:
	var d := {"style": "short", "wear": "cloth", "extra": "none"}
	for c: Array in COLORS: d[c[1]] = c[2]
	return d

## Untrusted input (network, settings file) -> complete, valid skin.
static func clean(s: Dictionary) -> Dictionary:
	var d := defaults()
	for c: Array in COLORS:
		var v := str(s.get(c[1], "")).left(8)
		if v.is_valid_html_color(): d[c[1]] = v
	for c: Array in CHOICES: if s.get(c[1]) is String and s[c[1]] in c[2].values(): d[c[1]] = s[c[1]]
	return d

static func open(parent: Node, done := Callable()) -> void:
	var m := Kit.modal("캐릭터 꾸미기", 780)
	parent.add_child(m[0])
	var skin := clean(Settings.g("skin"))
	var box := SubViewportContainer.new()
	box.custom_minimum_size = Vector2(250, 380)
	box.stretch = true
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	box.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.05, -3.3)
	cam.rotation = Vector3(0, PI, 0)
	cam.fov = 42
	vp.add_child(cam)
	var body := Node3D.new()
	body.rotation.y = .45
	vp.add_child(body)
	var mat := EntityViews.make_material()
	mat.set_shader_parameter("light", 1.0)
	var draw := func() -> void:
		for c in body.get_children(): c.queue_free()
		EntityViews.build_parts(body, EntityViews.player_parts(skin, []), {}, mat, [])
	box.gui_input.connect(func(e: InputEvent) -> void: if e is InputEventMouseMotion and e.button_mask or e is InputEventScreenDrag: body.rotation.y += e.relative.x * .012)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var refresh := [Callable()]
	refresh[0] = func() -> void:
		for c in grid.get_children(): c.queue_free()
		for c: Array in COLORS:
			grid.add_child(Kit.label(c[0], 15))
			var b := ColorPickerButton.new()
			b.custom_minimum_size = Vector2(96, 40)
			b.color = Color.from_string(skin[c[1]], Color.WHITE)
			b.edit_alpha = false
			b.color_changed.connect(func(col: Color) -> void: skin[c[1]] = col.to_html(false); draw.call())
			grid.add_child(b)
		for c: Array in CHOICES:
			grid.add_child(Kit.label(c[0], 15))
			var o := Kit.option(c[2].keys(), c[2].find_key(skin[c[1]]), func(t: String) -> void: skin[c[1]] = c[2][t]; draw.call())
			grid.add_child(o)
		draw.call()
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(Kit.option(PRESETS.keys(), "모험가", func(t: String) -> void:
		skin.merge(clean(PRESETS[t]), true)
		refresh[0].call()))
	side.add_child(grid)
	side.add_child(Kit.label("인형을 끌면 돌아갑니다. 갑옷을 입으면 그 부분은 갑옷이 보입니다.", 13, Kit.DIM, true))
	m[1].add_child(Kit.row([box, side]))
	var rnd := func() -> void:
		for c: Array in COLORS: skin[c[1]] = Color.from_hsv(randf(), randf_range(.2, .8), randf_range(.25, .95)).to_html(false)
		skin.skin = ["f0d0b0", "e8c09a", "d8a880", "c98f68", "8a5a44", "f2a7b5"].pick_random()
		for c: Array in CHOICES: skin[c[1]] = c[2].values().pick_random()
		refresh[0].call()
	m[1].add_child(Kit.row([Kit.button("무작위", rnd), Kit.button("취소", func() -> void: m[0].queue_free()), Kit.button("저장", func() -> void:
		Settings.put("skin", skin)
		m[0].queue_free()
		if done.is_valid(): done.call())]))
	refresh[0].call()
