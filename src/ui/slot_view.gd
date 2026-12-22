class_name SlotView
extends Control
## One inventory cell. Emits clicked(button, shift); long press on touch = right click.

signal clicked(button: int, shift: bool)
signal dragged(to: Vector2)
signal hovered(slot: SlotView, on: bool)
var stack: Variant = null
var selected := false
var ghost := ""
var _down := 0

func _init(s := 46.0) -> void:
	custom_minimum_size = Vector2(s, s)
	focus_mode = FOCUS_ALL
	focus_entered.connect(func() -> void: hovered.emit(self, true); queue_redraw())
	focus_exited.connect(queue_redraw)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_entered.connect(func() -> void: hovered.emit(self, true); queue_redraw())
	mouse_exited.connect(func() -> void: hovered.emit(self, false); queue_redraw())
func put(s: Variant) -> void:
	stack = s
	queue_redraw()
static var pad_used := false             # last input came from a game pad
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		if e.pressed:
			_down = Time.get_ticks_msec()
			return
		if get_global_rect().has_point(e.global_position):
			var half: bool = e.button_index == MOUSE_BUTTON_RIGHT or Settings.is_touch() and Time.get_ticks_msec() - _down > 380
			clicked.emit(1 if half else 0, e.shift_pressed)
		elif stack != null: dragged.emit(e.global_position)
	elif e.is_action_pressed("ui_accept"): clicked.emit(0, false); accept_event()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_X: clicked.emit(1, false); accept_event()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_SHOULDER: clicked.emit(0, true); accept_event()
func _draw() -> void:
	draw_cell(self, Rect2(Vector2.ZERO, size), stack, selected, has_focus() and pad_used or not pad_used and get_global_rect().has_point(get_global_mouse_position()), ghost)

static func draw_cell(ci: CanvasItem, r: Rect2, st: Variant, sel: bool, hover: bool, ghost_ := "", bg := true) -> void:
	if bg:
		ci.draw_rect(r, Color(.05, .03, .1, .75))
		ci.draw_rect(r.grow(-1), Color(.85, .75, 1) if sel else (Color(.55, .4, .9) if hover else Color(.3, .22, .48)), false, 3 if sel else 2)
	if st == null:
		if ghost_ != "": ci.draw_string(Kit.font(), r.position + Vector2(4, r.size.y * .62), ghost_, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8, 12, Color(1, 1, 1, .3))
		return
	var ir := r.grow(-r.size.x * .13)
	ci.draw_texture_rect(Reg.icon(st.id), ir, false)
	if st.n > 1:
		var t := str(st.n)
		var w := Kit.font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var p := r.end - Vector2(w + 4, 5)
		ci.draw_string_outline(Kit.font(), p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK)
		ci.draw_string(Kit.font(), p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	if st.has("e"): ci.draw_rect(Rect2(r.position + Vector2(4, 4), Vector2(6, 6)), Color("d89cff"))
	var dur := float(Reg.item(st.id).get("durability", 0))
	if dur > 0 and st.get("d", 0) > 0:
		var f: float = 1.0 - st.d / dur
		ci.draw_rect(Rect2(r.position + Vector2(5, r.size.y - 7), Vector2(r.size.x - 10, 4)), Color.BLACK)
		ci.draw_rect(Rect2(r.position + Vector2(5, r.size.y - 7), Vector2((r.size.x - 10) * f, 3)), Color.from_hsv(f * .33, .9, .95))
