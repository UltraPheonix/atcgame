extends RefCounted
## Everything that rolls: taxi paths, nosewheel steering, pushback, line-up, takeoff and landing rolls, and the
## see-and-avoid between aircraft on the ground.
##
## Steering: a guide point a little ahead of the main gear stays exactly on the painted centreline and the main gear trails
## behind it (a tractrix), so the aircraft never slides sideways and the nose swings the way a real one does.

const Nav := preload("res://sim/nav.gd")
const G := 9.80665
const KT := 0.514444
const HOLD_MARGIN := 2.0          ## nose stops this far behind the holding position marking
const CORNER_R := 38.0
const HS_R := 320.0
const RWY_CLEAR := 88.0           ## a part of the aircraft closer than this to the centreline occupies the runway

var sim
var prio := {}                    ## "lo:hi" -> {win: id, t}
var _dead_t := 0.0

func setup(s) -> void:
	sim = s; prio.clear()

# ================================================================== starting states
func init_ground(ac: Aircraft, st: Nav.AcState) -> void:
	var P := Aircraft.Phase
	ac.on_ground = true; ac.gear = 1.0; ac.pos.y = 0.0
	match ac.phase:
		P.PARKED, P.ARRIVED:
			if Airport.stands.has(ac.stand):
				ac.pos = Airport.stand_pos(ac.stand, ac.type); ac.heading = 180.0
			ac.track = ac.heading
			if ac.phase == P.PARKED: ac.lights.nav = true
			return
	ac.engines_on = true; ac.thrust = 0.1
	ac.lights = {"nav": true, "beacon": true, "strobe": false, "landing": false, "taxi": true}
	ac.track = ac.heading
	match ac.phase:
		P.HOLD_SHORT, P.TAXI_OUT:
			var rw := ac.assigned_runway if ac.assigned_runway != "" else Startup.leaving()
			ac.assigned_runway = rw
			if ac.phase == P.HOLD_SHORT and (ac.pos == Vector3.ZERO or not ac.taxi_nodes.is_empty()):
				var h: String = ac.taxi_nodes[-1] if not ac.taxi_nodes.is_empty() else Airport.entries(rw)[0].node
				place_at_hold(ac, st, h)
			else:
				var n := start_of(ac, st)
				var e: Dictionary = Airport.entries(rw)[0]
				var r: Array = Airport.route(n.node, e.node, {"heading": n.heading})
				if not r.is_empty(): new_route(ac, st, r, e.node)
		P.LINED_UP:
			var rw := ac.assigned_runway if ac.assigned_runway != "" else Startup.leaving()
			ac.assigned_runway = rw; place_lined_up(ac, st, rw)
		P.TAXI_IN, P.VACATING:
			var n := start_of(ac, st)
			if Airport.stands.has(ac.stand):
				var r: Array = Airport.route(n.node, "S" + ac.stand, {"heading": n.heading})
				if not r.is_empty(): new_route(ac, st, r, "S" + ac.stand)

## Puts an aircraft at a holding point, nose behind the line (used for traffic that is already out there when a shift starts).
func place_at_hold(ac: Aircraft, st: Nav.AcState, hold: String) -> void:
	var name_ := hold.substr(2)
	var h: Vector3 = Airport.nodes[hold].p; var r: Vector3 = Airport.nodes["R_" + name_].p
	var d := (r - h).normalized()
	ac.pos = h - d * (st.nose + HOLD_MARGIN); ac.heading = Units.hdg_of(d); ac.track = ac.heading
	ac.on_ground = true; st.path = PackedVector3Array()
	new_route(ac, st, [hold], hold)
	st.s = maxf(0.0, st.limit); _settle(ac, st)

func place_lined_up(ac: Aircraft, st: Nav.AcState, rw: String) -> void:
	var r: Dictionary = Airport.RWY[rw]
	var d := Units.dir(r.hdg)
	var e: Dictionary = Airport.entries(rw)[0]
	var p0: Vector3 = Airport.nodes[e.runway_node].p + d * 45.0
	ac.pos = p0; ac.heading = r.hdg; ac.track = r.hdg; ac.on_ground = true; ac.luaw = true
	_set_path(ac, st, [p0 + d * st.guide, r.end - d * 20.0], ["", ""], [0.0, 0.0])
	st.stops = [{"s": 0.0, "kind": "lineup", "pair": r.pair, "node": "", "done": false}, {"s": st.cum[-1] - 30.0, "kind": "rwy_end", "pair": r.pair, "node": "", "done": false}]
	refresh_limit(ac, st); st.at_stop = true; ac.holding = true
	ac.lights.strobe = true; ac.lights.landing = true

# ================================================================== the step
func step(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	var P := Aircraft.Phase
	match ac.phase:
		P.PARKED:
			return
		P.ARRIVED:
			_parked(ac, st, dt); return
		P.PUSHBACK:
			_push(ac, st, dt)
		P.TAKEOFF_ROLL:
			_takeoff_roll(ac, st, dt)
		P.LANDING_ROLL:
			_landing_roll(ac, st, dt)
		P.CRASHED:
			ac.gs = move_toward(ac.gs, 0.0, 14.0 * dt); ac.thrust = 0.0
			ac.pos += Units.dir(ac.track) * ac.gs * KT * dt
			return
		_:
			_taxi(ac, st, dt)
	if ac.on_ground:
		_touching_runway(ac, st)

func _parked(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	if not ac.engines_on: return
	st.roll_t += dt
	if st.roll_t > 12.0:
		ac.thrust = move_toward(ac.thrust, 0.0, 0.03 * dt)
		if ac.thrust <= 0.0: ac.engines_on = false; ac.lights.beacon = false; ac.lights.taxi = false

# ------------------------------------------------------------------ taxiing
func _taxi(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	if st.path.size() < 2:
		st.v = move_toward(st.v, 0.0, 1.2 * dt); ac.gs = st.v / KT; ac.ias = ac.gs
		return
	if st.pull_to >= 0.0: _pull_back(ac, st, dt); return
	st.scan_t -= dt
	if st.scan_t <= 0.0:
		st.scan_t = (0.3 if st.v > 0.1 else 0.45) + 0.1 * fposmod(ac.id * 0.618, 1.0) # different for everybody: spreads the work
		_scan(ac, st)
	# ---- how fast may it go here
	var brake := 0.62
	var vt := _speed_here(st)
	var d := st.limit - st.s
	if st.hold_cmd: d = minf(d, st.v * st.v / 2.0 - 0.01) # stop now, firmly (about 1 m/s^2)
	vt = minf(vt, _stop_speed(d, brake))
	if ac.tags.has("towed"): vt = minf(vt, float(ac.tags.get("tow_v", 4.5)))      # behind a tug
	var db := st.block_s - st.s
	if db < 400.0:
		var vb := sqrt(maxf(0.0, st.block_v * st.block_v + 2.0 * 0.7 * maxf(0.0, db)))
		if db < 1.0: vb = minf(vb, st.block_v * 0.8 if db > -4.0 else 0.0)
		if vb < 0.35: vb = 0.0
		vt = minf(vt, vb)
	var amax := 0.55 if st.light else (0.28 if st.heavy else 0.4)
	var a_cmd := clampf((vt - st.v) * 1.8, -1.9 if (db < 25.0 or st.hold_cmd) else -1.15, amax)
	st.a = move_toward(st.a, a_cmd, (0.6 if a_cmd > st.a else 2.6) * dt)
	if (st.a > 0.0) and st.v > vt: st.a = 0.0
	var v0 := st.v
	st.v = maxf(0.0, st.v + st.a * dt)
	if vt <= 0.02 and st.v < 0.12: st.v = 0.0; st.a = 0.0
	if v0 > 0.0 and st.v == 0.0: st.stopped_t = 0.0
	if st.v == 0.0: st.stopped_t += dt
	var moving := st.v > 0.0
	if moving:
		advance(st, st.v * dt)
		var hp := ac.heading
		_steer(ac, st, dt)
		ac.gs = st.v / KT * cos(deg_to_rad(Units.turn(ac.heading, _tangent_hdg(st))))
		_steer_angle(ac, st, Units.turn(hp, ac.heading), dt)
	else:
		ac.gs = 0.0; ac.steer = move_toward(ac.steer, 0.0, 4.0 * dt)
	ac.ias = ac.gs; ac.track = ac.heading; ac.vs = 0.0
	ac.pitch = move_toward(ac.pitch, clampf(st.a * 0.28, -0.45, 0.2), 0.6 * dt)
	ac.bank = move_toward(ac.bank, clampf(-Units.turn(0.0, ac.steer) * st.v * 0.004, -0.5, 0.5), 0.5 * dt)
	# breakaway thrust to get rolling, idle once moving
	var th := 0.1
	if st.a > 0.12: th = 0.2 if st.v > 2.5 else 0.3
	if not ac.engines_on: th = 0.0
	ac.thrust = move_toward(ac.thrust, th, 0.12 * dt)
	ac.spoilers = move_toward(ac.spoilers, 0.0, 0.4 * dt); ac.reverse = move_toward(ac.reverse, 0.0, 0.6 * dt)
	var tof: float = 0.35 if ac.phase in [Aircraft.Phase.TAXI_OUT, Aircraft.Phase.HOLD_SHORT, Aircraft.Phase.LINED_UP] else 0.0
	ac.flaps = move_toward(ac.flaps, tof, 0.045 * dt)
	ac.lights.taxi = moving or not st.at_stop
	if ac.phase != Aircraft.Phase.LINED_UP and ac.phase != Aircraft.Phase.VACATING: ac.lights.landing = false; ac.lights.strobe = st.on_rwy != ""
	if moving: _trim_nodes(ac, st)
	_at_stops(ac, st)
	if ac.cleared_takeoff and not st.hold_cmd: _ready_to_roll(ac, st)

## Cleared for takeoff and lined up: go, unless the crew can see somebody on the runway.
func _ready_to_roll(ac: Aircraft, st: Nav.AcState) -> void:
	if st.s < lineup_s(st) - 4.0 or absf(Units.turn(ac.heading, Airport.RWY[ac.assigned_runway].hdg)) > 3.0: return
	st.at_stop = false
	var see := clampf(sim.wx.rvr_ft * 0.3048 if sim.wx.rvr_ft < 5900.0 else 2600.0, 300.0, 2600.0)
	var o: Aircraft = sim.separation.on_runway_ahead(ac, see)
	if o != null and not (o.phase == Aircraft.Phase.TAKEOFF_ROLL and sim.state_of(o).v > 30.0):
		if st.limit_kind != "wait": st.limit = st.s + st.v * st.v / 1.6; st.limit_kind = "wait"
		if st.v < 0.1 and not st.said.has("rwy_occ"):
			st.said["rwy_occ"] = sim.time
			sim.commands.call_in(ac, st, &"POSITION", {"text": "we have traffic on the runway ahead, holding in position"})
		return
	begin_takeoff(ac, st)

func _stop_speed(d: float, brake: float) -> float:
	if d <= 0.05: return 0.0
	return minf(sqrt(2.0 * brake * d), 0.14 + d * 0.55)

func _speed_here(st: Nav.AcState) -> float:
	var i := mini(st.idx, st.vlim.size() - 2)
	var seg := maxf(st.cum[i + 1] - st.cum[i], 0.001)
	return lerpf(st.vlim[i], st.vlim[i + 1], clampf((st.s - st.cum[i]) / seg, 0.0, 1.0))

func advance(st: Nav.AcState, ds: float) -> void:
	st.s = clampf(st.s + ds, 0.0, st.cum[-1])
	var n := st.cum.size() - 2
	while st.idx < n and st.cum[st.idx + 1] < st.s: st.idx += 1
	while st.idx > 0 and st.cum[st.idx] > st.s: st.idx -= 1

func point_at(st: Nav.AcState, s: float) -> Vector3:
	var i := st.idx; var n := st.cum.size() - 2
	s = clampf(s, 0.0, st.cum[-1])
	while i < n and st.cum[i + 1] < s: i += 1
	while i > 0 and st.cum[i] > s: i -= 1
	return st.path[i].lerp(st.path[i + 1], clampf((s - st.cum[i]) / maxf(st.cum[i + 1] - st.cum[i], 0.001), 0.0, 1.0))

func _tangent_hdg(st: Nav.AcState) -> float:
	var i := mini(st.idx, st.path.size() - 2)
	return Units.hdg_of(st.path[i + 1] - st.path[i])

## Main gear trails the guide point.
func _steer(ac: Aircraft, st: Nav.AcState, _dt: float) -> void:
	var g := point_at(st, st.s)
	var v := g - ac.pos; v.y = 0.0
	var l := v.length()
	if l < 0.01: return
	v /= l
	ac.pos = g - v * st.guide; ac.pos.y = 0.0
	ac.heading = Units.hdg_of(v)

func _settle(ac: Aircraft, st: Nav.AcState) -> void:
	advance(st, 0.0); st.v = 0.0; st.a = 0.0; ac.gs = 0.0; ac.ias = 0.0; st.at_stop = true; ac.holding = true
	st.stopped_t = 0.0

func _steer_angle(ac: Aircraft, st: Nav.AcState, dh: float, dt: float) -> void:
	var w := deg_to_rad(dh) / maxf(dt, 0.0001)
	var want := clampf(rad_to_deg(atan(w * st.gear_l / maxf(st.v, 0.4))), -70.0, 70.0)
	ac.steer = lerpf(ac.steer, want, clampf(dt * 3.0, 0.0, 1.0))

func _trim_nodes(ac: Aircraft, st: Nav.AcState) -> void:
	while st.next_k < st.node_s.size() and st.node_s[st.next_k] < st.s:
		if st.ids[st.next_k] != "" and not ac.taxi_nodes.is_empty() and ac.taxi_nodes[0] == st.ids[st.next_k]: ac.taxi_nodes.pop_front()
		st.next_k += 1

# ================================================================== stops
func refresh_limit(ac: Aircraft, st: Nav.AcState) -> void:
	st.limit = st.cum[-1] if not st.cum.is_empty() else 0.0; st.limit_kind = "end"
	ac.hold_short = []
	var found := false
	for x in st.stops:
		if x.done: continue
		if x.pair != "" and x.kind in ["cross", "entry"] and not ac.hold_short.has(x.pair): ac.hold_short.append(x.pair)
		if not found: st.limit = x.s; st.limit_kind = x.kind; found = true
	st.at_stop = false
	if ac.holding and not st.hold_cmd and st.limit - st.s > 1.0: ac.holding = false

func next_stop(st: Nav.AcState) -> Dictionary:
	for x in st.stops:
		if not x.done: return x
	return {}

## Holding points, stand and other places where the clearance ends, from the nodes on the path.
func _build_stops(ac: Aircraft, st: Nav.AcState) -> void:
	st.stops = []
	var off := st.nose - st.guide + HOLD_MARGIN
	var n := st.ids.size()
	for i in n:
		var id: String = st.ids[i]
		if id == "": continue
		var nd: Dictionary = Airport.nodes[id]
		if nd.kind == "hold":
			var nxt: String = st.ids[i + 1] if i + 1 < n else ""
			var last := i == n - 1
			if last and id == st.goal: st.stops.append({"s": st.node_s[i] - off, "kind": "entry", "pair": nd.pair, "node": id, "done": false})
			elif nxt != "" and Airport.nodes[nxt].kind == "runway":
				var kd := "cross" if Airport.edges.get(id + ">" + nxt, {}).get("kind", "") == "cross" else "entry"
				if st.node_s[i] - off + 3.0 > st.s and not st.cross_ok.has(nd.pair):
					st.stops.append({"s": maxf(st.node_s[i] - off, st.s), "kind": kd, "pair": nd.pair, "node": id, "done": false})
	if n > 0 and st.ids[-1] != "":
		var k: String = Airport.nodes[st.ids[-1]].kind
		if k == "stand": st.stops.append({"s": st.cum[-1] - (st.nose - st.guide), "kind": "stand", "pair": "", "node": st.ids[-1], "done": false})
	refresh_limit(ac, st)

func _at_stops(ac: Aircraft, st: Nav.AcState) -> void:
	if st.hold_cmd:
		if st.v == 0.0 and not ac.holding: ac.holding = true
		return
	var d := st.limit - st.s
	var nx := next_stop(st)
	if not nx.is_empty() and d < 110.0 and not nx.has("near"):
		nx.near = true; sim.commands.near_stop(ac, st, nx)
	if st.at_stop: return
	if st.v == 0.0 and d < 0.8:
		st.at_stop = true; ac.holding = true
		sim.commands.reached_stop(ac, st, nx)

# ================================================================== paths
## Where a new taxi route for this aircraft has to begin: {node, heading}.
func start_of(ac: Aircraft, st: Nav.AcState) -> Dictionary:
	var P := Aircraft.Phase
	if (ac.phase == P.PARKED or ac.phase == P.PUSHBACK) and Airport.stands.has(ac.stand):
		return {"node": "K_S" + ac.stand, "heading": -1.0 if ac.push_face == "" else (90.0 if ac.push_face == "E" else 270.0)}
	if st != null and st.path.size() > 1:
		var e := _free_from(st)
		var need: float = 6.0 + (st.v * st.v / 1.7 + 14.0 if st.v > 1.0 else 0.0)
		for k in range(0, st.ids.size()):
			if st.ids[k] == "" or st.node_s[k] < e.s + 1.0: continue
			if st.node_s[k] - st.s < need and k < st.ids.size() - 1 and st.ids[k + 1] != "" and Airport.nodes[st.ids[k + 1]].kind != "runway" and Airport.nodes[st.ids[k]].kind != "hold": continue
			var h: float = Units.bearing(point_at(st, maxf(e.s, st.node_s[k] - 25.0)), Airport.nodes[st.ids[k]].p) if st.node_s[k] - e.s > 3.0 else e.hdg
			# heading along the line that leads to the node
			if k > 0 and st.ids[k - 1] != "": h = Units.bearing(Airport.nodes[st.ids[k - 1]].p, Airport.nodes[st.ids[k]].p)
			return {"node": st.ids[k], "heading": h}
	var best := ""; var bc := INF; var fwd := Units.dir(ac.heading)
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind == "stand": continue
		var v: Vector3 = n.p - ac.pos
		var ahead := v.dot(fwd); var side := absf(v.x * -fwd.z + v.z * fwd.x)
		if side > 60.0 or ahead < 2.0: continue
		var c := ahead + side * 5.0 + (400.0 if n.kind == "runway" and Airport.pair_of(ac.pos, 5.0) == "" else 0.0)
		if c < bc: bc = c; best = id
	if best == "": best = Airport.nearest_node(ac.pos, ["taxi", "apron", "hold", "runway"])
	return {"node": best, "heading": ac.heading}

## First place on the current path that is not in the middle of a corner arc: {s, hdg}
func _free_from(st: Nav.AcState) -> Dictionary:
	var e := st.s
	for f in st.fillets:
		if st.s > f[0] - 1.0 and st.s < f[1]: e = f[1]; break
	var p := point_at(st, e); var q := point_at(st, minf(e + 2.0, st.cum[-1]))
	var h := Units.hdg_of(q - p) if q.distance_to(p) > 0.05 else _tangent_hdg(st)
	return {"s": e, "p": p, "hdg": h}

## Replaces what lies ahead with a route through node ids (which must start at or near start_of()). extra: free points after the last node.
func new_route(ac: Aircraft, st: Nav.AcState, route: Array, goal: String, extra := []) -> void:
	var keep := PackedVector3Array()
	var from: Vector3; var hdg := ac.heading
	if st.path.size() > 1 and ac.phase != Aircraft.Phase.PARKED:
		var e := _free_from(st)
		from = e.p; hdg = e.hdg
		if e.s > st.s + 0.5:
			keep.append(point_at(st, st.s))
			for i in range(st.idx + 1, st.cum.size()):
				if st.cum[i] >= e.s: break
				if st.cum[i] > st.s + 0.1: keep.append(st.path[i])
	else: from = ac.pos + Units.dir(ac.heading) * st.guide
	var fwd := Units.dir(hdg)
	var r := route.duplicate()
	while r.size() > 1 and (Airport.nodes[r[0]].p - from).dot(fwd) < 1.5: r.pop_front()
	var pts := [from]; var ids := [""]; var rad := [0.0]
	for i in r.size():
		var id: String = r[i]
		pts.append(Airport.nodes[id].p); ids.append(id); rad.append(_corner_radius(r, i))
	for p in extra: pts.append(p); ids.append(""); rad.append(CORNER_R)
	var v := st.v
	st.goal = goal
	_set_path(ac, st, pts, ids, rad, keep)
	st.v = v
	ac.taxi_nodes = r.duplicate()
	_build_stops(ac, st)

func _corner_radius(r: Array, i: int) -> float:
	if i + 1 < r.size():
		var e: Dictionary = Airport.edges.get(r[i] + ">" + r[i + 1], {})
		if e.get("hs", 0) != 0 and Airport.nodes[r[i]].kind == "runway": return HS_R
	return CORNER_R

func clear_path(ac: Aircraft, st: Nav.AcState) -> void:
	st.path = PackedVector3Array(); st.cum = PackedFloat32Array(); st.vlim = PackedFloat32Array(); st.ids = []; st.node_s = PackedFloat32Array()
	st.stops = []; st.fillets = []; st.idx = 0; st.s = 0.0; st.fut = PackedVector3Array(); st.fut_s = PackedFloat32Array(); st.goal = ""; st.chain = []
	st.on_rwy = ""; st.block_s = INF; st.block_by = 0; st.cross_ok = {}
	ac.taxi_nodes = []; ac.taxi_path = PackedVector3Array(); ac.hold_short = []; ac.holding = false

## Same construction as Airport.smooth_path (straight lines joined by arcs), but straight-through nodes do not limit the arcs,
## each corner may have its own radius and the arcs are remembered.
func _set_path(ac: Aircraft, st: Nav.AcState, pts: Array, ids: Array, rad: Array, keep := PackedVector3Array()) -> void:
	var cp := [pts[0]]; var cr := [0.0]
	for i in range(1, pts.size() - 1):
		var a: Vector3 = cp[-1]; var b: Vector3 = pts[i]; var c: Vector3 = pts[i + 1]
		if a.distance_to(b) < 0.5: continue
		if absf(Units.turn(Units.bearing(a, b), Units.bearing(b, c))) < 1.0: continue
		cp.append(b); cr.append(rad[i])
	cp.append(pts[-1]); cr.append(0.0)
	var out := keep.duplicate()
	var arcs := [] # [first index, last index] in out
	out.append(cp[0])
	for i in range(1, cp.size() - 1):
		var a: Vector3 = cp[i - 1]; var b: Vector3 = cp[i]; var c: Vector3 = cp[i + 1]
		var u := (a - b).normalized(); var w := (c - b).normalized()
		var ang := acos(clampf(u.dot(w), -1.0, 1.0))
		var r: float = cr[i]
		var tl := r / tan(ang * 0.5)
		var la := a.distance_to(b); var lc := b.distance_to(c)
		var ta := la * (0.98 if i == 1 else 0.49); var tc := lc * (0.98 if i == cp.size() - 2 else 0.49)
		tl = minf(tl, minf(ta, tc)); r = tl * tan(ang * 0.5)
		var p0 := b + u * tl; var p1 := b + w * tl
		var ctr := b + (u + w).normalized() * (r / sin(ang * 0.5))
		var n := maxi(4, int(ceil((PI - ang) * r / 2.5)))
		_line(out, p0)
		var i0 := out.size() - 1
		var s0 := p0 - ctr; var s1 := p1 - ctr
		for k in range(1, n + 1): out.append(ctr + s0.slerp(s1, float(k) / n))
		arcs.append([i0, out.size() - 1])
	_line(out, cp[-1])
	st.path = out; ac.taxi_path = out
	var m := out.size()
	st.cum = PackedFloat32Array(); st.cum.resize(m); st.cum[0] = 0.0
	for i in range(1, m): st.cum[i] = st.cum[i - 1] + out[i].distance_to(out[i - 1])
	st.fillets = []
	if keep.size() > 1: st.fillets.append([0.0, st.cum[keep.size()]])
	for f in arcs: st.fillets.append([st.cum[f[0]], st.cum[f[1]]])
	st.s = 0.0; st.idx = 0; st.next_k = 0; st.at_stop = false; st.block_s = INF; st.block_by = 0; st.scan_t = 0.0
	# nodes -> arc length
	st.ids = ids.duplicate(); st.node_s = PackedFloat32Array(); st.node_s.resize(ids.size())
	var j := 0
	for k in ids.size():
		var bd := INF; var bj := j; var q: Vector3 = pts[k]
		for i in range(j, m):
			var d := out[i].distance_squared_to(q)
			if d < bd: bd = d; bj = i
			elif d > bd + 90000.0: break
		var bs := st.cum[bj]; var be := bd
		for i in [bj - 1, bj]: # nodes on straights lie between two samples
			if i < 0 or i + 1 >= m: continue
			var g := out[i + 1] - out[i]; var gl := g.length_squared()
			if gl < 0.0001: continue
			var f := clampf((q - out[i]).dot(g) / gl, 0.0, 1.0)
			var dq := (out[i] + g * f).distance_squared_to(q)
			if dq < be - 0.0001: be = dq; bs = st.cum[i] + (st.cum[i + 1] - st.cum[i]) * f
		st.node_s[k] = bs; j = bj
	_speed_profile(ac, st)

func _line(out: PackedVector3Array, to: Vector3) -> void:
	var from := out[-1]; var d := from.distance_to(to)
	if d < 0.02: return
	var m := maxi(1, int(ceil(d / 10.0)))
	for k in range(1, m + 1): out.append(from.lerp(to, float(k) / m))

func _speed_profile(_ac: Aircraft, st: Nav.AcState) -> void:
	var n := st.path.size()
	st.vlim = PackedFloat32Array(); st.vlim.resize(n)
	var base := (15.0 if st.light else 19.0) * KT
	for i in n: st.vlim[i] = base
	# slower on the apron, faster while leaving the runway
	for k in range(1, st.ids.size()):
		var a: String = st.ids[k - 1]; var b: String = st.ids[k]
		if b == "": continue
		var ka: String = Airport.nodes[a].kind if a != "" else "taxi"
		var kb: String = Airport.nodes[b].kind
		var v := base
		if kb == "stand": v = 8.0 * KT
		elif ka == "apron" or kb == "apron": v = 15.0 * KT
		elif (ka == "hold" and kb == "runway") or (ka == "runway" and kb == "hold"):
			v = 20.0 * KT
			if a != "" and Airport.edges.get(a + ">" + b, {}).get("hs", 0) != 0: v = 34.0 * KT
		elif a == "" and kb == "runway": v = 40.0 * KT
		if v == base: continue
		var s0 := st.node_s[k - 1]; var s1 := st.node_s[k]
		for i in n:
			if st.cum[i] >= s0 - 0.1 and st.cum[i] <= s1 + 0.1: st.vlim[i] = v
	# corners
	for f in st.fillets:
		var i0 := 0
		while i0 < n - 1 and st.cum[i0] < f[0] - 0.05: i0 += 1
		var i1 := i0
		while i1 < n - 1 and st.cum[i1] < f[1] - 0.05: i1 += 1
		if i1 <= i0 + 1: continue
		var turn := 0.0
		for i in range(i0 + 1, i1): turn += absf(Units.turn(Units.bearing(st.path[i - 1], st.path[i]), Units.bearing(st.path[i], st.path[i + 1])))
		var r: float = (f[1] - f[0]) / maxf(deg_to_rad(turn), 0.01)
		var v := clampf(sqrt((1.25 if r > 150.0 else 0.62) * r), 2.2, 20.0)
		for i in range(i0, i1 + 1): st.vlim[i] = minf(st.vlim[i], v)
	# into the stand at walking pace
	if not st.ids.is_empty() and st.ids[-1] != "" and Airport.nodes[st.ids[-1]].kind == "stand":
		var i := n - 1
		while i > 0 and st.cum[-1] - st.cum[i] < st.nose + 30.0: st.vlim[i] = minf(st.vlim[i], 2.6); i -= 1
	for i in range(n - 2, -1, -1):
		var ds := st.cum[i + 1] - st.cum[i]
		st.vlim[i] = minf(st.vlim[i], sqrt(st.vlim[i + 1] * st.vlim[i + 1] + 2.0 * 0.6 * ds))

# ================================================================== see and avoid
func _future(st: Nav.AcState, reach: float) -> void:
	st.fut = PackedVector3Array(); st.fut_s = PackedFloat32Array()
	var s := st.s
	while s < reach:
		st.fut.append(point_at(st, s)); st.fut_s.append(s); s += 9.0
	if reach > st.s + 1.0: st.fut.append(point_at(st, reach)); st.fut_s.append(reach)
	if st.fut.is_empty(): return
	var x0 := st.fut[0].x; var x1 := x0; var z0 := st.fut[0].z; var z1 := z0
	for p in st.fut: x0 = minf(x0, p.x); x1 = maxf(x1, p.x); z0 = minf(z0, p.z); z1 = maxf(z1, p.z)
	st.fut_box = Rect2(x0, z0, x1 - x0, z1 - z0)

func _scan(ac: Aircraft, st: Nav.AcState) -> void:
	st.block_s = INF; st.block_by = 0; st.block_v = 0.0; st.block_why = ""
	var P := Aircraft.Phase
	if st.at_stop and not st.hold_cmd and st.limit - st.s < 1.0:
		st.fut = PackedVector3Array(); st.fut_s = PackedFloat32Array(); return
	if st.hold_cmd: st.fut = PackedVector3Array(); st.fut_s = PackedFloat32Array(); return
	var lead := st.nose - st.guide
	var reach := minf(st.limit, st.s + 230.0)
	_future(st, reach)
	var nf := st.fut.size()
	if nf < 2: return
	var fwd := Units.dir(ac.heading)
	var my_r := st.half_span + 4.0
	var box := st.fut_box.grow(my_r)
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground: continue
		if o.phase == P.PARKED or o.phase == P.ARRIVED:
			if st.goal == "S" + o.stand and st.limit_kind == "stand" and Units.dist_h(o.pos, ac.pos) < 330.0: # somebody still on our stand: wait on the taxilane side
				_block(ac, st, maxf(st.s, st.cum[-1] - 150.0), o, 0.0, "stand")
			continue
		var dx := o.pos.x - ac.pos.x; var dz := o.pos.z - ac.pos.z
		var d2 := dx * dx + dz * dz
		if d2 > 230400.0: # 480 m
			continue
		var os: Nav.AcState = sim.state_of(o)
		if os == null: continue
		if o.phase == P.PUSHBACK and os.push_stage == 0: continue
		var body_hit := false; var against := false
		# ---- whatever the paths say: a wing or a nose that would touch in the next few metres stops everybody
		if d2 < 14400.0 and _would_touch(ac, st, o, os): _block(ac, st, st.s - 0.5, o, 0.0, "body"); continue
		# ---- somebody standing or rolling in our way
		if d2 < 90000.0:
			var od := Units.dir(o.heading); var ow := Vector3(-od.z, 0, od.x) * os.half_span
			var pts := [o.pos, o.pos + od * os.nose, o.pos - od * os.tail, o.pos + ow, o.pos - ow]
			for q: Vector3 in pts:
				if not box.has_point(Vector2(q.x, q.z)): continue
				if (q - ac.pos).dot(fwd) < 1.0 and Units.dist_h(q, ac.pos) < 60.0 and absf((q - ac.pos).dot(Vector3(-fwd.z, 0, fwd.x))) < my_r + 8.0: continue # abeam or behind the wing
				for k in nf:
					var p := st.fut[k]
					var ex := q.x - p.x; var ez := q.z - p.z
					if ex * ex + ez * ez > my_r * my_r: continue
					var t := (st.fut[k + 1] - p) if k + 1 < nf else (p - st.fut[k - 1])
					if ex * t.x + ez * t.z < -5.0 * t.length(): continue
					var along := od.dot(t.normalized())
					var sb := st.fut_s[k] - lead - 4.0
					if os.v < 0.5 and os.limit_kind != "entry" and not os.at_stop: sb = _before_connector(st, sb, lead) # do not plug the way out
					_block(ac, st, sb, o, maxf(0.0, along) * os.v if o.phase != P.PUSHBACK else 0.0, "body")
					body_hit = true; against = along < -0.3 and os.v > 0.3; break
		if body_hit and not against: continue      # one that comes towards us on our own taxiway: wait where it turns off, not nose to nose
		if o.phase == P.TAKEOFF_ROLL or o.phase == P.LANDING_ROLL or o.phase == P.CRASHED: continue
		# ---- both want the same taxiway in opposite directions
		if _head_on(ac, st, o, os): continue
		# ---- paths that cross or merge ahead
		if os.fut.size() > 1: _crossing(ac, st, o, os, lead)

## Nose, tail and wingtips over the next few metres against somebody else as it stands now. Only getting closer counts, so nobody freezes who is on the way out.
func _would_touch(ac: Aircraft, st: Nav.AcState, o: Aircraft, os: Nav.AcState) -> bool:
	var other := _outline(o.pos, Units.dir(o.heading), os); var now := _gap(_outline(ac.pos, Units.dir(ac.heading), st), other)
	if now > 60.0: return false
	var far := 5.0 + st.v * 1.2 + st.v * st.v / 1.6; var x := 4.0; var back := ac.pos
	while x < minf(far, 45.0) + 4.0:
		if st.s + x > st.limit + 1.0: break
		var g := point_at(st, st.s + x); var v := g - back; v.y = 0.0
		if v.length() > 0.5:
			v = v.normalized(); back = g - v * st.guide
			var d := _gap(_outline(back, v, st), other)
			if d < 3.5 and d < now - 0.3: return true
		x += 4.0
	return false

func _outline(p: Vector3, f: Vector3, s: Nav.AcState) -> Array:
	var c := Vector2(p.x, p.z); var u := Vector2(f.x, f.z); var w := Vector2(-u.y, u.x)
	return [c + u * s.nose, c - u * s.tail, c + w * s.half_span, c - w * s.half_span]

func _gap(a: Array, b: Array) -> float:
	var m := INF
	for i in [0, 2]: for j in [0, 2]:
		var r := Geometry2D.get_closest_points_between_segments(a[i], a[i + 1], b[j], b[j + 1]); m = minf(m, r[0].distance_to(r[1]))
	return m

## A place to wait that keeps a connector free: if `s` lies inside one that has not been entered yet, stop short of its first junction.
func _before_connector(st: Nav.AcState, s: float, lead: float) -> float:
	var k := st.ids.size() - 1; var first := -1
	while k > 0:
		if st.ids[k] != "" and st.ids[k - 1] != "" and st.node_s[k - 1] - 6.0 < s + lead + 4.0:
			if st.node_s[k] < st.s - 5.0: break
			if Airport.CONNECTORS.has(Airport.edges.get(st.ids[k - 1] + ">" + st.ids[k], {}).get("name", "")): first = k - 1
			elif first >= 0 or st.node_s[k] < s + lead + 4.0: break
		k -= 1
	if first < 0: return s
	var w := st.node_s[first] - lead - CORNER_R - 8.0
	return w if w > st.s + 2.0 and w < s else s

func _block(ac: Aircraft, st: Nav.AcState, s: float, o: Aircraft, v: float, why: String) -> void:
	if s < st.block_s: st.block_s = s; st.block_by = o.id; st.block_v = v; st.block_why = why

func _prio_class(o: Aircraft, os: Nav.AcState) -> int:
	if o.phase == Aircraft.Phase.PUSHBACK: return 3
	if os.on_rwy != "" : return 2
	return 1

## True when `ac` has to let `o` go first at a shared place. da/db: metres each still has to run to it (negative = already there).
func _yields(ac: Aircraft, st: Nav.AcState, o: Aircraft, os: Nav.AcState, da: float, db: float) -> bool:
	var key := "%d:%d" % [mini(ac.id, o.id), maxi(ac.id, o.id)]
	if ac.give_way_to == o.callsign: prio[key] = {"win": o.id, "t": sim.time}; return true
	if o.give_way_to == ac.callsign: prio[key] = {"win": ac.id, "t": sim.time}; return false
	if os.block_by == ac.id and os.block_why == "body": return false # it is waiting behind us, so somebody has to move
	var ca := _prio_class(ac, st); var cb := _prio_class(o, os)
	if ca != cb: return cb > ca
	if da <= 0.0 and db > 0.0: return false
	if db <= 0.0 and da > 0.0: return true
	if prio.has(key) and sim.time - prio[key].t < 4.0:
		prio[key].t = sim.time
		return prio[key].win == o.id
	var ta := da / maxf(st.v, 2.5); var tb := db / maxf(os.v, 2.5)
	if absf(ta - tb) < 3.0 and ac.is_arrival != o.is_arrival: ta += -4.0 if ac.is_arrival else 4.0
	var mine := ta < tb or (ta == tb and ac.id < o.id)
	prio[key] = {"win": ac.id if mine else o.id, "t": sim.time}
	return not mine

func _crossing(ac: Aircraft, st: Nav.AcState, o: Aircraft, os: Nav.AcState, lead: float) -> void:
	var r := st.half_span + os.half_span + 5.0; var r2 := r * r
	var ka := -1; var kb := 9999
	var ba := os.fut_box.grow(r); var bb := st.fut_box.grow(r)
	if not ba.intersects(st.fut_box, true): return
	# only the samples of each path that come near the box around the other one
	var qx := PackedFloat32Array(); var qz := PackedFloat32Array(); var qj := PackedInt32Array()
	for j in os.fut.size():
		var q := os.fut[j]
		if bb.has_point(Vector2(q.x, q.z)): qx.append(q.x); qz.append(q.z); qj.append(j)
	var nq := qx.size()
	if nq == 0: return
	for i in st.fut.size():
		var p := st.fut[i]
		if not ba.has_point(Vector2(p.x, p.z)): continue
		for j in nq:
			if qj[j] >= kb: break
			var ex := qx[j] - p.x; var ez := qz[j] - p.z
			if ex * ex + ez * ez < r2:
				if ka < 0: ka = i
				kb = qj[j]
				break
		if kb == 0: break
	if ka < 0: return
	# first sample of the other path that comes near ours (the loop above only saw the first hit per sample)
	var da := st.fut_s[ka] - st.s - lead
	var db := os.fut_s[kb] - os.s - (os.nose - os.guide)
	if not _yields(ac, st, o, os, da, db): return
	_block(ac, st, maxf(st.fut_s[ka] - lead - 5.0, st.s - 0.5), o, 0.0, "cross")

func _head_on(ac: Aircraft, st: Nav.AcState, o: Aircraft, os: Nav.AcState) -> bool:
	var other: Array = os.chain if not os.chain.is_empty() else os.ids
	var from := 0 if not os.chain.is_empty() else os.next_k
	if other.size() < 2 or st.ids.size() < 2: return false
	# first of our edges that the other one is going to use the other way round
	var k0 := -1; var j1 := -1
	for k in range(maxi(st.next_k, 1), st.ids.size()):
		if st.node_s[k - 1] - st.s > 700.0: break
		if st.ids[k] == "" or st.ids[k - 1] == "": continue
		var j := other.find(st.ids[k], maxi(from - 1, 0))
		if j >= 0 and j + 1 < other.size() and other[j + 1] == st.ids[k - 1] and (j + 1 >= from): k0 = k; j1 = j + 1; break
	if k0 < 0: return false
	if os.pull_to >= 0.0 and Units.dist_h(ac.pos, o.pos) < 470.0: # a tug is making room: stay where we are
		_block(ac, st, st.s - 0.5, o, 0.0, "tow"); return true
	var k1 := k0; var j0 := j1 - 1
	while k1 + 1 < st.ids.size() and j0 - 1 >= 0 and st.ids[k1 + 1] == other[j0 - 1]: k1 += 1; j0 -= 1
	var da := st.node_s[k0 - 1] - st.s - (st.nose - st.guide)
	var db := -1.0
	if os.chain.is_empty(): db = os.node_s[j0] - os.s - (os.nose - os.guide) if j0 < os.node_s.size() else -1.0
	if da > 260.0 and db > 0.0 and da > db: pass
	var y := false
	if not os.chain.is_empty(): y = da > 0.0
	else: y = _yields(ac, st, o, os, da, db)
	if not y: return false
	if da <= 0.0 and st.v < 0.1 and os.v < 0.1 and db > 0.0: return false
	_block(ac, st, maxf(st.node_s[k0 - 1] - (st.nose - st.guide) - os.half_span - 22.0, st.s - 0.5), o, 0.0, "head_on")
	return true

## Aircraft that all wait for each other. Called about once a second.
func check_deadlocks(dt: float) -> void:
	_dead_t += dt
	if _dead_t < 1.0: return
	var el := _dead_t; _dead_t = 0.0
	for k in prio.keys():
		if sim.time - prio[k].t > 20.0: prio.erase(k)
	for ac: Aircraft in sim.aircraft:
		if not ac.on_ground: continue
		var st: Nav.AcState = sim.state_of(ac)
		if st == null: continue
		if ac.give_way_to != "": _give_way_done(ac, st)
		if ac.request == &"STUCK" and st.v > 1.0 and st.pull_to < 0.0: sim.commands.unstuck(ac, st)
		if st.block_by == 0 or st.v > 0.05 or st.at_stop or st.hold_cmd:
			if st.stuck_called and st.pull_to < 0.0: sim.clear_alert("stuck%d" % ac.id)      # however it was solved
			st.stuck_t = 0.0; st.stuck_called = false; continue
		# follow who waits for whom
		var seen := {ac.id: true}; var cur := st.block_by; var loop := false
		for i in 12:
			if seen.has(cur): loop = cur == ac.id or seen.size() > 1; break
			seen[cur] = true
			var o: Aircraft = sim.by_id(cur)
			if o == null: break
			var os: Nav.AcState = sim.state_of(o)
			if os == null or os.v > 0.05 or os.at_stop or os.hold_cmd or os.block_by == 0: break
			cur = os.block_by
		if not loop: st.stuck_t = maxf(0.0, st.stuck_t - el); continue
		st.stuck_t += el
		if st.stuck_t > 14.0 and st.block_why in ["cross", "head_on"]:
			# courtesy alone is keeping both waiting: let this one go if nothing is physically in its way
			var key := "%d:%d" % [mini(ac.id, st.block_by), maxi(ac.id, st.block_by)]
			if ac.id < st.block_by: prio[key] = {"win": ac.id, "t": sim.time}
		if st.stuck_t > 25.0 and not st.stuck_called:
			st.stuck_called = true
			sim.commands.stuck(ac, st, sim.by_id(st.block_by))
		if st.stuck_t > 50.0 and not Game.is_player(&"GND"): # nobody does anything: the airport sends a tug to the one that is easier to move
			var o: Aircraft = sim.by_id(st.block_by); var os: Nav.AcState = sim.state_of(o) if o != null else null
			if os == null or os.pull_to >= 0.0: continue
			var mine: float = tow_plan(ac, st).get("cost", INF)
			if mine < INF and (os.block_by != ac.id or os.v > 0.1 or mine <= float(tow_plan(o, os).get("cost", INF))): tow_back(ac, st)

func _give_way_done(ac: Aircraft, st: Nav.AcState) -> void:
	var o: Aircraft = sim.find(ac.give_way_to)
	if o == null or not o.on_ground or o.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED, Aircraft.Phase.TAKEOFF_ROLL]: ac.give_way_to = ""; return
	var d := Units.dist_h(ac.pos, o.pos)
	var last: float = st.said.get("gw_min", INF)
	st.said["gw_min"] = minf(last, d)
	if d > last + 40.0 or (d > 500.0 and last < INF and d > last + 5.0): ac.give_way_to = ""; st.said.erase("gw_min")

## How a tug could get this aircraft out of the way of the one it is blocked by. {} when it cannot help, else
## {back: metres to pull, way: the route afterwards, yield: let the other one go first, cost}
func tow_plan(ac: Aircraft, st: Nav.AcState) -> Dictionary:
	var o: Aircraft = sim.by_id(st.block_by)
	if st.pull_to >= 0.0 or st.path.size() < 2 or o == null: return {}
	var os: Nav.AcState = sim.state_of(o)
	if os == null: return {}
	var ol: Array = os.chain if not os.chain.is_empty() else os.ids.slice(maxi(os.next_k - 1, 0))
	# junctions behind us, nearest first: on the way we came, then straight on along the taxiway we stand on
	var cand := []
	for k in range(mini(st.next_k, st.ids.size()) - 1, -1, -1):
		var id: String = st.ids[k]
		if id == "": continue
		if Airport.nodes[id].kind in ["runway", "hold", "stand"]: cand.append({}); break
		var p := point_at(st, st.node_s[k]); var q := point_at(st, minf(st.node_s[k] + 60.0, st.cum[-1]))
		cand.append({"id": id, "d": st.s - st.node_s[k], "h": Units.hdg_of(q - p)})
	if cand.is_empty() or not cand[-1].is_empty():
		var d := -Units.dir(Units.hdg_of(st.path[1] - st.path[0])); var p0 := st.path[0]
		var room := _room_behind(ac, st, 520.0)
		var more := []
		if room > 0.0:
			for id in Airport.nodes:
				var n: Dictionary = Airport.nodes[id]
				if n.kind in ["runway", "hold", "stand"] or absf(n.p.z - p0.z) > 2.0: continue
				var along: float = (n.p - p0).dot(d)
				if along > 1.0 and along < room: more.append({"id": id, "d": st.s + along, "h": Units.hdg_of(-d)})
			more.sort_custom(func(x, y): return x.d < y.d)
		cand.append_array(more)
	var limit := st.s + _room_behind(ac, st, 520.0) - st.guide - 1.0
	for x in st.stops: # never back onto a runway
		if x.done and x.kind == "cross": limit = minf(limit, st.s - x.s - st.nose - st.tail - 190.0)
	var best := {}
	for c in cand:
		if c.is_empty(): break
		var opts: Array = sim.commands.route_options(ac, st, st.goal, {"node": c.id, "heading": c.h})
		# let the other one turn off in front of us
		var i := ol.find(c.id)
		if i >= 0 and i + 1 < ol.size() and Airport.nodes.has(ol[i + 1]) and absf(Units.turn(c.h, Units.bearing(Airport.nodes[c.id].p, Airport.nodes[ol[i + 1]].p))) < 150.0 and not opts.is_empty():
			var need: float = maxf(c.d + os.half_span + st.nose - st.guide + 32.0, 25.0)
			if need < limit and need + 60.0 < best.get("cost", INF): best = {"back": need, "way": opts[0].value, "yield": true, "cost": need + 60.0}
		# or leave by that junction ourselves
		for x in opts:
			if x.value.size() < 2 or absf(Units.turn(c.h, Units.bearing(Airport.nodes[x.value[0]].p, Airport.nodes[x.value[1]].p))) < 20.0 or _meets(x.value, ol): continue
			var need: float = maxf(c.d + CORNER_R + 10.0, 25.0)
			if need < limit and need < best.get("cost", INF): best = {"back": need, "way": x.value, "yield": false, "cost": need}
			break
	return best

## Does this route use a stretch of the other list of nodes the opposite way?
func _meets(r: Array, ol: Array) -> bool:
	for i in range(1, r.size()):
		var j := ol.find(r[i])
		if j >= 0 and j + 1 < ol.size() and ol[j + 1] == r[i - 1]: return true
	return false

## A tug pulls the aircraft back along the line it came on, far enough to let the other one past.
func tow_back(ac: Aircraft, st: Nav.AcState) -> bool:
	if st.v > 0.1: return false
	var o: Aircraft = sim.by_id(st.block_by)
	if o != null and sim.state_of(o) != null and sim.state_of(o).pull_to >= 0.0: return false
	var plan := tow_plan(ac, st)
	if plan.is_empty(): return false
	var back: float = st.s - plan.back
	if back < st.guide + 1.0:
		var l: float = st.guide + 1.0 - back
		_extend_back(ac, st, l); back += l
	st.pull_to = back; ac.tags.tug = true; st.push_t = 0.0
	st.tow = {"way": plan.way, "to": o.callsign if plan.yield else ""}
	return true

## How far straight back the pavement goes (0 when it stands on a corner).
func _room_behind(ac: Aircraft, st: Nav.AcState, want: float) -> float:
	var p0 := st.path[0]; var d := Units.dir(Units.hdg_of(st.path[1] - p0)); var room := 0.0
	if absf(d.z) > 0.1: return 0.0
	while room < want:
		var q := p0 - d * (room + st.tail + 10.0)
		var ok := false
		for k in Airport.PARALLELS:
			var par: Array = Airport.PARALLELS[k]
			if absf(q.z - par[0]) < 2.0 and q.x > par[1] and q.x < par[2]: ok = true
		if not ok: break
		room += 10.0
	return room

func _extend_back(ac: Aircraft, st: Nav.AcState, l: float) -> void:
	var p0 := st.path[0]; var d := Units.dir(Units.hdg_of(st.path[1] - p0)); var n := int(ceilf(l / 10.0))
	var path := PackedVector3Array(); var cum := PackedFloat32Array(); var vl := PackedFloat32Array()
	for i in n: path.append(p0 - d * l * (1.0 - float(i) / n)); cum.append(l * float(i) / n); vl.append(5.0)
	for i in st.path.size(): path.append(st.path[i]); cum.append(st.cum[i] + l); vl.append(st.vlim[i])
	st.path = path; st.cum = cum; st.vlim = vl; ac.taxi_path = path
	for i in st.node_s.size(): st.node_s[i] += l
	for x in st.stops: x.s += l
	for f in st.fillets: f[0] += l; f[1] += l
	st.s += l; st.limit += l; st.idx += n; st.block_s += l; advance(st, 0.0)

## Somebody close behind an aircraft that is being pulled back.
func _behind(ac: Aircraft, st: Nav.AcState) -> bool:
	var f := Units.dir(ac.heading)
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground or o.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]: continue
		var v := o.pos - ac.pos; var along := -v.dot(f)
		if along < 0.0 or along > 170.0: continue
		var os: Nav.AcState = sim.state_of(o)
		var side := absf(v.x * -f.z + v.z * f.x)
		if side < st.half_span + os.half_span + 4.0 and along < st.tail + maxf(os.nose, os.half_span) + 22.0: return true
	return false

func _pull_back(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	st.push_t += dt
	ac.tags.tug = true
	if st.push_t < 6.0 or sim.vehicles_mod != null and not sim.vehicles_mod.tug_there(ac) and st.push_t < (240.0 if sim.vehicles_mod._has_tug(ac) else 90.0): return
	if _behind(ac, st): st.pull_to = maxf(st.pull_to, st.s - 0.3) # as far as there is room
	st.v = move_toward(st.v, minf(2.7, 0.2 + maxf(0.0, st.s - st.pull_to) * 0.4), 0.3 * dt)
	advance(st, -st.v * dt)
	var g := point_at(st, st.s); var m := point_at(st, st.s - st.guide)
	ac.pos = ac.pos.move_toward(m, st.v * dt * 1.4); ac.pos.y = 0.0
	ac.heading = fposmod(ac.heading + clampf(Units.turn(ac.heading, Units.bearing(ac.pos, g)), -6.0 * dt, 6.0 * dt), 360.0)
	ac.gs = st.v / KT; ac.ias = 0.0; ac.track = fposmod(ac.heading + 180.0, 360.0)
	if st.s - st.pull_to < 0.4:
		st.pull_to = -1.0; st.v = 0.0; st.a = 0.0; ac.gs = 0.0; ac.tags.tug = false; st.stuck_t = 0.0; st.stuck_called = false
		st.next_k = 0
		while st.next_k < st.node_s.size() and st.node_s[st.next_k] < st.s: st.next_k += 1
		ac.taxi_nodes = st.ids.slice(st.next_k).filter(func(x): return x != "")
		ac.track = ac.heading
		sim.commands.after_tow(ac, st)

# ================================================================== pushback
func begin_push(ac: Aircraft, st: Nav.AcState, face: String) -> void:
	ac.push_face = face; st.push_stage = 0; st.push_t = 0.0; st.push_s = 0.0; st.v = 0.0
	var hs := {"E": 1.0, "W": -1.0}
	var sg: float = hs[face]
	var r := clampf(st.gear_l * 1.55, 9.0, 40.0)
	var ramp := r * 0.7
	var lc := PI * 0.5 * r - ramp
	# integrate the turn backwards from the stand axis
	var ds := 0.5; var th := 0.0; var p := Vector3.ZERO
	var tp := [Vector3.ZERO]; var tt := [0.0]
	var total := lc + 2.0 * ramp; var x := 0.0
	ds = total / ceilf(total / 0.5) # equal steps: the tug's progress is counted in them
	while x < total - 0.001:
		var st_ := minf(ds, total - x); var xm := x + st_ * 0.5
		var k := 1.0 / r * clampf(minf(xm / ramp, (total - xm) / ramp), 0.0, 1.0)
		th = minf(th + k * st_, PI * 0.5)
		var h := 180.0 - sg * rad_to_deg(th - k * st_ * 0.5)
		p -= Units.dir(h) * st_; x += st_
		tp.append(p); tt.append(th)
	var kz: float = Airport.PARALLELS["K"][0]
	var straight := maxf(1.0, (ac.pos.z - kz) + p.z) # p.z is negative (north)
	st.push_pos = PackedVector3Array(); st.push_hdg = PackedFloat32Array()
	var n := maxi(1, roundi(straight / ds)); var o := ac.pos
	for i in n + 1: st.push_pos.append(o + Vector3(0, 0, -straight * float(i) / n)); st.push_hdg.append(180.0)
	var b := st.push_pos[-1]
	for i in range(1, tp.size()): st.push_pos.append(b + tp[i]); st.push_hdg.append(fposmod(180.0 - sg * rad_to_deg(tt[i]), 360.0))
	var hd := 90.0 if face == "E" else 270.0
	b = st.push_pos[-1]; b.z = kz; st.push_pos[-1] = b; st.push_hdg[-1] = hd
	for i in range(1, 9): st.push_pos.append(b - Units.dir(hd) * ds * i); st.push_hdg.append(hd)
	st.path = PackedVector3Array()
	# the taxilane ahead of it is spoken for as far as the first junction
	st.chain = []
	var kk := "K_S" + ac.stand
	if Airport.nodes.has(kk):
		st.chain = [kk]; var cur := kk
		for i in 14:
			var nx := ""
			for nb in Airport.adj[cur]:
				if nb.begins_with("K_") and absf(Units.turn(Units.bearing(Airport.nodes[cur].p, Airport.nodes[nb].p), hd)) < 5.0: nx = nb
			if nx == "": break
			st.chain.append(nx); cur = nx
			if Airport.nodes[nx].names.size() > 1: break
	sim.set_phase(ac, Aircraft.Phase.PUSHBACK)
	ac.lights.beacon = true; ac.holding = false; ac.tags.tug = true

func _push_blocker(ac: Aircraft, st: Nav.AcState) -> Aircraft:
	var n := st.push_pos.size()
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground or o.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED, Aircraft.Phase.CRASHED]: continue
		if absf(o.pos.x - ac.pos.x) > 520.0 or o.pos.z < -260.0: continue
		var os: Nav.AcState = sim.state_of(o)
		var r := st.half_span + os.half_span + 6.0
		if o.phase == Aircraft.Phase.PUSHBACK:
			if os.push_stage == 0: continue
			for i in range(0, n, 12):
				if Units.dist_h(st.push_pos[i], os.push_pos[-1]) < r + 8.0 or Units.dist_h(st.push_pos[i], o.pos) < r: return o
			continue
		for i in range(0, n, 12):
			if Units.dist_h(st.push_pos[i], o.pos) < maxf(r, os.nose + st.half_span + 10.0): return o
		if os.path.size() > 1 and not os.at_stop: # will it come past before the push is done?
			var s := os.s; var end := minf(os.limit, os.s + 330.0)
			while s < end:
				var q := point_at(os, s)
				if q.z > -130.0:
					for i in range(0, n, 14):
						if Units.dist_h(st.push_pos[i], q) < r: return o
				s += 22.0
	return null

func _push(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	st.push_t += dt
	ac.vs = 0.0; ac.pitch = 0.0; ac.bank = 0.0
	if st.push_stage == 0: # tug connects, crew looks behind
		ac.gs = 0.0; ac.holding = false
		if st.push_t > 7.0 and (sim.vehicles_mod == null or sim.vehicles_mod.tug_there(ac) or st.push_t > (300.0 if sim.vehicles_mod._has_tug(ac) else 120.0)):
			var b := _push_blocker(ac, st)
			if b == null: st.push_stage = 1; st.push_t = 0.0; ac.tags.erase("push_wait")
			else: ac.tags.push_wait = b.callsign; st.push_t = 5.0
		return
	var total := (st.push_pos.size() - 1) * 1.0
	if st.push_stage == 1:
		var left := total - st.push_s # in samples (about 0.5 m each)
		var vmax := 1.7 if st.light else 2.5
		var vt := minf(vmax, 0.12 + sqrt(maxf(0.0, left * 0.5) * 2.0 * 0.22))
		if st.hold_cmd: vt = 0.0
		st.v = move_toward(st.v, vt, (0.28 if vt > st.v else 0.4) * dt)
		if st.hold_cmd and st.v == 0.0: ac.holding = true; ac.gs = 0.0; return
		ac.holding = false
		var i := mini(int(st.push_s), st.push_pos.size() - 2)
		var seg := maxf(st.push_pos[i].distance_to(st.push_pos[i + 1]), 0.05)
		st.push_s = minf(total, st.push_s + st.v * dt / seg)
		i = mini(int(st.push_s), st.push_pos.size() - 2)
		var f := st.push_s - i
		var h0 := ac.heading
		ac.pos = st.push_pos[i].lerp(st.push_pos[i + 1], f)
		ac.heading = fposmod(st.push_hdg[i] + Units.turn(st.push_hdg[i], st.push_hdg[i + 1]) * f, 360.0)
		ac.track = fposmod(ac.heading + 180.0, 360.0); ac.gs = st.v / KT; ac.ias = 0.0
		var w := deg_to_rad(Units.turn(h0, ac.heading)) / maxf(dt, 0.0001)
		ac.steer = lerpf(ac.steer, clampf(-rad_to_deg(atan(w * st.gear_l / maxf(st.v, 0.3))), -60.0, 60.0), clampf(dt * 3.0, 0.0, 1.0))
		if st.push_s > total * 0.42: ac.engines_on = true
		if ac.engines_on: ac.thrust = move_toward(ac.thrust, 0.1, 0.006 * dt)
		if left < 0.3: st.push_stage = 2; st.push_t = 0.0; st.v = 0.0; ac.gs = 0.0; ac.track = ac.heading
		return
	if st.push_stage == 2: # brakes set, tug away, second engine
		ac.engines_on = true; ac.thrust = move_toward(ac.thrust, 0.1, 0.012 * dt); ac.steer = move_toward(ac.steer, 0.0, 8.0 * dt)
		if st.push_t > 9.0: ac.tags.tug = false
		if st.push_t > 14.0 + st.seed_f * 6.0:
			st.push_stage = 3; ac.holding = true; ac.lights.taxi = false; ac.flaps = maxf(ac.flaps, 0.0)
			sim.commands.push_done(ac, st)
		return
	ac.flaps = move_toward(ac.flaps, 0.35, 0.045 * dt)

# ================================================================== line-up and takeoff roll
## Adds the way onto the runway to the taxi path. The stop at the holding position disappears, a line-up stop takes its place.
func enter_runway(ac: Aircraft, st: Nav.AcState, rw: String) -> bool:
	var r: Dictionary = Airport.RWY[rw]
	for x in st.stops:
		if x.kind == "lineup" or x.kind == "rwy_end": return true
	var h := st.goal
	if not h.begins_with("H_"): return false
	var name_ := h.substr(2)
	if not Airport.EXITS.has(name_) or Airport.EXITS[name_].pair != r.pair: return false
	var d := Units.dir(r.hdg)
	var rn: Vector3 = Airport.nodes["R_" + name_].p
	var rest: Array = []
	for k in range(st.next_k, st.ids.size()):
		if st.ids[k] != "": rest.append(st.ids[k])
	if rest.is_empty(): rest = [h]
	rest.append("R_" + name_)
	var old := st.stops.duplicate()
	new_route(ac, st, rest, h, [rn + d * 500.0, r.end - d * 15.0])
	for x in st.stops: # crossings on the way there keep their state
		if x.kind == "entry": x.done = true
		for y in old:
			if y.node == x.node and y.kind == "cross": x.done = y.done
	var al := st.node_s[st.ids.find("R_" + name_)]
	for f in st.fillets:
		if f[0] <= al + 1.0 and f[1] >= al - 1.0: al = f[1]
	st.stops.append({"s": al + st.guide * 3.2 + 5.0, "kind": "lineup", "pair": r.pair, "node": "", "done": false})
	st.stops.append({"s": st.cum[-1] - 25.0, "kind": "rwy_end", "pair": r.pair, "node": "", "done": false})
	refresh_limit(ac, st)
	return true

func lineup_s(st: Nav.AcState) -> float:
	for x in st.stops:
		if x.kind == "lineup": return x.s
	return INF

func begin_takeoff(ac: Aircraft, st: Nav.AcState) -> void:
	st.spool = 0.15 if st.v < 1.0 else 0.4; st.roll_t = 0.0; st.rejecting = false; ac.holding = false; st.at_stop = false
	ac.lights.landing = true; ac.lights.strobe = true; ac.flaps = maxf(ac.flaps, 0.3); ac.spoilers = 0.0
	ac.tags.roll_time = sim.time
	sim.set_phase(ac, Aircraft.Phase.TAKEOFF_ROLL)

func _takeoff_roll(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	st.roll_t += dt
	var hdg: float = Airport.RWY[ac.assigned_runway].hdg if Airport.RWY.has(ac.assigned_runway) else ac.heading
	var hw: float = sim.wx.components(hdg).x
	var a := 0.0
	if st.rejecting:
		st.spool = move_toward(st.spool, 0.0, 0.8 * dt)
		ac.thrust = move_toward(ac.thrust, 0.55 if ac.reverse > 0.6 and st.v > 15.0 else 0.08, 0.5 * dt)
		ac.reverse = move_toward(ac.reverse, 1.0 if st.v > 18.0 else 0.0, 0.7 * dt); ac.spoilers = move_toward(ac.spoilers, 1.0, 1.3 * dt)
		a = -minf(2.9 * (1.0 - 0.25 * sim.wx.wetness), 0.6 + st.roll_t * 2.0)
		if st.v < 14.0: _vacate_after_reject(ac, st); return
	else:
		st.spool = move_toward(st.spool, 1.0, (0.34 if st.roll_t > 1.5 else 0.12) * dt)
		ac.thrust = move_toward(ac.thrust, 0.3 + 0.68 * st.spool, 0.5 * dt)
		a = sim.flight.takeoff_accel(ac, st)
		if ac.emergency == "engine" and ac.ias < 95.0: reject(ac, st, "engine failure")
		elif ac.ias < 95.0:
			st.scan_t -= dt
			if st.scan_t <= 0.0:
				st.scan_t = 0.5
				var see := clampf(sim.wx.rvr_ft * 0.3048 if sim.wx.rvr_ft < 5900.0 else 2400.0, 200.0, 2400.0)
				var o: Aircraft = sim.separation.on_runway_ahead(ac, see)
				if o != null and o.phase != Aircraft.Phase.TAKEOFF_ROLL: reject(ac, st, "traffic on the runway")
	st.a = move_toward(st.a, a, (3.5 if st.rejecting else 0.9) * dt)
	st.v = maxf(0.0, st.v + st.a * dt)
	advance(st, st.v * dt)
	_steer(ac, st, dt)
	ac.steer = 0.0; ac.gs = st.v / KT; ac.ias = maxf(ac.gs + hw * clampf(st.v / 8.0, 0.0, 1.0), 0.0); ac.track = ac.heading
	ac.lights.taxi = true
	if not st.rejecting:
		if ac.ias >= st.vr:
			ac.pitch = minf(ac.pitch + (3.0 if not st.heavy else 2.4) * dt, 11.0)
			if (ac.pitch > (7.6 if not st.light else 6.0) and ac.ias > st.vr + 2.0) or ac.pitch >= 10.5:
				sim.flight.lift_off(ac, st); return
		else: ac.pitch = move_toward(ac.pitch, 0.25, 0.4 * dt)
		if st.cum[-1] - st.s < 60.0: # out of runway
			ac.ias = maxf(ac.ias, st.vr); sim.flight.lift_off(ac, st)
	else: ac.pitch = move_toward(ac.pitch, -0.5, 0.8 * dt)

func reject(ac: Aircraft, st: Nav.AcState, why: String) -> void:
	st.rejecting = true; st.roll_t = 0.0; ac.cleared_takeoff = false; ac.luaw = false
	ac.tags.rejected = why
	sim.commands.rejected_takeoff(ac, st, why)

func _vacate_after_reject(ac: Aircraft, st: Nav.AcState) -> void:
	# rolls on to the next turn-off, stops clear of the runway and asks what to do
	var rw := ac.assigned_runway; var r: Dictionary = Airport.RWY[rw]
	var x: float = Airport.rwy_local(rw, ac.pos).x
	var pick := {}
	for e in Airport.EXITS:
		var d: Dictionary = Airport.EXITS[e]
		if d.pair != r.pair or (d.hs != 0 and d.hs != int(r.hdg)): continue
		var ex := absf(d.rx - r.thr.x)
		if ex < x + st.v * st.v / 1.6 + 70.0: continue
		if pick.is_empty() or ex < pick.dist: pick = {"name": e, "dist": ex, "runway_node": "R_" + e, "hold_node": "H_" + e, "taxi_node": d.par + "_" + e}
	if pick.is_empty(): st.v = move_toward(st.v, 0.0, 0.05); return
	st.rejecting = false
	sim.set_phase(ac, Aircraft.Phase.VACATING)
	_exit_path(ac, st, pick, r)

# ================================================================== landing roll
func begin_rollout(ac: Aircraft, st: Nav.AcState) -> void:
	st.roll_t = 0.0; st.cleared_rwy = false; st.cross_ok = {}; st.hold_cmd = false; st.a = -0.4; st.said.erase("vacated")
	ac.taxi_nodes = []
	var r: Dictionary = Airport.RWY[ac.approach_runway]
	st.path = PackedVector3Array(); st.v = maxf(st.v, 10.0)
	_choose_exit(ac, st, r, true)

func _dec_max(st: Nav.AcState) -> float:
	return st.dec * (1.0 - 0.27 * sim.wx.wetness)

func _exit_speed(e: Dictionary) -> float:
	return 19.0 if e.hs else 5.0

func _exit_start(e: Dictionary) -> float: # distance past the threshold where the turn-off begins
	return e.dist - (HS_R * tan(deg_to_rad(15.0)) if e.hs else CORNER_R) - 4.0

func _choose_exit(ac: Aircraft, st: Nav.AcState, r: Dictionary, force := false) -> void:
	var x: float = Airport.rwy_local(r.id, ac.pos).x + st.guide
	var x_brake := x + (st.v * 1.6 if st.roll_t < 1.5 else 0.0)
	var dm := _dec_max(st)
	var pick := {}
	var list: Array = Airport.exits(r.id)
	for e in list:
		var ve := _exit_speed(e)
		var room := _exit_start(e) - x_brake
		if room < 5.0: continue
		var need: float = (st.v * st.v - ve * ve) / (2.0 * room)
		if st.exit_pref == e.name and need <= dm * 1.05: pick = e; break
		if pick.is_empty() and need <= dm * 0.95: pick = e
		if not pick.is_empty() and st.exit_pref == "": break
	if pick.is_empty(): pick = list[-1]
	if st.exit_pref != "" and pick.name != st.exit_pref: sim.commands.call_in(ac, st, &"POSITION", {"text": "we can't make %s" % st.exit_pref}); st.exit_pref = ""      # a wet runway, or a long touchdown
	if not force and st.exit.get("name", "") == pick.name: return
	st.exit = pick
	_exit_path(ac, st, pick, r)

## Runway centreline -> exit -> onwards. Aircraft that must cross the other runway carry on to its holding position by themselves.
func _exit_path(ac: Aircraft, st: Nav.AcState, e: Dictionary, r: Dictionary) -> void:
	var v := st.v
	st.path = PackedVector3Array()
	var d := Units.dir(r.hdg)
	var g := ac.pos + Units.dir(ac.heading) * st.guide
	var gx: float = Airport.rwy_local(r.id, g).x
	var pts := [g]; var ids := [""]; var rad := [0.0]
	var ex: float = Airport.rwy_local(r.id, Airport.nodes[e.runway_node].p).x
	if ex - gx > 330.0:
		pts.append(r.thr + d * (gx + 180.0)); ids.append(""); rad.append(2500.0)
	var route := [e.runway_node, e.hold_node, e.taxi_node]
	var goal: String = e.taxi_node
	if ac.is_arrival and Airport.stands.has(ac.stand):
		var h := Units.bearing(Airport.nodes[e.hold_node].p, Airport.nodes[e.taxi_node].p)
		var on: Array = Airport.route(e.taxi_node, "S" + ac.stand, {"heading": h})
		if not Airport.route_crossings(on).is_empty():
			var last := 0
			for i in on.size():
				if Airport.nodes[on[i]].kind == "runway": last = i
			route.append_array(on.slice(1, mini(last + 3, on.size()))) # across to the parallel taxiway on the terminal side
			goal = route[-1]
	for i in route.size():
		pts.append(Airport.nodes[route[i]].p); ids.append(route[i]); rad.append(_corner_radius(route, i))
	_set_path(ac, st, pts, ids, rad)
	st.v = v; st.goal = goal; ac.taxi_nodes = route.duplicate()
	_build_stops(ac, st)
	add_clear_stop(ac, st)

## Without further clearance an aircraft stops as soon as its tail is behind the holding position.
func add_clear_stop(ac: Aircraft, st: Nav.AcState) -> void:
	var k := -1
	for i in range(1, st.ids.size()):
		if st.ids[i] == "" or st.ids[i - 1] == "": continue
		if Airport.nodes[st.ids[i]].kind == "hold" and Airport.nodes[st.ids[i - 1]].kind == "runway": k = i
	if k < 0: return
	var want := st.node_s[k] + st.tail + st.guide + 4.0
	var end := st.cum[-1] - (st.nose - st.guide) - 12.5
	if want < end - 25.0: want = minf(want + 14.0, end)
	st.stops.append({"s": minf(want, st.cum[-1]), "kind": "clear", "pair": "", "node": st.ids[k], "done": false})
	refresh_limit(ac, st)

func _landing_roll(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	st.roll_t += dt
	var r: Dictionary = Airport.RWY[ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway]
	var dm := _dec_max(st)
	var ve := _exit_speed(st.exit)
	var room: float = _exit_start(st.exit) - (Airport.rwy_local(r.id, ac.pos).x + st.guide)
	var need: float = (st.v * st.v - ve * ve) / (2.0 * maxf(room, 1.0))
	if room > 40.0 and need > dm * 1.12 and st.exit.name != Airport.exits(r.id)[-1].name:
		_choose_exit(ac, st, r); ve = _exit_speed(st.exit)
		room = _exit_start(st.exit) - (Airport.rwy_local(r.id, ac.pos).x + st.guide)
		need = (st.v * st.v - ve * ve) / (2.0 * maxf(room, 1.0))
	var a := -0.35
	if st.roll_t > 1.4:
		if st.v > 34.0: a = -clampf(need * 1.03, minf(1.0, dm), dm * 1.15)
		elif need > 0.75 or st.a < -0.7 and need > 0.45: a = -minf(need * 1.04, 3.0)
		else: a = 0.0 if st.v < 31.0 else -0.4 # let it roll to the turn-off instead of dawdling there
	# someone still on the runway ahead: stand on the brakes
	var o: Aircraft = sim.separation.on_runway_ahead(ac, 60.0 + st.v * st.v / 3.0)
	if o != null: a = -3.1 * (1.0 - 0.25 * sim.wx.wetness)
	st.a = move_toward(st.a, a, 2.2 * dt)
	st.v = maxf(0.0 if o != null else 2.0, st.v + st.a * dt)
	advance(st, st.v * dt)
	_steer(ac, st, dt)
	var hw: float = sim.wx.components(r.hdg).x
	ac.steer = 0.0; ac.gs = st.v / KT; ac.ias = maxf(ac.gs + hw * clampf(st.v / 8.0, 0.0, 1.0), 0.0); ac.track = ac.heading; ac.vs = 0.0
	ac.bank = move_toward(ac.bank, 0.0, 6.0 * dt)
	if st.roll_t > 1.1: ac.pitch = move_toward(ac.pitch, -0.35 if st.a < -1.0 else 0.0, 1.9 * dt)
	if not st.light: ac.spoilers = move_toward(ac.spoilers, 1.0 if st.v > 16.0 else 0.0, 1.4 * dt)
	var rv := st.roll_t > 1.6 and st.v > 33.0 and not st.light and st.jet
	ac.reverse = move_toward(ac.reverse, 1.0 if rv else 0.0, 0.75 * dt)
	ac.thrust = move_toward(ac.thrust, 0.6 if rv and ac.reverse > 0.8 else 0.1, 0.35 * dt)
	ac.lights.taxi = true
	if room <= 0.5 or st.s >= st.cum[-1] - 1.0:
		sim.set_phase(ac, Aircraft.Phase.VACATING); st.scan_t = 0.0

# ================================================================== runway occupancy of one aircraft
func _touching_runway(ac: Aircraft, st: Nav.AcState) -> void:
	var was := st.on_rwy
	var f := Units.dir(ac.heading)
	var n := ac.pos + f * st.nose; var t := ac.pos - f * st.tail
	var now := ""
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]
		if n.x < q.x0 - 60.0 and t.x < q.x0 - 60.0 or n.x > q.x1 + 60.0 and t.x > q.x1 + 60.0: continue
		var dn: float = n.z - q.z; var dt_: float = t.z - q.z
		if absf(dn) < RWY_CLEAR or absf(dt_) < RWY_CLEAR or dn * dt_ < 0.0: now = k; break
	st.on_rwy = now
	if was != "" and now == "": sim.commands.left_runway(ac, st, was)
	elif now != "" and was == "": sim.commands.entered_runway(ac, st, now)
