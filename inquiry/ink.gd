extends Control
## A page of text and shapes that lays itself out from top to bottom: add things with a cursor `y`, then draw them all in one go.
var ops: Array = []
var y := 0.0
var hot: Array = []               ## [{rect, id}] places that can be clicked
var over := -1                    ## id under the mouse
signal chose(id)
signal hovered(id)

func clear() -> void:
	ops.clear(); hot.clear(); y = 0.0; queue_redraw()

## Wrapped text; moves the cursor down and returns its height.
func para(x: float, w: float, s: String, size := 17, col := UiKit.TEXT, bold := false, lead := 1.42) -> float:
	var h := 0.0
	for line in UiKit.wrap(s, w, size, bold):
		ops.append(["t", Vector2(x, y + h + size * 1.05), line, size, col, bold, false]); h += size * lead
	y += h
	return h

## One line, not moving the cursor. Returns its width.
func put(x: float, dy: float, s: String, size := 17, col := UiKit.TEXT, bold := false, mono := false, right := false) -> float:
	var w := UiKit.width(s, size, bold, mono)
	ops.append(["t", Vector2(x - (w if right else 0.0), y + dy + size * 1.05), s, size, col, bold, mono])
	return w

func rect(r: Rect2, col: Color, radius := 0, border := Color.TRANSPARENT, first := false) -> Array:
	var o := ["r", r, col, radius, border]
	if first: ops.push_front(o)
	else: ops.append(o)
	return o

func line(p: Vector2, q: Vector2, col: Color, w := 1.0) -> void: ops.append(["l", p, q, col, w])
func dot(p: Vector2, r: float, col: Color, ring := 0.0) -> void: ops.append(["c", p, r, col, ring])
func glyph(kind: String, p: Vector2, s: float, col: Color) -> void: ops.append(["g", kind, p, s, col])
func link(r: Rect2, id: int) -> void: hot.append({"rect": r, "id": id})

## Closes the page: makes it as high as what is on it.
func finish_page(pad := 0.0) -> void:
	custom_minimum_size.y = y + pad; queue_redraw()

func _draw() -> void:
	for h in hot: if h.id == over: UiKit.box(self, h.rect, Color(UiKit.RAISED2, 0.75), 5)
	for o in ops:
		match o[0]:
			"t": UiKit.text(self, o[1], o[2], o[3], o[4], o[5], o[6])
			"r": UiKit.box(self, o[1], o[2], o[3], o[4], 0 if o[4].a <= 0.0 else 1)
			"l": draw_line(o[1], o[2], o[3], o[4], true)
			"c":
				if o[4] > 0.0: draw_arc(o[1], o[2], 0.0, TAU, 28, o[3], o[4], true)
				else: draw_circle(o[1], o[2], o[3], true, -1.0, true)
			"g":
				if o[1] == "tick": UiKit.tick(self, o[2], o[3], o[4], 2.4)
				elif o[1] == "cross": UiKit.cross(self, o[2], o[3], o[4], 2.2)

func _gui_input(e: InputEvent) -> void:
	if hot.is_empty(): return
	if e is InputEventMouseMotion: _over(_at(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var i := _at(e.position)
		if i >= 0: chose.emit(i); UiKit.click(); accept_event()

func _at(p: Vector2) -> int:
	for h in hot: if h.rect.has_point(p): return h.id
	return -1

func _over(i: int) -> void:
	if i == over: return
	over = i; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if i >= 0 else Control.CURSOR_ARROW; hovered.emit(i); queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT: _over(-1)
