class_name ShiftEvents
extends RefCounted
## Things that do not go to plan. One major event at a time, none in the first three minutes, more often with more traffic.
## Each event is a small staged story: a pilot call, an effect on the aircraft or the airfield, an ending, and points.
## `current` describes the running one for panels: {kind, title, text, ac, pair, t0, stage}.

const P := Aircraft.Phase
const KINDS := ["engine", "medical", "fuel", "bird", "radio", "gear", "debris", "vip"]
const WEIGHT := {"engine": 1.0, "medical": 1.5, "fuel": 1.0, "bird": 1.2, "radio": 0.9, "gear": 0.9, "debris": 1.2, "vip": 0.8}
const TITLE := {"engine": "Engine failure", "medical": "Medical emergency", "fuel": "Low fuel", "bird": "Bird strike", "radio": "Radio failure", "gear": "Unsafe landing gear", "debris": "Debris on the runway", "vip": "Priority flight"}
const QUIET_START := 180.0

var sim
var rng := RandomNumberGenerator.new()
var enabled := false
var current := {}
var history: Array = []
var _next := 0.0
var _chk := 0.0
var _alert_id := ""
var _side := {}                          ## a closed runway that waits behind the current story, see step_aside()

func setup(s) -> void:
	sim = s
	var cfg: Dictionary = sim.cfg if "cfg" in sim else {}
	rng.seed = hash("events") + int(cfg.get("seed", 1))
	enabled = cfg.get("events", false); current = {}; _side = {}; history.clear(); _chk = 0.0; _alert_id = ""
	_next = QUIET_START + rng.randf_range(30.0, 200.0) * lerpf(1.6, 0.8, _load())

func _load() -> float:
	return clampf(float((sim.cfg if "cfg" in sim else {}).get("traffic", 0.5)), 0.0, 1.0)

func _mine(p: StringName) -> bool:
	return Game.staffing.get(p, "AI") == "PLAYER"

## Another operations module by file name ("vehicles", "atis", "traffic", "score", "ai_controllers"), or null.
func _mod(n: String):
	return sim.modules.get(n) if "modules" in sim else null

# ------------------------------------------------------------------ choosing
func step(dt: float) -> void:
	_chk -= dt
	if _chk > 0.0: return
	_chk = 1.0
	if Life.it != null: Life.it.second()
	if not current.is_empty(): _run(); _run_side(); return
	if not _side.is_empty(): current = _side; _alert_id = _side.alert; _side = {}; _run(); return
	if not enabled or sim.time < maxf(_next, QUIET_START) or _busy(): return
	var pool := {}
	for k in KINDS:
		var w: float = WEIGHT[k] * (Life.it.weight(k) if Life.it != null else 1.0)
		if w <= 0.0 or k in ["debris", "bird"] and "closed_runways" in sim and not sim.closed_runways.is_empty(): continue      # never both runways at once
		if history.size() > 0 and history[-1].kind == k: w *= 0.1
		if k in ["debris", "radio"] and not _mine(&"TWR"): w *= 0.4
		if _candidate(k) != null or k == "debris": pool[k] = w
	_next = sim.time + 20.0
	if pool.is_empty(): return
	var tot := 0.0
	for k in pool: tot += pool[k]
	var r := rng.randf() * tot
	for k in pool:
		r -= pool[k]
		if r <= 0.0: trigger(k); return

func _pick(f: Callable) -> Aircraft:
	var l: Array = sim.aircraft.filter(func(a): return a.emergency == "" and not a.tags.has("vip") and f.call(a))
	return l[rng.randi() % l.size()] if not l.is_empty() else null

func _candidate(kind: String) -> Aircraft:
	match kind:
		"engine", "bird": return _pick(func(a): return a.phase == P.CLIMB and a.alt() > 500.0 and a.alt() < 2600.0 and a.airline != "")
		"medical", "vip": return _pick(func(a): return a.phase == P.ARRIVAL and a.controller == &"APP" and a.approach_runway == "" and a.pax > 0 and Units.dist_nm(a.pos, Vector3.ZERO) > 14.0)
		"fuel": return _pick(func(a): return a.phase == P.ARRIVAL and a.controller == &"APP" and a.approach_runway == "" and Units.dist_nm(a.pos, Vector3.ZERO) > 18.0)
		"radio": return _pick(func(a): return a.phase == P.FINAL and a.established and not a.cleared_land and _final_nm(a) > 5.0 and _final_nm(a) < 10.5)
		"gear": return _pick(func(a): return a.phase == P.FINAL and a.controller == &"TWR" and a.checked_in and _final_nm(a) > 3.2 and _final_nm(a) < 7.0 and a.airline != "")
	return null

func _final_nm(a: Aircraft) -> float:
	return -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM if a.approach_runway != "" else 99.0

## Something large is going on already and did not cause this: one at a time.
func _busy() -> bool:
	if Life.it == null: return false
	var s := AirportSystems.it
	return s != null and s.trouble != null and s.trouble.large_running() or not Life.it.others.heli.is_empty() or not Life.it.chains.parts.is_empty()

## A closed runway goes on being closed while something that follows from it becomes the story. False when it cannot be left alone.
func step_aside() -> bool:
	if current.get("kind", "") != "debris" or _side.size() > 0: return false
	_side = current; _side.alert = _alert_id; _alert_id = ""; current = {}; return true

# ------------------------------------------------------------------ starting
## Starts an event now, for scripts, tests and the scenario menu. data: ac (Aircraft), pair ("09L/27R"). False when nothing suits.
func trigger(kind: String, data := {}) -> bool:
	if not current.is_empty(): return false
	var a: Aircraft = data.get("ac") if data.get("ac") != null else _candidate(kind)
	if a == null and kind != "debris": return false
	current = {"kind": kind, "title": TITLE.get(kind, kind.capitalize()), "ac": a, "pair": "", "t0": sim.time, "stage": 0, "t": sim.time, "text": "", "mine": false}
	match kind:
		"engine": _engine(a)
		"bird": _bird(a)
		"medical": _medical(a)
		"fuel": _fuel(a)
		"radio": _radio(a)
		"gear": _gear(a)
		"debris": _debris(data)
		"vip": _vip(a, str(data.get("who", "")))
	if current.is_empty(): return false
	history.append({"kind": kind, "time": sim.time, "callsign": a.callsign if a else ""}); current.entry = history[-1]
	if a and kind != "vip": Bus.emergency_started.emit(a, kind)
	current.mine = Airport.POSITIONS.any(func(p): return _mine(p))
	_raise()
	return true

func _raise() -> void:
	var c := current; var vip: bool = c.kind == "vip"
	_alert_id = "event_%d" % int(c.t0)
	sim.raise_alert("info" if vip else "caution", c.kind if c.kind in ["debris", "vip"] else "emergency", c.text, [c.ac] if c.ac else [], _alert_id)
	Bus.toast.emit(c.text, "info" if vip else "warn")

func _say(ac: Aircraft, kind: StringName, data := {}) -> void:
	Radio.pilot_call(ac, kind, data)

func _finish(ok: bool, text: String, pts := 0) -> void:
	var c := current; current = {}
	if _alert_id != "":
		sim.clear_alert(_alert_id)
		_alert_id = ""
	var e: Dictionary = c.get("entry", history[-1]); e.ok = ok; e.text = text
	var sc = _mod("score")
	if sc is ScoreKeeper:
		if c.mine:
			sc.n.emergencies += 1; sc.n.emergencies_ok += int(ok)
			sc.add(pts, text, "event", c.ac if c.ac and sim.aircraft.has(c.ac) else null, true)
	Bus.toast.emit(text, "good" if ok else "bad")
	_next = sim.time + rng.randf_range(0.7, 1.3) * lerpf(1150.0, 480.0, _load())

# ------------------------------------------------------------------ stories
## A departure in trouble becomes an arrival that has to be brought back.
func _return_to_field(a: Aircraft, alt: float) -> void:
	a.is_arrival = true
	a.origin = Airport.ICAO; a.destination = Airport.ICAO; a.origin_name = "Halden Bay"; a.dest_name = "Halden Bay"
	a.star = ""; a.direct_fix = ""; a.asg_alt = maxf(alt, minf(a.asg_alt if a.asg_alt > 0.0 else alt, 5000.0)); a.asg_heading = roundf(a.heading / 5.0) * 5.0
	a.assigned_runway = sim.rwy_config.arr[0] if not sim.rwy_config.arr.is_empty() else a.assigned_runway
	var tr = _mod("traffic")
	if tr is TrafficManager: a.stand = tr.pick_stand(a.type, FlightPlans.airline(a.airline).get("cargo", false), a)
	var st = sim.state_of(a)
	if st != null: st.lat = 1; st.legs = []; st.never_vectored = false; st.last_call = sim.time
	sim.set_phase(a, P.ARRIVAL)
	a.tags.returning = true; a.sched_time = sim.time + 600.0

func _engine(a: Aircraft) -> void:
	a.emergency = "engine"; a.on_fire = rng.randf() < 0.4
	_return_to_field(a, 4000.0)
	current.text = "%s has lost an engine after takeoff and wants to come straight back" % a.callsign
	_say(a, &"MAYDAY", {"intentions": "request vectors for an immediate return"})
	_trucks(a)

func _bird(a: Aircraft) -> void:
	a.emergency = "bird"
	if rng.randf() < 0.5: _return_to_field(a, 4000.0); current.text = "%s hit birds on departure and is coming back" % a.callsign; _say(a, &"PAN", {"intentions": "request vectors back to the field"}); _trucks(a)
	else:
		current.text = "%s hit birds on departure. It carries on, but the runway needs a look" % a.callsign
		a.emergency = ""; current.stage = 5; current.pair = Airport.RWY[a.assigned_runway].pair if Airport.RWY.has(a.assigned_runway) else "09R/27L"
		_say(a, &"BIRD_STRIKE"); _close(current.pair, "bird remains")

func _medical(a: Aircraft) -> void:
	a.emergency = "medical"; current.limit = 1080.0
	current.text = "%s has a medical emergency on board and needs priority" % a.callsign
	_say(a, &"PAN", {"intentions": "request priority, and an ambulance at the gate"})

func _fuel(a: Aircraft) -> void:
	a.emergency = "fuel"; a.fuel_min = rng.randf_range(20.0, 24.0)
	current.text = "%s is low on fuel: no delays, no go-around" % a.callsign
	_say(a, &"MAYDAY", {"text": "we are down to %d minutes of fuel" % int(a.fuel_min), "intentions": "request priority to the nearest runway"})
	_trucks(a)

func _radio(a: Aircraft) -> void:
	a.emergency = "radio"; a.tags.old_squawk = a.squawk; a.squawk = "7600"
	if a.controller == &"APP": sim.set_controller(a, &"TWR")
	a.request = &""
	current.text = "%s does not answer and squawks 7600: show it a steady green light" % a.callsign

func _gear(a: Aircraft) -> void:
	a.emergency = "gear"; a.tags.gear_stuck = true; a.gear = 0.35
	current.text = "%s has no green light for its nose gear" % a.callsign
	_say(a, &"PAN", {"intentions": "we'd like to go around and run the checklist"})
	_trucks(a)

func _debris(data: Dictionary) -> void:
	var pair: String = data.get("pair", "")
	if pair == "":
		var ids: Array = sim.rwy_config.dep if rng.randf() < 0.6 else sim.rwy_config.arr
		pair = Airport.RWY[ids[0]].pair if not ids.is_empty() else "09R/27L"
	var by := _pick(func(a): return a.controller == &"TWR" and a.phase in [P.VACATING, P.HOLD_SHORT, P.CLIMB])
	current.ac = by; current.pair = pair; current.stage = 5
	current.text = "Debris reported on runway %s. Closed until the airfield truck has looked at it" % pair
	if data.has("text"): by = data.ac; current.ac = by; current.text = data.text                # life/chains.gd: something that had to happen
	if by: _say(by, &"POSITION", {"text": data.get("say", "there is something on the runway, looks like a piece of tire, near the middle")})
	_close(pair, "debris")

func _vip(a: Aircraft, whom := "") -> void:
	a.tags.vip = true; current.limit = 1020.0
	var who: String = ["a head of state", "the governor", "an organ transplant team", "a military medical flight"][rng.randi() % 4]
	if whom != "": who = whom
	current.text = "%s carries %s: keep it moving" % [a.callsign, who]

# ------------------------------------------------------------------ effects
func _trucks(a: Aircraft) -> void:
	var v = _mod("vehicles")
	if v is GroundVehicles: v.respond(a)

func _close(pair: String, why: String) -> void:
	var ai = _mod("ai_controllers")
	if ai is AIControllers: ai.closed[pair] = why
	if "closed_runways" in sim: sim.closed_runways[pair] = why
	var at = _mod("atis")
	if at is AtisBuilder: at.add_notice("closed_" + pair, "Runway %s closed" % pair, "Runway %s is closed" % Airport.RWY[pair.split("/")[1]].name)
	var v = _mod("vehicles")
	current.spot = Vector3(rng.randf_range(-500.0, 700.0), 0, Airport.PAIRS[pair].z)
	current.reopen = sim.time + 420.0
	var c := current
	if v is GroundVehicles: v.inspect_runway(pair, current.spot, func(): c.done = true)
	else: current.reopen = sim.time + 200.0

func _open(pair: String) -> void:
	var ai = _mod("ai_controllers")
	if ai is AIControllers: ai.closed.erase(pair)
	if "closed_runways" in sim: sim.closed_runways.erase(pair)
	var at = _mod("atis")
	if at is AtisBuilder: at.remove_notice("closed_" + pair)

# ------------------------------------------------------------------ running
func _run_side() -> void:
	if _side.is_empty(): return
	var keep := current; var id := _alert_id; current = _side; _alert_id = _side.alert; _run_closure(current); _side = current; current = keep; _alert_id = id

func _run() -> void:
	var c := current; var a: Aircraft = c.ac
	if c.kind != "debris" and c.stage != 5 and (a == null or not sim.aircraft.has(a) or a.phase == P.CRASHED):
		_finish(false, "%s: %s" % [c.title, "ended badly" if a and a.phase == P.CRASHED else "no longer with us"], -100 if a and a.phase == P.CRASHED else 0); return
	var el: float = sim.time - c.t0
	if c.stage == 5: _run_closure(c); return
	match c.kind:
		"engine", "bird", "fuel": _run_emergency(c, a, el, 960.0 if c.kind != "fuel" else a.fuel_min * 60.0 + el)
		"medical": _run_emergency(c, a, el, c.limit)
		"vip": _run_vip(c, a, el)
		"gear": _run_gear(c, a, el)
		"radio": _run_radio(c, a, el)

func _run_emergency(c: Dictionary, a: Aircraft, el: float, limit: float) -> void:
	if c.kind == "fuel":
		if a.fuel_min < 9.0 and not c.has("nag") and a.is_airborne(): c.nag = true; _say(a, &"MIN_FUEL")
		if a.fuel_min <= 0.5 and a.is_airborne(): a.fuel_min = 0.5; c.late = true
	elif el > limit and not c.has("nag") and a.is_airborne():
		c.nag = true; c.late = true; _say(a, &"PAN", {"text": "we really need to be on the ground now", "intentions": "how much longer"})
	if a.on_ground and a.gs < 30.0 and c.stage == 0:
		c.stage = 1; c.t = sim.time; c.landed_after = el
	if c.stage == 1 and sim.time - c.t > (55.0 if c.kind in ["engine", "bird"] else 25.0):
		var kind_text: String = {"engine": "single-engine landing", "bird": "return after the bird strike", "fuel": "low-fuel arrival", "medical": "medical flight"}[c.kind]
		a.emergency = ""; a.on_fire = false
		var v = _mod("vehicles")
		if v is GroundVehicles and c.kind != "medical": v.recall()
		if c.has("late"): _finish(false, "%s is down, but the %s took too long" % [a.callsign, kind_text], -40)
		else: _finish(true, "%s: %s handled in %d minutes" % [a.callsign, kind_text, maxi(1, roundi(c.landed_after / 60.0))], 150)

func _run_vip(c: Dictionary, a: Aircraft, el: float) -> void:
	if a.phase in [P.ARRIVED] or el > 2400.0:
		if el <= c.limit + 300.0: _finish(true, "%s reached its stand without a hold-up" % a.callsign, 80)
		else: _finish(false, "%s was kept waiting, and it was noticed" % a.callsign, -30)

func _run_gear(c: Dictionary, a: Aircraft, el: float) -> void:
	match int(c.stage):
		0: # wants to break off; goes around by itself if nobody reacts
			if a.phase == P.GO_AROUND: c.stage = 1; c.t = sim.time; a.tags.event_go_around = true
			elif _final_nm(a) < 1.6 or el > 40.0:
				a.tags.event_go_around = true; c.stage = 1; c.t = sim.time
				if sim.execute(a, {"t": "GO_AROUND"}).get("ok", false): _say(a, &"GOING_AROUND", {"reason": "unsafe gear"})     # refused: it has been taken off the approach already
		1: # working through the checklist
			a.gear = 0.35
			if sim.time - c.t > 210.0:
				c.stage = 2; a.tags.erase("gear_stuck")
				c.fixed = rng.randf() < 0.75
				if c.fixed: _say(a, &"POSITION", {"text": "we have three green now, ready for the approach"}); a.emergency = "gear"
				else: _say(a, &"POSITION", {"text": "the gear looks down but the light stays out, we will land with that"})
		2:
			if a.on_ground and a.gs < 30.0: c.stage = 3; c.t = sim.time
		3:
			if sim.time - c.t > 50.0:
				a.emergency = ""; a.tags.erase("event_go_around")
				var v = _mod("vehicles")
				if v is GroundVehicles: v.recall()
				_finish(true, "%s is down safely, the gear held" % a.callsign, 120)

func _run_radio(c: Dictionary, a: Aircraft, _el: float) -> void:
	# the light gun clears it to land; without a light it lands anyway, as the rules say
	if a.cleared_land and not c.has("light"): c.light = true
	if a.phase in [P.GO_AROUND, P.ARRIVAL] and a.alt() > 1500.0: # broke off: it could never be vectored back, so this is when the crew finds the second radio
		a.emergency = ""; a.squawk = a.tags.get("old_squawk", a.squawk)
		_say(a, &"RADIO_CHECK", {"text": "we have the second radio working, sorry about that"})
		_finish(true, "%s is on the radio again after its go-around" % a.callsign); return
	if a.on_ground and a.gs < 25.0:
		if c.stage == 0: c.stage = 1; c.t = sim.time
		elif sim.time - c.t > 20.0:
			a.emergency = ""; a.squawk = a.tags.get("old_squawk", a.squawk)
			_say(a, &"RADIO_CHECK", {"text": "we have the second radio working, sorry about that"})
			if c.has("light"): _finish(true, "%s landed on your light signal" % a.callsign if _mine(&"TWR") else "%s landed on a light signal" % a.callsign, 100 if _mine(&"TWR") else 0)
			else: _finish(false, "%s landed without radio and without a light signal" % a.callsign, -40 if _mine(&"TWR") else 0)

func _run_closure(c: Dictionary) -> void:
	var v = _mod("vehicles")
	if not c.has("done") and (sim.time < c.reopen or v is GroundVehicles and v.on_runway(c.pair) and sim.time < c.reopen + 240.0): return     # not while the truck is still out there
	_open(c.pair)
	_finish(true, "Runway %s is swept and open again" % c.pair, 40)

func report() -> Dictionary:
	return {"events": history.duplicate(true)}
