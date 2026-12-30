extends RefCounted
## A picture desk that stays open: loads the outside once, then takes requests from a file, reloads changed shaders and pictures, and writes stills. Does nothing headless.
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=outside_live --box=/dir [--planes] [--q=high]
## The request /dir/req holds one item a line: name|hour|weather|x,y,z|yaw,pitch,fov ; the pictures land in /dir/name.png and then /dir/done appears. "quit" ends it.
var tree: SceneTree
var stamps := {}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("box"): return []
	var box: String = a.box
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; Settings.data["gfx/fullscreen"] = false
	tree = Engine.get_main_loop(); await tree.process_frame
	Game.config = Game.DEFAULT_CONFIG.duplicate(true)
	var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w); Game.world = w
	if not a.has("bare"): tree.root.add_child(load("res://airfield/airfield.gd").new())
	if a.has("planes"): load("res://core/mock_traffic.gd").populate(); tree.root.add_child(load("res://aircraft/aircraft_layer.gd").new())
	var cam := Camera3D.new(); tree.root.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current()
	Game.set_state(Game.State.SHIFT); Sim.running = false
	var vp := tree.root.get_viewport(); vp.msaa_3d = Viewport.MSAA_DISABLED
	_changed(); var last := ""; print("READY"); FileAccess.open(box + "/done", FileAccess.WRITE).close()
	RenderingServer.render_loop_enabled = false
	while true:
		OS.delay_msec(150); await tree.process_frame
		if not FileAccess.file_exists(box + "/req"): continue
		var txt := FileAccess.get_file_as_string(box + "/req"); DirAccess.remove_absolute(box + "/req")
		if txt.strip_edges() == "quit": break
		var fresh := _changed(); RenderingServer.render_loop_enabled = true
		for line in txt.split("\n", false):
			var p := line.split("|"); var t0 := Time.get_ticks_msec()
			if p[0] == "set": RenderingServer.global_shader_parameter_set(p[1], str_to_var(p[2])); continue
			var e := p[3].split_floats(","); var v := p[4].split_floats(",")
			cam.position = Vector3(e[0], e[1], e[2]); cam.rotation_degrees = Vector3(v[1], -v[0], 0); cam.fov = v[2]
			Sim.hour = float(p[1]); Sim.wx = WeatherState.from_preset(p[2]); var key := p[1] + p[2]
			if key != last or fresh:
				w.set("_snap", true); vp.scaling_3d_scale = 0.12; Bus.weather_changed.emit(Sim.wx); _lamps()
				for k in (13 if key != last else 3): await tree.process_frame
				vp.scaling_3d_scale = 1.0; last = key; fresh = false
			for k in (int(p[5]) if p.size() > 5 else 2): await tree.process_frame
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s/%s.png" % [box, p[0]])
			print("SHOT ", p[0], " s=", (Time.get_ticks_msec() - t0) / 1000.0, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false; FileAccess.open(box + "/done", FileAccess.WRITE).close()
	return []

func _lamps() -> void:
	await tree.process_frame
	for n in tree.root.get_children():
		if "lights" in n and n.has_method("_update_lighting"): n._update_lighting(); n.lights.snap()

## Takes over shaders and pictures that changed on disk since the last look.
func _changed() -> bool:
	var hit := false
	for dir in ["world", "airfield", "aircraft", "assets/world", "assets/airfield"]:
		for f in DirAccess.get_files_at("res://" + dir):
			var x := f.get_extension()
			if not x in ["gdshader", "gdshaderinc", "png"]: continue
			var path: String = "res://%s/%s" % [dir, f]; var m := FileAccess.get_modified_time(path); var old: int = stamps.get(path, 0); stamps[path] = m
			if old == 0 or old == m: continue
			hit = true; print("RELOAD ", path)
			if x == "png":
				var img := Image.load_from_file(ProjectSettings.globalize_path(path)); img.generate_mipmaps(); var nt := ImageTexture.create_from_image(img); RenderingServer.texture_replace(load(path).get_rid(), nt.get_rid()); set_meta(path.md5_text(), nt)
			else: load(path).code = FileAccess.get_file_as_string(path)
	return hit
