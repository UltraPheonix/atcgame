extends "res://tests/play_tower_test.gd"
## A dark evening: the town goes dark twice, and the second time the generator does not start. The player at Tower uses the standby radio
## and does what the book says.

func run() -> Array:
	await open({"weather": arg("play_wx", "overcast"), "hour": 20.5, "seed": int(arg("play_seed", "23")), "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}})
	var end := minutes * 60.0
	play(end * 0.15); check(s.trouble.trigger("power_cut"), "no power cut"); play(3.0); print("  dark: ", s.b.board, " radio ", Radio.out_of_order(&"TWR"))
	play(30.0); check(s.b.board.ESS and Radio.out_of_order(&"TWR") == "", "the generator has not taken over after 33 s: %s" % [s.b.board])
	play(end * 0.35); check(s.trouble.get_running("power_cut").is_empty(), "the town stays dark"); check(s.b.board.MAIN and not s.b.on_gen, "the tower is not back on the mains")
	for i in 60: if s.trouble.large_running(): play(10.0)          # never two large troubles at once
	check(s.trouble.trigger("power_cut_gen_fails"), "no second power cut"); play(20.0); check(not s.b.board.ESS, "the generator started")
	print("  second: ", s.b.board, " radio ", Radio.out_of_order(&"TWR"))
	play(40.0); s.b.reset_gen(); play(30.0); check(s.b.board.ESS, "Reset does not bring the generator: %s" % s.b.gen)
	play(maxf(end - Sim.time, 0.0)); judge("power", {"landed": 6, "departed": 6}); check(s.b.board.MAIN and s.b.board.ESS and s.b.board.UPS and not s.b.on_gen, "the tower is not whole again: %s" % [s.b.board])
	check(s.b.shed.is_empty() and s.b.alarms.values().all(func(a): return a.level == "caution"), "left over: %s %s" % [s.b.shed, s.b.alarms]); return await close()
