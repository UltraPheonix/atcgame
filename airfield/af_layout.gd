class_name AfLayout
extends RefCounted
## Airfield geometry derived from Airport: taxiway centrelines, the arcs aircraft follow through every junction,
## and the outline of the union of all taxiways (for edge lines and edge lights).

const HW := 11.5                     ## taxiway half width
const SHOULDER := 7.5
const CONCRETE_N := -104.0           ## north edge of the apron band
## Concrete areas: Rect2(x, z, w, h)
const APRONS := [
	Rect2(-1375, -104, 2750, 68.5), Rect2(-652, -36, 1316, 106), Rect2(752, -36, 330, 98),
	Rect2(1200, -36, 152, 78), Rect2(-1338, -36, 316, 118), Rect2(-985, -36, 317, 112),
	Rect2(-668, -36, 16, 98), Rect2(664, -36, 88, 98),
]
const DEEP := 6                      ## the first entries (after the band along K) hold stands; the last two are vehicle parks
const CORNER_R := 38.0               ## radii flown by sim/ground.gd: ordinary corners, and off the runway at a high-speed exit
const HS_R := 320.0
const HEAD_ROAD_Z := 56.0            ## service road between the aircraft noses and the terminal

var lines := {}                      ## taxiway name -> [Vector3, Vector3] straight centreline
var curves: Array = []               ## {pts, node, rwy: bool, apron: bool}
var edges: Array = []                ## {pts, side} outline of the taxiway union off runways and aprons; pavement lies on the left when side = 1
var _segs: Array = []                ## [a, b, hw]
var _grid := {}
const CELL := 50.0

func _init() -> void:
	_find_lines()
	_find_curves()
	_index()
	_find_edges()

func _find_lines() -> void:
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.name == "" or e.kind == "stand": continue
		for id in [e.a, e.b]:
			var p: Vector3 = Airport.nodes[id].p
			if not lines.has(e.name): lines[e.name] = [p, p]
			var l: Array = lines[e.name]
			if p.x + p.z * 0.001 < l[0].x + l[0].z * 0.001: l[0] = p
			if p.x + p.z * 0.001 > l[1].x + l[1].z * 0.001: l[1] = p
	# a high-speed exit starts where its long lead-off arc has straightened out
	for n in Airport.EXITS:
		var e: Dictionary = Airport.EXITS[n]
		if e.hs == 0: continue
		var z: float = Airport.PAIRS[e.pair].z; var i := 0 if absf(lines[n][0].z - z) < 1.0 else 1
		lines[n][i] += (lines[n][1 - i] - lines[n][i]).normalized() * HS_R * tan(deg_to_rad(15.0))

static func on_apron(p: Vector3, m := 0.0) -> bool:
	for r in APRONS:
		if r.grow(m).has_point(Vector2(p.x, p.z)): return true
	return false

static func on_runway(p: Vector3, m := 0.0) -> bool:
	return Airport.pair_of(p, m) != ""

func _find_curves() -> void:
	for n in Airport.nodes:
		var nd: Dictionary = Airport.nodes[n]
		var nb: Array = Airport.adj[n]
		for i in nb.size():
			for j in range(i + 1, nb.size()):
				var a: Vector3 = Airport.nodes[nb[i]].p; var b: Vector3 = Airport.nodes[nb[j]].p
				var t := absf(Units.turn(Units.bearing(a, nd.p), Units.bearing(nd.p, b)))
				if t < 4.0 or t > 125.0: continue
				var arc := _arc(nb[i], n, nb[j])
				curves.append({"pts": arc, "node": n, "rwy": nd.kind == "runway", "apron": on_apron(nd.p), "stand": Airport.nodes[nb[i]].kind == "stand" or Airport.nodes[nb[j]].kind == "stand"})

	_lead_ins()

## Stands close to a connector: no room for two full corners, so the aircraft swings straight from one into the other. Those get their own lead-in line.
func _lead_ins() -> void:
	for c in Airport.CONNECTORS:
		var k0 := Vector3(Airport.CONNECTORS[c], 0, -70.0)
		for id in Airport.stands:
			var k1 := Vector3(Airport.stands[id].x, 0, -70.0); var hop := k0.distance_to(k1)
			if hop < 24.0 or hop > 2.0 * CORNER_R + 1.5: continue
			var r := hop * 0.49; var d := (k1 - k0) / hop; var pts := PackedVector3Array()
			for i in 13: # north to K, then K to south: quarter circles of radius r
				var a := PI * 0.5 * i / 12.0; pts.append(k0 + d * r * (1.0 - cos(a)) + Vector3(0, 0, -r * (1.0 - sin(a))))
			for i in 13:
				var a := PI * 0.5 * i / 12.0; pts.append(k1 - d * r * (1.0 - sin(a)) + Vector3(0, 0, r * (1.0 - cos(a))))
			curves.append({"pts": pts, "node": "K_S" + id, "rwy": false, "apron": true, "stand": true})

## The arc an aircraft rolls through at node n between neighbours a and b (same construction as sim/ground.gd).
func _arc(ia: String, n: String, ib: String) -> PackedVector3Array:
	var a: Vector3 = Airport.nodes[ia].p; var b: Vector3 = Airport.nodes[n].p; var c: Vector3 = Airport.nodes[ib].p
	var u := (a - b).normalized(); var w := (c - b).normalized(); var ang := acos(clampf(u.dot(w), -1.0, 1.0))
	var hs: bool = Airport.nodes[n].kind == "runway" and (Airport.edges[n + ">" + ia].hs != 0 or Airport.edges[n + ">" + ib].hs != 0)
	var r := HS_R if hs else CORNER_R
	var tl := r / tan(ang * 0.5)
	for q in [ia, ib]: # the short connectors between A, B and K leave no room for two full corners
		if Airport.CONNECTORS.has(Airport.edges[n + ">" + q].name): tl = minf(tl, 0.49 * 75.0)
	r = tl * tan(ang * 0.5)
	var p0 := b + u * tl; var p1 := b + w * tl; var ctr := b + (u + w).normalized() * (r / sin(ang * 0.5))
	var k := maxi(4, int(ceil((PI - ang) * r / 3.0))); var out := PackedVector3Array()
	for i in k + 1: out.append(ctr + (p0 - ctr).slerp(p1 - ctr, float(i) / k))
	return out

func _index() -> void:
	for n in lines:
		if n == "K": continue
		_add_seg(lines[n][0], lines[n][1], HW)
	for c in curves:
		if c.apron: continue
		for i in c.pts.size() - 1: _add_seg(c.pts[i], c.pts[i + 1], HW)

func _add_seg(a: Vector3, b: Vector3, hw: float) -> void:
	var id := _segs.size(); _segs.append([Vector2(a.x, a.z), Vector2(b.x, b.z), hw])
	var n := maxi(1, int(ceil(a.distance_to(b) / 20.0)))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		for ox in [-20.0, 20.0]:
			for oz in [-20.0, 20.0]:
				var k := Vector2i(floori((p.x + ox) / CELL), floori((p.z + oz) / CELL))
				if not _grid.has(k): _grid[k] = {}
				_grid[k][id] = true

## True when p lies on taxiway pavement (shrunk by m metres).
func on_taxiway(p: Vector3, m := 0.0) -> bool:
	var q := Vector2(p.x, p.z)
	var k := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if not _grid.has(k): return false
	for id in _grid[k]:
		var s: Array = _segs[id]
		var ab: Vector2 = s[1] - s[0]
		var t := clampf((q - s[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if q.distance_squared_to(s[0] + ab * t) < (s[2] - m) * (s[2] - m): return true
	return false

func _free(p: Vector3) -> bool:
	return not on_taxiway(p, 0.06) and not on_runway(p, 8.0) and not on_apron(p, 0.5)

func _find_edges() -> void:
	for n in lines:
		if n == "K": continue
		var a: Vector3 = lines[n][0]; var b: Vector3 = lines[n][1]
		var m := int(ceil(a.distance_to(b) / 2.0)); var pts := PackedVector3Array()
		for i in m + 1: pts.append(a.lerp(b, float(i) / m))
		_edge_runs(pts)
	for c in curves:
		if not c.apron: _edge_runs(resample(c.pts, 2.0))

func _edge_runs(pts: PackedVector3Array) -> void:
	for side in [-1.0, 1.0]:
		var off := offset(pts, HW * side)
		var run := PackedVector3Array()
		var prev_free := false
		for i in off.size():
			var f := _free(off[i])
			if f:
				if not prev_free and i > 0: run.append(_bisect(off[i - 1], off[i]))
				run.append(off[i])
			elif prev_free:
				run.append(_bisect(off[i], off[i - 1]))
				_keep(run, side); run = PackedVector3Array()
			prev_free = f
		_keep(run, side)

func _bisect(blocked: Vector3, free: Vector3) -> Vector3:
	for i in 6:
		var m := (blocked + free) * 0.5
		if _free(m): free = m
		else: blocked = m
	return free

func _keep(run: PackedVector3Array, side: float) -> void:
	if run.size() < 2 or length(run) < 1.5: return
	edges.append({"pts": simplify(run), "side": side})

static func length(p: PackedVector3Array) -> float:
	var l := 0.0
	for i in p.size() - 1: l += p[i].distance_to(p[i + 1])
	return l

## Drop points that lie on a straight run.
static func simplify(p: PackedVector3Array, tol := 0.004) -> PackedVector3Array:
	if p.size() < 3: return p
	var out := PackedVector3Array([p[0]])
	for i in range(1, p.size() - 1):
		var u := (p[i] - out[-1]).normalized(); var v := (p[i + 1] - p[i]).normalized()
		if absf(u.cross(v).y) > tol: out.append(p[i])
	out.append(p[-1])
	return out

static func resample(p: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array([p[0]])
	for i in p.size() - 1:
		var m := maxi(1, int(ceil(p[i].distance_to(p[i + 1]) / step)))
		for k in range(1, m + 1): out.append(p[i].lerp(p[i + 1], float(k) / m))
	return out

## Points every `step` metres along p (evenly spread, both ends included). Returns [[pos, dir], ...].
static func along(p: PackedVector3Array, step: float, start := 0.0, stop_short := 0.0) -> Array:
	var out := []
	var total := length(p) - stop_short
	var n := maxi(1, int(round((total - start) / step))); var st := (total - start) / n
	var want := start; var acc := 0.0; var i := 0
	for k in n + 1:
		while i < p.size() - 2 and acc + p[i].distance_to(p[i + 1]) < want: acc += p[i].distance_to(p[i + 1]); i += 1
		var d := (p[i + 1] - p[i]).normalized()
		out.append([p[i] + d * (want - acc), d]); want += st
	return out

## Right-hand side is positive (seen from above, looking along the path).
static func offset(p: PackedVector3Array, d: float) -> PackedVector3Array:
	var out := PackedVector3Array(); out.resize(p.size())
	for i in p.size(): out[i] = p[i] + lateral(p, i) * d
	return out

static func right(d: Vector3) -> Vector3:
	return Vector3(-d.z, 0, d.x)

static func lateral(p: PackedVector3Array, i: int) -> Vector3:
	var u := (p[i] - p[i - 1]).normalized() if i > 0 else Vector3.ZERO
	var v := (p[i + 1] - p[i]).normalized() if i < p.size() - 1 else Vector3.ZERO
	var t := (u + v).normalized()
	var c := maxf(0.5, t.dot(u if i > 0 else v))
	return right(t) / c
