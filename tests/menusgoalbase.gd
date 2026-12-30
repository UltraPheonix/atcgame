extends RefCounted
## measuring: what a very good controller can reach. TWR is a player who sends what the supervisor suggests.
func go(runs: Array) -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	for r in runs:
		var staff := {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}; for p in r[2]: staff[p] = "PLAYER"
		Game.start_shift({"seed": r[1], "minutes": 6000.0, "traffic": r[0], "events": false, "dynamic_weather": false, "staffing": staff}); Sim.set_process(false)
		var g = preload("res://inquiry/goals.gd").new(); g.start({"seed": 1, "minutes": 30.0, "traffic": r[0]}); var next := {}; var calls := 0; Bus.phase_changed.connect(g.on_phase); var t0 := Time.get_ticks_msec()
		var brain := {"TAKEOFF": 0.0}; var w0 := {}
		while Sim.time < 1800.0:
			Sim.step(0.1)
			for p in r[2]:
				if Radio.busy(p) or Radio.queue_len(p) > 0 or Sim.time < next.get(p, 0.0): continue
				var s: Dictionary = Sim.ai.suggest(p); if s.is_empty(): continue
				Radio.transmit(p, s.ac, s.cmds); next[p] = Sim.time + 6.0; calls += 1
		Bus.phase_changed.disconnect(g.on_phase); w0 = {}
		for k in Sim.scoring.waits: w0[k] = "%d/%ds" % [Sim.scoring.waits[k][0], Sim.scoring.waits[k][2]]
		print("M traffic %.2f seed %d %s: %d landings in 20 min, %d movements in 30, %d calls, longest waits %s, go-arounds %d, %d s real" % [r[0], r[1], r[2], g._best_run, Sim.landed + Sim.departed, calls, w0, Sim.go_arounds, (Time.get_ticks_msec() - t0) / 1000])
	return []
