class_name GroundVehicles
extends RefCounted
## Everything on wheels, as plain data in Sim.vehicles: {id, kind, pos, heading, speed (m/s), ac_id, lights, state}.
## Vehicles keep to a head-of-stand service road (z = 56, right-hand traffic) and to lanes between neighbouring stands,
## so they never drive through parked aircraft; fire and airfield trucks use the taxiways.

const P := Aircraft.Phase
const ROAD_Z := 56.0
const HALF_LANE := 1.8
const TAIL_Z := -33.0            ## between the tails and taxilane K
const STATION := Vector3(-820, 0, 60)
const WEST_DEPOT := Vector3(-668, 0, 40)
const EAST_DEPOT := Vector3(684, 0, 34)
const FLEET := {"tug": 7, "fuel": 4, "baggage": 7, "bus": 3}
const CRUISE := {"tug": 6.5, "fuel": 7.0, "baggage": 5.5, "bus": 8.0, "fire": 23.0, "ops": 14.0, "follow": 9.0}
const SERVICE_TIME := {"fuel": [420.0, 700.0], "baggage": [360.0, 620.0], "bus": [90.0, 160.0]}

var sim
var rng := RandomNumberGenerator.new()
var list: Array = []
var _by_id := {}
var _lanes: Array = []           ## x of the free lanes between stands
var _next_id := 1
var _chk := 0.0
var _jobs := {}                  ## aircraft id -> {kind: true} already served or being served
var _emergency_ac: Aircraft = null
var _wait_at := ""                       ## the runway beside which the engines wait
var _alerted := -1.0              ## when the engines were called out without anybody to help
var _inspection := {}            ## {pair, points, done: Callable, state}

func setup(s) -> void:
	sim = s
	rng.seed = hash("vehicles") + int((sim.cfg if "cfg" in sim else {}).get("seed", 1))
	list = sim.vehicles; list.clear(); _by_id.clear(); _jobs.clear(); _next_id = 1
	_emergency_ac = null; _inspection = {}; _chk = 0.5
	_make_lanes()
	for kind in FLEET:
		for i in FLEET[kind]:
			var east: bool = i % 2 == 1
			var row: int = ["tug", "fuel", "baggage", "bus"].find(kind)
			var home := (EAST_DEPOT if east else WEST_DEPOT) + Vector3((i / 2) * (9.0 if kind != "baggage" else 14.0) * (1.0 if east else -1.0), 0, -row * 12.0)
			_make(kind, home, 0.0)
	for i in 3: _make("fire", STATION + Vector3((i - 1) * 9.0, 0, -14.0), 0.0)
	_make("ops", STATION + Vector3(34.0, 0, -10.0), 0.0)
	_initial()

func _make(kind: String, home: Vector3, hdg: float) -> Dictionary:
	var v := {"id": _next_id, "kind": kind, "pos": home, "heading": hdg, "speed": 0.0, "ac_id": 0, "lights": false,
		"state": "idle", "home": home, "home_hdg": hdg, "path": PackedVector3Array(), "i": 0, "t": 0.0, "final_hdg": -1.0}
	_next_id += 1; list.append(v); _by_id[v.id] = v
	return v

func _make_lanes() -> void:
	_lanes.clear()
	var xs := []
	for id in Airport.stands: xs.append(Airport.stands[id].x)
	xs.sort()
	for i in xs.size() - 1:
		var gap: float = xs[i + 1] - xs[i]
		if gap < 100.0: _lanes.append((xs[i] + xs[i + 1]) * 0.5)
		else: _lanes.append(xs[i] + 27.0); _lanes.append(xs[i + 1] - 27.0)
	_lanes.append(xs[0] - 37.0); _lanes.append(xs[-1] + 18.0); _lanes.sort()

func _lane_near(x: float, side: float) -> float:
	var best: float = _lanes[0]; var bd := INF
	for l in _lanes:
		var d: float = (l - x) * side
		if d > 4.0 and d < bd: bd = d; best = l
	return best

func _initial() -> void:
	# a shift starts with work already going on
	var n := 0
	for a in sim.aircraft:
		if a.phase != P.PARKED or Airport.stands[a.stand].kind == "ga": continue
		if a.has_clearance or a.sched_time < 200.0:
			var t := _free("tug")
			if t.is_empty(): continue
			_attach_ready(t, a); _jobs[a.id] = {"tug": true, "fuel": true, "baggage": true}
		elif a.sched_time < 1500.0 and n < 7:
			for k in (["baggage", "fuel"] if n % 2 == 0 else ["baggage"]):
				var v := _free(k)
				if v.is_empty(): continue
				var sp := _spot(k, a)
				v.pos = sp[0]; v.heading = sp[1]; v.ac_id = a.id; v.state = "service"; v.t = rng.randf_range(60.0, 400.0)
				_jobs[a.id] = _jobs.get(a.id, {}).merged({k: true})
			n += 1

func _attach_ready(t: Dictionary, a: Aircraft) -> void:
	var sp := _spot("tug", a)
	t.pos = sp[0]; t.heading = sp[1]; t.ac_id = a.id; t.state = "ready"; t.path = PackedVector3Array(); t.speed = 0.0

# ------------------------------------------------------------------ paths
func _free(kind: String, near := Vector3.INF) -> Dictionary:
	var best := {}; var bd := INF
	for v in list:
		if v.kind != kind or not (v.state == "idle" or v.state == "return"): continue
		var d: float = 0.0 if near == Vector3.INF else v.pos.distance_squared_to(near)
		if d < bd: bd = d; best = v
	return best

## Where a vehicle works on a parked aircraft (nose south, doors on its left = east): [position, heading, stand-side lane x]
func _spot(kind: String, a: Aircraft) -> Array:
	var t := a.perf(); var nose_z: float = a.pos.z + t.nose
	match kind:
		"tug": return [Vector3(a.pos.x, 0, a.pos.z + t.nose_gear + 4.2), 0.0, 0.0]
		"fuel": return [Vector3(a.pos.x - t.span * 0.3, 0, nose_z - t.len * 0.33), 0.0, -1.0]
		"baggage": return [Vector3(a.pos.x - t.fus_d * 0.5 - 3.2, 0, nose_z - t.len * 0.72), 0.0, -1.0]
		"bus": return [Vector3(a.pos.x + t.fus_d * 0.5 + 5.0, 0, nose_z - 3.0), 180.0, 1.0]
	return [a.pos, 0.0, 0.0]

func _road_z(dx: float) -> float: # drive on the right: eastbound uses the southern half
	return ROAD_Z + (HALF_LANE if dx > 0.0 else -HALF_LANE)

func _to_road(from: Vector3) -> Array:
	if absf(from.z - ROAD_Z) < 4.0: return []
	if from.z > TAIL_Z - 2.0 and from.x > -600.0 and from.x < 1330.0 or from.z <= TAIL_Z - 2.0:
		var l: float = _lanes[0]; for x in _lanes: if absf(x - from.x) < absf(l - from.x): l = x      # also the lane it already stands on: the next one is behind the neighbour
		var out := []
		if from.z < TAIL_Z: out.append(Vector3(l, 0, TAIL_Z))
		elif absf(l - from.x) > 1.0: out.append(Vector3(l, 0, from.z))
		out.append(Vector3(l, 0, ROAD_Z)); return out
	return [Vector3(from.x, 0, ROAD_Z)]

func _drive(v: Dictionary, pts: Array) -> void:
	var raw := [v.pos]
	for p in pts:
		if raw[-1].distance_to(p) <= 0.8: continue
		if raw.size() > 1 and (raw[-1] - raw[-2]).normalized().dot((p - raw[-1]).normalized()) < -0.97: # straight back: make it a proper U-turn
			var f: Vector3 = (raw[-1] - raw[-2]).normalized(); raw.append(raw[-1] + Vector3(-f.z, 0, f.x) * 7.0)
		raw.append(p)
	if raw.size() < 2: raw.append(raw[0] + Units.dir(v.heading) * 0.3)
	v.path = Airport.smooth_path(raw, 7.0 if v.kind != "fire" else 16.0); v.i = 1; v["off"] = Vector3.ZERO

func _to_stand(v: Dictionary, a: Aircraft) -> void:
	var sp := _spot(v.kind, a); var goal: Vector3 = sp[0]
	var pts := _to_road(v.pos)
	var at: Vector3 = pts[-1] if not pts.is_empty() else v.pos
	var enter: float = goal.x if v.kind == "tug" else _lane_near(goal.x, sp[2])
	if v.kind == "baggage" or v.kind == "fuel": enter = _lane_near(a.pos.x, -1.0)
	elif v.kind == "bus": enter = _lane_near(a.pos.x, 1.0)
	var z := _road_z(enter - at.x)
	if not pts.is_empty(): pts[-1].z = z
	pts.append(Vector3(enter, 0, z))
	if v.kind != "tug": pts.append(Vector3(enter, 0, goal.z))
	pts.append(goal)
	_drive(v, pts); v.final_hdg = sp[1]; v.ac_id = a.id; v["left"] = 0; v.state = "to_stand"; v.lights = true

func _go_home(v: Dictionary) -> void:
	var pts := _to_road(v.pos); var h: Vector3 = v.home
	var at: Vector3 = pts[-1] if not pts.is_empty() else v.pos
	var z := _road_z(h.x - at.x)
	if not pts.is_empty(): pts[-1].z = z
	pts.append(Vector3(h.x, 0, z)); pts.append(h)
	_drive(v, pts); v.ac_id = 0; v.state = "return"; v.final_hdg = v.home_hdg; v.lights = true

# ------------------------------------------------------------------ running
func step(dt: float) -> void:
	_chk -= dt
	if _chk <= 0.0: _chk = 1.0; _dispatch(); _run_emergency(); _run_inspection()
	for v in list:
		if v.state == "push": _follow_push(v)
		elif not v.path.is_empty(): _move(v, dt)
		elif v.state == "service":
			v.t -= dt
			if v.t <= 0.0: _go_home(v)

func _move(v: Dictionary, dt: float) -> void:
	if not v.kind in ["fire", "ops"]: _along(v, dt); return
	var was: Vector3 = v.pos; var off: Vector3 = v.get("off", Vector3.ZERO)      # v.pos without `off` lies on its line
	v.pos -= off; _along(v, dt); off = off.move_toward(_aside(v) if not v.path.is_empty() else off, (0.6 + v.speed * 0.35) * dt)
	v.pos += off; v["off"] = off if not v.path.is_empty() else Vector3.ZERO
	if v.speed > 1.0 and not v.path.is_empty() and was.distance_to(v.pos) > 0.05: v.heading = Units.bearing(was, v.pos)

## How far a fire engine goes off the taxiway to get round a plane on it, over the grass if it has to.
func _aside(v: Dictionary) -> Vector3:
	var d := Units.dir(Units.bearing(v.pos, v.path[v.i])) if v.pos.distance_to(v.path[v.i]) > 0.5 else Units.dir(v.heading); var r := Vector3(-d.z, 0, d.x)
	for a in sim.aircraft:
		if not a.on_ground or a.phase in [P.PARKED, P.ARRIVED, P.LANDING_ROLL, P.TAKEOFF_ROLL]: continue
		var t: Dictionary = a.perf(); var f := Units.dir(a.heading); var c := absf(f.dot(d)); var s := sqrt(1.0 - minf(c * c, 1.0))
		if a.gs > 1.0 and c < 0.7: continue                                  # it crosses: _blocked() waits for it
		var q: Vector3 = a.pos + f * (t.nose - t.len * 0.5) - v.pos; q.y = 0.0; var ahead := q.dot(d); var lat := q.dot(r); var long: float = (t.len * c + t.span * s) * 0.5; var wide: float = (t.span * c + t.len * s) * 0.5 + 4.0
		if ahead + long < -4.0 or ahead - long > 45.0 + v.speed * 4.0 or absf(lat) > wide: continue
		var way := -signf(lat) if absf(lat) > 2.0 else (-1.0 if r.z > 0.1 else 1.0)      # rather north, away from the stands
		return r * (lat + way * wide)
	return Vector3.ZERO

func _along(v: Dictionary, dt: float) -> void:
	var path: PackedVector3Array = v.path
	var tgt: Vector3 = path[v.i]
	var left := 0.0; var p: Vector3 = v.pos; var bend := 0.0
	for k in range(v.i, mini(v.i + 7, path.size())):
		left += p.distance_to(path[k])
		if k > v.i: bend = maxf(bend, absf(Units.turn(Units.bearing(path[k - 1], path[k]), v.heading)))
		p = path[k]
	if v.i + 7 < path.size(): left += 60.0
	var want: float = CRUISE[v.kind] * (2.0 if v.state == "to_pull" else 1.0)
	if bend > 12.0: want = minf(want, 3.4 if v.kind != "fire" else 8.0)
	want = minf(want, sqrt(2.0 * 1.3 * maxf(left - 0.4, 0.0)) + 0.5)
	if _blocked(v): want = 0.0
	v.speed = move_toward(v.speed, want, dt * (3.5 if want < v.speed else 1.4))
	var go: float = v.speed * dt
	while go > 0.0:
		var d: float = v.pos.distance_to(tgt)
		if d <= go:
			v.pos = tgt; go -= d; v.i += 1
			if v.i >= path.size(): _arrived(v); return
			tgt = path[v.i]
		else:
			v.pos += (tgt - v.pos) / d * go; go = 0.0
	if v.pos.distance_to(tgt) > 0.05:
		var h := Units.bearing(v.pos, tgt)
		v.heading = fposmod(v.heading + clampf(Units.turn(v.heading, h), -150.0 * dt, 150.0 * dt), 360.0)

## Gives way to moving aircraft and to whatever is directly ahead in the same direction.
func _blocked(v: Dictionary) -> bool:
	var d := Units.dir(v.heading); var look: float = 16.0 + v.speed * 1.8
	if (v.kind in ["fire", "ops"] or v.state == "to_pull") and Airport.pair_of(v.pos, 20.0) == "": # nobody drives onto a runway that is being used
		var ahead_of := Airport.pair_of(v.pos + d * (v.speed * v.speed / 7.0 + 12.0), 12.0)
		if ahead_of != "" and not _runway_quiet(_emergency_ac, ahead_of): return true
	for a in sim.aircraft:
		if not a.on_ground or a == _emergency_ac: continue
		var moving: bool = a.gs > 1.0 or a.phase in [P.PUSHBACK, P.LANDING_ROLL, P.TAKEOFF_ROLL, P.LINED_UP]
		if not moving or a.id == v.ac_id or a.id == v.get("left", 0): continue
		var r: Vector3 = a.pos - v.pos; r.y = 0.0
		var ahead := r.dot(d); var reach: float = a.perf().span * 0.5 + (9.0 if not v.kind in ["fire", "ops"] else 2.0)
		if ahead > -4.0 and ahead < look + reach and (r - d * ahead).length() < reach: return true
	for o in list:
		if o == v or o.speed < 0.1 and o.state != "to_stand" and o.state != "return": continue
		var r: Vector3 = o.pos - v.pos
		if absf(r.x) > 14.0 or absf(r.z) > 14.0: continue
		var ahead := r.dot(d)
		if ahead > 0.5 and ahead < 11.0 and (r - d * ahead).length() < 1.6 and absf(Units.turn(o.heading, v.heading)) < 60.0 and (o.id < v.id or o.speed > 0.1): return true
	return false

func _arrived(v: Dictionary) -> void:
	v.path = PackedVector3Array(); v.speed = 0.0
	if v.final_hdg >= 0.0: v.heading = v.final_hdg
	match v.state:
		"to_stand":
			if v.kind == "tug": v.state = "ready"
			else:
				var r: Array = SERVICE_TIME[v.kind]
				v.state = "service"; v.t = rng.randf_range(r[0], r[1])
		"to_pull": v.state = "push"
		"return": v.state = "idle"; v.lights = false; v["left"] = 0
		"respond": v.state = "standby"
		"inspect": v.state = "inspecting"

func _aircraft(id: int) -> Aircraft:
	for a in sim.aircraft:
		if a.id == id: return a
	return null

func _dispatch() -> void:
	for v in list:
		if v.ac_id == 0: continue
		var a := _aircraft(v.ac_id)
		if v.kind == "tug" and v.state in ["ready", "to_stand"]:
			if a == null: _go_home(v)
			elif a.phase == P.PUSHBACK:
				if v.state == "ready": v.state = "push"
			elif a.phase != P.PARKED: _go_home(v)
		elif v.kind == "tug" and v.state == "to_pull" and not _pulled(a): v.left = v.ac_id; _taxiway_home(v); v.ac_id = 0
		elif v.state in ["service", "to_stand"] and v.kind != "tug":
			if a == null or not a.phase in [P.PARKED, P.ARRIVED] or a.request == &"PUSH" or (a.phase == P.PARKED and a.has_clearance and a.sched_time - sim.time < 60.0):
				if a == null and v.state == "service" and _same_stand(v): continue
				_go_home(v)
	for a in sim.aircraft:
		if a.phase == P.PUSHBACK:
			if a.tags.get("tug", true) and not _has_tug(a):
				if sim.state_of(a).push_stage == 0: _send("tug", a, _jobs.get_or_add(a.id, {}))      # it waits for the tug (sim/ground.gd _push)
				else:
					var t := _free("tug", a.pos)
					if not t.is_empty() and (sim.time < 5.0 or t.pos.distance_to(_nose(a)) < 6.0): t.ac_id = a.id; t.state = "push"; t.path = PackedVector3Array(); t.lights = true      # never from far away
			continue
		if _pulled(a):
			if not _has_tug(a):
				var t := _free("tug", a.pos)
				if not t.is_empty(): _taxiway_drive(t, _nose(a)); t.ac_id = a.id; t.state = "to_pull"; t.final_hdg = fposmod(a.heading + (0.0 if a.tags.has("towed") else 180.0), 360.0); t.lights = true
			continue
		if a.tags.has("towed"): continue                                         # on its stand, for the mechanics
		if not a.phase in [P.PARKED, P.ARRIVED] or a.gs > 0.5 or a.stand == "" or Airport.stands[a.stand].kind == "ga": continue
		var j: Dictionary = _jobs.get_or_add(a.id, {})
		var due: float = a.sched_time - sim.time if a.phase == P.PARKED else 1e9
		if a.phase == P.PARKED and not j.has("tug") and (a.request == &"PUSH" or due < 200.0): _send("tug", a, j)
		if due > 330.0 and not a.has_clearance:
			if not j.has("bus") and a.phase == P.ARRIVED and Airport.stands[a.stand].kind == "remote": _send("bus", a, j)
			if not j.has("baggage") and (due < 1500.0 and not led or a.phase == P.ARRIVED): _send("baggage", a, j)
			elif not led and not j.has("fuel") and due < 1500.0: _send("fuel", a, j)
	if rng.randf() < 0.002: _jobs = _jobs.duplicate() # keep the dictionary compact over long shifts

func _same_stand(v: Dictionary) -> bool: # an arrival that became the next departure keeps its crew
	for a in sim.aircraft:
		if a.phase == P.PARKED and absf(a.pos.x - v.pos.x) < 22.0 and absf(a.pos.z - v.pos.z) < 60.0:
			v.ac_id = a.id; _jobs[a.id] = _jobs.get(a.id, {}).merged({v.kind: true}); return true
	return false

func _send(kind: String, a: Aircraft, j: Dictionary) -> void:
	var v := _free(kind, a.pos)
	if v.is_empty(): return
	j[kind] = true; _to_stand(v, a)

## With a boss on duty fuel and bags are his business (boss/ramp.gd): he says who drives where, the cars only show it.
var led := false
func bring(kind: String, a: Aircraft) -> Dictionary:
	var v := _free(kind, a.pos); if not v.is_empty(): send_on(v, a)
	return v
func send_on(v: Dictionary, a: Aircraft) -> void: _to_stand(v, a); _jobs[a.id] = _jobs.get(a.id, {}).merged({v.kind: true})
func done_with(v: Dictionary) -> void: if v.state in ["service", "to_stand"]: _go_home(v)

func _has_tug(a: Aircraft) -> bool: return list.any(func(v): return v.kind == "tug" and v.ac_id == a.id)
## Its tug is hooked on: the pushback, or the pull back, may begin.
func tug_there(a: Aircraft) -> bool: return list.any(func(v): return v.kind == "tug" and v.ac_id == a.id and v.state in ["ready", "push"])
func _nose(a: Aircraft) -> Vector3: var p: Vector3 = a.pos + Units.dir(a.heading) * (a.perf().nose_gear + 4.2); p.y = 0.0; return p

## On the hook without being pushed back from a gate: out of somebody's way (sim/ground.gd tow_back), or off the runway after an emergency (sim/stories.gd).
func _pulled(a: Aircraft) -> bool: return a != null and sim.state_of(a) != null and (sim.state_of(a).pull_to >= 0.0 or a.tags.has("towed") and a.phase != P.ARRIVED)

func _follow_push(v: Dictionary) -> void:
	var a := _aircraft(v.ac_id)
	var pull := _pulled(a)
	if a == null or not pull and (a.phase != P.PUSHBACK or not a.tags.get("tug", true)):
		v["left"] = v.ac_id
		if v.pos.z < -100.0: _taxiway_home(v); v.ac_id = 0
		else: _go_home(v)
		return
	v.lights = true; v.speed = a.gs * Units.MS_PER_KT
	v.pos = a.pos + Units.dir(a.heading) * (a.perf().nose_gear + 4.2); v.pos.y = 0.0
	v.heading = fposmod(a.heading + (0.0 if a.tags.has("towed") else 180.0) + clampf(a.steer, -50.0, 50.0) * 0.6, 360.0)

# ------------------------------------------------------------------ emergencies and inspections
## Fire trucks roll and stand by at the runway; once the aircraft has slowed down they drive up to it.
func respond(ac: Aircraft) -> void:
	_emergency_ac = ac
	var rwy: String = ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway
	if ac.on_ground and ac.gs < 30.0: _trucks_to(ac.pos); return
	_wait_at = rwy; _trucks_to(waiting_place(rwy))

## Beside the runway the plane will use: south of 27L, between the two for 27R.
func waiting_place(rwy: String) -> Vector3:
	var r: Dictionary = Airport.RWY.get(rwy, Airport.RWY["27R"]); return Vector3(-500.0 if r.hdg > 180.0 else 500.0, 0, -262.0 if r.pair == "09R/27L" else -610.0)

## The crash alarm, the red telephone and "send the engines" on any screen (sim.alert_rescue): engines that are at home and in order set
## off, at most n of them; those that are out already are sent on. Nobody to help yet: they wait beside the runway in use.
## Returns what the fire station answers.
func alert(ac: Aircraft, n := 3) -> String:
	var f: AirportField = Game.field; var fire := list.filter(func(v): return v.kind == "fire"); var out := []; var home := []
	for i in fire.size():
		var v: Dictionary = fire[i]; var t: Dictionary = f.trucks[i] if f != null and i < f.trucks.size() else {"state": "station", "water": 12000.0}
		if v.state == "return" and t.state == "refill" and t.water > 8000.0: t.state = "station"      # turned round on the way home, the tank is still full
		if v.state in ["respond", "standby"]: out.append(v)
		elif t.state == "station": home.append(v)
	var going := out + home.slice(0, maxi(0, n - out.size()))
	if going.is_empty(): return _answer("No engine is ready. We tell you when the first one is full.")
	if f != null: f.call_fire(going.size())
	_alerted = sim.time; var side := -1.0 if Airport.RWY[Startup.landing()].hdg > 180.0 else 1.0; var goal := Vector3(500.0 * side, 0, -262.0)
	if ac != null:
		_emergency_ac = ac; ac.tags.erase("trucks_at"); var r: String = ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway
		if ac.on_ground and ac.gs < 30.0: goal = ac.pos + Units.dir(ac.heading + 90.0) * 38.0
		elif Airport.RWY.has(r): goal = waiting_place(r); _wait_at = r
	for k in going.size(): _taxiway_drive(going[k], goal + Vector3((k - 1) * 24.0, 0, 0)); going[k].state = "respond"; going[k].lights = true
	var many: String = ["", "One engine is", "Two engines are", "Three engines are"][mini(going.size(), 3)]
	return _answer("%s rolling%s." % [many, " for " + ac.callsign if ac != null else ". We wait beside runway %s" % Startup.landing()])

func _answer(text: String) -> String:
	if Game.field != null: Game.field.line.emit("fire", text, false)
	return text

func recall() -> void:
	_emergency_ac = null; _alerted = -1.0
	if Game.field != null: Game.field.fire_return(0.0)
	for v in list:
		if v.kind == "fire" and v.state != "idle": _taxiway_home(v)

func trucks_ready() -> bool:
	return list.any(func(v): return v.kind == "fire" and v.state == "standby")

func _trucks_to(p: Vector3) -> void:
	var k := 0
	for v in list:
		if v.kind != "fire": continue
		_taxiway_drive(v, p + Vector3((k - 1) * 24.0, 0, 0)); v.state = "respond"; v.lights = true; k += 1

func _taxiway_drive(v: Dictionary, goal: Vector3) -> void:
	var pts := []
	if v.pos.z > -40.0: pts.append(Vector3(v.pos.x, 0, -40.0)); pts.append(Vector3(v.pos.x, 0, -70.0))
	var a := Airport.nearest_node(pts[-1] if not pts.is_empty() else v.pos, ["taxi", "apron"])
	var b := Airport.nearest_node(goal, ["taxi"])
	var r := Airport.route(a, b)
	for n in r: pts.append(Airport.nodes[n].p)
	pts.append(goal)
	_drive(v, pts)

func _taxiway_home(v: Dictionary) -> void:
	var pts := []
	var a := Airport.nearest_node(v.pos, ["taxi", "apron"])
	for n in Airport.route(a, "K_S54"): pts.append(Airport.nodes[n].p)
	pts.append(Vector3(v.home.x, 0, -70.0)); pts.append(v.home)
	_drive(v, pts); v.state = "return"; v.final_hdg = v.home_hdg; v.lights = v.kind == "ops"

func _run_emergency() -> void:
	var a := _emergency_ac
	if Game.field != null:
		var fire := list.filter(func(v): return v.kind == "fire"); var near := 0; var f: AirportField = Game.field
		for i in fire.size():
			var full: bool = i < f.trucks.size() and f.trucks[i].state == "refill" and f.trucks[i].water > 8000.0      # on the way home with a full tank: it can turn round
			if fire[i].state in ["respond", "standby"] or fire[i].state == "return" and full: near += 1
		Game.field.standing_by = near if a == null or not a.on_ground else (near - 1 if _calm(a) else 0)
	if a == null:
		if _alerted >= 0.0 and sim.time - _alerted > 600.0 and trucks_ready(): _answer("Nobody needs us here. We are going home."); recall()
		return
	if not sim.aircraft.has(a): recall(); return
	if not a.on_ground and _wait_at != "" and a.approach_runway != "" and Airport.RWY[a.approach_runway].pair != Airport.RWY[_wait_at].pair and trucks_ready(): _wait_at = a.approach_runway; _trucks_to(waiting_place(_wait_at))      # it comes to the other runway
	if a.on_ground and a.gs < 8.0 and not a.tags.has("trucks_at"):
		if _runway_quiet(a): a.tags.trucks_at = true; _trucks_to(a.pos + Units.dir(a.heading + 90.0) * 38.0 - Units.dir(a.heading) * 20.0)

## The plane stands, nothing burns and the first look is done: one engine stays with it, the others are on call again for everybody else.
func _calm(a: Aircraft) -> bool:
	if a.on_fire or not a.tags.has("trucks_at") or not trucks_ready(): a.tags.erase("calm_t"); return false
	if not a.tags.has("calm_t"): a.tags.calm_t = sim.time
	if sim.time - float(a.tags.calm_t) < 90.0: return false
	if not a.tags.has("calm"): a.tags.calm = true; _answer("Nothing burns at %s. One engine stays there, the others are on call again." % a.callsign)
	return true

func _runway_quiet(me: Aircraft, pair := "09R/27L") -> bool: # nobody is about to use the runway that the trucks may have to cross
	for o in sim.aircraft:
		if o == me: continue
		if (o.phase in [P.TAKEOFF_ROLL, P.LANDING_ROLL] or o.phase == P.LINED_UP and o.cleared_takeoff) and Airport.pair_of(o.pos) == pair: return false
		if o.phase == P.FINAL and Airport.RWY.has(o.approach_runway) and Airport.RWY[o.approach_runway].pair == pair and Units.dist_nm(o.pos, Airport.RWY[o.approach_runway].thr) < 2.0: return false
	return true

## Sends the airfield truck along a runway; `done` is called when the inspection is finished.
func inspect_runway(pair: String, spot: Vector3, done: Callable) -> void:
	_inspection = {"pair": pair, "spot": spot, "done": done, "state": "drive", "t": 0.0}
	for v in list:
		if v.kind == "ops":
			_taxiway_drive(v, Vector3(clampf(spot.x, -1300.0, 1300.0), 0, -230.0 if pair == "09R/27L" else -610.0))
			v.state = "inspect"; v.lights = true

func _run_inspection() -> void:
	if _inspection.is_empty(): return
	for v in list:
		if v.kind != "ops": continue
		match _inspection.state:
			"drive":
				if v.state == "inspecting": _inspection.state = "enter"; _drive(v, [_inspection.spot]); v.state = "inspect"
			"enter":
				if v.state == "inspecting": _inspection.state = "work"; _inspection.t = sim.time + 45.0
			"work":
				if sim.time > _inspection.t:
					var z: float = Airport.PAIRS[_inspection.pair].z
					_inspection.state = "sweep"
					_drive(v, [Vector3(v.pos.x + (600.0 if v.pos.x < 0.0 else -600.0), 0, z), Vector3(v.pos.x + (600.0 if v.pos.x < 0.0 else -600.0), 0, z + 190.0)]); v.state = "inspect"
			"sweep":
				if v.state == "inspecting":
					var cb: Callable = _inspection.done
					_inspection = {}; _taxiway_home(v)
					if cb.is_valid(): cb.call()
					return

## True while a vehicle is on (or within 40 m of) this runway pair.
func on_runway(pair: String) -> bool:
	for v in list:
		if v.kind in ["ops", "fire"] and v.state != "idle" and Airport.pair_of(v.pos, 20.0) == pair: return true
	return false

func report() -> Dictionary:
	return {}
