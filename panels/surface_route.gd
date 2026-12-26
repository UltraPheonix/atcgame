class_name SurfaceRoute
extends RefCounted
## Builds taxi routes the way a ground controller says them: an ordered list of taxiway names and an end point.
## Shared by the surface display (click taxiways) and the composer (mini-map, chips).

const RUNWAY_PENALTY := 150.0

## Where a route for this aircraft starts: {node, heading}. Continues from the node it is about to reach.
static func start_of(ac: Aircraft) -> Dictionary:
	var g: Variant = Sim.get("ground")
	if g != null and g.has_method("start_of") and Sim.has_method("state_of") and Sim.state_of(ac) != null: # the very point the simulation will use
		var q: Dictionary = g.start_of(ac, Sim.state_of(ac))
		if ac.phase != Aircraft.Phase.PARKED or q.heading >= 0.0: return q
	if ac.phase == Aircraft.Phase.PARKED and ac.stand != "" and Airport.stands.has(ac.stand):
		return {"node": "K_S" + ac.stand, "heading": -1.0}
	if ac.phase == Aircraft.Phase.PUSHBACK and ac.stand != "" and Airport.stands.has(ac.stand):
		return {"node": "K_S" + ac.stand, "heading": 90.0 if ac.push_face == "E" else (270.0 if ac.push_face == "W" else ac.heading)}
	var best := ""; var bc := INF; var fwd := Units.dir(ac.heading)
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind == "stand": continue
		var v: Vector3 = n.p - ac.pos; v.y = 0.0
		var ahead := v.dot(fwd); var side := absf(v.x * -fwd.z + v.z * fwd.x)
		if side > 60.0 or ahead < -25.0: continue
		var c := absf(ahead) + side * 4.0 + (40.0 if ahead < 0.0 else 0.0) + (400.0 if n.kind == "runway" and Airport.pair_of(ac.pos, 5.0) == "" else 0.0)
		if c < bc: bc = c; best = id
	if best == "": best = Airport.nearest_node(ac.pos, ["taxi", "apron", "hold", "runway"])
	return {"node": best, "heading": ac.heading}

## Every taxiway name, in the order shown on chips.
static func names() -> Array:
	return ["A", "B", "K", "C", "R", "D", "E", "F", "G", "H", "T", "L", "M", "P", "Q"]

## Route from `from` to `to` using the named taxiways in exactly this order. Other taxiways are allowed only as short links, at a cost.
## Returns [] when the list cannot be flown (then callers fall back to plain()).
static func ordered(from: String, to: String, via: Array, heading := -1.0) -> Array:
	if via.is_empty() or from == to: return plain(from, to, heading)
	# Dijkstra over (directed edge, how many of the names are used up)
	var best := {}; var prev := {}; var heap := []
	var last := via.size() - 1
	for nb in Airport.adj[from]:
		var e: Dictionary = Airport.edges[from + ">" + nb]
		if heading >= 0.0 and absf(Units.turn(heading, Units.bearing(Airport.nodes[from].p, Airport.nodes[nb].p))) > 100.0: continue
		_push(e, -1, 0.0, "", via, to, best, prev, heap)
	while not heap.is_empty():
		var cur: Array = _pop(heap)
		if cur[0] > best[cur[1]]: continue
		var bits: PackedStringArray = cur[1].split("|"); var st := int(bits[1])
		var ce: Dictionary = Airport.edges[bits[0]]
		if ce.b == to:
			if st < last: continue
			var out := [to]; var k: String = cur[1]
			while k != "":
				out.push_front(k.split(">")[0]); k = prev[k]
			return out
		var ch := Units.bearing(Airport.nodes[ce.a].p, Airport.nodes[ce.b].p)
		for nb in Airport.adj[ce.b]:
			if nb == ce.a: continue
			var tn := absf(Units.turn(ch, Units.bearing(Airport.nodes[ce.b].p, Airport.nodes[nb].p)))
			if tn > 125.0: continue
			_push(Airport.edges[ce.b + ">" + nb], st, cur[0] + tn * 1.2, cur[1], via, to, best, prev, heap)
	return []

static func _push(e: Dictionary, st: int, base: float, from_key: String, via: Array, to: String, best: Dictionary, prev: Dictionary, heap: Array) -> void:
	if e.kind == "runway": return
	if e.kind == "entry" and e.b != to and Airport.nodes[e.b].kind == "runway": return
	if e.kind == "stand" and e.b != to and Airport.nodes[e.b].kind == "stand": return
	var c: float = e.len
	if e.kind == "cross": c += RUNWAY_PENALTY
	var ns := st
	if e.name != "" and e.kind != "stand":
		if st + 1 < via.size() and e.name == via[st + 1]: ns = st + 1
		elif st >= 0 and e.name == via[st]: pass
		elif st < 0: c = c * (1.0 if e.name == "K" else 2.5) + 10.0 # getting to the first named taxiway, along the apron if possible
		elif st == via.size() - 1: c = c * 3.0 + 300.0 # from the last named taxiway to the goal
		else: c = c * 8.0 + 1500.0             # a gap the player left open
	var k := "%s>%s|%d" % [e.a, e.b, ns]
	var nc := base + c
	if nc < best.get(k, INF):
		best[k] = nc; prev[k] = from_key; _heap_add(heap, [nc, k])

static func _heap_add(h: Array, v: Array) -> void:
	h.append(v); var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]: break
		var t: Array = h[p]; h[p] = h[i]; h[i] = t; i = p

static func _pop(h: Array) -> Array:
	var top: Array = h[0]; var l: Array = h.pop_back()
	if h.is_empty(): return top
	h[0] = l; var i := 0
	while true:
		var a := i * 2 + 1
		if a >= h.size(): break
		if a + 1 < h.size() and h[a + 1][0] < h[a][0]: a += 1
		if h[i][0] <= h[a][0]: break
		var t: Array = h[a]; h[a] = h[i]; h[i] = t; i = a
	return top

static func plain(from: String, to: String, heading := -1.0) -> Array:
	var r: Array = Airport.route(from, to, {"heading": heading})
	return r if not r.is_empty() else Airport.route(from, to)

## Goal node of a taxi command: holding point of an entry, or a stand.
static func goal_of(cmd: Dictionary) -> String:
	if cmd.get("t") == "TAXI_GATE": return "S" + str(cmd.get("stand", ""))
	var e := str(cmd.get("entry", ""))
	return "H_" + e if Airport.nodes.has("H_" + e) else ""

## Two or three sensible ways to a goal, best first, from the simulation's own planner: [{value, via, label, note}]. [] without it.
static func suggestions(ac: Aircraft, goal: String) -> Array:
	var c: Variant = Sim.get("commands")
	if c == null or not c.has_method("route_options") or not Airport.nodes.has(goal) or Sim.state_of(ac) == null: return []
	return c.route_options(ac, Sim.state_of(ac), goal, start_of(ac))

## Fills cmd.route and cmd.via for an aircraft. `via` empty = the shortest way. Returns false when no route exists.
static func fill(ac: Aircraft, cmd: Dictionary, via: Array) -> bool:
	var goal := goal_of(cmd)
	if goal == "" or not Airport.nodes.has(goal): return false
	if via.is_empty():
		var o := suggestions(ac, goal)
		if not o.is_empty(): cmd.route = o[0].value; cmd.via = say_names(o[0].value); return true
	var s := start_of(ac)
	var r := ordered(s.node, goal, via, s.heading)
	if r.is_empty(): r = Airport.route(s.node, goal, {"heading": s.heading, "via": via})
	if r.is_empty(): r = plain(s.node, goal, s.heading)
	if r.is_empty(): return false
	cmd.route = r
	cmd.via = say_names(r)
	return true

## Names to say: route names without the entry itself (runway entries are said separately).
static func say_names(r: Array) -> Array:
	var out: Array = Airport.route_names(r)
	if out.size() > 1 and Airport.EXITS.has(out[-1]): out.pop_back()
	return out

static func describe(r: Array) -> String:
	if r.size() < 2: return ""
	var km := Airport.route_length(r) / 1000.0
	var x := Airport.route_crossings(r)
	return "%.1f km" % km + ("" if x.is_empty() else ", crosses " + ", ".join(x))

## Nearest named taxiway to a point on the field: {name, dist}. Runways are not offered.
static func taxiway_at(p: Vector3, max_dist := 45.0) -> Dictionary:
	var bn := ""; var bd := max_dist; var q := Vector2(p.x, p.z)
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.name == "" or e.kind == "runway" or e.a > e.b: continue
		var a: Vector3 = Airport.nodes[e.a].p; var b: Vector3 = Airport.nodes[e.b].p
		var c := Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z))
		var d := c.distance_to(q)
		if d < bd: bd = d; bn = e.name
	return {"name": bn, "dist": bd}
