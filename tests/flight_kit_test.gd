extends RefCounted
## Shared tools of the flight tests (a clean Sim without the other modules, invariants checked on every step, and a scripted controller
## that only uses Sim.execute). Its own suite checks that a shift can be started, stepped and ended at all.

const P := Aircraft.Phase
const KT := 0.514444
var fails: Array = []
var last := {}                    ## id -> [pos, gs, heading]
var check_t := 0.0
var max_ratio := 0.0
var max_off := 0.0
var max_yaw := 0.0
var trace := false

static func fresh(over := {}) -> void:
	var c := {"seed": 7, "hour": 10.0, "weather": "clear", "traffic": 0.0, "minutes": 100000.0, "flow": "WEST", "events": false, "dynamic_weather": false, "modules": false}
	c.merge(over, true)
	Game.config = c.duplicate(); Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}
	Sim.reset(c); Sim._radio_steps = c.get("radio", false); Sim.set_process(false)

static func flow_of(rw: String) -> Dictionary:
	return {"flow": "WEST" if rw.begins_with("27") else "EAST", "arr": [rw], "dep": [rw]}

static func arrival(cs: String, type: String, fix: String, stand := "", o := {}) -> Aircraft:
	var a := Aircraft.new()
	a.callsign = cs; a.spoken_callsign = cs; a.type = type; a.is_arrival = true; a.fix = fix; a.phase = P.ARRIVAL; a.controller = &"APP"; a.stand = stand; a.airline = "TST"
	for k in o: a.set(k, o[k])
	Sim.add_aircraft(a)
	return a

static func departure(cs: String, type: String, stand: String, fix := "SALTY", o := {}) -> Aircraft:
	var a := Aircraft.new()
	a.callsign = cs; a.spoken_callsign = cs; a.type = type; a.fix = fix; a.phase = P.PARKED; a.controller = &"DEL"; a.stand = stand; a.airline = "TST"
	for k in o: a.set(k, o[k])
	Sim.add_aircraft(a)
	return a

func bad(t: String) -> void:
	if fails.size() < 30 and not t in fails: fails.append(t)

func cmd(a: Aircraft, c: Dictionary, must := true) -> bool:
	var r: Dictionary = Sim.execute(a, c)
	if trace: print("   %6.0f %s %s -> %s" % [Sim.time, a.callsign, c, r])
	if must and not r.ok: bad("%s refused %s: %s (%s)" % [a.callsign, c.t, r.reason, a.phase_name()])
	return r.ok

## One step with every invariant checked.
func step(dt := 0.1) -> void:
	Sim.step(dt)
	check_t += dt
	var slow := check_t >= 0.5
	if slow: check_t = 0.0
	for a: Aircraft in Sim.aircraft:
		if not (is_finite(a.pos.x) and is_finite(a.pos.y) and is_finite(a.pos.z) and is_finite(a.heading) and is_finite(a.ias) and is_finite(a.gs) and is_finite(a.pitch) and is_finite(a.bank)): bad("%s has a NaN in phase %s" % [a.callsign, a.phase_name()]); continue
		if last.has(a.id):
			var l: Array = last[a.id]
			var d := Units.dist_h(a.pos, l[0]); var lim: float = maxf(a.gs, l[1]) * KT * dt * 1.5 + 0.03
			if d > lim: bad("%s jumped %.2f m (limit %.2f) in phase %s at t=%.1f" % [a.callsign, d, lim, a.phase_name(), Sim.time])
			var yaw := absf(Units.turn(l[2], a.heading)) / dt
			if a.on_ground and a.phase != P.CRASHED:
				max_yaw = maxf(max_yaw, yaw)
				if yaw > 25.0: bad("%s snapped round at %.0f deg/s in phase %s at t=%.1f" % [a.callsign, yaw, a.phase_name(), Sim.time])
			elif yaw > 6.0: bad("%s turned at %.1f deg/s in the air" % [a.callsign, yaw])
			if absf(a.pos.y - l[0].y) > 9.0 * dt * 3.0 + 0.05: bad("%s jumped vertically" % a.callsign)
		last[a.id] = [a.pos, a.gs, a.heading]
		if slow and a.on_ground: pavement(a)

func pavement(a: Aircraft) -> void:
	if a.phase in [P.PARKED, P.ARRIVED, P.CRASHED]: return
	for q: Vector3 in [a.pos, a.pos + Units.dir(a.heading) * float(a.perf().nose_gear)]:
		if q.z > -108.0 and q.z < 60.0 and absf(q.x) < 1400.0: continue # apron
		if Airport.pair_of(q, 1.0) != "": continue
		var best := INF
		for k in Airport.edges:
			var e: Dictionary = Airport.edges[k]
			if e.a > e.b: continue
			var s: Vector3 = Airport.nodes[e.a].p; var t: Vector3 = Airport.nodes[e.b].p
			best = minf(best, Geometry3D.get_closest_point_to_segment(q, s, t).distance_to(q))
			if best < 8.0: break
		max_off = maxf(max_off, best if best > 8.0 else 0.0)
		if best > 23.0: bad("%s is off the pavement by %.0f m at (%.0f, %.0f) in phase %s" % [a.callsign, best, q.x, q.z, a.phase_name()])

func until(cond: Callable, limit: float, what: String, each := Callable()) -> bool:
	var t0: float = Sim.time; var n := 0
	while Sim.time - t0 < limit:
		step(); n += 1
		if each.is_valid() and n % 10 == 0: each.call()
		if cond.call(): return true
	bad("timeout: " + what)
	return false

# ------------------------------------------------------------------ a simple controller
func vector(a: Aircraft, rw: String) -> void:
	if a.phase != P.ARRIVAL or a.controller != &"APP": return
	if a.request == &"CHECKIN": cmd(a, {"t": "RADAR_CONTACT"})
	var st = Sim.state_of(a)
	if a.approach_runway != "" or st.loc: return
	var adv: Dictionary = Sim.nav.advise(a, rw)
	if a.asg_heading < 0.0 or absf(Units.turn(a.asg_heading, adv.hdg)) > 4.0: cmd(a, {"t": "HEADING", "hdg": roundf(adv.hdg), "turn": ""})
	if absf(a.asg_alt - adv.alt) > 100.0: cmd(a, {"t": "ALTITUDE", "ft": adv.alt})
	if absf(a.asg_speed - adv.kt) > 6.0: cmd(a, {"t": "SPEED", "kt": maxf(adv.kt, st.vref + 6.0)})
	if adv.approach and Sim.nav.approach_check(a, rw).ok: cmd(a, {"t": "APPROACH", "runway": rw, "kind": "ILS"})

func tower(a: Aircraft) -> void:
	if a.phase == P.FINAL:
		if a.controller == &"APP" and a.established: cmd(a, {"t": "CONTACT", "pos": &"TWR"})
		elif a.controller == &"TWR" and not a.cleared_land and a.checked_in: cmd(a, {"t": "LAND", "runway": a.approach_runway})
	elif a.request == &"CROSS": cmd(a, {"t": "CROSS", "runway": a.hold_short[0]})

## Gives whatever is marked as the sensible next step at the position that has the aircraft, exactly as offered.
func primary(a: Aircraft) -> void:
	if a.controller == &"CTR": return
	var list: Array = Sim.available_commands(a, a.controller)
	for d in list:
		if d.primary and d.enabled: cmd(a, d.cmd); return

func run() -> Array:
	fresh({"weather": "fair"})
	for i in 50: Sim.step(0.1)
	if not Sim.running or absf(Sim.time - 5.0) > 0.01: bad("the clock does not run")
	if Sim.atis.text == "": bad("no ATIS")
	var a := departure("TST1", "A320", "4")
	if Sim.find("TST1") != a or Sim.by_id(a.id) != a: bad("find is broken")
	for p in [&"DEL", &"GND", &"TWR", &"APP"]:
		for d in Sim.available_commands(a, p):
			for k in ["t", "label", "group", "enabled", "reason", "primary", "cmd", "params"]:
				if not d.has(k): bad("descriptor %s without %s" % [d.get("t"), k])
	if Sim.execute(a, {"t": "TAXI", "runway": "27L"}).ok: bad("taxied off the stand")
	if Sim.execute(a, {"t": "NONSENSE"}).ok: bad("accepted nonsense")
	var r: Dictionary = Sim.report()
	if not r.has("losses"): bad("report is incomplete")
	Sim.remove_aircraft(a)
	if not Sim.aircraft.is_empty(): bad("aircraft not removed")
	return fails
