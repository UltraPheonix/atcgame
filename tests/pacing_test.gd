extends RefCounted
## Measures how a shift feels: decisions a minute at the player's desks and the longest quiet spell. The AI plays every desk, so every one of its calls is one a player would have to make.
## --desks=TWR,GND --minutes=20 --seed=3 --help=controller   (--traffic=0.5 instead of --desks measures the plain, unshaped traffic)
func run() -> Array:
	var a := {"traffic": "", "minutes": "20", "seed": "3", "desks": "TWR", "help": "controller", "events": "0"}
	for x in OS.get_cmdline_user_args():
		var kv := x.trim_prefix("--").split("=")
		if a.has(kv[0]) and kv.size() == 2: a[kv[0]] = kv[1]
	var desks: Array = Array(a.desks.split(",")).map(func(d): return StringName(d)); var calls := []
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	var on_msg := func(m):
		if m.get("from") == "ATC" and StringName(m.pos) in desks: calls.append(Sim.time)
	Bus.radio_message.connect(on_msg)
	var cfg: Dictionary = Game.DEFAULT_CONFIG.duplicate(true); var mins := float(a.minutes)
	cfg.merge({"seed": int(a.seed), "minutes": mins, "events": a.events == "1", "dynamic_weather": false}, true)
	if a.traffic == "": cfg.merge({"shaped": true, "desks": desks, "help": a.help}, true)
	else: cfg.traffic = float(a.traffic)
	Sim.reset(cfg); Sim.running = true
	var t0 := Time.get_ticks_msec()
	while Sim.time < mins * 60.0 and Time.get_ticks_msec() - t0 < 62000: Sim.step(0.1)
	var gap := 0.0; var last := 0.0; var at := 0.0; var n_gaps := 0
	for t in calls + [Sim.time]:
		if t - last > gap: gap = t - last; at = last
		n_gaps += int(t - last > 45.0); last = t
	var third := []; var q := int(ceilf(mins / 2.0))
	for i in q: third.append(calls.filter(func(t): return t >= i * 120.0 and t < (i + 1) * 120.0).size() * 0.5)
	print("PACE %-16s seed %s: %.1f calls a minute, %d planes, quiet spells over 45 s: %d, longest %d s at minute %.0f, per minute through the shift %s, conflicts %d%s" % ["+".join(desks) if a.traffic == "" else a.desks + " plain " + a.traffic, a.seed, calls.size() / (Sim.time / 60.0), Sim.departed + Sim.landed, n_gaps, roundi(gap), at / 60.0, third, Sim.scoring.traffic.losses + Sim.scoring.traffic.incursions if Sim.scoring else -1, "" if Sim.time >= mins * 60.0 - 1.0 else " (stopped early at %.0f min)" % (Sim.time / 60.0)])
	Bus.radio_message.disconnect(on_msg); Sim.running = false
	return []
