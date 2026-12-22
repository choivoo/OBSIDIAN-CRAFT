class_name TouchControls
extends Control
## Multi-touch controls: joystick, look area and action buttons, drawn directly.

var game: GameClient
var move := Vector2.ZERO
var buttons := {}                         # id -> {pos, r, label, on}
var sneak := false
var sprint := false
var _stick := -1
var _stick_c := Vector2.ZERO
var _look := {}                           # touch index -> [start, time, moved, breaking]
var _press := {}                          # touch index -> button id
const R := 62.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var s := size
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var k := s.x / maxf(1, win.x)
	var left := clampf(safe.position.x * k, 0, 80) if OS.has_feature("mobile") else 0.0
	var right := clampf((win.x - safe.end.x) * k, 0, 80) if OS.has_feature("mobile") else 0.0
	_stick_c = Vector2(left + 130, s.y - 150)
	var rx := s.x - right
	# free Netlify sites show a badge in the bottom right corner (64 css px): stay above it
	var up := 0.0
	if OS.has_feature("web"):
		var css: Variant = JavaScriptBridge.eval("document.querySelector('script[data-netlify-site-id]') ? window.innerHeight : 0", true)
		if (css is float or css is int) and css > 0: up = clampf(64.0 * s.y / css - 78.0, 0, s.y * .2)
	buttons = {
		"jump": {"pos": Vector2(rx - 80, s.y - 170 - up), "r": 46, "label": "점프"}, "break": {"pos": Vector2(rx - 190, s.y - 120 - up), "r": 42, "label": "부수기"},
		"use": {"pos": Vector2(rx - 185, s.y - 225 - up), "r": 42, "label": "놓기"}, "sneak": {"pos": Vector2(rx - 75, s.y - 275 - up), "r": 32, "label": "웅크"},
		"sprint": {"pos": Vector2(left + 250, s.y - 210), "r": 30, "label": "달리기"}, "inv": {"pos": Vector2(rx - 50, 120), "r": 30, "label": "가방"},
		"pause": {"pos": Vector2(rx - 50, 46), "r": 28, "label": "II"}, "chat": {"pos": Vector2(rx - 120, 46), "r": 28, "label": "채팅"}, "down": {"pos": Vector2(rx - 80, s.y - 70) if up == 0 else Vector2(rx - 285, s.y - 130 - up), "r": 32, "label": "하강"}}
	queue_redraw()

func held(id: String) -> bool: return _press.values().has(id)
func reset() -> void:
	_press.clear()
	_look.clear()
	_stick = -1
	move = Vector2.ZERO
	queue_redraw()

func _input(e: InputEvent) -> void:
	if not visible or game.ui_open(): return
	if e is InputEventScreenTouch:
		if e.pressed: _down(e.index, e.position)
		else: _up(e.index, e.position)
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _stick:
			move = ((e.position - _stick_c) / R).limit_length(1.0)
			queue_redraw()
		elif _look.has(e.index):
			var l: Array = _look[e.index]
			l[2] += e.relative.length()
			game.look(e.relative * .0052 * float(Settings.g("touch_sens")))

func _down(i: int, p: Vector2) -> void:
	for id: String in buttons:
		if id == "down" and not game.flying: continue
		if p.distance_to(buttons[id].pos) < buttons[id].r + 8:
			_press[i] = id
			match id:
				"sneak": sneak = not sneak
				"sprint": sprint = not sprint
				"inv": game.open_inventory()
				"pause": game.pause()
				"chat": game.hud.open_chat()
				"jump": game.jump_tap()
				"use": game.use_pressed()
				"break": game.attack_pressed()
			return
	var slot := game.hud.slot_at(p)
	if slot >= 0:
		game.select(slot)
		_press[i] = "slot"
		return
	if _stick < 0 and p.distance_to(_stick_c) < R * 2.1:
		_stick = i
		move = ((p - _stick_c) / R).limit_length(1.0)
		return
	_look[i] = [p, Time.get_ticks_msec(), 0.0, false]

func _up(i: int, _p: Vector2) -> void:
	if i == _stick:
		_stick = -1
		move = Vector2.ZERO
	if _look.has(i):
		var l: Array = _look[i]
		if l[2] < 14 and Time.get_ticks_msec() - l[1] < 260: game.tap()
		_look.erase(i)
	if _press.get(i) == "use": game.use_released()
	_press.erase(i)

func digging() -> bool:
	if held("break"): return true
	for l: Array in _look.values():
		if l[3]: return true
		if l[2] < 14 and Time.get_ticks_msec() - l[1] > 320: l[3] = true; return true
	return false

func _draw() -> void:
	draw_circle(_stick_c, R * 1.25, Color(.1, .07, .18, .35))
	draw_arc(_stick_c, R * 1.25, 0, TAU, 40, Color(.75, .65, 1, .4), 2)
	draw_circle(_stick_c + move * R, 30, Color(.75, .65, 1, .55))
	for id: String in buttons:
		if id == "down" and not game.flying: continue
		var b: Dictionary = buttons[id]
		var on: bool = held(id) or (id == "sneak" and sneak) or (id == "sprint" and sprint)
		draw_circle(b.pos, b.r, Color(.45, .3, .8, .65) if on else Color(.1, .07, .18, .45))
		draw_arc(b.pos, b.r, 0, TAU, 32, Color(.75, .65, 1, .5), 2)
		var w := Kit.font().get_string_size(b.label, HORIZONTAL_ALIGNMENT_CENTER, -1, 16).x
		draw_string(Kit.font(), b.pos + Vector2(-w / 2, 6), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, .9))
