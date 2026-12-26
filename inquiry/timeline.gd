extends Control
## The tape as a strip: who spoke when, which warnings were on, the numbered steps of the finding, and where the replay is now.
signal seek_to(t)
signal picked(i)                   ## a numbered step

const LEFT := 116.0
const ROW := 27.0
var rec
var t0 := 0.0
var t1 := 1.0
var now := 0.0
var moment := 0.0
var crash := false
var ids: Array = []
var chain: Array = []
var clock := Callable()            ## func(t) -> "18:04:12"
var lit := -1                      ## step lit from outside
var reveal := false                ## numbered steps are shown
var calls: Array = []
var alarms: Array = []
var _hover := {}
var _drag := false

func setup(record, from: float, to: float, about: Array) -> void:
	rec = record; t0 = from; t1 = to; ids = about
	calls = rec.of("radio").filter(func(e): return e.t + e.dur > t0 and e.t < t1 and e.dur > 0.0)
	alarms = rec.of("alert").filter(func(e): return e.end > t0 and e.t < minf(t1, moment + 0.01) and e.what != "crash" and e.ids.any(func(i): return ids.has(i)))
	queue_redraw()

func _x(t: float) -> float: return LEFT + (size.x - LEFT - 14.0) * clampf((t - t0) / maxf(t1 - t0, 0.1), 0.0, 1.0)
func _t(x: float) -> float: return lerpf(t0, t1, clampf((x - LEFT) / (size.x - LEFT - 14.0), 0.0, 1.0))
func _row(i: int) -> float: return 26.0 + i * ROW

func set_now(t: float) -> void:
	if absf(_x(t) - _x(now)) > 0.3: now = t; queue_redraw()
	else: now = t

func _draw() -> void:
	if rec == null: return
	UiKit.box(self, Rect2(Vector2.ZERO, size), Color(UiKit.BG, 0.80), 7, Color(UiKit.LINE, 0.7), 1)
	var bottom := _row(3) + 3.0
	# time marks
	var step := 5.0
	for s in [5.0, 10.0, 15.0, 30.0, 60.0]:
		step = s
		if (size.x - LEFT) * s / (t1 - t0) > 92.0: break
	var k := ceilf((t0 - moment) / step)
	while moment + k * step <= t1 + 0.01:
		var x := _x(moment + k * step); var s := "" if absf(k) < 0.5 else ("%+d s" % roundi(k * step))
		draw_line(Vector2(x, 22), Vector2(x, bottom), Color(UiKit.LINE, 0.75))
		if s != "" and x > LEFT + 22.0 and x < size.x - 30.0: UiKit.label(self, Rect2(x - 40, 3, 80, 18), s, 14, UiKit.FAINT.lerp(UiKit.DIM, 0.6), UiKit.CENTER)
		k += 1.0
	for i in 3: UiKit.label(self, Rect2(16, _row(i), LEFT - 24, ROW), ["Radio", "Warnings", "Steps"][i], 15, UiKit.DIM)
	# calls
	for e in calls:
		var a := _x(e.t); var b := maxf(_x(e.t + e.dur), a + 3.0); var ours: bool = e.ids.any(func(i): return ids.has(i))
		var col := UiKit.ACCENT if e.from != "PILOT" else Color("b9cad3")
		draw_rect(Rect2(a, _row(0) + 7.0, b - a - 1.0, ROW - 14.0), Color(col, 0.95 if ours else 0.22))
	# warnings
	for e in alarms:
		var a := _x(e.t); var b := _x(minf(e.end, moment))
		draw_rect(Rect2(a, _row(1) + 7.0, maxf(b - a, 4.0), ROW - 14.0), Color(UiKit.ALERT if e.level == "alert" else UiKit.WARN, 0.85))
	# the moment itself
	var m := _x(moment)
	draw_line(Vector2(m, 6), Vector2(m, bottom), Color(UiKit.TEXT, 0.9), 2.0)
	# steps
	if reveal:
		var last := -99.0
		for i in chain.size():
			var x := maxf(_x(chain[i].t), last + 21.0); last = x; var y := _row(2) + ROW * 0.5; var c: Color = UiKit.WARN if chain[i].root else preload("res://inquiry/sheet.gd").kind_color(chain[i].kind)
			var r := 11.5 if lit == i else 9.5
			draw_circle(Vector2(x, y), r, c, true, -1.0, true); UiKit.label(self, Rect2(x - 12, y - 10, 24, 20), str(i + 1), 13, Color("06121a"), UiKit.CENTER, true)
	else: UiKit.label(self, Rect2(LEFT, _row(2), 400, ROW), "Shown with the finding", 14, UiKit.FAINT)
	# where the replay is
	var p := _x(now)
	draw_line(Vector2(p, 20), Vector2(p, bottom), Color("ffffff"), 2.0, true); UiKit.tri(self, Vector2(p, 17), 7.0, 180.0, Color("ffffff"))
	if not _hover.is_empty(): _tip()

func _tip() -> void:
	var lines := UiKit.wrap(_hover.text, 420.0, 16); var w := UiKit.width(_hover.head, 14)
	for l in lines: w = maxf(w, UiKit.width(l, 16))
	var h := 32.0 + lines.size() * 22.0; var x := clampf(_hover.x - w * 0.5 - 14.0, 0.0, maxf(size.x - w - 28.0, 0.0)); var r := Rect2(x, -h - 8.0, w + 28.0, h)
	UiKit.box(self, r, Color(UiKit.BG, 0.97), 6, UiKit.LINE2, 1); UiKit.text(self, r.position + Vector2(14, 21), _hover.head, 14, UiKit.DIM)
	for i in lines.size(): UiKit.text(self, r.position + Vector2(14, 43 + i * 22), lines[i], 16)

func _find(p: Vector2) -> Dictionary:
	if reveal and p.y > _row(2) and p.y < _row(3):
		var last := -99.0
		for i in chain.size():
			var x := maxf(_x(chain[i].t), last + 21.0); last = x
			if absf(p.x - x) < 11.0: return {"step": i, "t": chain[i].t, "x": x, "head": chain[i].clock, "text": chain[i].text}
	if p.y > _row(1) and p.y < _row(2):
		for e in alarms:
			if p.x > _x(e.t) - 3.0 and p.x < maxf(_x(minf(e.end, moment)), _x(e.t) + 6.0): return {"t": e.t, "x": p.x, "head": "%s, on for %d s" % [clock.call(e.t), roundi(minf(e.end, moment) - e.t)], "text": e.text}
	if p.y > _row(0) and p.y < _row(1):
		var best := {}
		for e in calls:
			if p.x > _x(e.t) - 2.0 and p.x < maxf(_x(e.t + e.dur), _x(e.t) + 5.0) and (best.is_empty() or e.ids.any(func(i): return ids.has(i))):
				best = {"t": e.t, "x": p.x, "head": "%s, %s" % [clock.call(e.t), e.cs if e.from == "PILOT" else ("You" if e.player else UiKit.pos_name(e.pos))], "text": e.text}
		return best
	return {}

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if _drag: seek_to.emit(_t(e.position.x))
		var h := _find(e.position)
		if h.get("text", "") != _hover.get("text", "") or h.get("t", 0.0) != _hover.get("t", 0.0): _hover = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW; queue_redraw()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var h := _find(e.position)
			if h.has("step"): picked.emit(h.step); UiKit.click()
			elif not h.is_empty(): seek_to.emit(h.t - 0.4); UiKit.click()
			elif e.position.x > LEFT - 6.0: _drag = true; seek_to.emit(_t(e.position.x))
		else: _drag = false
		accept_event()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _hover.is_empty(): _hover = {}; queue_redraw()
