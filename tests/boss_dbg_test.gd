extends RefCounted
const Rig := preload("res://tests/boss_rig_test.gd")
func run() -> Array:
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "urgent"}); r.go(60.0)
	for k in ["low_fuel", "gear_stuck", "smoke_cabin", "engine_fail", "bird_strike"]:
		var i := b.incidents.start(k); if i.is_empty(): print("cannot ", k); continue
		for q in 14:
			r.go(60.0); var a: Aircraft = Sim.by_id(i.ref.ac_id); print(k, " ", q + 1, " min ", i.status, " st ", i.stage, " landed ", i._landed, " ", (Aircraft.Phase.keys()[a.phase] + " left %.0f emergency '%s' ctl %s" % [a.tags.get("left", -9.0), a.emergency, a.controller]) if a != null else "gone", " closed ", Sim.closed_runways.keys())
			if i.state == "closed": print(i.outcome); break
	r.stop(); return []
