extends RefCounted
## Draws the airport plan (still parts) and aircraft outlines for the surface display. Works for any view that offers m(Vector3), s and size.

const Tags := preload("res://panels/radar_tags.gd")
const C_GROUND := Color("0a151b")
const C_APRON := Color("111f28")
const C_TAXI := Color("243743")
const C_RWY := Color("3a4954")
const C_BUILD := Color("0c1a24")
const C_BUILD_EDGE := Color("2e4a5d")
const C_LETTER := Color("c7b26a")
const C_HOLD := Color("d9a441")

static func still(ci: CanvasItem, v: Object) -> void:
	var s: float = v.s
	ci.draw_rect(Rect2(Vector2.ZERO, v.size), C_GROUND)
	# apron slabs
	for r in [[-1390, 1390, -86, 78], [-1345, -1010, 40, 96], [1205, 1350, -60, 30]]: _slab(ci, v, r[0], r[1], r[2], r[3], C_APRON)
	# buildings
	var t: Dictionary = Airport.TERMINAL
	_building(ci, v, t.x0, t.x1, t.z0, t.z1)
	for b in [[-1330, -1030, 104, 150], [770, 1060, 70, 104], [1225, 1335, 26, 60]]: _building(ci, v, b[0], b[1], b[2], b[3])
	var tw: Vector2 = v.m(Airport.TOWER_POS); ci.draw_circle(tw, maxf(3.5, 8.0 * s), Color("5f8aa3"), true, -1.0, true)
	# pavement: taxiways as thick lines with round joints
	var w := maxf(3.0, Airport.TAXI_WIDTH * s)
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a > e.b or e.kind == "runway": continue
		var a: Vector2 = v.m(Airport.nodes[e.a].p); var b: Vector2 = v.m(Airport.nodes[e.b].p)
		if e.kind == "stand": ci.draw_line(a, b, Color(C_TAXI, 0.85), maxf(1.2, 3.0 * s))
		else: ci.draw_line(a, b, C_TAXI, w); ci.draw_circle(a, w * 0.5, C_TAXI); ci.draw_circle(b, w * 0.5, C_TAXI)
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]; _slab(ci, v, q.x0 - 60.0, q.x1 + 60.0, q.z - 22.5, q.z + 22.5, C_RWY)
	# taxi centrelines and stand marks when there is room
	if s > 0.8:
		for k in Airport.edges:
			var e: Dictionary = Airport.edges[k]
			if e.a < e.b and e.kind != "runway": ci.draw_line(v.m(Airport.nodes[e.a].p), v.m(Airport.nodes[e.b].p), Color("6e6235"), maxf(1.0, 0.5 * s), true)
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]; var x: float = q.x0 + 160.0
		while x < q.x1 - 170.0: ci.draw_line(v.m(Vector3(x, 0, q.z)), v.m(Vector3(x + 32.0, 0, q.z)), Color("8b9aa5", 0.75), maxf(1.0, 0.9 * s)); x += 62.0
		if s > 0.8:
			for sx in [q.x0 + 8.0, q.x1 - 38.0]:
				for i in 8: var z: float = q.z - 18.5 + i * 5.2; ci.draw_line(v.m(Vector3(sx, 0, z)), v.m(Vector3(sx + 30.0, 0, z)), Color("8b9aa5", 0.7), 1.8 * s)

static func _slab(ci: CanvasItem, v: Object, x0: float, x1: float, z0: float, z1: float, col: Color) -> void:
	var a: Vector2 = v.m(Vector3(x0, 0, z0)); ci.draw_rect(Rect2(a, v.m(Vector3(x1, 0, z1)) - a), col)

static func _building(ci: CanvasItem, v: Object, x0: float, x1: float, z0: float, z1: float) -> void:
	var a: Vector2 = v.m(Vector3(x0, 0, z0)); var r := Rect2(a, v.m(Vector3(x1, 0, z1)) - a); ci.draw_rect(r, C_BUILD); ci.draw_rect(r, C_BUILD_EDGE, false, 1.5)

## The words on the plan, for radar_tags.gd: runway entries and connecting taxiways first (there is only one of each), then the letters along
## the parallels, then the stands. Each knows where else it may stand when a plane or its data tag lies on it: beside its taxiway, or further along.
static func names(v: Object, opt := {}) -> Array:
	if v.size.x < 40.0 or v.size.y < 40.0: return [] # a window that has not been given its place yet
	var s: float = v.s; var box := Rect2(Vector2(14, 12), v.size - Vector2(28, 24)); var out := []; var look := {"fs": 20, "col": C_LETTER, "bold": true, "back": Color(0.05, 0.075, 0.09, 0.78)}
	var put := func(n: String, at: Array, w: float, how: Dictionary) -> void:
		at = at.filter(func(p): return box.has_point(p))
		if not at.is_empty(): Tags.word(out, n, at, w, how)
	var side: float = opt.get("side", maxf(34.0, 23.0 * s + 12.0))
	for e in Airport.EXITS:
		var d: Dictionary = Airport.EXITS[e]; var h: Vector2 = v.m(Airport.nodes["H_" + e].p); var t: Vector2 = v.m(Airport.nodes[d.par + "_" + e].p); var c := h.lerp(t, 0.42 if d.par == "A" else 0.5)
		if box.has_point(c): put.call(e, [c, c.lerp(t, 0.35), c + Vector2(side, 0), c - Vector2(side, 0), h.lerp(t, -0.5)], 7.0, look)
	for c in Airport.CROSSINGS:
		_along(put, v, box, c, Vector3(Airport.CROSSINGS[c], 0, -545.0), side, look)
		if s > 0.8: _along(put, v, box, c, Vector3(Airport.CROSSINGS[c], 0, -272.0), side, look)
	for c in Airport.CONNECTORS:
		_along(put, v, box, c, Vector3(Airport.CONNECTORS[c], 0, -182.0), side, look)
		if s > 0.8: _along(put, v, box, c, Vector3(Airport.CONNECTORS[c], 0, -107.0), side, look)
	var step := 520.0 if s < 0.8 else 260.0
	for p in Airport.PARALLELS:
		var q: Array = Airport.PARALLELS[p]; var x: float = q[1] + 175.0 + (90.0 if p == "B" else 0.0)
		while x < q[2] - 60.0:
			var c: Vector2 = v.m(Vector3(x, 0, q[0])); x += step
			if box.has_point(c): put.call(p, [c, c + Vector2(34, 0), c - Vector2(34, 0), c + Vector2(68, 0), c - Vector2(68, 0)], 3.0, look)
	if not opt.get("stands", false): return out
	if s > 0.92:
		for id in Airport.stands:
			var st: Dictionary = Airport.stands[id]; put.call(id, [v.m(Vector3(st.x, 0, st.z + (16.0 if s < 1.6 else 10.0)))], 4.0, {"fs": 20, "col": Color("86a7ba"), "back": Color.TRANSPARENT})
	else:
		for g in [["1-6", -474.0], ["7-13", -36.0], ["14-21", 444.0], ["31-38", 916.0], ["41-44", 1278.0], ["51-54", -1178.0]]:
			var p: Vector2 = v.m(Vector3(g[1], 0, 178.0)); put.call(g[0], [p, p + Vector2(60, 0), p - Vector2(60, 0)], 5.0, {"fs": 20, "col": Color("6f8c9d"), "back": Color.TRANSPARENT})
	return out

## The name of a taxiway that runs north and south.
static func _along(put: Callable, v: Object, box: Rect2, n: String, at: Vector3, side: float, look: Dictionary) -> void:
	var c: Vector2 = v.m(at)
	var at2 := [c, c + Vector2(side, 0), c - Vector2(side, 0), c + Vector2(side, 14), c + Vector2(-side, 14)]
	if at.z > -500.0: at2 += [c + Vector2(0, 32), c - Vector2(0, 32)] # between the runways that would hide a holding bar
	if box.has_point(c): put.call(n, at2, 7.0, look)

## Holding bars across every hold node: amber, red while the runway behind them is taken.
static func hold_bars(ci: CanvasItem, v: Object, hot: Dictionary) -> void:
	var s: float = v.s; var l := maxf(7.0, 17.0 * s); var blink := UiKit.blink(1.2)
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind != "hold": continue
		var p: Vector2 = v.m(n.p)
		if not Rect2(Vector2.ZERO, v.size).grow(20).has_point(p): continue
		var d := Vector2.UP
		for nb in Airport.adj[id]:
			if Airport.nodes[nb].kind == "runway": var q: Vector3 = Airport.nodes[nb].p - n.p; d = Vector2(q.x, q.z).normalized()
		var k := Vector2(-d.y, d.x) * l; var red: bool = hot.get(n.pair, false)
		var c := UiKit.ALERT if red else C_HOLD
		ci.draw_line(p - k, p + k, Color(c, 1.0 if not red or blink else 0.55), maxf(2.5, 2.2 * s))
		if s > 0.8: ci.draw_line(p - k - d * 3.4 * s, p + k - d * 3.4 * s, Color(c, 0.6), maxf(1.2, 0.9 * s))

static var _shapes := {}
## Outline in metres, nose towards -y, origin at the main gear.
static func shape(type: String) -> PackedVector2Array:
	if _shapes.has(type): return _shapes[type]
	var t := AircraftTypes.get_type(type); var f: float = t.fus_d * 0.5; var n: float = t.nose; var l: float = t.len; var tl: float = l - n; var h: float = t.span * 0.5
	var sweep: float = l * (0.17 if t.eng != "prop" and t.eng != "piston" else 0.01); var root: float = l * (0.2 if sweep > 1.0 else 0.11); var tip: float = root * (0.32 if sweep > 1.0 else 0.7); var w0: float = -l * (0.16 if sweep > 1.0 else 0.07); var th := h * (0.36 if sweep > 1.0 else 0.32)
	var r := [Vector2(0, -n), Vector2(f * 0.62, -n + f * 0.8), Vector2(f, -n + f * 2.6), Vector2(f, w0), Vector2(h, w0 + sweep * (h / (l * 0.45))), Vector2(h, w0 + sweep * (h / (l * 0.45)) + tip), Vector2(f, w0 + root),
		Vector2(f, tl - l * 0.2), Vector2(f * 0.75, tl - l * 0.125), Vector2(th, tl - l * 0.055), Vector2(th, tl - l * 0.012), Vector2(f * 0.3, tl - l * 0.035), Vector2(0, tl)]
	var o := PackedVector2Array(r)
	for i in range(r.size() - 2, 0, -1): o.append(Vector2(-r[i].x, r[i].y))
	_shapes[type] = o
	return o

static func aircraft(ci: CanvasItem, v: Object, ac: Aircraft, col: Color, outline := Color.TRANSPARENT) -> void:
	var p: Vector2 = v.m(ac.pos); var k := maxf(v.s, 20.0 / float(ac.perf().len))
	var tr := Transform2D(deg_to_rad(ac.heading), Vector2(k, k), 0.0, p); var pts := tr * shape(ac.type)
	ci.draw_colored_polygon(pts, col)
	if outline.a > 0.0: pts.append(pts[0]); ci.draw_polyline(pts, outline, 1.6, true)
