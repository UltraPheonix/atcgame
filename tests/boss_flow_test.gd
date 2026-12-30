extends RefCounted
## How the traffic runs while the brain holds the reins, light and real, with nobody giving an order.
const Rig := preload("res://tests/boss_rig_test.gd")
func run() -> Array:
	var args := OS.get_cmdline_user_args(); var modes := ["light", "real"]; for a in args: if a.begins_with("--boss_only="): modes = [a.get_slice("=", 1)]
	for m in modes:
		var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "trust"}, m == "light")
		for k in 6:
			r.go(300.0); var ph := {}; for a: Aircraft in Sim.aircraft: ph[Aircraft.Phase.keys()[a.phase]] = ph.get(Aircraft.Phase.keys()[a.phase], 0) + 1
			print("%s %d min  rate %d eff %.0f possible %d  pending %d held %d  landed %d left %d  %s closed %s open %s  desks %s" % [m, (k + 1) * 5, b.runways.rate, b.runways.effective(), b.runways.possible(), Sim.traffic.pending.size(), b.w.held, Sim.landed, Sim.departed, ph, Sim.closed_runways, b.incidents.list.map(func(i): return i.kind), b.staff.desks().map(func(d): return "%s %.2f %s%s" % [d.pos, d.load, d.planes, "/%d" % d.waiting])])
		r.stop()
	return []
