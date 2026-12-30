extends "res://tests/play_tower_test.gd"
## The first hour of a day that begins in the dark tower: everything is switched on by hand, then the traffic comes.

func run() -> Array:
	await open({"weather": arg("play_wx", "clear"), "hour": 5.4, "seed": int(arg("play_seed", "24")), "cold_start": true, "minutes": 60.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}})
	go(1.0); check(u.quiet(), "it is not dark"); power(); computers(); radios(); weather(); radar(); lights(); go(5.0); beams(); checks(); check(u.missing().is_empty(), "still missing: %s" % [u.missing()]); put("open"); check(u.is_open, "it does not open: %s" % [toasts])
	var t0 := Sim.time; print("  open after %d s" % int(t0)); told.clear(); play(minutes * 60.0 - 5.0); judge("dark", {"landed": 7, "departed": 7})
	check(absf(float(Sim.cfg.minutes) * 60.0 - t0 - 3600.0) < 60.0, "the shift lost its time in the dark: %s" % Sim.cfg.minutes); return await close()
