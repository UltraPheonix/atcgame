extends RefCounted
## Runs a real busy shift and asks the book about every instruction on offer: its own right answers must pass and be speakable at any moment.
func run() -> Array:
	var f := []; var seen := {}; var checked := 0
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	var cfg: Dictionary = Game.DEFAULT_CONFIG.duplicate(true); cfg["traffic"] = 1.0; cfg["seed"] = 11
	Sim.reset(cfg); Sim.running = true
	var t0 := Time.get_ticks_msec(); var next := 0.0
	while Sim.time < 2400.0 and Time.get_ticks_msec() - t0 < 40000:
		Sim.step(0.1)
		if Sim.time < next: continue
		next = Sim.time + 15.0
		for a in Sim.aircraft:
			for pos in Airport.POSITIONS:
				if a.controller != pos: continue
				for d in Sim.available_commands(a, pos):
					var c: Dictionary = InstructionBook.complete(d.cmd, a, pos); var key := "%s" % d.t
					if d.enabled: seen[key] = seen.get(key, 0) + 1
					else: continue
					checked += 1
					for i in InstructionBook.check(c, a, pos):
						var m := "%s %s:%s" % [d.t, i.key, i.level]
						if not seen.has("!" + m): seen["!" + m] = true; f.append("%s marked %s although it is the book's own answer (given %s, right %s, %s)" % [d.t, i.key + " " + i.level, i.given, i.right, "%s at %s, %s" % [a.phase_name(), a.pos.round(), c]])
					var s: Dictionary = Phraseology.render("{cs}, " + InstructionBook.phrase(c, a, pos), a)
					if s.spoken.contains("{") or s.text.contains("[[") or s.text.contains(", ,"): f.append("%s: broken words: %s" % [d.t, s.text])
	print("  live: %d instructions checked over %.0f simulated minutes, %d aircraft now, %s" % [checked, Sim.time / 60.0, Sim.aircraft.size(), seen.keys().filter(func(k): return not k.begins_with("!"))])
	if checked < 200: f.append("too few instructions seen to say anything: %d" % checked)
	Sim.running = false
	return f.slice(0, 20)
