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
var _sure := ""                         ## the shift promises this one: it comes first
var _chk := 0.0
var _alert_id := ""
var stories := Stories.new()
var _side := {}                          ## a closed runway that waits behind the current story, see step_aside()

func setup(s) -> void:
	sim = s
	var cfg: Dictionary = sim.cfg if "cfg" in sim else {}
	rng.seed = hash("events") + int(cfg.get("seed", 1))
	stories.setup(self)
	if not Bus.command_executed.is_connected(_order): Bus.command_executed.connect(_order)
	enabled = cfg.get("events", false); _sure = str(cfg.get("event", "")); current = {}; _side = {}; history.clear(); _chk = 0.0; _alert_id = ""
	_next = QUIET_START + rng.randf_range(30.0, 200.0) * lerpf(1.6, 0.8, _load())

func close() -> void:
	if Bus.command_executed.is_connected(_order): Bus.command_executed.disconnect(_order)

## An order that steers the plane in trouble: its crew stops doing it alone.
func _order(a: Aircraft, cmd: Dictionary) -> void:
	if current.get("ac") == a and str(cmd.get("t", "")) in ["HEADING", "DIRECT", "APPROACH", "ALTITUDE"]: stories.helped(current)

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
	if _sure != "":
		if _candidate(_sure) != null: var k := _sure; _sure = ""; trigger(k)
		return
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
	if current.get("kind", "") != "debris" or current.stage != 5 or _side.size() > 0: return false
	_side = current; _side.alert = _alert_id; _alert_id = ""; current = {}; return true

# ------------------------------------------------------------------ starting
## Starts an event now, for scripts, tests and the scenario menu. data: ac (Aircraft), pair ("09L/27R"), and what chance would decide (fire, back, real, fuel, burst). False when nothing suits.
func trigger(kind: String, data := {}) -> bool:
	if not current.is_empty(): return false
	var a: Aircraft = data.get("ac") if data.get("ac") != null else _candidate(kind)
	if a == null and kind != "debris": return false
	current = {"kind": kind, "title": TITLE.get(kind, kind.capitalize()), "ac": a, "pair": "", "t0": sim.time, "stage": 0, "t": sim.time, "text": "", "mine": false, "hurt": 0, "story": [], "data": data}
	var c := current; history.append({"kind": kind, "time": sim.time, "callsign": a.callsign if a else ""}); c.entry = history[-1]; c.entry.story = c.story; c.mine = Airport.POSITIONS.any(func(p): return _mine(p))
	match kind:
		"debris": _debris(data)
		"vip": _vip(a, str(data.get("who", "")))
		_: stories.begin(c, a, data)
	return not current.is_empty()

## What everybody knows by now, on the screens. Nothing is announced before somebody in the world has said it.
func _raise() -> void:
	var c := current; if _alert_id != "": sim.clear_alert(_alert_id)
	_alert_id = "event_%d" % int(sim.time * 10.0)
	sim.raise_alert("caution", "debris" if c.stage == 5 or c.kind == "debris" else "emergency", c.text, [c.ac] if c.ac else [], _alert_id)

func _say(ac: Aircraft, kind: StringName, data := {}) -> void:
	Radio.pilot_call(ac, kind, data)

## The book is closed: what happened goes into the report in one sentence, the story with its times beside it. No banner and no stars.
func _finish(ok: bool, text: String, pts := 0) -> void:
	var c := current; current = {}
	if _alert_id != "":
		sim.clear_alert(_alert_id)
		_alert_id = ""
	var e: Dictionary = c.get("entry", history[-1]); e.ok = ok; e.text = text; e.hurt = int(c.get("hurt", 0))
	if AirportSystems.it != null and AirportSystems.it.f != null: AirportSystems.it.note("tower", text)
	var sc = _mod("score")
	if sc is ScoreKeeper and c.mine: sc.n.emergencies += 1; sc.n.emergencies_ok += int(ok); sc.quietly(pts, text, ok)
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

func _debris(data: Dictionary) -> void:
	var pair: String = data.get("pair", "")
	if pair == "":
		var ids: Array = sim.rwy_config.dep if rng.randf() < 0.6 else sim.rwy_config.arr
		pair = Airport.RWY[ids[0]].pair if not ids.is_empty() else "09R/27L"
	var by := _pick(func(a): return a.controller == &"TWR" and a.phase in [P.VACATING, P.HOLD_SHORT, P.CLIMB])
	current.ac = by; current.pair = pair
	if data.has("text"): by = data.ac; current.ac = by; current.text = data.text                # life/chains.gd: something that had to happen, the runway is shut already
	if by: _say(by, &"POSITION", {"text": data.get("say", "there is something on the runway, looks like a piece of tire, near the middle")})
	if data.has("text") or data.get("shut", false): current.stage = 5; _close(pair, "debris"); _raise(); return
	if data.has("x"): current.x = data.x
	stories.dirty(current, pair, "debris")

func _vip(a: Aircraft, whom := "") -> void:
	a.tags.vip = true; current.limit = 1020.0
	var who: String = ["a head of state", "the governor", "an organ transplant team", "a military medical flight"][rng.randi() % 4]
	if whom != "": who = whom
	current.text = "%s carries %s" % [a.callsign, who]; Radio.pilot_call(a, &"POSITION", {"text": "we have %s on board, we would be glad not to wait" % who})

# ------------------------------------------------------------------ effects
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
	if c.stage == 5: _run_closure(c); return
	if c.get("step", "") == "dirty": stories.tick(c, null); return
	if a == null or not sim.aircraft.has(a) or a.phase == P.CRASHED:
		var bad: bool = a != null and a.phase == P.CRASHED
		if c.has("shut") and not bad:      # nobody stands on that runway any more
			stories._open_again(c.pair); var v = _mod("vehicles")
			if v is GroundVehicles: v.recall()
		_finish(not bad, "%s %s" % [a.callsign if a != null else "The plane", "crashed" if bad else "went on without needing us"], -100 if bad else 0); return
	if c.kind == "vip": _run_vip(c, a, sim.time - c.t0)
	else: stories.tick(c, a)

func _run_vip(c: Dictionary, a: Aircraft, el: float) -> void:
	if a.phase in [P.ARRIVED] or el > 2400.0:
		if el <= c.limit + 300.0: _finish(true, "%s reached its stand without a hold-up" % a.callsign, 80)
		else: _finish(false, "%s was kept waiting, and it was noticed" % a.callsign, -30)

func _run_closure(c: Dictionary) -> void:
	var v = _mod("vehicles")
	if not c.has("done") and (sim.time < c.reopen or v is GroundVehicles and v.on_runway(c.pair) and sim.time < c.reopen + 240.0): return     # not while the truck is still out there
	_open(c.pair)
	if c.has("step"): stories.note(c, "The car has swept runway %s, it is open again" % c.pair)
	if c.has("after"): stories.close_book(c)
	elif c.kind == "bird": _finish(true, "Runway %s was looked at after the birds and is open again" % c.pair, 40)
	else: _finish(not c.has("step") or c.has("by_hand") or not c.mine, "Runway %s is swept and open again%s" % [c.pair, "" if c.has("by_hand") or not c.has("step") or not c.mine else ". The airfield crew had to close it"], 40 if c.has("by_hand") else 0)

func report() -> Dictionary:
	return {"events": history.duplicate(true)}
