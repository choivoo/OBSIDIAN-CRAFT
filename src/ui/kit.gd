class_name Kit
## Shared look: obsidian-purple theme and small widget helpers.

const BG := Color("130c22")
const PANEL := Color("1f1535ee")
const EDGE := Color("6b4bb8")
const ACCENT := Color("9b6cf5")
const TEXT := Color("efe9ff")
const DIM := Color("a99fc6")
const WARN := Color("ff8a7a")
static var _font: Font
static var _theme: Theme

static func font() -> Font:
	if _font == null: _font = load("res://assets/fonts/NanumSquareRoundB.ttf")
	return _font

static func box(bg: Color, edge := Color.TRANSPARENT, bw := 0, pad := 8, r := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(bw)
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	return s

static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	for c in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", c, box(Color("35245c"), Color("553a94"), 2, 10))
		t.set_stylebox("hover", c, box(Color("49327f"), ACCENT, 2, 10))
		t.set_stylebox("pressed", c, box(Color("24173f"), ACCENT, 2, 10))
		t.set_stylebox("disabled", c, box(Color("231a38"), Color("352a50"), 2, 10))
		t.set_stylebox("focus", c, box(Color.TRANSPARENT, Color("d8c4ff"), 2, 10))
		for k in ["font_color", "font_focus_color"]: t.set_color(k, c, TEXT)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color("cbb2ff"))
		t.set_color("font_disabled_color", c, Color("6d6388"))
	t.set_stylebox("normal", "LineEdit", box(Color("0d0819"), Color("553a94"), 2, 9))
	t.set_stylebox("focus", "LineEdit", box(Color("0d0819"), ACCENT, 2, 9))
	t.set_color("font_placeholder_color", "LineEdit", Color("7a6f98"))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, EDGE, 2, 18, 10))
	t.set_stylebox("panel", "PopupMenu", box(Color("1f1535"), EDGE, 2, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color("49327f"), Color.TRANSPARENT, 0, 4))
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("slider", "HSlider", box(Color("0d0819"), Color("553a94"), 1, 4))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, Color.TRANSPARENT, 0, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, Color.TRANSPARENT, 0, 4))
	t.set_stylebox("background", "ProgressBar", box(Color("0d0819"), Color("553a94"), 2, 2))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, Color.TRANSPARENT, 0, 2))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	_theme = t
	return t

static func button(text: String, cb: Callable, w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 44)
	b.pressed.connect(func() -> void: Sfx.ui("click"); cb.call())
	if App.args.has("uitest"): b.tree_entered.connect(func() -> void:       # lets the browser test find buttons on the canvas
		await b.get_tree().create_timer(.6).timeout
		if is_instance_valid(b):
			var c := (b.get_global_transform_with_canvas() * (b.size * .5)) / b.get_viewport().get_visible_rect().size
			print("[OC] button %s %.4f %.4f" % [b.text.replace(" ", "-"), c.x, c.y]))
	return b
static func label(text: String, size := 18, color := TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
static func edit(hint: String, text := "", maxlen := 40) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = text
	e.max_length = maxlen
	e.custom_minimum_size = Vector2(0, 44)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e
static func option(items: Array, value: Variant, cb := Callable()) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(150, 44)
	for i in items.size():
		o.add_item(str(items[i]))
		if items[i] == value: o.select(i)
	if cb.is_valid(): o.item_selected.connect(func(i: int) -> void: cb.call(items[i]))
	return o
static func row(children: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	for c: Control in children: h.add_child(c)
	return h
static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
## Full-screen dimmer with a centred panel; returns [root, vbox].
static func modal(title: String, w := 560.0, h := 0.0, dim := .55) -> Array:
	var root := ColorRect.new()
	root.color = Color(0.03, 0.02, 0.06, dim)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cc)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w, h)
	cc.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	if title != "":
		var l := label(title, 26, Color("d8c4ff"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return [root, v]
static func scroll(h: float) -> Array:
	var s := ScrollContainer.new()
	s.custom_minimum_size = Vector2(0, h)
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return [s, v]
