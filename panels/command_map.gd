extends "res://panels/command_area.gd"
## Small airport map for taxi routes. Touch the taxiways in the order they should be used; the route follows the finger.

signal picked(name: String)
var ac: Aircraft; var cmd: Dictionary = {}
var via: Array = []
var _o := Vector2.ZERO; var _s := 0.1; var _box := Rect2()
var _land: Control

func _ready() -> void:
	super._ready()
	_land = Control.new(); _land.mouse_filter = Control.MOUSE_FILTER_IGNORE; _land.show_behind_parent = true; _land.draw.connect(_draw_land); add_child(_land)

func show_route(a: Aircraft, c: Dictionary, names: Array) -> void:
	ac = a; cmd = c; via = names; _land.size = size; _fit(); queue_redraw()

func _fit() -> void:
	var bb := Rect2(ac.pos.x, ac.pos.z, 0, 0); var goal: Dictionary = Airport.nodes.get(SurfaceRoute.goal_of(cmd), {})
	if not goal.is_empty(): bb = bb.expand(Vector2(goal.p.x, goal.p.z))
	for n in cmd.get("route", []): var p: Vector3 = Airport.nodes[n].p; bb = bb.expand(Vector2(p.x, p.z))
	bb = bb.expand(Vector2(bb.get_center().x, -140.0)).grow(170.0)
	if _box.size.x > 0.0 and _box.encloses(bb.grow(-120.0)) and bb.get_area() > _box.get_area() * 0.45: return # keep still while taxiways are tried out
	_box = bb; _s = minf(size.x / bb.size.x, size.y / bb.size.y); _o = size * 0.5 - bb.get_center() * _s; _land.queue_redraw()

func m(p: Vector3) -> Vector2: return Vector2(p.x, p.z) * _s + _o

func _at_taxiway(px: Vector2) -> String:
	var q := (px - _o) / _s; var n: String = SurfaceRoute.taxiway_at(Vector3(q.x, 0, q.y), 26.0 / _s).name
	return n if SurfaceRoute.names().has(n) else ""

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var n := _at_taxiway(e.position)
		if n != hot: hot = n; queue_redraw(); _land.queue_redraw()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var n := _at_taxiway(e.position)
		if n != "": brain.touches += 1; UiKit.click(); picked.emit(n)
	accept_event()

func _draw_land() -> void:
	if ac == null: return
	UiKit.box(_land, Rect2(Vector2.ZERO, size), Color("0a141c"), 8, UiKit.LINE, 1)
	var t: Dictionary = Airport.TERMINAL; var a := m(Vector3(t.x0, 0, t.z0)); var b := m(Vector3(t.x1, 0, t.z1)); _land.draw_rect(Rect2(a, b - a), Color("14222d"))
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]; var p0 := m(Vector3(q.x0, 0, q.z)); var p1 := m(Vector3(q.x1, 0, q.z)); var w := maxf(12.0, 45.0 * _s)
		_land.draw_line(p0, p1, Color("33434e"), w); _land.draw_dashed_line(p0, p1, Color("8fa3ae", 0.5), 1.5, 14.0)
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a > e.b or e.kind == "runway": continue
		var on: bool = e.name != "" and e.name == hot
		_land.draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), Color("5d8096") if on else (Color("2b3f4e") if e.name != "" else Color("1c2a35")), maxf(5.0, 23.0 * _s) if e.name != "" else 2.0)
	for k in Airport.PAIRS: # the names last, or the taxiways run through them
		var q: Dictionary = Airport.PAIRS[k]
		for e in [[m(Vector3(q.x0, 0, q.z)), k.get_slice("/", 0), 1.0], [m(Vector3(q.x1, 0, q.z)), k.get_slice("/", 1), -1.0]]:
			var c: Vector2 = Vector2(clampf(e[0].x + e[2] * 34.0, 34.0, size.x - 34.0), e[0].y)
			UiKit.box(_land, Rect2(c - Vector2(26, 13), Vector2(52, 26)), Color("33434e"), 3); UiKit.label(_land, Rect2(c - Vector2(26, 13), Vector2(52, 26)), e[1], 20, Color("dbe7ee"), UiKit.CENTER, true)

func paint() -> void:
	if ac == null: return
	var r: Array = cmd.get("route", [])
	if r.size() > 1:
		var pts := PackedVector2Array()
		for p in Airport.smooth_path(Airport.node_points(r), 45.0): pts.append(m(p))
		draw_polyline(pts, Color(UiKit.ACCENT, 0.25), 13.0, true); draw_polyline(pts, UiKit.ACCENT, 4.5, true)
		for i in range(1, r.size()):
			var e: Dictionary = Airport.edges.get(r[i - 1] + ">" + r[i], {})
			if e.get("kind", "") == "cross" and Airport.nodes[r[i]].kind == "runway": draw_circle(m(Airport.nodes[r[i]].p), 8.0, UiKit.WARN, true, -1.0, true)
		var n := pts.size(); UiKit.tri(self, pts[n - 1], 11.0, rad_to_deg((pts[n - 1] - pts[maxi(0, n - 3)]).angle()) + 90.0, UiKit.ACCENT)
	# taxiway letters near the middle of what is visible
	var seen := {}
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a < e.b and e.name != "" and e.kind == "taxi": seen.get_or_add(e.name, []).append(m((Airport.nodes[e.a].p + Airport.nodes[e.b].p) * 0.5))
	var vis := Rect2(Vector2(18, 18), size - Vector2(36, 36)); var placed := [m(ac.pos)]
	for nme in seen:
		var best := Vector2.INF
		for c in seen[nme]: if vis.has_point(c) and not placed.any(func(q): return q.distance_to(c) < 34.0) and (best == Vector2.INF or c.distance_to(size * 0.5) < best.distance_to(size * 0.5)): best = c
		if best == Vector2.INF: continue
		placed.append(best); var on: bool = via.has(nme); var hov: bool = nme == hot
		UiKit.box(self, Rect2(best - Vector2(15, 15), Vector2(30, 30)), Color("f2c94c") if on else (Color("35536a") if hov else Color("182732")), 5, Color("0a141c"), 1); txt(Rect2(best - Vector2(15, 15), Vector2(30, 30)), nme, 21, Color("141005") if on else SOFT, UiKit.CENTER, true)
	var here := m(ac.pos); draw_circle(here, 15.0, Color(0, 0, 0, 0.45), true, -1.0, true); UiKit.tri(self, here, 12.0, ac.heading, UiKit.ac_color(ac))
