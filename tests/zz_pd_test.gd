extends RefCounted
## Temporary probe: scripted cases, each prints what happened.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
func start(over := {}, who := "AI") -> void:
	var s := {}; for p in [&"DEL", &"GND", &"TWR", &"APP"]: s[p] = who
	var c := {"seed": 3, "hour": 10.0, "weather": "clear", "traffic": 0.0, "minutes": 6000.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": s, "empty": true}
	c.merge(over, true); Game.start_shift(c); Sim.set_process(false); Sim._radio_steps = true; Radio.stop_all()
	if Sim.events: Sim.events.enabled = false
	for a in Sim.aircraft.duplicate(): if over.get("clean", true): Sim.remove_aircraft(a)
func go(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1)
func until(c: Callable, m := 600.0) -> float:
	var t := Sim.time
	while Sim.time - t < m:
		if c.call(): return Sim.time - t
		Sim.step(0.1)
	return -1.0
func d(a: Aircraft) -> String:
	var q = Sim.state_of(a)
	return "%s %s %s (%.0f,%.0f) %dft hdg%d>%d alt>%d gs%d req %s ci %s app %s est %s hold %s at_stop %s lim %s emer %s gear %.2f land %s to %s" % [a.callsign, a.phase_name(), a.controller, a.pos.x, a.pos.z, a.alt(), a.heading, a.asg_heading, a.asg_alt, a.gs, a.request, a.checked_in, a.approach_runway, a.established, q.hold_cmd if q else "-", q.at_stop if q else "-", q.limit_kind if q else "-", a.emergency, a.gear, a.cleared_land, a.cleared_takeoff]
func fin(cs: String, nm: float, o := {}, rw := "27R", type := "A320") -> Aircraft:
	var f := Airport.final_point(rw, nm); var x := {"phase": P.FINAL, "approach_runway": rw, "pos": Vector3(f.x, Airport.glide_y(nm * 1852.0), f.z), "controller": &"TWR", "checked_in": true, "asg_alt": 3000.0, "airline": "MBA"}
	x.merge(o, true); return Kit.arrival(cs, type, "KELPP", "3", x)
func hs(cs: String, o := {}, rw := "27L", type := "A320") -> Aircraft:
	var x := {"phase": P.HOLD_SHORT, "assigned_runway": rw, "controller": &"TWR", "has_clearance": true, "checked_in": true, "airline": "MBA"}; x.merge(o, true)
	return Kit.departure(cs, type, "", "SALTY", x)
func ex(a: Aircraft, c: Dictionary) -> String: var r: Dictionary = Sim.execute(a, c); return "ok" if r.ok else "NO(%s)" % r.reason
func say(t: String) -> void: print("  ", t)
func staff(p: StringName, w: String) -> void: Game.set_staffing(p, w)

func run() -> Array:
	for f in [_breakoff, _reject, _hold, _diverge, _radio_ga, _gear, _gndroll, _unhanded, _tbreak, _wrong]:
		var r0 := Time.get_ticks_msec(); say("---- " + f.get_method()); f.call(); say("(%.1f s real)" % ((Time.get_ticks_msec() - r0) / 1000.0))
	say("==== planes_desks")
	var t = load("res://tests/planes_desks_test.gd").new()
	for f in [t._towed, t._hold_position, t._rejected, t._gate, t._break_off, t._leads_away, t._forgotten, t._closed, t._both_ends, t._low_overhead, t._radio_out, t._gear_off, t._take_over, t._trucks, t._on_top, t._sweep]:
		var r0 := Time.get_ticks_msec(); var n: int = t.out.size(); f.call(); say("%s: %.1f s real, %s" % [f.get_method(), (Time.get_ticks_msec() - r0) / 1000.0, t.out.slice(n) if t.out.size() > n else "ok"])
	return []

func _breakoff() -> void:
	start({}, "PLAYER"); var a := Kit.arrival("BRK1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(Airport.final_point("27R", 13.0).x, Units.y_from_alt(3000), Airport.final_point("27R", 13.0).z + 3500.0), "heading": 300.0, "track": 300.0, "asg_heading": 300.0, "asg_alt": 3000.0, "ias": 190.0})
	say(ex(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"})); say("established after %.0f: %s" % [until(func(): return a.established), d(a)]); go(40); say("on it: " + d(a))
	say(ex(a, {"t": "CANCEL_APPROACH"})); go(30); say("30 s after cancel: " + d(a))
	start({}, "PLAYER"); var b := fin("BRK2", 7.0, {"controller": &"APP", "asg_heading": 240.0}); go(5); say(ex(b, {"t": "ALTITUDE", "ft": 4000})); go(30); say("30 s after altitude: " + d(b))

func _reject() -> void:
	start({}, "AI"); staff(&"TWR", "PLAYER"); var a := hs("REJ1"); say(ex(a, {"t": "TAKEOFF", "runway": "27L"})); say("80 kt after %.0f" % until(func(): return a.ias > 80.0, 100)); say(ex(a, {"t": "CANCEL_TAKEOFF"})); until(func(): return a.gs < 1.0, 100); say(d(a)); staff(&"TWR", "AI")
	var no := {}; var f := func(_a, c, w): var k := "%s %s: %s" % [c.t, c.get("pos", ""), w]; no[k] = no.get(k, 0) + 1
	Bus.command_rejected.connect(f); say("flying after %.0f" % until(func(): return not a.on_ground, 900)); Bus.command_rejected.disconnect(f); say(d(a)); say(str(no))

func _hold() -> void:
	# the player stops somebody, then gives the desk back
	for w in ["PUSHBACK", "TAXI_OUT", "CLEARED", "VACATING", "TAXI_IN", "CROSS"]:
		start({}, "AI"); var a: Aircraft; var ps := &"GND"; var done: Callable
		match w:
			"PUSHBACK": a = Kit.departure("HLD1", "A320", "7", "SALTY", {"has_clearance": true, "controller": &"GND", "airline": "MBA"}); until(func(): return a.phase == P.PUSHBACK, 900); go(20); done = func(): return a.phase == P.HOLD_SHORT or not a.on_ground
			"TAXI_OUT": a = Kit.departure("HLD2", "A320", "7", "SALTY", {"has_clearance": true, "controller": &"GND", "airline": "MBA"}); until(func(): return a.phase == P.TAXI_OUT and a.gs > 8.0, 900); done = func(): return not a.on_ground
			"CLEARED": a = hs("HLD3"); ps = &"TWR"; until(func(): return a.phase == P.LINED_UP, 200); done = func(): return not a.on_ground
			"VACATING": a = fin("HLD4", 3.0); ps = &"TWR"; until(func(): return a.phase == P.VACATING, 400); go(4); done = func(): return a.phase == P.ARRIVED
			"TAXI_IN": a = fin("HLD5", 3.0); until(func(): return a.phase == P.TAXI_IN and a.controller == &"GND" and a.gs > 5.0, 900); done = func(): return a.phase == P.ARRIVED
			"CROSS": a = fin("HLD6", 3.0); ps = &"TWR"; until(func(): return a.request == &"CROSS", 400); done = func(): return a.phase == P.ARRIVED
		say("%s before: %s" % [w, d(a)]); staff(ps, "PLAYER"); say(ex(a, {"t": "HOLD_POSITION"})); go(30); staff(ps, "AI"); var t := until(done, 900); say("%s: %s after hand-back (%.0f s) %s" % [w, "goes on" if t >= 0.0 else "STUCK", t, d(a)])

func _diverge() -> void:
	start({}, "AI"); staff(&"APP", "PLAYER"); var a := Kit.arrival("DIV1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(12000, Units.y_from_alt(4000), -9000), "heading": 20.0, "track": 20.0, "asg_heading": 20.0, "asg_alt": 4000.0, "ias": 210.0})
	say(ex(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"})); go(5); staff(&"APP", "AI"); say("lands after %.0f" % until(func(): return a.on_ground, 2400)); say(d(a) + " %.0f nm" % Units.dist_nm(a.pos, Vector3.ZERO))

func _radio_ga() -> void:
	start({}, "AI"); staff(&"TWR", "PLAYER"); var a := fin("RAD1", 8.0); go(2); say("trigger %s" % Sim.events.trigger("radio", {"ac": a})); go(20); say(ex(a, {"t": "LIGHT", "signal": "flashing_red"})); staff(&"TWR", "AI")
	var no := {}; var f := func(_a, c, w): var k := "%s: %s" % [c.t, w]; no[k] = no.get(k, 0) + 1
	Bus.command_rejected.connect(f); say("lands after %.0f" % until(func(): return a.on_ground, 2400)); Bus.command_rejected.disconnect(f); say(d(a) + " %.0f nm" % Units.dist_nm(a.pos, Vector3.ZERO)); say("refused %s, event now %s" % [no, Sim.events.current.get("kind", "over")])

func _gear() -> void:
	for how in ["alone", "cancel", "player_ga"]:
		start({}, "AI"); if how != "alone": staff(&"TWR", "PLAYER")
		var a := fin("GER1", 6.0); go(2); say("%s trigger %s" % [how, Sim.events.trigger("gear", {"ac": a})]); go(5)
		if how == "cancel": say(ex(a, {"t": "CONTACT", "pos": &"APP"})); go(6); say(ex(a, {"t": "HEADING", "hdg": 330})); say(ex(a, {"t": "ALTITUDE", "ft": 3000}))
		elif how == "player_ga": say(ex(a, {"t": "GO_AROUND"}))
		staff(&"TWR", "AI"); var g := [9.0]
		var over_ := func() -> bool:
			if a.on_ground: g[0] = minf(g[0], a.gear)
			return Sim.events.current.is_empty()
		var t := until(over_, 2600)
		say("%s: over after %.0f, gear on the ground %.2f, %s | %s" % [how, t, g[0], d(a), Sim.events.history])

func _gndroll() -> void:
	start({}, "AI"); staff(&"TWR", "PLAYER"); var a := fin("ROL1", 3.0); say(ex(a, {"t": "LAND", "runway": "27R"})); until(func(): return a.phase == P.LANDING_ROLL, 300); go(5); say(ex(a, {"t": "CONTACT", "pos": &"GND"})); say("at stand after %.0f" % until(func(): return a.phase == P.ARRIVED, 1200)); say(d(a))
	say("offered: %s" % [Sim.available_commands(a, &"GND").filter(func(x): return x.enabled).map(func(x): return x.t)])

func _unhanded() -> void:
	# engine failure while Tower (the player) does nothing at all
	start({}, "AI"); staff(&"TWR", "PLAYER"); var a := hs("ENG1"); ex(a, {"t": "TAKEOFF", "runway": "27L"}); until(func(): return not a.on_ground and a.alt() > 900.0, 200); say("trigger %s %s" % [Sim.events.trigger("engine", {"ac": a}), d(a)]); var calls := []
	var h := func(m): if m.get("callsign", "") == a.callsign or m.get("from", "") == a.callsign: calls.append("%d %s" % [Sim.time, m.get("text", "")])
	Bus.radio_message.connect(h); go(900); Bus.radio_message.disconnect(h); say(d(a) + " %.0f nm" % Units.dist_nm(a.pos, Vector3.ZERO)); say(str(calls))
	staff(&"TWR", "AI"); say("then with the computer at Tower, lands after %.0f %s" % [until(func(): return a.on_ground, 2400), Sim.events.history])

func _tbreak() -> void:
	# Tower's player breaks off an approach, then hands the desk back
	start({}, "AI"); staff(&"TWR", "PLAYER"); var a := fin("TBR1", 5.0); say(ex(a, {"t": "GO_AROUND"})); go(3); staff(&"TWR", "AI"); say("lands after %.0f %s" % [until(func(): return a.on_ground, 2400), d(a)])
	start({}, "AI"); staff(&"APP", "PLAYER"); a = Kit.arrival("TBR2", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(22000, Units.y_from_alt(4000), -9000), "heading": 90.0, "track": 90.0, "asg_heading": 90.0, "asg_alt": 4000.0, "ias": 210.0})
	say("early handoff " + ex(a, {"t": "CONTACT", "pos": &"TWR"})); staff(&"APP", "AI"); say("lands after %.0f %s" % [until(func(): return a.on_ground, 2400), d(a)])

func _wrong() -> void:
	# a plane parked on a wrong frequency by a mistaken player: departure sent to Tower from the stand, or Ground at the hold line
	start({}, "AI"); staff(&"GND", "PLAYER"); var a := Kit.departure("WRG1", "A320", "7", "SALTY", {"has_clearance": true, "controller": &"GND", "airline": "MBA"}); go(5); say("stand to TWR " + ex(a, {"t": "CONTACT", "pos": &"TWR"})); staff(&"GND", "AI"); say("flying after %.0f %s" % [until(func(): return not a.on_ground, 1800), d(a)])
	start({}, "AI"); staff(&"TWR", "PLAYER"); a = hs("WRG2"); say("hold line to GND " + ex(a, {"t": "CONTACT", "pos": &"GND"})); staff(&"TWR", "AI"); say("flying after %.0f %s" % [until(func(): return not a.on_ground, 1800), d(a)])
	start({}, "AI"); staff(&"TWR", "PLAYER"); a = fin("WRG3", 3.0); ex(a, {"t": "LAND", "runway": "27R"}); until(func(): return a.phase == P.VACATING, 300); go(5); say("vacating to GND before the crossing " + ex(a, {"t": "CONTACT", "pos": &"GND"})); staff(&"TWR", "AI"); say("at stand after %.0f %s" % [until(func(): return a.phase == P.ARRIVED, 1800), d(a)])
