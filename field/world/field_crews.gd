class_name FieldCrews
extends Node3D
## The airfield teams on the move: AirportField.jobs decides, this only shows. Every team leaves a garage, drives over the taxiways to the holding
## point, waits there with its beacons on until the controller lets it in, works along the runway at job.x and drives home.
## Two garages, one beside the fire station and one between the runways, so nobody ever has to cross a runway to reach the other one.

const SOUTH_YARD := Vector3(-877.0, 0.0, 66.0)      ## middle of the door line; doors face north
const NORTH_YARD := Vector3(-1250.0, 0.0, -556.0)
const BAY := 5.6
const GAP := 24.0                                   ## between vehicles in a column
const STAGGER := 27.0                               ## between ploughs side by side
const LAMP_STEP := 60.0
const HOP := 180.0                                  ## the electrician stops at every third lamp

class Unit extends RefCounted:
	var v: FieldVehicle; var way: FieldKit.Way; var s := 0.0; var sp := 0.0; var vel := Vector3.ZERO; var lane := 0; var bay := 0; var via: Array = []; var home_way: FieldKit.Way; var done := false; var sway := randf() * TAU
class Team extends RefCounted:
	var job := {}; var id := 0; var kind := ""; var team := ""; var pair := ""; var target := ""; var units: Array = []; var mode := "out"; var south := true; var hold := Vector3.ZERO; var len := 0.0; var t := 0.0; var x := 0.0; var walkers: Array = []; var bang := 4.0; var tools := 0.0; var place := Vector3.INF; var lit := 1.0; var near_t := 0.0

var teams: Array = []
var lights: FieldLights
var puffs: FieldPuffs
var bangs: Array = []                   ## [{pos, t}] the last bird bangs, for sound and birds
var sounds := {}                        ## key -> [name, position, 0..1], refreshed every frame
var _hidden_id := 0
var _smooth := 0.0
var _field_t := -1.0
var _acc := 0.0

func _init(l: FieldLights, p: FieldPuffs) -> void: name = "Crews"; lights = l; puffs = p

func reset() -> void:
	for t in teams: _drop(t)
	teams.clear(); bangs.clear(); sounds.clear(); _field_t = -1.0

func _drop(t: Team) -> void:
	for u in t.units:
		if u.v.trailer != null: u.v.trailer.queue_free()
		u.v.queue_free()
	for w in t.walkers: w.queue_free()

# ------------------------------------------------------------------ places
static func hold_id(pair: String) -> String: return "H_A8" if pair == "09R/27L" else "H_C8"
## Where a team waits for this runway.
static func hold_point(pair: String) -> Vector3: return Airport.nodes[hold_id(pair)].p
static func home_node(south: bool, from_x: float) -> String:      ## the junction on the side they come from
	if south: return "K_R" if from_x < SOUTH_YARD.x else "K_D"
	return "C_C8" if from_x < NORTH_YARD.x else "C_M"
static func yard(south: bool) -> Vector3: return SOUTH_YARD if south else NORTH_YARD
static func bay_pos(south: bool, bay: int) -> Vector3: return yard(south) + Vector3((bay - 2.5) * BAY, 0, 9.0 if south else 8.0)

## Where a repair without a runway happens.
static func target_place(target: String, pair := "") -> Vector3:
	var k := target.get_slice("_", 0); var a := target.split("_")
	match k:
		"loc": var r: Dictionary = Airport.RWY[a[1]]; return r.end + Units.dir(r.hdg).round() * 297.0 + Vector3(0, 0, 30.0 if r.pair == "09R/27L" else 27.0)
		"gp": var r: Dictionary = Airport.RWY[a[1]]; return r.thr + Units.dir(r.hdg).round() * 287.0 + Vector3(0, 0, -98.0 if r.pair == "09R/27L" else 40.0)
		"rvr": return FieldProps.RVR[a[1]][int(a[2])] + Vector3(5, 0, 6)
		"wind": return FieldProps.WIND[a[1]] + Vector3(5, 0, 6)
		"radar": return Vector3(-1546, 0, 160)
		"feed", "reg": return FieldProps.SUBSTATION + Vector3(-18, 0, -22)
		"pump": return Vector3(948, 0, 176)
		"truck": return Vector3(-800, 0, 40)
		"drain": var q: Dictionary = Airport.PAIRS[a[1]]; return Vector3(lerpf(q.x0, q.x1, (int(a[2]) + 0.5) / 3.0) + 38.0, 0, q.z + 41.0)
		"bar": for h in Airport.nodes: if h == "H_" + a[1]: return Airport.nodes[h].p + Vector3(17, 0, 8)
	if pair != "": var q: Dictionary = Airport.PAIRS[pair]; return Vector3((q.x0 + q.x1) * 0.5, 0, q.z + 41.0)
	return Vector3(-640, 0, 40)

# ------------------------------------------------------------------ a team sets off
func _make(kind: String, cars: Array) -> Array:
	var out := []
	for i in cars.size():
		var u := Unit.new(); u.v = FieldVehicle.new().setup(cars[i]); add_child(u.v); u.lane = i; out.append(u)
		if cars[i] == "plough": var s := FieldVehicle.new().setup("sweeper"); add_child(s); u.v.trailer = s
	return out

func _start(f: AirportField, j: Dictionary) -> Team:
	var t := Team.new(); t.job = j; t.id = j.id; t.kind = j.kind; t.team = j.team; t.pair = j.pair; t.target = j.target; t.t = float(j.t)
	var needs: bool = AirportField.JOBS[j.kind][3] and j.pair != ""
	if needs: t.south = j.pair == "09R/27L"; t.hold = hold_point(j.pair)
	else: t.place = target_place(j.target, j.pair); t.south = t.place.z > -350.0; t.hold = t.place
	var cars: Array = {"ops": ["ops"], "electric": ["van"], "winter": ["plough", "plough", "plough", "plough", "plough"]}[j.team]
	if j.kind in ["deice", "rubber"]: cars = ["sprayer"]
	t.units = _make(j.kind, cars)
	var ids: Array = Airport.route(home_node(t.south, t.hold.x), hold_id(j.pair) if needs else _near_node(t.place, t.south)); var y := yard(t.south); var out := -1.0
	for i in t.units.size():
		var u: Unit = t.units[i]; u.bay = i if t.team == "winter" else (5 if t.team == "electric" else 4); var b := bay_pos(t.south, u.bay); var pts: Array = [b, Vector3(b.x, 0, y.z + out * 6.0), Vector3(b.x - 5.0 * float(t.south), 0, y.z + out * (20.0 if t.south else 24.0))]
		if t.team == "ops" and t.south: b = Vector3(-786, 0, 50); pts = [b, Vector3(-787, 0, 36), Vector3(-800, 0, -10)]
		var west := t.hold.x < y.x
		pts.append(Vector3(y.x + (-45.0 if west else 45.0), 0, -58.0 if t.south else -600.0))
		pts.append_array(FieldKit.node_way(ids))
		if not needs: pts.append(t.place)
		u.way = FieldKit.Way.new(Airport.smooth_path(pts, 16.0)); u.s = 0.0; u.v.place(u.way.pos(0.0), 0.0, 0.0)
		if u.v.trailer != null: u.v.trailer.pos = u.v.pos - Units.dir(0.0) * 9.0; u.v.place(u.v.pos, 0.0, 0.0)
	t.len = t.units[0].way.len; teams.append(t); return t

func _near_node(p: Vector3, south: bool) -> String:
	var best := ""; var bd := INF
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if not n.kind in ["taxi", "apron"] or (n.p.z > -350.0) != south: continue
		var d: float = n.p.distance_to(p); if d < bd: bd = d; best = id
	return best

# ------------------------------------------------------------------ every frame
## part: seconds since the field last stepped (it steps once a second), so that everything in between moves evenly.
func advance(f: AirportField, dt: float, cam: Camera3D, sky: Dictionary) -> Dictionary:
	if f.time != _field_t: _field_t = f.time; _smooth = 0.0
	else: _smooth = minf(_smooth + dt, 1.0)
	var alive := {}
	for j in f.jobs:
		if j.state == "queued": continue
		alive[j.id] = true; var t: Team = null
		for x in teams: if x.id == j.id: t = x
		if t == null: t = _start(f, j)
	sounds.clear(); var working := {}; _acc += dt
	for t: Team in teams.duplicate():
		if t.mode != "home" and not alive.has(t.id): _go_home(t)
		match t.mode:
			"out": _drive_out(t, dt)
			"run": _run(t, f, dt, sky)
			"spot": _spot(t, dt)
			"home": _drive_home(t, dt)
		if t.mode != "home" and t.job.state == "working" and t.mode == "out": _enter(t)
		if t.mode == "run" and t.job.state == "leaving": _go_home(t)
		if t.mode == "run" and t.kind in FieldSurface.LEFT_OVER: working[t.pair] = {"kind": t.kind, "edges": _edges(t)}
		_dress(t, f, dt, cam, sky)
		if t.mode == "home" and t.units.all(func(u): return u.done): _drop(t); teams.erase(t)
	_handshake(); return working

func _edges(t: Team) -> Array:
	var q: Dictionary = Airport.PAIRS[t.pair]; var out := []
	for i in 5:
		var u: Unit = t.units[mini(i, t.units.size() - 1)]; var on := absf(u.v.pos.z - _lane_z(t, u)) < 4.0 and u.via.is_empty()
		var x: float = u.v.pos.x + ((-3.0 if t.kind == "sweep" else 4.6) if t.units.size() > 1 else -5.0); out.append(x if on and x > q.x0 else float(q.x0) - 20.0)
	return out

static func _lane_z(t: Team, u: Unit) -> float:
	var z: float = Airport.PAIRS[t.pair].z
	if t.units.size() > 1: return z + FieldSurface.LANE0 + u.lane * FieldSurface.LANE_W
	return z + {"lamps": 18.6, "birds": -9.0}.get(t.kind, 0.0)

func _drive_out(t: Team, _dt: float) -> void:
	var left: float = maxf(0.0, float(t.job.t) - _smooth) if t.job.state == "driving" else 0.0; var total: float = AirportField.TEAMS[t.team][1]; var v := clampf(t.len / total * 1.06, 9.0, 27.0); var brake := minf(5.0, total * 0.2); var back := 0.0
	var rest_ := 0.5 * v / brake * left * left if left < brake else v * (left - brake * 0.5)
	for u: Unit in t.units:
		var goal := u.way.len - back; back += GAP; var s := maxf(goal - rest_, 0.0); s = maxf(s, u.s)
		var slow := clampf(s / 25.0, 0.25, 1.0); u.s = s if absf(s - u.s) > 60.0 else move_toward(u.s, s, maxf(_dt * v * 1.6 * slow, 0.0)); u.v.place(u.way.pos(u.s), u.way.hdg(u.s), _dt)

func _enter(t: Team) -> void:
	if t.place != Vector3.INF and not (AirportField.JOBS[t.kind][3] and t.pair != ""): t.mode = "spot"; return
	t.mode = "run"; var z: float = Airport.PAIRS[t.pair].z
	for u: Unit in t.units: u.via = [Vector3(t.hold.x, 0, z + 26.0 + 4.0 * float(t.units.size() > 1))]; u.vel = Vector3.ZERO

func _need(t: Team, f: AirportField) -> float:
	return AirportField.FAULTS[t.target.get_slice("_", 0)][2] if t.kind == "repair" and f.faults.has(t.target) else AirportField.JOBS[t.kind][2]

func _run(t: Team, f: AirportField, dt: float, _sky: Dictionary) -> void:
	var q: Dictionary = Airport.PAIRS[t.pair]; var need := _need(t, f); var len: float = q.x1 - q.x0
	if t.job.state == "working": t.x = q.x0 + len * minf(1.0, float(t.job.done) + _smooth / need)
	t.t += dt; var ff := len / need if t.job.state == "working" else 0.0
	for u: Unit in t.units:
		var goal := Vector3(t.x - u.lane * STAGGER, 0, _lane_z(t, u)); var want: Vector3; var hdg := 90.0
		if t.kind == "lamps":                                            # drive to a lamp, stop, kneel, drive on; on average as fast as the job
			var k: float = (t.x - q.x0) / HOP; var c := floorf(k); var fr: float = k - c; goal.x = q.x0 + 60.0 + minf((c + smoothstep(0.68, 1.0, fr)) * HOP, len - 120.0); ff = 0.0
		elif t.kind in ["inspect", "debris"]: goal.z += sin(t.x / 95.0) * 7.0
		elif t.kind == "birds": goal.z += sin(t.x / 160.0) * 9.0
		if not u.via.is_empty():
			var p: Vector3 = u.via[0]; want = (p - u.v.pos).limit_length(1.0) * minf(15.0, 5.0 + u.v.pos.distance_to(p)); hdg = -1.0
			if u.v.pos.distance_to(p) < 7.0: u.via.pop_front()
		else:
			want = (goal - u.v.pos) * 0.9; want.x += ff; want.z = clampf(want.z, -maxf(3.0, absf(want.x) * 0.8), maxf(3.0, absf(want.x) * 0.8)); want = want.limit_length(maxf(27.0, ff * 1.4)); if want.x < 0.0 and ff > 0.0 or want.x < 0.0 and want.x > -4.0: want.x = maxf(want.x, 0.0 if goal.x > q.x0 + 40.0 else -8.0)
		u.vel = u.vel.lerp(want, 1.0 - exp(-dt * 1.8)) if dt > 0.0 else u.vel
		if u.via.is_empty() and absf(goal.x - u.v.pos.x) < 14.0 and t.kind != "lamps": u.vel.x = lerpf(u.vel.x, want.x, 1.0 - exp(-dt * 6.0))
		var p2 := u.v.pos + u.vel * dt; var h := u.v.heading
		if u.vel.length() > 0.6: var th := Units.hdg_of(u.vel); h += clampf(Units.turn(h, th), -70.0 * dt, 70.0 * dt)
		p2.y = 0.0; u.v.place(p2, h, dt)

func _go_home(t: Team) -> void:
	t.mode = "home"; var z := 0.0; var node := ""; var hp := Vector3.ZERO
	var on_rwy: bool = t.pair != "" and AirportField.JOBS[t.kind][3] and absf(t.units[0].v.pos.z - float(Airport.PAIRS[t.pair].z)) < 40.0
	if on_rwy:
		z = Airport.PAIRS[t.pair].z; var best := INF; var lead: float = t.units[0].v.pos.x
		for id in Airport.nodes:
			var n: Dictionary = Airport.nodes[id]
			if n.kind != "hold" or n.pair != t.pair or n.p.z < z: continue
			var r := _rwy_node(id); var d: float = r.x - lead; var cost := (d if d > 25.0 else 170.0 - d) + (220.0 if Airport.nodes[id].p.x < r.x - 20.0 else 0.0)
			if cost < best: best = cost; node = id
	for u: Unit in t.units:
		var pts: Array = [u.v.pos]; var from := ""
		if on_rwy:
			var r := _rwy_node(node); hp = Airport.nodes[node].p; from = node
			if r.x > u.v.pos.x + 45.0: pts.append(Vector3(r.x - 40.0, 0, lerpf(u.v.pos.z, z + 4.0, 0.7)))
			pts.append(Vector3(r.x, 0, z + 14.0)); pts.append(hp)
		else:
			var d := Units.dir(u.v.heading); var r := Vector3(-d.z, 0, d.x)            # turn round on the taxiway
			from = _near_node(u.v.pos, t.south); pts.append(u.v.pos + d * 5.0 + r * 3.5); pts.append(u.v.pos + d * 4.0 + r * 9.0); pts.append(u.v.pos - d * 14.0 + r * 5.0)
			if t.place == Vector3.INF: from = hold_id(t.pair)
		var goal := home_node(t.south, pts[-1].x); var way: Array = FieldKit.node_way(Airport.route(from, goal)) if from != "" else []
		if way.size() > 0 and (way[0] as Vector3).distance_to(pts[-1]) < 30.0: way = way.slice(1)
		pts.append_array(way); var b := bay_pos(t.south, u.bay); var side := signf((pts[-1] as Vector3).x - yard(t.south).x)
		pts.append(Vector3(yard(t.south).x + side * 48.0, 0, -66.0 if t.south else -600.0))
		if t.team == "ops" and t.south: pts.append_array([Vector3(-770, 0, -30), Vector3(-760, 0, 30), Vector3(-775, 0, 56), Vector3(-786, 0, 52), Vector3(-786, 0, 50)])
		else: pts.append(Vector3(b.x, 0, yard(t.south).z - 26.0)); pts.append(b)
		u.way = FieldKit.Way.new(Airport.smooth_path(pts, 13.0)); u.s = 0.0; u.sp = maxf(u.vel.length(), absf(u.v.speed)); u.done = false

static func _rwy_node(hold: String) -> Vector3:
	for n in Airport.adj[hold]: if Airport.nodes[n].kind == "runway": return Airport.nodes[n].p
	return Airport.nodes[hold].p

func _drive_home(t: Team, dt: float) -> void:
	var ahead := INF
	for i in t.units.size():
		var u: Unit = t.units[i]; var left := u.way.len - u.s; var bend := absf(Units.turn(u.way.hdg(u.s), u.way.hdg(u.s + 14.0))); var v := minf(16.0, sqrt(2.0 * 1.4 * maxf(left, 0.0)) + 0.4); v = minf(v, lerpf(16.0, 6.0, clampf(bend / 40.0, 0.0, 1.0)))
		if t.pair != "" and absf(u.v.pos.z - float(Airport.PAIRS[t.pair].z)) < 20.0 and AirportField.JOBS[t.kind][3]: v = maxf(v, lerpf(26.0, 8.0, clampf(bend / 30.0, 0.0, 1.0)))      # off the runway first
		if i > 0 and left < ahead + GAP and left > 70.0: v *= clampf((left - ahead) / GAP - 0.1, 0.0, 1.0)
		u.sp = move_toward(u.sp, v, dt * (2.4 if v > u.sp else 4.0)); u.s = minf(u.s + u.sp * dt, u.way.len); u.v.place(u.way.pos(u.s), u.way.hdg(u.s), dt); ahead = left; u.done = left < 0.6

## Work beside a mast, a drain, a transformer: the van stands, somebody kneels.
func _spot(t: Team, dt: float) -> void:
	for u: Unit in t.units: u.s = move_toward(u.s, u.way.len - 6.0, dt * 6.0); u.v.place(u.way.pos(u.s), u.way.hdg(u.s), dt)

# ------------------------------------------------------------------ tools, spray, light, people, noise
func _dress(t: Team, f: AirportField, dt: float, cam: Camera3D, sky: Dictionary) -> void:
	var eye := cam.global_position if cam != null else Vector3(0, 52, 92); var night: float = sky.night; var dim_day: float = maxf(night, clampf(1.2 - float(sky.vis) / 6000.0, 0.0, 0.7)); var running: bool = t.mode == "run"
	var wants := 1.0 if running and t.units[0].via.is_empty() and t.job.state == "working" else 0.0; t.tools = move_toward(t.tools, wants, dt / (4.5 if t.kind == "deice" else 1.6))
	for u: Unit in t.units:
		var v := u.v; v.px = FieldKit.pixels(cam, v.pos, float(v.d.get("len", 5.0))); var see := v.px > 1.2 and eye.distance_to(v.pos) < float(sky.vis) * 1.6; v.visible = see
		if v.trailer != null: v.trailer.visible = see; v.trailer.detail(v.px > 80.0)
		v.detail(v.px > 80.0); var driving := absf(v.speed) > 0.3; var in_bay: bool = u.done or (t.mode == "out" and u.s < 0.5); t.lit = 0.0 if u.done else 1.0
		var sp := absf(v.speed); var there := t.tools if absf(v.pos.z - (_lane_z(t, u) if running else 1e6)) < 5.0 else 0.0; if t.units.size() == 1: there = t.tools
		match t.kind:
			"plough", "sweep":
				v.tools(there if t.kind == "plough" else 0.0, dt); v.trailer.tools(there, dt); var here := f.surface[t.pair][AirportField.third_of(inverse_lerp(Airport.PAIRS[t.pair].x0, Airport.PAIRS[t.pair].x1, v.pos.x))] as Dictionary if t.pair != "" else {}
				var ahead: float = u.get_meta("mm", 0.0); var mm: float = here.get("snow", 0.0) + here.get("slush", 0.0) * 1.4; ahead = lerpf(ahead, maxf(mm, ahead * 0.985), 1.0 - exp(-dt * 1.5)); u.set_meta("mm", ahead)
				var am := there * clampf(sp / 9.0, 0.0, 1.0) * clampf(ahead / 3.0, 0.0, 1.0); var wet: float = there * clampf(sp / 9.0, 0.0, 1.0) * clampf(float(here.get("water", 0.0)) / 1.2, 0.0, 1.0); var glow := 0.05 * night
				if t.kind == "plough": v.sheet(0.0, maxf(am, wet * 0.5), sp, Vector4(-2.6, 3.0, -5.2, 0.35), Color(.87, .90, .94), glow)
				v.trailer.sheet(0.0, maxf(am * 0.75, wet * 0.6), sp * 0.8, Vector4(-2.0, 2.7, -0.4, 0.25), Color(.87, .90, .94), glow)
				if am + wet > 0.05 and see: _snow_dust(u, am, wet, dt, sp)
				if running and there > 0.3: sounds["plough%d" % u.lane] = ["plough", v.pos, there]; if u.lane % 2 == 0: sounds["brush%d" % u.lane] = ["brush", v.trailer.pos, there]
			"deice", "rubber":
				v.tools(there if t.kind == "deice" else 0.0, dt); var run := there * clampf(sp / (3.0 if t.kind == "deice" else 1.5), 0.0, 1.0)
				if t.kind == "deice": v.sheet(1.0, run * smoothstep(0.9, 1.0, t.tools), sp, Vector4(-17.0, 17.0, 5.05, 0.62), Color(.80, .86, .82), 0.03 * night)
				else: v.sheet(1.0, run, 6.0, Vector4(-2.6, 2.6, 4.9, 0.55), Color(.88, .90, .92), 0.03 * night)
				if run > 0.3 and see and _tick(u, dt, 9.0): puffs.spawn(v.global_transform * Vector3(randf_range(-15, 15) if t.kind == "deice" else randf_range(-2, 2), 0.4, 6.0), Vector3(randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)), randf_range(1.5, 2.8), 1.2, 4.5, Color(.88, .90, .92, .13 if t.kind == "deice" else .30), FieldPuffs.STEAM)
				if run > 0.2: sounds["sprayer"] = ["sprayer", v.pos, run]
		var show_l := 0.0 if in_bay else 1.0; v.shine(lights, eye, show_l, dim_day, sky.t)
		if v.trailer == null and driving and v.px > 3.0: sounds["car%d" % t.id] = ["truck", v.pos, clampf(sp / 14.0, 0.2, 1.0) * (0.5 if t.team == "ops" else 0.8)]
		elif driving and u.lane == 0: sounds["convoy%d" % t.id] = ["truck", v.pos, clampf(sp / 12.0, 0.3, 1.0)]
	if t.kind == "birds" and running and t.units[0].via.is_empty():
		t.bang -= dt
		if t.bang <= 0.0: t.bang = randf_range(5.5, 11.0); _bang(t.units[0].v.pos + Vector3(randf_range(-8, 30), 0, randf_range(-40, 40)))
	_people(t, dt, cam, sky)

func _tick(u: Unit, dt: float, rate: float) -> bool:
	var a: float = u.get_meta("a", 0.0) + dt * rate
	if a >= 1.0: u.set_meta("a", fmod(a, 1.0)); return true
	u.set_meta("a", a); return false

func _snow_dust(u: Unit, snow: float, wet: float, dt: float, sp: float) -> void:
	var a: float = u.get_meta("a", 0.0) + dt * (9.0 + 11.0 * snow); var g := u.v.global_transform; var tg := u.v.trailer.global_transform; var fwd := Units.dir(u.v.heading)
	while a >= 1.0:
		a -= 1.0; var col := Color(.88, .91, .95, .34 * snow) if snow > wet * 0.5 else Color(.80, .84, .88, .22 * wet); var k := FieldPuffs.SNOW
		if randf() < 0.55: puffs.spawn(g * Vector3(randf_range(3.0, 7.0), randf_range(0.6, 1.6), randf_range(-4.5, -2.0)), fwd * sp * 0.5 + Vector3(0, randf_range(0.6, 2.4), randf_range(1.5, 5.5)), randf_range(1.6, 3.2), 1.6, randf_range(6.0, 10.0), col, k)
		else: puffs.spawn(tg * Vector3(randf_range(-2.6, 3.2), 0.5, randf_range(1.0, 4.5)), fwd * sp * 0.45 + Vector3(randf_range(-1, 1), randf_range(0.4, 1.6), randf_range(0, 3)), randf_range(1.4, 2.8), 1.3, randf_range(5.0, 8.5), Color(col, col.a * 0.8), k)
	u.set_meta("a", a)

func _bang(at: Vector3) -> void:
	var p := at + Vector3(0, randf_range(22.0, 38.0), 0); bangs.append({"pos": p, "t": 0.0, "from": at}); puffs.spawn(p, Vector3.ZERO, 0.16, 7.0, 9.0, Color(1.0, .85, .55), FieldPuffs.FLASH)
	for i in 5: puffs.spawn(p + Vector3(randf_range(-.6, .6), randf_range(-.6, .6), randf_range(-.6, .6)), Vector3(randf_range(-2, 2), randf_range(-1, 2), randf_range(-2, 2)), randf_range(4.0, 7.5), 1.2, randf_range(3.5, 6.5), Color(.80, .80, .78, .42), FieldPuffs.SMOKE)
	for i in 6: puffs.spawn(at + Vector3(0, 2, 0) + (p - at - Vector3(0, 2, 0)) * (i / 6.0), Vector3(randf_range(-.3, .3), .2, randf_range(-.3, .3)), randf_range(1.5, 3.0), .3, 1.2, Color(.8, .8, .78, .25), FieldPuffs.SMOKE)

func _people(t: Team, dt: float, cam: Camera3D, sky: Dictionary) -> void:
	for b in bangs: b.t += dt
	while not bangs.is_empty() and bangs[0].t > 6.0: bangs.pop_front()
	if t.team != "electric": return
	var v: FieldVehicle = t.units[0].v; var out: bool = absf(v.speed) < 0.25 and (t.mode == "run" and t.units[0].via.is_empty() or t.mode == "spot" and t.units[0].s > t.units[0].way.len - 6.5) and t.job.state == "working"
	t.near_t = t.near_t + dt if out else 0.0
	if t.walkers.is_empty(): var k := FieldVehicle.new().setup("kneeler"); add_child(k); t.walkers.append(k)
	var k: FieldVehicle = t.walkers[0]; k.visible = t.near_t > 1.2 and FieldKit.pixels(cam, v.pos, 1.4) > 1.5
	if not k.visible: return
	var spot: Vector3
	if t.mode == "run": var q: Dictionary = Airport.PAIRS[t.pair]; spot = Vector3(q.x0 + roundf((v.pos.x + 4.0 - q.x0) / LAMP_STEP) * LAMP_STEP, 0, q.z + 24.3 - 0.55); k.place(spot, 180.0, 0.0)
	else: spot = v.pos + Units.dir(v.heading) * 6.6; spot.y = -0.05; k.place(spot, v.heading, 0.0)
	if float(sky.night) > 0.25: lights.add(spot + Vector3(0, 1.2, 0) + Units.dir(k.heading) * 0.35, Color(.9, .95, 1), .12, 1.3, 0.5 * lights.dim(spot.distance_to(cam.global_position) if cam else 500.0)); lights.pool(spot - Units.dir(k.heading) * .4, Units.dir(k.heading), 4.0, 3.2, Color(.9, .95, 1), .5)

## sim/vehicles.gd has its own parked Ops truck: hide it while ours is out with the same number.
func _handshake() -> void:
	var out := teams.any(func(t): return t.team == "ops" and t.south and not (t.mode == "home" and t.units[0].done)); var ac: Variant = Game.main.mods.get("aircraft") if Game.main != null and "mods" in Game.main else null
	if ac == null or not is_instance_valid(ac) or not "vehicles" in ac: return
	for v in Sim.vehicles:
		if v.kind != "ops": continue
		var e: Dictionary = ac.vehicles.sim_vis.get(v.id, {}) if ac.vehicles != null and "sim_vis" in ac.vehicles else {}
		if e.has("vis") and out and v.state == "idle": e.vis.visible = false
