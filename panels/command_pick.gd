extends "res://panels/command_area.gd"
## The pickers: one for every kind of blank. Each fills the same space, takes one touch wherever one touch can say it, and hands the
## value to the brain, which opens the next blank by itself.

const Map := preload("res://panels/command_map.gd")
const GAP := 10.0
var map: Control
var _via: Array = []                     ## taxiways touched so far
var _via_for := ""
var _page := 0
var _page_for := ""

func _ready() -> void:
	super._ready()
	map = Map.new(); map.panel = panel; map.visible = false; add_child(map)
	map.picked.connect(_toggle_way)

func picker(s: Dictionary, r: Rect2) -> void:
	var c: Dictionary = brain.cmd_of(brain.editing); var v: Variant = c.get(s.key)
	var pid := "%s/%s/%d" % [c.t, s.key, panel.ac().id]
	if pid != _page_for: _page_for = pid; _page = 0
	match str(s.kind):
		"runway": _runway(s, r, v)
		"route": _route(c, r)
		"heading": _heading(s, r, v)
		"altitude" when not s.options.is_empty(): _altitude(s, r, v)
		"altitude", "altimeter", "code": _pad(s, r, v)
		"wind": _wind(s, r, v)
		"miles": _grid(s, r, v, (range(1, 21) + [25, 30, 35, 40]).map(func(n): return {"value": n, "label": str(n), "note": ""}), 8)
		"letter": _letters(s, r, v)
		"clock": _clock(s, r, v)
		"traffic": _traffic(s, r, v)
		_: _choice(s, r, v)

func _set_it(key: String, v: Variant, next := true) -> void: brain.set_value(key, v, next)
static func same(a: Variant, b: Variant) -> bool: return a != null and b != null and str(a) == str(b)

# ------------------------------------------------------------------ rows of keys
func _choice(s: Dictionary, r: Rect2, v: Variant) -> void:
	var o: Array = s.options; var n := o.size()
	if n == 0: txt(r, "Nothing to choose from right now", 26, SOFT, UiKit.CENTER); return
	var long: bool = o.any(func(x): return str(x.label).length() > 13)
	var cols := n if n <= 3 else (2 if n == 4 and long else (4 if n == 4 or n > 6 and n <= 12 else (3 if n <= 6 else 5))); var need := 0.0
	for x in o: need = maxf(need, UiKit.width(str(x.label), 28, true) + 34.0)
	while cols > 1 and (r.size.x - GAP * (cols - 1)) / cols < need and ceili(n / float(cols - 1)) <= 6: cols -= 1
	_grid(s, r, v, o, cols)

func _grid(s: Dictionary, r: Rect2, v: Variant, o: Array, cols: int) -> void:
	var rows := ceili(o.size() / float(cols)); var per := cols * 6
	if rows > 6: rows = 6
	var pages := ceili(o.size() / float(per)); _page = clampi(_page, 0, pages - 1)
	var w := (r.size.x - GAP * (cols - 1)) / cols; var h := minf((r.size.y - GAP * (rows - 1)) / rows, 150.0); var y0 := r.position.y
	var values: bool = o.all(func(x): return x.value is int)
	for i in mini(per, o.size() - _page * per):
		var x: Dictionary = o[_page * per + i]; var q := Rect2(r.position.x + (i % cols) * (w + GAP), y0 + (i / cols) * (h + GAP), w, h)
		var opt := {"on": same(x.value, v), "note": _brief(str(x.get("note", "")), w - 30.0, h), "fs": 32 if h > 70.0 else 28}
		if not values and i < 9 and h > 60.0 and brain.help() != "trainee": opt.n = i + 1
		key("opt_%s" % str(x.value), q, str(x.label), _set_it.bind(s.key, x.value), opt)
	if pages > 1: arrow_key("page", Rect2(r.end.x - 90, r.end.y - 60, 90, 56), 90.0, func(): _page = (_page + 1) % pages; queue_redraw())

## A note that has to fit on one line of a key: without the part in brackets, then without its last words.
static func _brief(s: String, w: float, h: float) -> String:
	if h > 98.0: return s
	if UiKit.width(s, 24) > w: s = s.get_slice(" (", 0)
	while UiKit.width(s, 24) > w and s.contains(" "): s = s.rsplit(" ", true, 1)[0]
	return s

## The four landing directions where they lie on the map: north runway on top, west on the left.
func _runway(s: Dictionary, r: Rect2, v: Variant) -> void:
	var notes := {}; for o in s.options: notes[str(o.value)] = str(o.get("note", ""))
	var h := minf((r.size.y - 26.0) * 0.5, 170.0); var w := 250.0; var y := r.position.y
	for row in [["09L", "27R"], ["09R", "27L"]]:
		var my := y + h * 0.5; var a := r.position.x + w + 14.0; var b := r.end.x - w - 14.0
		draw_rect(Rect2(a, my - 22, b - a, 44), Color("26343f")); draw_dashed_line(Vector2(a + 70, my), Vector2(b - 70, my), Color("b9c8d0", 0.75), 3.0, 18.0)
		for k in 6: draw_rect(Rect2(a + 12, my - 18 + k * 6.4, 30, 3), Color("b9c8d0", 0.8)); draw_rect(Rect2(b - 42, my - 18 + k * 6.4, 30, 3), Color("b9c8d0", 0.8))
		for i in 2:
			var id: String = row[i]; var opt := {"on": same(id, v), "fs": 44, "note": notes.get(id, "")}
			if brain.help() == "expert": opt.note = ""
			key("opt_" + id, Rect2(r.position.x if i == 0 else r.end.x - w, y, w, h), id, _set_it.bind(s.key, id), opt)
		y += h + 26.0

func _letters(s: Dictionary, r: Rect2, v: Variant) -> void:
	var w := (r.size.x - 6 * 7.0) / 7.0; var h := minf((r.size.y - 3 * GAP) / 4.0, 104.0)
	for i in 26:
		var l := String.chr(65 + i); key("opt_" + l, Rect2(r.position.x + (i % 7) * (w + 7.0), r.position.y + (i / 7) * (h + GAP), w, h), l, _set_it.bind(s.key, l), {"on": same(l, v), "fs": 32, "note": Phraseology.LETTERS[l]})

# ------------------------------------------------------------------ altitude
func _altitude(s: Dictionary, r: Rect2, v: Variant) -> void:
	var a: Aircraft = panel.ac(); var top := 12000.0; var tr := Rect2(r.position.x, r.position.y, 130, r.size.y)
	surface(tr, WELL)
	var ly := func(ft: float) -> float: return tr.end.y - 14.0 - clampf(ft / top, 0.0, 1.0) * (tr.size.y - 28.0)
	for k in 13:
		var y: float = ly.call(k * 1000.0); draw_line(Vector2(tr.end.x - (26 if k % 5 == 0 else 14), y), Vector2(tr.end.x - 2, y), Color(EDGE, 1.0), 2.0)
		if k % 5 == 0: txt(Rect2(tr.position.x + 52, y - 13, 48, 26), str(k), 24, UiKit.DIM, UiKit.RIGHT, false, true)
	if not a.on_ground:
		var y: float = ly.call(a.alt()); UiKit.tri(self, Vector2(tr.position.x + 22, y), 12.0, 90.0, UiKit.ac_color(a)); draw_line(Vector2(tr.position.x + 32, y), Vector2(tr.end.x - 30, y), UiKit.ac_color(a), 2.0)
	if v != null: var y: float = ly.call(float(v)); draw_line(Vector2(tr.position.x + 8, y), Vector2(tr.end.x - 4, y), UiKit.ACCENT, 4.0)
	_grid(s, Rect2(tr.end.x + 14, r.position.y, r.size.x - 144, r.size.y), v, s.options, 3 if s.options.size() > 4 else 2)

# ------------------------------------------------------------------ dials
func _ring(c: Vector2, rad: float, hdg: float, id: String, drag: Callable) -> void:
	draw_circle(c, rad, WELL, true, -1.0, true); draw_arc(c, rad, 0, TAU, 96, EDGE, 2.0, true); draw_arc(c, rad * 0.62, 0, TAU, 72, Color(EDGE, 0.4), 1.0, true)
	for i in 36:
		var u := Vector2.UP.rotated(deg_to_rad(i * 10.0)); var big := i % 3 == 0
		draw_line(c + u * (rad - 3), c + u * (rad - (20 if big else 11)), Color("9fb6c2") if big else Color("47606f"), 3.0 if big else 2.0, true)
		if big: txt(Rect2(c + u * (rad - 40) - Vector2(24, 14), Vector2(48, 28)), "%02d" % (36 if i == 0 else i), 24, SOFT, UiKit.CENTER, false, true)
	if hdg >= 0.0:
		var u := Vector2.UP.rotated(deg_to_rad(hdg)); draw_line(c + u * rad * 0.2, c + u * (rad - 18), UiKit.ACCENT, 5.0, true); UiKit.tri(self, c + u * (rad - 12), 15.0, hdg, UiKit.ACCENT)
	target(id, Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0), Callable(), drag)

func _heading(s: Dictionary, r: Rect2, v: Variant) -> void:
	var a: Aircraft = panel.ac(); var rad := r.size.y * 0.5 - 2.0; var c := r.position + Vector2(rad + 4, rad); var fixed: Array = s.options.filter(func(o): return int(o.value) < 0)
	var now := float(v) if v != null and float(v) >= 0.0 else -1.0
	var u := Vector2.UP.rotated(deg_to_rad(a.heading)); draw_line(c, c + u, Color.TRANSPARENT)
	_ring(c, rad, now, "dial", func(p: Vector2, done: bool):
		var d := p - c
		if d.length() < rad * 0.18: return
		var h := posmod(roundi(rad_to_deg(Vector2.UP.angle_to(d)) / 5.0) * 5, 360); _set_it(s.key, 360 if h == 0 else h, done))
	draw_dashed_line(c + u * 26.0, c + u * rad * 0.74, Color(UiKit.ac_color(a), 0.8), 3.0, 9.0); UiKit.tri(self, c, 17.0, a.heading, UiKit.ac_color(a))
	var x := c.x + rad + 24.0; var w := r.end.x - x; var y := r.position.y
	surface(Rect2(x, y, w, 96), WELL)
	var turn := Units.turn(a.heading, now) if now >= 0.0 else 0.0
	var shown: String = brain.entry.rpad(3, "_") if brain.entry != "" else (Units.hdg3(now) if now >= 0.0 else "___")
	txt(Rect2(x + 20, y, 150, 96), shown, 54, UiKit.TEXT, UiKit.LEFT, true, true)
	txt(Rect2(x + 180, y + 14, w - 196, 32), "Now " + Units.hdg3(a.heading), 24, SOFT, UiKit.RIGHT); if now >= 0.0: txt(Rect2(x + 180, y + 50, w - 196, 32), "%d %s" % [roundi(absf(turn)), "left" if turn < 0.0 else "right"], 24, UiKit.ACCENT, UiKit.RIGHT)
	y += 96.0 + GAP
	var from := now if now >= 0.0 else a.heading; var bw := (w - 3 * GAP) / 4.0
	for i in 4:
		var d: int = [-10, -5, 5, 10][i]; var h := posmod(roundi(from / 5.0) * 5 + d, 360)
		key("step_%d" % d, Rect2(x + i * (bw + GAP), y, bw, 78), "%+d" % d, _set_it.bind(s.key, 360 if h == 0 else h, false), {"fs": 26})
	y += 78.0 + GAP
	for o in fixed: key("opt_%d" % int(o.value), Rect2(x, y, w, 76), str(o.label), _set_it.bind(s.key, o.value), {"fs": 26, "on": same(o.value, v)}); y += 76.0 + GAP
	key("done", Rect2(x, r.end.y - 80, w, 80), "Use %s" % Units.hdg3(now) if now >= 0.0 else "Turn the dial", _set_it.bind(s.key, int(now)), {"kind": "go", "fs": 28} if now >= 0.0 else {"off": "", "fs": 26})

func _wind(s: Dictionary, r: Rect2, v: Variant) -> void:
	var w: Dictionary = v if v is Dictionary else {"dir": 0, "kt": 0, "gust": 0}
	var rad := r.size.y * 0.5 - 2.0; var c := r.position + Vector2(rad + 4, rad); var put := func(k: String, n: int, done := false) -> void:
		var q := w.duplicate(); q[k] = n
		if k == "kt" and n < 3: q.kt = 0; q.dir = 0; q.gust = 0
		if int(q.gust) > 0 and int(q.gust) <= int(q.kt): q.gust = 0
		_set_it(s.key, q, done)
	_ring(c, rad, float(w.dir) if int(w.dir) > 0 else -1.0, "dial", func(p: Vector2, _done: bool):
		var d := p - c
		if d.length() < rad * 0.18: return
		var h := posmod(roundi(rad_to_deg(Vector2.UP.angle_to(d)) / 10.0) * 10, 360); put.call("dir", 360 if h == 0 else h))
	if int(w.dir) > 0: # the wind blows from there across the field
		var u := Vector2.UP.rotated(deg_to_rad(float(w.dir)))
		for k in 3: var p: Vector2 = c + u * (rad * 0.5 - k * rad * 0.28); UiKit.tri(self, p, 11.0, float(w.dir) + 180.0, Color(UiKit.ACCENT, 0.75 - k * 0.2))
	var x := c.x + rad + 24.0; var ww := r.end.x - x; var y := r.position.y
	surface(Rect2(x, y, ww, 72), WELL)
	var shown := "%s at %s" % ["%03d" % int(w.dir) if int(w.dir) > 0 else "___", str(w.kt) if int(w.kt) > 0 else "__"] + (" gusts %d" % int(w.gust) if int(w.gust) > 0 else "")
	if brain.entry != "": shown = brain.entry.left(3).rpad(3, "_") + " at " + brain.entry.substr(3, 2).rpad(2, "_") + (" gusts " + brain.entry.substr(5) if brain.entry.length() > 5 else "")
	elif v is Dictionary and int(w.kt) < 3 and int(w.dir) == 0: shown = "calm"
	txt(Rect2(x + 18, y, ww - 36, 72), shown, 38, UiKit.TEXT, UiKit.LEFT, true, true); y += 72.0 + GAP
	for q in [["kt", "Speed in knots", 40.0], ["gust", "Gusts, if there are any", 50.0]]: y = _ruler(q[0], q[1], q[2], int(w[q[0]]), Rect2(x, y, ww, 96), put) + GAP
	var ok: bool = v is Dictionary and (int(w.kt) >= 3 and int(w.dir) > 0 or int(w.kt) == 0)
	key("calm", Rect2(x, r.end.y - 76, 150, 76), "Calm", _set_it.bind(s.key, {"dir": 0, "kt": 0, "gust": 0}), {"fs": 26, "kind": "plain"})
	key("done", Rect2(x + 150 + GAP, r.end.y - 76, ww - 150 - GAP, 76), "Use this wind" if ok else "Direction and speed", _set_it.bind(s.key, w), {"kind": "go", "fs": 26} if ok else {"off": "", "fs": 24})

## A scale to touch, with a key at each end for single steps.
func _ruler(k: String, caption: String, top: float, n: int, r: Rect2, put: Callable) -> float:
	txt(Rect2(r.position.x, r.position.y, r.size.x - 70, 26), caption, 24, UiKit.DIM); txt(Rect2(r.end.x - 70, r.position.y, 70, 26), str(n) if n > 0 else "none", 24, UiKit.TEXT, UiKit.RIGHT, true)
	var y := r.position.y + 28.0; var h := 64.0; var t := Rect2(r.position.x + 66, y, r.size.x - 132, h)
	key(k + "_less", Rect2(r.position.x, y, 58, h), "-", func(): put.call(k, maxi(0, n - 1)), {"fs": 30}); key(k + "_more", Rect2(r.end.x - 58, y, 58, h), "+", func(): put.call(k, mini(int(top), n + 1)), {"fs": 30})
	surface(t, WELL); var x0 := t.position.x + 14.0; var w := t.size.x - 28.0
	if n > 0: UiKit.box(self, Rect2(x0, y + 14, w * n / top, 10), UiKit.ACCENT, 4)
	for i in int(top / 5.0) + 1:
		var x := x0 + w * i * 5.0 / top; draw_line(Vector2(x, y + 28), Vector2(x, y + (36 if i % 2 else 40)), Color("5d7888"), 2.0)
		if i % 2 == 0: txt(Rect2(x - 20, y + 40, 40, 22), str(i * 5), 24, UiKit.DIM, UiKit.CENTER, false, true)
	target(k + "_scale", t, Callable(), func(p: Vector2, _d: bool): put.call(k, clampi(roundi((p.x - x0) / w * top), 0, int(top))))
	return y + h

func _clock(s: Dictionary, r: Rect2, v: Variant) -> void:
	var a: Aircraft = panel.ac(); var c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.5); var rad := r.size.y * 0.5 - 32.0
	draw_arc(c, rad, 0, TAU, 90, EDGE, 2.0, true); draw_arc(c, rad * 0.45, 0, TAU, 60, Color(EDGE, 0.4), 1.0, true)
	UiKit.tri(self, c, 22.0, 0.0, UiKit.ac_color(a)); txt(Rect2(c + Vector2(-90, 30), Vector2(180, 28)), a.callsign, 24, SOFT, UiKit.CENTER)
	for n in range(1, 13):
		var p := c + Vector2.UP.rotated(deg_to_rad(n * 30.0)) * rad; key("opt_%d" % n, Rect2(p - Vector2(32, 30), Vector2(64, 60)), str(n), _set_it.bind(s.key, n), {"on": same(n, v), "fs": 30})
	txt(Rect2(r.position.x, r.position.y, 310, 60), "As seen from the cockpit", 24, UiKit.DIM)

# ------------------------------------------------------------------ number pad
func _pad(s: Dictionary, r: Rect2, v: Variant) -> void:
	var code: bool = s.kind == "code"; var h := (r.size.y - 3 * GAP) / 4.0; var w := 150.0
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "<"]
	for i in 12:
		var ch: String = keys[i]
		if ch == "" or (code and ch in ["8", "9"]): continue
		var q := Rect2(r.position.x + (i % 3) * (w + GAP), r.position.y + (i / 3) * (h + GAP), w, h)
		if ch == "<": key("pad_back", q, "", func(): brain.entry = brain.entry.left(-1); brain.changed(), {"kind": "plain"}); UiKit.tri(self, q.get_center(), 12.0, 270.0, SOFT)
		else: key("pad_" + ch, q, ch, brain.type_char.bind(ch), {"fs": 36})
	var x := r.position.x + 3 * (w + GAP) + 14.0; var ww := r.end.x - x; surface(Rect2(x, r.position.y, ww, 130), WELL)
	var e: String = brain.entry; var shown := ""
	match str(s.kind):
		"altimeter": shown = (e.rpad(4, "_").left(2) + "." + e.rpad(4, "_").right(2)) if e != "" else ("%.2f" % (int(v) / 100.0) if v != null else "__.__")
		"altitude": shown = (e.rpad(3, "_") + "00") if e != "" else (PanelCommon.thousands(int(v)) if v != null else "___00")
		_: shown = e.rpad(4, "_") if e != "" else (str(v) if v != null else "____")
	txt(Rect2(x + 16, r.position.y, ww - 32, 130), shown, 72, UiKit.TEXT, UiKit.CENTER, true, true)
	txt(Rect2(x, r.position.y + 140, ww, 30), {"altimeter": "Four digits, for example 29.92", "altitude": "In hundreds of feet: 045 is 4,500", "code": "Four digits, 0 to 7"}.get(s.kind, ""), 24, UiKit.DIM, UiKit.CENTER)
	var y := r.position.y + 184.0
	for o in s.options.slice(0, 2): key("opt_%s" % str(o.value), Rect2(x, y, ww, 88), str(o.label), _set_it.bind(s.key, o.value), {"fs": 32, "note": str(o.get("note", "")), "on": same(o.value, v)}); y += 88.0 + GAP
	if v != null and s.options.is_empty(): key("done", Rect2(x, r.end.y - 80, ww, 80), "Keep it", _set_it.bind(s.key, v), {"kind": "go", "fs": 26})

# ------------------------------------------------------------------ other aircraft
func _traffic(s: Dictionary, r: Rect2, v: Variant) -> void:
	var a: Aircraft = panel.ac(); var o: Array = []; var none := {}
	for x in s.options:
		if str(x.value) == "": none = x; continue
		var q := Phraseology.find_aircraft(x.value)
		if q != null: o.append([Units.dist_h(q.pos, a.pos), x, q])
	o.sort_custom(func(x, y): return x[0] < y[0])
	var y := r.position.y; var bottom := r.end.y
	if not none.is_empty(): key("opt_", Rect2(r.position.x, y, r.size.x, 74), str(none.label), _set_it.bind(s.key, none.value), {"on": v != null and str(v) == "", "fs": 28, "n": 1}); y += 74.0 + GAP
	if o.is_empty(): if none.is_empty(): txt(r, "Nobody is near", 26, SOFT, UiKit.CENTER)
	var rows := int((bottom - y + GAP) / (88.0 + GAP)); var per := rows * 2; var pages := maxi(1, ceili(o.size() / float(per))); _page = clampi(_page, 0, pages - 1)
	if pages > 1: per -= 1
	var w := (r.size.x - GAP) * 0.5
	for i in mini(per, o.size() - _page * per):
		var e: Array = o[_page * per + i]; var q: Aircraft = e[2]; var b := Rect2(r.position.x + (i % 2) * (w + GAP), y + (i / 2) * (88.0 + GAP), w, 88)
		var d: String = "%.1f nm" % (e[0] / Units.M_PER_NM) if not a.on_ground or not q.on_ground else "%d m" % int(snappedf(e[0], 10.0))
		key("opt_%s" % str(e[1].value), b, q.callsign, _set_it.bind(s.key, e[1].value), {"on": same(e[1].value, v), "fs": 28, "align": UiKit.LEFT, "tint": UiKit.ac_color(q), "note": "%s, %s" % [AircraftTypes.get_type(q.type).name, str(q.phase_name()).to_lower()]})
		txt(Rect2(b.end.x - 150, b.position.y + 10, 104, 34), d, 24, SOFT, UiKit.RIGHT); UiKit.tri(self, Vector2(b.end.x - 26, b.position.y + 27), 10.0, Units.turn(a.heading, Units.bearing(a.pos, q.pos)), UiKit.ACCENT)
	if pages > 1: key("page", Rect2(r.position.x + w + GAP, y + (rows - 1) * (88.0 + GAP), w, 88), "More", func(): _page = (_page + 1) % pages; queue_redraw(), {"kind": "plain"})

# ------------------------------------------------------------------ taxi route
func _route(c: Dictionary, r: Rect2) -> void:
	var a: Aircraft = panel.ac(); var goal := SurfaceRoute.goal_of(c)
	if goal == "" or goal == "S" or not Airport.nodes.has(goal):
		txt(r, "Choose the %s first" % ("stand" if c.t == "TAXI_GATE" else "holding point"), 28, SOFT, UiKit.CENTER); return
	var who := "%d/%s" % [a.id, goal]
	if _via_for != who: _via_for = who; _via = c.get("via", []).duplicate() if c.get("_custom", false) else []
	var trial := {"t": c.t, "entry": c.get("entry", ""), "stand": c.get("stand", ""), "route": c.get("route", []), "via": c.get("via", [])}
	if not _via.is_empty(): SurfaceRoute.fill(a, trial, _via)
	var mw := 640.0; map.brain = brain; map.visible = true; map.position = r.position; map.size = Vector2(mw, r.size.y)
	var x := r.position.x + mw + 14.0; var w := r.end.x - x; var y := r.position.y; var o: Array = brain.route_options()
	if trial.route.is_empty() and not o.is_empty() and hot.begins_with("way_"): trial.route = o[int(hot.trim_prefix("way_"))].value
	map.show_route(a, trial, trial.via if not trial.route.is_empty() else [])
	var names := SurfaceRoute.names(); var nrows := ceili(names.size() / 5.0); var ch := 42.0; var y2 := r.end.y - 58.0 - GAP - nrows * (ch + 7.0)
	var n := mini(o.size(), 3); var wh := minf((y2 - y - GAP) / maxf(n, 1.0) - 8.0, 84.0)
	for i in n:
		var q := Rect2(x, y, w, wh); var tall := wh > 70.0
		key("way_%d" % i, q, str(o[i].label), _use_way.bind(o[i].value), {"fs": 28 if UiKit.width(str(o[i].label), 28, true) < w - 40.0 else 24, "note": str(o[i].note) if tall else "", "align": UiKit.LEFT, "on": _via.is_empty() and c.get("route", []) == o[i].value})
		if not tall and UiKit.width(str(o[i].label), 28, true) + UiKit.width(str(o[i].note), 24) < w - 52.0: txt(Rect2(q.position.x + w * 0.5, q.position.y, w * 0.5 - 14, wh - 4), str(o[i].note), 24, SOFT, UiKit.RIGHT)
		y += wh + 8.0
	var cw := (w - 4 * 7.0) / 5.0; y = y2
	for i in names.size():
		key("twy_" + names[i], Rect2(x + (i % 5) * (cw + 7.0), y + (i / 5) * (ch + 7.0), cw, ch), names[i], _toggle_way.bind(names[i]), {"fs": 24, "on": _via.has(names[i]) or _via.is_empty() and trial.via.has(names[i])})
	if _via.is_empty(): txt(Rect2(x, r.end.y - 58, w, 58), "Or touch taxiways in order", 24, UiKit.DIM, UiKit.CENTER)
	else: key("done", Rect2(x, r.end.y - 58, w, 58), "Use this way", _use_way.bind(trial.route, true), {"kind": "go", "fs": 26})

func _use_way(route: Array, custom := false) -> void:
	var c: Dictionary = brain.cmd_of(brain.editing); c._custom = custom
	if not custom: _via = []
	brain.set_value("route", route)

func _toggle_way(n: String) -> void:
	if _via.has(n): _via.erase(n)
	else: _via.append(n)
	queue_redraw()
