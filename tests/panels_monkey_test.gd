extends RefCounted
## Somebody hammers every console panel at random while a busy shift with emergencies runs. Script errors show up in the output;
## afterwards the panels must still agree with the simulation.
const IDS := ["strips_del", "strips_gnd", "strips_twr", "strips_app", "delivery", "voice_twr", "atis", "lighting", "runway_config", "emergency", "staffing"]

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); var fails := []; var rng := RandomNumberGenerator.new(); rng.seed = 11; await tree.process_frame
	var cfg := {"seed": 11, "hour": 17.0, "weather": "storm", "traffic": 1.0, "minutes": 60.0, "events": true, "dynamic_weather": true, "staffing": {&"DEL": "PLAYER", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}
	Game.start_shift(cfg); var open := []
	for id in IDS:
		var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); open.append([id, c, v])
	var clicks := 0; var ended := 0
	for round in 260:
		for i in 25: Sim.step(0.1); Radio._process(0.1)
		for q in open:
			var p := Vector2(rng.randf() * q[2].size.x, rng.randf() * q[2].size.y); var b := 1 if rng.randf() < 0.85 else (2 if rng.randf() < 0.5 else 5)
			var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; q[2].push_input(m, true)
			for down in [true, false]:
				var e := InputEventMouseButton.new(); e.button_index = b; e.position = p; e.global_position = p; e.pressed = down; q[2].push_input(e, true)
				if down and rng.randf() < 0.3: # sometimes a drag
					p += Vector2(rng.randf_range(-90, 90), rng.randf_range(-160, 160)); m = InputEventMouseMotion.new(); m.position = p; m.global_position = p; m.relative = Vector2(20, 60); m.button_mask = MOUSE_BUTTON_MASK_LEFT; q[2].push_input(m, true)
			clicks += 1
		await tree.process_frame
		if Game.state != Game.State.SHIFT: ended += 1; Game.start_shift(cfg)
	for i in 30: await tree.process_frame
	for q in open:
		if not q[0].begins_with("strips"): continue
		var c = q[1]; c.tick(0.1)
		var want: int = Sim.aircraft.filter(func(a): return StripLogic.bay_of(a, c.position_id) != "" or a.emergency != "" and a.controller != c.position_id and a.phase != Aircraft.Phase.ARRIVED).size() + c.bay("soon").list.size()
		if c.strips.size() != want: fails.append("%s shows %d strips, %d expected" % [q[0], c.strips.size(), want])
		var listed := 0
		for b in c.bays: listed += b.list.size()
		if listed != c.strips.size(): fails.append("%s: %d strips lie in bays, %d exist" % [q[0], listed, c.strips.size()])
	print("%d clicks, shift ended %d times, %d aircraft at the end" % [clicks, ended, Sim.aircraft.size()])
	for q in open: q[2].queue_free()
	return fails
