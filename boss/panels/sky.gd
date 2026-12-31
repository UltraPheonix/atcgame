extends BossPanel
## Sky: what comes to us from every side. Rings, the coast, rain and storms with the hour they are here, planes on their way in with their fuel, those Center keeps outside for us.

const Coast := preload("res://panels/radar_coast.gd")
var _labels := KitLabels.new(1.12)
var _keep := []                              ## what is written on the map already: no name of a plane may lie on it
var _c := Vector2.ZERO
var _ppn := 5.0

func _px(p: Vector3) -> Vector2: return _c + Vector2(p.x, p.z) / Units.M_PER_NM * _ppn
func _nm(e: float, n: float) -> Vector2: return _c + Vector2(e, -n) * _ppn
func wheel(_at: Vector2, way: int) -> bool: hand._put(hand.sky, "range", 30 if way > 0 else 60, "sky"); return true
func paint() -> void:
	var r := Rect2(0, TOP, size.x, size.y - TOP); var o: Dictionary = hand.sky; var far := float(o.range); _c = r.get_center(); _ppn = r.size.y * 0.5 / far * 0.97
	var cells: Array = Sim.weather.cells() if Sim.weather != null else []; var held := {}; var n := 0
	if Sim.traffic != null: for p: Dictionary in Sim.traffic.pending: if p.has("late") and p.get("fix", "") != "": held[p.fix] = held.get(p.fix, 0) + 1; n += 1
	if o.rain: for c: Dictionary in cells: _cell(c, r)
	_keep.append([Rect2(0, size.y - 52, 470, 52), 90.0]); var lines := Coast.LINES
	for l: Array in lines:
		var pts := PackedVector2Array(); for k in range(0, l.size(), 2): var p := _nm(l[k], l[k + 1]); if r.grow(30).has_point(p): pts.append(p) 
		if pts.size() > 1: draw_polyline(pts, UiKit.M_WATER, 1.6, true)
	for q in ([10, 20, 30] if far <= 30.0 else [20, 40, 60]):
		if q * _ppn < r.size.y * 0.5 - 14.0: _keep.append([Rect2(_c.x - 22, _c.y - q * _ppn - 14, 44, 28), 90.0])
		draw_arc(_c, q * _ppn, 0, TAU, 96, UiKit.M_RING.lightened(0.10), 1.5, true); if q * _ppn < r.size.y * 0.5 - 14.0: put(_c.x - 20, _c.y - q * _ppn - 12, 40, 24, str(q), 20, UiKit.M_RING_NO, false, UiKit.CENTER)
	for p: String in Airport.PAIRS: var z: float = Airport.PAIRS[p].z; draw_line(_px(Vector3(-3200, 0, z)), _px(Vector3(3200, 0, z)), UiKit.M_THR, 2.5, true)
	# the planes
	_labels.begin()
	for a: Aircraft in Sim.aircraft:
		if a.on_ground or a.phase == PH.CRASHED: continue
		var p := _px(a.pos); if not r.grow(-6).has_point(p): continue
		var col := UiKit.BAD if a.emergency != "" else UiKit.ac_color(a); var arr: bool = a.is_arrival and a.phase != PH.CLIMB
		var low: bool = arr and a.fuel_min > 0.0 and a.fuel_min < 30.0; var v := Vector2(sin(deg_to_rad(a.heading)), -cos(deg_to_rad(a.heading))); draw_line(p, p + v * 20.0, col, 2.0, true); draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), col)
		var t := ("%d min fuel" % int(a.fuel_min) if a.fuel_min > 0.0 else "") if o.fuel and arr else "%s ft" % UiKit.thousands(int(round(a.pos.y / 0.3048 / 100.0)) * 100); _labels.add(a.id, p, a.callsign, t, "arr" if arr else "dep", {"r": 10.0, "to": p + v * 20.0, "col2": UiKit.BAD if a.emergency != "" else UiKit.TEXT, "prio": 5 if low else 0})
	# those outside
	if o.holding: for f: String in held:
		var at: Vector2 = Airport.FIXES[f]; var p := _nm(at.x, at.y) if at.length() < far * 0.92 else _nm(at.normalized().x * far * 0.86, at.normalized().y * far * 0.86); p = p.clamp(r.position + Vector2(74, 40), r.end - Vector2(74, 40)); var pts := PackedVector2Array(); for k in 33: var t := TAU * k / 32.0; pts.append(p + Vector2(cos(t) * 40.0 + (16.0 if cos(t) > 0 else -16.0), sin(t) * 15.0))
		UiKit.dash(self, pts, UiKit.ARR, 2.0); _keep.append([Rect2(p.x - 62, p.y - 17, 124, 34), 90.0]); put(p.x - 110, p.y - 16, 220, 32, "%d waiting" % held[f], 23, UiKit.WAIT if held[f] > 2 else UiKit.ARR, true, UiKit.CENTER)
	_labels.solve(r.grow(-6), 0.25, _keep); _keep = []; _labels.draw(self)
	var near := {}; for c: Dictionary in cells: if c.get("thunder", false) and (near.is_empty() or c.pos.length() < near.pos.length()): near = c
	var fact := "%d miles, %s" % [int(far), "clear" if cells.is_empty() else "rain about"]; var col := UiKit.DIM
	if not near.is_empty(): fact = "storm, " + _when(near); col = UiKit.WAIT
	elif n > 0: fact = "%d waiting outside" % n; col = UiKit.WAIT if n > 3 else UiKit.DIM
	var least: Array = b.clerk.least_fuel() if b != null else []; if not least.is_empty() and least[1] < 30.0: fact = "%s has %d min of fuel" % [least[0], int(least[1])]; col = UiKit.WAIT
	top("Sky", fact, col); var x := 14.0
	for q: Array in [["30 mi", "range", 30], ["60 mi", "range", 60], ["Rain", "rain", null], ["Waiting", "holding", null], ["Fuel", "fuel", null]]:
		var w := UiKit.width(q[0], 21) + 26.0; var on: bool = o[q[1]] == q[2] if q[2] != null else o[q[1]]; button(Rect2(x, size.y - 46, w, 38), q[0], func() -> void: hand._put(o, q[1], q[2] if q[2] != null else not o[q[1]], "sky"), {"on": on, "sz": 21}); x += w + (6.0 if q[0] != "60 mi" else 18.0)
## When its edge is over the field: "here 18:20", or that it passes
func _when(c: Dictionary) -> String:
	var v: Vector3 = c.vel; var p: Vector3 = c.pos; var rad: float = c.radius_nm * Units.M_PER_NM; var kt := v.length() / Units.MS_PER_KT
	if p.length() < rad: return "over us now"
	var t := -p.dot(v) / maxf(1.0, v.length_squared()); if t < 0.0: return "moving away"
	var miss := (p + v * t).length(); if miss > rad * 1.6: return "passes %s of us" % ("north" if (p + v * t).z < 0.0 else "south")
	var enter := t - sqrt(maxf(0.0, rad * rad - miss * miss)) / maxf(1.0, v.length()); return "here %s" % UiKit.clock(Sim.hour + enter / 3600.0) if enter < 14000.0 and kt > 1.0 else "stands still"
func _cell(c: Dictionary, r: Rect2) -> void:
	var p := _px(c.pos); var rad: float = c.radius_nm * _ppn; if not r.grow(rad).has_point(p): return
	var s: float = c.strength; var th: bool = c.get("thunder", false)
	for q: Array in [[1.25, UiKit.DEP, 0.13], [0.85, UiKit.DEP, 0.16]] + ([[0.55, UiKit.ARR, 0.34], [0.28, UiKit.WAIT, 0.42]] if th or s > 0.7 else []):
		var pts := PackedVector2Array()
		for i in 40: var t := TAU * i / 40.0; pts.append(p + Vector2(cos(t), sin(t)) * rad * q[0] * (1.0 + 0.10 * sin(t * 3.0 + c.radius_nm) + 0.06 * sin(t * 5.0 + 2.0)))
		for w: PackedVector2Array in Geometry2D.intersect_polygons(pts, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])): if w.size() > 2: draw_colored_polygon(w, UiKit.fade(q[1], q[2]))
	if th and r.grow(-30).has_point(p): _keep.append([Rect2(clampf(p.x - 80, r.position.x + 6, r.end.x - 176), clampf(p.y - 28, r.position.y, r.end.y - 56), 170, 58), 90.0]); put(clampf(p.x - 70, r.position.x + 6, r.end.x - 150), clampf(p.y - 26, r.position.y, r.end.y - 56), 140, 26, "Storm", 23, UiKit.ON, true, UiKit.CENTER); put(clampf(p.x - 90, r.position.x + 6, r.end.x - 186), clampf(p.y, r.position.y + 26, r.end.y - 28), 180, 26, _when(c), 21, UiKit.ARR, false, UiKit.CENTER)
