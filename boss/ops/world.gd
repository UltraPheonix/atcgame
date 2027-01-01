class_name BossOpWorld
extends RefCounted
## What a large emergency does to the simulated airport: the plane that comes, goes round, stops and is towed away, the engines on the road, a plane that comes back out of a file.

const P := Aircraft.Phase

# ------------------------------------------------------------------ the plane
## on: it goes round again instead of landing
static func up(a: Aircraft, on: bool) -> void:
	if on: a.tags.event_go_around = true
	else: a.tags.erase("event_go_around")
static func brake(a: Aircraft) -> void: var st := Sim.state_of(a); if st != null: st.hold_cmd = true; a.holding = true
## It stops on the runway, straight ahead. One without a nose wheel does not take the fast exit first and lie down on the taxiway
static func halt(a: Aircraft) -> void:
	var st: Variant = Sim.state_of(a); var r: Dictionary = Airport.RWY.get(a.approach_runway, {}); if a.tags.has("left") or st == null or r.is_empty() or Airport.pair_of(a.pos, 14.0) == "" or absf(Units.turn(a.heading, r.hdg)) > 4.0: brake(a); return
	var run := {"v": a.gs * Units.MS_PER_KT}; var dec: float = maxf(1.7, run.v * run.v / 2.0 / maxf(40.0, Sim.ground._exit_start(Airport.exits(r.id)[-1]) - 45.0 - Airport.rwy_local(r.id, a.pos).x)); a.tags.halted = true; brake(a)
	a.tags.driver = func(ac: Aircraft, sst: Variant, dt: float) -> void:
		run.v = maxf(0.0, run.v - dec * dt); ac.pos += Units.dir(r.hdg) * run.v * dt; ac.gs = run.v / Units.MS_PER_KT; ac.ias = ac.gs; sst.v = run.v; ac.pitch = move_toward(ac.pitch, 0.0, 2.0 * dt); ac.bank = move_toward(ac.bank, 0.0, 4.0 * dt)      # and it goes on standing there, until somebody rolls or pulls it
## It stays where it is, whatever anybody tells it
static func hold(a: Aircraft) -> void: brake(a); if Sim.commands != null: Sim.commands.clear_request(a); a.tags.excursion = true; a.gs = 0.0
static func roll(a: Aircraft) -> void:
	a.tags.erase("driver"); a.tags.erase("excursion"); a.holding = false; var st := Sim.state_of(a); if st == null: return
	st.hold_cmd = false; if a.tags.has("halted"): _to_exit(a, st, Airport.RWY[a.approach_runway])
static func gone(a: Aircraft) -> void: Sim.traffic.plans.release(a); Sim.remove_aircraft(a)
static func well(a: Aircraft) -> void: a.emergency = ""; a.on_fire = false; for t: String in ["gear_stuck", "event_go_around", "excursion", "want", "engines_wait"]: a.tags.erase(t)
## s until it lands, as far as anybody can say
static func eta(a: Aircraft) -> float: return float(a.tags.left) if a.tags.has("left") else 50.0 + Units.dist_nm(a.pos, Vector3.ZERO) / 160.0 * 3600.0
static func engine(a: Aircraft) -> String: return "left" if a.id % 2 == 0 else "right"

## A plane out of a file: the same flight at the same place. In the air it starts on the way in, as far out as it was
static func put_back(o: BossOp, p: Dictionary) -> void:
	if not p.has_all(["callsign", "type", "ground", "x", "z"]) or Sim.traffic == null or Sim.by_id(int(o.i.ref.ac_id)) != null: return
	var opts := {"airline": str(p.get("airline", "")), "type": str(p.type), "reg": str(p.get("reg", ""))}; var a: Aircraft = Sim.traffic.plans.make_arrival(opts)
	for k: Array in [["callsign", "callsign"], ["spoken_callsign", "spoken"], ["voice", "voice"], ["origin", "origin"], ["origin_name", "origin_name"], ["pax", "pax"], ["emergency", "emergency"], ["on_fire", "fire"], ["assigned_runway", "rwy"]]: a.set(k[0], Keep.fit(a.get(k[0]), p.get(k[1])))
	a.pos = Vector3(float(p.x), float(p.get("y", 0.0)), float(p.z)); a.heading = float(p.get("hdg", 270.0)); a.track = a.heading; a.gear = float(p.get("gear", 1.0)); a.fuel_min = float(p.get("fuel", 60.0)); a.stand = Sim.traffic.pick_stand(a.type); a.sched_time = Sim.time + 300.0; a.engines_on = false
	if a.assigned_runway == "" or not Airport.RWY.has(a.assigned_runway): a.assigned_runway = o.b.w.landing()
	if bool(p.ground): a.phase = P.VACATING; a.on_ground = true; a.pos.y = 0.0; a.controller = &"TWR"
	else: a.phase = P.ARRIVAL; a.on_ground = false; a.engines_on = true; a.thrust = 0.3; a.ias = 210.0; a.gs = 220.0; a.checked_in = true; a.controller = &"APP"; a.asg_heading = roundf(a.heading); a.asg_alt = maxf(3000.0, snappedf(a.alt(), 1000.0))
	Sim.add_aircraft(a); o.i.ref.ac_id = a.id
	if bool(p.ground) and o.on("stands"): hold(a)
	if not o.b.with_cars and not bool(p.ground): a.tags.left = 240.0; a.tags.total = 240.0; a.tags.from = a.pos
	if o.on("up"): up(a, true)

# ------------------------------------------------------------------ cars
## n engines leave the station. What the field knows about them (water, back when) is in field/field.gd; b.ops.units says for whom they work
static func engines(o: BossOp, n: int) -> void:
	var m: GroundVehicles = Sim.vehicles_mod if o.b.with_cars else null; if m == null: return
	var a := o.plane(); if a != null: m.alert(a, n)
	else: m._trucks_to(o.i.pos + Vector3(18.0, 0, 22.0))
static func engines_home(o: BossOp) -> void: if o.b.with_cars and Sim.vehicles_mod != null and not ["eng1", "eng2", "eng3"].any(func(u: String) -> bool: return o.b.ops.units[u].state in ["way", "there"]): Sim.vehicles_mod.recall()

## Everything it has changed out there is as it was
static func clear(o: BossOp) -> void:
	var a := o.plane(); var back: float = float(o.call("back")) if a != null and o.b.with_cars and o.on("stands") and o.has_method("back") else 0.0
	if back > 0.0: pull(o, a, back); engines_home(o); return      # nobody has got it out of the grass: now somebody does
	if a != null and a.on_ground and a.tags.has("excursion"): roll(a)
	if a != null: well(a); if a.tags.get("towed", true) == false: a.tags.erase("towed")      # the tug was on its way and is not needed any more
	engines_home(o)

# ------------------------------------------------------------------ off the runway
## Lets it run on by itself in a curve into the grass, until it stands. The place where it stops is the same in the light simulation of the tests
static func slide(o: BossOp, a: Aircraft, side: String, how: String) -> void:
	var st: Variant = Sim.state_of(a); if st == null: return
	var s := -1.0 if side == "left" else 1.0; var run := {"v": maxf(18.0, a.gs * Units.MS_PER_KT), "out": 0.0, "id": o.i.id}
	a.tags.driver = func(ac: Aircraft, sst: Variant, dt: float) -> bool:
		run.v = maxf(0.0, run.v - (4.8 if run.out > 12.0 else 1.9) * dt); var turn: float = s * (7.0 if how == "side" else 1.5) * dt * clampf(run.v / 20.0, 0.0, 1.0)
		if absf(run.out) < 26.0: ac.heading = fposmod(ac.heading + turn, 360.0)
		var d := Units.dir(ac.heading); ac.pos += d * run.v * dt; run.out += absf(turn) * 1.2; ac.gs = run.v / Units.MS_PER_KT; sst.v = run.v; ac.track = ac.heading
		return run.v > 0.0
## Where it stands now for good
static func set_off(o: BossOp, a: Aircraft, side: String, how: String) -> void:
	if not o.b.with_cars:
		var r: Dictionary = Airport.RWY[a.assigned_runway] if Airport.RWY.has(a.assigned_runway) else Airport.RWY[o.b.w.landing()]; var d := Units.dir(r.hdg); var out := Units.dir(r.hdg + (90.0 if side == "right" else -90.0))
		a.pos = (r.thr as Vector3) + d * (float(r.len) * 0.62 if how == "side" else float(r.len) + 70.0) + out * (46.0 if how == "side" else 18.0); a.pos.y = 0.0; a.heading = r.hdg + (24.0 if side == "right" else -24.0)
	hold(a)

# ------------------------------------------------------------------ pulled away
const TOW_V := 3.4                       ## m/s: whoever walks beside it has to run a little
const REST := 3.2                        ## it comes back onto the runway as slowly as it went away from it steeply: metres along for each metre across
## A tug drives out to it (sim/vehicles.gd sends one to every plane with this mark)
static func tug_out(o: BossOp, a: Aircraft) -> void: if a != null and o.b.with_cars and not a.tags.has("towed"): a.tags.towed = false
static func hooked(o: BossOp, a: Aircraft) -> bool: return not o.b.with_cars or Sim.vehicles_mod == null or Sim.vehicles_mod.tug_there(a)
## Now it rolls: back onto the runway first (back: m/s, 0 when it stands on it), to the next exit, over the line, and with Ground's way to a stand where it waits for the mechanics,
## the same way as after an ordinary emergency (sim/stories.gd). There it is no flight any more and stays (sim/traffic.gd, sim/long_stay.gd). Returns how many seconds it takes to the line
static func pull(o: BossOp, a: Aircraft, back: float) -> float:
	var st := Sim.state_of(a); var cars: bool = o.b.with_cars and st != null; var r: Dictionary = Airport.RWY[_runway(o, a)]; var beside := back > 0.0
	if not a.is_arrival: a.is_arrival = true; a.tags.erase("rejected")      # it wanted to leave
	a.approach_runway = r.id; a.tags.towed = true; a.tags.tow_v = TOW_V; a.engines_on = false; a.holding = false; if st != null: st.hold_cmd = false
	a.stand = _rest(a); well(a); a.tags.erase("driver"); if beside: a.tags.excursion = true
	if not o.on("groove"): a.gear = 1.0
	var x: float = Airport.rwy_local(r.id, a.pos).x if cars or beside else float(r.len) * 0.55; var s := 0.0
	if beside:
		var c := _curve(a, r); var l := c.get_baked_length(); s = l / back; x = Airport.rwy_local(r.id, c.sample_baked(l)).x
		if cars: a.tags.driver = _backwards(a, r, c, back)
	elif cars and (st.path.size() < 2 or a.tags.has("halted")): _to_exit(a, st, r)
	var e := _exit(r, x); var node: Vector3 = Airport.nodes[e.taxi_node].p; var out: float = Airport.nodes[e.runway_node].p.distance_to(node) * Airport.HOLD_DIST / absf(node.z - r.thr.z)
	s += (maxf(0.0, float(e.dist) - x) + out + float(AircraftTypes.get_type(a.type).nose) * 2.0) / TOW_V
	if not cars: a.tags.erase("excursion"); Sim.set_phase(a, P.TAXI_IN); a.tags.left = s + Airport.route_length(Airport.route(e.taxi_node, "S" + a.stand)) / TOW_V
	return s
## Its tail is over the line
static func over_line(a: Aircraft) -> bool: var st := Sim.state_of(a); return not a.tags.has("driver") and not a.tags.has("excursion") and (st == null or st.on_rwy == "") and Airport.pair_of(a.pos, 30.0) == ""
static func _runway(o: BossOp, a: Aircraft) -> String: return a.approach_runway if Airport.RWY.has(a.approach_runway) else (a.assigned_runway if Airport.RWY.has(a.assigned_runway) else o.b.w.landing())
## Out of everybody's way: over at the freight stands when one of them is free, otherwise the stand it was going to
static func _rest(a: Aircraft) -> String:
	var bad: Array = Sim.traffic.taken_stands(a) + LongStay.stands(); if Game.field != null: bad.append_array(Airport.stands.keys().filter(func(s: String) -> bool: return not Game.field.stand_ok(s)))
	var s := Airport.find_stand(a.type, bad, true); return s if s != "" else (a.stand if a.stand != "" else Sim.traffic.pick_stand(a.type))
static func _exit(r: Dictionary, x: float) -> Dictionary:
	var l: Array = Airport.exits(r.id)
	for e: Dictionary in l: if Sim.ground._exit_start(e) > x + 24.0: return e
	return l[-1]
static func _to_exit(a: Aircraft, st: Variant, r: Dictionary) -> void:
	a.tags.erase("halted"); st.exit = _exit(r, Airport.rwy_local(r.id, a.pos).x); st.v = 0.0; st.a = 0.0; Sim.set_phase(a, P.VACATING); Sim.ground._exit_path(a, st, st.exit, r)
## The way back: the same as it went, tail first, until it stands on the white line with an exit before it
static func _curve(a: Aircraft, r: Dictionary) -> Curve3D:
	var at := Airport.rwy_local(r.id, a.pos); var last: float = Sim.ground._exit_start(Airport.exits(r.id)[-1]) - 45.0
	var d := Units.dir(r.hdg); var to: Vector3 = r.thr + d * minf(at.x - clampf(absf(at.y) * REST, 110.0, 210.0), last); var k := a.pos.distance_to(to) * 0.42
	var c := Curve3D.new(); c.bake_interval = 1.0; c.add_point(a.pos, Vector3.ZERO, -Units.dir(a.heading) * k); c.add_point(to, d * k); return c
static func _backwards(a: Aircraft, r: Dictionary, c: Curve3D, back: float) -> Callable:
	var run := {"s": 0.0, "v": 0.0, "l": c.get_baked_length()}
	return func(ac: Aircraft, st: Variant, dt: float) -> void:
		run.v = move_toward(run.v, minf(back, 0.15 + sqrt(maxf(0.0, 0.4 * (run.l - run.s)))), 0.25 * dt); run.s = minf(run.l, run.s + run.v * dt)
		var p := c.sample_baked(run.s); var v := p - ac.pos; v.y = 0.0; ac.pos = Vector3(p.x, 0.0, p.z); if v.length() > 0.001: ac.heading = fposmod(Units.hdg_of(v) + 180.0, 360.0)
		ac.track = fposmod(ac.heading + 180.0, 360.0); ac.gs = run.v / Units.MS_PER_KT; ac.ias = 0.0; st.v = run.v
		if run.s < run.l - 0.05: return
		ac.heading = r.hdg; ac.track = r.hdg; ac.gs = 0.0; ac.tags.erase("driver"); ac.tags.erase("excursion"); _to_exit(ac, st, r)

# ------------------------------------------------------------------ weather
## A storm comes in so many seconds, stays so long, and then it is as it was. Only where the weather runs on a plan of its own (an ordinary shift); in endless play the sky is not ours
static func can_storm() -> bool: return Sim.weather != null and not Sim.weather.frames.is_empty() and Sim.weather.climate == null
static func storm(in_s: float, len_s: float, near: float) -> void:
	if not can_storm(): return
	var w: Variant = Sim.weather; var f: Dictionary = w._state(Sim.time); f.t = Sim.time; var turn := fposmod(float(f.dir) + 40.0, 360.0); var l := [f]
	l.append(w._with(f, {"t": Sim.time + in_s * 0.6, "cover": 0.9, "ceiling_ft": minf(f.ceiling_ft, 4500.0), "wind_kt": maxf(f.wind_kt, 14.0), "gust_kt": maxf(f.gust_kt, 22.0)}))
	l.append(w._with(l[-1], {"t": Sim.time + in_s, "dir": turn, "wind_kt": lerpf(16.0, 29.0, near), "gust_kt": lerpf(24.0, 46.0, near), "vis_sm": lerpf(5.0, 1.4, near), "ceiling_ft": lerpf(3500.0, 1100.0, near), "cover": 1.0, "precip_rate": lerpf(0.15, 0.95, near), "thunder": true}))
	l.append(w._with(l[-1], {"t": Sim.time + in_s + len_s, "wind_kt": lerpf(14.0, 22.0, near), "gust_kt": lerpf(20.0, 34.0, near)}))
	l.append(w._with(f, {"t": Sim.time + in_s + len_s + 200.0, "dir": turn, "precip_rate": 0.05, "vis_sm": 7.0, "cover": 0.7, "ceiling_ft": 3500.0, "wind_kt": 12.0, "gust_kt": 0.0, "thunder": false}))
	l.append(w._with(l[-1], {"t": Sim.time + in_s + len_s + 700.0, "precip_rate": 0.0, "vis_sm": 10.0})); l.append(w._with(l[-1], {"t": 1e9})); w.frames = l; w.dynamic = true
	Sim.wx.precip = "rain" if Sim.wx.temp_c > 1.0 else "snow"
