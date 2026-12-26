extends RefCounted
## The working day around the runway: schedule sanity over 20 seeds, stands, service vehicles, staged events, points, hints.

const P := Aircraft.Phase
var _done := 0

func run() -> Array:
	var f := []; _done = 0
	var parts := {"schedule": _schedule, "vehicles": _vehicles, "events": _events, "score": _score, "hints": _hints, "tutorial": _tutorial}
	for a in OS.get_cmdline_user_args(): # --part=events runs only that one
		if a.begins_with("--part="): parts = {a.substr(7): parts[a.substr(7)]}
	for p in parts: parts[p].call(f)
	if _done != parts.size(): f.append("only %d of %d parts ran to the end (script error above)" % [_done, parts.size()])
	return f

func _start(extra := {}, ai := true) -> void:
	var who := "AI" if ai else "PLAYER"
	var c := {"seed": 1, "hour": 9.0, "weather": "fair", "traffic": 0.6, "minutes": 6000.0, "flow": "WEST", "events": false, "dynamic_weather": false,
		"staffing": {&"DEL": who, &"GND": who, &"TWR": who, &"APP": who}}
	c.merge(extra, true)
	Game.start_shift(c); Sim.set_process(false)

func _run(s: float) -> void:
	for i in int(s * 10.0): Sim.step(0.1)

func _schedule(f: Array) -> void:
	var sizes := []
	for sd in 20:
		_start({"seed": sd, "traffic": [0.0, 0.3, 0.6, 1.0][sd % 4], "flow": "EAST" if sd % 5 == 4 else "WEST"})
		var used := {}; var air := []; var calls := 0
		for a in Sim.aircraft:
			if a.on_ground:
				if a.phase == P.PARKED:
					if used.has(a.stand): f.append("seed %d: two on stand %s" % [sd, a.stand])
					used[a.stand] = true
					if Airport.stands[a.stand].size < int(a.perf().size): f.append("seed %d: %s too big for %s" % [sd, a.type, a.stand])
					var cargo: bool = FlightPlans.airline(a.airline).get("cargo", false)
					if cargo and Airport.stands[a.stand].kind != "cargo": f.append("seed %d: cargo on a %s stand" % [sd, Airport.stands[a.stand].kind])
			else: air.append(a)
			if a.tags.has("call_at") and a.tags.call_at < 60.0 or a.phase == P.TAXI_OUT or not a.on_ground: calls += 1
		for i in air.size():
			for j in range(i + 1, air.size()):
				if Units.dist_nm(air[i].pos, air[j].pos) < 3.0 and absf(air[i].alt() - air[j].alt()) < 1000.0: f.append("seed %d: starts with a conflict %s %s" % [sd, air[i].callsign, air[j].callsign])
		if calls < 3: f.append("seed %d: nothing to do in the first minute" % sd)
		for a in Sim.aircraft:
			for b in Sim.aircraft:
				if a.id < b.id and a.on_ground and b.on_ground and Units.dist_h(a.pos, b.pos) < 30.0: f.append("seed %d: %s and %s start on top of each other" % [sd, a.callsign, b.callsign])
		var n0 := Sim.aircraft.size(); sizes.append(n0)
		_run(40.0)
		if Sim.crashed: f.append("seed %d: crash in the first 40 s" % sd)
	print("  aircraft at the start of 20 shifts: ", sizes)
	# same seed, same day
	var a1 := []; var a2 := []
	_start({"seed": 5}); a1 = Sim.aircraft.map(func(a): return a.callsign + a.stand)
	_start({"seed": 5}); a2 = Sim.aircraft.map(func(a): return a.callsign + a.stand)
	if a1 != a2: f.append("the same seed gives a different day")
	_done += 1

func _vehicles(f: Array) -> void:
	_start({"seed": 2, "traffic": 0.8}); var tugs := 0; var kinds := {}; var hits := {}; var far := {}
	for i in 1500 * 2:
		for k in 5: Sim.step(0.1)
		for v in Sim.vehicles:
			kinds[v.kind] = true
			if absf(v.pos.x) > 2300.0 or v.pos.z > 700.0 or v.pos.z < -700.0 or is_nan(v.pos.x): f.append("vehicle off the airport: %s" % v.kind); _done += 1; return
			if v.kind == "tug": continue
			for a in Sim.aircraft: # nobody drives through a moving aircraft, or through the body of a parked one
				if not a.on_ground: continue
				var l: Vector3 = (v.pos - a.pos).rotated(Vector3.UP, deg_to_rad(a.heading))
				var pf: Dictionary = a.perf()
				if absf(l.x) < 3.0 and l.z > -pf.nose - 2.0 and l.z < pf.len - pf.nose + 2.0: hits["%s %s %s" % [v.kind, a.callsign, a.phase_name()]] = hits.get("%s %s %s" % [v.kind, a.callsign, a.phase_name()], 0) + 1
		for a in Sim.aircraft:
			if a.phase == P.PUSHBACK and Sim.state_of(a).push_stage < 3:
				var t := Sim.vehicles.filter(func(v): return v.kind == "tug" and v.get("ac_id", 0) == a.id)
				if not t.is_empty(): tugs += 1
	print("  vehicle kinds ", kinds.keys(), " tug samples ", tugs, " touching ", hits)
	if tugs == 0: f.append("no tug at any pushback")
	for h in hits:
		if hits[h] > 4: f.append("vehicle inside an aircraft: %s (%d samples)" % [h, hits[h]])
	_done += 1

func _events(f: Array) -> void:
	for kind in ShiftEvents.KINDS:
		var ok := false; var told := []; var closed_seen := false; var trucks := false
		_start({"seed": 3, "traffic": 0.6}); var toast := func(t, _k): told.append(t)
		Bus.toast.connect(toast)
		var t := 0
		while t < 1800 and not ok: _run(5.0); t += 5; ok = Sim.events.trigger(kind)
		if not ok: f.append("%s could not start in 30 minutes" % kind); Bus.toast.disconnect(toast); continue
		var cs: String = Sim.events.history[-1].callsign; var t0 := Sim.time
		while Sim.time - t0 < 2700.0 and not Sim.events.current.is_empty():
			_run(5.0)
			if not Sim.ai.closed.is_empty(): closed_seen = true
			if Sim.vehicles.any(func(v): return v.kind == "fire" and v.pos.distance_to(Vector3(-820, 0, 60)) > 150.0): trucks = true
		Bus.toast.disconnect(toast)
		var h: Dictionary = Sim.events.history[-1]
		print("  %-8s %-8s from %4.0f took %4.0f s: %s%s%s" % [kind, cs, t0, Sim.time - t0, h.get("text", "STILL RUNNING"), " [closed]" if closed_seen else "", " [fire trucks]" if trucks else ""])
		if not Sim.events.current.is_empty(): f.append("%s never ends" % kind)
		elif not h.get("ok", false): f.append("%s ends badly with a competent controller: %s" % [kind, h.get("text", "")])
		if kind == "debris" and (not closed_seen or not Sim.ai.closed.is_empty()): f.append("debris: runway not closed and reopened")
		if kind == "engine" and not trucks: f.append("engine failure without fire trucks")
		if Sim.crashed: f.append("%s: crash" % kind)
	# none in the first three minutes, never two at once
	_start({"seed": 9, "traffic": 1.0, "events": true})
	while Sim.time < 180.0: _run(5.0)
	if not Sim.events.history.is_empty(): f.append("an event inside the first three minutes")
	_done += 1

func _score(f: Array) -> void:
	_start({"seed": 4}, false)
	var s: ScoreKeeper = Sim.scoring
	_run(20.0)
	var a: Aircraft = null
	for x in Sim.aircraft:
		if x.phase == P.PARKED and x.controller == &"DEL": a = x; break
	var c := FlightPlans.correct(a); var p0 := s.points
	Sim.execute(a, {"t": "CLEARANCE", "sid": c.sid, "alt": c.alt, "cruise": c.cruise, "squawk": c.squawk})
	if s.points <= p0 or s.n.clearances != 1: f.append("a correct clearance earns nothing")
	for x in Sim.aircraft:
		if x.phase == P.PARKED and x.controller == &"DEL" and x != a: a = x; break
	c = FlightPlans.correct(a); p0 = s.points
	Sim.execute(a, {"t": "CLEARANCE", "sid": c.sid, "alt": c.alt, "cruise": c.cruise + 10, "squawk": c.squawk})
	if s.points >= p0 or s.n.wrong_clearances != 1: f.append("a wrong clearance costs nothing")
	_run(400.0)
	if s.n.unanswered == 0: f.append("nobody complains about an idle controller")
	var r: Dictionary = Sim.report()
	for k in ["grade", "points", "safety", "service", "accuracy", "movements", "counts", "delays", "moments", "summary", "losses"]:
		if not r.has(k): f.append("report lacks %s" % k)
	print("  idle shift: %s %d points, %s" % [r.grade, r.points, r.summary])
	# AI shift: the player is only Delivery, so nothing the others do may cost points
	_start({"seed": 4, "staffing": {&"DEL": "PLAYER", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	s = Sim.scoring
	var bad := []
	var cb := func(e): if e.points < 0 and e.kind not in ["unanswered", "delay", "clearance"]: bad.append(e.text)
	Bus.score_event.connect(cb); _run(900.0); Bus.score_event.disconnect(cb)
	if not bad.is_empty(): f.append("blamed for the AI: %s" % [bad])
	_done += 1

## Playing the suggestions one after another must run the airport.
func _hints(f: Array) -> void:
	_start({"seed": 6, "traffic": 0.4}, false)
	var used := {}; var whys := {}; var next := {}
	while Sim.time < 1500.0:
		_run(1.0)
		for pos in Airport.POSITIONS:
			if Radio.busy(pos) or Radio.queue_len(pos) > 0 or Sim.time < next.get(pos, 0.0): continue
			var s: Dictionary = Sim.ai.suggest(pos)
			if s.is_empty(): continue
			for k in ["ac", "cmds", "why"]:
				if not s.has(k): f.append("suggestion without " + k)
			if s.why == "": f.append("suggestion without a reason: %s" % [s.cmds])
			used[pos] = used.get(pos, 0) + 1; whys[s.why.replace(s.ac.callsign, "#").left(40)] = true
			Radio.transmit(pos, s.ac, s.cmds); next[pos] = Sim.time + 14.0
	var r: Dictionary = Sim.report()
	print("  following the hints for 25 minutes: %s, %d departed, %d landed, %d points, grade %s %s" % [used, Sim.departed, Sim.landed, r.points, r.grade, r.counts])
	if used.size() < 4: f.append("some position never gets a hint: %s" % used)
	if Sim.departed + Sim.landed < 6: f.append("following the hints does not run the airport")
	if r.points <= 0: f.append("following the hints scores %d" % r.points)
	_done += 1

func _tutorial(f: Array) -> void:
	_start({"tutorial": "ground"}); _run(30.0)
	if not Sim.aircraft.is_empty(): f.append("traffic appears by itself in a tutorial")
	var a: Aircraft = Sim.traffic.add_departure({"clean": true}, 60.0)
	if a == null or a.stand == "" or not Sim.aircraft.has(a): f.append("add_departure does not work in a tutorial")
	_done += 1
