extends RefCounted
## What happens when things go wrong: missed approaches, wake, incursions, conflicts, rejected takeoffs, bad vectors, collisions.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
var out := []

func on_final(cs: String, type: String, rw: String, nm: float, o := {}) -> Aircraft:
	var f := Airport.final_point(rw, nm)
	var d := {"phase": P.FINAL, "approach_runway": rw, "pos": Vector3(f.x, Airport.glide_y(nm * 1852.0), f.z), "controller": &"TWR", "checked_in": true, "stand": "3"}
	d.merge(o, true)
	return Kit.arrival(cs, type, "KELPP", "3", d)

func holding(cs: String, type: String, rw := "27L") -> Aircraft:
	return Kit.departure(cs, type, "", "SALTY", {"phase": P.HOLD_SHORT, "assigned_runway": rw, "controller": &"TWR", "has_clearance": true, "checked_in": true})

func has_alert(kind: String) -> bool:
	for a in Sim.alerts.values():
		if kind in String(a.kind): return true
	return false

func lost(kind: String) -> int:
	return Sim.separation.losses.filter(func(l): return l.kind == kind).size()

func take(k: Kit, what: String) -> void:
	for f in k.fails: out.append(what + ": " + f)

func run() -> Array:
	for f in [_no_clearance, _commanded, _occupied, _wind_limit, _behind_heavy, _reject, _too_late, _bad_intercept, _too_high, _conflict, _low, _incursion, _hold_line, _crash, _light_gun, _visual, _sidestep, _exits, _details]:
		var n := out.size()
		f.call()
		print("  %-16s %s" % [f.get_method().trim_prefix("_"), "ok" if out.size() == n else "FAILED"])
	return out

func _no_clearance() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("GOA1", "A320", "27R", 4.0)
	k.until(func(): return a.phase == P.GO_AROUND, 200.0, "to go around without a clearance")
	var d := -Airport.rwy_local("27R", a.pos).x / 1852.0
	if d < 0.3 or d > 0.8: k.bad("went around at %.2f nm" % d)
	if a.pos.y < 15.0: k.bad("went around at %.0f m" % a.pos.y)
	var low := [a.pos.y]
	k.until(func(): low[0] = minf(low[0], a.pos.y); return a.controller == &"APP" and a.request == &"CHECKIN", 200.0, "to be back with Approach")
	if low[0] < 10.0: k.bad("sank to %.0f m in the go-around" % low[0])
	k.until(func(): return absf(a.alt() - 3000.0) < 60.0 and a.phase == P.ARRIVAL, 200.0, "to level at 3000")
	if absf(Units.turn(a.track, 270.0)) > 10.0: k.bad("track after the go-around is %.0f" % a.track)
	# and around for another approach
	k.until(func(): return a.on_ground, 1500.0, "to land from the second approach", func(): k.vector(a, "27R"); k.tower(a))
	take(k, "no clearance")

func _commanded() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("GOA2", "B77W", "27R", 3.0)
	k.cmd(a, {"t": "LAND", "runway": "27R"})
	k.until(func(): return a.pos.y < 45.0, 150.0, "to get low")
	k.cmd(a, {"t": "GO_AROUND"})
	var low := [99.0]
	k.until(func(): low[0] = minf(low[0], a.pos.y); return a.pos.y > 300.0, 80.0, "to climb away")
	if low[0] < 2.0: k.bad("touched the ground")
	if a.gear > 0.05: k.bad("gear still down at 300 m")
	take(k, "commanded")

func _occupied() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("OCC1", "A320", "27L", 4.0); k.cmd(a, {"t": "LAND", "runway": "27L"})
	var b := Kit.departure("OCC2", "B738", "", "SALTY", {"phase": P.LINED_UP, "assigned_runway": "27L", "controller": &"TWR", "has_clearance": true})
	k.until(func(): return a.phase == P.GO_AROUND or a.on_ground, 200.0, "to decide")
	if a.on_ground: k.bad("landed over %s" % b.callsign)
	take(k, "occupied")

func _wind_limit() -> void:
	var k := Kit.new(); Kit.fresh(); Sim.wx.wind_dir = 90.0; Sim.wx.wind_kt = 18.0
	var a := on_final("WND1", "A320", "27R", 5.0); k.cmd(a, {"t": "LAND", "runway": "27R"})
	k.until(func(): return a.phase == P.GO_AROUND or a.on_ground, 260.0, "to refuse the tailwind")
	if a.on_ground: k.bad("landed with 18 kt tailwind")
	take(k, "tailwind")
	k = Kit.new(); Kit.fresh(); Sim.wx.wind_dir = 0.0; Sim.wx.wind_kt = 22.0; Sim.wx.gust_kt = 28.0
	a = on_final("WND2", "A320", "27R", 5.0); k.cmd(a, {"t": "LAND", "runway": "27R"})
	var crab := [0.0]
	k.until(func(): crab[0] = maxf(crab[0], absf(Units.turn(a.heading, 270.0))); return a.on_ground, 260.0, "to land in a crosswind")
	if crab[0] < 6.0: k.bad("no crab angle in a 22 kt crosswind: %.1f" % crab[0])
	if absf(Units.turn(a.heading, 270.0)) > 5.0: k.bad("touched down with %.1f degrees of drift" % Units.turn(a.heading, 270.0))
	k.until(func(): return a.phase == P.VACATING, 100.0, "to turn off")
	take(k, "crosswind")

func _behind_heavy() -> void:
	var k := Kit.new(); Kit.fresh()
	var h := holding("HVY1", "B77W"); var b := holding("MED1", "A320", "27L"); b.pos += Vector3(0, 0, 90)
	Sim.remove_aircraft(b)
	k.cmd(h, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	k.until(func(): return h.phase == P.CLIMB, 160.0, "heavy airborne")
	b = holding("MED2", "A320")
	var adv: Dictionary = Sim.separation.takeoff_advice(b, "27L")
	if adv.ok or not "ake" in adv.reason: k.bad("no wake advice behind a heavy: %s" % adv)
	var w: Array = Sim.available_commands(b, &"TWR").filter(func(d): return d.t == "TAKEOFF")
	if w.is_empty() or not w[0].enabled or w[0].primary: k.bad("takeoff should be possible but not suggested")
	k.cmd(b, {"t": "TAKEOFF", "runway": "27L", "heading": -1}) # a mistake is allowed, and is noticed
	k.until(func(): return b.phase == P.CLIMB, 160.0, "second airborne")
	if lost("wake") != 1: k.bad("wake loss counted %d times" % lost("wake"))
	take(k, "behind heavy")
	k = Kit.new(); Kit.fresh(); h = holding("HVY2", "A333"); k.cmd(h, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	k.until(func(): return h.phase == P.CLIMB, 160.0, "heavy airborne")
	b = holding("MED3", "A320")
	k.until(func(): return Sim.separation.takeoff_advice(b, "27L").ok, 200.0, "the wake interval to pass")
	k.cmd(b, {"t": "TAKEOFF", "runway": "27L", "heading": -1}); k.until(func(): return b.phase == P.CLIMB, 160.0, "second airborne")
	if not Sim.separation.losses.is_empty(): k.bad("loss after waiting: %s" % Sim.separation.losses[0].text)
	take(k, "heavy, waited")

func _reject() -> void:
	var k := Kit.new(); Kit.fresh(); var a := holding("REJ1", "B738")
	k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	k.until(func(): return a.ias > 80.0, 100.0, "to reach 80 kt")
	k.cmd(a, {"t": "CANCEL_TAKEOFF"})
	k.until(func(): return a.phase == P.VACATING and a.gs < 1.0, 200.0, "to stop and leave the runway")
	k.until(func(): return a.request == &"HANDOFF" or a.request == &"TAXI", 90.0, "to ask what to do", func(): pass)
	k.cmd(a, {"t": "CONTACT", "pos": &"GND"})
	k.until(func(): return a.request == &"TAXI", 60.0, "to ask Ground for taxi")
	k.until(func(): return a.phase == P.HOLD_SHORT, 900.0, "to be back at the runway", func(): k.primary(a) if a.phase != P.TAXI_OUT else null)
	take(k, "reject")

func _too_late() -> void:
	var k := Kit.new(); Kit.fresh(); var a := holding("REJ2", "B738")
	k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	k.until(func(): return a.ias > 112.0, 100.0, "to reach 112 kt")
	if k.cmd(a, {"t": "CANCEL_TAKEOFF"}, false): k.bad("stopped from 112 kt")
	k.until(func(): return a.phase == P.CLIMB, 60.0, "to fly")
	take(k, "too late to stop")
	# cancelled while waiting on the runway and behind the line
	k = Kit.new(); Kit.fresh(); a = holding("REJ3", "A320")
	k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": -1}); k.cmd(a, {"t": "CANCEL_TAKEOFF"})
	for i in 300: k.step()
	if Airport.pair_of(a.pos, 60.0) != "" or a.phase == P.TAKEOFF_ROLL: k.bad("entered the runway after the clearance was cancelled")
	k.cmd(a, {"t": "LUAW", "runway": "27L"})
	k.until(func(): return a.phase == P.LINED_UP and a.gs < 0.1 and absf(Units.turn(a.heading, 270.0)) < 2.0, 120.0, "to line up")
	for i in 200: k.step()
	if a.phase != P.LINED_UP: k.bad("did not wait on the runway")
	k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": 300})
	k.until(func(): return a.phase == P.CLIMB, 90.0, "to take off")
	k.until(func(): return absf(Units.turn(a.heading, 300.0)) < 3.0, 90.0, "to turn to the assigned heading")
	take(k, "cancel and line up")

func _vect(cs: String, type: String, along_nm: float, right_nm: float, alt: float, hdg: float, o := {}) -> Aircraft: # position relative to 27R
	var f := Airport.final_point("27R", along_nm)
	var d := {"pos": Vector3(f.x, Units.y_from_alt(alt), f.z - right_nm * 1852.0), "asg_heading": hdg, "heading": hdg, "track": hdg, "asg_alt": alt, "checked_in": true, "ias": 200.0}
	d.merge(o, true)
	return Kit.arrival(cs, type, "KELPP", "3", d)

func _bad_intercept() -> void:
	var k := Kit.new(); Kit.fresh(); var a := _vect("INT1", "A320", 10.0, 3.0, 2500.0, 200.0)
	if Sim.nav.approach_check(a, "27R").ok: k.bad("70 degree intercept judged fine")
	k.cmd(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"})
	k.until(func(): return a.approach_runway == "" or a.established, 200.0, "to cross the localizer")
	if a.established: k.bad("captured from 70 degrees")
	take(k, "bad intercept")
	k = Kit.new(); Kit.fresh(); a = _vect("INT2", "A320", 11.0, 2.0, 2500.0, 240.0); k.cmd(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"})
	k.until(func(): return a.phase == P.FINAL, 200.0, "to capture from 30 degrees")
	var worst := [0.0, 0.0]
	k.until(func():
		var y: float = Airport.rwy_local("27R", a.pos).y
		worst[0] = minf(worst[0], y) # it comes from the right: anything on the left is overshoot
		return -Airport.rwy_local("27R", a.pos).x < 5.0 * 1852.0, 300.0, "to fly down the final")
	if worst[0] < -110.0: k.bad("overshot the localizer by %.0f m" % -worst[0])
	if absf(Airport.rwy_local("27R", a.pos).y) > 25.0 or not Sim.state_of(a).gs: k.bad("not settled at 5 miles: %.0f m off, glideslope %s" % [Airport.rwy_local("27R", a.pos).y, Sim.state_of(a).gs])
	take(k, "good intercept")

func _too_high() -> void:
	var k := Kit.new(); Kit.fresh(); var a := _vect("HIG1", "A320", 6.0, 0.05, 4500.0, 270.0)
	k.cmd(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"}); k.cmd(a, {"t": "LAND", "runway": "27R"}, false)
	k.until(func(): return a.phase == P.GO_AROUND or a.on_ground, 300.0, "to give up")
	if a.on_ground: k.bad("landed from 4500 ft at 6 nm")
	take(k, "too high")

func _conflict() -> void:
	var k := Kit.new(); Kit.fresh()
	var a := _vect("CON1", "A320", 14.0, 6.0, 4000.0, 180.0); var b := _vect("CON2", "B738", 14.0, -3.0, 4000.0, 360.0)
	var pred := [0.0]
	k.until(func(): 
		if has_alert("conflict") and pred[0] == 0.0: pred[0] = Units.dist_nm(a.pos, b.pos)
		return lost("separation") > 0, 200.0, "to lose separation")
	if pred[0] < 4.0: k.bad("no early conflict alert (%.1f nm)" % pred[0])
	k.cmd(a, {"t": "ALTITUDE", "ft": 5000}); k.cmd(b, {"t": "HEADING", "hdg": 90, "turn": "R"})
	for i in 1500: k.step()
	if lost("separation") != 1: k.bad("one conflict counted %d times" % lost("separation"))
	if has_alert("separation"): k.bad("alert stays after the conflict is over")
	take(k, "conflict")
	k = Kit.new(); Kit.fresh(); a = _vect("CON3", "A320", 14.0, 6.0, 4000.0, 180.0); b = _vect("CON4", "B738", 14.0, -3.0, 5000.0, 360.0)
	for i in 1200: k.step()
	if lost("separation") > 0 or has_alert("conflict"): k.bad("alert with 1000 ft between them")
	take(k, "vertical")

func _low() -> void:
	var k := Kit.new(); Kit.fresh(); var a := Kit.arrival("LOW1", "A320", "WINDR", "3", {"pos": Vector3(-20.0 * 1852.0, Units.y_from_alt(6000.0), -20.0 * 1852.0), "asg_heading": 90.0, "heading": 90.0, "track": 90.0, "asg_alt": 3000.0, "checked_in": true})
	k.until(func(): return has_alert("low altitude"), 200.0, "a low altitude alert")
	take(k, "low altitude")

func _incursion() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("INC1", "A320", "27L", 1.6); k.cmd(a, {"t": "LAND", "runway": "27L"})
	var b := holding("INC2", "B738")
	for i in 60: k.step()
	k.cmd(b, {"t": "LUAW", "runway": "27L"})
	for i in 300: k.step()
	if lost("runway") < 1: k.bad("lining up in front of a landing is not noticed")
	if a.phase != P.GO_AROUND and a.on_ground: k.bad("landed over the one lining up")
	take(k, "incursion")
	# two on the takeoff roll
	k = Kit.new(); Kit.fresh(); a = holding("INC3", "A320"); k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	b = Kit.arrival("INC4", "A320", "KELPP", "3", {"phase": P.VACATING, "controller": &"TWR", "pos": Vector3(-1120, 0, -540), "heading": 180.0, "approach_runway": "27R"})
	k.until(func(): return a.phase == P.TAKEOFF_ROLL and a.ias > 30.0, 100.0, "to roll")
	k.until(func(): return b.request == &"CROSS" or b.holding, 60.0, "the other to be at the line")
	if a.ias < 80.0:
		k.cmd(b, {"t": "CROSS", "runway": "09R/27L"})
		k.until(func(): return a.phase in [P.CLIMB, P.VACATING, P.CRASHED], 120.0, "an outcome")
		if a.phase == P.CRASHED: k.bad("collided although it could stop")
		if lost("runway") < 1: k.bad("crossing in front of a takeoff is not noticed")
	take(k, "crossing in front")

func _hold_line() -> void:
	for t in ["A320", "B748", "C172"]:
		var k := Kit.new(); Kit.fresh(); var a := Kit.departure("HLD1", t, "", "SALTY", {"phase": P.TAXI_OUT, "assigned_runway": "27L", "controller": &"GND", "has_clearance": true, "pos": Vector3(1300, 0, -220), "heading": 90.0})
		k.until(func(): return a.phase == P.HOLD_SHORT, 200.0, t + " to hold short")
		var nose := a.pos + Units.dir(a.heading) * float(a.perf().nose)
		var gap := absf(nose.z + 400.0) - 90.0
		if gap < 0.5 or gap > 6.0: k.bad("%s stops with its nose %.1f m behind the line" % [t, gap])
		take(k, "hold line")

func _crash() -> void:
	var k := Kit.new(); Kit.fresh(); var hits := [0]
	var f := func(_a, _b, _p): hits[0] += 1
	Bus.crash.connect(f)
	var a := _vect("CRA1", "A320", 14.0, 3.0, 4000.0, 180.0); var b := _vect("CRA2", "B738", 14.0, -3.0, 4000.0, 360.0)
	b.pos.x = a.pos.x
	Sim.wx.wind_kt = 0.0
	for i in 900:
		Sim.step(0.1)
		if hits[0] > 0: break
	if hits[0] != 1 or a.phase != P.CRASHED or b.phase != P.CRASHED: k.bad("head-on in the air: %d crash signals" % hits[0])
	for i in 900: Sim.step(0.1)
	if hits[0] != 1: k.bad("crash reported %d times" % hits[0])
	if not a.on_ground: k.bad("wreck still flying at %.0f m" % a.pos.y)
	Bus.crash.disconnect(f)
	take(k, "crash")

func _light_gun() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("NOR1", "A320", "27R", 6.0); a.emergency = "radio"
	if Sim.available_commands(a, &"TWR").filter(func(d): return d.t == "LIGHT").is_empty(): k.bad("no light gun offered")
	k.cmd(a, {"t": "LIGHT", "signal": "steady_green"})
	if not a.cleared_land: k.bad("green light is not a landing clearance")
	k.until(func(): return a.on_ground, 260.0, "to land on a light signal")
	take(k, "light gun")

func _visual() -> void:
	for c in [["C172", 6.0], ["A320", 12.0]]:
		for side in [1.0, -1.0]:
			var k := Kit.new(); Kit.fresh(); var a := _vect("VIS1", c[0], -3.0, 5.0 * side, 3000.0 if c[0] == "A320" else 2000.0, 90.0, {"ias": 200.0 if c[0] == "A320" else 105.0})
			k.cmd(a, {"t": "APPROACH", "runway": "27R", "kind": "VIS"})
			k.until(func(): return a.on_ground, 1200.0, c[0] + " to land from a visual approach", func(): k.tower(a))
			if a.on_ground: print("    visual %s from %s: landed after %d s" % [c[0], "the right" if side > 0 else "the left", Sim.time])
			take(k, "visual")

func _sidestep() -> void:
	var k := Kit.new(); Kit.fresh(); var a := on_final("SID1", "E190", "27R", 6.0)
	k.cmd(a, {"t": "LAND", "runway": "27L"})
	k.until(func(): return a.on_ground, 260.0, "to land on the parallel runway")
	if absf(a.pos.z + 400.0) > 8.0: k.bad("landed %.0f m off 27L" % (a.pos.z + 400.0))
	take(k, "side-step")

func _exits() -> void:
	for w in [["clear", "A320"], ["storm", "A320"], ["clear", "B748"], ["storm", "B748"], ["clear", "C172"], ["clear", "AT76"]]:
		var k := Kit.new(); Kit.fresh({"weather": w[0]}); Sim.wx.wind_dir = 270.0
		var a := on_final("EXI1", w[1], "27R", 3.0); k.cmd(a, {"t": "LAND", "runway": "27R"})
		k.until(func(): return a.on_ground, 200.0, "to land")
		var t: float = Sim.time; var dmax := [0.0, 0.0]
		k.until(func(): dmax[0] = minf(dmax[0], Sim.state_of(a).a); dmax[1] = maxf(dmax[1], a.reverse); return a.phase == P.VACATING, 120.0, "to vacate")
		print("    %s in %s: exit %s after %.0f s, braking %.1f m/s2, reverse %.0f" % [w[1], w[0], Sim.state_of(a).exit.name, Sim.time - t, -dmax[0], dmax[1]])
		take(k, "exit")

func refuses(k: Kit, a: Aircraft, c: Dictionary, what: String) -> void:
	if Sim.execute(a, c).ok: k.bad("%s: accepted %s" % [what, c])

## The finer blanks of an instruction (core/instruction_book.gd): what the crew does with right and wrong ones.
func _details() -> void:
	var k := Kit.new(); Kit.fresh()
	var a := on_final("DET1", "A320", "27R", 5.0)
	k.cmd(a, InstructionBook.complete({"t": "LAND", "runway": "27R", "exit": "C6"}, a, &"TWR"))
	k.until(func(): return a.phase == P.VACATING, 260.0, "to leave the runway")
	if Sim.state_of(a).exit.name != "C6": k.bad("left at %s although told C6" % Sim.state_of(a).exit.name)
	k.until(func(): return a.request == &"CROSS", 200.0, "to ask to cross")
	k.cmd(a, InstructionBook.complete({"t": "CROSS", "runway": "27L", "after": "ground"}, a, &"TWR"))
	k.until(func(): return a.controller == &"GND" and a.request == &"TAXI_IN", 120.0, "to call Ground after crossing on its own")
	take(k, "details of a landing")
	k = Kit.new(); Kit.fresh()
	a = holding("DET2", "A320"); k.step()
	var at: String = Airport.entries("27L").filter(func(e): return e.node == Sim.state_of(a).goal)[0].name
	refuses(k, a, {"t": "TAKEOFF", "runway": "27L", "at": "A5", "heading": -2}, "wrong taxiway")
	k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "at": at, "heading": -2})
	k.until(func(): return a.pos.y > 700.0, 200.0, "to climb out")
	if absf(Units.turn(a.track, 270.0)) > 4.0: k.bad("track %.0f although told to fly runway heading" % a.track)
	refuses(k, a, {"t": "ALTITUDE", "way": "descend", "ft": 9000}, "descend to something higher")
	k.cmd(a, {"t": "ALTITUDE", "way": "climb", "ft": 9000})
	refuses(k, a, {"t": "CONTACT", "pos": &"APP", "freq": "119.000"}, "unknown frequency")
	k.cmd(a, {"t": "CONTACT", "pos": &"APP", "freq": Airport.FREQ[&"CTR"]})
	if a.controller != &"CTR": k.bad("called %s after being given Center's frequency" % a.controller)
	a = on_final("DET3", "A320", "27R", 4.0)
	k.cmd(a, {"t": "GO_AROUND", "alt": 2000, "reason": "spacing"})
	k.until(func(): return a.phase == P.ARRIVAL and absf(a.alt() - 2000.0) < 80.0, 200.0, "to level at 2000 in the go-around")
	a = Kit.departure("DET4", "A320", "4", "SALTY", {"destination": "KBOS", "dest_name": "Boston"})
	refuses(k, a, {"t": "CLEARANCE", "dest": "KJFK", "sid": "SALTY2", "alt": 5000, "cruise": a.cruise_fl, "squawk": a.squawk}, "wrong destination")
	take(k, "details")
