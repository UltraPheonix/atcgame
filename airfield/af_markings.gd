class_name AfMarkings
extends RefCounted
## All paint and wear on the pavement, to FAA AC 150/5340-1 proportions.

const L = preload("res://airfield/af_lines.gd")
const BOUNDARY_Z := -35.2            ## non-movement area boundary
const ROAD_Z0 := -34.0               ## service road behind the stands
const ROAD_Z1 := -27.2
var centre: Array = []           ## every yellow centreline that was painted (PackedVector3Array), for the tests
var ln := AfLines.new()
var lay: AfLayout

func _init(l: AfLayout, roads: Array) -> void:
	lay = l
	_wear()
	for r in Airport.RWY: _runway(r)
	_blast_pads()
	_taxi_lines()
	_holds()
	_apron_lines()
	for s in Airport.stands: _stand(Airport.stands[s])
	_roads(roads)

static func rwy_label(id: String) -> String:
	return id.trim_prefix("0")

## "9R-27L" with the threshold on the left named first, or a single runway where the taxiway meets the runway's end.
static func hold_text(node: Dictionary) -> String:
	var q: Dictionary = Airport.PAIRS[node.pair]
	var ids: PackedStringArray = String(node.pair).split("/") # west threshold / east threshold
	if node.p.x > q.x1 - 60.0: return rwy_label(ids[1])
	if node.p.x < q.x0 + 60.0: return rwy_label(ids[0])
	var south: bool = node.p.z > q.z
	return "%s-%s" % ([rwy_label(ids[0]), rwy_label(ids[1])] if south else [rwy_label(ids[1]), rwy_label(ids[0])])

## Direction from a hold node towards its runway.
static func to_runway(id: String) -> Vector3:
	var nd: Dictionary = Airport.nodes[id]
	for nb in Airport.adj[id]:
		if Airport.nodes[nb].kind == "runway": return (Airport.nodes[nb].p - nd.p).normalized()
	return Vector3(0, 0, -1)

func _wear() -> void:
	var dark := Color(0.02, 0.02, 0.02)
	for n in lay.lines:
		if n == "K": continue
		ln.stripe(_off_runway(n), 9.0, Color(dark, 0.50), Vector2.ZERO, true)
	for c in lay.curves:
		if c.stand: ln.stripe(c.pts, 7.0, Color(dark, 0.20), Vector2.ZERO, true)
		else: ln.stripe(c.pts, 8.0, Color(dark, 0.34), Vector2.ZERO, true)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for id in Airport.stands:
		var s: Dictionary = Airport.stands[id]
		var big: bool = s.size == 4
		var gear: float = s.z - (30.0 if big else (17.0 if s.size > 1 else 6.0)); var tr: float = 5.2 if big else (3.4 if s.size > 1 else 1.8)
		for sd in [-1.0, 1.0]:
			ln.stripe(PackedVector3Array([Vector3(s.x + sd * tr, 0, -62), Vector3(s.x + sd * tr, 0, gear + 5.0)]), 1.7 if big else 1.1, Color(dark, 0.22), Vector2.ZERO, true)
			for k in 3: ln.blotch(Vector3(s.x + sd * (tr + rng.randf_range(-1, 1)), 0, gear + rng.randf_range(-5, 4)), Vector2.ONE * rng.randf_range(2.5, 6.0), Color(dark, rng.randf_range(0.25, 0.5)))
			if s.size > 1: ln.blotch(Vector3(s.x + sd * (9.8 if big else 5.7), 0, gear + (8.0 if big else 4.5)), Vector2(4.0, 6.5), Color(dark, 0.45))
		ln.stripe(PackedVector3Array([Vector3(s.x, 0, -62), Vector3(s.x, 0, s.z)]), 1.6, Color(dark, 0.26), Vector2.ZERO, true)
		for k in 2: ln.blotch(Vector3(s.x + rng.randf_range(-13, 13), 0, s.z + rng.randf_range(-30, 6)), Vector2(rng.randf_range(2, 9), rng.randf_range(2, 9)), Color(0.03, 0.028, 0.02, rng.randf_range(0.2, 0.4)))

## Straight centreline of a taxiway, cut where it runs onto a runway.
func _off_runway(n: String) -> PackedVector3Array:
	var a: Vector3 = lay.lines[n][0]; var b: Vector3 = lay.lines[n][1]
	var d := (b - a).normalized()
	var len := a.distance_to(b)
	for q in Airport.PAIRS:
		var z: float = Airport.PAIRS[q].z
		if absf(d.z) < 0.01: continue
		if absf(a.z - z) < 1.0: a += d * 22.5 / absf(d.z)
		if absf(b.z - z) < 1.0: b -= d * 22.5 / absf(d.z)
	return PackedVector3Array([a, b])

func _yellow(p: PackedVector3Array, w := 0.30, border := false) -> void:
	centre.append(p)
	if border: ln.stripe(p, w + 0.30, L.BLACK)
	ln.stripe(p, w, L.YELLOW)

func _taxi_lines() -> void:
	for n in lay.lines:
		if n == "K": continue
		if Airport.CROSSINGS.has(n):
			var a: Vector3 = lay.lines[n][0]; var b: Vector3 = lay.lines[n][1]; var z: float = Airport.PAIRS["09R/27L"].z
			var lo := a if a.z < b.z else b; var hi := b if a.z < b.z else a
			_yellow(PackedVector3Array([lo, Vector3(lo.x, 0, z - 22.5)])); _yellow(PackedVector3Array([Vector3(lo.x, 0, z + 22.5), hi]))
		elif Airport.CONNECTORS.has(n):
			var x: float = Airport.CONNECTORS[n]
			_yellow(PackedVector3Array([Vector3(x, 0, Airport.PARALLELS["A"][0]), Vector3(x, 0, AfLayout.CONCRETE_N)]))
			_yellow(PackedVector3Array([Vector3(x, 0, AfLayout.CONCRETE_N), Vector3(x, 0, Airport.PARALLELS["K"][0])]), 0.30, true)
		else: _yellow(_off_runway(n))
	for c in lay.curves:
		if Airport.CROSSINGS.values().has(Airport.nodes[c.node].p.x) and c.rwy: continue
		if not c.stand: _yellow(c.pts, 0.30, c.apron)
	for e in lay.edges:
		var s: float = -e.side
		for o in [0.12, 0.44]: ln.stripe(AfLayout.offset(e.pts, s * o), 0.16, L.YELLOW)

func _holds() -> void:
	for id in Airport.nodes:
		var nd: Dictionary = Airport.nodes[id]
		if nd.kind != "hold": continue
		var d := to_runway(id); var r := AfLayout.right(d); var hw := AfLayout.HW
		ln.line(nd.p - r * (hw + 0.2), nd.p + r * (hw + 0.2), 2.5, Color(L.BLACK, 0.85))
		for i in 4: # solid, solid, dashed, dashed towards the runway
			var c: Vector3 = nd.p + d * (-0.9 + 0.6 * i)
			ln.line(c - r * hw, c + r * hw, 0.30, L.YELLOW, Vector2(1.8, 0.9) if i > 1 else Vector2.ZERO)
		# enhanced centreline over the last 45 m
		var from: Vector3 = nd.p - d * 46.0; var to: Vector3 = nd.p - d * 1.4
		for s in [-1.0, 1.0]: ln.line(from + r * s * 0.45, to + r * s * 0.45, 0.16, L.YELLOW, Vector2(3.6, 2.7))
		# surface painted holding position signs
		var t := hold_text(nd); var cap := 2.0
		var w := AfLines.text_width(t, cap) + 1.1
		for s in ([-1.0, 1.0] if t.length() < 7 else [-1.0]):
			var c: Vector3 = nd.p - d * 3.9 + r * s * (1.2 + maxf(w, 4.0) * 0.5)
			ln.bar(c, r, maxf(w, 4.0), 3.0, L.RED)
			ln.text(t, c - d * cap * 0.5, d, cap, L.WHITE)

func _runway(id: String) -> void:
	var rw: Dictionary = Airport.RWY[id]
	var d := Units.dir(rw.hdg).round(); var r := AfLayout.right(d); var t: Vector3 = rw.thr
	var P := func(a: float, x: float) -> Vector3: return t + d * a + r * x
	# threshold: 12 stripes for a 45 m runway
	for i in 6:
		for s in [-1.0, 1.0]: ln.bar(P.call(6.0 + 22.85, s * (2.62 + 3.5 * i)), d, 45.7, 1.75, L.WHITE)
	var num := rwy_label(id).trim_suffix("L").trim_suffix("R")
	ln.numeral(id[-1], P.call(63.9, 0.0), d, 6.1, 18.3, L.WHITE)
	var n0 := 63.9 + 18.3 + 6.1
	if num.length() == 1: ln.numeral(num, P.call(n0, 0.0), d, 6.1, 18.3, L.WHITE)
	else:
		ln.numeral(num[0], P.call(n0, -5.3), d, 6.1, 18.3, L.WHITE); ln.numeral(num[1], P.call(n0, 5.3), d, 6.1, 18.3, L.WHITE)
	# aiming point and touchdown zone
	for s in [-1.0, 1.0]:
		ln.bar(P.call(311.0 + 22.85, s * (11.0 + 4.55)), d, 45.7, 9.1, L.WHITE)
		for z in [[152.0, 3], [457.0, 2], [610.0, 2], [762.0, 1], [914.0, 1]]:
			for k in z[1]: ln.bar(P.call(z[0] + 11.45, s * (11.0 + 0.9 + k * 3.3)), d, 22.9, 1.8, L.WHITE)
	if rw.hdg > 180.0: # shared by both directions: draw once
		var a := n0 + 18.3 + 12.2; var len: float = rw.len - a * 2.0
		var n := int(round((len - 36.6) / 61.0)); var per := (len - 36.6) / n
		ln.line(P.call(a, 0.0), P.call(rw.len - a, 0.0), 0.9, L.WHITE, Vector2(per, 36.6 * per / 61.0))
		for s in [-1.0, 1.0]: ln.line(P.call(0.0, s * 22.0), P.call(rw.len, s * 22.0), 0.9, L.WHITE)
	# rubber lies over the paint too
	for s in [-1.0, 1.0]: ln.stripe(PackedVector3Array([P.call(240.0, s * 3.9), P.call(560.0, s * 3.9), P.call(900.0, s * 3.9)]), 4.5, Color(0.02, 0.02, 0.022, 0.30), Vector2.ZERO, true)
	ln.stripe(PackedVector3Array([P.call(200.0, 0.0), P.call(560.0, 0.0), P.call(1000.0, 0.0)]), 8.0, Color(0.02, 0.02, 0.022, 0.35), Vector2.ZERO, true)

func _blast_pads() -> void:
	for id in Airport.RWY:
		var rw: Dictionary = Airport.RWY[id]
		var d := Units.dir(rw.hdg).round(); var r := AfLayout.right(d)
		ln.line(rw.thr - r * 22.5 - d * 0.9, rw.thr + r * 22.5 - d * 0.9, 0.9, L.YELLOW)
		for k in 5: # chevrons point at the threshold
			var tip: Vector3 = rw.thr - d * (2.5 + k * 25.0)
			var reach := minf(22.0, AfPavement.BLAST - 2.5 - k * 25.0)
			if reach < 4.0: continue
			for s in [-1.0, 1.0]: ln.line(tip, tip - d * reach + r * s * reach, 0.9, L.YELLOW)
		for s in [-1.0, 1.0]: # deceptive-surface stripes on the paved shoulders
			var m := int(rw.len / 60.0)
			if rw.hdg < 180.0: continue
			for i in range(1, m):
				var c: Vector3 = rw.thr + d * i * 60.0 + r * s * 24.0
				if lay.on_taxiway(c, -9.0): continue
				ln.line(c, c + r * s * 5.5 + d * (5.5 if i * 60.0 < rw.len * 0.5 else -5.5), 0.9, Color(L.YELLOW, 0.9))

func _apron_lines() -> void:
	var kz: float = Airport.PARALLELS["K"][0]
	ln.stripe(PackedVector3Array([Vector3(-1350, 0, kz), Vector3(1350, 0, kz)]), 9.0, Color(0.02, 0.02, 0.02, 0.22), Vector2.ZERO, true)
	_yellow(PackedVector3Array([Vector3(-1350, 0, kz), Vector3(1350, 0, kz)]), 0.30, true)
	# apron edge, open where the connectors come in
	var xs: Array = Airport.CONNECTORS.values(); xs.sort()
	var x0 := -1374.0
	for x in xs + [1400.0]:
		var x1 := minf(x - 26.0, 1374.0)
		for o in [0.5, 0.85]: ln.line(Vector3(x0, 0, AfLayout.CONCRETE_N + o), Vector3(x1, 0, AfLayout.CONCRETE_N + o), 0.16, L.YELLOW)
		x0 = x + 26.0
	# deep aprons: boundary of the non-movement area (solid on the ramp side) and the service road
	for i in range(1, AfLayout.DEEP):
		var r: Rect2 = AfLayout.APRONS[i]
		var a := r.position.x + 0.5; var b := r.end.x - 0.5
		ln.line(Vector3(a, 0, BOUNDARY_Z - 0.15), Vector3(b, 0, BOUNDARY_Z - 0.15), 0.75, L.BLACK)
		ln.line(Vector3(a, 0, BOUNDARY_Z), Vector3(b, 0, BOUNDARY_Z), 0.15, L.YELLOW)
		ln.line(Vector3(a, 0, BOUNDARY_Z - 0.30), Vector3(b, 0, BOUNDARY_Z - 0.30), 0.15, L.YELLOW, Vector2(1.8, 0.9))
		ln.line(Vector3(a, 0, ROAD_Z0), Vector3(b, 0, ROAD_Z0), 0.15, L.WHITE); ln.line(Vector3(a, 0, ROAD_Z1), Vector3(b, 0, ROAD_Z1), 0.15, L.WHITE)
		ln.line(Vector3(a, 0, (ROAD_Z0 + ROAD_Z1) * 0.5), Vector3(b, 0, (ROAD_Z0 + ROAD_Z1) * 0.5), 0.12, L.WHITE, Vector2(6.0, 3.0))
	# head-of-stand road the ramp vehicles use, and their parks at either end of the terminal
	for q in [[-1300.0, -1022.0], [-985.0, 1076.0]]:
		for o in [-2.6, 2.6]: ln.line(Vector3(q[0], 0, AfLayout.HEAD_ROAD_Z + o), Vector3(q[1], 0, AfLayout.HEAD_ROAD_Z + o), 0.15, L.WHITE)
		ln.line(Vector3(q[0], 0, AfLayout.HEAD_ROAD_Z), Vector3(q[1], 0, AfLayout.HEAD_ROAD_Z), 0.12, L.WHITE, Vector2(4.5, 2.5))
	ln.outline(Rect2(-704, -4, 42, 50), 0.15, L.WHITE); ln.outline(Rect2(677, -10, 54, 50), 0.15, L.WHITE)
	# equipment park in front of the tower
	for r in [Rect2(-44, 18, 22, 16), Rect2(-44, 37.5, 18, 8), Rect2(13, 18, 27, 13), Rect2(13, 35.5, 18, 7)]: ln.outline(r, 0.15, L.WHITE)
	ln.text("EQUIPMENT ONLY", Vector3(-33, 0, 35.0), Vector3(0, 0, -1), 1.1, L.WHITE); ln.text("EQUIPMENT ONLY", Vector3(26.5, 0, 32.2), Vector3(0, 0, -1), 1.1, L.WHITE)
	var ends := [[-1374.0, -1338.0], [-1022.0, -985.0], [1082.0, 1200.0], [1352.0, 1374.0]]
	for e in ends:
		for o in [0.5, 0.85]: ln.line(Vector3(e[0], 0, -35.5 - o), Vector3(e[1], 0, -35.5 - o), 0.16, L.YELLOW)

func _stand(s: Dictionary) -> void:
	var south := Vector3(0, 0, 1); var x: float = s.x; var z: float = s.z
	var half: float = [0.0, 10.5, 17.2, 20.2, 35.0][s.size]
	if s.kind == "cargo": half = 36.0
	for c in lay.curves:
		if c.stand and c.node == "K_" + s.node: _yellow(c.pts, 0.20, true)
	_yellow(PackedVector3Array([Vector3(x, 0, Airport.PARALLELS["K"][0]), Vector3(x, 0, z - 2.0)]), 0.20, true)
	# number box on the lead-in, read by the pilot turning in
	var cap := 2.6 if s.size > 1 else 1.7
	for q in ([z - 74.0, z - 11.0] if s.size > 2 else [z - (36.0 if s.size > 1 else 22.0)]):
		if q < ROAD_Z1 + 1.5: q = ROAD_Z1 + 2.6
		var w := AfLines.text_width(s.id, cap) + 1.0
		if s.size > 2 and q > 0.0: continue
		ln.bar(Vector3(x, 0, q), Vector3(1, 0, 0), w, cap + 1.0, L.BLACK); ln.text(s.id, Vector3(x, 0, q - cap * 0.5), south, cap, L.YELLOW)
	# nose wheel stop bars by type
	var stops := {}
	for t in AircraftTypes.T:
		var ty: Dictionary = AircraftTypes.T[t]
		if ty.size <= s.size and ty.size >= s.size - 1 and (s.kind == "cargo") == (t in ["B748", "B763", "B77W"]): stops[snappedf(z - ty.nose + ty.nose_gear, 0.8)] = t
	for q in stops:
		ln.bar(Vector3(x, 0, q), Vector3(1, 0, 0), 2.9, 0.36, L.BLACK); ln.bar(Vector3(x, 0, q), Vector3(1, 0, 0), 2.6, 0.20, L.YELLOW)
		ln.text(stops[q].substr(1) if stops[q].length() == 4 and not stops[q] in ["B748", "CRJ9"] else stops[q], Vector3(x - 2.6, 0, q - 0.22), south, 0.45, L.YELLOW)
	if s.kind == "ga": 
		for sd in [-1.0, 1.0]: ln.line(Vector3(x + sd * 13.6, 0, z - 24.0), Vector3(x + sd * 13.6, 0, z + 2.0), 0.15, L.WHITE)
		return
	# equipment restraint line (red with a white edge) round the parked aircraft
	var tail: float = ROAD_Z1 + 1.2 if s.size > 3 else z - 46.0
	if s.kind == "remote": tail = ROAD_Z1 + 1.2
	for sd in [-1.0, 1.0]:
		var p := PackedVector3Array([Vector3(x + sd * half * 0.62, 0, tail), Vector3(x + sd * half, 0, tail + 13.0), Vector3(x + sd * half, 0, z - 14.0 - half * 0.25), Vector3(x + sd * 6.0, 0, z + 1.6), Vector3(x, 0, z + 1.6)])
		ln.stripe(p, 0.20, L.RED)
		ln.stripe(AfLayout.offset(p, 0.20 * sd), 0.14, L.WHITE)
	if s.kind == "gate":
		# keep-clear hatching under the jet bridge (east side of the nose), staging box on the west
		var h := Rect2(x + 8.6, z - 6.2, 7.6, 9.2)
		ln.outline(h, 0.15, L.RED)
		for i in 7:
			var a0 := i * 2.2
			var q0 := Vector2(h.position.x + maxf(0.0, a0 - h.size.y), h.position.y + minf(a0, h.size.y)); var q1 := Vector2(h.position.x + minf(a0, h.size.x), h.position.y + maxf(0.0, a0 - h.size.x))
			if q0.distance_to(q1) > 0.5: ln.line(Vector3(q0.x, 0, q0.y), Vector3(q1.x, 0, q1.y), 0.22, L.RED)
		ln.outline(Rect2(x - 18.4, z - 6.4, 10.4, 9.2), 0.12, L.WHITE)
		ln.line(Vector3(x - 14.6, 0, z - 6.4), Vector3(x - 14.6, 0, z + 2.8), 0.12, L.WHITE)

func _roads(roads: Array) -> void:
	for r in roads:
		var hw: float = r.w * 0.5
		match r.get("mark", ""):
			"two": # two-way: double yellow would be too much detail; one dashed centre line and edges
				ln.stripe(r.pts, 0.13, L.YELLOW, Vector2(12.0, 3.0))
				for s in [-1.0, 1.0]: ln.stripe(AfLayout.offset(r.pts, s * (hw - 0.35)), 0.12, L.WHITE)
			"one": # one-way: lanes split by dashed white, yellow on the left
				ln.stripe(AfLayout.offset(r.pts, -(hw - 0.4)), 0.12, L.YELLOW); ln.stripe(AfLayout.offset(r.pts, hw - 0.4), 0.12, L.WHITE)
				var lanes: int = maxi(1, int(round(r.w / 3.7)))
				for i in range(1, lanes): ln.stripe(AfLayout.offset(r.pts, -hw + r.w * i / lanes), 0.12, L.WHITE, Vector2(12.0, 3.0))
			"plain":
				for s in [-1.0, 1.0]: ln.stripe(AfLayout.offset(r.pts, s * (hw - 0.3)), 0.12, L.WHITE)
