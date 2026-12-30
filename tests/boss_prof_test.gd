extends RefCounted
const Rig := preload("res://tests/boss_rig_test.gd")
func run() -> Array:
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "trust"}); r.go(600.0); var n := {}
	var m := func(k: String, f: Callable): var t := Time.get_ticks_usec(); f.call(); n[k] = n.get(k, 0) + Time.get_ticks_usec() - t
	for k in 1200:
		m.call("planes", func(): r._planes(0.5)); m.call("works", func(): r.works.step(0.5)); m.call("bld", func(): r.bld.step(0.5)); m.call("up", func(): r.up.step(0.5))
		var d := 0.5; b.time += d; b._fx.clear()
		m.call("staff", func(): b.staff.tick(d)); m.call("inc", func(): b.incidents.tick(d)); m.call("work", func(): b.upkeep.work(d))
		if k % 2 == 0: m.call("quiet", func(): b.w.quiet()); m.call("count", func(): b.w.desk_count()); m.call("flow", func(): b.w.flow(1.0)); m.call("rwy", func(): b.runways.tick(1.0)); m.call("day", func(): b.day.tick(1.0)); m.call("phones", func(): b.phones.tick(1.0)); m.call("ask", func(): b._ask(1.0)); m.call("dir", func(): b.director.tick(1.0)); m.call("bot", func(): b.bot.tick(1.0))
		if k % 10 == 0: m.call("gates", func(): b.gates.tick(5.0)); m.call("plan", func(): b.gates.plan()); m.call("upk", func(): b.upkeep.tick(5.0)); m.call("plants", func(): b.plants.step(5.0)); m.call("watch", func(): b.director.watch())
		if k % 20 == 0: m.call("sample", func(): b.systems.sample()); m.call("refresh", func(): b.gates.refresh())
	var ks := n.keys(); ks.sort_custom(func(x, y): return n[x] > n[y]); for k in ks: print("%-9s %6.1f ms per simulated minute  (%.4f ms per 0.1 s)" % [k, n[k] / 1000.0 / 10.0, n[k] / 1000.0 / 6000.0])
	r.stop(); return []
