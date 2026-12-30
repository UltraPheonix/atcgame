extends RefCounted
## The places below the form for blanks that have more than a few short choices: headings, heights, the wind, letters, other planes, ways to taxi.
## Everything here can also be done with the knob on the metal (step). `on` is the page (command_page.gd) that is drawn on.

const GAP := 6.0
const CELL := 46.0
const DIAL := 212.0
var on: Control
var _page := 0
var _for := ""

static func same(a: Variant, b: Variant) -> bool: return a != null and b != null and str(a) == str(b)
func brain() -> Node: return on.brain
func value(key: String) -> Variant: return brain().cmd_of(brain().editing).get(key)

const PAD := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]

func _options(s: Dictionary) -> Array:
	match str(s.kind):
		"letter": return range(26).map(func(i): return {"value": String.chr(65 + i), "label": String.chr(65 + i), "note": ""})
		"miles": if s.options.is_empty(): return (range(1, 21) + [25, 30, 35, 40]).map(func(n): return {"value": n, "label": str(n), "note": ""})
		"clock": return range(1, 13).map(func(n): return {"value": n, "label": str(n), "note": ""})
		"route": return brain().route_options()
		"traffic":
			var a: Aircraft = on.panel.ac(); var none := []; var out := []
			for x in s.options:
				var q := Phraseology.find_aircraft(x.value) if str(x.value) != "" else null
				if q == null: none.append(x)
				else: out.append({"value": x.value, "label": str(x.label), "ac": q, "d": Units.dist_h(q.pos, a.pos), "note": ""})
			out.sort_custom(func(x, y): return x.d < y.d); return none + out
	return s.options

func _cols(s: Dictionary, o: Array) -> int:
	match str(s.kind):
		"letter": return 9
		"miles": return 8
		"clock": return 6
		"runway": return 2
	var need := 0.0; for x in o: need = maxf(need, UiKit.width(str(x.label), UiKit.S_HEARD) + 26.0)
	return clampi(int((on.size.x - 24.0 + GAP) / (need + GAP)), 1, 7)

## Lines with a remark behind each, or a grid of short words?
func _lines(s: Dictionary, o: Array) -> bool: return s.kind in ["traffic", "route"] or s.kind == "choice" and o.size() <= 5 and o.any(func(x): return str(x.get("note", "")) != "")

func height(s: Dictionary) -> float:
	match str(s.kind):
		"heading", "wind": return DIAL
		"altimeter", "code": return CELL * 2 + GAP + (CELL + GAP if not s.options.is_empty() else 0.0)
		"altitude" when s.options.is_empty(): return CELL * 2 + GAP
	var o := _options(s); if o.is_empty(): return CELL
	if _lines(s, o): return minf(o.size(), 5) * 42.0
	return mini(ceili(o.size() / float(_cols(s, o))), 4) * (CELL + GAP) - GAP

func draw(s: Dictionary, r: Rect2) -> void:
	var pid := "%s/%s/%d" % [brain().editing, s.key, on.panel.ac().id]
	if pid != _for: _for = pid; _page = 0; on.part = 0
	match str(s.kind):
		"heading": _heading(s, r); return
		"wind": _wind(s, r); return
		"altimeter", "code": _pad(s, r); return
		"altitude" when s.options.is_empty(): _pad(s, r); return
	var o := _options(s)
	if o.is_empty(): UiKit.label(on, r, "Choose the %s first" % ("stand" if brain().editing == "TAXI_GATE" else "holding point") if s.kind == "route" else "Nothing to choose from right now", UiKit.S_FACT, UiKit.DIM); return
	if _lines(s, o): _list(s, r, o)
	else: _grid(s, r, o)

func _put(key: String, v: Variant, next := true) -> void: brain().set_value(key, v, next)

func _grid(s: Dictionary, r: Rect2, o: Array) -> void:
	var cols := _cols(s, o); var v: Variant = value(s.key); var per := cols * 4; var pages := ceili(o.size() / float(per)); if pages > 1: per -= 1
	pages = ceili(o.size() / float(per)); _page = posmod(_page, pages); var w := (r.size.x - GAP * (cols - 1)) / cols
	if s.kind == "runway": o = ["09L", "27R", "09R", "27L"].map(func(id): var hit := o.filter(func(x): return str(x.value) == id); return hit[0] if not hit.is_empty() else {}) # as they lie on the map
	for i in mini(per, o.size() - _page * per):
		var x: Dictionary = o[_page * per + i]; if x.is_empty(): continue
		var t := str(x.label); if s.kind == "runway" and str(x.get("note", "")) != "" and brain().help() != "expert": t += ", " + str(x.note).to_lower()
		on.chip("opt_%s" % str(x.value), Rect2(r.position + Vector2((i % cols) * (w + GAP), (i / cols) * (CELL + GAP)), Vector2(w, CELL)), t, _put.bind(s.key, x.value), same(x.value, v))
	if pages > 1: on.chip("page", Rect2(r.position + Vector2((cols - 1) * (w + GAP), 3 * (CELL + GAP)), Vector2(w, CELL)), "More", func(): _page += 1; on.queue_redraw())

func _list(s: Dictionary, r: Rect2, o: Array) -> void:
	var a: Aircraft = on.panel.ac(); var v: Variant = value(s.key); var per := 5; var pages := ceili(o.size() / 5.0); if pages > 1: per = 4; pages = ceili(o.size() / 4.0)
	_page = posmod(_page, pages); var x0 := r.position.x - UiKit.SIDE + 6.0
	for i in mini(per, o.size() - _page * per):
		var x: Dictionary = o[_page * per + i]; var q := Rect2(x0, r.position.y + i * 42.0, on.size.x - x0, 42); var note := str(x.get("note", "")); var id := "opt_%s" % str(x.value)
		if s.kind == "route": id = "way_%d" % (_page * per + i)
		if x.has("ac"):
			var p: Aircraft = x.ac; var brg := Units.bearing(a.pos, p.pos); note = "%s, %s" % [p.type, "%.1f miles" % (x.d / Units.M_PER_NM) if not a.on_ground or not p.on_ground else "%d m" % int(snappedf(x.d, 10.0))]
			UiKit.tri(on, Vector2(q.end.x - 26, q.get_center().y), 8.0, Units.turn(a.heading, brg), UiKit.ac_color(p)); q.size.x -= 48.0
		on.line(id, q, str(x.label), note, _put.bind(s.key, x.value), {"on": same(x.value, v), "w": 236.0 if s.kind != "traffic" else 190.0})
	if pages > 1: on.line("page", Rect2(x0, r.position.y + per * 42.0, on.size.x - x0, 42), "More", "", func(): _page += 1; on.queue_redraw(), {"col": UiKit.DIM})

# ------------------------------------------------------------------ dials
func _ring(c: Vector2, rad: float, deg: float, drag: Callable) -> void:
	on.draw_arc(c, rad, 0, TAU, 96, UiKit.LINE2, 2.0, true)
	for i in 36:
		var u := Vector2.UP.rotated(deg_to_rad(i * 10.0)); on.draw_line(c + u * rad, c + u * (rad - (14.0 if i % 3 == 0 else 7.0)), UiKit.M_MARK, 2.0 if i % 3 == 0 else 1.5, true)
		if i % 3 == 0: UiKit.label(on, Rect2(c + u * (rad - 27.0) - Vector2(16, 11), Vector2(32, 22)), "%02d" % (36 if i == 0 else i), 17, UiKit.DIM, UiKit.CENTER)
	if deg >= 0.0: var u := Vector2.UP.rotated(deg_to_rad(deg)); on.draw_line(c + u * 12.0, c + u * (rad - 40.0), UiKit.ON, 3.0, true); UiKit.tri(on, c + u * (rad + 1.0), 9.0, deg + 180.0, UiKit.ON)
	on.target("dial", Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0), Callable(), drag)

func _heading(s: Dictionary, r: Rect2) -> void:
	var a: Aircraft = on.panel.ac(); var v: Variant = value(s.key); var rad := r.size.y * 0.5 - 6.0; var c := r.position + Vector2(rad + 12, r.size.y * 0.5); var now := float(v) if v != null and float(v) >= 0.0 else -1.0
	var u := Vector2.UP.rotated(deg_to_rad(a.heading))
	_ring(c, rad, now, func(p: Vector2, done: bool):
		var d := p - c
		if d.length() < rad * 0.18: return
		var h := posmod(roundi(rad_to_deg(Vector2.UP.angle_to(d)) / 5.0) * 5, 360); _put(s.key, 360 if h == 0 else h, done))
	UiKit.dash(on, PackedVector2Array([c, c + u * (rad - 42.0)]), UiKit.ac_color(a), 2.0); UiKit.plane(on, c, a.heading, UiKit.ac_color(a), 30.0, a.type)
	var x := c.x + rad + 26.0; var w := r.end.x - x; var y := r.position.y + 2.0; var turn := Units.turn(a.heading, now) if now >= 0.0 else 0.0
	UiKit.label(on, Rect2(x, y, w, 26), "Now", UiKit.S_SMALL, UiKit.DIM); UiKit.label(on, Rect2(x + 130, y, w - 130, 26), "New", UiKit.S_SMALL, UiKit.DIM); y += 27.0
	UiKit.label(on, Rect2(x, y, 120, 44), Units.hdg3(a.heading) + "\u00b0", UiKit.S_BIG, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(on, Rect2(x + 130, y, 130, 44), Units.hdg3(now) + "\u00b0" if now >= 0.0 else "___", UiKit.S_BIG, UiKit.ON if now >= 0.0 else UiKit.WAIT, UiKit.LEFT, true); y += 46.0
	UiKit.label(on, Rect2(x, y, w, 28), "Turns %d\u00b0 %s" % [roundi(absf(turn)), "left" if turn < 0.0 else "right"] if now >= 0.0 else "Turn the knob or touch the dial", UiKit.S_FACT, UiKit.DIM); y += 36.0
	var bw := (w - GAP) * 0.5; var i := 0
	for o in s.options.slice(0, 4): on.chip("opt_%d" % int(o.value), Rect2(x + (i % 2) * (bw + GAP), y + (i / 2) * (CELL + GAP), bw, CELL), str(o.label), _put.bind(s.key, o.value), same(o.value, v)); i += 1
	if now >= 0.0 and i < 4: on.chip("done", Rect2(x + (i % 2) * (bw + GAP), y + (i / 2) * (CELL + GAP), bw, CELL), "Use it", _put.bind(s.key, int(now)))

func _wind(s: Dictionary, r: Rect2) -> void:
	var v: Variant = value(s.key); var w: Dictionary = v if v is Dictionary else {"dir": 0, "kt": 0, "gust": 0}; var rad := r.size.y * 0.5 - 6.0; var c := r.position + Vector2(rad + 12, r.size.y * 0.5)
	var put := func(k: String, n: int, done := false) -> void:
		var q := w.duplicate(); q[k] = n
		if int(q.gust) > 0 and int(q.gust) <= int(q.kt): q.gust = 0
		_put(s.key, q, done)
	_ring(c, rad, float(w.dir) if int(w.dir) > 0 else -1.0, func(p: Vector2, _done: bool):
		var d := p - c
		if d.length() < rad * 0.18: return
		var h := posmod(roundi(rad_to_deg(Vector2.UP.angle_to(d)) / 10.0) * 10, 360); on.part = 1; put.call("dir", 360 if h == 0 else h))
	var x := c.x + rad + 26.0; var ww := r.end.x - x; var y := r.position.y
	for q in [["kt", "Speed, knots", 40.0, 1], ["gust", "Gusts", 50.0, 2]]: _scale(q[0], q[1], q[2], int(w[q[0]]), Rect2(x, y, ww, 74), put, on.part == q[3]); y += 80.0
	var ok: bool = v is Dictionary and (int(w.kt) >= 3 and int(w.dir) > 0 or int(w.kt) == 0); var bw := (ww - GAP) * 0.5
	on.chip("calm", Rect2(x, r.end.y - CELL, bw, CELL), "Calm", _put.bind(s.key, {"dir": 0, "kt": 0, "gust": 0})); on.chip("done", Rect2(x + bw + GAP, r.end.y - CELL, bw, CELL), "Use it", _put.bind(s.key, w), false, not ok)

## A scale to touch. The knob turns the one that is marked.
func _scale(k: String, caption: String, top: float, n: int, r: Rect2, put: Callable, mine: bool) -> void:
	UiKit.label(on, Rect2(r.position.x, r.position.y, r.size.x - 70, 24), caption, UiKit.S_SMALL, UiKit.ON if mine else UiKit.DIM); UiKit.label(on, Rect2(r.end.x - 70, r.position.y, 70, 24), str(n) if n > 0 else "none", UiKit.S_FACT, UiKit.TEXT, UiKit.RIGHT, true)
	var t := Rect2(r.position.x, r.position.y + 26, r.size.x, 42); var x0 := t.position.x + 14.0; var w := t.size.x - 28.0; UiKit.bar(on, Rect2(x0, t.position.y + 8, w, 6), n / top, UiKit.ON if mine else UiKit.TEXT)
	for i in int(top / 10.0) + 1: var x := x0 + w * i * 10.0 / top; UiKit.vline(on, x, t.position.y + 14, t.position.y + 20, UiKit.M_MARK); UiKit.label(on, Rect2(x - 18, t.position.y + 21, 36, 20), str(i * 10), 17, UiKit.DIM, UiKit.CENTER)
	on.target(k + "_scale", t, Callable(), func(p: Vector2, _d: bool): put.call(k, clampi(roundi((p.x - x0) / w * top), 0, int(top))))

## Two rows of digits. What is typed stands in the row of the form.
func _pad(s: Dictionary, r: Rect2) -> void:
	var w := (r.size.x - GAP * 5) / 6.0; var y := r.position.y
	for i in 10:
		var ch: String = PAD[i]; var bad: bool = s.kind == "code" and ch in ["8", "9"]
		on.chip("pad_" + ch, Rect2(r.position.x + (i % 5) * (w + GAP), y + (i / 5) * (CELL + GAP), w, CELL), ch, brain().type_char.bind(ch), false, bad)
	on.chip("pad_back", Rect2(r.position.x + 5 * (w + GAP), y, w, CELL), "Back", func(): brain().entry = brain().entry.left(-1); brain().changed(), false, brain().entry == "")
	var v: Variant = value(s.key); on.chip("done", Rect2(r.position.x + 5 * (w + GAP), y + CELL + GAP, w, CELL), "Use it", _put.bind(s.key, v), false, v == null)
	var x := r.position.x
	for o in s.options.slice(0, 3): var t := str(o.label) + (", " + str(o.note) if str(o.get("note", "")) != "" else ""); var ow := UiKit.width(t, UiKit.S_HEARD) + 30.0; if x + ow < r.end.x: on.chip("opt_%s" % str(o.value), Rect2(x, y + 2 * (CELL + GAP), ow, CELL), t, _put.bind(s.key, o.value), same(o.value, v)); x += ow + GAP

# ------------------------------------------------------------------ the knob
## The value one click further (d = +1 or -1), or null when this blank cannot be turned. It starts at what is true for every plane, never at the answer.
func step(s: Dictionary, v: Variant, d: int) -> Variant:
	match str(s.kind):
		"heading":
			var from := roundi(float(v) / 5.0) * 5 if v != null and float(v) >= 0.0 else roundi(on.panel.ac().heading / 5.0) * 5 - (d * 5 if v == null else 0); var h := posmod(from + d * 5, 360); return 360 if h == 0 else h
		"altimeter": return clampi((int(v) if v != null else 2992 - d) + d, 2800, 3100)
		"wind":
			var w: Dictionary = (v as Dictionary).duplicate() if v is Dictionary else {"dir": 0, "kt": 0, "gust": 0}
			match on.part:
				0: var h := posmod(int(w.dir) + d * 10, 360); w.dir = 360 if h == 0 else h; if int(w.kt) == 0: w.kt = 5
				1: w.kt = clampi(int(w.kt) + d, 3, 40)
				2: w.gust = clampi((int(w.gust) if int(w.gust) > 0 else int(w.kt)) + d, int(w.kt), 50); if int(w.gust) <= int(w.kt): w.gust = 0
			return w
		"altitude": if s.options.is_empty(): return clampi((int(v) if v != null else 3000 - d * 100) + d * 100, 500, 17000)
		"code": if s.options.is_empty(): return null
	var o := _options(s); if o.is_empty(): return null
	var at := -1; for i in o.size(): if same(o[i].value, v): at = i
	return o[posmod(at + d, o.size()) if at >= 0 else (0 if d > 0 else o.size() - 1)].value
