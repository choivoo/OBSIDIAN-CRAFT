class_name ItemGrid
extends Control
## Scrolling item picker that draws only visible rows, so thousands of items stay cheap.

signal picked(id: String, shift: bool)
signal hovered(grid: Control, on: bool)
const CELL := 46.0
var stack: Variant = null                 # item under the pointer (tooltip source)
var _ids: Array[String] = []
var _cols := 9
var _sc: ScrollContainer
var _hover := -1
var _down := Vector2.ZERO

func scroller(min_size: Vector2) -> ScrollContainer:
	_sc = ScrollContainer.new()
	_sc.custom_minimum_size = min_size
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_horizontal = SIZE_EXPAND_FILL
	texture_filter = TEXTURE_FILTER_NEAREST
	focus_mode = FOCUS_ALL
	_sc.add_child(self)
	_sc.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: queue_redraw())
	resized.connect(_layout)
	mouse_exited.connect(func() -> void: _over(-1))
	return _sc
func show_items(ids: Array[String]) -> void:
	_ids = ids
	_sc.scroll_vertical = 0
	_layout()
func _layout() -> void:
	_cols = maxi(1, int(size.x / CELL))
	custom_minimum_size.y = ceilf(_ids.size() / float(_cols)) * CELL
	queue_redraw()
func _over(i: int) -> void:
	if i == _hover: return
	_hover = i
	stack = Inv.make(_ids[i]) if i >= 0 else null
	hovered.emit(self, i >= 0)
	queue_redraw()
func _index(p: Vector2) -> int:
	var c := int(p.x / CELL)
	var i := int(p.y / CELL) * _cols + c
	return i if c < _cols and i >= 0 and i < _ids.size() else -1
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion: _over(_index(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _down = e.global_position
		elif e.global_position.distance_to(_down) < 12 and _index(e.position) >= 0: picked.emit(_ids[_index(e.position)], e.shift_pressed)
	elif has_focus() and e.is_pressed() and not _ids.is_empty():
		var d: int = 1 if e.is_action("ui_right") else (-1 if e.is_action("ui_left") else (_cols if e.is_action("ui_down") else (-_cols if e.is_action("ui_up") else 0)))
		if d and _hover + d >= 0 and _hover + d < _ids.size() and not (d == -1 and _hover % _cols == 0):
			_over(_hover + d)
			_sc.scroll_vertical = clampi(_sc.scroll_vertical, int((_hover / _cols + 1) * CELL - _sc.size.y), int(_hover / _cols * CELL))
			accept_event()
		elif e.is_action("ui_accept") and _hover >= 0: picked.emit(_ids[_hover], false); accept_event()
func _draw() -> void:
	var r0 := int(_sc.scroll_vertical / CELL)
	for r in range(r0, r0 + int(_sc.size.y / CELL) + 2):
		for c in _cols:
			var i := r * _cols + c
			if i >= _ids.size(): return
			SlotView.draw_cell(self, Rect2(c * CELL, r * CELL, CELL - 3, CELL - 3), Inv.make(_ids[i]), false, i == _hover)
