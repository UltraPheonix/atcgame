class_name Wishes
extends RefCounted
## Small favours crews ask for on the frequency: a visual approach, the other runway, normal speed, another level, an early push, a stop on the taxiway.
## The words go out on the radio; the answer is a real order. Give it at your screen, or answer the card (+ yes, - no) and it is said for you.
## Every favour has a price that can be seen: a gap, a stand, a runway.

const P := Aircraft.Phase
const PATIENCE := 75.0
const WHILE := {"sidestep": &"LANDING", "wind": &"LANDING", "not_ready": &"TAKEOFF", "level": &"CLEARANCE"}      ## may be asked while that request is still open
const NEED := {&"APP": ["visual", "speed", "higher", "avoid"], &"TWR": ["sidestep", "not_ready", "wind", "birds"], &"GND": ["stop", "bags", "stand"], &"DEL": ["level", "early"]}

var life: Life
var rng := RandomNumberGenerator.new()
var open: Array = []                     ## [{kind, ac, pos, q, t, yes, done}]
var asked := 0
var granted := 0
var _last := {}                          ## kind -> time
var _stops := {}                         ## aircraft id -> {t, said}
var _late := {}                          ## aircraft id -> {ac, t}: at the line, cabin not ready

func _init(l: Life) -> void: life = l; rng.seed = hash("wishes") + int(l.cfg.get("seed", 1)); Bus.command_executed.connect(_on_order)
func close() -> void: Bus.command_executed.disconnect(_on_order)

## Somebody at this desk asks for something now. False when nobody has a good reason to.
func offer(pos: StringName) -> bool:
	if open.size() >= 2 or open.any(func(w): return w.pos == pos) or life.field() == null: return false
	var rest := func(k): return life.sim.time - float(_last.get(k, -9999.0))
	var kinds: Array = NEED.get(pos, []).filter(func(k): return rest.call(k) > 240.0)
	kinds.sort_custom(func(a, b): return rest.call(a) > rest.call(b) if rest.call(a) != rest.call(b) else a < b)
	for k in kinds:
		var l: Array = life.sim.aircraft.filter(func(a): return a.controller == pos and a.checked_in and (a.request == &"" or a.request == WHILE.get(k, &"")) and a.emergency == "" and not a.tags.has("wish") and not a.tags.has("no_regular") and not Radio.in_conversation(a) and Radio.pending_error(a).is_empty())
		l.sort_custom(func(a, b): return _keen(a, k) > _keen(b, k) if _keen(a, k) != _keen(b, k) else a.id < b.id)
		for ac in l:
			var w: Dictionary = call("_" + k, ac, life.sim.state_of(ac)); if w.is_empty(): continue
			_last[k] = life.sim.time; _ask(k, ac, pos, w); return true
	return false
func _keen(ac: Aircraft, k: String) -> int: return int(life.pilots.has(ac, {"higher": "speed", "stand": "sidestep"}.get(k, k)))

func _ask(kind: String, ac: Aircraft, pos: StringName, w: Dictionary) -> void:
	ac.tags.wish = kind; asked += 1; var o := {"kind": kind, "ac": ac, "pos": pos, "q": 0, "t": life.sim.time, "yes": w.get("yes", []), "run": w.get("run", Callable()), "again": false, "say": w.say}
	if w.get("stop", false): Radio.pilot_call(ac, &"POSITION", {"text": w.say}); return        # not a question: they stop
	open.append(o); Radio.pilot_call(ac, &"POSITION", {"text": w.say})
	o.q = life.field().ask("%s: %s" % [ac.callsign, w.ask], w.note, w.get("yes_text", "Approve it"), w.get("no_text", "Unable"), func(yes: bool): o.q = 0; _answer(o, yes, true, w))

## said: the words still have to be spoken (the card was answered). Otherwise the player has given the order himself.
func _answer(o: Dictionary, yes: bool, said: bool, w := {}) -> void:
	open.erase(o); if o.q != 0 and life.field() != null: life.field().withdraw(o.q)
	if yes: granted += 1
	life.pilots.impression(o.ac, 1 if yes else 0, "favour" if yes else "refused")
	if yes and o.run.is_valid(): o.run.call()
	if not said: return
	if yes and not o.yes.is_empty(): Radio.transmit(o.pos, o.ac, o.yes)
	else: life.controller_says(o.pos, o.ac, w.get("ok_words", "approved") if yes else w.get("no_words", "unable at the moment"))

func _on_order(ac: Aircraft, cmd: Dictionary) -> void:
	if cmd.get("t", "") in ["CONTINUE_TAXI", "TAXI", "TAXI_GATE"]: _stops.erase(ac.id)
	for o in open.duplicate():
		if o.ac != ac or o.q == 0: continue
		var same: Array = o.yes.filter(func(c): return c.t == cmd.get("t", ""))
		if not same.is_empty(): _answer(o, same.any(func(c): return c.keys().all(func(k): return str(cmd.get(k)) == str(c[k]))), false)

func second() -> void:
	for o in open.duplicate():
		var ac: Aircraft = o.ac; var gone: bool = not life.sim.aircraft.has(ac) or ac.controller != o.pos or ac.emergency != "" or not _still(o)
		if gone or life.sim.time - o.t > PATIENCE:
			open.erase(o); if o.q != 0: life.field().withdraw(o.q)
			if not gone: life.pilots.impression(ac, 0, "refused"); Radio.pilot_call(ac, &"POSITION", {"text": "never mind, we carry on as cleared"})
		elif life.sim.time - o.t > 40.0 and not o.again: o.again = true; Radio.pilot_call(ac, &"POSITION", {"text": "did you get our question?"})
	for id in _late.keys():
		var x: Dictionary = _late[id]; var st: Variant = life.sim.state_of(x.ac)
		if not life.sim.aircraft.has(x.ac) or x.ac.phase != P.HOLD_SHORT or x.ac.cleared_takeoff or x.ac.request != &"": _late.erase(id)
		elif life.sim.time > x.t: _late.erase(id); life.sim.commands.raise_request(x.ac, st, &"TAKEOFF", {"text": "cabin is ready now, ready for departure"}, &"POSITION")
	for id in _stops.keys():
		var s: Dictionary = _stops[id]; var ac: Aircraft = s.ac; var st: Variant = life.sim.state_of(ac)
		if not life.sim.aircraft.has(ac) or st == null or not st.hold_cmd: _stops.erase(id); continue
		if life.sim.time > s.t and not s.said: s.said = true; Radio.pilot_call(ac, &"POSITION", {"text": "everybody sits again, ready to continue"})
		elif life.sim.time > s.t + 60.0: _stops.erase(id); life.sim.execute(ac, {"t": "CONTINUE_TAXI"}); Radio.pilot_call(ac, &"POSITION", {"text": "we continue on our route"})

func _still(o: Dictionary) -> bool:
	match o.kind:
		"visual": return o.ac.approach_runway == ""
		"sidestep": return o.ac.phase == P.FINAL and not o.ac.cleared_land and AirportSystems.final_nm(o.ac) > 3.4
		"bags": return o.ac.phase == P.PARKED
	return true

# ------------------------------------------------------------------ Approach
func _visual(ac: Aircraft, _st) -> Dictionary:
	if not ac.is_arrival or ac.phase != P.ARRIVAL or ac.approach_runway != "" or life.sim.wx.vis_sm < 6.0 or life.sim.rwy_config.arr.is_empty(): return {}
	var rw: String = ac.assigned_runway if life.sim.rwy_config.arr.has(ac.assigned_runway) else str(life.sim.rwy_config.arr[0]); var d := Units.dist_nm(ac.pos, Airport.RWY[rw].thr)
	if d > 17.0 or d < 6.0 or not life.sim.nav.approach_check(ac, rw, "VIS").ok: return {}
	var near := "" ; for x in life.sim.separation.inbound(Airport.RWY[rw].pair, 12.0): near = "%s is on the final, %d miles out." % [x[1].callsign, roundi(x[0])]
	return {"say": "field in sight, we can take a visual approach runway %s" % rw, "ask": "sees the runway and asks for a visual approach", "note": near if near != "" else "The final is empty. They find their own way in.", "yes": [{"t": "APPROACH", "runway": rw, "kind": "VIS"}], "no_words": "unable, expect the I L S"}

func _speed(ac: Aircraft, _st) -> Dictionary:
	if ac.asg_speed <= 0.0 or not ac.is_arrival or ac.phase != P.ARRIVAL or ac.approach_runway != "" or Units.dist_nm(ac.pos, Vector3.ZERO) < 12.0: return {}
	return {"say": "we are running late, any chance of normal speed?", "ask": "is late and asks for normal speed", "note": "Now %d knots. Look who is in front." % int(ac.asg_speed), "yes": [{"t": "SPEED", "kt": -1}], "no_words": "unable, traffic ahead"}

func _higher(ac: Aircraft, _st) -> Dictionary:
	if ac.is_arrival or ac.phase != P.CLIMB or ac.vfr or ac.asg_alt >= 10000.0 or ac.asg_alt - ac.alt() > 2500.0 or ac.cruise_fl < 120: return {}
	return {"say": "it is bumpy down here, request higher", "ask": "asks for a higher altitude", "note": "Cleared to %d ft now. Is anybody above?" % int(ac.asg_alt), "yes": [{"t": "ALTITUDE", "ft": 10000}], "no_words": "unable higher, traffic above"}

func _avoid(ac: Aircraft, _st) -> Dictionary:
	if not life.sim.wx.has_meta("storm") or ac.phase != P.CLIMB and ac.phase != P.ARRIVAL or ac.approach_runway != "": return {}
	var s: Dictionary = life.sim.wx.get_meta("storm"); var v: Vector3 = s.pos - ac.pos; var d := Vector2(v.x, v.z).length() / Units.M_PER_NM; var off := Units.turn(ac.track, Units.bearing(ac.pos, s.pos))
	if d > 16.0 or absf(off) > 35.0: return {}
	var h := int(roundf((ac.heading + (-25.0 if off > 0.0 else 25.0)) / 5.0) * 5.0) % 360; h = 360 if h <= 0 else h
	return {"say": "request heading %03d to stay out of the storm" % h, "ask": "wants to fly around the storm", "note": "Heading %03d. Nobody likes to fly through a thunderstorm." % h, "yes": [{"t": "HEADING", "hdg": h, "turn": ""}], "no_words": "unable, traffic on that side"}

# ------------------------------------------------------------------ Tower
func _sidestep(ac: Aircraft, _st) -> Dictionary:
	if ac.phase != P.FINAL or ac.cleared_land or not ac.established or not life.sim.wx.is_vmc() or ac.perf().size > 3: return {}
	var d := AirportSystems.final_nm(ac); if d < 4.6 or d > 10.0: return {}
	var rw: String = {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}[ac.approach_runway]; if life.sim.closed_runways.has(Airport.RWY[rw].pair) or rw.right(1) != ("L" if rw.begins_with("27") else "R"): return {}
	var adv: Dictionary = life.sim.separation.landing_advice(ac, rw); var wait: int = life.sim.aircraft.filter(func(a): return a.phase in [P.HOLD_SHORT, P.LINED_UP] and a.assigned_runway == rw).size()
	return {"say": "could we have runway %s? It is closer to our stand" % rw, "ask": "asks for runway %s, closer to its stand" % rw, "note": (adv.reason + ". " if adv.reason != "" else "") + ("Nobody waits for takeoff there." if wait == 0 else "%d wait for takeoff there." % wait), "yes": [{"t": "LAND", "runway": rw}], "yes_text": "Clear it to land", "no_words": "unable, continue for runway %s" % ac.approach_runway}

## First at the line, and the cabin is not ready. Time for a landing or a crossing in between.
func _not_ready(ac: Aircraft, st) -> Dictionary:
	if ac.request != &"TAKEOFF" or ac.phase != P.HOLD_SHORT or ac.pax < 20 or st == null or life.sim.time - ac.request_time < 12.0 or Radio.busy(&"TWR"): return {}
	ac.request = &""; _late[ac.id] = {"ac": ac, "t": life.sim.time + rng.randf_range(40.0, 75.0)}
	return {"say": "not ready yet, the cabin needs one more minute. We will call you", "stop": true}

func _wind(ac: Aircraft, _st) -> Dictionary:
	if ac.phase != P.FINAL or life.sim.wx.wind_kt < 9.0 and life.sim.wx.gust_kt < 14.0 or AirportSystems.final_nm(ac) > 8.0 or AirportSystems.final_nm(ac) < 2.0: return {}
	return {"say": "it is moving us about, can we have a wind check?", "ask": "asks for the wind", "note": "Wind %s now." % life.sim.wx.wind_text(), "yes": [{"t": "WIND"}], "yes_text": "Read the wind", "no_text": "Not now", "no_words": "stand by"}

func _birds(ac: Aircraft, _st) -> Dictionary:
	var f := life.field().f; var rw: String = ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway; if not AirportField.SIDE.has(rw) or not ac.phase in [P.LANDING_ROLL, P.VACATING, P.CLIMB, P.HOLD_SHORT]: return {}
	var pair: String = AirportField.SIDE[rw]; if f.strike_risk(pair) < 0.25 or f.jobs.any(func(j): return j.kind == "birds"): return {}
	return {"say": "there are a lot of birds beside runway %s" % rw, "ask": "sees many birds beside runway %s" % rw, "note": "Ops 1 can chase them away. It needs the runway for a short time.", "run": func(): f.order_job("birds", pair), "yes_text": "Send Ops 1", "no_text": "Leave them", "ok_words": "thank you, we send somebody", "no_words": "thank you, noted"}

# ------------------------------------------------------------------ Ground
func _stop(ac: Aircraft, st) -> Dictionary:
	if not ac.phase in [P.TAXI_OUT, P.TAXI_IN] or ac.gs < 6.0 or st == null or st.on_rwy != "" or st.hold_cmd or ac.pax < 20 or st.limit - st.s < 260.0 or _stops.size() > 0: return {}
	st.hold_cmd = true; _stops[ac.id] = {"ac": ac, "t": life.sim.time + rng.randf_range(35.0, 60.0), "said": false}
	return {"say": ["we have to stop here, a passenger has left the seat", "stopping for a moment, a bag fell on somebody in the cabin", "we stop for a minute, a warning light, checking it"][rng.randi() % 3], "stop": true}

func _bags(ac: Aircraft, st) -> Dictionary:
	if ac.phase != P.PARKED or ac.is_arrival or not ac.has_clearance or ac.sched_time - life.sim.time > 90.0 or ac.pax < 20: return {}
	var need := ""; for a in life.sim.aircraft: if a.is_arrival and a.stand == ac.stand and a != ac: need = a.callsign
	return {"say": "eleven bags are missing, can we stay on the stand for four more minutes?", "ask": "waits for bags and wants 4 more minutes on stand %s" % ac.stand, "note": "%s needs this stand." % need if need != "" else "Nobody needs this stand yet.", "run": func(): ac.sched_time += 240.0; if st != null: st.ready_t = maxf(st.ready_t, life.sim.time) + 240.0,
		"yes_text": "Let them wait", "no_text": "Go without", "ok_words": "approved, call when ready", "no_words": "unable, we need the stand"}

func _stand(ac: Aircraft, _st) -> Dictionary:
	if ac.phase != P.TAXI_IN or not ac.tags.get("gate_cleared", false) or ac.taxi_nodes.size() < 5: return {}
	var tr: Variant = life.mod("traffic"); if not tr is TrafficManager: return {}
	var s: String = tr.pick_stand(ac.type, FlightPlans.airline(ac.airline).get("cargo", false), ac); if s == "" or s == ac.stand or not life.field().f.stand_ok(s) or life.sim.commands.stand_user(s, ac) != null: return {}
	return {"say": "our company asks if stand %s is free, a connecting flight waits there" % s, "ask": "asks for stand %s instead of %s" % [s, ac.stand], "note": "Stand %s is free. It has to find another way there." % s, "yes": [{"t": "TAXI_GATE", "stand": s}], "no_words": "unable, continue to stand %s" % ac.stand}

# ------------------------------------------------------------------ Delivery
func _level(ac: Aircraft, _st) -> Dictionary:
	if ac.phase != P.PARKED or ac.is_arrival or not ac.has_clearance and ac.request != &"CLEARANCE" or ac.cruise_fl < 200 or not ac.tags.has("plan") or "cruise" in ac.plan_errors: return {}      # with the first call: after the clearance Ground has it a second later
	var ok := rng.randf() < 0.6; var fl: int = ac.cruise_fl + (20 if ok else 10) * (1 if ac.cruise_fl < 370 else -1); var east: bool = FlightPlans.level_ok(330, float(ac.tags.get("course", 90.0)))
	return {"say": "can we have flight level %d instead of %d? The winds are better" % [fl, ac.cruise_fl], "ask": "wants FL%d instead of FL%d" % [fl, ac.cruise_fl], "note": "It flies %s: %s levels only." % ["east" if east else "west", "odd" if east else "even"], "yes_text": "Approve FL%d" % fl,
		"run": func(): _new_level(ac, fl, ok), "ok_words": "flight level %d approved" % fl, "no_words": "unable flight level %d" % fl}

func _new_level(ac: Aircraft, fl: int, right: bool) -> void:
	if right: ac.cruise_fl = fl; ac.tags.plan.cruise = fl; return
	var sc: Variant = life.mod("score"); if sc is ScoreKeeper: sc.add(-15, "%s: FL%d is for the other direction" % [ac.callsign, fl], "event", ac, true)
	life.tell("Center: FL%d is for traffic the other way. We keep %s at FL%d." % [fl, ac.callsign, ac.cruise_fl], "bad")

func _early(ac: Aircraft, st) -> Dictionary:
	if ac.phase != P.PARKED or ac.is_arrival or not ac.has_clearance or ac.sched_time - life.sim.time < 200.0: return {}
	var wait: int = life.sim.aircraft.filter(func(a): return a.phase in [P.TAXI_OUT, P.HOLD_SHORT] and not a.is_arrival).size()
	return {"say": "everybody is on board, can we go early?", "ask": "is ready %d minutes early" % int((ac.sched_time - life.sim.time) / 60.0), "note": "%d on the way to the runway now." % wait, "run": func(): ac.sched_time = life.sim.time + 10.0; if st != null and st.ready_t > 0.0: st.ready_t = life.sim.time + 10.0, "yes_text": "Let them go", "no_text": "Keep the time", "ok_words": "approved, contact Ground when ready", "no_words": "unable, keep your time"}

func report() -> Dictionary: return {"wishes": asked, "wishes_granted": granted}
