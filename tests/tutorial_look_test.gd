extends RefCounted
## Pictures of the guided first shift as the player sees it (needs a display, skipped when headless). --out=DIR  --shots=select,order,send,watch,look,cross  --preset=low
func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var had: Dictionary = Settings.data.duplicate(true); Settings.data["game/help"] = "trainee"; Settings.data["game/tutorial_done"] = false
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	RenderingServer.render_loop_enabled = false; var main: Node3D = load("res://core/main.gd").new(); main.args = {} if a.get("mods", "all") == "all" else {"mods": a.mods}; tree.root.add_child(main); for i in 4: await tree.process_frame
	var menu = main.mods.menu; menu._launch(menu.SCENARIOS[0]); for i in 40: await tree.process_frame
	Sim.running = false; var tut = main.mods.hud.tutorial; var want: Array = Array(a.get("shots", "select,order,send,watch").split(",", false)); var b = tut.brain(); var since := 0.0; var was := ""
	while Sim.time < 500.0 and not want.is_empty() and is_instance_valid(tut):
		Sim.step(0.1); Radio._process(0.1); tut._process(0.1); b._process(0.1); var c: Dictionary = tut.card_now; if c.is_empty(): continue
		if str(c.kind) + str(c.get("t", "")) != was: was = str(c.kind) + str(c.get("t", "")); since = Sim.time
		if Sim.time - since < 3.0: continue
		var n: String = c.kind if c.kind != "select" or c.t != "CROSS" else "cross"
		if n in want:
			want.erase(n); for i in 30: await tree.process_frame
			Game.player.camera.make_current(); RenderingServer.render_loop_enabled = true
			for i in 6: await tree.process_frame
			await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/first_%s.png" % [a.get("out", "user://"), n]); print("SHOT ", n, " at ", Sim.time); RenderingServer.render_loop_enabled = false
		since = Sim.time
		match c.kind:
			"select": b.select_next()
			"order", "undo": b.type_key(KEY_BACKSPACE if c.key == "Backspace" else OS.find_keycode_from_string(c.key))
			"send": b.type_key(KEY_SPACE)
			"alone":
				if Game.selected != c.ac or b.ac != c.ac: Game.select(c.ac)
				elif b.cmd_of(c.t).is_empty(): b.pick(c.t)
				else: b.type_key(KEY_SPACE)
			"look": tut._learn("look")
			"lean": tut._learn("lean")
			"walk": tut._learn("walk")
	RenderingServer.render_loop_enabled = true; Settings.data = had; main.queue_free(); return want.map(func(n: String) -> String: return "no picture of " + n)
