extends Node
## Halden Bay International (KHDB / HDB): all layout data and the taxiway graph. The single source of truth for geometry.
## Flat airport surface at y = 0. +X east, +Z south. Sea level is y = SEA_Y.

const NAME := "Halden Bay International"
const SHORT := "Halden"
const ICAO := "KHDB"
const SEA_Y := -6.1
const RADIO_NAMES := {&"DEL": "Halden Delivery", &"GND": "Halden Ground", &"TWR": "Halden Tower", &"APP": "Halden Approach", &"CTR": "Bay Center"}
const FREQ := {&"DEL": "121.850", &"GND": "121.700", &"TWR": "118.300", &"APP": "124.350", &"CTR": "132.600", &"ATIS": "127.250"}
const POSITIONS := [&"DEL", &"GND", &"TWR", &"APP"]
const POSITION_NAMES := {&"DEL": "Clearance Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach"}

# Control tower (see tower/). Rises through the middle of the terminal.
const TOWER_POS := Vector3(0, 30, 95)      ## origin of the tower model; its foot stands 30 m below that
const CAB_FLOOR_Y := 50.0                   ## above TOWER_POS, like everything in the tower. In the world: CAB_WORLD_Y
const RADAR_FLOOR_Y := 45.5
const CAB_WORLD_Y := 80.0
const CAB_RADIUS := 7.5      ## inside radius of the octagonal cab at floor level

# Runways. thr = landing threshold (also the start of takeoff), heading = direction of travel.
const HOLD_DIST := 90.0      ## holding position to runway centreline
const RWY := {
	"27L": {"id": "27L", "opp": "09R", "pair": "09R/27L", "hdg": 270.0, "thr": Vector3(1700, 0, -400), "end": Vector3(-1700, 0, -400), "len": 3400.0, "width": 45.0, "ils": "109.90", "name": "two seven left"},
	"09R": {"id": "09R", "opp": "27L", "pair": "09R/27L", "hdg": 90.0, "thr": Vector3(-1700, 0, -400), "end": Vector3(1700, 0, -400), "len": 3400.0, "width": 45.0, "ils": "110.50", "name": "zero nine right"},
	"27R": {"id": "27R", "opp": "09L", "pair": "09L/27R", "hdg": 270.0, "thr": Vector3(1600, 0, -800), "end": Vector3(-1400, 0, -800), "len": 3000.0, "width": 45.0, "ils": "111.30", "name": "two seven right"},
	"09L": {"id": "09L", "opp": "27R", "pair": "09L/27R", "hdg": 90.0, "thr": Vector3(-1400, 0, -800), "end": Vector3(1600, 0, -800), "len": 3000.0, "width": 45.0, "ils": "108.70", "name": "zero nine left"},
}
const PAIRS := {"09R/27L": {"z": -400.0, "x0": -1700.0, "x1": 1700.0}, "09L/27R": {"z": -800.0, "x0": -1400.0, "x1": 1600.0}}
const AIM_DIST := 320.0      ## touchdown aiming point past the threshold
const GS_DEG := 3.0

# Parallel taxiways: name -> [z, x0, x1]
const PARALLELS := {"A": [-220.0, -1660.0, 1660.0], "B": [-145.0, -1200.0, 1200.0], "K": [-70.0, -1350.0, 1350.0], "C": [-600.0, -1500.0, 1560.0]}
# North-south connectors joining A, B and K
const CONNECTORS := {"R": -1200.0, "D": -700.0, "E": -350.0, "F": 0.0, "G": 350.0, "H": 700.0, "T": 1200.0}
# Runway entries/exits: name -> {rx: x on the runway, tx: x on the parallel, pair, par, hs: 0 | 270 | 90 (landing direction a high-speed exit serves)}
const EXITS := {
	"A1": {"rx": 1660.0, "tx": 1660.0, "pair": "09R/27L", "par": "A", "hs": 0},
	"A2": {"rx": 1300.0, "tx": 1300.0, "pair": "09R/27L", "par": "A", "hs": 0},
	"A3": {"rx": 700.0, "tx": 1012.0, "pair": "09R/27L", "par": "A", "hs": 90},
	"A4": {"rx": 100.0, "tx": 412.0, "pair": "09R/27L", "par": "A", "hs": 90},
	"A5": {"rx": -100.0, "tx": -412.0, "pair": "09R/27L", "par": "A", "hs": 270},
	"A6": {"rx": -700.0, "tx": -1012.0, "pair": "09R/27L", "par": "A", "hs": 270},
	"A7": {"rx": -1300.0, "tx": -1300.0, "pair": "09R/27L", "par": "A", "hs": 0},
	"A8": {"rx": -1660.0, "tx": -1660.0, "pair": "09R/27L", "par": "A", "hs": 0},
	"C1": {"rx": 1560.0, "tx": 1560.0, "pair": "09L/27R", "par": "C", "hs": 0},
	"C3": {"rx": 850.0, "tx": 1196.0, "pair": "09L/27R", "par": "C", "hs": 90},
	"C4": {"rx": 350.0, "tx": 696.0, "pair": "09L/27R", "par": "C", "hs": 90},
	"C5": {"rx": -150.0, "tx": -496.0, "pair": "09L/27R", "par": "C", "hs": 270},
	"C6": {"rx": -650.0, "tx": -996.0, "pair": "09L/27R", "par": "C", "hs": 270},
	"C8": {"rx": -1360.0, "tx": -1360.0, "pair": "09L/27R", "par": "C", "hs": 0},
}
# Taxiways crossing runway 09R/27L between C and A
const CROSSINGS := {"L": -1500.0, "M": -1120.0, "P": 1120.0, "Q": 1500.0}

const TAXI_WIDTH := 23.0
const TERMINAL := {"x0": -625.0, "x1": 635.0, "z0": 62.0, "z1": 150.0, "height": 18.0}

# Radar airspace: arrival entry fixes, departure exit fixes, waypoints. Vector2(nm east, nm north) of the tower.
const FIXES := {
	"HARBR": Vector2(24, 26), "KELPP": Vector2(30, -18), "WINDR": Vector2(-24, 27), "MOSSI": Vector2(-29, -19),
	"SALTY": Vector2(0, 36), "EMBER": Vector2(37, 4), "DUNES": Vector2(3, -36), "WESTN": Vector2(-37, 2),
	"BRYNE": Vector2(12, 12), "COVES": Vector2(13, -9), "FJORD": Vector2(-12, 12), "GULLY": Vector2(-13, -9),
}
const ARR_FIXES := {"HARBR": {"star": "HARBR3", "via": "BRYNE"}, "KELPP": {"star": "KELPP2", "via": "COVES"}, "WINDR": {"star": "WINDR4", "via": "FJORD"}, "MOSSI": {"star": "MOSSI1", "via": "GULLY"}}
const DEP_FIXES := {"SALTY": {"sid": "SALTY2"}, "EMBER": {"sid": "EMBER5"}, "DUNES": {"sid": "DUNES1"}, "WESTN": {"sid": "WESTN3"}}
const AIRSPACE_NM := 40.0
const TRACON_CEILING := 11000.0

var stands := {}      ## id -> {id, x, z (nose stop), size, kind: gate|remote|cargo|ga, node}
var nodes := {}       ## id -> {id, p: Vector3, kind: taxi|hold|runway|stand|apron, pair (hold/runway), names: [taxiway names]}
var edges := {}       ## "a>b" -> {a, b, name, kind: taxi|entry|runway|cross|stand, len, pair, hs}
var adj := {}         ## id -> Array of neighbour ids
var _ways := {}       ## routes found before: somebody who waits asks for the same ones every second. Empty again when a way is added,
var _next := {}       ## and so is this: "a>b" -> where one can go on from there (_onward)

func _init() -> void:
	_build_stands()
	_build_graph()

func rwy(id: String) -> Dictionary:
	return RWY[id]

func fix_pos(f: String) -> Vector3:
	var v: Vector2 = FIXES[f]
	return Vector3(v.x * Units.M_PER_NM, 0, -v.y * Units.M_PER_NM)

## Point on the extended centreline `nm` before the threshold.
func final_point(id: String, nm: float) -> Vector3:
	var r: Dictionary = RWY[id]
	return r.thr - Units.dir(r.hdg) * nm * Units.M_PER_NM

## Height (metres above the airport) of the 3 degree glidepath at a distance from the threshold (m, positive = before it).
func glide_y(dist_to_thr: float) -> float:
	return maxf(0.0, (dist_to_thr + AIM_DIST) * tan(deg_to_rad(GS_DEG)))

## Along/across track relative to a runway: x = metres past the threshold (negative on final), y = metres right of centreline.
func rwy_local(id: String, p: Vector3) -> Vector2:
	var r: Dictionary = RWY[id]
	var d := Units.dir(r.hdg)
	var v: Vector3 = p - r.thr
	return Vector2(v.x * d.x + v.z * d.z, v.x * -d.z + v.z * d.x)

func pair_of(p: Vector3, margin := 0.0) -> String:
	for k in PAIRS:
		var q: Dictionary = PAIRS[k]
		if absf(p.z - q.z) <= 22.5 + margin and p.x >= q.x0 - margin and p.x <= q.x1 + margin: return k      # north and south first: that already leaves out nearly everybody
	return ""

# ------------------------------------------------------------------ construction
func _build_stands() -> void:
	var n := 1
	for x in [-579, -537, -495, -453, -411, -369]: _stand(str(n), x, 50.0, 3, "gate"); n += 1
	for x in [-312, -240, -168, -96, 96, 168, 240]: _stand(str(n), x, 50.0, 4, "gate"); n += 1
	for x in [297, 339, 381, 423, 465, 507, 549, 591]: _stand(str(n), x, 50.0, 3, "gate"); n += 1
	for i in 8: _stand(str(31 + i), 790 + i * 36, 40.0, 2, "remote")
	for i in 4: _stand(str(41 + i), 1236 + i * 28, 0.0, 1, "ga")
	for i in 4: _stand(str(51 + i), -1290 + i * 75, 52.0, 4, "cargo")

func _stand(id: String, x: float, z: float, size: int, kind: String) -> void:
	stands[id] = {"id": id, "x": float(x), "z": z, "size": size, "kind": kind, "node": "S" + id}

func _node(id: String, x: float, z: float, kind := "taxi", pair := "") -> String:
	_ways.clear(); _next.clear()
	if not nodes.has(id):
		nodes[id] = {"id": id, "p": Vector3(x, 0, z), "kind": kind, "pair": pair, "names": []}
		adj[id] = []
	return id

func _edge(a: String, b: String, name: String, kind := "taxi", pair := "", hs := 0) -> void:
	_ways.clear(); _next.clear()
	var l: float = nodes[a].p.distance_to(nodes[b].p)
	for e in [[a, b], [b, a]]:
		edges[e[0] + ">" + e[1]] = {"a": e[0], "b": e[1], "name": name, "kind": kind, "len": l, "pair": pair, "hs": hs}
		if not adj[e[0]].has(e[1]): adj[e[0]].append(e[1])
		if name != "" and not nodes[e[0]].names.has(name): nodes[e[0]].names.append(name)

func _build_graph() -> void:
	var on := {"A": [], "B": [], "K": [], "C": []} # parallel -> [x, node id]
	var rw := {"09R/27L": [], "09L/27R": []}
	for c in CONNECTORS:
		for p in ["A", "B", "K"]:
			on[p].append([CONNECTORS[c], _node(p + "_" + c, CONNECTORS[c], PARALLELS[p][0])])
		_edge("A_" + c, "B_" + c, c); _edge("B_" + c, "K_" + c, c)
	for e in EXITS:
		var d: Dictionary = EXITS[e]
		var rz: float = PAIRS[d.pair].z
		var tz: float = PARALLELS[d.par][0]
		var t := HOLD_DIST / absf(tz - rz)
		var r := _node("R_" + e, d.rx, rz, "runway", d.pair)
		var h := _node("H_" + e, lerpf(d.rx, d.tx, t), lerpf(rz, tz, t), "hold", d.pair)
		var x := _node(d.par + "_" + e, d.tx, tz)
		rw[d.pair].append([d.rx, r]); on[d.par].append([d.tx, x])
		_edge(r, h, e, "entry", d.pair, d.hs); _edge(h, x, e, "taxi", "", d.hs)
	for c in CROSSINGS:
		var x: float = CROSSINGS[c]
		var z: float = PAIRS["09R/27L"].z
		var cn := _node("C_" + c, x, PARALLELS["C"][0]); var an := _node("A_" + c, x, PARALLELS["A"][0])
		var hn := _node("HN_" + c, x, z - HOLD_DIST, "hold", "09R/27L")
		var hs := _node("HS_" + c, x, z + HOLD_DIST, "hold", "09R/27L")
		var r := _node("R_" + c, x, z, "runway", "09R/27L")
		on["C"].append([x, cn]); on["A"].append([x, an]); rw["09R/27L"].append([x, r])
		_edge(cn, hn, c); _edge(hn, r, c, "cross", "09R/27L"); _edge(r, hs, c, "cross", "09R/27L"); _edge(hs, an, c)
	for id in stands:
		var s: Dictionary = stands[id]
		var k := _node("K_S" + id, s.x, PARALLELS["K"][0], "apron")
		_node(s.node, s.x, s.z, "stand")
		on["K"].append([s.x, k])
		_edge(s.node, k, "", "stand")
	for x in [-1350.0, 1350.0]: on["K"].append([x, _node("K_%d" % int(x), x, PARALLELS["K"][0], "apron")])
	for p in on:
		on[p].sort_custom(func(a, b): return a[0] < b[0])
		for i in on[p].size() - 1: _edge(on[p][i][1], on[p][i + 1][1], p)
	for q in rw:
		rw[q].sort_custom(func(a, b): return a[0] < b[0])
		for i in rw[q].size() - 1: _edge(rw[q][i][1], rw[q][i + 1][1], "", "runway", q)

# ------------------------------------------------------------------ routing
## Shortest sensible taxi route. Never makes an aircraft turn more than 100 degrees at a node (150 leaving a stand).
## opts: via: Array of taxiway names to prefer, heading: current nose heading (avoids an initial U-turn; -1 = any),
##       allow_runway: may use runway edges, avoid: Array of node ids. Returns [] when impossible.
func route(from: String, to: String, opts := {}) -> Array:
	if from == to: return [from]
	var via: Array = opts.get("via", [])
	var hdg: float = opts.get("heading", -1.0)
	var allow_rwy: bool = opts.get("allow_runway", false)
	var avoid: Array = opts.get("avoid", []); var ask := [from, to, allow_rwy, via.duplicate(), avoid.duplicate()]
	for nb in adj[from]: ask.append(hdg >= 0.0 and absf(Units.turn(hdg, Units.bearing(nodes[from].p, nodes[nb].p))) > 100.0)      # all that the heading decides
	var known: Variant = _ways.get(ask)
	if known == null:
		if _ways.size() > 3000: _ways.clear()
		known = _search(from, to, via, hdg, allow_rwy, avoid); _ways[ask] = known
	return known.duplicate()

func _search(from: String, to: String, via: Array, hdg: float, allow_rwy: bool, avoid: Array) -> Array:
	var best := {}; var prev := {}; var open := []
	for nb in adj[from]:
		var e: Dictionary = edges[from + ">" + nb]
		var c := _edge_cost(e, via, allow_rwy, to, avoid)
		if c < 0: continue
		if hdg >= 0.0 and absf(Units.turn(hdg, Units.bearing(nodes[from].p, nodes[nb].p))) > 100.0: continue
		var k: String = from + ">" + nb
		best[k] = c; open.append([c, k])
	while not open.is_empty():
		var bi := 0
		for i in range(1, open.size()):
			if open[i][0] < open[bi][0]: bi = i
		var cur: Array = open[bi]
		open[bi] = open[-1]; open.pop_back()
		if cur[0] > best[cur[1]]: continue
		var ce: Dictionary = edges[cur[1]]
		if ce.b == to:
			var out := [to]; var k: String = cur[1]
			while true:
				out.push_front(edges[k].a)
				if not prev.has(k): break
				k = prev[k]
			return out
		if not _next.has(cur[1]): _next[cur[1]] = _onward(ce)
		for q: Array in _next[cur[1]]:
			var c := _edge_cost(q[0], via, allow_rwy, to, avoid)
			if c < 0: continue
			var nc: float = cur[0] + c + q[1]
			var k: String = q[2]
			if nc < best.get(k, INF):
				best[k] = nc; prev[k] = cur[1]; open.append([nc, k])
	return []

## Where one can go on from the end of an edge: [edge, what the turn costs, "a>b"], in the order of adj.
func _onward(ce: Dictionary) -> Array:
	var out := []; var ch := Units.bearing(nodes[ce.a].p, nodes[ce.b].p)
	for nb in adj[ce.b]:
		if nb == ce.a: continue
		var tn := absf(Units.turn(ch, Units.bearing(nodes[ce.b].p, nodes[nb].p)))
		if tn <= 125.0: out.append([edges[ce.b + ">" + nb], tn * 1.2, ce.b + ">" + nb])
	return out

func _edge_cost(e: Dictionary, via: Array, allow_rwy: bool, to: String, avoid: Array) -> float:
	if avoid.has(e.b): return -1.0
	if e.kind == "runway" and not allow_rwy: return -1.0
	if e.kind == "stand" and e.b != to and nodes[e.b].kind == "stand": return -1.0
	if e.kind == "entry" and e.b != to and nodes[e.b].kind == "runway" and not allow_rwy: return -1.0
	var c: float = e.len
	if e.kind == "cross": c += 150.0
	if not via.is_empty() and e.name != "": c *= 0.3 if via.has(e.name) else 3.0
	return c

## Taxiway names along a route, in order, without repeats next to each other.
func route_names(r: Array) -> Array:
	var out := []
	for i in r.size() - 1:
		var n: String = edges[r[i] + ">" + r[i + 1]].name
		if n != "" and (out.is_empty() or out[-1] != n): out.append(n)
	return out

## Runway pairs a route crosses (edges of kind "cross").
func route_crossings(r: Array) -> Array:
	var out := []
	for i in r.size() - 1:
		var e: Dictionary = edges[r[i] + ">" + r[i + 1]]
		if e.kind == "cross" and not out.has(e.pair): out.append(e.pair)
	return out

## Entries usable for departure on a runway, full length first: [{name, node (hold node id), runway_node, remaining (m)}]
func entries(rwy_id: String) -> Array:
	var r: Dictionary = RWY[rwy_id]; var out := []
	for e in EXITS:
		var d: Dictionary = EXITS[e]
		if d.pair != r.pair or d.hs != 0: continue
		var rem := absf(r.end.x - d.rx)
		if rem > 2200.0: out.append({"name": e, "node": "H_" + e, "runway_node": "R_" + e, "remaining": rem})
	out.sort_custom(func(a, b): return a.remaining > b.remaining)
	return out

## Exits usable after landing, in order along the rollout: [{name, runway_node, hold_node, taxi_node, dist (m from threshold), hs, max_kt}]
func exits(rwy_id: String) -> Array:
	var r: Dictionary = RWY[rwy_id]; var out := []
	for e in EXITS:
		var d: Dictionary = EXITS[e]
		if d.pair != r.pair: continue
		if d.hs != 0 and d.hs != int(r.hdg): continue
		var dist := absf(d.rx - r.thr.x)
		if dist < 900.0: continue
		out.append({"name": e, "runway_node": "R_" + e, "hold_node": "H_" + e, "taxi_node": d.par + "_" + e, "dist": dist, "hs": d.hs != 0, "max_kt": 50.0 if d.hs != 0 else 15.0})
	out.sort_custom(func(a, b): return a.dist < b.dist)
	return out

## Directions ("E"/"W") an aircraft may face after pushback so that it can taxi to the goal node, shortest taxi first.
func push_faces(stand_id: String, goal: String) -> Array:
	var out := []
	for f in [["E", 90.0], ["W", 270.0]]:
		var r := route("K_S" + stand_id, goal, {"heading": f[1]})
		if not r.is_empty(): out.append([route_length(r), f[0]])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.map(func(x): return x[1])

func route_length(r: Array) -> float:
	var l := 0.0
	for i in r.size() - 1: l += edges[r[i] + ">" + r[i + 1]].len
	return l

func nearest_node(p: Vector3, kinds := ["taxi", "apron", "hold"]) -> String:
	var bd := INF; var bn := ""
	for id in nodes:
		if not kinds.has(nodes[id].kind): continue
		var d: float = nodes[id].p.distance_squared_to(p)
		if d < bd: bd = d; bn = id
	return bn

## Smooth centreline through points: corners replaced by arcs of up to `radius` metres, sampled about every 4 m.
func smooth_path(pts: Array, radius := 38.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.size() < 2:
		for p in pts: out.append(p)
		return out
	out.append(pts[0])
	for i in range(1, pts.size() - 1):
		var a: Vector3 = pts[i - 1]; var b: Vector3 = pts[i]; var c: Vector3 = pts[i + 1]
		var u := (a - b).normalized(); var v := (c - b).normalized()
		var ang := acos(clampf(u.dot(v), -1.0, 1.0)) # interior angle
		if ang > PI - 0.02: out.append(b); continue
		var tl := radius / tan(ang * 0.5)
		tl = minf(tl, minf(a.distance_to(b), b.distance_to(c)) * 0.48)
		var r := tl * tan(ang * 0.5)
		var p0 := b + u * tl; var p1 := b + v * tl
		var ctr := b + (u + v).normalized() * (r / sin(ang * 0.5))
		var n := maxi(3, int(ceil((PI - ang) * r / 4.0)))
		var s0 := p0 - ctr; var s1 := p1 - ctr
		for k in n + 1:
			out.append(ctr + s0.slerp(s1, float(k) / n))
	out.append(pts[-1])
	var res := PackedVector3Array([out[0]])
	for i in range(1, out.size()):
		var d := out[i].distance_to(res[-1])
		if d < 0.05: continue
		var st := res[-1]
		var m := maxi(1, int(ceil(d / 12.0)))
		for k in range(1, m + 1): res.append(st.lerp(out[i], float(k) / m))
	return res

func node_points(r: Array) -> Array:
	var out := []
	for n in r: out.append(nodes[n].p)
	return out

## Where an aircraft type stands when parked (its `pos`), nose facing south (heading 180).
func stand_pos(stand_id: String, type: String) -> Vector3:
	var s: Dictionary = stands[stand_id]
	return Vector3(s.x, 0, s.z - AircraftTypes.get_type(type).nose)

## Free stand suited to a type; `taken` is an Array of stand ids. Prefers the matching size.
func find_stand(type: String, taken: Array, cargo := false) -> String:
	var t := AircraftTypes.get_type(type)
	var best := ""; var bs := 99
	for id in stands:
		var s: Dictionary = stands[id]
		if taken.has(id): continue
		if (s.kind == "cargo") != cargo: continue
		if (s.kind == "ga") != (t.size == 1): continue
		if s.size < t.size: continue
		if s.size - t.size < bs: bs = s.size - t.size; best = id
	return best
