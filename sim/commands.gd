extends RefCounted
## What controllers can say and what pilots do about it: Sim.execute / Sim.available_commands, and every request a crew makes.

const Nav := preload("res://sim/nav.gd")
const P := Aircraft.Phase
const DIR_WORD := {"SALTY": "north", "EMBER": "east", "DUNES": "south", "WESTN": "west"}
const TWY_ORDER := ["R", "D", "E", "F", "G", "H", "T"]
const LIGHT_SIGNALS := [["steady_green", "Steady green"], ["flashing_green", "Flashing green"], ["steady_red", "Steady red"], ["flashing_red", "Flashing red"], ["flashing_white", "Flashing white"]]

var sim
var rng := RandomNumberGenerator.new()
var _route_cache := {}

func setup(s) -> void:
	sim = s
	rng.seed = hash("crews") + int(sim.cfg.get("seed", 1))

# ================================================================== pilots' requests
func raise_request(ac: Aircraft, st: Nav.AcState, kind: StringName, data := {}, spoken: StringName = &"") -> void:
	if ac.request == kind: return
	ac.request = kind; ac.request_time = sim.time; ac.checked_in = true; st.last_call = sim.time
	Bus.request_raised.emit(ac)
	Radio.pilot_call(ac, spoken if spoken != &"" else kind, data)

func call_in(ac: Aircraft, st: Nav.AcState, kind: StringName, data := {}) -> void:
	st.last_call = sim.time
	Radio.pilot_call(ac, kind, data)

func clear_request(ac: Aircraft, kinds := []) -> void:
	if ac.request == &"" or (not kinds.is_empty() and not kinds.has(ac.request)): return
	ac.request = &""
	Bus.request_cleared.emit(ac)

## The crew's to-do list, called about twice a second per aircraft.
func think(ac: Aircraft, st: Nav.AcState) -> void:
	var t: float = sim.time
	if ac.emergency == "radio": clear_request(ac); return # nobody hears them
	if st.call_t >= 0.0 and t >= st.call_t: st.call_t = -1.0; _first_call(ac, st)
	match ac.phase:
		P.PARKED:
			if ac.is_arrival or ac.request != &"": return
			var due: float = ac.tags.get("call_at", maxf(float(ac.tags.get("added", 0.0)) + 5.0, ac.sched_time - 420.0))
			if ac.controller == &"DEL":
				if not ac.has_clearance:
					if t >= due: raise_request(ac, st, &"CLEARANCE")
				elif t > float(st.said.get("clr", t)) + 30.0: raise_request(ac, st, &"HANDOFF", {"pos": &"GND"})
			elif ac.controller == &"GND" and ac.has_clearance:
				if st.ready_t < 0.0: st.ready_t = maxf(t + 3.0, maxf(ac.sched_time, float(ac.tags.get("call_at", 0.0)) if not ac.tags.has("cleared_dep") else ac.sched_time))
				if t >= st.ready_t: raise_request(ac, st, &"PUSH")
		P.TAXI_OUT, P.HOLD_SHORT, P.VACATING, P.TAXI_IN:
			_ground_calls(ac, st, t)
		P.CLIMB:
			if ac.request != &"": return
			var r := Units.dist_nm(ac.pos, Vector3.ZERO)
			if ac.controller == &"TWR":
				if t - float(ac.tags.get("airborne_time", t)) > 75.0 or ac.alt() > 3200.0: raise_request(ac, st, &"HANDOFF", {"pos": &"APP"})
			elif ac.controller == &"APP" and st.call_t < 0.0 and (r > 31.0 or ac.alt() > 10700.0) and t - st.last_call > 60.0: raise_request(ac, st, &"HANDOFF", {"pos": &"CTR"})
		P.ARRIVAL:
			if ac.controller == &"APP":
				if not ac.checked_in:
					if ac.request == &"" and st.call_t < 0.0 and t >= float(ac.tags.get("call_at", float(ac.tags.get("added", 0.0)) + 4.0)): raise_request(ac, st, &"CHECKIN")
				elif ac.request in [&"", &"VECTOR"]: _vectors_nag(ac, st)
			elif ac.controller == &"TWR" and ac.approach_runway == "" and ac.request == &"" and st.call_t < 0.0 and t - st.last_call > 60.0: raise_request(ac, st, &"HANDOFF", {"pos": &"APP"})
		P.FINAL:
			_final_calls(ac, st, t)

func _final_calls(ac: Aircraft, st: Nav.AcState, t: float) -> void:
	var d := -Airport.rwy_local(ac.approach_runway, ac.pos).x / Units.M_PER_NM
	if ac.controller == &"TWR":
		if st.call_t >= 0.0 or ac.cleared_land: return
		if not st.said.has("landing"):
			if t >= float(ac.tags.get("call_at", 0.0)): st.said["landing"] = t; raise_request(ac, st, &"LANDING", {"runway": ac.approach_runway})
		elif ac.request == &"" and d < 2.2 and not st.said.has("landing2"): st.said["landing2"] = t; raise_request(ac, st, &"LANDING", {"runway": ac.approach_runway})
	elif ac.controller == &"APP" and d < 5.0 and ac.request == &"" and st.call_t < 0.0: raise_request(ac, st, &"HANDOFF", {"pos": &"TWR"})
	elif ac.controller == &"APP" and not ac.checked_in and ac.request == &"" and st.call_t < 0.0: raise_request(ac, st, &"CHECKIN")

## Its runway has closed on the way there, and another one is in use: it needs a new way.
func lost_runway(ac: Aircraft) -> bool:
	return not ac.is_arrival and ac.phase in [P.TAXI_OUT, P.HOLD_SHORT] and not ac.cleared_takeoff and not ac.luaw and Airport.RWY.has(ac.assigned_runway) and sim.closed_runways.has(Airport.RWY[ac.assigned_runway].pair) and sim.rwy_config.dep.any(func(r): return not sim.closed_runways.has(Airport.RWY[r].pair))

func _ground_calls(ac: Aircraft, st: Nav.AcState, t: float) -> void:
	if lost_runway(ac) and st.call_t < 0.0 and ac.controller in [&"GND", &"TWR"]:
		var who := "%s %s" % [ac.assigned_runway, ac.controller]
		if st.said.get("lost", "") == who or not ac.request in [&"", &"HANDOFF", &"TAKEOFF"]: return
		st.said["lost"] = who; clear_request(ac)
		if ac.controller == &"GND": raise_request(ac, st, &"TAXI", {"text": "runway %s is closed, which way now?" % ac.assigned_runway})
		else: raise_request(ac, st, &"HANDOFF", {"pos": &"GND", "text": "runway %s is closed, back to Ground for a new way?" % ac.assigned_runway})
		return
	if ac.request != &"" and ac.request != &"HANDOFF" or st.call_t >= 0.0: return
	var nx: Dictionary = sim.ground.next_stop(st)
	var near: bool = not nx.is_empty() and nx.has("near")
	if near and nx.kind == "cross":
		if ac.controller == &"TWR": raise_request(ac, st, &"CROSS", {"runway": nx.pair})
		elif ac.request == &"" and st.at_stop and st.stopped_t > 5.0: raise_request(ac, st, &"HANDOFF", {"pos": &"TWR"})
		return
	if near and nx.kind == "entry" and not ac.cleared_takeoff and not ac.luaw:
		if ac.controller == &"TWR": raise_request(ac, st, &"TAKEOFF", {"runway": ac.assigned_runway, "first": sim.separation.first_at_entry(ac, st)})
		elif ac.request == &"" and st.at_stop and st.stopped_t > 5.0: raise_request(ac, st, &"HANDOFF", {"pos": &"TWR"})
		return
	if st.cleared_rwy and ac.request == &"" and ac.controller == &"TWR" and not _has_kind(st, "cross") and (ac.is_arrival or ac.tags.has("rejected")):
		if t - float(st.said.get("vacated", t)) > 25.0: raise_request(ac, st, &"HANDOFF", {"pos": &"GND"})

func _vectors_nag(ac: Aircraft, st: Nav.AcState) -> void:
	var out := Units.dist_nm(ac.pos, Vector3.ZERO)
	if out > 33.0 and (ac.asg_heading >= 0.0 or ac.approach_runway != "") and absf(Units.turn(ac.track, Units.bearing(Vector3.ZERO, ac.pos))) < 80.0:
		# on a heading that somebody gave it and then forgot
		st.nag_t = minf(st.nag_t, 85.0) - 0.5
		if st.nag_t <= 0.0: st.nag_t = 85.0; _want_vector(ac, st, {"text": "we are %d miles out and flying away from the field, request a heading" % roundi(out)})
		return
	if not st.never_vectored or st.lat != Nav.Lat.HEADING or ac.asg_heading >= 0.0 or ac.approach_runway != "": return
	st.nag_t -= 0.5
	if st.nag_t <= 0.0:
		st.nag_t = 85.0
		_want_vector(ac, st, {"text": pick_text(["request vectors", "we are at the end of the arrival, request vectors", "looking for a turn towards the final"])})
	if out > 33.0 and absf(Units.turn(ac.track, Units.bearing(Vector3.ZERO, ac.pos))) < 80.0 and Airport.ARR_FIXES.has(ac.fix):
		# never leave the airspace unattended: go back to the last fix of the arrival
		ac.direct_fix = Airport.ARR_FIXES[ac.fix].via; st.lat = Nav.Lat.DIRECT
		call_in(ac, st, &"VECTORS", {"text": "nobody gave us a turn, going back to " + ac.direct_fix})

## Says that it needs a heading, and stands among those who wait until it gets one.
func _want_vector(ac: Aircraft, st: Nav.AcState, words: Dictionary) -> void:
	if ac.request == &"" and ac.controller == &"APP": ac.request = &"VECTOR"; ac.request_time = sim.time; Bus.request_raised.emit(ac)
	call_in(ac, st, &"VECTORS", words)

func pick_text(a: Array) -> String:
	return a[rng.randi() % a.size()]

func _has_kind(st: Nav.AcState, kind: String) -> bool:
	for x in st.stops:
		if x.kind == kind and not x.done: return true
	return false

## First words on a new frequency, a few seconds after the handoff.
func _first_call(ac: Aircraft, st: Nav.AcState) -> void:
	match ac.controller:
		&"GND":
			if ac.phase in [P.VACATING, P.TAXI_IN]:
				if ac.is_arrival:
					if not ac.tags.get("gate_cleared", false): raise_request(ac, st, &"TAXI_IN", {"runway": ac.approach_runway})
				else: raise_request(ac, st, &"TAXI")
			elif ac.phase == P.PUSHBACK and st.push_stage == 3 and ac.taxi_nodes.is_empty(): raise_request(ac, st, &"TAXI")
		&"TWR":
			if ac.phase == P.FINAL: st.said["landing"] = sim.time; raise_request(ac, st, &"LANDING", {"runway": ac.approach_runway})
			elif not ac.on_ground: raise_request(ac, st, &"CHECKIN")
		&"APP":
			raise_request(ac, st, &"CHECKIN")
		&"CTR": ac.checked_in = true

# ------------------------------------------------------------------ things that happen to an aircraft (called by flight.gd / ground.gd)
func near_stop(ac: Aircraft, st: Nav.AcState, _stop: Dictionary) -> void:
	_ground_calls(ac, st, sim.time)

func reached_stop(ac: Aircraft, st: Nav.AcState, stop: Dictionary) -> void:
	var kind: String = stop.get("kind", "end")
	match kind:
		"entry":
			if ac.phase == P.TAXI_OUT: sim.set_phase(ac, P.HOLD_SHORT)
		"stand":
			stop.done = true; st.roll_t = 0.0; st.at_stop = true
			ac.holding = false; ac.taxi_nodes = []; ac.hold_short = []; ac.pitch = 0.0; ac.bank = 0.0; ac.steer = 0.0; ac.flaps = 0.0
			ac.tags.erase("gate_cleared"); ac.tags.arrived_time = sim.time
			clear_request(ac)
			sim.set_phase(ac, P.ARRIVED)
		"lineup":
			if ac.phase != P.LINED_UP: sim.set_phase(ac, P.LINED_UP)
	think(ac, st)

func entered_runway(ac: Aircraft, st: Nav.AcState, pair: String) -> void:
	if ac.phase in [P.TAXI_OUT, P.HOLD_SHORT] and (ac.luaw or ac.cleared_takeoff) and Airport.RWY.has(ac.assigned_runway) and Airport.RWY[ac.assigned_runway].pair == pair: sim.set_phase(ac, P.LINED_UP)
	sim.separation.entered_runway(ac, st, pair)

func left_runway(ac: Aircraft, st: Nav.AcState, pair: String) -> void:
	st.cross_ok.erase(pair); ac.tags.cross_ok = false
	sim.separation.left_runway(ac, st, pair)
	if st.said.has("then_ground"): # was told to call Ground on the other side
		st.said.erase("then_ground")
		if ac.controller == &"TWR" and not _has_kind(st, "cross"): _set_controller(ac, st, &"GND")
	if ac.phase == P.VACATING and (ac.is_arrival or ac.tags.has("rejected")):
		st.said["vacated"] = sim.time
		if ac.tags.get("gate_cleared", false): sim.set_phase(ac, P.TAXI_IN)
		if not _has_kind(st, "cross"):
			var first := not st.cleared_rwy
			st.cleared_rwy = true
			if first and ac.controller == &"TWR" and ac.request == &"": call_in(ac, st, &"CLEAR_OF_RUNWAY", {"runway": ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway})

func push_done(ac: Aircraft, st: Nav.AcState) -> void:
	if not st.pending_taxi.is_empty():
		var c := st.pending_taxi; st.pending_taxi = {}
		if _taxi(ac, st, c).ok: return
	ac.holding = true
	if ac.controller == &"GND" and st.call_t < 0.0: raise_request(ac, st, &"TAXI")

func stuck(ac: Aircraft, st: Nav.AcState, by: Aircraft) -> void:
	st.said["stuck_n"] = int(st.said.get("stuck_n", 0)) + 1
	var who := by.spoken_callsign if by != null else "traffic"
	if ac.request == &"": ac.request = &"STUCK"; ac.request_time = sim.time; Bus.request_raised.emit(ac)
	call_in(ac, st, &"STUCK", {"text": "we are nose to nose with %s and cannot move" % who, "with": by.id if by != null else 0})
	sim.raise_alert("caution", "stuck", "%s and %s block each other" % [ac.callsign, by.callsign if by != null else "traffic"], [ac] + ([by] if by != null else []), "stuck%d" % ac.id)

func unstuck(ac: Aircraft, _st: Nav.AcState) -> void:
	clear_request(ac, [&"STUCK"]); sim.clear_alert("stuck%d" % ac.id)

## It got an order and tries once more. If it still cannot move after that, it calls again.
func _try_again(ac: Aircraft, st: Nav.AcState) -> void:
	unstuck(ac, st); st.stuck_t = 0.0; st.stuck_called = false

func after_tow(ac: Aircraft, st: Nav.AcState) -> void:
	sim.clear_alert("stuck%d" % ac.id)
	clear_request(ac, [&"STUCK"])
	if st.tow.get("way", []).size() > 0: sim.ground.new_route(ac, st, st.tow.way, st.goal)
	if str(st.tow.get("to", "")) != "" and sim.find(st.tow.to) != null: ac.give_way_to = st.tow.to; st.said.erase("gw_min")
	else: ac.give_way_to = ""
	st.tow = {}
	for o: Aircraft in sim.aircraft: # whoever was in the way lets it go first now
		if o != ac and o.on_ground and Units.dist_h(o.pos, ac.pos) < 600.0: sim.ground.prio["%d:%d" % [mini(ac.id, o.id), maxi(ac.id, o.id)]] = {"win": ac.id, "t": sim.time + 25.0}

func went_around(ac: Aircraft, st: Nav.AcState, rw: String, why: String) -> void:
	clear_request(ac); ac.tags.erase("call_at")
	st.said.erase("landing2")
	sim.go_arounds += 1
	if why == "": return # told to: the readback says it all
	call_in(ac, st, &"GOING_AROUND", {"runway": rw, "reason": why})
	Bus.toast.emit("%s is going around: %s" % [ac.callsign, why], "warn")

func landed(ac: Aircraft, _st: Nav.AcState) -> void:
	clear_request(ac)

## Tower's missed approach goes straight back to Approach.
func missed_approach_handoff(ac: Aircraft, st: Nav.AcState) -> void:
	if ac.controller != &"APP": _set_controller(ac, st, &"APP", 3.0)

func flew_through(ac: Aircraft, st: Nav.AcState, rw: String, why: String) -> void:
	st.never_vectored = true; st.nag_t = 60.0
	_want_vector(ac, st, {"text": "we went through the localizer for %s, %s, request vectors" % [rw, why]})
	sim.raise_alert("caution", "localizer", "%s flew through the %s localizer" % [ac.callsign, rw], [ac], "loc%d" % ac.id, 25.0)

func rejected_takeoff(ac: Aircraft, st: Nav.AcState, why: String) -> void:
	call_in(ac, st, &"REJECTED_TAKEOFF", {"reason": why})
	Bus.toast.emit("%s rejects its takeoff: %s" % [ac.callsign, why], "warn")

func _set_controller(ac: Aircraft, st: Nav.AcState, pos: StringName, delay := -1.0) -> void:
	var old := ac.controller
	clear_request(ac)
	ac.controller = pos; ac.checked_in = false; ac.tags.erase("call_at")
	st.call_t = sim.time + (delay if delay >= 0.0 else rng.randf_range(2.5, 5.0))
	Bus.controller_changed.emit(ac, old, pos)

# ================================================================== execute
func _ok() -> Dictionary: return {"ok": true, "reason": ""}
func _no(why: String) -> Dictionary: return {"ok": false, "reason": why}

func _alt_of(c: Dictionary) -> float: return float(c.alt) if c.get("alt") != null else -1.0

## Mistakes in the finer blanks of an instruction that the crew cannot miss. Everything else is read back and flown as said.
func _noticed(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> String:
	match str(c.get("t", "")):
		"CLEARANCE":
			if str(c.get("dest", "")) != "" and ac.destination != "" and str(c.dest) != ac.destination: return "Our flight plan says %s" % (ac.dest_name if ac.dest_name != "" else ac.destination)
		"ALTITUDE":
			var d := float(c.get("ft", ac.alt())) - ac.alt()
			if str(c.get("way", "")) == "climb" and d < -600.0 or str(c.get("way", "")) == "descend" and d > 600.0: return "We are at %d now, confirm the altitude?" % int(snappedf(ac.alt(), 100.0))
		"LUAW", "TAKEOFF":
			var at := str(c.get("at", ""))
			if at == "" or ac.phase == P.LINED_UP or not Airport.RWY.has(ac.assigned_runway): return ""
			for e in Airport.entries(ac.assigned_runway):
				if e.node == st.goal and e.name != at: return "We are at %s" % e.name
		"GO_AROUND":
			if c.has("alt") and float(c.alt) < 1000.0: return "Confirm the altitude for the go-around?"
	return ""

## Orders for a plane that can roll. One that has stopped for good on a runway, or beside it, waits for the tug.
const DRIVES := ["CONTINUE_TAXI", "CROSS", "TAXI", "TAXI_GATE", "PUSHBACK", "EXIT", "LUAW", "TAKEOFF", "CONTACT"]
func execute(ac: Aircraft, cmd: Dictionary) -> Dictionary:
	var st: Nav.AcState = sim.state_of(ac)
	if st == null: return _no("Not on this frequency")
	if ac.phase == P.CRASHED: return _no("No answer")
	if ac.tags.has("excursion") and str(cmd.get("t", "")) in DRIVES: return _no("We cannot move, we stay where we are")
	if ac.tags.has("stuck") and str(cmd.get("t", "")) in DRIVES and cmd.t != "CONTACT": return _no(str(ac.tags.stuck))
	cmd = InstructionBook.to_sim(cmd)
	var doubt := _noticed(ac, st, cmd)
	if doubt != "": return _no(doubt)
	match str(cmd.get("t", "")):
		"CLEARANCE": return _clearance(ac, st, cmd)
		"PUSHBACK": return _pushback(ac, st, cmd)
		"TAXI": return _taxi(ac, st, cmd)
		"TAXI_GATE": return _taxi_gate(ac, st, cmd)
		"GIVE_WAY":
			var o: Aircraft = sim.find(str(cmd.get("to", "")))
			if o == null or o == ac: return _no("We don't see that traffic")
			if not ac.on_ground: return _no("We are airborne")
			ac.give_way_to = o.callsign; st.said.erase("gw_min"); st.scan_t = 0.0
			return _ok()
		"HOLD_POSITION":
			if not ac.on_ground or ac.phase in [P.LANDING_ROLL]: return _no("We can't stop here")
			if ac.phase == P.TAKEOFF_ROLL: return _cancel_takeoff(ac, st)
			if ac.phase in [P.PARKED, P.ARRIVED]: return _ok()
			if ac.cleared_takeoff: _cancel_takeoff(ac, st)     # it needs a new clearance afterwards
			st.hold_cmd = true
			if st.v == 0.0: ac.holding = true
			clear_request(ac, [&"STUCK"])
			return _ok()
		"CONTINUE_TAXI":
			st.hold_cmd = false; ac.give_way_to = ""; ac.holding = st.at_stop; st.scan_t = 0.0; st.stopped_t = 0.0
			_try_again(ac, st)
			return _ok()
		"CROSS": return _cross(ac, st, cmd)
		"LUAW", "TAKEOFF": return _enter(ac, st, cmd)
		"CANCEL_TAKEOFF": return _cancel_takeoff(ac, st)
		"CONTINUE":
			if ac.on_ground: return _no("We are on the ground")
			clear_request(ac, [&"LANDING", &"CHECKIN"]); return _ok()
		"LAND": return _land(ac, st, cmd)
		"GO_AROUND":
			if ac.on_ground or not ac.is_arrival: return _no("We are on the ground" if ac.on_ground else "We are not on approach")
			if ac.phase == P.GO_AROUND: return _ok()
			if ac.approach_runway == "": return _no("We are not on approach")
			sim.flight.go_around(ac, st, "")
			if _alt_of(cmd) > 0.0: ac.asg_alt = _alt_of(cmd)
			return _ok()
		"EXIT": return _exit(ac, st, cmd)
		"HEADING": return _heading(ac, st, cmd)
		"ALTITUDE": return _altitude(ac, st, cmd)
		"SPEED": return _speed(ac, st, cmd)
		"DIRECT": return _direct(ac, st, cmd)
		"APPROACH": return _approach(ac, st, cmd)
		"CANCEL_APPROACH":
			if ac.approach_runway == "": return _no("We were not cleared for one")
			_break_off(ac, st); return _ok()
		"CONTACT": return _contact(ac, st, cmd)
		"RADAR_CONTACT", "ROGER":
			clear_request(ac, [&"CHECKIN"]); ac.checked_in = true; return _ok()      # a polite word moves nobody: who cannot move still needs help
		"STANDBY", "SAY_AGAIN", "WIND": return _ok()
		"ASK":
			if sim.events != null: sim.events.stories.asked(ac, str(cmd.get("what", "nature")))
			return _ok()
		"TELL_GEAR":
			if sim.events == null or not sim.events.stories.can_see_gear(ac): return _no("You cannot see our wheels from there")
			sim.events.stories.gear_seen(ac, str(cmd.get("gear", "unseen"))); return _ok()
		"TRAFFIC":
			ac.tags.traffic = cmd.get("id", 0); return _ok()
		"LIGHT": return _light(ac, st, str(cmd.get("signal", "")))
	return _no("Say again?")

func _clearance(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if ac.phase != P.PARKED or ac.is_arrival: return _no("We already have our clearance")
	var ok: Dictionary = ac.tags.get("plan", {"sid": Airport.DEP_FIXES.get(ac.fix, {}).get("sid", ac.sid), "alt": 5000, "cruise": ac.cruise_fl, "squawk": ac.squawk})
	var sid := str(c.get("sid", ac.sid))
	var err := []
	if sid != str(ok.sid): err.append("sid")
	if int(c.get("alt", 5000)) != int(ok.alt): err.append("alt")
	if int(c.get("cruise", ac.cruise_fl)) != int(ok.cruise): err.append("cruise")
	if str(c.get("squawk", ac.squawk)) != str(ok.squawk): err.append("squawk")
	ac.sid = sid; ac.initial_alt = int(c.get("alt", 5000)); ac.cruise_fl = int(c.get("cruise", ac.cruise_fl)); ac.squawk = str(c.get("squawk", ac.squawk))
	for f in Airport.DEP_FIXES:
		if Airport.DEP_FIXES[f].sid == sid: st.sid_fix = f
	if st.sid_fix == "": st.sid_fix = ac.fix
	if err.is_empty(): ac.plan_errors = []; ac.tags.erase("clearance_errors")
	else: ac.tags.clearance_errors = err
	ac.has_clearance = true; st.said["clr"] = sim.time
	if ac.assigned_runway == "": ac.assigned_runway = _dep_runway(ac)
	clear_request(ac, [&"CLEARANCE"])
	return _ok()

func _pushback(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if ac.request == &"STUCK" and ac.phase != P.PARKED:
		if sim.ground.tow_back(ac, st): return _ok()
		var o: Aircraft = sim.by_id(st.block_by)
		return _no("The tug is moving %s already" % o.callsign if o != null and sim.state_of(o) != null and sim.state_of(o).pull_to >= 0.0 else "There is no room to pull us back")
	if ac.is_arrival or ac.phase == P.ARRIVED: return _no("We just got here")
	if ac.phase != P.PARKED or not Airport.stands.has(ac.stand): return _no("We are already off the stand")
	if not ac.has_clearance: return _no("We don't have our clearance yet")
	var face := str(c.get("face", ""))
	if face != "E" and face != "W": face = _best_face(ac)
	clear_request(ac)
	sim.ground.begin_push(ac, st, face)
	return _ok()

func _dep_runway(ac: Aircraft) -> String:
	var dep: Array = sim.rwy_config.dep
	if ac.assigned_runway != "" and (dep.has(ac.assigned_runway) or dep.is_empty()): return ac.assigned_runway
	return str(dep[0]) if not dep.is_empty() else "27L"

func _best_face(ac: Aircraft) -> String:
	var f: Array = Airport.push_faces(ac.stand, Airport.entries(_dep_runway(ac))[0].node)
	return f[0] if not f.is_empty() else "E"

## Turns the route in a command into one that starts where the aircraft is now. [] when it cannot be driven.
func fit_route(ac: Aircraft, st: Nav.AcState, route: Array, goal: String, via: Array) -> Array:
	var s: Dictionary = sim.ground.start_of(ac, st)
	if route.size() > 0 and route[-1] == goal and _connected(route):
		var i := route.find(s.node)
		if i >= 0:
			var r := route.slice(i)
			if r.size() < 2 or s.heading < 0.0 or absf(Units.turn(s.heading, Units.bearing(Airport.nodes[r[0]].p, Airport.nodes[r[1]].p))) <= 105.0: return r
		elif st.path.size() < 2:
			return route
		else: # joins the given route a little further on
			for k in mini(route.size(), 6):
				var j: Array = Airport.route(s.node, route[k], {"heading": s.heading})
				if j.size() < 2 or Airport.route_length(j) > 500.0: continue
				if k + 1 < route.size() and absf(Units.turn(Units.bearing(Airport.nodes[j[-2]].p, Airport.nodes[j[-1]].p), Units.bearing(Airport.nodes[route[k]].p, Airport.nodes[route[k + 1]].p))) > 105.0: continue
				return j + route.slice(k + 1)
	if s.node == goal: return [goal]
	var r2: Array = Airport.route(s.node, goal, {"heading": s.heading, "via": via})
	if r2.is_empty() and not via.is_empty(): r2 = Airport.route(s.node, goal, {"heading": s.heading})
	return r2

func _connected(r: Array) -> bool:
	for i in r.size():
		if not Airport.nodes.has(r[i]): return false
		if i > 0 and not Airport.edges.has(r[i - 1] + ">" + r[i]): return false
	return true

## Between the last turn-off and the line of a runway that has closed nobody can turn round: the way out leads over that runway. [] when it is not closed.
func over_closed(ac: Aircraft, st: Nav.AcState, goal: String) -> Array:
	var shut: String = Airport.RWY[ac.assigned_runway].pair if Airport.RWY.has(ac.assigned_runway) else ""
	if not sim.closed_runways.has(shut) or not ac.phase in [P.TAXI_OUT, P.HOLD_SHORT]: return []
	var s: Dictionary = sim.ground.start_of(ac, st); var r: Array = Airport.route(s.node, goal, {"heading": s.heading, "allow_runway": true})
	for i in r.size() - 1:
		var e: Dictionary = Airport.edges[r[i] + ">" + r[i + 1]]
		if e.kind in ["runway", "entry"] and e.pair != shut: return []
	return r

func _taxi(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not ac.on_ground: return _no("We are airborne")
	if ac.is_arrival and ac.phase != P.PARKED: return _no("We just landed, we need the gate")
	if ac.phase == P.PARKED or ac.phase == P.ARRIVED: return _no("We still need the pushback")
	if ac.phase in [P.TAKEOFF_ROLL, P.LINED_UP]: return _no("We are on the runway")
	var rw := str(c.get("runway", _dep_runway(ac)))
	if not Airport.RWY.has(rw): return _no("Which runway?")
	var en := {}
	for e in Airport.entries(rw):
		if e.name == str(c.get("entry", "")): en = e
	if en.is_empty(): en = Airport.entries(rw)[0]
	if ac.phase == P.PUSHBACK and st.push_stage < 3:
		st.pending_taxi = c.duplicate(true); ac.assigned_runway = rw
		clear_request(ac, [&"TAXI"]); return _ok()
	if c.has("route"):
		var last: String = c.route[-1] if c.route.size() > 0 else ""
		if last != en.node and last.begins_with("H_") and Airport.nodes.has(last) and Airport.entries(rw).any(func(e): return e.node == last): en = Airport.entries(rw).filter(func(e): return e.node == last)[0]
	var r := fit_route(ac, st, c.get("route", []), en.node, c.get("via", []))
	var over := ""
	if r.is_empty(): r = over_closed(ac, st, en.node); over = Airport.RWY[ac.assigned_runway].pair if not r.is_empty() else ""
	if r.is_empty(): return _no("We can't get there from here")
	if not _parked_clear(ac, r): return _no("That way is blocked")
	ac.assigned_runway = rw; ac.luaw = false; ac.cleared_takeoff = false
	sim.ground.new_route(ac, st, r, en.node)
	if over != "": st.cross_ok[over] = true; ac.tags.cross_ok = true; st.stops = st.stops.filter(func(x): return x.kind != "entry" or x.node == en.node); sim.ground.refresh_limit(ac, st)
	st.hold_cmd = false; st.chain = []; ac.holding = false; st.cleared_rwy = false; ac.tags.erase("rejected")
	ac.tags.via = Airport.route_names(r)
	if ac.phase != P.TAXI_OUT: sim.set_phase(ac, P.TAXI_OUT)
	clear_request(ac, [&"TAXI", &"TAKEOFF"]); _try_again(ac, st)
	return _ok()

func _parked_clear(_ac: Aircraft, _r: Array) -> bool:
	return true

func stand_user(stand: String, except: Aircraft) -> Aircraft:
	for o: Aircraft in sim.aircraft:
		if o != except and o.stand == stand and (o.phase in [P.PARKED, P.ARRIVED] or (o.phase == P.PUSHBACK and sim.state_of(o).push_stage == 0)): return o
	return null

func _taxi_gate(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not ac.on_ground: return _no("We are still airborne")
	if ac.phase == P.ARRIVED: return _no("We are on stand")
	if not ac.is_arrival and not ac.tags.has("rejected"): return _no("We are departing")
	if ac.phase == P.LANDING_ROLL: return _no("We are still on the runway")
	var stand := str(c.get("stand", ac.stand))
	if not Airport.stands.has(stand): return _no("Which stand?")
	if Airport.stands[stand].size < st.size: return _no("Stand %s is too small for us" % stand)
	var o := stand_user(stand, ac)
	if o != null: return _no("Stand %s is occupied" % stand)
	var r := fit_route(ac, st, c.get("route", []), "S" + stand, c.get("via", []))
	if r.is_empty(): return _no("We can't get there from here")
	ac.stand = stand; ac.tags.gate_cleared = true; ac.tags.via = Airport.route_names(r)
	sim.ground.new_route(ac, st, r, "S" + stand)
	st.hold_cmd = false; ac.holding = false
	if ac.phase != P.TAXI_IN and st.on_rwy == "": sim.set_phase(ac, P.TAXI_IN)
	elif st.on_rwy != "": st.said["to_taxi_in"] = 1
	clear_request(ac, [&"TAXI_IN", &"HANDOFF"]); _try_again(ac, st)
	return _ok()

func _cross(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not ac.on_ground: return _no("We are airborne")
	var pr := str(c.get("runway", ""))
	if Airport.RWY.has(pr): pr = Airport.RWY[pr].pair
	if pr == "" and not ac.hold_short.is_empty(): pr = ac.hold_short[0]
	var hit := false
	for x in st.stops:
		if x.kind == "cross" and not x.done and x.pair == pr: x.done = true; hit = true; break
	if not hit: return _no("We are not crossing that runway")
	if str(c.get("after", "")) == "ground": st.said["then_ground"] = true
	st.cross_ok[pr] = true; ac.tags.cross_ok = true; st.hold_cmd = false; ac.holding = false
	sim.ground.refresh_limit(ac, st)
	clear_request(ac, [&"CROSS", &"HANDOFF"])
	return _ok()

func _enter(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not ac.on_ground: return _no("We are airborne")
	if ac.phase == P.TAKEOFF_ROLL: return _no("We are rolling")
	if not ac.phase in [P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP]: return _no("We are not at the runway")
	var rw := str(c.get("runway", ac.assigned_runway))
	if rw != ac.assigned_runway: return _no("We are holding short of %s" % ac.assigned_runway)
	if not ac.has_clearance: return _no("We don't have our IFR clearance")
	if _has_kind(st, "cross"): return _no("We still have to cross a runway")
	if ac.phase != P.LINED_UP and not sim.ground.enter_runway(ac, st, rw): return _no("We are not at the runway")
	for x in st.stops:
		if x.kind == "entry": x.done = true
	st.hold_cmd = false; ac.luaw = true
	if c.t == "TAKEOFF":
		ac.cleared_takeoff = true
		var h := float(c.get("heading", -1))
		ac.asg_heading = fposmod(h, 360.0) if h >= 0.0 else -1.0
		ac.asg_alt = float(ac.initial_alt)
		for x in st.stops:
			if x.kind == "lineup": x.done = true
		if st.sid_fix == "": st.sid_fix = ac.fix
	st.cross_ok[Airport.RWY[rw].pair] = true
	sim.ground.refresh_limit(ac, st)
	ac.holding = false
	clear_request(ac, [&"TAKEOFF", &"HANDOFF"])
	return _ok()

func _cancel_takeoff(ac: Aircraft, st: Nav.AcState) -> Dictionary:
	if ac.phase == P.TAKEOFF_ROLL:
		if st.rejecting: return _ok()
		if ac.ias >= 100.0 or ac.gs >= 105.0: return _no("We are too fast to stop")
		sim.ground.reject(ac, st, "tower instruction"); return _ok()
	if not ac.on_ground: return _no("We are airborne")
	if not ac.cleared_takeoff and not ac.luaw: return _no("We had no takeoff clearance")
	ac.cleared_takeoff = false
	if st.on_rwy == "" and ac.phase != P.LINED_UP: # still behind the line: stay there
		ac.luaw = false
		for x in st.stops:
			if x.kind == "entry" and x.s > st.s - 2.5: x.done = false
			elif x.kind == "lineup": x.done = false
	else:
		for x in st.stops:
			if x.kind == "lineup": x.done = false; x.s = maxf(x.s, st.s + st.v * st.v / 1.6)
	sim.ground.refresh_limit(ac, st)
	return _ok()

func _land(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if ac.on_ground: return _no("We are on the ground")
	var rw := str(c.get("runway", ac.approach_runway))
	if ac.approach_runway == "": return _no("We are not on an approach")
	if rw != ac.approach_runway:
		if not Airport.RWY.has(rw) or Airport.RWY[rw].hdg != Airport.RWY[ac.approach_runway].hdg: return _no("We are lined up with %s" % ac.approach_runway)
		var d := -Airport.rwy_local(rw, ac.pos).x / Units.M_PER_NM
		if d < 3.0 or not sim.wx.is_vmc(): return _no("We are too close in to change to %s" % rw if d < 3.0 else "We can't see the other runway")
		ac.approach_runway = rw; ac.assigned_runway = rw; ac.approach_kind = "VIS" # side-step to the parallel runway
	ac.cleared_land = true
	clear_request(ac, [&"LANDING", &"CHECKIN", &"HANDOFF"])
	if str(c.get("exit", "")) != "" and not _exit(ac, st, {"name": c.exit}).ok: call_in(ac, st, &"POSITION", {"text": "cleared to land, but we can't make %s" % c.exit})
	return _ok()

func _exit(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	var nm := str(c.get("name", ""))
	var rw := ac.approach_runway
	if rw == "" or not ac.is_arrival: return _no("We are not landing")
	if ac.phase != P.LANDING_ROLL and ac.on_ground: return _no("We are already off the runway")
	var e: Array = Airport.exits(rw).filter(func(x): return x.name == nm)
	if e.is_empty(): return _no("We can't turn off there")
	if not _can_make(ac, st, e[0]): return _no(("We can't make %s any more" if ac.on_ground else "We can't stop in time for %s") % nm)
	st.exit_pref = nm
	if ac.on_ground: sim.ground._choose_exit(ac, st, Airport.RWY[rw])
	return _ok()

## Can it slow down for this exit? A wet runway counts, as on the landing roll itself (sim/ground.gd _choose_exit).
## easily: without braking hard, also when it touches down a little late. That is what the computer suggests.
func _can_make(ac: Aircraft, st: Nav.AcState, e: Dictionary, easily := false) -> bool:
	var dm: float = sim.ground._dec_max(st) * (0.95 if easily else 1.1); var ve: float = sim.ground._exit_speed(e)
	if ac.on_ground:
		var room: float = e.dist - Airport.rwy_local(ac.approach_runway, ac.pos).x - 60.0
		return room >= 30.0 and (st.v * st.v - ve * ve) / (2.0 * room) <= dm
	var v: float = st.vref * 0.514 * 1.03
	if easily: return (v * v - ve * ve) / (2.0 * maxf(sim.ground._exit_start(e) - 480.0 - v * 1.6, 1.0)) <= dm
	return (v * v) / (2.0 * maxf(e.dist - 480.0, 1.0)) <= dm

func _airborne(ac: Aircraft) -> bool:
	return not ac.on_ground and ac.phase != P.CRASHED

## Leaves the approach and flies on as directed.
func _break_off(ac: Aircraft, st: Nav.AcState) -> void:
	var was := st.loc
	st.loc = false; st.gs = false; ac.established = false; ac.cleared_land = false; ac.approach_runway = ""; ac.approach_kind = ""; st.over_gs_t = 0.0; st.checked_wind = false
	st.said.erase("landing"); st.said.erase("landing2")
	if was or st.lat == Nav.Lat.VISUAL or st.lat == Nav.Lat.LOC:
		st.lat = Nav.Lat.HEADING; st.hdg_after = ac.heading
		ac.asg_heading = fposmod(roundf(ac.heading) - 1.0, 360.0) + 1.0; ac.asg_turn = ""; st.turn_dir = ""     # straight on, not back to the heading that led it onto the localizer
		if ac.asg_alt < ac.alt() - 100.0 or ac.asg_alt < 0.0: ac.asg_alt = maxf(2000.0, snappedf(ac.alt(), 500.0))
	if ac.phase == P.FINAL: sim.set_phase(ac, P.ARRIVAL)

func _heading(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not _airborne(ac): return _no("We are on the ground")
	if ac.phase == P.FINAL and ac.pos.y < 200.0: return _no("We are on short final")
	if c.get("orbit", false) and (ac.on_fire or ac.fuel_min < 9.0): return _no("We can't hold, we have to land now")      # boss/on_air.gd: circles are only for planes that can wait
	var h := fposmod(float(c.get("hdg", ac.heading)), 360.0)
	if st.loc or st.lat == Nav.Lat.VISUAL: _break_off(ac, st)
	ac.asg_heading = h; ac.asg_turn = str(c.get("turn", "")); st.turn_dir = ac.asg_turn; ac.direct_fix = ""; st.legs = []
	st.never_vectored = false; st.said.erase("resume")
	if st.lat != Nav.Lat.SID or ac.pos.y > 130.0: st.lat = Nav.Lat.HEADING
	_app_heard(ac, st); clear_request(ac, [&"VECTOR"])
	return _ok()

func _app_heard(ac: Aircraft, _st: Nav.AcState) -> void:
	clear_request(ac, [&"CHECKIN"])

func _altitude(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not _airborne(ac): return _no("We are on the ground")
	var ft := float(c.get("ft", ac.asg_alt))
	if ft > st.ceiling: return _no("We can't climb that high")
	if ft < 500.0: return _no("That is too low")
	if st.gs:
		if ac.pos.y < 200.0: return _no("We are on short final")
		_break_off(ac, st)
	ac.asg_alt = ft
	if ac.controller == &"APP": _app_heard(ac, st)
	return _ok()

func _speed(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not _airborne(ac): return _no("We are on the ground")
	var kt := float(c.get("kt", -1))
	if kt < 0.0: ac.asg_speed = -1.0; return _ok()
	if kt < st.vref + 4.0: return _no("Our minimum speed is %d" % (int(ceilf((st.vref + 5.0) / 5.0)) * 5))
	if kt > st.vmax_low + 5.0 and ac.alt() < 10000.0: return _no("%d is the best we can do" % int(st.vmax_low))
	if st.loc and -Airport.rwy_local(ac.approach_runway, ac.pos).x < 5.0 * Units.M_PER_NM: return _no("We are already on final approach speed")
	ac.asg_speed = kt
	return _ok()

func _direct(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not _airborne(ac): return _no("We are on the ground")
	var f := str(c.get("fix", ""))
	if not Airport.FIXES.has(f): return _no("We don't have that fix")
	if ac.phase == P.FINAL and ac.pos.y < 200.0: return _no("We are on short final")
	if st.loc or ac.approach_runway != "": _break_off(ac, st)
	ac.direct_fix = f; ac.asg_heading = -1.0; ac.asg_turn = ""; st.turn_dir = ""; st.legs = []; st.never_vectored = false
	if st.lat != Nav.Lat.SID or ac.pos.y > 130.0: st.lat = Nav.Lat.DIRECT
	else: st.sid_fix = f
	if ac.is_arrival and str(c.get("then", "")) == "arrival" and Airport.ARR_FIXES.has(f): st.said["resume"] = Airport.ARR_FIXES[f].via      # sim/flight.gd flies on from there
	else: st.said.erase("resume")
	_app_heard(ac, st); clear_request(ac, [&"VECTOR"])
	return _ok()

func _approach(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	if not _airborne(ac): return _no("We are on the ground")
	if not ac.is_arrival: return _no("We are departing")
	var rw := str(c.get("runway", "")); var kind := str(c.get("kind", "ILS"))
	if not Airport.RWY.has(rw): return _no("Which runway?")
	if st.loc and ac.approach_runway == rw: return _ok()
	if st.loc and ac.pos.y < 300.0: return _no("We are on short final")
	var g: Dictionary = sim.nav.final_geometry(ac, rw)
	if kind == "VIS":
		var k: Dictionary = sim.nav.approach_check(ac, rw, "VIS")
		if not k.ok: return _no("We don't have the field in sight" if g.d > 1.5 else "We are too close in")
	elif g.d < 1.5: return _no("We are too close in for that approach")
	if st.loc: st.loc = false; st.gs = false; ac.established = false; st.lat = Nav.Lat.HEADING; ac.asg_heading = ac.heading
	ac.approach_runway = rw; ac.approach_kind = kind; ac.assigned_runway = rw; ac.cleared_land = false; st.over_gs_t = 0.0; st.never_vectored = false; st.said.erase("resume")
	if kind == "VIS": st.lat = Nav.Lat.VISUAL; st.visual_ph = 0; ac.asg_heading = -1.0; ac.direct_fix = ""; st.legs = []; st.turn_dir = ""
	elif st.lat == Nav.Lat.HEADING and ac.asg_heading < 0.0: ac.asg_heading = st.hdg_after if st.hdg_after >= 0.0 else fposmod(roundf(ac.heading) - 1.0, 360.0) + 1.0
	_app_heard(ac, st); clear_request(ac, [&"VECTOR"])
	return _ok()

func _contact(ac: Aircraft, st: Nav.AcState, c: Dictionary) -> Dictionary:
	var pos := StringName(str(c.get("pos", "")))
	if not Airport.FREQ.has(pos) or pos == &"ATIS": return _no("Which frequency?")
	if str(c.get("freq", "")) != "" and str(c.freq) != str(Airport.FREQ[pos]): # they dial what they were told
		for p in Airport.FREQ:
			if str(Airport.FREQ[p]) == str(c.freq): pos = p
		if str(Airport.FREQ[pos]) != str(c.freq) or pos == &"ATIS": return _no("Nobody answers on that frequency, say it again?")
	if pos == ac.controller: return _ok()
	var bad := false
	if ac.on_ground: bad = pos == &"APP" or pos == &"CTR" or (pos == &"DEL" and ac.phase != P.PARKED)
	else: bad = pos == &"DEL" or pos == &"GND" or (pos == &"CTR" and ac.is_arrival)
	if bad: return _no("Confirm that frequency?")
	if pos == &"TWR" and ac.phase in [P.PARKED, P.PUSHBACK]: return _no("We are still at the gate" if ac.phase == P.PARKED else "We are still on the pushback")
	if pos == &"GND" and ac.phase == P.PARKED and not ac.has_clearance: return _no("We still need our clearance")
	_set_controller(ac, st, pos)
	if pos == &"CTR":
		ac.asg_alt = maxf(ac.asg_alt, float(ac.cruise_fl) * 100.0); ac.asg_speed = -1.0
		if ac.direct_fix == "" and st.lat != Nav.Lat.SID:
			ac.direct_fix = st.sid_fix if st.sid_fix != "" else ac.fix
			if Airport.FIXES.has(ac.direct_fix) and Units.dist_nm(ac.pos, Airport.fix_pos(ac.direct_fix)) > 4.0: st.lat = Nav.Lat.DIRECT; ac.asg_heading = -1.0
	return _ok()

## Light gun signals, for an aircraft that cannot hear us.
func _light(ac: Aircraft, st: Nav.AcState, sig: String) -> Dictionary:
	match sig:
		"steady_green":
			if not ac.on_ground:
				if ac.approach_runway == "": return _no("Not on approach")
				return _land(ac, st, {"runway": ac.approach_runway})
			if ac.phase in [P.HOLD_SHORT, P.LINED_UP]: return _enter(ac, st, {"t": "TAKEOFF", "runway": ac.assigned_runway})
			if _has_kind(st, "cross"): return _cross(ac, st, {})
		"flashing_green":
			if ac.on_ground: st.hold_cmd = false; ac.holding = st.at_stop; return _cross(ac, st, {}) if _has_kind(st, "cross") and st.at_stop else _ok()
			return _ok() # return for landing
		"steady_red":
			if ac.on_ground: st.hold_cmd = true; return _ok()
			if ac.phase == P.FINAL: sim.flight.go_around(ac, st, "red light from the tower"); return _ok()
		"flashing_red":
			if ac.on_ground: st.hold_cmd = false; return _ok()
			if ac.phase == P.FINAL: sim.flight.go_around(ac, st, "red light from the tower"); return _ok()
		"flashing_white": return _ok()
	return _ok()

# ================================================================== what can be said
func _d(t: String, label: String, group: String, cmd := {}, params := [], enabled := true, reason := "", primary := false) -> Dictionary:
	var c := cmd.duplicate(); c["t"] = t
	return {"t": t, "label": label, "group": group, "enabled": enabled, "reason": reason if not enabled else "", "warning": reason if enabled else "", "primary": primary and enabled, "cmd": c, "params": params}

func _opt(v: Variant, label: String, note := "") -> Dictionary:
	return {"value": v, "label": label, "note": note}

func available(ac: Aircraft, pos: StringName) -> Array:
	var st: Nav.AcState = sim.state_of(ac)
	if st == null or ac.phase == P.CRASHED: return []
	var out := []
	match pos:
		&"DEL": _av_del(ac, st, out)
		&"GND": _av_gnd(ac, st, out)
		&"TWR": _av_twr(ac, st, out)
		&"APP": _av_app(ac, st, out)
	if out.is_empty() and ac.controller != pos: return out
	var waiting := ac.request != &""
	out.append(_d("ROGER", "Roger", "Information"))
	out.append(_d("STANDBY", "Stand by", "Information", {}, [], waiting, "No request is waiting"))
	out.append(_d("SAY_AGAIN", "Say again", "Information"))
	var story: Dictionary = sim.events.stories._story_of(ac) if sim.events != null else {}
	if not ac.phase in [P.PARKED, P.ARRIVED]:
		var next: String = ["nature", "souls", "plan", "help"].filter(func(k): return not story.get("known", {}).has(k)).front() if story.get("known", {}).size() < 4 else "souls"
		out.append(_d("ASK", "Ask the crew", "Information", {"what": next}, [{"key": "what", "label": "Question", "kind": "choice", "value": next, "options": [_opt("nature", "What is wrong?"), _opt("souls", "How many on board, how much fuel?"), _opt("plan", "What do you want to do?"), _opt("help", "What help do you need?")]}]))
	if ac.tags.has("excursion"): for d: Dictionary in out: if d.t in DRIVES: d.enabled = false; d.primary = false; d.reason = "It cannot move, it waits for the tug"
	if story.get("kind", "") == "gear" and sim.events.stories.can_see_gear(ac):
		out.append(_d("TELL_GEAR", "What the wheels look like", "Information", {"gear": "unseen"}, [{"key": "gear", "label": "Nose gear", "kind": "choice", "value": "unseen", "options": [_opt("down", "Looks down"), _opt("up", "Not down"), _opt("unseen", "I cannot see it")]}]))
	return out

func _av_del(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	if ac.phase != P.PARKED or ac.is_arrival: return
	var ok: Dictionary = ac.tags.get("plan", {"sid": Airport.DEP_FIXES.get(ac.fix, {}).get("sid", ac.sid), "alt": 5000, "cruise": ac.cruise_fl, "squawk": ac.squawk})
	var c := {"sid": ac.sid if ac.sid != "" else ok.sid, "alt": 5000, "cruise": ac.cruise_fl, "squawk": ac.squawk}
	if not Game.is_player(&"DEL"): c = {"sid": ok.sid, "alt": int(ok.alt), "cruise": int(ok.cruise), "squawk": str(ok.squawk)}
	var sq := [_opt(ac.squawk, ac.squawk, "On the strip")]
	if str(ok.squawk) != ac.squawk: sq.append(_opt(str(ok.squawk), str(ok.squawk), "New code"))
	var fl := []
	for k in range(-4, 5):
		var v: int = ac.cruise_fl + k * 10
		if v >= 30 and v <= 430: fl.append(_opt(v, "FL%03d" % v if v >= 180 else "%d,000" % (v / 10), "Filed" if k == 0 else ("Odd" if (v / 10) % 2 == 1 else "Even")))
	out.append(_d("CLEARANCE", "Correct the clearance" if ac.has_clearance else "IFR clearance", "Clearance", c, [
		{"key": "sid", "label": "Departure", "kind": "choice", "value": c.sid, "options": Airport.DEP_FIXES.keys().map(func(k): return _opt(Airport.DEP_FIXES[k].sid, Airport.DEP_FIXES[k].sid, "%s, %s" % [k, DIR_WORD[k]]))},
		{"key": "alt", "label": "Initial altitude", "kind": "altitude", "value": c.alt, "options": [3000, 4000, 5000, 6000, 7000].map(func(a): return _opt(a, "%d,000" % (a / 1000), "Standard" if a == 5000 else ""))},
		{"key": "cruise", "label": "Cruise level", "kind": "choice", "value": c.cruise, "options": fl},
		{"key": "squawk", "label": "Squawk", "kind": "choice", "value": c.squawk, "options": sq}], true, "", not ac.has_clearance))
	out.append(_d("CONTACT", "Contact Ground", "Handoff", {"pos": &"GND"}, [], ac.has_clearance, "No clearance yet", ac.has_clearance))

# ------------------------------------------------------------------ routes
## Traffic that will come the other way along a route. Somebody already on such a stretch counts more: there is no way past it.
func _opposition(ac: Aircraft, r: Array) -> float:
	var n := 0.0; var mine := {}
	for i in r.size() - 1: mine[r[i + 1] + ">" + r[i]] = true
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground or o.phase in [P.PARKED, P.ARRIVED, P.HOLD_SHORT]: continue
		var os: Nav.AcState = sim.state_of(o)
		if os == null: continue
		var l: Array = os.chain if not os.chain.is_empty() else os.ids
		var from := 0 if not os.chain.is_empty() else maxi(os.next_k, 1)
		for i in range(maxi(from, 1), l.size()):
			if mine.has(l[i - 1] + ">" + l[i]): n += 4.0 if i <= from + 1 else 1.0; break
	return n

## Two or three sensible ways to a node, best first: [{value: [node ids], via: [names], label, note, len}]
func route_options(ac: Aircraft, _st: Nav.AcState, goal: String, s: Dictionary) -> Array:
	if s.node == goal: return [{"value": [goal], "via": [], "label": "Straight ahead", "note": "", "len": 0.0, "cost": 0.0}]
	var key := "%s|%s|%d" % [s.node, goal, roundi(s.heading)]
	if not _route_cache.has(key):
		if _route_cache.size() > 900: _route_cache.clear()
		var found := {}; var list := []
		var x0: float = Airport.nodes[s.node].p.x; var x1: float = Airport.nodes[goal].p.x
		var tries := [[]]
		var near := TWY_ORDER.duplicate()
		var stand_goal: bool = goal.begins_with("S") and Airport.nodes[goal].kind == "stand"
		var focus := x1 if stand_goal else x0
		near.sort_custom(func(a, b): return absf(Airport.CONNECTORS[a] - focus) < absf(Airport.CONNECTORS[b] - focus))
		for c in near.slice(0, 4):
			tries.append([c, "A"])
			if tries.size() < 5: tries.append([c, "B"])
		if absf(x1 - x0) > 600.0: tries.append(["A", "T" if x1 > x0 else "R"])
		if stand_goal: # the connectors on either side of where it is now
			near.sort_custom(func(a, b): return absf(Airport.CONNECTORS[a] - x0) < absf(Airport.CONNECTORS[b] - x0))
			for c in near.slice(0, 2): tries.append([c]); tries.append([c, "B"])
		for v in tries:
			var r: Array = Airport.route(s.node, goal, {"heading": s.heading, "via": v})
			if r.is_empty(): continue
			var names: Array = Airport.route_names(r); var nk := ",".join(names)
			if found.has(nk) or _wasteful(r): continue
			found[nk] = true
			var l := Airport.route_length(r); var kl := 0.0; var turns := 0.0
			for i in r.size() - 1:
				if Airport.edges[r[i] + ">" + r[i + 1]].name == "K": kl += Airport.edges[r[i] + ">" + r[i + 1]].len
				if i > 0: turns += absf(Units.turn(Units.bearing(Airport.nodes[r[i - 1]].p, Airport.nodes[r[i]].p), Units.bearing(Airport.nodes[r[i]].p, Airport.nodes[r[i + 1]].p)))
			var x: Array = Airport.route_crossings(r)
			list.append({"value": r, "via": names, "label": ", ".join(names) if not names.is_empty() else "Direct", "note": "%.1f km" % (l / 1000.0) + ("" if x.is_empty() else ", crosses " + ", ".join(x)), "len": l, "cost": l + kl * 0.4 + turns * 0.8 + x.size() * 500.0})
		list.sort_custom(func(a, b): return a.cost < b.cost)
		_route_cache[key] = list.slice(0, 6)
	var opts: Array = _route_cache[key].duplicate()
	if opts.size() > 1:
		var sc := {}
		for o in opts: sc[o.label] = o.cost + _opposition(ac, o.value) * 450.0
		opts.sort_custom(func(a, b): return sc[a.label] < sc[b.label])
	return opts.slice(0, 3)

## Does this route lead a stuck aircraft around its obstacle? It must leave the present one at the very next node.
func _new_way(ac: Aircraft, st: Nav.AcState, r: Array) -> bool:
	if int(st.said.get("stuck_n", 0)) > 1 or r.size() < 2 or _opposition(ac, r) > 0.0: return false
	var i := st.ids.find(r[0])
	return i < 0 or i + 1 >= st.ids.size() or st.ids[i + 1] != r[1]

func _wasteful(r: Array) -> bool:
	var seen := {}
	for n in r:
		if seen.has(n): return true
		seen[n] = true
	return false

func _route_param(ac: Aircraft, st: Nav.AcState, goal: String) -> Array: # [param, best option or {}]
	var s: Dictionary = sim.ground.start_of(ac, st)
	if ac.phase == P.PARKED and s.heading < 0.0: s = {"node": s.node, "heading": 90.0 if _best_face(ac) == "E" else 270.0}
	var o := route_options(ac, st, goal, s)
	if o.is_empty(): return [{"key": "route", "label": "Route", "kind": "route", "options": [], "value": []}, {}]
	return [{"key": "route", "label": "Route", "kind": "route", "options": o, "value": o[0].value}, o[0]]

func _handoff_reason(ac: Aircraft) -> bool:
	return ac.request == &"HANDOFF"

func _av_gnd(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	if not ac.on_ground: return
	var dep := not ac.is_arrival
	if ac.phase in [P.PARKED, P.PUSHBACK] and not Airport.stands.has(ac.stand): return
	if ac.phase == P.PARKED and dep:
		var rw := _dep_runway(ac); var en: Dictionary = Airport.entries(rw)[0]
		var faces: Array = Airport.push_faces(ac.stand, en.node)
		if faces.is_empty(): faces = ["E", "W"]
		var b: Aircraft = null
		var o := faces.map(func(f): return _opt(f, "Face east" if f == "E" else "Face west", "Towards " + en.name if f == faces[0] else ""))
		if o.size() == 1: o.append(_opt("W" if faces[0] == "E" else "E", "Face west" if faces[0] == "E" else "Face east", "No way out to %s" % en.name))
		out.append(_d("PUSHBACK", "Push back", "Movement", {"face": faces[0]}, [{"key": "face", "label": "Nose will face", "kind": "choice", "value": faces[0], "options": o}], ac.has_clearance, "No clearance yet", ac.request == &"PUSH" and b == null))
	elif dep or ac.tags.has("rejected"):
		var rw := _dep_runway(ac)
		if ac.phase in [P.PUSHBACK, P.TAXI_OUT, P.HOLD_SHORT, P.VACATING]:
			var en: Dictionary = Airport.entries(rw)[0]
			if st.goal.begins_with("H_") and ac.phase == P.TAXI_OUT and Airport.RWY[rw].pair == Airport.nodes[st.goal].pair:
				for e in Airport.entries(rw):
					if e.node == st.goal: en = e
			var rp := _route_param(ac, st, en.node)
			var c := {"runway": rw, "entry": en.name, "route": rp[0].value, "via": rp[1].get("via", [])}
			var can: bool = not rp[1].is_empty() or not over_closed(ac, st, en.node).is_empty()
			var way_out: bool = ac.request == &"STUCK" and can and _new_way(ac, st, rp[0].value)
			var deps: Array = sim.rwy_config.dep.duplicate()
			for r in Airport.RWY:
				if not deps.has(r) and Airport.RWY[r].hdg == Airport.RWY[rw].hdg: deps.append(r)
			out.append(_d("TAXI", "Taxi", "Movement", c, [
				{"key": "runway", "label": "Runway", "kind": "runway", "value": rw, "options": deps.map(func(r): return _opt(r, r, "In use" if sim.rwy_config.dep.has(r) else ""))},
				{"key": "entry", "label": "Holding point", "kind": "choice", "value": en.name, "options": Airport.entries(rw).map(func(e): return _opt(e.name, e.name, "%d m available" % roundi(e.remaining)))},
				rp[0]], can, "Too close to the runway to turn round", ac.request == &"TAXI" or way_out))
	else:
		if ac.phase in [P.VACATING, P.TAXI_IN]:
			var stand := ac.stand; var note := ""
			if stand == "" or stand_user(stand, ac) != null:
				note = "Stand %s is occupied" % stand if stand != "" else ""
				stand = _free_stand(ac, st)
			var rp := _route_param(ac, st, "S" + stand) if stand != "" else [{"key": "route", "label": "Route", "kind": "route", "options": [], "value": []}, {}]
			var so := []
			for id in Airport.stands:
				var s: Dictionary = Airport.stands[id]
				if s.size < st.size or (s.kind == "ga") != (st.size == 1) or (s.kind == "cargo") != (Airport.stands.has(ac.stand) and Airport.stands[ac.stand].kind == "cargo"): continue
				var u := stand_user(id, ac)
				if u == null and not _stand_promised(id, ac): so.append(_opt(id, "Stand " + id, "Planned" if id == ac.stand else String(s.kind).capitalize()))
			var need: bool = not ac.tags.get("gate_cleared", false) or ac.request == &"STUCK" and not rp[1].is_empty() and _new_way(ac, st, rp[0].value)
			out.append(_d("TAXI_GATE", "Taxi to stand", "Movement", {"stand": stand, "route": rp[0].value, "via": rp[1].get("via", [])}, [{"key": "stand", "label": "Stand", "kind": "choice", "value": stand, "options": so}, rp[0]],
				stand != "" and not rp[1].is_empty(), note if stand == "" else "No way round from here", need and ac.controller == &"GND" and ac.checked_in))
	if ac.phase in [P.PARKED, P.ARRIVED]: return
	_av_ground_common(ac, st, out)
	var to_twr := _needs_tower(ac, st)
	out.append(_d("CONTACT", "Contact Tower", "Handoff", {"pos": &"TWR"}, [], ac.phase != P.PUSHBACK, "Still on the pushback", to_twr))
	if ac.request == &"STUCK":
		var other: Aircraft = sim.by_id(st.block_by); var os: Nav.AcState = sim.state_of(other) if other != null else null
		var plan: Dictionary = sim.ground.tow_plan(ac, st); var why := ""
		if st.pull_to >= 0.0: why = "The tug is on it"
		elif os != null and os.pull_to >= 0.0: why = "The tug is moving %s" % other.callsign
		elif plan.is_empty(): why = "No room to pull it back"
		var easier: bool = why == "" and (os == null or other.request != &"STUCK" or float(plan.cost) <= float(sim.ground.tow_plan(other, os).get("cost", INF)))
		out.push_back(_d("PUSHBACK", "Pull back with a tug", "Movement", {"face": ""}, [], why == "", why, easier and not out.any(func(d): return d.primary)))

func _stand_promised(id: String, except: Aircraft) -> bool:
	for o: Aircraft in sim.aircraft:
		if o != except and o.is_arrival and o.stand == id: return true
	return false

func _free_stand(ac: Aircraft, _st: Nav.AcState) -> String:
	var taken := []
	for o: Aircraft in sim.aircraft:
		if o != ac and o.stand != "" and (o.is_arrival or o.phase in [P.PARKED, P.PUSHBACK, P.ARRIVED]): taken.append(o.stand)
	var cargo: bool = Airport.stands.has(ac.stand) and Airport.stands[ac.stand].kind == "cargo"; var s := Airport.find_stand(ac.type, taken + LongStay.stands(), cargo)
	return s if s != "" else Airport.find_stand(ac.type, taken, cargo)       # a plane that stays for days makes room

## A departure close to its runway, or anybody who has to cross one, belongs to Tower.
func _needs_tower(ac: Aircraft, st: Nav.AcState) -> bool:
	if ac.controller != &"GND" or ac.phase == P.PUSHBACK: return false
	if ac.request == &"HANDOFF": return true
	var nx: Dictionary = sim.ground.next_stop(st)
	return not nx.is_empty() and nx.kind in ["cross", "entry"] and nx.s - st.s < 320.0

func _av_ground_common(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	var near := []
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground or o.phase in [P.PARKED, P.ARRIVED, P.TAKEOFF_ROLL, P.LANDING_ROLL]: continue
		var d := Units.dist_h(o.pos, ac.pos)
		if d < 900.0: near.append([d, o])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var opts := near.slice(0, 6).map(func(x): return _opt(x[1].callsign, x[1].callsign, "%s, %d m %s" % [x[1].perf().name, int(snappedf(x[0], 10.0)), _oclock(ac, x[1].pos)]))
	out.append(_d("GIVE_WAY", "Give way", "Traffic", {"to": opts[0].value if not opts.is_empty() else ""}, [{"key": "to", "label": "Give way to", "kind": "choice", "value": opts[0].value if not opts.is_empty() else "", "options": opts}], not opts.is_empty(), "Nobody is near"))
	out.append(_d("HOLD_POSITION", "Hold position", "Movement", {}, [], not st.hold_cmd, "Already holding"))
	out.append(_d("CONTINUE_TAXI", "Continue taxi", "Movement", {}, [], st.hold_cmd or ac.give_way_to != "", "Not holding"))

func _oclock(ac: Aircraft, p: Vector3) -> String:
	var h := int(round(fposmod(Units.bearing(ac.pos, p) - ac.heading, 360.0) / 30.0)) % 12
	return "%d o'clock" % (12 if h == 0 else h)

func _av_twr(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	var sep = sim.separation
	if ac.on_ground:
		if ac.phase in [P.PARKED, P.ARRIVED]: return
		var nx: Dictionary = sim.ground.next_stop(st)
		var cross := {}
		for x in st.stops:
			if x.kind == "cross" and not x.done: cross = x; break
		if not cross.is_empty():
			var adv: Dictionary = sep.crossing_advice(ac, cross.pair)
			var close: bool = cross.s - st.s < 130.0 and nx == cross
			out.append(_d("CROSS", "Cross runway " + cross.pair, "Runway", {"runway": cross.pair}, [], true, adv.reason, close and adv.ok))
		if ac.phase in [P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP, P.TAKEOFF_ROLL] and not ac.is_arrival:
			var rw := ac.assigned_runway
			var here := cross.is_empty() and ac.phase != P.TAKEOFF_ROLL
			var why := "Has to cross a runway first" if not cross.is_empty() else "Already rolling"
			var adv: Dictionary = sep.takeoff_advice(ac, rw)
			var first: bool = sep.first_at_entry(ac, st)
			var ready: bool = here and first and (ac.phase in [P.HOLD_SHORT, P.LINED_UP] or (not nx.is_empty() and nx.kind == "entry" and nx.s - st.s < 130.0)) and ac.checked_in
			var rh := int(Airport.RWY[rw].hdg) if Airport.RWY.has(rw) else 270
			var ho := [_opt(-1, "Follow the SID", ac.sid), _opt(rh, "Runway heading", "%03d" % rh)]
			for d in [-30, -15, 15, 30]: ho.append(_opt(posmod(rh + d, 360), "%03d" % posmod(rh + d, 360), "%d left" % -d if d < 0 else "%d right" % d))
			out.append(_d("TAKEOFF", "Cleared for takeoff", "Runway", {"runway": rw, "heading": -1}, [{"key": "heading", "label": "After departure", "kind": "choice", "value": -1, "options": ho}], here and not ac.cleared_takeoff, why if not here else "Already cleared", ready and adv.ok))
			if adv.reason != "" and here: out[-1].warning = adv.reason
			var la: Dictionary = sep.lineup_advice(ac, rw)
			out.append(_d("LUAW", "Line up and wait", "Runway", {"runway": rw}, [], here and ac.phase != P.LINED_UP and not ac.luaw, why if not here else "Already lining up", ready and not adv.ok and la.ok and ac.phase != P.LINED_UP and not ac.luaw))
			if la.reason != "" and here: out[-1].warning = la.reason
			out.append(_d("CANCEL_TAKEOFF", "Cancel takeoff", "Safety", {}, [], ac.cleared_takeoff or ac.phase == P.TAKEOFF_ROLL, "No takeoff clearance to cancel"))
		if ac.phase == P.LANDING_ROLL: _exit_cmd(ac, st, out)
		if ac.phase != P.TAKEOFF_ROLL and ac.phase != P.LANDING_ROLL: _av_ground_common(ac, st, out)
		var done: bool = (ac.is_arrival or ac.tags.has("rejected")) and cross.is_empty() and st.on_rwy == "" or (st.cross_ok.size() > 0 and ac.is_arrival and st.on_rwy != "" and ac.phase != P.LANDING_ROLL)
		out.append(_d("CONTACT", "Contact Ground", "Handoff", {"pos": &"GND"}, [], ac.phase != P.LANDING_ROLL, "Still on the landing roll", (done or lost_runway(ac)) and ac.phase != P.LANDING_ROLL and ac.controller == &"TWR" and st.on_rwy == ""))
	else:
		if ac.is_arrival:
			var rw := ac.approach_runway if ac.approach_runway != "" else (ac.assigned_runway if ac.assigned_runway != "" else Startup.landing())
			var adv: Dictionary = sep.landing_advice(ac, rw)
			var on := ac.approach_runway != ""
			var opts := [_opt(rw, rw, "On the approach")]
			for r in Airport.RWY:
				if r != rw and Airport.RWY[r].hdg == Airport.RWY[rw].hdg: opts.append(_opt(r, r, "Side-step"))
			out.append(_d("LAND", "Cleared to land", "Runway", {"runway": rw}, [{"key": "runway", "label": "Runway", "kind": "runway", "value": rw, "options": opts}], on and not ac.cleared_land, "Not on an approach" if not on else "Already cleared", on and adv.ok and ac.checked_in))
			if adv.reason != "" and out[-1].enabled: out[-1].warning = adv.reason
			out.append(_d("CONTINUE", "Continue approach", "Runway", {}, [], on and not ac.cleared_land, "Already cleared to land" if on else "Not on an approach", on and not adv.ok and ac.request == &"LANDING"))
			if on: _exit_cmd(ac, st, out)
			out.append(_d("GO_AROUND", "Go around", "Safety", {}, [], on, "Not on an approach"))
			out.append(_d("CONTACT", "Contact Approach", "Handoff", {"pos": &"APP"}, [], true, "", ac.phase in [P.GO_AROUND, P.ARRIVAL]))
		else:
			out.append(_d("CONTACT", "Contact Approach", "Handoff", {"pos": &"APP"}, [], true, "", ac.alt() > 900.0))
	if ac.emergency == "radio" or not ac.checked_in and sim.time - st.last_call > 60.0 or Radio.out_of_order(&"TWR") != "":      # with a dead radio in the tower the light is what is left
		out.append(_d("LIGHT", "Light signal", "Safety", {"signal": "steady_green"}, [{"key": "signal", "label": "Signal", "kind": "choice", "value": "steady_green", "options": LIGHT_SIGNALS.map(func(x): return _opt(x[0], x[1], _light_note(ac, x[0])))}], true, "", ac.emergency == "radio" and ac.phase == P.FINAL and not ac.cleared_land))
	out.append(_d("WIND", "Wind check", "Information"))
	_traffic_cmd(ac, out)

func _light_note(ac: Aircraft, s: String) -> String:
	if ac.on_ground: return {"steady_green": "Cleared for takeoff", "flashing_green": "Cleared to taxi", "steady_red": "Stop", "flashing_red": "Clear the runway", "flashing_white": "Return to the stand"}[s]
	return {"steady_green": "Cleared to land", "flashing_green": "Return for landing", "steady_red": "Give way, keep circling", "flashing_red": "Airport unsafe, do not land", "flashing_white": "No meaning in flight"}[s]

func _exit_cmd(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	var l: Array = Airport.exits(ac.approach_runway)
	if l.is_empty(): return
	var can := l.filter(func(e): return _can_make(ac, st, e, true)); var fast := can.filter(func(e): return e.hs)
	var v: String = fast[0].name if not fast.is_empty() else (can[0].name if not can.is_empty() else l[-1].name)
	out.append(_d("EXIT", "Plan runway exit", "Runway", {"name": v}, [{"key": "name", "label": "Vacate at", "kind": "choice", "value": v, "options": l.map(func(e): return _opt(e.name, e.name, "%d m%s" % [roundi(e.dist), ", too close for it" if not _can_make(ac, st, e) else (", high speed" if e.hs else "")]))}]))

func _traffic_cmd(ac: Aircraft, out: Array) -> void:
	var near := []
	for o: Aircraft in sim.aircraft:
		if o == ac or o.phase in [P.PARKED, P.ARRIVED] or (o.on_ground and not o.phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL, P.LINED_UP]): continue
		var d := Units.dist_nm(o.pos, ac.pos)
		if d < 14.0: near.append([d, o])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var opts := near.slice(0, 5).map(func(x): return _opt(x[1].id, x[1].callsign, "%s, %.1f nm, %s" % [x[1].perf().name, x[0], _oclock(ac, x[1].pos)]))
	out.append(_d("TRAFFIC", "Traffic information", "Information", {"id": opts[0].value if not opts.is_empty() else 0}, [{"key": "id", "label": "Traffic", "kind": "choice", "value": opts[0].value if not opts.is_empty() else 0, "options": opts}], not opts.is_empty(), "No traffic near"))

func _av_app(ac: Aircraft, st: Nav.AcState, out: Array) -> void:
	if ac.on_ground: return
	var mva: float = sim.nav.min_altitude(ac.pos)
	var checkin := ac.request == &"CHECKIN"
	out.append(_d("RADAR_CONTACT", "Radar contact", "Information", {}, [], checkin or not ac.checked_in, "Already identified", checkin))
	var low := st.loc and ac.pos.y < 200.0
	var arr := ac.is_arrival
	var adv := {}; var rw := ""; var chk := {}; var prim := ""
	if arr:
		rw = ac.approach_runway if ac.approach_runway != "" else (ac.assigned_runway if sim.rwy_config.arr.has(ac.assigned_runway) else (str(sim.rwy_config.arr[0]) if not sim.rwy_config.arr.is_empty() else "27R"))
		adv = sim.nav.advise(ac, rw); chk = sim.nav.approach_check(ac, rw, "ILS")
		if not checkin and not st.loc:
			if ac.approach_runway == "" and adv.approach and chk.ok: prim = "APPROACH"
			elif ac.approach_runway == "" and (ac.asg_heading < 0.0 or absf(Units.turn(ac.asg_heading, adv.hdg)) > 12.0): prim = "HEADING"
			elif ac.approach_runway == "" and ac.asg_alt > adv.alt + 400.0: prim = "ALTITUDE"
	else:
		if not checkin:
			if ac.asg_alt < 10000.0 and st.ceiling > 12000.0: prim = "ALTITUDE"
			elif st.lat == Nav.Lat.HEADING: prim = "DIRECT"
	var hv := int(roundf((adv.hdg if arr else ac.heading) / 5.0) * 5.0) % 360
	if hv == 0: hv = 360
	var ho := []
	for h in range(10, 361, 10): ho.append(_opt(h, "%03d" % h))
	out.append(_d("HEADING", "Heading", "Vectors", {"hdg": hv, "turn": ""}, [{"key": "hdg", "label": "Heading", "kind": "heading", "value": hv, "options": ho},
		{"key": "turn", "label": "Turn", "kind": "choice", "value": "", "options": [_opt("", "Shortest"), _opt("L", "Left"), _opt("R", "Right")]}], not low, "On short final", prim == "HEADING"))
	var av := int(adv.alt) if arr else 10000
	if st.light and not arr: av = mini(av, int(ac.cruise_fl) * 100)
	var ao := []
	for a in ([1500] + range(2000, 11001, 1000)): ao.append(_opt(a, "%d,%03d" % [a / 1000, a % 1000], "Below the minimum here (%d)" % int(mva) if a < mva else ""))
	out.append(_d("ALTITUDE", "Altitude", "Vectors", {"ft": av}, [{"key": "ft", "label": "Altitude", "kind": "altitude", "value": av, "options": ao}], not low, "On short final", prim == "ALTITUDE"))
	var sv := int(adv.kt) if arr else -1
	var so := [_opt(-1, "Normal speed")]
	for k in range(int(ceilf((st.vref + 5.0) / 10.0)) * 10, int(st.vmax_low) + 1, 10): so.append(_opt(k, "%d kt" % k))
	out.append(_d("SPEED", "Speed", "Vectors", {"kt": sv}, [{"key": "kt", "label": "Speed", "kind": "speed", "value": sv, "options": so}], not low, "On short final"))
	var fv: String = Airport.ARR_FIXES.get(ac.fix, {}).get("via", "BRYNE") if arr else (st.sid_fix if st.sid_fix != "" else (ac.fix if Airport.FIXES.has(ac.fix) else "SALTY"))
	out.append(_d("DIRECT", "Direct to a fix", "Vectors", {"fix": fv}, [{"key": "fix", "label": "Proceed direct", "kind": "choice", "value": fv, "options": Airport.FIXES.keys().map(func(k): return _opt(k, k, "%d nm" % roundi(Units.dist_nm(ac.pos, Airport.fix_pos(k)))))}], not low, "On short final", prim == "DIRECT"))
	if arr:
		var ro: Array = sim.rwy_config.arr.duplicate()
		for r in Airport.RWY:
			if not ro.has(r): ro.append(r)
		var vis: Dictionary = sim.nav.approach_check(ac, rw, "VIS")
		out.append(_d("APPROACH", "Cleared approach", "Approach", {"runway": rw, "kind": "ILS"}, [
			{"key": "runway", "label": "Runway", "kind": "runway", "value": rw, "options": ro.map(func(r): return _opt(r, r, "In use" if sim.rwy_config.arr.has(r) else ""))},
			{"key": "kind", "label": "Type", "kind": "choice", "value": "ILS", "options": [_opt("ILS", "ILS", chk.reason), _opt("VIS", "Visual", vis.reason)]}], ac.approach_runway == "" or not st.loc, "Established", prim == "APPROACH"))
		if out[-1].enabled and not chk.ok: out[-1].warning = chk.reason
		out.append(_d("CANCEL_APPROACH", "Cancel approach", "Approach", {}, [], ac.approach_runway != "", "Not cleared for one"))
		out.append(_d("CONTACT", "Contact Tower", "Handoff", {"pos": &"TWR"}, [], ac.approach_runway != "" or ac.vfr, "Not on an approach yet", st.loc and ac.controller == &"APP"))
	else:
		var r := Units.dist_nm(ac.pos, Vector3.ZERO)
		var ready: bool = not checkin and ac.checked_in and (ac.alt() > 8500.0 or r > 20.0 or (st.light and ac.alt() > 2500.0)) and prim != "ALTITUDE"
		out.append(_d("CONTACT", "Contact Center", "Handoff", {"pos": &"CTR"}, [], true, "", ready))
	_traffic_cmd(ac, out)
