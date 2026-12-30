extends RefCounted
## Temporary probe: long shifts with independent checks. Jobs come from a file.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
const DIR := "/tmp/claude-0/s/993342498767/scratchpad/"
var name := "a"
var bad := {}
var n_bad := {}
var info := []
var k
func hit(kind: String, id: String, text: String) -> void:
	var key := kind + "|" + id
	if bad.has(key): return
	bad[key] = true; n_bad[kind] = n_bad.get(kind, 0) + 1
	if n_bad[kind] <= 8: print("    %6.0f %-12s %s" % [Sim.time, kind, text])

func d(a: Aircraft) -> String:
	var q = Sim.state_of(a)
	return "%s(%s) %s %s (%.0f,%.0f) %dft hdg%d>%d gs%d req %s%s%s rw %s/%s lim %s hold %s nodes %d%s" % [a.callsign, a.type, a.phase_name(), a.controller, a.pos.x, a.pos.z, a.alt(), a.heading, a.asg_heading, a.gs, a.request, " ci" if a.checked_in else "", " EST" if a.established else "", a.assigned_runway, a.approach_runway, (q.limit_kind + "/" + q.block_why) if q else "", (q.hold_cmd if q else false), a.taxi_nodes.size(), " " + a.emergency if a.emergency != "" else ""]

func run() -> Array:
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(DIR + "soak_" + name + ".json"))
	var t0 := Time.get_ticks_msec()
	for j in jobs:
		if Time.get_ticks_msec() - t0 > 160000: print("  skipped ", j); continue
		await job(j)
	return []

func seg_dist(a: Vector3, b: Vector3, c: Vector3, e: Vector3) -> float:
	var r := Geometry3D.get_closest_points_between_segments(a, b, c, e); return r[0].distance_to(r[1])

func job(j: Dictionary) -> void:
	bad.clear(); n_bad.clear(); k = Kit.new()
	var staff := {}; for p in [&"DEL", &"GND", &"TWR", &"APP"]: staff[p] = "PLAYER" if p in j.get("player", []) else "AI"
	var minutes := float(j.get("min", 60))
	var c := {"seed": int(j.get("seed", 1)), "hour": float(j.get("hour", 9.0)), "weather": j.get("wx", "fair"), "traffic": float(j.get("traffic", 0.6)), "minutes": 6000.0, "flow": j.get("flow", "WEST"), "events": j.get("events", true), "dynamic_weather": j.get("dyn", true), "staffing": staff}
	for x in j.get("cfg", {}): c[x] = j.cfg[x]
	Game.start_shift(c); Sim.set_process(false); Sim._radio_steps = true; Radio.stop_all()
	print("  JOB ", JSON.stringify(j))
	var ga := {}; var no := {}; var t_cl := {}; var lands := []; var deps := []; var evs := []; var toasts := {}; var born := {}
	for a in Sim.aircraft: born[a.id] = 0.0
	var on_phase := func(a, o, p):
		if p == P.GO_AROUND: var r: String = Sim.state_of(a).ga_reason; ga[r] = ga.get(r, 0) + 1
		if p == P.CRASHED: hit("CRASH", a.callsign, d(a))
		if p == P.TAKEOFF_ROLL:
			deps.append(Sim.time)
			if not t_cl.has(a.id): hit("NOCLEAR", a.callsign, "takeoff without clearance " + d(a))
			var pr: String = Airport.RWY[a.assigned_runway].pair
			if Sim.closed_runways.has(pr): hit("CLOSEDTO", a.callsign, "takeoff on closed runway " + d(a))
			for b in Sim.aircraft: if b != a and b.on_ground and Airport.pair_of(b.pos) == pr: hit("OCCTO", a.callsign, "takeoff with " + d(b) + " on runway; " + d(a))
		if p == P.LANDING_ROLL:
			lands.append([int(Sim.time - born.get(a.id, 0.0)), a.callsign, int(born.get(a.id, 0.0))])
			if not a.cleared_land and not t_cl.has("L%d" % a.id): hit("NOLAND", a.callsign, "landed without clearance " + d(a))
			var pr2: String = Airport.RWY[a.approach_runway].pair if a.approach_runway != "" else ""
			if Sim.closed_runways.has(pr2): hit("CLOSEDLD", a.callsign, "landing on closed runway " + d(a))
			for b in Sim.aircraft: if b != a and b.on_ground and Airport.pair_of(b.pos) == pr2: hit("OCCLD", a.callsign, "landing with " + d(b) + " on runway; " + d(a))
	var on_cmd := func(a, cm):
		if cm.t == "TAKEOFF": t_cl[a.id] = Sim.time
		if cm.t == "CANCEL_TAKEOFF": t_cl.erase(a.id)
		if cm.t == "LAND": t_cl["L%d" % a.id] = Sim.time
	var on_no := func(a, cm, why): var x := "%s: %s" % [cm.get("t", ""), why]; no[x] = no.get(x, 0) + 1
	var on_rm := func(a):
		if Sim.time < 0.5: return
		if a.phase == P.CRASHED: return
		var away := Units.dist_nm(a.pos, Vector3.ZERO)
		if a.on_ground and a.phase != P.ARRIVED or not a.on_ground and away < 25.0: hit("VANISH", a.callsign, "removed: %s at %.1f nm" % [a.phase_name() + " " + a.callsign, away])
	var on_ev := func(a, kind): evs.append("%d %s %s" % [Sim.time, kind, a.callsign])
	var on_add := func(a): born[a.id] = Sim.time
	var on_al := func(al):
		if al.get("level", "") == "alert" or al.get("kind", "") in ["low altitude", "stuck"]: print("    %6.0f ALERT %s: %s || %s" % [Sim.time, al.kind, al.text, " || ".join(al.ac.map(func(a): return d(a) if a is Aircraft else str(a)))])
	var on_cfg := func(c): print("    %6.0f CONFIG %s wind %s" % [Sim.time, c, Sim.wx.wind_text()])
	var w: String = j.get("watch", "")
	var on_say := func(m): if w != "" and w in str(m.get("callsign", "")): print("    %6.0f %s %s: %s" % [Sim.time, m.get("from", ""), m.get("pos", ""), m.get("text", "")])
	Bus.alert_raised.connect(on_al); Bus.runway_config_changed.connect(on_cfg); Bus.radio_message.connect(on_say)
	Bus.phase_changed.connect(on_phase); Bus.command_executed.connect(on_cmd); Bus.command_rejected.connect(on_no); Bus.aircraft_removed.connect(on_rm); Bus.emergency_started.connect(on_ev); Bus.aircraft_added.connect(on_add)
	var trig: Array = j.get("trig", []).duplicate(true); var n := 0; var peak := 0; var t0 := Time.get_ticks_msec(); var hist := []; var nm := 0
	var hand := float(j.get("hand", 0)); var hrng := RandomNumberGenerator.new(); hrng.seed = int(j.get("seed", 1)) + 77; var nexth := hand
	while Sim.time < minutes * 60.0 and not Sim.crashed and Time.get_ticks_msec() - t0 < float(j.get("real", 155)) * 1000.0:
		if hand > 0.0 and Sim.time >= nexth: # hand desks over at random, back later
			nexth += hrng.randf_range(0.5, 1.5) * hand; var ps: StringName = [&"DEL", &"GND", &"TWR", &"APP"][hrng.randi() % 4]
			Game.set_staffing(ps, "AI" if Game.staffing[ps] == "PLAYER" else "PLAYER")
		if hand > 0.0 or j.get("mess", false): mess(hrng, j)
		if not trig.is_empty() and Sim.time >= float(trig[0][0]) and Sim.events.current.is_empty() and n % 50 == 0:
			if Sim.events.trigger(trig[0][1]): trig.pop_front()
			elif Sim.time > float(trig[0][0]) + 600.0: print("    no candidate for ", trig.pop_front())
		k.step(); n += 1
		if w != "" and n % 300 == 0 and Sim.time > float(j.get("from", 0)) and Sim.time < float(j.get("to", 1e9)):
			var wa: Aircraft = Sim.find(w)
			if wa and wa.is_arrival and not wa.on_ground: print("    %6.0f %s avail %s info %s act %s" % [Sim.time, d(wa), Sim.ai.available(wa), Sim.ai.approach.info.get(wa.id, {}).duplicate().merged({"ac": 0, "lead": 0}, true), Sim.ai.approach._arrival(wa)])
		if j.has("snap") and n % (int(j.snap) * 10) == 0 and Sim.time > float(j.get("from", 0)) and Sim.time < float(j.get("to", 1e9)):
			for sa in Sim.aircraft: if sa.is_arrival and not sa.on_ground: print("    %6.0f snap %s" % [Sim.time, d(sa)])
		if n % 20 == 0: peak = maxi(peak, Sim.aircraft.size()); check()
		if n % 3000 == 0 and j.get("flow_log", false): print("    %6.0f dep %d land %d inbound %d backlog %.0f pend %d late %.0f closed %s" % [Sim.time, Sim.departed, Sim.landed, Sim.traffic._inbound(), Sim.traffic._backlog(), Sim.traffic.pending.size(), Sim.time - Sim.traffic.pending[0].spawn if Sim.traffic.pending.size() else 0.0, Sim.closed_runways])
		if n % 6000 == 0: hist.append(Sim.departed + Sim.landed - nm); nm = Sim.departed + Sim.landed
	for x in [[Bus.phase_changed, on_phase], [Bus.command_executed, on_cmd], [Bus.command_rejected, on_no], [Bus.aircraft_removed, on_rm], [Bus.emergency_started, on_ev], [Bus.aircraft_added, on_add], [Bus.alert_raised, on_al], [Bus.runway_config_changed, on_cfg], [Bus.radio_message, on_say]]: x[0].disconnect(x[1])
	for f in k.fails: print("    KIT ", f)
	print("    RESULT t %.0f min dep %d land %d diverted? peak %d per10 %s ga %s" % [Sim.time / 60.0, Sim.departed, Sim.landed, peak, hist, ga])
	print("    refused %s" % no)
	lands.sort_custom(func(x, y): return x[0] > y[0]); print("    air time median %s, longest %s" % [lands[lands.size() / 2][0] if lands.size() else 0, lands.slice(0, 6)])
	print("    events %s | hist %s | now %s" % [evs, Sim.events.history.map(func(h): return "%s:%s" % [h.kind, h.get("text", "RUNNING")]) if Sim.events else "", Sim.events.current.get("kind", "") if Sim.events else ""])
	for l in Sim.separation.losses: print("    loss %5.0f %s %s: %s" % [l.time, l.kind, l.severity, l.text])
	print("    bad %s  (%.0f s real)" % [n_bad, (Time.get_ticks_msec() - t0) / 1000.0])
	if j.get("list", false): for a in Sim.aircraft: if not a.phase in [P.PARKED, P.ARRIVED]: print("      ", d(a))

func mess(r: RandomNumberGenerator, j: Dictionary) -> void:
	# the player at a desk gives a random offered command now and then
	if r.randf() > 0.1 / float(j.get("every", 20.0)): return
	var l: Array = Sim.aircraft.filter(func(a): return Game.is_player(a.controller) and a.controller != &"")
	if l.is_empty(): return
	var a: Aircraft = l[r.randi() % l.size()]
	var o: Array = Sim.available_commands(a, a.controller).filter(func(x): return x.enabled)
	if o.is_empty(): return
	var x: Dictionary = o[r.randi() % o.size()]
	if j.get("log", false): print("      mess %d %s %s" % [Sim.time, a.callsign, x.cmd])
	Radio.transmit(a.controller, a, [x.cmd])

func check() -> void:
	var gr: Array = []
	for a: Aircraft in Sim.aircraft:
		var q = Sim.state_of(a); var id := a.callsign; var plr := Game.is_player(a.controller)
		if a.on_ground:
			gr.append(a)
			if not a.phase in [P.PARKED, P.ARRIVED, P.CRASHED] and q.v == 0.0 and q.stopped_t > (300.0 if not a.phase in [P.HOLD_SHORT] else 700.0) and not plr: hit("STAND", id, "stands %d s: " % q.stopped_t + d(a))
			if a.gs > 25.0 and a.phase in [P.TAXI_OUT, P.TAXI_IN, P.PUSHBACK]: hit("FASTTAXI", id, d(a))
			if a.gs > 200.0: hit("FAST", id, d(a))
			if Airport.pair_of(a.pos, -8.0) != "" and q.v == 0.0 and q.stopped_t > 150.0: hit("RWYBLOCK", id, "stands on a runway %d s: " % q.stopped_t + d(a))
		else:
			var x: Dictionary = a.perf(); var al := a.alt()
			if a.ias > 345.0 or al < 8800.0 and a.ias > 262.0: hit("FAST", id, "%d kt " % a.ias + d(a))
			if a.ias < float(x.vref) * 0.86 and a.phase != P.CRASHED: hit("SLOW", id, "%d kt " % a.ias + d(a))
			if al < -20.0 or al > 24000.0: hit("HEIGHT", id, d(a))
			if absf(a.bank) > 36.0 or absf(a.pitch) > 22.0: hit("ATT", id, "bank %.0f pitch %.0f " % [a.bank, a.pitch] + d(a))
			if a.is_arrival and Sim.time - float(a.tags.get("added", 0.0)) > 3000.0: hit("LONGAIR", id, "in the air %d s: " % (Sim.time - a.tags.added) + d(a))
			if a.is_arrival and Units.dist_nm(a.pos, Vector3.ZERO) > 50.0: hit("FARAWAY", id, "%.0f nm " % Units.dist_nm(a.pos, Vector3.ZERO) + d(a))
		if a.request != &"" and Sim.time - a.request_time > (420.0 if a.request != &"TAKEOFF" else 900.0) and not plr: hit("NOANSWER", id, "waits %d s: " % (Sim.time - a.request_time) + d(a))
	for v in Sim.vehicles:
		if not v.kind in ["ops", "fire"]: continue
		var vp := Airport.pair_of(v.pos, 0.0)
		if vp == "": continue
		for a in Sim.aircraft:
			if a.pos.y > 40.0 or a.gs < 45.0 or Airport.pair_of(a.pos, 0.0) != vp: continue
			var al2: float = (v.pos - a.pos).dot(Units.dir(a.heading))
			if al2 > -30.0 and al2 < 600.0: hit("TRUCK", a.callsign, "%s truck %.0f m ahead of %s" % [v.kind, al2, d(a)])
	for i in gr.size():
		var a: Aircraft = gr[i]; var fa := Units.dir(a.heading); var pa: Dictionary = a.perf()
		for m in range(i + 1, gr.size()):
			var b: Aircraft = gr[m]
			if a.pos.distance_squared_to(b.pos) > 8000.0: continue
			var fb := Units.dir(b.heading); var pb: Dictionary = b.perf()
			var a1: Vector3 = a.pos + fa * float(pa.nose); var a2: Vector3 = a.pos - fa * (float(pa.len) - float(pa.nose)); var b1: Vector3 = b.pos + fb * float(pb.nose); var b2: Vector3 = b.pos - fb * (float(pb.len) - float(pb.nose))
			var wa: Vector3 = fa.cross(Vector3.UP) * float(pa.span) * 0.5; var wb: Vector3 = fb.cross(Vector3.UP) * float(pb.span) * 0.5
			var g := minf(seg_dist(a1, a2, b1, b2) - (float(pa.fus_d) + float(pb.fus_d)) * 0.5, minf(seg_dist(a1, a2, b.pos - wb, b.pos + wb) - float(pa.fus_d) * 0.5, seg_dist(b1, b2, a.pos - wa, a.pos + wa) - float(pb.fus_d) * 0.5))
			g = minf(g, seg_dist(a.pos - wa, a.pos + wa, b.pos - wb, b.pos + wb))
			if g < 0.3: hit("OVERLAP", a.callsign + b.callsign, "gap %.1f: %s || %s" % [g, d(a), d(b)])
