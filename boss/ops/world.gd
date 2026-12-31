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
## It stays where it is, whatever anybody tells it
static func hold(a: Aircraft) -> void: brake(a); if Sim.commands != null: Sim.commands.clear_request(a); a.tags.excursion = true; a.gs = 0.0
static func roll(a: Aircraft) -> void: a.tags.erase("excursion"); a.holding = false; var st := Sim.state_of(a); if st != null: st.hold_cmd = false
static func gone(a: Aircraft) -> void: Sim.traffic.plans.release(a); Sim.remove_aircraft(a)
static func well(a: Aircraft) -> void: a.emergency = ""; a.on_fire = false; for t: String in ["gear_stuck", "event_go_around", "excursion", "want"]: a.tags.erase(t)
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
	var a := o.plane(); if a != null: if a.tags.has("excursion"): roll(a)
	if a != null: well(a)
	engines_home(o)

# ------------------------------------------------------------------ off the runway
## Lets it run on by itself in a curve into the grass, until it stands. The place where it stops is the same in the light simulation of the tests
static func slide(o: BossOp, a: Aircraft, side: String, how: String) -> void:
	var st: Variant = Sim.state_of(a); if st == null: return
	var s := -1.0 if side == "left" else 1.0; var run := {"v": maxf(18.0, a.gs * Units.MS_PER_KT), "out": 0.0, "id": o.i.id}
	a.tags.driver = func(ac: Aircraft, sst: Variant, dt: float) -> bool:
		run.v = maxf(0.0, run.v - (3.4 if run.out > 12.0 else 1.9) * dt); var turn: float = s * (7.0 if how == "side" else 1.5) * dt * clampf(run.v / 20.0, 0.0, 1.0)
		if absf(run.out) < 40.0: ac.heading = fposmod(ac.heading + turn, 360.0)
		var d := Units.dir(ac.heading); ac.pos += d * run.v * dt; run.out += absf(turn) * 1.2; ac.gs = run.v / Units.MS_PER_KT; sst.v = run.v; ac.track = ac.heading
		return run.v > 0.0
## Where it stands now for good
static func set_off(o: BossOp, a: Aircraft, side: String, how: String) -> void:
	if not o.b.with_cars:
		var r: Dictionary = Airport.RWY[a.assigned_runway] if Airport.RWY.has(a.assigned_runway) else Airport.RWY[o.b.w.landing()]; var d := Units.dir(r.hdg); var out := Units.dir(r.hdg + (90.0 if side == "right" else -90.0))
		a.pos = (r.thr as Vector3) + d * (float(r.len) * 0.62 if how == "side" else float(r.len) + 70.0) + out * (46.0 if how == "side" else 18.0); a.pos.y = 0.0; a.heading = r.hdg + (24.0 if side == "right" else -24.0)
	hold(a)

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
