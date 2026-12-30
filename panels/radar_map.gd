extends Control
## The still part of the radar picture: coast, airspace, rings, compass, runway centrelines, fixes, routes, minimum altitudes.
## Redraws only when the view or an option changes. All map coordinates are nautical miles east/north of the tower.

const Coast := preload("res://panels/radar_coast.gd")
const Tags := preload("res://panels/radar_tags.gd")
const C_COAST := Color("2f6172")
const C_LINE := Color("33484c")
const C_TEXT := Color("6f8b8c")

var u := 1.0
var opt := {"fixes": true, "routes": true, "mva": false, "coast": true, "rings": true}
var bright := 0.8
var ppn := 20.0            ## pixels per nm
var ctr := Vector2.ZERO    ## nm at the middle of the scope
var mid := Vector2.ZERO    ## pixel position of the middle of the scope
var range_nm := 30.0
var words := []            ## everything written on the map, see radar_tags.gd: it gives way to the data blocks
var _names := Control.new()
var _blocked := []
var _mva := []             ## [[a, b]] boundary segments
var _mva_lbl := []         ## [[pos, text]]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE; clip_contents = true
	_names.mouse_filter = Control.MOUSE_FILTER_IGNORE; _names.draw.connect(func(): Tags.write(_names, words)); add_child(_names)

## The words that lie under these rects step aside.
func give_way(blocked: Array) -> void:
	_blocked = blocked
	if Tags.settle(words, blocked): _names.queue_redraw()

func px(nm: Vector2) -> Vector2: return mid + Vector2(nm.x - ctr.x, ctr.y - nm.y) * ppn

## Text with a dark backing, so that it can be read on rain and on lines. at: centres, best first; w: how much a data block should avoid it.
func _t(at: Array, s: String, col: Color, w: float, sz := 20) -> void:
	var f := int(sz * u); var room := Rect2(Vector2.ZERO, size).grow_individual(-UiKit.width(s, f, false, true) * 0.5 - 3.0, -f * 0.5, -UiKit.width(s, f, false, true) * 0.5 - 3.0, -f * 0.5)
	Tags.word(words, s, at.filter(func(p): return room.has_point(p)), w, {"fs": f, "col": col, "mono": true, "back": Color(0.015, 0.035, 0.04, 0.72)})

func _draw() -> void:
	var b := bright; words = []
	if opt.coast:
		var col := Color(C_COAST, b)
		for line: Array in Coast.LINES:
			var pts := PackedVector2Array()
			for k in range(0, line.size(), 2): pts.append(px(Vector2(line[k], line[k + 1])))
			draw_polyline(pts, col, 1.6 * u, true)
	if opt.rings:
		var step := _ring_step(); var o := px(Vector2.ZERO); var far := maxf(range_nm * 2.0 + ctr.length(), 10.0); var r := step
		while r <= minf(far, 60.0):
			draw_arc(o, r * ppn, 0, TAU, 128, Color(C_LINE, b * 0.75), 1.0 * u, true)
			r += step
	draw_arc(px(Vector2.ZERO), Airport.AIRSPACE_NM * ppn, 0, TAU, 180, Color("3f6a5a", b * 0.8), 1.4 * u, true)
	if opt.mva: _draw_mva(b)
	if opt.routes: _draw_routes(b)
	if opt.fixes: _draw_fixes(b)
	_draw_compass(b); _draw_runways(b)
	if opt.rings: # how far out each ring is, north of the field or else south of it
		var step := _ring_step(); var o := px(Vector2.ZERO); var r := step
		while r <= 60.0: _t([o + Vector2(16 * u, -r * ppn - 12 * u), o + Vector2(16 * u, r * ppn - 12 * u)], str(int(r)), Color(C_TEXT, b * 0.85), 4.0); r += step
	Tags.settle(words, _blocked); _names.size = size; _names.queue_redraw()

func _ring_step() -> float: return 1.0 if range_nm <= 6.0 else (2.0 if range_nm <= 12.0 else (5.0 if range_nm <= 32.0 else 10.0))

## 5 degree ticks round the edge of the scope, labelled every 30.
func _draw_compass(b: float) -> void:
	var o := px(Vector2.ZERO); var box := Rect2(Vector2.ZERO, size)
	for i in range(0, 360, 5):
		var d := Vector2(0, -1).rotated(deg_to_rad(i)); var t := _exit(o, d, box)
		if t <= 0.0: continue
		var e := o + d * t; var l := (15.0 if i % 30 == 0 else (10.0 if i % 10 == 0 else 6.0)) * u
		draw_line(e, e - d * l, Color(C_TEXT, b * 0.8), 1.2 * u, true)
		if i % 30 == 0: _t([e - d * (30.0 * u)], "%03d" % (360 if i == 0 else i), Color(C_TEXT, b), 6.0)

static func _exit(o: Vector2, d: Vector2, r: Rect2) -> float:
	if not r.has_point(o): return -1.0
	var t := INF
	if d.x > 1e-4: t = minf(t, (r.end.x - o.x) / d.x)
	elif d.x < -1e-4: t = minf(t, (r.position.x - o.x) / d.x)
	if d.y > 1e-4: t = minf(t, (r.end.y - o.y) / d.y)
	elif d.y < -1e-4: t = minf(t, (r.position.y - o.y) / d.y)
	return t

## The fifteen miles in front of a runway, as drawn below: no block should lie on them.
func final_course(id: String) -> Rect2:
	var r: Dictionary = Airport.RWY[id]; var back := Units.dir(r.hdg + 180.0); var o := _nm(r.thr); return Rect2(px(o), Vector2.ZERO).expand(px(o + Vector2(back.x, -back.z) * 15.0))

func _draw_runways(b: float) -> void:
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]
		draw_line(px(_nm(Vector3(q.x0, 0, q.z))), px(_nm(Vector3(q.x1, 0, q.z))), Color("dfe9e6", minf(1.0, b * 1.15)), maxf(2.6 * u, 0.025 * ppn), true)
	for id in Airport.RWY:
		var arr: bool = Sim.rwy_config.arr.has(id)
		if not arr: continue
		var r: Dictionary = Airport.RWY[id]; var back := Units.dir(r.hdg + 180.0); var bd := Vector2(back.x, -back.z); var o := _nm(r.thr); var c := Color("86a09b", b); var n := Vector2(-bd.y, bd.x)
		for i in 15: draw_line(px(o + bd * (i + 0.12)), px(o + bd * (i + 0.88)), Color(c, c.a * 0.75), 1.3 * u, true)
		for i in range(1, 16):
			var h := (0.42 if i % 5 == 0 else 0.2) if range_nm > 14.0 else (0.22 if i % 5 == 0 else 0.1)
			var hp := maxf(h * ppn, (8.0 if i % 5 == 0 else 4.0) * u); var p := px(o + bd * i); var np := Vector2(n.x, -n.y)
			draw_line(p - np * hp, p + np * hp, c, 1.4 * u, true)
			var away := np * (hp + 20.0 * u) * (1.0 if r.pair == "09R/27L" else -1.0) * (1.0 if np.y > 0 else -1.0)
			if i % 5 == 0 and ppn > 16.0 * u: _t([p + away, p - away], str(i), Color(C_TEXT, b * 0.9), 6.0)

func _draw_routes(b: float) -> void:
	for f in Airport.ARR_FIXES:
		var a: Vector2 = Airport.FIXES[f]; var v: Vector2 = Airport.FIXES[Airport.ARR_FIXES[f].via]; var c := Color("6b5f3a", b)
		draw_line(px(a), px(v), c, 1.3 * u, true)
		var m := a.lerp(v, 0.42); _tri(px(m), (v - a), c)
	for f in Airport.DEP_FIXES:
		var e: Vector2 = Airport.FIXES[f]; var s := e.normalized() * 3.0
		draw_dashed_line(px(s), px(e), Color("3b5877", b), 1.3 * u, 9.0 * u); _tri(px(s.lerp(e, 0.6)), e, Color("3b5877", b))

func _tri(p: Vector2, d: Vector2, c: Color) -> void: UiKit.tri(self, p, 7.0 * u, rad_to_deg(atan2(d.x, d.y)), c)

func _draw_fixes(b: float) -> void:
	for f in Airport.FIXES:
		var p := px(Airport.FIXES[f]); var c := Color("93a99f", b)
		if Airport.ARR_FIXES.has(f): c = Color("b7a468", b)
		elif Airport.DEP_FIXES.has(f): c = Color("7ba0c9", b)
		var s := 6.5 * u
		draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, s * 0.8), p + Vector2(-s, s * 0.8), p + Vector2(0, -s)]), c, 1.5 * u, true)
		if range_nm < 55.0: _t([p + Vector2(0, 21 * u), p - Vector2(0, 22 * u), p + Vector2(48 * u, 0), p - Vector2(48 * u, 0)], f, c, 10.0)

func _draw_mva(b: float) -> void:
	if _mva.is_empty(): _build_mva()
	for s in _mva: draw_line(px(s[0]), px(s[1]), Color("7a6a4a", b), 1.3 * u, true)
	for l in _mva_lbl: _t([px(l[0])], l[1], Color("a08a5e", b), 6.0, 22)

static func mva_ft(p: Vector2) -> float:
	var w := Vector3(p.x * Units.M_PER_NM, 0, -p.y * Units.M_PER_NM)
	if "nav" in Sim and Sim.nav != null and Sim.nav.has_method("min_altitude"): return Sim.nav.min_altitude(w)
	if (p.x < -8.0 and p.y > 14.0) or (p.x < -17.0 and p.y > 5.0): return 5000.0
	if p.length_squared() < 144.0 or (p.y > -4.0 and p.x > -8.0): return 1500.0
	return 3000.0

## Boundaries between areas of different minimum altitude, traced from whatever rule the simulation uses.
func _build_mva() -> void:
	var n := 41; var v := {}
	for x in range(-n, n + 2):
		for y in range(-n, n + 2): v[Vector2i(x, y)] = mva_ft(Vector2(x, y) + Vector2(0.013, 0.017))
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			if Vector2(x, y).length() > 40.5: continue
			var c := [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]; var pts := []
			for k in 4:
				if v[c[k]] != v[c[(k + 1) % 4]]: pts.append(_edge_between(Vector2(c[k]), Vector2(c[(k + 1) % 4])))
			if pts.size() == 2: _mva.append(pts)
			elif pts.size() > 2:
				var m := Vector2.ZERO
				for q in pts: m += q / pts.size()
				for q in pts: _mva.append([m, q])
	for k in [Vector2(-28, 20), Vector2(-20, 32), Vector2(-26, -8), Vector2(2, -24), Vector2(24, -20), Vector2(20, 12), Vector2(-4, -7), Vector2(4, 28)]: _mva_lbl.append([k, str(int(mva_ft(k) / 100.0)).pad_zeros(3)])

static func _edge_between(a: Vector2, b: Vector2) -> Vector2:
	var o := Vector2(0.013, 0.017); var va := mva_ft(a + o)
	for i in 7:
		var m := (a + b) * 0.5
		if mva_ft(m + o) == va: a = m
		else: b = m
	return (a + b) * 0.5

static func _nm(p: Vector3) -> Vector2: return Vector2(p.x, -p.z) / Units.M_PER_NM
