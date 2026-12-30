class_name KitField
extends RefCounted
## The map of the airfield in the look of the kit, from the real geometry in Airport. It may be stretched north to south so that it fills a screen.
##
##   var field := KitField.new()
##   field.fit(Rect2(0, 78, 1180, 760))            the whole field in this rect
##   field.look(centre, metres_wide)               or a close-up of one place
##   field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]})
##   UiKit.plane(self, field.m(ac.pos), field.turn(ac.heading), UiKit.ac_color(ac), field.len_px(ac.type), ac.type)
##
## m(world) -> pixel, back(pixel) -> world; s = pixels per metre east to west, sz = north to south.

const X0 := -2080.0
const X1 := 2080.0
const Z0 := -1010.0
const Z1 := 230.0
const STRETCH := 1.95

var rect := Rect2(0, 0, 1000, 600)
var s := 0.24
var sz := 0.46
var mid := Vector2(0, -390)          ## the place in the middle of the rect, x and z in metres
var k := 1.0                         ## scale of text and lines, 1 on the desks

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
func len_px(type: String, base := 40.0) -> float: return maxf(float(AircraftTypes.get_type(type).len) * s, UiKit.plane_px(type, base) * k)
func close() -> bool: return s > 0.55
func pave() -> float: return maxf(Airport.TAXI_WIDTH * s, minf(56.0 * s, 16.0 * k))       ## width of a taxiway in pixels
func strip_h() -> float: return maxf(45.0 * sz, minf(108.0 * s, 31.0 * k))                 ## width of a runway in pixels

## opt: busy {pair: true} tints a runway sand; closed {pair: true} red and crossed; use: runway ends in use (their numbers are white);
## letters (true), stands (true), terminal (true)
func draw(ci: CanvasItem, opt := {}) -> void:
	var r := func(x0: float, x1: float, z0: float, z1: float, col: Color, rad := 0.0): var a := at(x0, z0); UiKit.box(ci, Rect2(a, at(x1, z1) - a), col, int(rad))
	# aprons
	r.call(-1390.0, 1390.0, -104.0, -38.0, UiKit.M_APRON, 26.0 * sz); r.call(-1370.0, 1370.0, -14.0, 58.0, UiKit.M_APRON); r.call(-1345.0, -1010.0, 40.0, 96.0, UiKit.M_APRON)
	# taxiways: thick lines with round joints
	var w := pave()
	for id in Airport.edges:
		var e: Dictionary = Airport.edges[id]
		if e.a > e.b or e.kind in ["runway", "stand"]: continue
		var a := m(Airport.nodes[e.a].p); var b := m(Airport.nodes[e.b].p)
		if not rect.grow(w).intersects(Rect2(a, Vector2.ZERO).expand(b).grow(1.0)): continue
		ci.draw_line(a, b, UiKit.M_PAVE, w); ci.draw_circle(a, w * 0.5, UiKit.M_PAVE, true, -1.0, true); ci.draw_circle(b, w * 0.5, UiKit.M_PAVE, true, -1.0, true)
	if close(): # yellow centre lines are only seen from near
		for id in Airport.edges:
			var e: Dictionary = Airport.edges[id]
			if e.a < e.b and e.kind != "runway": ci.draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), UiKit.LINE2, maxf(1.0, 0.5 * s), true)
	# buildings
	if opt.get("terminal", true):
		var t: Dictionary = Airport.TERMINAL; r.call(t.x0, t.x1, t.z0 + 6.0, t.z1, UiKit.M_BUILD, 3.0); r.call(-230.0, 230.0, t.z1 - 4.0, t.z1 + 34.0, UiKit.M_BUILD, 3.0)
		if close():
			for b in [[-1330.0, -1030.0, 104.0, 150.0], [770.0, 1060.0, 70.0, 104.0], [1225.0, 1335.0, 26.0, 60.0]]: r.call(b[0], b[1], b[2], b[3], UiKit.M_BUILD, 3.0)
	if opt.get("stands", true):
		for id in Airport.stands: var st: Dictionary = Airport.stands[id]; ci.draw_line(at(st.x, st.z + 6.0), at(st.x, st.z - 44.0), UiKit.LINE2, maxf(1.5, 0.4 * s), true)
	for pair in Airport.PAIRS: runway(ci, pair, opt)
	if opt.get("letters", true):
		for n in letters(): letter(ci, n[1], n[0])

func runway(ci: CanvasItem, pair: String, opt := {}) -> void:
	var q: Dictionary = Airport.PAIRS[pair]; var h := strip_h(); var a := at(q.x0 - 60.0, q.z); var b := at(q.x1 + 60.0, q.z)
	var shut: bool = opt.get("closed", {}).get(pair, false); var busy: bool = opt.get("busy", {}).get(pair, false)
	ci.draw_rect(Rect2(a - Vector2(0, h * 0.5), Vector2(b.x - a.x, h)), UiKit.M_RWY_BUSY if busy else UiKit.M_RWY)
	var x: float = q.x0 + 170.0; var step := 124.0 if not close() else 62.0; var c := UiKit.mix(UiKit.M_RWY, UiKit.M_MARK, 1.0 if not busy else 0.75)
	while x < q.x1 - 170.0: ci.draw_line(at(x, q.z), at(x + step * 0.54, q.z), c, maxf(2.0 * k, 0.9 * s)); x += step
	for i in 7: # threshold bars
		if i == 3: continue
		var y := a.y + (i - 3) * h * 0.135
		for x0 in [q.x0 + 20.0, q.x1 - 80.0]: ci.draw_rect(Rect2(at(x0, q.z).x, y - h * 0.035, 60.0 * s, maxf(2.0 * k, h * 0.055)), UiKit.M_THR)
	if shut: # a runway that is closed wears white crosses in the world, red ones here
		for u in [0.12, 0.31, 0.5, 0.69, 0.88]: UiKit.cross(ci, a.lerp(b, u), h * 0.36, UiKit.BAD, 4.0 * k)
	var ends := pair.split("/"); var use: Array = opt.get("use", [])
	for i in 2:
		var on: bool = ends[i] in use; var fs := int((UiKit.S_VALUE if on else UiKit.S_HEAD) * k); var tw := UiKit.width(ends[i], fs, on); var p := (a - Vector2(tw + 14 * k, 0)) if i == 0 else (b + Vector2(14 * k, 0))
		if rect.grow(4).has_point(p) and rect.grow(4).has_point(p + Vector2(tw, 0)): UiKit.text(ci, p + Vector2(0, fs * 0.36), ends[i], fs, UiKit.TEXT if on else UiKit.FAINT, on)

## The line ahead on a runway: from a plane that lands or takes off to the end of the pavement.
func ahead(ci: CanvasItem, pair: String, from_x: float, east: bool, col: Color) -> void:
	var q: Dictionary = Airport.PAIRS[pair]; ci.draw_line(at(from_x, q.z), at((q.x1 - 80.0) if east else (q.x0 + 80.0), q.z), Color(col, 0.55), 5.0 * k)

## The names of the taxiways and where they stand: [["C", Vector2], ...]. Few on the whole field, all of them from near.
func letters() -> Array:
	var out := []
	for p in Airport.PARALLELS:
		if p == "K" and not close(): continue
		var q: Array = Airport.PARALLELS[p]
		for x in [-880.0, 180.0, 960.0] if not close() else [-1350.0, -960.0, -530.0, -170.0, 170.0, 530.0, 960.0, 1350.0]:
			if x > q[1] and x < q[2]: out.append([p, at(x + (40.0 if p == "C" else 0.0), q[0])])
	if close():
		for c in Airport.CROSSINGS: out.append([c, at(Airport.CROSSINGS[c], -545.0)])
		for c in Airport.CONNECTORS: out.append([c, at(Airport.CONNECTORS[c], -182.0)])
		for e in Airport.EXITS: var d: Dictionary = Airport.EXITS[e]; out.append([e, m(Airport.nodes["H_" + e].p).lerp(m(Airport.nodes[d.par + "_" + e].p), 0.5)])
	else:
		for c in Airport.CROSSINGS: out.append([c, at(Airport.CROSSINGS[c], -650.0)])
	return out.filter(func(n): return rect.grow(-12).has_point(n[1]))

func letter(ci: CanvasItem, c: Vector2, n: String, col := UiKit.M_NAME) -> void:
	var fs := int(22 * k); var w := UiKit.width(n, fs) + 10 * k; UiKit.box(ci, Rect2(c - Vector2(w * 0.5, 13 * k), Vector2(w, 26 * k)), Color(UiKit.BG, 0.8), int(6 * k)); UiKit.label(ci, Rect2(c - Vector2(w * 0.5, 13 * k), Vector2(w, 26 * k)), n, fs, col, UiKit.CENTER)

## One plane, true to its type. on = the white ring of the plane you work with.
func plane(ci: CanvasItem, ac: Aircraft, col: Color, base := 40.0, on := false) -> void:
	var c := m(ac.pos); var l := len_px(ac.type, base); UiKit.plane(ci, c, turn(ac.heading), col, l, ac.type)
	if on: ci.draw_arc(c, l * 0.5 + 11 * k, 0, TAU, 48, UiKit.ON, 3.0 * k, true)

## The way along taxiway nodes or world points as round dots.
func way(ci: CanvasItem, route: Array, col := UiKit.ON, walk := 0.0) -> void:
	var pts := PackedVector2Array()
	for n in route: pts.append(m(n if n is Vector3 else Airport.nodes[n].p) if n is Vector3 or Airport.nodes.has(n) else Vector2.ZERO)
	if pts.size() > 1: UiKit.dots(ci, pts, col, k, walk)
