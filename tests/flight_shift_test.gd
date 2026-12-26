extends RefCounted
## Whole shifts with every position worked by the AI controllers and the real traffic, weather and radio modules (whatever of them exists).
## args: --shift_minutes=40 --shift_only=0 --shift_events=1 --shift_watch=CALLSIGN,CALLSIGN (prints what those aircraft on the ground wait for)
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

func _arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="): return a.get_slice("=", 1)
	return d

func run() -> Array:
	var out := []
	var minutes := float(_arg("shift_minutes", "40")); var only := int(_arg("shift_only", "-1")); var i := -1
	for c in [{"flow": "WEST", "weather": "fair", "traffic": 0.6, "seed": 11}, {"flow": "EAST", "weather": "clear", "traffic": 0.9, "seed": 23}, {"flow": "WEST", "weather": "rain", "traffic": 0.8, "seed": 37}, {"flow": "EAST", "weather": "storm", "traffic": 0.7, "seed": 41}, {"flow": "WEST", "weather": "fog", "traffic": 1.0, "seed": 53}]:
		i += 1
		if only >= 0 and i != only: continue
		out.append_array(shift(c, minutes))
	return out

func shift(c: Dictionary, minutes: float) -> Array:
	var k := Kit.new()
	c.merge({"modules": true, "radio": true, "events": _arg("shift_events", "0") == "1", "dynamic_weather": _arg("shift_events", "0") == "1"})
	Kit.fresh(c)
	for p in Game.staffing: Game.staffing[p] = "AI"
	if Sim.ai == null or Sim.traffic == null: print("  shift: AI or traffic module missing, skipped"); return []
	var t0 := Time.get_ticks_msec(); var ga := {}; var pk := 0; var stuck := {}; var worst := {}; var unable := {}
	var on_phase := func(a, _o, p):
		if p == P.GO_AROUND: ga[a.callsign] = Sim.state_of(a).ga_reason
		if p == P.CRASHED: k.bad("%s crashed at %s in phase %s (t=%.0f)" % [a.callsign, a.pos, _o, Sim.time])
	var on_no := func(a, cm, why):
		var s := "%s: %s" % [cm.t, why]; unable[s] = unable.get(s, 0) + 1
		if _arg("shift_trace", "") == "1": print("   %5.0f %s refuses %s: %s (%s %s)" % [Sim.time, a.callsign, cm, why, a.phase_name(), a.pos.round()])
	var on_alert := func(al):
		if al.level != "alert" and al.kind != "low altitude": return
		var d := []
		for a in al.ac: d.append("%s %s %s %d ft (goal %d) %d kt trk %d at (%.1f, %.1f) nm" % [a.callsign, a.phase_name(), a.controller, a.alt(), a.asg_alt, a.ias, a.track, a.pos.x / 1852.0, -a.pos.z / 1852.0] + " lat %d hdg %d fix %s app %s mva %d" % [Sim.state_of(a).lat, a.asg_heading, a.direct_fix, a.approach_runway, Sim.nav.min_altitude(a.pos)])
		print("    alert %5.0f s %s: " % [Sim.time, al.kind], d)
	Bus.alert_raised.connect(on_alert)
	Bus.phase_changed.connect(on_phase); Bus.command_rejected.connect(on_no)
	var watch := _arg("shift_watch", "").split(",", false)
	while Sim.time < minutes * 60.0:
		if not watch.is_empty() and int(Sim.time * 10) % 200 == 0:
			for a: Aircraft in Sim.aircraft:
				if not a.callsign in watch or not a.on_ground or a.phase in [P.PARKED, P.ARRIVED]: continue
				var q = Sim.state_of(a)
				print("   %5.0f %s %s (%.0f %.0f) h%.0f %.1f kt %s lim %s %.0f, %s %.0f by %s, pull %.0f via %s" % [Sim.time, a.callsign, a.phase_name(), a.pos.x, a.pos.z, a.heading, a.gs, a.request, q.limit_kind, q.limit - q.s, q.block_why, q.block_s - q.s, Sim.by_id(q.block_by).callsign if Sim.by_id(q.block_by) else "-", q.pull_to, Airport.route_names(a.taxi_nodes)])
		k.step(); pk = maxi(pk, Sim.aircraft.size())
		if Sim.crashed: break
		if int(Sim.time * 10) % 20 == 0:
			for a: Aircraft in Sim.aircraft:
				if a.request == &"STUCK": stuck[a.callsign] = true
				var st = Sim.state_of(a)
				if a.on_ground and not a.phase in [P.PARKED, P.ARRIVED, P.PUSHBACK] and st.v == 0.0 and st.stopped_t > worst.get(a.callsign, [0.0])[0]: worst[a.callsign] = [roundf(st.stopped_t), a.phase_name(), a.pos.round(), st.limit_kind, st.block_why, a.request, a.controller]
	Bus.alert_raised.disconnect(on_alert); Bus.phase_changed.disconnect(on_phase); Bus.command_rejected.disconnect(on_no)
	var slow := []
	for w in worst:
		if worst[w][0] > 240.0: slow.append([w, worst[w]])
	print("  %s %s traffic %.1f: %.0f min, %d departed, %d landed, peak %d aircraft, go-arounds %s, stuck %s (%.0f s real)" % [c.flow, c.weather, c.traffic, Sim.time / 60.0, Sim.departed, Sim.landed, pk, ga, stuck.keys(), (Time.get_ticks_msec() - t0) / 1000.0])
	print("    refused: %s" % unable)
	for l in Sim.separation.losses: print("    loss %5.0f s %s %d: %s" % [l.time, l.kind, l.severity, l.text])
	for s in slow: print("    long stop: ", s)
	if Sim.landed < minutes * 0.2: k.bad("only %d landings" % Sim.landed)
	if Sim.departed < minutes * 0.2: k.bad("only %d departures" % Sim.departed)
	return k.fails.map(func(f): return "%s %s: %s" % [c.flow, c.weather, f])
