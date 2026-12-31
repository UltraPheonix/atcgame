class_name LinkTeams
extends RefCounted
## Ops 1, the snow team and the electrician on the Tower frequency. They ask, a controller answers, and only then does anybody drive onto a
## runway. The answer comes from the player (command screen, airfield desk or one key) or from the AI tower, which waits for a gap that is long
## enough, asks Approach for one, or moves the traffic to the other runway for long work. Nobody stays when an aircraft comes too close.
##
##   permit(job id) / hold(job id) / call_off(job id)    say it on the radio, then it happens
##   waiting()                                           [{job, name, pair, runway, at, text, need_s, landing_s, landing}] for a screen

const P := Aircraft.Phase
const WHAT := {"inspect": "inspection", "debris": "debris pick-up", "birds": "bird patrol", "sweep": "sweeping", "plough": "snow clearing", "deice": "de-icing", "rubber": "rubber removal", "lamps": "changing lamps"}
const WHO := {"ops": ["Ops 1", "Ops one", "Ops", "1", 14], "winter": ["Snow team", "Snow team", "Snow team", "", 27], "electric": ["Electrician", "Electrician", "Electrician", "", 8]}
const MARGIN := 35.0                     ## s between the last car and the next wheels
const SLACK := 110.0                     ## s more than that in a gap: Approach is not exact to the second, and the last one has to leave the runway first
const LONG := 330.0                      ## work longer than this: the other runway takes the traffic
const IGNORED := 240.0                   ## s without an answer before the supervisor deals with it
const ENTER_X := {"09L/27R": "C8", "09R/27L": "A8"}     ## work goes from west to east
const LEAVE_X := {"09L/27R": "C1", "09R/27L": "A1"}

var sys: AirportSystems
var crew := {}                           ## team -> stand-in Aircraft, only for the radio
var _s := {}                             ## job id -> what the link knows about it
var _due := {}                           ## stand-in id -> {t, do: Callable}: happens when the words are out
var trips := 0                           ## times a team was on a runway
var close_calls := 0

func _init(s: AirportSystems) -> void:
	sys = s; Bus.transmission_ended.connect(_spoken)

func reset(_c: Dictionary) -> void:
	_s.clear(); _due.clear(); trips = 0; close_calls = 0; crew.clear()
	var i := 0
	for t in WHO:
		var a := Aircraft.new(); var w: Array = WHO[t]; i += 1
		a.id = -100 - i; a.callsign = w[0]; a.spoken_callsign = w[1]; a.airline = w[2]; a.flight_no = w[3]; a.voice = w[4]; a.type = "C172"; a.controller = &"TWR"; a.phase = P.TAXI_OUT; a.checked_in = true; crew[t] = a
	var ai: Variant = Sim.modules.get("ai_controllers")
	if ai != null and not ai.approach is LinkBrain: ai.approach = LinkBrain.new(); ai.approach.setup(ai)

func brain() -> LinkBrain:
	var ai: Variant = Sim.modules.get("ai_controllers")
	return ai.approach if ai != null and ai.approach is LinkBrain and not Game.is_player(&"APP") else null

# ------------------------------------------------------------------ on the air
func _team_says(j: Dictionary, text: String, kind := &"VEHICLE") -> void: Radio.pilot_call(crew[j.team], kind, {"text": text, "pos": &"TWR"})

## The controller's words to a team; `then` happens when they are out (or a little later when the frequency is dead).
func _tower_says(j: Dictionary, text: String, then := Callable()) -> void:
	var a: Aircraft = crew[j.team]; var line := Phraseology.render("{cs}, " + Phraseology.tokenize(text), a); line.kind = "VEHICLE"; line.cmds = []
	Radio._sync(); Radio._enqueue(Radio.channels[&"TWR"], {"type": "ATC", "ac": a, "cmds": [], "line": line, "player": sys.tower_is_player(), "prio": 1, "wait": 0.1, "fixed": {"vehicle": true}})
	if then.is_valid(): _due[a.id] = {"t": Sim.time + 25.0, "do": then}

func _spoken(m: Dictionary) -> void:
	if m.get("from") == "ATC" and _due.has(m.get("ac_id", 0)): var d: Dictionary = _due[m.ac_id]; _due.erase(m.ac_id); d.do.call()

# ------------------------------------------------------------------ orders
func permit(id: int) -> bool:
	var j := sys.f.job(id); var s: Dictionary = _s.get(id, {})
	if j.is_empty() or s.is_empty() or j.state != "asks" or s.sent: return false
	s.sent = true; s.said_permit = true
	_tower_says(j, "proceed onto runway %s, report vacated" % sys.end_in_use(j.pair), func():
		if _in_use(j.pair): s.sent = false; s.said_permit = false; s.again = Sim.time + 40.0; s.looked = true; _team_says(j, "there is an aircraft, holding short", &"VEHICLE_READBACK")   # drivers look before they go
		else: sys.f.permit(id))
	return true
func hold(id: int) -> void:
	var j := sys.f.job(id); if j.is_empty() or j.state != "asks" or not _s.has(id): return
	_s[id].again = Sim.time + 45.0; _s[id].looked = false; _s[id].sent = false; _s[id].said_permit = false; _tower_says(j, "hold short of runway %s" % sys.end_in_use(j.pair), func(): _team_says(j, "holding short of runway %s" % sys.end_in_use(j.pair), &"VEHICLE_READBACK"))
	_make_room(j, _s[id])
func call_off(id: int, why := "") -> bool:
	var j := sys.f.job(id); var s: Dictionary = _s.get(id, {})
	if j.is_empty() or s.is_empty() or j.state != "working" or s.off: return false
	s.off = true; _tower_says(j, "vacate runway %s now%s" % [sys.end_in_use(j.pair), ", " + why if why != "" else ""], func(): sys.f.recall(id)); return true

func waiting() -> Array:
	return sys.f.asking().map(func(j): var n := sys.next_landing(j.pair); return {"job": j.id, "name": j.name, "pair": j.pair, "runway": sys.end_in_use(j.pair), "at": ENTER_X[j.pair], "text": WHAT[j.kind], "need_s": need(j), "landing_s": n[0], "landing": n[1]})
## Seconds the runway will be taken: the work that is left, and getting off.
func need(j: Dictionary) -> float: return float(AirportField.JOBS[j.kind][2]) * (1.0 - float(j.done)) + 18.0
## Seconds until somebody lands there. Approach has promised a gap: whoever is not on the final yet comes after it.
func free_for(j: Dictionary) -> float:
	var n := sys.next_landing(j.pair); var b := brain(); if n[1] == null or n[1].phase == P.FINAL or b == null or b.window.get("pair", "") != j.pair or b.window.t0 > Sim.time: return n[0]
	return maxf(n[0], b.window.t1 - Sim.time - 15.0)
func get_off(j: Dictionary) -> float: return float(j.t) if j.state == "leaving" else float(AirportField.JOBS[j.kind][4])

# ------------------------------------------------------------------ once a second
func second() -> void:
	var f := sys.f
	for a in _due.keys(): if Sim.time > _due[a].t: var d: Dictionary = _due[a]; _due.erase(a); d.do.call()
	for j in f.jobs.duplicate():
		if j.pair == "" or not AirportField.JOBS[j.kind][3]: continue
		var s: Dictionary = _s.get_or_add(j.id, {"j": j, "state": "", "asked": 0.0, "q": 0, "sent": false, "said_permit": false, "off": false, "again": 0.0, "looked": false, "room": false, "auto": false, "in": 0.0, "last": 0.0})
		if s.state != j.state: _changed(j, s)
		match j.state:
			"asks": _asking(j, s)
			"working", "leaving": _working(j, s)
	for id in _s.keys(): if f.job(id).is_empty(): _gone(_s[id]); _s.erase(id)

func _changed(j: Dictionary, s: Dictionary) -> void:
	s.state = j.state; var rw := sys.end_in_use(j.pair)
	match j.state:
		"asks": s.asked = Sim.time; s.again = Sim.time; _team_says(j, "holding short runway %s at %s, request to enter for %s" % [rw, ENTER_X[j.pair], WHAT[j.kind]], &"VEHICLE_ASK")
		"working":
			trips += 1; s["in"] = Sim.time; s.last = sys.points.last_use.get(j.pair, -999.0); if s.q != 0: sys.withdraw(s.q); s.q = 0
			var tail := func(): _team_says(j, "entering runway %s, will report vacated" % rw, &"VEHICLE_READBACK")
			if not s.said_permit: s.by_desk = true; _tower_says(j, "proceed onto runway %s, report vacated" % rw, tail)
			else: tail.call()
			sys.close_runway(j.pair, "team%d" % j.id, "%s is on it" % (j.name if j.name.begins_with("Ops") else "The " + j.name.to_lower()), need(j) > LONG); sys.note("ops", "%s entered runway %s for %s" % [j.name, j.pair, WHAT[j.kind]])
		"leaving":
			if j.done < 1.0:
				if not s.off: s.off = true; _tower_says(j, "vacate runway %s now" % rw)        # called off at the airfield desk
				_team_says(j, "leaving runway %s now" % rw, &"VEHICLE_READBACK")

func _gone(s: Dictionary) -> void:
	var j: Dictionary = s.j; if s.q != 0: sys.withdraw(s.q)
	var b := brain(); if b != null and s.room and b.window.get("pair", "") == j.pair: b.window = {}
	sys.free_runway(j.pair, "team%d" % j.id)
	if s["in"] <= 0.0: return
	sys.open_runway(j.pair, "team%d" % j.id); Sim.clear_alert("veh_" + j.pair)
	var text := "runway %s vacated" % sys.end_in_use(j.pair); var r: Dictionary = sys.f.reported[j.pair]
	if j.done >= 1.0 and r.by == j.name and sys.f.time - float(r.t) < 60.0: text += ", codes %d, %d, %d, braking %s" % [r.codes[0], r.codes[1], r.codes[2], AirportField.BRAKING[r.codes.min()]]
	elif j.done < 1.0: text += ", we are not finished"
	_team_says(j, text, &"VEHICLE_REPORT"); sys.note("ops", "%s: %s" % [j.name, text]); sys.points.team_done(j, s)

# ---- waiting at the line
func _asking(j: Dictionary, s: Dictionary) -> void:
	if sys.tower_is_player() and not s.auto:
		if Sim.time - s.asked > IGNORED:
			s.auto = true
			if s.q != 0: sys.withdraw(s.q); s.q = 0
		elif s.q == 0 and not s.sent and (Sim.time >= s.again or s.looked and not _in_use(j.pair)): s.looked = false; _question(j, s)      # sooner when the aircraft they saw has gone
		elif s.q != 0: for q in sys.questions: if q.id == s.q: q.note = _note(j)
		if Sim.time - s.asked > 40.0 and need(j) < LONG and (s.room or free_for(j) < need(j) + MARGIN): _make_room(j, s)      # nobody finds a gap that is not there
		return
	if s.sent or Sim.time - s.asked < 9.0: return
	var need_ := need(j) + MARGIN + 12.0; var next := free_for(j)
	if not sys.runway_used(j.pair) and next > need_:
		if not _cross_traffic(j): permit(j.id)
		return
	_make_room(j, s)
	if next > need_ - 45.0 or s.room and next > need_ * 0.8 or sys.avoiding(j.pair): _hold_departures(j.pair)

## Nobody drives out now, whatever he is told.
func _in_use(pair: String) -> bool: return sys.runway_used(pair) or sys.next_landing(pair)[0] < 25.0

func _question(j: Dictionary, s: Dictionary) -> void:
	s.q = sys.ask("%s wants to enter runway %s for %s" % [j.name, sys.end_in_use(j.pair), WHAT[j.kind]], _note(j), "Let them on", "Hold short", func(yes: bool):
		s.q = 0
		if yes: permit(j.id)
		else: hold(j.id), j.kind == "debris")

func _note(j: Dictionary) -> String:
	var n := sys.next_landing(j.pair); var t := "The team needs %s." % _mmss(need(j))
	if sys.runway_used(j.pair): return t + " The runway is in use now."
	t += " Nobody is about to land there." if n[1] == null else " %s lands in %s." % [n[1].callsign, _mmss(n[0])]
	var b := brain(); if b == null or b.window.get("pair", "") != j.pair: return t
	return t + (" Approach leaves a gap in %s." % _mmss(b.window.t0 - Sim.time) if b.window.t0 > Sim.time else " Approach keeps it free for %s." % _mmss(free_for(j)))
static func _mmss(s: float) -> String: return "%d:%02d" % [int(s) / 60, int(s) % 60]

## Approach leaves a gap for short work; long work gets the whole runway.
func _make_room(j: Dictionary, s: Dictionary) -> void:
	if s.room: 
		var w := brain(); if w != null and w.window.is_empty() and not sys.avoiding(j.pair) and Sim.time - s.asked > 60.0: s.room = false
		return
	if need(j) > LONG:
		if not sys.tower_is_player(): s.room = true; sys.avoid_runway(j.pair, "team%d" % j.id)
		return
	if sys.next_landing(j.pair)[1] == null: return
	var b := brain(); if b == null or not b.window.is_empty(): return
	s.room = true; b.open_window(j.pair, need(j) + MARGIN + SLACK); sys.note("ops", "Approach leaves a gap of %s on runway %s for %s" % [_mmss(need(j) + MARGIN + SLACK), j.pair, j.name])
	if sys.tower_is_player(): sys.say_to_player("Approach is making a gap on runway %s for %s." % [sys.end_in_use(j.pair), j.name], "info")

func _hold_departures(pair: String) -> void:
	for a: Aircraft in Sim.aircraft:
		if a.phase == P.HOLD_SHORT and AirportField.SIDE.get(a.assigned_runway, "") == pair and not a.cleared_takeoff and not a.luaw: sys.not_now(a, "TAKEOFF"); sys.not_now(a, "LUAW")
## Somebody has been told to cross and has not gone yet.
func _cross_traffic(j: Dictionary) -> bool:
	return Sim.aircraft.any(func(a): return a.on_ground and a.controller == &"TWR" and Radio.in_conversation(a) and (AirportField.SIDE.get(a.assigned_runway, "") == j.pair or a.request == &"CROSS"))

# ---- on the runway
func team_x(j: Dictionary) -> float: var q: Dictionary = Airport.PAIRS[j.pair]; return lerpf(q.x0, q.x1, float(j.x))

func _working(j: Dictionary, s: Dictionary) -> void:
	var n := sys.next_landing(j.pair); var t: float = n[0]; var ac: Aircraft = n[1]; var off := get_off(j); var player: bool = sys.tower_is_player() and not s.auto
	for a: Aircraft in Sim.aircraft:                                         # the AI tower does not clear anybody over a car's head
		if a.phase == P.FINAL and AirportField.SIDE.get(a.approach_runway, "") == j.pair and t > off - 8.0: sys.not_now(a, "LAND")
		elif a.phase == P.TAKEOFF_ROLL and AirportField.SIDE.get(a.assigned_runway, "") == j.pair: _too_close(a, j, true)
	if ac == null: return
	if j.state == "working" and ac.phase == P.FINAL and not s.off:
		if t < off + 24.0: s.off = true; _team_says(j, "we can see landing lights, leaving the runway", &"VEHICLE_READBACK"); sys.f.recall(j.id)
		elif not player and t < off + 72.0: call_off(j.id, "traffic %d miles final" % maxi(1, roundi(sys.final_nm(ac))))
	if player and t < off + 70.0 and ac.phase == P.FINAL: Sim.raise_alert("caution", "vehicle", "%s is on runway %s. %s lands in %d s" % [j.name, sys.end_in_use(j.pair), ac.callsign, int(t)], [ac], "veh_" + j.pair)
	else: Sim.clear_alert("veh_" + j.pair)
	if ac.phase == P.FINAL and ac.established and sys.final_nm(ac) < 0.6 and not (j.state == "leaving" and off < t - 6.0): _too_close(ac, j, false)

func _too_close(ac: Aircraft, j: Dictionary, rolling: bool) -> void:
	close_calls += 1; var st: Variant = Sim.state_of(ac); if st == null: return
	Sim.separation._incursion("%s %s with %s on the runway" % [ac.callsign, "is taking off" if rolling else "was about to land", j.name], [ac], 3, "team%d:%d" % [j.id, ac.id])
	if not rolling: sys.aids.around(ac, "there is a vehicle on the runway")
	elif st.v < 55.0 and not st.rejecting: Sim.ground.reject(ac, st, "there is a vehicle on the runway")

func objection(ac: Aircraft, t: String, cmd: Dictionary) -> String:
	if t in ["TAKEOFF", "LUAW"]:
		if not sys.f.on_runway(AirportField.SIDE.get(ac.assigned_runway, "")).is_empty(): return "there is a vehicle on the runway"
	elif t == "CROSS":
		for j in sys.f.on_runway(str(cmd.get("runway", ""))):
			var dx := team_x(j) - ac.pos.x; var v: float = 3200.0 / float(AirportField.JOBS[j.kind][2])
			if absf(dx) < 260.0 or dx < 0.0 and dx > -260.0 - v * 40.0: return "there is a vehicle on the runway in front of us"
	return ""
