extends RefCounted
## A picture desk for everything outside the windows: starts the real game once, then takes requests from a file and writes stills. Does nothing headless.
##   godot --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=apron_live --box=/dir --mods=world,airfield,aircraft,tower [--warp=300] [--shots=FILE]
## /dir/req (or FILE, then it ends): one item a line: name|hour|weather|x/y/z>x/y/z@fov (metres relative to the tower) or name|hour|weather|seat:TWR ; "quit" ends it.
## Changed shaders, and scripts of the lines "reload|res://...", are taken over between two requests.
var tree: SceneTree
var stamps := {}
var main: Node3D

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("box"): return []
	var box: String = a.box; tree = Engine.get_main_loop(); await tree.process_frame
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; Settings.data["gfx/fullscreen"] = false
	RenderingServer.render_loop_enabled = false
	main = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower")}
	var h := float(a.get("hour", "10")); tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": int(a.get("seed", "7")), "hour": h, "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": float(a.get("traffic", "0.7"))})
	for p in Game.staffing: Game.staffing[p] = "AI"
	Bus.staffing_changed.emit()
	for i in int(float(a.get("warp", "200")) * 10.0): Sim.step(0.1)
	Sim.running = false; var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); cam.make_current()
	for i in int(a.get("wait", "30")): await tree.process_frame
	_changed(); print("READY ", Time.get_ticks_msec() / 1000.0); var last := ""; var once: String = a.get("shots", "")
	while true:
		var txt := ""
		if once != "": txt = FileAccess.get_file_as_string(once)
		else:
			OS.delay_msec(150); await tree.process_frame
			if not FileAccess.file_exists(box + "/req"): continue
			txt = FileAccess.get_file_as_string(box + "/req"); DirAccess.remove_absolute(box + "/req")
			if txt.strip_edges() == "quit": break
		_changed(); RenderingServer.render_loop_enabled = true
		for line in txt.split("\n", false):
			var p := line.split("|"); var t0 := Time.get_ticks_msec()
			if p[0] == "run": for i in int(float(p[1]) * 10.0): Sim.step(0.1); await tree.process_frame; continue
			if p.size() < 4: continue
			var key := p[1] + p[2]; Sim.hour = float(p[1])
			if key != last:
				Sim.wx = WeatherState.from_preset(p[2]); if Game.world != null: Game.world.set("_snap", true)
				Bus.weather_changed.emit(Sim.wx)
			if p[3].contains(":"): cam.fov = 60.0; cam.global_transform = Game.tower.seat_transform(StringName(p[3].get_slice(":", 1)), p[3].begins_with("sit"))
			else:
				var q: PackedStringArray = p[3].replace("@", ">").split(">"); var v := []
				for k in 2: var c := q[k].split_floats("/"); v.append(Vector3(c[0], c[1], c[2]))
				cam.fov = float(q[2]) if q.size() > 2 else 60.0; cam.global_position = v[0] + Airport.TOWER_POS; cam.look_at(v[1] + Airport.TOWER_POS)
			if key != last:
				last = key; tree.root.scaling_3d_scale = 0.15; for i in 14: await tree.process_frame; cam.make_current()
				var af: Node = main.mods.get("airfield"); if af != null: af._update_lighting(); af.lights.snap()
				tree.root.scaling_3d_scale = 1.0
			for i in (int(p[4]) if p.size() > 4 else 3): await tree.process_frame; cam.make_current()
			await RenderingServer.frame_post_draw
			tree.root.get_texture().get_image().save_png("%s/%s.png" % [box, p[0]])
			print("SHOT ", p[0], " s=", (Time.get_ticks_msec() - t0) / 1000.0, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false; FileAccess.open(box + "/done", FileAccess.WRITE).close()
		if once != "": break
	RenderingServer.render_loop_enabled = true; main.queue_free(); return []

func _changed() -> void:
	for dir in ["world", "airfield", "aircraft", "vehicles"]:
		for f in DirAccess.get_files_at("res://" + dir):
			if not f.get_extension() in ["gdshader", "gdshaderinc"]: continue
			var path: String = "res://%s/%s" % [dir, f]; var m := FileAccess.get_modified_time(path); var old: int = stamps.get(path, 0); stamps[path] = m
			if old != 0 and old != m: print("RELOAD ", path); load(path).code = FileAccess.get_file_as_string(path)
