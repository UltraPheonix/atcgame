class_name RoadLife
extends Node3D
## Traffic on the service roads that no flight asked for: baggage trains, vans, catering, buses, a patrol car, and people in vests on foot.
## Only for the eye: Sim.vehicles does not know them and never waits for them; they see planes, the vehicles of the simulation and each other, and give way.
## A round: up a lane between two stands (a stop there), along the road behind the tails, down another lane (a stop), along the road at the terminal.

const Vis = preload("res://vehicles/ground_vehicle.gd")
const HEAD := GroundVehicles.ROAD_Z
const TAIL := -30.5
const HALF := GroundVehicles.HALF_LANE
const X0 := -600.0                    ## both roads run behind and before all gates between these
const X1 := 622.0
## [kind, carts, metres a second, paint or null]
const FLEET := [["baggage", 3, 6.0, null], ["baggage", 2, 6.0, null], ["ops", 0, 8.0, Color(.80, .81, .80)], ["catering", 0, 7.0, null], ["bus", 0, 7.5, null], ["baggage", 3, 6.2, Color(.70, .13, .08)],
	["ops", 0, 8.0, Color(.78, .50, .05)], ["fuel", 0, 6.5, null], ["tug", 0, 6.5, null], ["baggage", 2, 6.0, null], ["catering", 0, 7.0, Color(.12, .30, .22)], ["ops", 0, 8.5, Color(.10, .20, .42)],
	["belt", 0, 5.5, null], ["bus", 0, 7.5, null], ["stairs", 0, 5.5, null], ["ops", 0, 8.0, Color(.80, .81, .80)], ["baggage", 1, 6.4, null]]
const WALKERS := 12
const ROOM := 2.9                     ## metres from middle to middle of two vehicles that pass each other
const EDGE := 1.9                     ## as far as that there is still asphalt under the wheels
const PATROL := 720.0                 ## seconds between two rounds of the patrol car

class Car:
	var vis: Vis
	var kind := ""
	var cruise := 7.0
	var path := PackedVector3Array()
	var at := PackedFloat32Array()     # metres from the start of the path to each of its points
	var s := 0.0
	var i := 0
	var v := 0.0
	var h := 0.0
	var stops: Array = []              # [metres, seconds]
	var wait := 0.0
	var stuck := 0.0
	var ghost := 0.0
	var lanes: Array = []              # x of the lanes it has reserved
	var patrol := false
	var want := 0.0                    # the speed it has decided on, and
	var due := 0.0                     # s since it last looked around
	var late := 0.0                    # s since it last moved
	var side := 0.0                    # metres to the right of its line, to let another one pass, and
	var over := 0.0                    # where it wants to be
	var clear_at := 0.0                # metres after which the first of its lanes is free again
	var road := HEAD
	var tail := 0.0                    # metres to its last cart

class Walker:
	var vis: Vis
	var pos := Vector3.ZERO
	var goal := Vector3.ZERO
	var h := 0.0
	var phase := 0.0
	var wait := 0.0
	var sp := 0.0

var boss: Node3D                      ## vehicles/ground_vehicles.gd
var cars: Array[Car] = []
var walkers: Array[Walker] = []
var lanes: Array = []
var rng := RandomNumberGenerator.new()
var _tracks := {}                     ## aircraft id -> [Sim.time, places, headings] of the next seconds
const AHEAD := 12

func clear() -> void:
	for c in cars: c.vis.queue_free()
	for w in walkers: w.vis.queue_free()
	cars.clear(); walkers.clear(); lanes.clear()

func start() -> void:
	clear(); rng.seed = hash("roads") + int(Sim.cfg.get("seed", 1)); var xs := []
	for id in Airport.stands: if Airport.stands[id].x > X0 - 30.0 and Airport.stands[id].x < X1 + 30.0: xs.append(Airport.stands[id].x)
	xs.sort()
	for i in xs.size() - 1:
		var gap: float = xs[i + 1] - xs[i]
		if gap < 100.0: lanes.append((xs[i] + xs[i + 1]) * .5)
		else: lanes.append(xs[i] + 40.0); lanes.append(xs[i + 1] - 40.0)
	if lanes.size() < 4: return
	var n := FLEET.size() if Settings.quality() > 0 else 9
	for i in n + 1:
		var c := Car.new(); var f: Array = FLEET[i % FLEET.size()] if i < n else ["follow", 0, 9.0, null]
		c.patrol = i == n; c.kind = f[0]; c.tail = 3.4 * f[1]; c.cruise = f[2]; c.vis = Vis.new(); c.vis.setup(f[0], f[1], "dolly" if i % 4 == 0 else "cart"); c.vis.name = "Road_%s_%d" % [f[0], i]; if f[3] != null: c.vis.paint(f[3])
		add_child(c.vis); cars.append(c)
		if c.patrol: _round(c)
		else: _plan(c, lanes[rng.randi() % lanes.size()])
		c.s = c.at[-1] * rng.randf_range(.02, .85); c.stops = c.stops.filter(func(q): return q[0] > c.s); _put(c, 0.0, true); if f[1] > 0: c.vis.reset_trailers(c.h)
	for i in WALKERS if Settings.quality() > 0 else 5:
		var w := Walker.new(); w.vis = Vis.new(); w.vis.setup("person"); w.vis.name = "Walker%d" % i; add_child(w.vis); walkers.append(w); w.pos = _spot(Vector3.INF); w.goal = _spot(w.pos); w.h = rng.randf() * 360.0; w.wait = rng.randf() * 20.0; w.phase = rng.randf() * TAU

# ------------------------------------------------------------------ where to
func _busy(l: float) -> bool:
	if cars.any(func(c: Car) -> bool: return c.lanes.has(l)): return true
	return Sim.vehicles.any(func(o) -> bool: return absf(o.pos.x - l) < 4.0 and o.pos.z > TAIL and o.pos.z < HEAD - 3.0)

func _pick(from: float, least: float) -> float:
	for k in 14:
		var l: float = lanes[rng.randi() % lanes.size()]
		if absf(l - from) >= least and absf(l - from) < 520.0 and not _busy(l): return l
	return lanes[0] if absf(from - lanes[0]) > absf(from - lanes[-1]) else lanes[-1]

static func _z(road: float, dx: float) -> float: return road + (HALF if dx > 0.0 else -HALF)      # on the right

## The next round, from the end of the last one on the road at the terminal (or, at the start of a shift, from lane x).
func _plan(c: Car, x: float) -> void:
	c.lanes = []; var a := _pick(x, 60.0); c.lanes.append(a); var b := _pick(a, 80.0); c.lanes.append(b); var e := b + signf(rng.randf() - .5) * 24.0; e = clampf(e, X0, X1)
	var up := rng.randf_range(28.0, 45.0); var down := rng.randf_range(4.0, 34.0); var side := 3.4
	var p := [Vector3(x, 0, _z(HEAD, a - x)) if c.path.is_empty() else c.path[-1]]
	p.append(Vector3(a, 0, _z(HEAD, a - x))); p.append(Vector3(a, 0, up)); p.append(Vector3(a, 0, _z(TAIL, b - a))); p.append(Vector3(b, 0, _z(TAIL, b - a))); p.append(Vector3(b, 0, down)); p.append(Vector3(b, 0, _z(HEAD, e - b))); p.append(Vector3(e, 0, _z(HEAD, e - b)))
	_take(c, p); c.clear_at = _metres(c, Vector3(a, 0, TAIL)) + 12.0; c.stops = [[_metres(c, Vector3(a, 0, up)), rng.randf_range(10.0, 40.0)], [_metres(c, Vector3(b, 0, down)), rng.randf_range(10.0, 40.0)]]

## The patrol car: the whole length behind the tails, back along the terminal, then a break beside the fire station.
func _round(c: Car) -> void:
	c.lanes = []; var a: float = lanes[0]; var b: float = lanes[-1]
	_take(c, [Vector3(-760, 0, 44), Vector3(-760, 0, HEAD + HALF), Vector3(a, 0, HEAD + HALF), Vector3(a, 0, TAIL + HALF), Vector3(b, 0, TAIL + HALF), Vector3(b, 0, HEAD - HALF), Vector3(-748, 0, HEAD - HALF), Vector3(-748, 0, 44), Vector3(-760, 0, 40)])
	c.stops = [[c.at[-1] - 1.0, maxf(PATROL - c.at[-1] / c.cruise, 60.0)]]

func _take(c: Car, pts: Array) -> void:
	c.path = Airport.smooth_path(pts, 7.5); c.at.resize(c.path.size()); c.s = 0.0; c.i = 0; c.at[0] = 0.0
	for k in range(1, c.path.size()): c.at[k] = c.at[k - 1] + c.path[k].distance_to(c.path[k - 1])

func _metres(c: Car, p: Vector3) -> float:
	var best := INF; var out := 0.0
	for k in c.path.size() - 1:
		var q := Geometry3D.get_closest_point_to_segment(p, c.path[k], c.path[k + 1]); var d := q.distance_to(p)
		if d < best: best = d; out = c.at[k] + q.distance_to(c.path[k])
	return out

# ------------------------------------------------------------------ driving
func update(dt: float) -> void:
	if cars.is_empty() and not lanes.is_empty(): return
	if _tracks.size() > 60: _tracks.clear()
	for c in cars: _drive(c, dt)
	for w in walkers: _stroll(w, dt)

func _point(c: Car, s: float) -> Vector3:
	var k := clampi(c.i, 0, c.path.size() - 2)
	while k < c.path.size() - 2 and c.at[k + 1] < s: k += 1
	var len_ := c.at[k + 1] - c.at[k]; return c.path[k].lerp(c.path[k + 1], clampf((s - c.at[k]) / maxf(len_, .001), 0.0, 1.0))

func _drive(c: Car, dt: float) -> void:
	c.late += dt; var every: int = 6 if not c.vis.visible else (8 if c.v <= 0.0 and c.want <= 0.0 else boss._pace(c.vis, maxf(c.v, 1.0), 6) if boss.layer.seen(c.vis.pos, 45.0) else 8)      # nobody sees the difference
	if every > 1 and boss._rest(c.vis.get_instance_id(), c.vis.pos, every): boss._glow(c.vis, c.v > .3 or c.wait <= 0.0, c.kind, c.vis.get_index()); return
	dt = c.late; c.late = 0.0; c.due += dt
	if c.due > 0.1: _decide(c, c.due); c.due = 0.0            # ten times a second is quick for a driver
	if dt > 0.0:
		c.v = move_toward(c.v, c.want, dt * (3.6 if c.want < c.v else 1.3)); c.s += c.v * dt
		while c.i < c.path.size() - 2 and c.at[c.i + 1] < c.s: c.i += 1
		if c.s >= c.at[-1] - .05: _round(c) if c.patrol else _plan(c, c.path[-1].x)
	_put(c, dt, false)

func _decide(c: Car, dt: float) -> void:
		var want := c.cruise; var here := _point(c, c.s); var bend := absf(Units.turn(c.h, Units.bearing(_point(c, c.s + 7.0), _point(c, c.s + 9.0))))
		if bend > 12.0: want = minf(want, 3.6)
		if not c.stops.is_empty():
			var left: float = c.stops[0][0] - c.s; want = minf(want, sqrt(2.0 * 1.1 * maxf(left, 0.0)) + .25)
			if left < .3: c.wait = c.stops[0][1]; c.stops.pop_front()
		var plane := _plane(c, here); var way := _in_way(here); var stop := false
		if plane or way:      # its wing at least comes over here: drive on or wait, whatever keeps clear of it
			stop = _meets(c, here, true) and not _meets(c, here, false); if not stop and not way: way = _meets(c, here, false)
		if stop: want = 0.0
		elif way: c.wait = 0.0; want = maxf(want, 7.0)
		elif c.wait > 0.0: c.wait -= dt; want = 0.0
		elif c.ghost > 0.0 and not plane: c.ghost -= dt      # through another car that waits for us in its turn, never through a plane
		elif plane or _blocked(c, here): want = 0.0; c.stuck += dt; if c.stuck > 45.0: c.stuck = 0.0; c.ghost = 5.0
		else: c.stuck = maxf(c.stuck - dt * .5, 0.0)
		for o in Sim.vehicles: # they do not see us: a faster one behind pushes us along
			if o.speed > 1.0 and absf(o.pos.x - here.x) < 16.0 and absf(o.pos.z - here.z) < 16.0 and absf(Units.turn(o.heading, c.h)) < 50.0:
				var r: Vector3 = here - o.pos; if r.dot(Units.dir(o.heading)) > 0.0 and c.wait <= 0.0: want = maxf(want, o.speed + .6)
		c.over = 0.0
		for o in Sim.vehicles: # they keep to their line: whoever meets one moves over, or drives on when it stands in its way
			if o.speed < 1.0: continue
			var f := Units.dir(c.h); var r: Vector3 = o.pos - here; r.y = 0.0; var along := r.dot(f); var right := Units.dir(c.h + 90.0); var lat := r.dot(right); var turn := absf(Units.turn(o.heading, c.h))
			if absf(lat) > ROOM or absf(along) > 26.0 or turn > 40.0 and turn < 140.0: continue
			if along > 4.0 and turn < 40.0 or along < -4.0 and turn > 140.0: continue               # in front of us and on its way, or already past
			c.over = clampf(lat - ROOM if lat > 0.3 else lat + ROOM, -EDGE, EDGE); if turn < 40.0 and c.wait > 0.0: c.wait = 0.0
			if c.v < 1.5 and not way: want = maxf(want, 1.6)
		c.want = 0.0 if stop or plane and not way else want
		if c.lanes.size() == 2 and c.s > c.clear_at: c.lanes.pop_front()

func _put(c: Car, dt: float, jump: bool) -> void:
	c.side = move_toward(c.side, c.over, dt * minf(1.8, c.v * 0.7)) if not jump else 0.0
	var p := _point(c, c.s) + Units.dir(c.h + 90.0) * c.side; var wb: float = Vis.WHEELBASE.get(c.kind, 2.8); var back := _point(c, maxf(c.s - .1, 0.0)); var ahead := _point(c, c.s + wb * .8); var want := Units.bearing(back, ahead) if back.distance_to(ahead) > .4 else c.h
	c.h = want if jump else fposmod(c.h + Units.turn(c.h, want) * (1.0 - exp(-dt * 6.0)), 360.0)
	c.vis.place(p, c.h, dt); boss._look(c.vis, p)
	if not c.vis.visible: return
	var n: float = boss.layer.night; var on := c.v > .3 or c.wait <= 0.0; c.vis.lamps((1.0 if n > .15 else 0.0) * float(on), n * .4 * float(on) + c.vis.braking * .8, boss._flash(c.kind, c.vis.get_index()) if on else 0.0, n * .3)
	boss._glow(c.vis, on, c.kind, c.vis.get_index())

## The way of a plane that will turn in to its stand in a moment: across the road behind the tails and up to the building.
func _turns_in(a: Aircraft, p: Vector3) -> bool:
	if a.phase != Aircraft.Phase.TAXI_IN or a.gs < 1.0 or not Airport.stands.has(a.stand): return false
	var x: float = Airport.stands[a.stand].x; return absf(p.x - x) < a.perf().span * 0.5 + 5.0 and p.z > TAIL - 14.0 and p.z < HEAD - 6.0 and Vector2(a.pos.x - x, a.pos.z - TAIL).length() < 110.0

## Already where a plane is about to roll, or to be pushed: then out of there, not stop.
func _in_way(p: Vector3) -> bool:
	for a in Sim.aircraft:
		var pushed: bool = a.phase == Aircraft.Phase.PUSHBACK
		if not a.on_ground or (a.gs < 1.0 and not pushed): continue
		if _turns_in(a, p): return true
		var r: Vector3 = p - a.pos; r.y = 0.0; var f := Units.dir(a.heading) * (-1.0 if pushed else 1.0); var before := r.dot(f)
		if before > 0.0 and before < 90.0 and (r - f * before).length() < a.perf().span * 0.5 + 5.0: return true
	return false

## Where a plane will be in the next seconds, one second apart: the ground movement knows its line, and so the wide swing of its nose in a bend.
func _track(a: Aircraft) -> Array:
	var k: Array = _tracks.get(a.id, []); if not k.is_empty() and absf(Sim.time - k[0]) < 0.4: return k
	var ps := PackedVector3Array([a.pos]); var hs := PackedFloat32Array([a.heading]); var st: Variant = Sim.state_of(a); var p := a.pos; var h := a.heading
	if st != null and a.phase == Aircraft.Phase.PUSHBACK and st.push_pos.size() > 1:
		for t in AHEAD: var at := mini(int(st.push_s + 2.0 * maxf(st.v, 1.5) * (t + 1)), st.push_pos.size() - 1); ps.append(st.push_pos[at]); hs.append(st.push_hdg[at])
	elif st != null and st.path.size() > 1:
		var g: Vector3 = Sim.ground.point_at(st, st.s); var arm := Vector2(g.x - p.x, g.z - p.z).length()
		for t in AHEAD:
			g = Sim.ground.point_at(st, st.s + st.v * (t + 1)); var d := g - p; d.y = 0.0; if d.length() > arm and d.length() > 0.5: h = Units.hdg_of(d); p = g - d.normalized() * arm
			ps.append(p); hs.append(h)
	k = [Sim.time, ps, hs]; _tracks[a.id] = k; return k

## Does it get under the body of a plane, or in front of it, in the next seconds, when it drives on (or stops where it is)?
func _meets(c: Car, here: Vector3, on: bool) -> bool:
	for a in Sim.aircraft:
		if not a.on_ground or a.gs < 1.0 and a.phase != Aircraft.Phase.PUSHBACK or absf(a.pos.x - here.x) > 100.0 or absf(a.pos.z - here.z) > 100.0: continue
		var k := _track(a); var ps: PackedVector3Array = k[1]; var hs: PackedFloat32Array = k[2]; var nose: float = a.perf().nose; var tail: float = nose - a.perf().len; var body: float = a.perf().fus_d * 0.5 + 2.5
		for t in ps.size():
			var up := minf(t, maxf(7.0 - c.v, 0.0) / 1.3); var m: float = c.v * up + 0.65 * up * up + maxf(c.v, 7.0) * (t - up) if on else (c.v * c.v / 7.2 if t * 3.6 > c.v else c.v * t - 1.8 * t * t)
			var f := Units.dir(hs[t])
			for back in [0.0, c.tail]:
				var r := _point(c, c.s + m - back) - ps[t]; var along := r.x * f.x + r.z * f.z
				if absf(r.x * f.z - r.z * f.x) < body and along < nose + 3.0 and along > tail - 3.0: return true
	return false

func _plane(c: Car, p: Vector3) -> bool:
	var d := Units.dir(c.h); var look := 16.0 + c.v * 2.0
	for a in Sim.aircraft: # planes on the move come first, a big one long before it is there
		if not a.on_ground or a.gs < 1.0 and a.phase != Aircraft.Phase.PUSHBACK: continue
		var r: Vector3 = a.pos - p; r.y = 0.0; var reach: float = a.perf().span * .5 + 9.0
		if _turns_in(a, p + d * minf(look, 24.0)): return true
		if r.length() > 70.0 + reach: continue
		var ahead := r.dot(d); if ahead > -2.0 and ahead < look + reach and (r - d * ahead).length() < reach: return true
	return false

func _blocked(c: Car, p: Vector3) -> bool:
	var d := Units.dir(c.h)
	for o in Sim.vehicles:
		if o.speed > .1 and _near(o.pos, o.heading, p, d, c.h): return true
	for o in cars:
		if o != c and _near(o.vis.pos, o.h, p, d, c.h) and (o.v > .1 or o.get_instance_id() < c.get_instance_id()): return true
	return false

static func _near(q: Vector3, qh: float, p: Vector3, d: Vector3, h: float) -> bool:
	var r := q - p; if absf(r.x) > 18.0 or absf(r.z) > 18.0: return false
	var ahead := r.dot(d); var side := (r - d * ahead).length(); var turn := absf(Units.turn(qh, h))
	return ahead > .5 and ahead < 15.0 and side < (2.2 if turn < 60.0 or turn > 120.0 else 6.0)

# ------------------------------------------------------------------ on foot
## A place at the edge of the road in front of an occupied stand, or beside the nose.
func _spot(near: Vector3) -> Vector3:
	var best := Vector3(rng.randf_range(X0, X1), 0, 52.0)
	for k in 12:
		var id: String = Airport.stands.keys()[rng.randi() % Airport.stands.size()]; var st: Dictionary = Airport.stands[id]
		if st.x < X0 or st.x > X1 or (near != Vector3.INF and absf(st.x - near.x) > 95.0) or not boss.dressed.has(id) and LongStay.on(id).is_empty() and k < 9: continue
		var g: float = [-9.5, 7.5, -7.0, 10.5][rng.randi() % 4]; return Vector3(st.x + g + rng.randf_range(-1.5, 1.5), 0, rng.randf_range(46.5, 52.4))
	return best

func _stroll(w: Walker, dt: float) -> void:
	var v := w.goal - w.pos; v.y = 0.0; var dist := v.length(); var sp := 0.0
	if w.wait > 0.0:
		w.wait -= dt
		if w.sp < .01 and boss._rest(w.vis.get_instance_id(), w.pos): return
	elif dist < .3: w.wait = rng.randf_range(12.0, 70.0); w.goal = _spot(w.pos); if absf(w.goal.x - w.pos.x) > 110.0: w.goal = w.pos + Vector3(rng.randf_range(-14, 14), 0, 0)
	else: sp = 1.4
	w.sp = lerpf(w.sp, sp, 1.0 - exp(-dt * 5.0))
	if sp > 0.0: w.pos += v / dist * minf(w.sp * dt, dist); w.h = fposmod(w.h + Units.turn(w.h, Units.hdg_of(v)) * (1.0 - exp(-dt * 5.0)), 360.0)
	w.phase += dt * w.sp * 4.4; var px: float = boss._px(w.pos, 1.8); w.vis.visible = px > 2.2 and boss.cp.distance_to(w.pos) < boss.layer.vis_m
	if not w.vis.visible: return
	w.vis.position = w.pos; w.vis.rotation.y = Units.yaw(w.h); boss.throw(w.vis, w.pos, 1.8, px)
	if px > 7.0: w.vis.stride(w.phase, clampf(w.sp / 1.2, 0.0, 1.0))
	else: w.vis.stand()
