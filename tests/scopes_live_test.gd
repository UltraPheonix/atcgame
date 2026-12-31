extends RefCounted
## Plays a shift through the command window alone: whatever it recommends is picked, checked and transmitted. Needs the real Sim and Radio.
var fails: Array = []
var tree: SceneTree
var rejected := {}
var seen := {}

func ok(cond: bool, what: String) -> void:
	if not cond and not fails.has(what): fails.append(what)

var ended := false

func run() -> Array:
	await _play()
	if not ended: fails.append("stopped before the end (script error?)")
	return fails

func _play() -> void:
	tree = Engine.get_main_loop(); await tree.process_frame
	var Fake: GDScript = load("res://ui/composer_fake.gd")
	Fake.force = false
	if Fake.sim_is_stub() or Fake.radio_is_stub(): print("skipped: simulation or radio is still a stub"); ended = true; return
	var mins := 40.0
	for a in OS.get_cmdline_user_args(): if a.begins_with("--minutes="): mins = float(a.substr(10))
	var level = Settings.get_v("game/help", "trainee"); Settings.set_v("game/help", "trainee", false)     # the level that fills every blank in: at the others the player chooses those words
	Game.start_shift({"seed": 11, "hour": 9.0, "weather": "fair", "traffic": 1.0, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}, "events": false, "dynamic_weather": false})
	Sim.running = false
	var c = load("res://ui/composer.gd").new(); tree.root.add_child(c); await tree.process_frame
	Bus.command_rejected.connect(func(a, cmd, why): var k := "%s: %s (%s)" % [cmd.get("t"), why, a.phase_name()]; rejected[k] = rejected.get(k, 0) + 1)
	var sent := 0; var next := {}; var t0 := Time.get_ticks_msec(); var opened := {}; var ui_ms := 0.0; var ui_n := 0; var t := 0.0
	while t < mins * 60.0 and Time.get_ticks_msec() - t0 < 170000:
		for k in 10: Sim.step(0.1)
		t += 1.0
		if int(t) % 3 != 0: continue
		for a: Aircraft in Sim.aircraft.duplicate():
			if not Game.is_player(a.controller) or Sim.time < next.get(a.id, 0.0) or a.phase == Aircraft.Phase.CRASHED: continue
			if c._replies.get(a.id, {}).get("wait", false) or Radio.queue_len(a.controller) > 0: continue # talks like a person: one thing at a time
			var ds: Array = Sim.available_commands(a, a.controller)
			for d in ds: # every control page once per phase, and the words for it
				var key := "%s/%s/%s" % [a.controller, a.phase_name(), d.t]
				if opened.has(key) or not d.enabled: continue
				opened[key] = true; Game.select(a); c.stack = []; c.close_editor(false); c.refresh(); c.pick(d.t)
				ok(not c.pending_cmd(d.t).is_empty(), "not added: " + key); ok(c.preview().length() > 3, "no words: " + key)
				if not d.params.is_empty(): ok(not c.slots(c.pending_cmd(d.t)).is_empty(), "no controls: " + key)
				for q in d.cmd: ok(c.pending_cmd(d.t).has(q), "lost %s in %s" % [q, key])
				if d.t in ["TAXI", "TAXI_GATE"]: ok(not c.pending_cmd(d.t).route.is_empty() and Airport.edges.has(c.pending_cmd(d.t).route[0] + ">" + c.pending_cmd(d.t).route[1]) if c.pending_cmd(d.t).route.size() > 1 else true, "bad route " + key)
				c.stack = []; c.close_editor(false)
			var prim: Array = ds.filter(func(d): return d.primary)
			if prim.is_empty(): continue
			var u0 := Time.get_ticks_usec()
			Game.select(a); c.stack = []; c.close_editor(false); c.refresh(); c.pick(prim[0].t)
			ui_ms += (Time.get_ticks_usec() - u0) / 1000.0; ui_n += 1
			if c.stack.is_empty(): ok(false, "primary %s could not be picked" % prim[0].t); continue
			c.transmit(); sent += 1; next[a.id] = Sim.time + 6.0; ok(c.stack.is_empty(), "transmit left %s" % prim[0].t)
			seen[prim[0].t] = seen.get(prim[0].t, 0) + 1
	print("%.0f min played, %d sent %s, landed %d, departed %d, go-arounds %d, %.2f ms per selection" % [t / 60.0, sent, seen, Sim.landed, Sim.departed, Sim.go_arounds, ui_ms / maxf(ui_n, 1)])
	print("rejected: ", rejected); print("opened: ", opened.size())
	ok(sent > 40, "only %d transmissions" % sent); ok(Sim.landed > 0 and Sim.departed > 0, "nobody landed or departed")
	var wait: int = c._replies.values().filter(func(r): return r.get("wait", false)).size(); ok(wait < 6, "%d still waiting for a reply" % wait)
	c.queue_free(); Game.select(null); Settings.set_v("game/help", level, false)
	ended = true
