extends RefCounted
## The drawings of the guidebook. Maps and tables are drawn from the data of the game, so a desk that moves also moves here.
## "@what args" in guide/pages/*.txt calls paint(what, args). A new picture needs a line in H and a function of the same name.

const Book := preload("res://guide/book.gd")
const INK := Color("24323c")
const SOFT := Color("66747c")
const RED := Color("d6382f")
const LABEL := Color("0f4c81")
const PLATE := Color("d9d4c5")
## height of each picture; plan and steps work theirs out
const H := {"plan": 336.0, "switch": 190.0, "chain": 236.0, "breakers": 236.0, "servers": 330.0, "terminal": 214.0, "ils": 226.0, "thermo": 120.0, "alarm_tiles": 220.0, "airport": 240.0, "airfield_panel": 262.0, "alphabet": 312.0, "steps": 312.0, "radio_screen": 470.0}
const M := 21.0                      ## pixels per metre on the maps of the tower

var v: Control                       ## guide_view.gd

func _init(view: Control) -> void: v = view

func height(what: String, _args: String, _w: float) -> float:
	if not H.has(what): push_error("guidebook: no picture called " + what)
	return H.get(what, 40.0)

func paint(what: String, args: String, r: Rect2) -> void:
	if H.has(what): call("_" + what, args, r)

func _t(r: Rect2, s: String, fs := 22, col := INK, align := UiKit.LEFT, bold := false, mono := false) -> void: v.fit(r, s, fs, col, align, bold, mono)
func _dot(c: Vector2, r: float, col: Color) -> void: v.draw_circle(c, r, col, true, -1, true)
func _card(r: Rect2, bg := Color("fdfaf2")) -> void: UiKit.box(v, r, bg, 10, Color("d3c9b1"), 2)

## A map pin whose tip is at p
func pin(p: Vector2, s: float, col: Color) -> void:
	v.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-s * 0.86, -s * 1.5), p + Vector2(s * 0.86, -s * 1.5)]), col); _dot(p + Vector2(0, -s * 1.9), s, col); _dot(p + Vector2(0, -s * 1.9), s * 0.4, Color.WHITE)

# ------------------------------------------------------------------ where things are
## Position in tower metres; Vector3.INF when the tower has no such thing
static func place(id: String) -> Vector3:
	if id.begins_with("seat:"):
		for c in TowerLayout.CHAIRS: if c[0] == id.substr(5): return Vector3(c[2][0], c[2][1], c[2][2])
		return Vector3.INF
	if id == "airport": return AirfieldDesk.PLACE.at + Vector3(0, 50, 0)
	for d in [TowerLayout.PANELS, SystemPlaces.PANELS, StartupPlaces.PANELS, TowerLayout.SPOTS]:
		if not d.has(id): continue
		var a: Array = d[id] if d[id] is Array else d[id].at
		if a[0] is Array: a = a[0]
		return Vector3(a[0], a[1], a[2])
	return Vector3.INF

static func marks(args: String) -> Array:       ## [[place, name]]
	return Array(args.get_slice("|", 1).split(",")).map(func(s): return [s.get_slice("=", 0).strip_edges(), s.get_slice("=", 1).strip_edges()])

func _plan(args: String, r: Rect2) -> void:
	var cab := args.begins_with("cab"); var ms := marks(args); _card(r); var c := r.position + Vector2(168, 168); var at := func(p: Vector3) -> Vector2: return c + Vector2(p.x, p.z) * M
	var o := PackedVector2Array(); for i in 8: o.append(c + Vector2.from_angle(deg_to_rad(22.5 + 45.0 * i)) * 7.55 / cos(deg_to_rad(22.5)) * M)
	v.draw_colored_polygon(o, Color("dfe8ec") if cab else Color("dcdfe6")); o.append(o[0])
	if cab: _box_at(at.call(Vector3(0, 0, -0.9)), Vector2(6.6, 5.4) * M, Color("cfdbe0"), 26); _box_at(at.call(AirfieldDesk.PLACE.at), Vector2(1.0, AirfieldDesk.LONG) * M, Color("8d9aa3"), 3)
	else:
		v.draw_colored_polygon(PackedVector2Array([at.call(Vector3(-7.0, 0, 2.95)), at.call(Vector3(7.0, 0, 2.95)), at.call(Vector3(7.0, 0, 3.2)), at.call(Vector3(3.1, 0, 7.1)), at.call(Vector3(-3.1, 0, 7.1)), at.call(Vector3(-7.0, 0, 3.2))]), Color("d8cfbf"))
		v.draw_line(at.call(Vector3(-7.5, 0, 2.83)), at.call(Vector3(3.5, 0, 2.83)), INK, 4.0); v.draw_line(at.call(Vector3(4.5, 0, 2.83)), at.call(Vector3(7.5, 0, 2.83)), INK, 4.0)
		for id in ["generator", "switchboard", "distribution", "battery", "rack_a", "rack_b", "radio", "cooling", "bench"]:
			for b in SystemPlaces.BOXES: if b[2] == id: var x: Array = b[1]; v.draw_colored_polygon(_quad(at.call(Vector3(x[0], 0, x[2])), Vector2(b[0][0], b[0][2]) * M, atan2(x[5], x[3])), Color("8d9aa3"))
		_box_at(at.call(place("generator")), Vector2(0.95, 1.7) * M, Color("8d9aa3"), 3); _box_at(at.call(place("console") + Vector3(0.12, 0, 0)), Vector2(0.4, 1.8) * M, Color("8d9aa3"), 2)
		_t(Rect2(at.call(Vector3(-3.4, 0, 0.4)), Vector2(6.8 * M, 26)), "Radar room", 20, SOFT, UiKit.CENTER)
	v.draw_polyline(o, INK, 5.0, true)
	for id in TowerLayout.PANELS:          # every screen is a dark line, every working chair a circle
		var a: Array = TowerLayout.PANELS[id]; if (a[1] > 49.0) != cab or id.begins_with("wall") or id in ["weather", "big_air", "staffing"]: continue
		var x := Vector2(a[3], a[5]).normalized() * 0.27 * M; var p: Vector2 = at.call(Vector3(a[0], 0, a[2])); v.draw_line(p - x, p + x, Color("3f525e"), 7.0)
	for ch in TowerLayout.CHAIRS: if (ch[2][1] > 49.0) == cab and not str(ch[0]).begins_with("SPARE"): var p: Vector2 = at.call(Vector3(ch[2][0], 0, ch[2][2])); _dot(p, 7.0, Color("a5b1b8")); v.draw_arc(p, 7.0, 0, TAU, 20, Color("6d7c85"), 1.5, true)
	_t(Rect2(r.position + Vector2(8, 4), Vector2(60, 26)), "N", 20, SOFT, UiKit.LEFT, true); UiKit.tri(v, r.position + Vector2(36, 18), 9.0, 0.0, SOFT)
	var real := ms.map(func(m): return at.call(place(m[0]))); var lx := r.position.x + 344.0; var lw := r.end.x - lx - 10.0
	if ms.size() == 1:
		pin(real[0], 11.0, RED); _t(Rect2(lx, r.position.y + 96, lw, 32), "Here:", 22, SOFT); _t(Rect2(lx, r.position.y + 126, lw, 34), ms[0][1], 26, RED, UiKit.LEFT, true); _t(Rect2(lx, r.position.y + 166, lw, 30), _room(cab, place(ms[0][0])), 22, SOFT); return
	var spread := _apart(real); var step := minf(34.0, 316.0 / ms.size()); var y0 := r.get_center().y - step * ms.size() * 0.5
	for i in ms.size(): if real[i].distance_to(spread[i]) > 5.0: v.draw_line(real[i], spread[i], RED, 2.0, true); _dot(real[i], 3.5, RED)
	for i in ms.size():
		for p in [spread[i], Vector2(lx + 12, y0 + (i + 0.5) * step)]: _dot(p, 12.5, Color.WHITE); _dot(p, 11.5, RED); _t(Rect2(p - Vector2(13, 13), Vector2(26, 26)), str(i + 1), 20 if i < 9 else 18, Color.WHITE, UiKit.CENTER, true)
		_t(Rect2(lx + 32, y0 + i * step, lw - 32, step), ms[i][1])

static func _room(cab: bool, p: Vector3) -> String: return "Cab, on top" if cab else "Equipment room" if p.z > 2.83 else "Radar room"

func _apart(p: Array) -> Array:
	var q := p.duplicate()
	for n in 60:
		for i in q.size():
			for j in i:
				var d: Vector2 = q[i] - q[j]; var l := d.length(); if l >= 27.0: continue
				if l < 0.1: d = Vector2(1, 0.3); l = 1.0
				var s := d / l * (27.0 - l) * 0.5; q[i] += s; q[j] -= s
	return q

func _box_at(c: Vector2, s: Vector2, col: Color, rad := 4) -> void: UiKit.box(v, Rect2(c - s * 0.5, s), col, rad)
static func _quad(c: Vector2, s: Vector2, a: float) -> PackedVector2Array:
	var x := Vector2.from_angle(a) * s.x * 0.5; var y := Vector2.from_angle(a + PI * 0.5) * s.y * 0.5; return PackedVector2Array([c - x - y, c + x - y, c + x + y, c - x + y])

# ------------------------------------------------------------------ switches as they look: kind | label | positions | which one is on
func _switch(args: String, r: Rect2) -> void:
	var a := Array(args.split("|")).map(func(s): return s.strip_edges()); var pos := Array(a[2].split(",")).map(func(s): return s.strip_edges()); var on := int(a[3]); var n := pos.size()
	_card(r); var p := Rect2(r.position + Vector2(14, 14), Vector2(230, r.size.y - 28)); UiKit.box(v, p, PLATE, 8, Color("a9a492"), 2); for q in [Vector2(12, 12), Vector2(p.size.x - 12, 12), Vector2(12, p.size.y - 12), p.size - Vector2(12, 12)]: _dot(p.position + q, 4.0, Color("8f8a79"))
	var c := p.get_center() + Vector2(0, 12)
	match a[0]:
		"rotary", "key":
			for i in n: var d := Vector2.from_angle(_ang(i, n)); v.draw_line(c + d * 45, c + d * 57, INK, 3.0, true)
			_dot(c + Vector2(2, 3), 40, Color(0, 0, 0, 0.25)); _dot(c, 39, Color("2b3238") if a[0] == "rotary" else Color("b9bfc3")); var d := Vector2.from_angle(_ang(on, n))
			if a[0] == "rotary": v.draw_line(c - d * 30, c + d * 34, Color("454f57"), 20.0, true); v.draw_line(c + d * 12, c + d * 34, Color.WHITE, 5.0, true)
			else: _dot(c, 27, Color("8d959a")); v.draw_line(c - d * 22, c + d * 30, Color("5d656a"), 13.0, true); _dot(c - d * 20, 10, Color("c9a13b")); v.draw_line(c + d * 14, c + d * 30, Color("c9a13b"), 7.0, true)
		"guard":
			UiKit.box(v, Rect2(c + Vector2(-34, -64), Vector2(68, 34)), Color("c5342b"), 6, Color("8e211a"), 2); v.draw_line(c + Vector2(-34, -31), c + Vector2(34, -31), Color("8e211a"), 4.0)
			_dot(c + Vector2(0, 14), 17, Color("7d868b")); _dot(c + Vector2(0, 14), 11, Color("3a4247")); var e := c + Vector2(0, 14 + (30 if on == 0 else -30)); v.draw_line(c + Vector2(0, 14), e, Color("d6dbde"), 12.0, true); _dot(e, 9, Color("eef1f2"))
		"mushroom":
			UiKit.box(v, Rect2(c - Vector2(58, 58), Vector2(116, 116)), Color("f2c230"), 12, Color("b88f17"), 2); _dot(c + Vector2(2, 4), 40, Color(0, 0, 0, 0.3)); _dot(c, 39, Color("b3241c")); _dot(c - Vector2(5, 6), 27, Color("d63a30"))
	_t(Rect2(p.position + Vector2(8, 4), Vector2(p.size.x - 16, 26)), a[1], 20, INK, UiKit.CENTER, true)
	var x := p.end.x + 24.0; var row := minf(40.0, (r.size.y - 20.0) / n) if n <= 4 else 40.0
	if n > 4:            # many small steps: say first, last and the one that is on
		_t(Rect2(x, r.position.y + 34, 330, 34), "%s, then %s to %s" % [pos[0], pos[1], pos[n - 2]]); _t(Rect2(x, r.position.y + 74, 330, 34), pos[on], 26, RED, UiKit.LEFT, true); _t(Rect2(x, r.position.y + 112, 330, 34), "is where it belongs"); return
	var y := r.get_center().y - row * n * 0.5
	for i in n:
		var q := Rect2(x, y + i * row, 330, row); if i == on: UiKit.box(v, q.grow_individual(0, -2, -10, -2), Color("d9ead9"), 8)
		_dot(Vector2(x + 18, q.get_center().y), 7, Color("2e7d5b") if i == on else Color("b9b29e")); _t(q.grow_individual(-38, 0, -12, 0), pos[i], 24, INK, UiKit.LEFT, i == on)

static func _ang(i: int, n: int) -> float: return -PI * 0.5 + (i - (n - 1) * 0.5) * (deg_to_rad(52.0) if n <= 4 else deg_to_rad(280.0) / (n - 1))

## a > b > c, x > y: lines of boxes with arrows
func _chain(args: String, r: Rect2) -> void:
	var y := r.position.y + 6.0; var last := {}
	for l in args.split(","):
		var parts := Array(l.split(">")).map(func(s): return s.strip_edges()); var x := r.position.x + (0.0 if last.is_empty() else 96.0)
		if not last.is_empty(): v.draw_polyline(PackedVector2Array([Vector2(r.position.x + 48, last.y), Vector2(r.position.x + 48, y + 28), Vector2(x - 6, y + 28)]), SOFT, 4.0); UiKit.tri(v, Vector2(x - 8, y + 28), 9.0, 90.0, SOFT)
		for i in parts.size():
			var w := UiKit.width(parts[i], 22, true) + 28.0; var end: bool = i == parts.size() - 1; UiKit.box(v, Rect2(x, y, w, 56), Color("2f6f9f") if end else Color("fdfaf2"), 8, Color("2f6f9f"), 2); _t(Rect2(x, y, w, 56), parts[i], 22, Color.WHITE if end else INK, UiKit.CENTER, true); x += w
			if not end: v.draw_line(Vector2(x + 2, y + 28), Vector2(x + 24, y + 28), SOFT, 4.0); UiKit.tri(v, Vector2(x + 24, y + 28), 9.0, 90.0, SOFT); x += 36.0
			if x > r.end.x + 1.0: v._clip("chain is too long: " + l)
		if last.is_empty(): last = {"y": y + 56.0}
		y += 82.0

func _breakers(_a: String, r: Rect2) -> void:
	UiKit.box(v, r, Color("6f7a80"), 10, Color("4d565b"), 2); var rows := [["Main", "MAIN"], ["Essential", "ESS"], ["Computers", "UPS"]]
	for i in 3:
		var y := r.position.y + 10.0 + i * 73.0; var n := Building.CIRCUITS.values().filter(func(c): return c[1] == rows[i][1]).size(); UiKit.box(v, Rect2(r.position.x + 10, y, r.size.x - 20, 68), Color("eceae2"), 5); _t(Rect2(r.position.x + 22, y, 130, 68), rows[i][0], 22, INK, UiKit.LEFT, true)
		var w := (r.size.x - 190.0) / n
		for k in n:
			var c := Vector2(r.position.x + 168 + (k + 0.5) * w, y + 34); var down: bool = i == 0 and k == 3; UiKit.box(v, Rect2(c - Vector2(12, 26), Vector2(24, 52)), Color("2b3238"), 4)
			UiKit.box(v, Rect2(c + Vector2(-7, 2 if down else -20), Vector2(14, 18)), RED if down else Color("e4e7e8"), 3); if down: v.draw_arc(c, 34, 0, TAU, 40, RED, 4.0, true)

func _servers(_a: String, r: Rect2) -> void:
	var w := (r.size.x - 24.0) / 3.0; var i := 0
	for rack in ["rack_a", "rack_b", "rack_c"]:
		var q := Rect2(r.position.x + i * (w + 12), r.position.y, w, r.size.y); UiKit.box(v, q, Color("2b3238"), 8, Color("14191d"), 3); _t(Rect2(q.position + Vector2(0, 6), Vector2(w, 34)), Building.CIRCUITS[rack][0], 22, Color.WHITE, UiKit.CENTER, true); var y := q.position.y + 46.0
		for s in Building.SERVERS.values(): if s[1] == rack: UiKit.box(v, Rect2(q.position.x + 8, y, w - 16, 40), Color("48545c"), 4); _dot(Vector2(q.position.x + 22, y + 20), 5, UiKit.GOOD); _t(Rect2(q.position.x + 33, y, w - 44, 40), s[0], 18, Color("e8eef1")); y += 45.0
		i += 1

func _terminal(args: String, r: Rect2) -> void:
	UiKit.box(v, r, Color("0a1410"), 10, Color("39443f"), 4); var y := r.position.y + 14.0
	for l in args.split(";"): _t(Rect2(r.position.x + 22, y, r.size.x - 40, 40), "> " + l.strip_edges(), 24, Color("7ee2a0"), UiKit.LEFT, false, true); y += 46.0
	v.draw_rect(Rect2(r.position.x + 22, y + 6, 14, 28), Color("7ee2a0"))

func _ils(_a: String, r: Rect2) -> void:
	UiKit.box(v, r, Color("cfe3ee"), 10, Color("9db9c8"), 2); var g := r.end.y - 36.0; UiKit.box(v, Rect2(r.position.x + 2, g, r.size.x - 4, 34), Color("a9bd86"), 8); var td := Vector2(r.position.x + 130, g); UiKit.box(v, Rect2(r.position.x + 24, g - 2, 190, 9), Color("4b555c"), 2)
	var far := Vector2(r.end.x - 20, r.position.y + 62); v.draw_colored_polygon(PackedVector2Array([td, far + Vector2(0, -24), far + Vector2(0, 24)]), Color(0.18, 0.49, 0.36, 0.28)); v.draw_line(td, far, Color("2e7d5b"), 3.0, true)
	var p := td.lerp(far, 0.62); var a := (td - far).angle(); v.draw_set_transform_matrix(Transform2D(0.0, Vector2.ONE * v._scale(), 0.0, v._off()) * Transform2D(a - PI + 0.05, p))
	UiKit.box(v, Rect2(-46, -10, 92, 19), Color.WHITE, 9, INK, 2); v.draw_colored_polygon(PackedVector2Array([Vector2(28, -9), Vector2(46, -34), Vector2(50, -9)]), LABEL); v.draw_line(Vector2(-12, 3), Vector2(14, 12), INK, 6.0, true); v.draw_set_transform(v._off(), 0.0, Vector2.ONE * v._scale())
	_t(Rect2(r.position.x + 16, r.position.y + 10, 330, 30), "The way down: 3 degrees", 22, INK, UiKit.LEFT, true); _t(Rect2(r.position.x + 224, g, 200, 34), "Runway", 20, INK); _t(Rect2(r.position.x + 330, g - 40, 290, 30), "too low: go up", 20, SOFT, UiKit.RIGHT)

func _thermo(_a: String, r: Rect2) -> void:
	_card(r); var x0 := r.position.x + 30.0; var w := r.size.x - 60.0; var y := r.position.y + 46.0; var at := func(t: float) -> float: return x0 + w * (t - 18.0) / 34.0
	for z in [[18.0, 36.0, "5fae7f"], [36.0, 46.0, "e6b23c"], [46.0, 52.0, "cf4238"]]: v.draw_rect(Rect2(at.call(z[0]), y, at.call(z[1]) - at.call(z[0]), 24), Color(z[2]))
	for t in [[22, "22 °C normal"], [36, "36 alarm"], [46, "46 off"]]: var x: float = at.call(float(t[0])); v.draw_line(Vector2(x, y - 6), Vector2(x, y + 30), INK, 3.0); _t(Rect2(x - (70 if t[0] < 40 else 60), y + 32, 160 if t[0] < 40 else 120, 30), t[1], 20, INK, UiKit.CENTER)
	_t(Rect2(x0, r.position.y + 8, w, 28), "Heat in the equipment room", 20, SOFT)

func _alarm_tiles(_a: String, r: Rect2) -> void:
	UiKit.box(v, r, Color("3a4349"), 10, Color("1f262a"), 3); var w := (r.size.x - 50.0) / 4.0; var i := 0; var lit := {"mains": 1, "generator": 1}
	for k in SystemPlaces.ALARM_WINDOWS:
		var c: Color = {"red": Color("e2493d"), "amber": Color("f0a92e"), "white": Color("f1f1ea")}[SystemPlaces.ALARM_WINDOWS[k].color]; var on := lit.has(k); var q := Rect2(r.position + Vector2(10 + (i % 4) * (w + 10), 10 + (i / 4) * 68), Vector2(w, 62)); UiKit.box(v, q, c if on else c.darkened(0.55), 5, Color("15191c"), 2)
		var ls: Array = SystemPlaces.LAMPS["alarm_" + k].opts.lines
		for j in ls.size(): _t(Rect2(q.position + Vector2(4, 31 - ls.size() * 13 + j * 26), Vector2(w - 8, 26)), ls[j], 20, Color("1d1408") if on else Color("f3ede0"), UiKit.CENTER, true)
		i += 1

# ------------------------------------------------------------------ the airport from above
func _airport(_a: String, r: Rect2) -> void:
	UiKit.box(v, r, Color("cddbb9"), 10, Color("a5b78c"), 2); var k := (r.size.x - 40.0) / 3480.0; var c := Vector2(r.get_center().x, r.position.y + 44); var m := func(p: Vector3) -> Vector2: return c + Vector2(p.x * k, (p.z + 800.0) * 0.19)
	for e in Airport.edges.values(): if e.a < e.b and e.kind != "stand" and e.kind != "runway": v.draw_line(m.call(Airport.nodes[e.a].p), m.call(Airport.nodes[e.b].p), Color("8f9a9f"), 4.0, true)
	for id in ["09L", "09R"]:
		var q: Dictionary = Airport.RWY[id]; var a: Vector2 = m.call(q.thr); var b: Vector2 = m.call(q.end); v.draw_line(a, b, Color("3d474d"), 17.0); v.draw_dashed_line(a + Vector2(56, 0), b - Vector2(56, 0), Color(1, 1, 1, 0.8), 2.0, 12.0)
		_t(Rect2(a + Vector2(4, -13), Vector2(48, 26)), id, 18, Color.WHITE, UiKit.LEFT, true); _t(Rect2(b + Vector2(-52, -13), Vector2(48, 26)), q.opp, 18, Color.WHITE, UiKit.RIGHT, true)
	for n in Airport.PARALLELS: var l: Array = Airport.PARALLELS[n]; var p: Vector2 = m.call(Vector3(l[1] + 60.0, 0, l[0])); _dot(p, 11, Color("f2c230")); _t(Rect2(p - Vector2(12, 12), Vector2(24, 24)), n, 18, INK, UiKit.CENTER, true)
	var y: float = m.call(Vector3(0, 0, 40)).y; UiKit.box(v, Rect2(c.x - 250, y, 500, 34), Color("b9b2a0"), 5); _t(Rect2(c.x - 250, y, 210, 34), "Stands, terminal", 20, INK, UiKit.CENTER)
	var t: Vector2 = Vector2(m.call(Airport.TOWER_POS).x, y + 17); _dot(t, 9, RED); _t(Rect2(t + Vector2(16, -15), Vector2(120, 30)), "Tower", 20, INK, UiKit.LEFT, true)

func _airfield_panel(_a: String, r: Rect2) -> void:
	UiKit.box(v, r, PLATE, 10, Color("a9a492"), 2); var y := r.position.y + 14.0; var i := 0
	for e in [["09L", "27R", "North, 09L/27R"], ["09R", "27L", "South, 09R/27L"]]:
		var b := Rect2(r.position.x + 12, y + i * 120, 392, 112); UiKit.box(v, b, Color("c5c0af"), 6); _t(Rect2(b.position + Vector2(12, 4), Vector2(370, 28)), e[2], 20, INK, UiKit.LEFT, true); var c := b.position + Vector2(66, 70); _dot(c, 25, Color("2b3238")); var d := Vector2.from_angle(deg_to_rad(-90 + 45)); v.draw_line(c - d * 14, c + d * 22, Color.WHITE, 5.0, true)
		_t(Rect2(b.position + Vector2(104, 38), Vector2(130, 28)), "Landing beam", 18, INK); _t(Rect2(b.position + Vector2(104, 64), Vector2(130, 28)), "%s  Off  %s" % [e[0], e[1]], 18, SOFT)
		UiKit.box(v, Rect2(b.position + Vector2(246, 40), Vector2(136, 52)), Color("fdfaf2"), 6, SOFT, 2); _t(Rect2(b.position + Vector2(248, 40), Vector2(132, 52)), "Change over", 18, INK, UiKit.CENTER); i += 1
	var x := r.position.x + 418.0; var w := r.end.x - x - 12.0; UiKit.box(v, Rect2(x, y, w, 72), Color("c5c0af"), 6); UiKit.box(v, Rect2(x + 14, y + 14, 40, 44), Color("c5342b"), 5); _t(Rect2(x + 64, y, w - 68, 72), "Low visibility", 18, INK)
	UiKit.box(v, Rect2(x, y + 80, w, 72), Color("c5c0af"), 6); _dot(Vector2(x + 34, y + 116), 20, Color("2b3238")); v.draw_line(Vector2(x + 28, y + 122), Vector2(x + 46, y + 104), Color.WHITE, 4.0, true); _t(Rect2(x + 64, y + 80, w - 68, 38), "Line", 18, INK); _t(Rect2(x + 64, y + 110, w - 68, 34), "North, South", 18, SOFT)
	UiKit.box(v, Rect2(x, y + 160, w, 72), Color("f2c230"), 6); _dot(Vector2(x + 34, y + 196), 22, Color("b3241c")); _dot(Vector2(x + 31, y + 192), 14, Color("d63a30")); _t(Rect2(x + 64, y + 160, w - 68, 72), "Fuel stop", 18, INK, UiKit.LEFT, true)

## The radio screen of a desk (panels/talk_page.gd) with its bar of metal, and what is where
func _radio_screen(_a: String, r: Rect2) -> void:
	var g := Rect2(r.position, Vector2(390, 402)); UiKit.box(v, g, UiKit.BG, 8, Color("2b3238"), 3); UiKit.fill(v, Rect2(g.position + Vector2(3, 116), Vector2(384, 112)), UiKit.UP); var x := g.position.x + 16.0; var y := g.position.y
	UiKit.box(v, Rect2(x, y + 12, 358, 30), UiKit.WAIT_BG, 2); _t(Rect2(x + 10, y + 12, 100, 30), "N500DH", 18, UiKit.ON, UiKit.LEFT, true); _t(Rect2(x + 110, y + 12, 238, 30), "waits 0:43", 18, UiKit.WAIT, UiKit.RIGHT, true)
	_t(Rect2(x, y + 48, 200, 32), "AUR382", 27, UiKit.ON, UiKit.LEFT, true); _t(Rect2(x + 128, y + 50, 230, 32), "Airbus A330, at A1", 18, UiKit.DIM); _t(Rect2(x, y + 80, 358, 28), "\u201cHolding short of 27L, ready.\u201d", 18, UiKit.TEXT)
	_t(Rect2(x, y + 122, 358, 34), "Aurelia 382 heavy,", 25, UiKit.TEXT); _t(Rect2(x, y + 156, 80, 34), "runway", 25, UiKit.TEXT); UiKit.box(v, Rect2(x + 88, y + 157, 56, 32), UiKit.UP2, 2); _t(Rect2(x + 88, y + 157, 56, 32), "27L", 25, UiKit.ON, UiKit.CENTER, true); _t(Rect2(x + 148, y + 156, 12, 34), ",", 25, UiKit.TEXT); _t(Rect2(x, y + 190, 358, 34), "cleared for take-off.", 25, UiKit.TEXT)
	var i := 0
	for e in ["Cleared for take-off", "Line up and wait", "Cleared to land", "Go around", "Turn after take-off", "Wake turbulence", "Wind check", "Contact Ground"]:
		var q := Rect2(x + (i % 2) * 182, y + 238 + (i / 2) * 39, 176, 33); var no: bool = e in ["Cleared to land", "Go around"]
		if not no: UiKit.box(v, q, UiKit.UP2 if i == 0 else UiKit.UP, 2)
		_t(q.grow_individual(-8, 0, -4, 0), e, 17, UiKit.FAINT if no else UiKit.ON if i == 0 else UiKit.TEXT, UiKit.LEFT, i == 0); i += 1
	UiKit.box(v, Rect2(g.position.x, g.end.y + 6, 390, 60), PLATE, 6, Color("a9a492"), 2); UiKit.box(v, Rect2(x, g.end.y + 16, 300, 40), Color("f3e7c4"), 5, Color("8f8a79"), 2); _t(Rect2(x, g.end.y + 16, 300, 40), "Say it", 22, INK, UiKit.CENTER, true); _dot(Vector2(g.end.x - 36, g.end.y + 36), 18, Color("2b3238"))
	i = 0
	for e in [[27.0, "Who else waits"], [77.0, "Your plane, and what it said"], [172.0, "Your sentence. A grey box is a word you can change."], [312.0, "All orders, or the choices for the word you touched"], [438.0, "Says it. Lit only when nothing is missing."]]:
		var c := Vector2(g.end.x + 26, y + e[0]); v.draw_line(Vector2(g.end.x - 4, c.y), c, LABEL, 3.0); _dot(c, 15, LABEL); _t(Rect2(c - Vector2(15, 15), Vector2(30, 30)), str(i + 1), 19, Color.WHITE, UiKit.CENTER, true); var w := r.end.x - c.x - 26.0; var l := UiKit.wrap(e[1], w, 20)
		for k in l.size(): _t(Rect2(c.x + 24, c.y - l.size() * 13.0 + k * 26.0, w, 26), l[k], 20)
		i += 1

func _alphabet(_a: String, r: Rect2) -> void:
	_card(r); var l: Dictionary = preload("res://radio/phraseology.gd").LETTERS; var i := 0; var w := (r.size.x - 20.0) / 3.0
	for k in l: var p := r.position + Vector2(16 + (i / 9) * w, 10 + (i % 9) * 32.4); _t(Rect2(p, Vector2(30, 32)), k, 24, LABEL, UiKit.LEFT, true); _t(Rect2(p + Vector2(38, 0), Vector2(w - 46, 32)), l[k], 24); i += 1

func _steps(_a: String, r: Rect2) -> void:
	var i := 0; var u: Startup = Startup.it; var cold: bool = u != null and u.cold
	for g in Book.GROUP:
		var ids := Startup.STEPS.filter(func(s): return s[1] == g or s[1] == "open" and g == "checks"); var done := ids.filter(func(s): return cold and u.done(s[0])).size(); var w := (r.size.x - 12.0) * 0.5; var q := Rect2(r.position + Vector2((i / 4) * (w + 12), (i % 4) * 79.0), Vector2(w, 70)); var ok: bool = done == ids.size()
		var hot: bool = v.hit(q, v.open.bind("s_" + g)); UiKit.box(v, q, Color("dcecdc") if ok else Color.WHITE if hot else Color("fdfaf2"), 8, Color("2e7d5b") if ok else Color("6a4c93"), 2); _dot(q.position + Vector2(30, 35), 18, Color("2e7d5b") if ok else Color("6a4c93"))
		_t(Rect2(q.position + Vector2(12, 17), Vector2(36, 36)), str(i + 1), 22, Color.WHITE, UiKit.CENTER, true); _t(Rect2(q.position + Vector2(60, 6), Vector2(w - 70, 32)), Book.GROUP[g], 24, INK, UiKit.LEFT, true); _t(Rect2(q.position + Vector2(60, 36), Vector2(w - 70, 28)), "%d of %d done" % [done, ids.size()] if cold else "%d step%s" % [ids.size(), "" if ids.size() == 1 else "s"], 20, SOFT); i += 1
