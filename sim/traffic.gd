class_name TrafficManager
extends RefCounted
## The schedule: who arrives, who leaves, when and on which stand. Every arrival later turns round as a departure on the
## same stand, so the apron stays plausible for as long as the shift lasts. Seeded: same config, same day.

const P := Aircraft.Phase
const TURNAROUND := {1: [18.0, 30.0], 2: [20.0, 30.0], 3: [26.0, 40.0], 4: [42.0, 62.0]}  ## minutes by stand size
const CALL_AHEAD := 480.0       ## clearance is requested this long before the scheduled push
const MIN_SLOT := 104.0         ## s between landings at full demand
var least := MIN_SLOT           ## the same for this shift; the test of the landing gaps wants more planes than the runway can take
const MAX_BACKLOG := 100.0      ## s of delay in the approach sequence above which new arrivals are held outside
const SHAPE := "res://fun/shift_shape.gd"
const ENTRY_NM := 7.0           ## in-trail spacing at an entry fix

var sim
var plans: FlightPlans
var rng := RandomNumberGenerator.new()
var rate := 30.0                ## movements per hour
var paused := false             ## no new arrivals (tutorials)
var flow_stop := false          ## arrivals held outside while a runway is closed
var pending: Array = []         ## [{slot, spawn, fix, opts}] arrivals that will appear
var turnarounds: Array = []     ## [{ac, swap, sched}] parked arrivals
var _next_slot := 0.0
var _last_dep_slot := 0.0
var _bank_phase := 0.0
var _shape: GDScript = null     ## fun/shift_shape.gd when cfg.shaped: calm start, rush, breather, final push
var _length := 1800.0
var _chk := 0.0
var _entry_last := {}           ## fix -> time of the last spawn there
var _last_ga := -1200.0
var _spawned := 0
var life: Life = null           ## life/life.gd, only in a living shift
var _t0 := 0.0                  ## when the traffic began: 0, or the moment the tower opened after a cold start

func setup(s) -> void:
	sim = s
	var cfg: Dictionary = sim.cfg if "cfg" in sim else {}
	rng.seed = hash("traffic") + int(cfg.get("seed", 1))
	if Life.it != null: Life.it.close()
	life = Life.new(sim, cfg) if Life.wanted(cfg) else null
	plans = _find_plans()
	rate = lerpf(12.0, 60.0, clampf(float(cfg.get("traffic", 0.5)), 0.0, 1.0))
	_bank_phase = rng.randf() * TAU
	_shape = null; _length = maxf(float(cfg.get("minutes", 30.0)) * 60.0, 300.0)
	if cfg.get("shaped", false) and ResourceLoader.exists(SHAPE): # as many movements as the player's desks can use, spread like a story
		_shape = load(SHAPE)
		var desks: Array = cfg.get("desks", [])
		if desks.is_empty(): desks = Airport.POSITIONS.filter(func(p): return Game.staffing.get(p, "AI") == "PLAYER")
		rate = minf(_shape.movements(desks, String(cfg.get("help", "controller")), float(cfg.get("limit", 72.0))) * float(cfg.get("mult", 1.0)), float(cfg.get("limit", 72.0)))
	pending.clear(); turnarounds.clear(); _entry_last.clear()
	paused = false; flow_stop = false; _chk = 0.0; _spawned = 0; _last_ga = -1200.0; _t0 = 0.0
	LongStay.clear()
	if String(cfg.get("tutorial", "")) != "" or cfg.get("empty", false): paused = true; LongStay.setup(self); return
	if cfg.get("cold_start", false):        # parked aircraft only; nobody calls before open_airport()
		_fleet(); paused = true
		for a in sim.aircraft: a.tags.call_at = INF
		LongStay.setup(self); return
	if life != null: life.prepare()
	_populate(); LongStay.setup(self)

## Cold start: the tower has just opened. The parked aircraft may call from now on and the first arrivals are on their way.
func open_airport() -> void:
	if not paused: return
	paused = false; _t0 = sim.time; var i := 0; var last: Aircraft = null
	for a in sim.aircraft:
		if a.phase != P.PARKED or a.is_arrival: continue
		a.sched_time += _t0; a.tags.call_at = maxf(_t0 + 5.0 + i * 24.0, a.sched_time - CALL_AHEAD * rng.randf_range(0.8, 1.2)); i += 1
		if last == null and Airport.stands[a.stand].kind in ["gate", "remote"]: last = a
	if last != null: _stage_push(last, 6.0)
	_arrivals(300.0)

func _find_plans() -> FlightPlans:
	for n in ["flight_plans", "plans"]:
		var m = sim.get(n)
		if m is FlightPlans and m.sim == sim and m._next_id == 1: return m
	var p := FlightPlans.new(); p.setup(sim); return p

# ------------------------------------------------------------------ helpers
func arr_rwy() -> String:
	var a: Array = sim.rwy_config.get("arr", [])
	return _emptier(a, true) if not a.is_empty() else ("27R" if sim.rwy_config.get("flow", "WEST") == "WEST" else "09L")

func dep_rwy(fix := "") -> String:
	var a: Array = sim.rwy_config.get("dep", [])
	return _emptier(a, false, fix) if not a.is_empty() else ("27L" if sim.rwy_config.get("flow", "WEST") == "WEST" else "09R")

## Both runways in use for the same thing: the one that fewer aircraft are planned for.
func _emptier(l: Array, landing: bool, fix := "") -> String:
	if l.size() == 1: return l[0]
	var n := {}
	for r in l: n[r] = 100 if sim.closed_runways.has(Airport.RWY[r].pair) else 0
	for a in sim.aircraft: if a.is_arrival == landing and n.has(a.assigned_runway) and (not landing or not a.on_ground): n[a.assigned_runway] += 1
	var side := int(FlightPlans.FIX_SIDE.get(fix, 0))      # leaving to the north from the northern runway keeps the routes apart: worth two places in the queue
	if side != 0: for r in l: if (Airport.RWY[r].thr.z < Airport.RWY["27L"].thr.z - 50.0) != (side > 0): n[r] += 2
	var best: String = l[0]
	for r in l: if n[r] < n[best]: best = r
	return best

func headwind(rwy: String) -> float:
	return sim.wx.components(Airport.RWY[rwy].hdg).x

func transit(fix: String, type: String, rwy: String) -> float:
	return ApproachGeometry.plan_time(type, ApproachGeometry.length(ApproachGeometry.nominal(fix, rwy)), headwind(rwy))

## How busy moment t is, 1 = average: banks about 45 minutes apart, or the beats of a shaped shift.
func demand(t: float) -> float:
	if DayCurve.on_sim(sim): return DayCurve.demand(self, t)          # endless play: by the clock hour and the weekday
	if _shape != null: return _shape.intensity((t - _t0) / _length, life.beats() if life != null else _shape.BEATS)
	return 1.0 + 0.38 * sin(t / 2700.0 * TAU + _bank_phase)

## Mean seconds between landings at time t.
func _interval(t: float) -> float:
	if DayCurve.on_sim(sim): return maxf(least, DayCurve.after(self, t, rng.randf_range(0.72, 1.28)) - t)
	var bank := demand(t)
	return maxf(least, 3600.0 / (rate * 0.5 * bank) * rng.randf_range(0.72, 1.28))

func taken_stands(except: Aircraft = null) -> Array:
	var out := []
	for a in sim.aircraft:
		if a == except or a.stand == "": continue
		if a.is_arrival or a.phase in [P.PARKED, P.PUSHBACK]: out.append(a.stand)
	for p in pending:
		if p.has("stand"): out.append(p.stand)
	out.append_array(Firm.shut_stands())                                   # what the company has not built yet
	return out

func stand_free(id: String, except: Aircraft = null) -> bool:
	return Airport.stands.has(id) and not taken_stands(except).has(id)      # planes that stay for days make room, see LongStay.tick

## A stand for a type; varies the choice so the gates do not fill from one end.
func pick_stand(type: String, cargo := false, except: Aircraft = null) -> String:
	var taken := taken_stands(except)
	var extra := taken.duplicate()
	for id in Airport.stands:
		if not extra.has(id) and rng.randf() < 0.55: extra.append(id)
	var long := LongStay.stands(); extra.append_array(long)              # planes that stay for days; a flight that finds nothing else gets their place
	var s: String = Airport.find_stand(type, extra, cargo)
	if s != "" and (Airport.stands[s].size == int(AircraftTypes.get_type(type).size) or AircraftTypes.get_type(type).size == 2): return s
	s = Airport.find_stand(type, taken + long, cargo)
	if s == "" and LongStay.make_room(type, cargo): s = Airport.find_stand(type, taken + LongStay.stands(), cargo)
	return s

func _is_cargo(ac: Aircraft) -> bool:
	return FlightPlans.airline(ac.airline).get("cargo", false)

func _night() -> bool:
	return sim.hour >= 22.0 or sim.hour < 6.0

func _flight_kind(for_arrival: bool) -> Dictionary:
	if life != null and not life.mix().is_empty(): return _day_kind(life.mix())
	var r := rng.randf(); var heavy := rate > 48.0
	if r < (0.16 if _night() else 0.07): return {"cargo": true}
	if r < 0.92 or _night() or (heavy and rng.randf() < 0.6): return {}
	if sim.time - _last_ga < 900.0: return {}
	return {"ga": true, "light": 0.0 if heavy or (for_arrival and rate > 36.0) else 0.3}

## The mix of a kind of day: {cargo, ga: share of flights, light: share of those, heavy: how many of the cargo flights are big}
func _day_kind(m: Dictionary) -> Dictionary:
	var r := rng.randf()
	if r < float(m.get("cargo", 0.07)): return {"cargo": true, "sizes": [4]} if rng.randf() < float(m.get("heavy", 0.3)) else {"cargo": true}
	if r < float(m.get("cargo", 0.07)) + float(m.get("ga", 0.0)): return {"ga": true, "light": float(m.get("light", 0.3))}
	return {}

## One particular flight on its way in, `later` seconds after the soonest moment. then(ac) runs when it appears on the radar.
func invite(opts: Dictionary, later := 0.0, then := Callable()) -> void:
	var best := "KELPP"; var bs := -INF
	for f in Airport.ARR_FIXES:
		if opts.has("fix") and opts.fix != f: continue
		var clear: float = sim.time - _entry_last.get(f, -400.0)
		for p in pending: if p.fix == f: clear = minf(clear, absf(p.spawn - sim.time - later))
		if clear > bs: bs = clear; best = f
	var spawn: float = sim.time + later
	pending.append({"slot": spawn + transit(best, str(opts.get("type", "A320")), arr_rwy()), "spawn": spawn, "fix": best, "opts": opts.merged({"fix": best}, true), "then": then})
	pending.sort_custom(func(a, b): return a.spawn < b.spawn)

func detach() -> void:
	if life != null: life.close(); life = null
	LongStay.clear()

func _add_aircraft(ac: Aircraft) -> void:
	sim.add_aircraft(ac)

# ------------------------------------------------------------------ parked aircraft and departures
func park(ac: Aircraft, stand: String) -> void:
	ac.stand = stand; ac.pos = Airport.stand_pos(stand, ac.type); ac.heading = 180.0; ac.track = 180.0
	ac.phase = P.PARKED; ac.on_ground = true; ac.gear = 1.0; ac.controller = &"DEL"; ac.checked_in = false
	ac.engines_on = false; ac.lights.nav = true; ac.request = &""

func add_departure(opts: Dictionary, sched: float, stand := "") -> Aircraft:
	var ac := plans.make_departure(opts)
	if stand == "": stand = pick_stand(ac.type, opts.get("cargo", false) or _is_cargo(ac))
	if stand == "": plans.release(ac); return null
	park(ac, stand)
	ac.sched_time = sched; ac.assigned_runway = dep_rwy(ac.fix)
	ac.tags.call_at = maxf(sim.time + 2.0, sched - CALL_AHEAD * rng.randf_range(0.8, 1.2))
	_add_aircraft(ac)
	return ac

## Next free push time at or after t, so that the scheduled pushes never bunch up more than the field can take.
func _dep_slot(t: float) -> float:
	var gap := maxf(75.0, 3600.0 / (rate * 0.5) * (0.55 if DayCurve.on_sim(sim) or _shape == null else 0.7 / demand(t)))
	var times := []
	for a in sim.aircraft:
		if not a.is_arrival and a.phase == P.PARKED: times.append(a.sched_time)
	for x in turnarounds: times.append(x.sched)
	times.sort()
	for x in times:
		if absf(x - t) < gap: t = x + gap
	return t

func _populate() -> void:
	var n_dep := rate * 0.5
	_fleet()
	# ---- some are already on their way (their state is reached through the same commands as in play)
	var early: Array = sim.aircraft.filter(func(a): return a.phase == P.PARKED and Airport.stands[a.stand].kind in ["gate", "remote"])
	var moving := clampi(int(round(n_dep / 8.0)), 1, 4)
	if not early.is_empty(): _stage_push(early.pop_front())
	if early.size() > 2: _stage_push(early.pop_front(), 25.0)
	for i in moving: _stage_taxi(i)
	# ---- arrivals already in the system
	_arrivals(62.0)

func _arrivals(first: float) -> void:
	_next_slot = _t0 + first + rng.randf() * 35.0
	for i in 24:
		if _next_slot > _t0 + 1500.0: break
		_schedule_arrival(_next_slot, true)
		_next_slot += maxf(_interval(_next_slot), 150.0 if _next_slot < _t0 + 700.0 else 0.0)   # the first ones are too close in to be re-spaced

func _fleet() -> void:
	if DayCurve.on_sim(sim): DayCurve.fleet(self); return
	var n_dep := rate * 0.5
	# ---- a fleet on the stands: enough departures for the first 35-40 minutes
	var count := clampi(int(round(n_dep * 0.62)), 4, 19)
	var t := 60.0
	for i in count:
		var kind := _flight_kind(false)
		if i < 3: kind = {}
		var ac := add_departure(kind.merged({"clean": i < 2}), 0.0)
		if ac == null: continue
		ac.sched_time = t
		ac.tags.call_at = maxf(rng.randf_range(4.0, 14.0) + i * 22.0, t - CALL_AHEAD * rng.randf_range(0.8, 1.2))
		t += maxf(80.0, 3600.0 / n_dep * rng.randf_range(0.6, 1.25) / (demand(t) if _shape != null else 1.0))

## Cleared and ready: will ask for the push within the first seconds.
func _stage_push(ac: Aircraft, delay := 8.0) -> void:
	_give_clearance(ac)
	ac.controller = &"GND"; ac.checked_in = false
	ac.sched_time = _t0 + delay; ac.tags.call_at = _t0 + delay

func _give_clearance(ac: Aircraft) -> void:
	var c := FlightPlans.correct(ac)
	ac.sid = c.sid; ac.cruise_fl = c.cruise; ac.squawk = c.squawk; ac.initial_alt = c.alt
	ac.plan_errors = []; ac.has_clearance = true; ac.assigned_runway = dep_rwy(ac.fix)
	ac.tags.cleared_dep = true

## A departure that has already left its stand, some way along the route to the runway.
func _stage_taxi(i: int, more := {}) -> void:
	var ac := plans.make_departure({"clean": true, "sizes": [3, 2] if i % 2 == 0 else [2, 3, 4]}.merged(more))
	var rwy := dep_rwy(ac.fix); var en: Dictionary = Airport.entries(rwy)[0]
	var start := pick_stand(ac.type)
	if start == "": plans.release(ac); return
	var east: bool = Airport.nodes[en.node].p.x > 0.0
	var full: Array = Airport.route("K_S" + start, en.node, {"heading": 90.0 if east else 270.0})
	if full.size() < 5: plans.release(ac); return
	# first one is nearly at the runway, the others are spread out behind it
	var back := [2, 5, 8, 11][i] as int
	var k := clampi(full.size() - 1 - back, 0, full.size() - 3)
	var r: Array = full.slice(k)
	var p0: Vector3 = Airport.nodes[r[0]].p; var p1: Vector3 = Airport.nodes[r[1]].p
	ac.pos = p0.lerp(p1, 0.25); ac.heading = Units.bearing(p0, p1); ac.track = ac.heading
	for o in sim.aircraft:
		if o.phase != P.PARKED and Units.dist_h(o.pos, ac.pos) < 130.0: plans.release(ac); return
	_give_clearance(ac)
	ac.stand = ""; ac.phase = P.TAXI_OUT; ac.controller = &"GND"; ac.checked_in = true; ac.engines_on = true; ac.thrust = 0.2
	ac.lights = {"nav": true, "beacon": true, "strobe": false, "landing": false, "taxi": true}; ac.flaps = 0.35
	ac.sched_time = -120.0 - 60.0 * i
	_add_aircraft(ac)      # the simulation lays the route from here to the full-length entry
	ac.request = &""

# ------------------------------------------------------------------ arrivals
func _schedule_arrival(slot: float, initial := false) -> void:
	var kind := _flight_kind(true) if not DayCurve.on_sim(sim) else DayCurve.kind(self, slot)
	var rwy := arr_rwy()
	var probe := {}
	# choose the entry fix that keeps the streams apart, then an operator that would come from there
	var best := ""; var bs := -INF
	for f in Airport.ARR_FIXES:
		var sp := slot - transit(f, "A320", rwy)
		var clear := INF
		for p in pending:
			if p.fix == f: clear = minf(clear, absf(p.spawn - sp))
		clear = minf(clear, sp - _entry_last.get(f, -INF))
		if initial and sp < _t0: clear = 400.0
		var score: float = minf(clear, 400.0) + rng.randf() * 260.0 * {"MOSSI": 1.25, "WINDR": 0.9, "KELPP": 1.1, "HARBR": 1.0}[f]
		if clear < 130.0: score -= 1000.0
		if score > bs: bs = score; best = f
	probe = {"slot": slot, "fix": best, "opts": kind.merged({"fix": best})}
	probe.spawn = slot - transit(best, "A320", rwy)
	pending.append(probe)
	if initial and probe.spawn <= _t0:
		pending.erase(probe); _place_inbound(probe, slot - _t0)
	pending.sort_custom(func(a, b): return a.spawn < b.spawn)

func _new_arrival(p: Dictionary) -> Aircraft:
	var ac := plans.make_arrival(p.opts)
	var st := pick_stand(ac.type, _is_cargo(ac))
	if st == "" and int(ac.perf().size) != 3: # no room for this one: an ordinary narrow-body instead
		plans.release(ac); ac = plans.make_arrival({"fix": p.fix, "sizes": [3, 2]}); st = pick_stand(ac.type)
	if st == "": plans.release(ac); return null
	ac.stand = st; ac.sched_time = p.slot
	if ac.airline == "": _last_ga = sim.time
	ac.assigned_runway = arr_rwy(); ac.phase = P.ARRIVAL; ac.on_ground = false
	ac.engines_on = true; ac.thrust = 0.25; ac.gear = 0.0
	ac.lights = {"nav": true, "beacon": true, "strobe": true, "landing": false, "taxi": false}
	return ac

## Shift start: puts an arrival part-way along its pattern, `togo_s` seconds from landing.
func _place_inbound(p: Dictionary, togo_s: float) -> void:
	var ac := _new_arrival(p)
	if ac == null: return
	var rwy := ac.assigned_runway
	var pts := ApproachGeometry.nominal(ac.fix, rwy)
	var total := ApproachGeometry.length(pts); var hw := headwind(rwy)
	var lo := 0.0; var hi := total
	for i in 24:
		var m := (lo + hi) * 0.5
		if ApproachGeometry.plan_time(ac.type, m, hw) < togo_s: lo = m
		else: hi = m
	var togo := lo; var at := ApproachGeometry.at_to_go(pts, togo)
	var dn: Vector2 = at[0]
	ac.pos = ApproachGeometry.from_dn(dn, rwy)
	ac.heading = ApproachGeometry.hdg_dn(at[1], rwy); ac.track = ac.heading
	ac.ias = ApproachGeometry.plan_ias(ac.type, togo)
	ac.checked_in = true; ac.controller = &"APP"
	if absf(dn.y) < 0.05:
		dn.y = 0.0; ac.pos = ApproachGeometry.from_dn(dn, rwy)
		ac.pos.y = Airport.glide_y(dn.x * Units.M_PER_NM)
		if ac.alt() > 3000.0: ac.pos.y = Units.y_from_alt(3000.0)
		ac.heading = Airport.RWY[rwy].hdg; ac.track = ac.heading
		ac.phase = P.FINAL; ac.established = true; ac.approach_runway = rwy; ac.approach_kind = "ILS"; ac.asg_alt = 3000.0
		ac.asg_speed = 180.0 if dn.x > 6.0 else -1.0
		ac.gear = 1.0 if dn.x < 7.0 else 0.0; ac.flaps = 1.0 if dn.x < 6.0 else 0.4; ac.lights.landing = true
		ac.vs = -720.0 if ac.alt() < 2990.0 else 0.0
		if dn.x < 8.5: ac.controller = &"TWR"; ac.checked_in = false; ac.tags.call_at = sim.time + rng.randf_range(3.0, 9.0)
	else:
		var far := not ApproachGeometry.is_near(ac.fix, rwy)
		var a := ApproachGeometry.plan_alt(togo, far)
		ac.pos.y = Units.y_from_alt(a)
		ac.asg_alt = ceilf(a / 1000.0) * 1000.0 if togo < 40.0 else 6000.0
		if absf(ac.asg_alt - a) < 40.0: ac.asg_alt = snappedf(a, 1000.0)
		ac.asg_heading = roundf(ac.heading / 5.0) * 5.0; ac.asg_speed = snappedf(ac.ias, 10.0) if ac.ias < 245.0 else -1.0
		ac.flaps = 0.2 if ac.ias < 200.0 else 0.0
		if absf(dn.y) < 2.2 and togo < 14.0: # turning final: it already has its clearance
			ac.approach_runway = rwy; ac.approach_kind = "ILS"; ac.asg_alt = 3000.0; ac.asg_speed = 180.0
		if togo > total - 4.0: ac.checked_in = false; ac.asg_heading = -1.0; ac.asg_alt = -1.0; ac.asg_speed = -1.0; ac.pos.y = Units.y_from_alt(11000.0)
	ac.gs = Units.tas(ac.ias, ac.alt())
	for o in sim.aircraft:
		if o.is_airborne() and Units.dist_nm(o.pos, ac.pos) < 3.6 and absf(o.alt() - ac.alt()) < 1200.0: plans.release(ac); return
	_add_aircraft(ac); _spawned += 1

func _spawn_at_fix(p: Dictionary) -> bool:
	var pos := Airport.fix_pos(p.fix); pos.y = Units.y_from_alt(11000.0)
	for o in sim.aircraft:
		if o.is_airborne() and Units.dist_nm(o.pos, pos) < ENTRY_NM and absf(o.alt() - 11000.0) < 1900.0: return false
	var ac := _new_arrival(p)
	if ac == null: return false
	var via: String = Airport.ARR_FIXES[ac.fix].via
	ac.pos = pos; ac.heading = Units.bearing(pos, Airport.fix_pos(via)); ac.track = ac.heading
	ac.ias = ApproachGeometry.plan_ias(ac.type, 45.0); ac.gs = Units.tas(ac.ias, 11000.0)
	ac.controller = &"APP"; ac.checked_in = false    # flies its STAR: down to 6000 by the inner fix, then outbound
	ac.tags.call_at = sim.time + rng.randf_range(2.0, 7.0)
	_entry_last[p.fix] = sim.time
	_add_aircraft(ac); _spawned += 1
	if p.get("then", Callable()).is_valid(): p.then.call(ac)
	return true

# ------------------------------------------------------------------ running
func step(dt: float) -> void:
	_chk -= dt
	if _chk > 0.0: return
	_chk = 1.0
	_retire()
	_turnround(); LongStay.tick(self)
	if paused: return
	while _next_slot < sim.time + 1500.0:
		_schedule_arrival(_next_slot); _next_slot += _interval(_next_slot)
	if Outage.half():                        # Center lets half as many through: for them the clock runs at half speed
		for p in pending: p.spawn += 0.5; p.slot += 0.5
		_next_slot += 0.5
	var due := pending.filter(func(p): return p.spawn <= sim.time)
	for p in (due if not flow_stop and _inbound() <= 12 else []): # the first one the line has room for; the others wait outside
		var waited: float = sim.time - float(p.get_or_add("since", sim.time))      # nobody waits for ever because smaller ones fit in; a flight that was sent for comes sooner
		if _delay(p) > MAX_BACKLOG + (waited if p.has("then") else minf(waited * 0.25, 50.0)): continue
		if _spawn_at_fix(p): pending.erase(p)
		elif sim.time - p.spawn > 240.0: pending.erase(p)
		return
	if due.is_empty() and not flow_stop: return
	for p in pending: p.spawn += 1.0; p.slot += 1.0          # Center keeps the next ones outside for now
	_next_slot += 1.0

## Seconds this one would have to lose behind those who are here already, or would make somebody else lose.
func _delay(p: Dictionary) -> float:
	var ai = sim.modules.get("ai_controllers") if "modules" in sim else null; var rwy := arr_rwy(); var type := str(p.opts.get("type", "A320"))
	return ai.approach.delay_with(transit(p.fix, type, rwy), type, rwy) if ai is AIControllers else 0.0

func _backlog() -> float:
	var ai = sim.modules.get("ai_controllers") if "modules" in sim else null
	return ai.approach.backlog() if ai is AIControllers else 0.0

func _inbound() -> int:
	var n := 0
	for a in sim.aircraft: n += int(a.is_arrival and a.is_airborne())
	return n

func _retire() -> void:
	for a in sim.aircraft.duplicate():
		if a.is_arrival or a.on_ground or a.phase == P.CRASHED: continue
		var d := Vector2(a.pos.x, a.pos.z).length() / Units.M_PER_NM
		if (a.controller == &"CTR" and (d > 34.0 or a.alt() > 15000.0 and d > 20.0)) or d > 48.0:
			plans.release(a); sim.remove_aircraft(a)

func _turnround() -> void:
	var broken: Aircraft = null
	for a in sim.aircraft:
		if a.phase != P.ARRIVED or a.tags.has("turn"): continue
		if a.tags.has("towed"): # the tug has brought it here after an emergency: it goes nowhere for now
			if sim.time - float(a.tags.get("arrived_time", 0.0)) > 60.0 and a != Game.selected: broken = a
			continue
		a.tags.turn = true
		var span: Array = TURNAROUND[int(a.perf().size)]
		var sched := _dep_slot(DayCurve.leave_at(self, a, sim.time + rng.randf_range(span[0], span[1]) * 60.0))
		turnarounds.append({"ac": a, "sched": sched, "swap": sim.time + rng.randf_range(100.0, 200.0)})
	if broken != null: plans.release(broken); sim.remove_aircraft(broken); LongStay.keep(broken)
	for x in turnarounds.duplicate():
		if sim.time < x.swap or x.ac == Game.selected and sim.time < x.swap + 120.0: continue
		turnarounds.erase(x)
		if not sim.aircraft.has(x.ac): continue
		_swap(x.ac, x.sched)

## The same aeroplane gets its next flight number.
func _swap(old: Aircraft, sched: float) -> void:
	var o := {"type": old.type, "airline": old.airline, "reg": old.reg}
	if old.airline == "": o = {"type": old.type, "ga": true, "reg": old.reg}
	var pos := old.pos; var hdg := old.heading
	plans.release(old); sim.remove_aircraft(old)
	var ac := add_departure(o, sched, old.stand)
	if ac: ac.pos = pos; ac.heading = hdg; ac.track = hdg

## The stand an arrival was promised may still be occupied; Ground asks for another one here.
func reassign_stand(ac: Aircraft) -> String:
	var s := pick_stand(ac.type, _is_cargo(ac))      # its own stand counts as taken: it is another one that is wanted
	if s != "": ac.stand = s
	return s

# ------------------------------------------------------------------ for a shift director
## Something to do soon: the next parked departure that has not called yet calls within a few seconds. Returns it, or null.
func bring_forward(within := 600.0) -> Aircraft:
	var best: Aircraft = null
	for a in sim.aircraft:
		if a.phase != P.PARKED or a.is_arrival or a.request != &"" or a.has_clearance or a.controller != &"DEL": continue
		var at: float = a.tags.get("call_at", INF)
		if at < sim.time + 12.0 or at > sim.time + within: continue
		if best == null or at < best.tags.call_at: best = a
	if best != null:
		best.sched_time -= best.tags.call_at - sim.time - 4.0; best.tags.call_at = sim.time + 4.0
	return best

## Breathing space: nobody new appears at the edge of the radar, and nobody new calls Delivery, for this many seconds.
func hold_back(seconds: float) -> void:
	for p in pending: p.spawn += seconds; p.slot += seconds
	_next_slot += seconds
	for a in sim.aircraft:
		if a.phase == P.PARKED and a.request == &"" and not a.has_clearance and a.tags.get("call_at", 0.0) > sim.time: a.tags.call_at += seconds; a.sched_time += seconds

func report() -> Dictionary:
	return {"rate": rate, "spawned": _spawned}.merged(life.report() if life != null else {})
