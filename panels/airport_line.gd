extends PanelCommon
## The little screen of the hotline telephone, 800 x 600: who is on the line, what they say, and two or three answers. On the hook: who is calling, or that all is quiet.

const C = preload("res://panels/airport_common.gd")
var _b: Array[UiKit.Btn] = []
var _up := UiKit.Btn.new("Hang up", UiKit.Btn.GHOST, 26, Vector2(170, 54))
var _was := ""
var _shown := 0.0                     ## characters of the sentence that are visible: it appears as it is spoken

func build() -> void:
	rate = 0.05
	for i in 3:
		var b := UiKit.Btn.new("", UiKit.Btn.NORMAL, 31, Vector2(752, 84)); b.position = Vector2(24, 312 + i * 94); b.size = Vector2(752, 84); b.pressed.connect(_press.bind(i)); add_child(b); _b.append(b)
	_up.position = Vector2(612, 6); _up.size = Vector2(172, 52); _up.pressed.connect(func(): var h := Hotline.main(); if h != null: h.hang_up()); add_child(_up)

func _press(i: int) -> void:
	var h := Hotline.main(); if h == null: return
	if h.up: h.answer(i)
	else: h.lift()
	tick(0.0)

func tick(dt: float) -> void:
	var h := Hotline.main(); _up.visible = h != null and h.up
	if h == null: for b in _b: b.visible = false
	elif h.up:
		if h.said != _was: _was = h.said; _shown = 0.0
		_shown += dt * 38.0
		for i in 3: _b[i].visible = i < h.answers.size(); if i < h.answers.size(): _b[i].text = h.answers[i].text; _b[i].kind = UiKit.Btn.PRIMARY if i == 0 else UiKit.Btn.NORMAL
	else:
		var c := h.first(); _was = ""
		for i in 3: _b[i].visible = i == 0 and not c.is_empty(); if i == 0 and not c.is_empty(): _b[0].text = "Answer %s" % ("Ops" if c.line == "ops" else "the " + C.low(C.LINE_NAME[c.line])); _b[0].kind = UiKit.Btn.PRIMARY
	queue_redraw()

func paint() -> void:
	var h := Hotline.main(); draw_rect(Rect2(0, 0, size.x, 64), Color("0a151e")); draw_line(Vector2(0, 64), Vector2(size.x, 64), UiKit.LINE, 2.0)
	if h == null: UiKit.label(self, Rect2(24, 0, 500, 64), "Hotline", 32, UiKit.DIM, UiKit.LEFT, true); return
	if h.up:
		UiKit.label(self, Rect2(24, 0, 560, 64), C.LINE_NAME.get(h.speaker if h.speaker != "" else h.on, "Hotline"), 34, UiKit.TEXT, UiKit.LEFT, true); var y := 84.0; var left := int(_shown); var talking := left < h.said.length()
		for l in UiKit.wrap(h.said, 740, 32): UiKit.text(self, Vector2(28, y + 32), l.substr(0, maxi(0, left)), 32, UiKit.TEXT); left -= l.length() + 1; y += 43.0
		for i in 9: var k := absf(sin(Time.get_ticks_msec() * 0.011 + i * 1.7)) * (1.0 if talking else 0.08); draw_rect(Rect2(434 + i * 14, 32 - 3 - k * 16, 7, 6 + k * 32), Color(UiKit.ACCENT, 0.9 if talking else 0.35))
		if h.answers.is_empty() and h.on != "": UiKit.label(self, Rect2(24, 500, 752, 60), "The handset goes back by itself.", 26, UiKit.FAINT, UiKit.CENTER)
		elif h.on == "": UiKit.label(self, Rect2(24, 330, 752, 60), "Six lines, one button each.", 26, UiKit.FAINT, UiKit.CENTER)
		return
	var c := h.first(); UiKit.label(self, Rect2(24, 0, 500, 64), "Hotline", 32, UiKit.TEXT if not c.is_empty() else UiKit.DIM, UiKit.LEFT, true); UiKit.label(self, Rect2(560, 0, 216, 64), UiKit.clock(), 32, UiKit.DIM, UiKit.RIGHT)
	if c.is_empty():
		var p := Vector2(400, 230); draw_arc(p, 60, 0, TAU, 60, Color(UiKit.GOOD, 0.45), 3.0, true); UiKit.tick(self, p, 24.0, UiKit.GOOD, 6.0); UiKit.label(self, Rect2(24, 330, 752, 44), "Nobody is calling", 32, UiKit.TEXT, UiKit.CENTER); UiKit.label(self, Rect2(24, 376, 752, 40), "Press a line button to call somebody.", 26, UiKit.DIM, UiKit.CENTER); return
	var col := UiKit.WARN if c.urgent else UiKit.ACCENT; var on: bool = not c.rings or UiKit.blink(1.4); UiKit.label(self, Rect2(24, 96, 752, 64), "%s %s" % [C.LINE_NAME[c.line], "is calling" if c.rings else "left a message"], 42, col if on else col.darkened(0.45), UiKit.CENTER, true)
	var more := h.calls.size() - 1; UiKit.label(self, Rect2(24, 170, 752, 44), "Lift the handset, or press here." if more <= 0 else "%d more %s waiting." % [more, "is" if more == 1 else "are"], 28, UiKit.DIM, UiKit.CENTER)
