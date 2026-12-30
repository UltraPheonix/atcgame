extends RefCounted
const Pace := preload("res://tests/life_pace_test.gd")
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var s := AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false)
	Game.start_shift({"seed": int(Pace.arg("seed", "35")), "day": Pace.arg("day", "works"), "minutes": 31.0, "traffic": 0.45, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.set_process(false)
	var tr: TrafficManager = Sim.traffic; print("rate ", tr.rate)
	var on := func(m): if Pace.arg("radio", "") != "" and str(m.get("pos")) in Pace.arg("radio", "").split(","): print("   %d %s %s %s: %s" % [int(Sim.time), m.pos, m.from, m.callsign, m.text])
	Bus.radio_message.connect(on)
	Bus.phase_changed.connect(func(a, o, p): if p in [Aircraft.Phase.GO_AROUND, Aircraft.Phase.LANDING_ROLL, Aircraft.Phase.CLIMB]: print("   %d %s %s %s" % [int(Sim.time), a.callsign, Aircraft.Phase.keys()[p], Sim.state_of(a).ga_reason]))
	while Sim.time < 1800.0:
		Sim.step(0.1); s.advance(0.1)
		if int(Sim.time * 10.0 + 0.5) % 600 == 0: print("%d stop %s backlog %.0f inbound %d pending %d next %.0f demand %.2f waiting %d parked %d" % [int(Sim.time), tr.flow_stop, tr._backlog(), tr._inbound(), tr.pending.size(), (tr.pending[0].spawn - Sim.time) if tr.pending.size() > 0 else -1.0, tr.demand(Sim.time), Sim.aircraft.filter(func(a): return a.phase == Aircraft.Phase.HOLD_SHORT).size(), Sim.aircraft.filter(func(a): return a.phase == Aircraft.Phase.PARKED).size()])
	if Pace.arg("rec","") != "": for r in s.record: print("   rec %d %s %s" % [int(r.t), r.who, r.text])
	s.free(); return []
