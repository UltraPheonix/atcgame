class_name KitField
extends RefCounted
## The map of the airfield in the look of the kit, from the real geometry in Airport. It may be stretched north to south so that it fills a screen.
##
##   var field := KitField.new()
##   field.fit(Rect2(0, 50, 1180, 690))            the whole field in this rect
##   field.look(centre, metres_wide)               or a close-up of one place
##   field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]})
##   UiKit.plane(self, field.m(ac.pos), field.turn(ac.heading), UiKit.ac_color(ac), field.len_px(ac.type), ac.type)
##
## m(world) -> pixel, back(pixel) -> world; s = pixels per metre east to west, sz = north to south.

const Style := UiKit.Style
const X0 := -2050.0
const X1 := 2050.0
const Z0 := -985.0
const Z1 := 205.0
const STRETCH := 1.9

var rect := Rect2(0, 0, 1000, 600)
var s := 0.24
var sz := 0.46
var mid := Vector2(0, -390)          ## the place in the middle of the rect, x and z in metres
var veil := Rect2()                  ## something lies over the map here (the title of a small window, the card of a plane): no letters under it
var k := 1.0                         ## scale of text and lines, 1 on the desks
var ways_named := false              ## also the short taxiways to the gates have their letter on the whole field (Ground)
var big := false                     ## the map glass of a desk (panels/work_field.gd): wide pavement, no yellow lines, no gates, and beside a runway in use what is on it (opt.ends)

func fit(r: Rect2, stretch := STRETCH) -> KitField:
	rect = r; s = r.size.x / (X1 - X0); sz = minf(s * stretch, r.size.y / (Z1 - Z0)); mid = Vector2((X0 + X1) * 0.5, (Z0 + Z1) * 0.5); return self

## A close-up: `centre` in the middle and `wide` metres from the left edge to the right one. Not stretched unless asked for.
func look(r: Rect2, centre: Vector2, wide: float, stretch := 1.0) -> KitField:
	rect = r; s = r.size.x / wide; sz = s * stretch; mid = centre; return self

func m(p: Vector3) -> Vector2: return rect.get_center() + Vector2((p.x - mid.x) * s, (p.z - mid.y) * sz)
func at(x: float, z: float) -> Vector2: return rect.get_center() + Vector2((x - mid.x) * s, (z - mid.y) * sz)
func back(p: Vector2) -> Vector3: var d := p - rect.get_center(); return Vector3(d.x / s + mid.x, 0.0, d.y / sz + mid.y)
## A compass heading as an angle on this map (they differ when the map is stretched).
func turn(heading: float) -> float:
	var a := deg_to_rad(heading); return rad_to_deg(atan2(sin(a) * s, cos(a) * sz))
## Length of a plane in pixels: true to scale in a close-up, large enough to see on the whole field.
func len_px(type: String, base := 30.0) -> float: var t: Dictionary = AircraftTypes.get_type(type); return maxf(float(t.len) * s, base * UiKit.PLANE_PX[clampi(int(t.size), 0, 4)] * k)
func close() -> bool: return s > 0.55
func pave() -> float: return maxf(30.0 * s, (Style.MAP_WAY_BIG if big else 12.5) * k)                     ## width of a taxiway in pixels
func strip_h() -> float: return maxf(58.0 * sz, (Style.MAP_RWY_BIG if big else 23.0) * k)                 ## width of a runway in pixels
func see(a: Vector2, b: Vector2, g := 30.0) -> bool: return rect.grow(g).intersects(Rect2(a, Vector2.ZERO).expand(b).grow(1.0))

## opt: busy {pair: true} tints a runway sand; closed {pair: true} red and crossed; use: runway ends in use (their numbers are white);
## letters (true), stands (true), numbers of stands (true), terminal (true). big: ends {pair: [name, state, colour, east end?]}
func draw(ci: CanvasItem, opt := {}) -> void:
	var w := pave(); var lw := Style.MAP_LINE * k; var lines := []
	var slab := func(x0: float, x1: float, z0: float, z1: float, grow: float, col: Color): var a := at(x0, z0); ci.draw_rect(Rect2(a, at(x1, z1) - a).grow(grow), col)
	for id in Airport.edges:
		var e: Dictionary = Airport.edges[id]
		if e.a > e.b or e.kind in ["runway", "stand"]: continue
		var a := m(Airport.nodes[e.a].p); var b := m(Airport.nodes[e.b].p)
		if see(a, b, w) and absf(Airport.nodes[e.a].p.z - Airport.nodes[e.b].p.z) + absf(Airport.nodes[e.a].p.x - Airport.nodes[e.b].p.x) > 0.5: lines.append([a, b])
	var aprons := [[-1400.0, 1400.0, -92.0, 56.0], [-1345.0, -1010.0, 40.0, 96.0]]
	# all edges first, then all the grey, so that joints have no seams
	for q in aprons: slab.call(q[0], q[1], q[2], q[3], lw, UiKit.M_EDGE)
	var ways := {}      # every crossing once, and none where the way just goes straight on
	for l in lines: var d: Vector2 = (l[1] - l[0]).normalized(); ways.get_or_add(l[0], []).append(d); ways.get_or_add(l[1], []).append(-d)
	var joints := ways.keys().filter(func(q): return ways[q].size() != 2 or ways[q][0].dot(ways[q][1]) > -0.9995)
	for l in lines: ci.draw_line(l[0], l[1], UiKit.M_EDGE, w + lw * 2.0)
	for q in joints: ci.draw_circle(q, w * 0.5 + lw, UiKit.M_EDGE, true, -1.0, true)
	for q in aprons: slab.call(q[0], q[1], q[2], q[3], 0.0, UiKit.M_PAVE)
	for l in lines: ci.draw_line(l[0], l[1], UiKit.M_PAVE, w)
	for q in joints: ci.draw_circle(q, w * 0.5, UiKit.M_PAVE, true, -1.0, true)
	if not big or close(): for l in lines: ci.draw_line(l[0], l[1], UiKit.M_LINE, Style.MAP_CENTRE * k, true)
	# buildings
	if opt.get("terminal", true):
		var t: Dictionary = Airport.TERMINAL; var pts := PackedVector2Array([at(t.x0, t.z0 + 8), at(t.x1, t.z0 + 8), at(t.x1, t.z1), at(230, t.z1), at(230, t.z1 + 30), at(-230, t.z1 + 30), at(-230, t.z1), at(t.x0, t.z1)])
		ci.draw_colored_polygon(pts, UiKit.M_BUILD); pts.append(pts[0]); ci.draw_polyline(pts, UiKit.M_BUILD_EDGE, lw, true)
		if close():
			for b in [[-1330.0, -1030.0, 104.0, 150.0], [770.0, 1060.0, 70.0, 104.0], [1225.0, 1335.0, 26.0, 60.0]]: slab.call(b[0], b[1], b[2], b[3], lw, UiKit.M_BUILD_EDGE); slab.call(b[0], b[1], b[2], b[3], 0.0, UiKit.M_BUILD)
	if opt.get("stands", true) and (not big or close()):
		for id in Airport.stands:
			var st: Dictionary = Airport.stands[id]; ci.draw_line(at(st.x, st.z + 8.0), at(st.x, st.z - 34.0), UiKit.M_STAND, maxf(1.2 * k, 0.4 * s), true)
			if opt.get("numbers", true) and (close() or int(id) % 4 == 0) and rect.grow(-14).has_point(at(st.x, st.z + 46.0)) and not veil.has_point(at(st.x, st.z + 46.0)): UiKit.label(ci, Rect2(at(st.x, st.z + 46.0) - Vector2(20, 11) * k, Vector2(40, 22) * k), str(id), int(Style.S_MAP_GATE * k), UiKit.M_RING_NO, UiKit.CENTER)
	for pair in Airport.PAIRS: runway(ci, pair, opt)
	# stop bars: where a plane must wait before a runway
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind == "hold": var p := m(n.p); if rect.has_point(p): stop_bar(ci, str(id), Style.M_HOLD if big else UiKit.BAD)
	if opt.get("letters", true):
		for n in letters(): letter(ci, n[1], n[0])

## The red bar across the pavement at a holding point, square to its taxiway.
func stop_bar(ci: CanvasItem, id: String, col: Color, thick := 2.0) -> void:
	var p := m(Airport.nodes[id].p); var d := Vector2.DOWN
	for o in Airport.adj.get(id, []): var v: Vector2 = m(Airport.nodes[o].p) - p; if v.length() > 1.0: d = v.normalized(); break
	var n := d.orthogonal() * (pave() * 0.5 + 1.0 * k); ci.draw_line(p - n, p + n, Color(col, 0.9), maxf(thick * k, 1.2 * s), true)

func runway(ci: CanvasItem, pair: String, opt := {}) -> void:
	var q: Dictionary = Airport.PAIRS[pair]; var h := strip_h(); var a := at(q.x0 - 60.0, q.z); var b := at(q.x1 + 60.0, q.z)
	var shut: bool = opt.get("closed", {}).get(pair, false); var busy: bool = opt.get("busy", {}).get(pair, false); var bad: bool = opt.get("bad", {}).get(pair, false)
	var r := Rect2(a - Vector2(0, h * 0.5), Vector2(b.x - a.x, h)); ci.draw_rect(r, UiKit.BAD_BG if bad or shut else UiKit.M_RWY_BUSY if busy else UiKit.M_RWY); ci.draw_rect(r, UiKit.BAD if bad or shut else UiKit.ARR if busy else UiKit.M_RWY_EDGE, false, (2.2 if busy or bad else 1.5) * k)
	var x: float = q.x0 + 190.0; var on := maxf(30.0, 16.0 * k / s); var off := maxf(20.0, 12.0 * k / s)
	while x < q.x1 - 190.0: ci.draw_line(at(x, q.z), at(minf(x + on, q.x1 - 190.0), q.z), UiKit.M_MARK, maxf(1.5 * k, 0.9 * s)); x += on + off
	var bars := 5 if close() else 3 # threshold bars, like piano keys
	for i in range(-bars, bars + 1):
		if i == 0: continue
		for x0 in [q.x0 + 8.0, q.x1 - 8.0 - (45.0 if close() else 60.0)]: ci.draw_rect(Rect2(at(x0, q.z).x, a.y + i * h / (bars * 2.0 + 2.0) - maxf(0.8 * k, 1.2 * s) * 0.5, (45.0 if close() else 60.0) * s, maxf(1.6 * k, 2.0 * s)), UiKit.M_THR)
	if shut: # a runway that is closed wears white crosses in the world, red ones here
		for u in [0.12, 0.31, 0.5, 0.69, 0.88]: UiKit.cross(ci, a.lerp(b, u), h * 0.36, UiKit.BAD, 3.0 * k)
	if big: var w: Array = opt.get("ends", {}).get(pair, []); if not w.is_empty(): Style.runway_end(ci, Vector2(b.x + 18.0, a.y) if w[3] else Vector2(a.x - 18.0, a.y), w[0], w[1], w[2], not w[3])
	if big: return
	var ends := pair.split("/"); var use: Array = opt.get("use", [])
	for i in 2:
		var lit: bool = ends[i] in use; var fs := int((Style.S_MAP_USE if lit else Style.S_MAP_END) * k); var tw := UiKit.width(ends[i], fs, lit); var p := (a - Vector2(tw + 12 * k, 0)) if i == 0 else (b + Vector2(12 * k, 0))
		if rect.grow(4).has_point(p) and rect.grow(4).has_point(p + Vector2(tw, 0)): UiKit.text(ci, p + Vector2(0, fs * 0.36), ends[i], fs, UiKit.ON if lit else UiKit.FAINT, lit)

## The rectangles that labels should leave free: runways a little, letters more. For KitLabels.solve().
func solid() -> Array:
	var out := []
	for pair in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[pair]; var a := at(q.x0 - 60.0, q.z); var b := at(q.x1 + 60.0, q.z); out.append([Rect2(a, b - a).grow_individual(0, strip_h() * 0.5, 0, strip_h() * 0.5), 20.0]); out.append([Rect2(b.x, b.y - 16, 70, 32), 60.0]); out.append([Rect2(a.x - 70, a.y - 16, 70, 32), 60.0])
	for n in letters(): out.append([Rect2(n[1], Vector2.ZERO).grow(11.0 * k), 70.0])
	if big and not close(): return out
	for id in Airport.stands: # the numbers of the gates
		var st: Dictionary = Airport.stands[id]; var p := at(st.x, st.z + 46.0)
		if (close() or int(id) % 4 == 0) and rect.grow(-14).has_point(p): out.append([Rect2(p, Vector2.ZERO).grow_individual(12.0 * k, 9.0 * k, 12.0 * k, 9.0 * k), 24.0])
	return out

## The line ahead on a runway: from a plane that lands or takes off to the end of the pavement.
func ahead(ci: CanvasItem, pair: String, from_x: float, east: bool, col: Color) -> void:
	var q: Dictionary = Airport.PAIRS[pair]; UiKit.dash(ci, PackedVector2Array([at(from_x, q.z), at((q.x1 - 80.0) if east else (q.x0 + 80.0), q.z)]), col, 1.8 * k, 3.0 * k, 9.0 * k)

## The names of the taxiways and where they stand: [["C", Vector2], ...]. Few on the whole field, all of them from near.
func letters() -> Array:
	var of := hash([s, sz, mid, rect, k, ways_named, veil, planes]); if of != _of: _of = of; _letters = _find_letters()      # the map, the labels and the drawing ask for the same ones
	return _letters
var _letters := []
var _of := 0
func _find_letters() -> Array:
	var out := []
	for p in Airport.PARALLELS:
		if p == "K" and not close(): continue
		var q: Array = Airport.PARALLELS[p]
		for x in {"A": [-950.0, 420.0], "B": [-950.0, 620.0], "C": [-560.0, 760.0]}.get(p, []) if not close() else [-1350.0, -960.0, -530.0, -170.0, 170.0, 530.0, 960.0, 1350.0]:
			if x > q[1] and x < q[2]: out.append([p, at(x + (40.0 if p == "C" else 0.0), q[0])])
	if close():
		for c in Airport.CROSSINGS: out.append([c, at(Airport.CROSSINGS[c], -545.0)])
		for c in Airport.CONNECTORS: out.append([c, at(Airport.CONNECTORS[c], -182.0)])
		for e in Airport.EXITS: var d: Dictionary = Airport.EXITS[e]; out.append([e, m(Airport.nodes["H_" + e].p).lerp(m(Airport.nodes[d.par + "_" + e].p), 0.5)])
	else:
		for c in Airport.CROSSINGS: out.append([c, at(Airport.CROSSINGS[c], -500.0)])
		if ways_named: for c in Airport.CONNECTORS: out.append([c, at(Airport.CONNECTORS[c], -182.0)])
	for n in out: n[1] = _free(n[1], n[0] in Airport.PARALLELS)
	return out.filter(func(n): return rect.grow(-12).has_point(n[1]) and not (veil.has_area() and veil.grow(12.0 * k).has_point(n[1])))

## Planes on the map, [[where, radius], ...]: a letter under one of them moves along its taxiway, or beside it.
var planes := []
func _free(c: Vector2, along: bool) -> Vector2:
	for d: Vector2 in (ALONG if along else BESIDE):
		var q := c + d * k; var free := true
		for p: Array in planes: if q.distance_to(p[0]) <= p[1] + 11.0 * k: free = false; break
		if free: return q
	return c
const ALONG: Array[Vector2] = [Vector2.ZERO, Vector2(34, 0), Vector2(-34, 0), Vector2(68, 0), Vector2(-68, 0)]
const BESIDE: Array[Vector2] = [Vector2.ZERO, Vector2(0, 26), Vector2(0, -26), Vector2(26, 0), Vector2(-26, 0)]

func letter(ci: CanvasItem, c: Vector2, n: String, col := UiKit.M_NAME) -> void:
	if big: ci.draw_string_outline(UiKit.font(true), c + Vector2(-UiKit.width(n, Style.S_MAP_WAY_BIG, true) * 0.5, 7.5), n, UiKit.LEFT, -1, Style.S_MAP_WAY_BIG, 9, UiKit.M_PAVE); UiKit.text(ci, c + Vector2(-UiKit.width(n, Style.S_MAP_WAY_BIG, true) * 0.5, 7.5), n, Style.S_MAP_WAY_BIG, col, true); return
	var fs := int(Style.S_MAP_WAY * k); var w := UiKit.width(n, fs, true) + 6 * k; var r := Rect2(c - Vector2(w * 0.5, 10 * k), Vector2(w, 20 * k)); ci.draw_rect(r, UiKit.BG); UiKit.label(ci, r, n, fs, col, UiKit.CENTER, true)

## One plane, true to its type. on = the white ring of the plane you work with.
func plane(ci: CanvasItem, ac: Aircraft, col: Color, base := 30.0, on := false) -> void:
	var c := m(ac.pos); var l := len_px(ac.type, base); UiKit.plane(ci, c, turn(ac.heading), col, l, ac.type)
	if on: Style.ring(ci, c, l * 0.5, k)

## A vehicle: an open violet square.
func car(ci: CanvasItem, p: Vector3, col := UiKit.CAR) -> void:
	var c := m(p); ci.draw_rect(Rect2(c - Vector2(6, 6) * k, Vector2(12, 12) * k), col, false, 2.0 * k)

## The way along taxiway nodes or world points as a dashed line.
func way(ci: CanvasItem, route: Array, col := UiKit.ON, walk := 0.0) -> void:
	var pts := PackedVector2Array()
	for n in route: if n is Vector3 or Airport.nodes.has(n): pts.append(m(n if n is Vector3 else Airport.nodes[n].p))
	if pts.size() > 1: UiKit.dash(ci, pts, col, Style.MAP_WAY * k, 7.0 * k, 6.0 * k, walk)
