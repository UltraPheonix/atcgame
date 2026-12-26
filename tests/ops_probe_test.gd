extends RefCounted
## Development probe: prints radio traffic of one position, or the state of named aircraft at a time.
## --pos=APP --from=600 --until=900  |  --ac=VTX901,23 --until=1500  |  --event=engine --at=145
func run() -> Array:
	if not Array(OS.get_cmdline_user_args()).any(func(x): return x.begins_with("--ac=") or x.begins_with("--pos=")): return []    # nothing asked: not a test
	var o := {"pos": "", "from": 0.0, "until": 600.0, "ac": "", "seed": 1, "traffic": 0.6, "flow": "WEST", "every": 60.0, "event": "", "at": 0.0}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="): var kv := a.substr(2).split("=", true, 1); o[kv[0]] = kv[1]
	Game.start_shift({"seed": int(o.seed), "hour": 9.0, "weather": "fair", "traffic": float(o.traffic), "minutes": 6000.0, "flow": o.flow, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	Sim.set_process(false)
	Bus.radio_message.connect(func(m): if Sim.time >= float(o.from) and String(m.pos) == o.pos: print("  %6.1f %4.1fs %-5s %s" % [Sim.time, m.dur, m.from, m.text]))
	var nx := float(o.from)
	Bus.alert_raised.connect(func(l): if Sim.time >= float(o.from): print("  %6.1f ALERT %s %s" % [Sim.time, l.kind, l.text]))
	while Sim.time < float(o.until):
		Sim.step(0.1)
		if o.event != "" and Sim.time >= float(o.at) and Sim.events.trigger(o.event): print("  %6.1f EVENT %s" % [Sim.time, Sim.events.current.text]); o.event = ""
		if o.ac != "" and Sim.time >= nx:
			nx += float(o.every)
			for c in o.ac.split(","):
				var a: Aircraft = Sim.by_id(int(c)) if c.is_valid_int() else Sim.find(c)
				if a == null: continue
				var st = Sim.state_of(a)
				print("  %6.0f %-8s %s %s req %s (%.0f,%.0f) hdg %.0f v %.1f hold %s luaw %s to %s | on %s stop %s lim %.0f s %.0f block %s by %d gw '%s' nodes %s hs %s" % [Sim.time, a.callsign, a.phase_name(), a.controller, a.request, a.pos.x, a.pos.z, a.heading, st.v, a.holding, a.luaw, a.cleared_takeoff, st.on_rwy, st.limit_kind, st.limit, st.s, st.block_why, st.block_by, a.give_way_to, a.taxi_nodes.slice(0, 6), a.hold_short])
	return []
