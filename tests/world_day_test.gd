extends RefCounted
## The same window view through the endless weather, for the eye: sky, light, wet ground, snow, fog, a front coming. Does nothing headless. Needs a display:
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=world_day --out=/tmp/x --begin=fog --season=autumn --hour=6 --step=2 --n=12
## Options: --seed=3, --view=yaw,pitch,fov, --at="6;7.5;30@185,20,75" (clock hours after midnight of the first day and if you like another view, instead of step and n), --airfield, --q=medium
func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	Settings.data["gfx/preset"] = a.get("q", "medium"); Settings.data["gfx/vsync"] = false; DirAccess.make_dir_recursive_absolute(a.out)
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var first := float(a.get("hour", "6"))
	Sim.reset({"endless": true, "minutes": 0.0, "dynamic_weather": true, "seed": int(a.get("seed", "3")), "weather": a.get("begin", "auto"), "season": a.get("season", "autumn"), "hour": first, "traffic": 0.1, "events": false}); Sim.running = false
	var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w); if a.has("airfield"): tree.root.add_child(load("res://airfield/airfield.gd").new())
	var cam := Camera3D.new(); tree.root.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current(); cam.position = Vector3(0, 81.7, 92)
	Game.set_state(Game.State.SHIFT)
	var at := []; if a.has("at"): for x in a.at.split(";"): at.append(x)
	else: for i in int(a.get("n", "12")): at.append(str(first + i * float(a.get("step", "2"))))
	var day0: int = Sim.day_no; var vp := tree.root.get_viewport(); var t := Time.get_ticks_msec()
	for i in at.size():
		var h := float(at[i].get_slice("@", 0)); var v: PackedStringArray = (at[i].get_slice("@", 1) if at[i].contains("@") else a.get("view", "-40,-5,70")).split(","); cam.rotation_degrees = Vector3(float(v[1]), -float(v[0]), 0); cam.fov = float(v[2])
		Sim.day_no = day0 + floori(h / 24.0); Sim.hour = fposmod(h, 24.0); Sim.date = Almanac.date(Sim.day_no); Sim.weather._snap(); w.set("_snap", true); vp.scaling_3d_scale = 0.12
		for k in int(a.get("warm", "12")): await tree.process_frame
		vp.scaling_3d_scale = 1.0; for k in 2: await tree.process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%02d.png" % [a.out, i]); var x: WeatherState = Sim.wx
		print("%02d  %s %s  %s, %.1f C / %.1f, wind %s, vis %.1f, ceiling %d, cover %.2f high %.2f, %s %.2f, wet %.2f, snow %.0f mm, %.2f inHg %s  (%d s)" % [i, Almanac.date_words(Sim.day_no, true), UiKit.clock(), Sim.weather.climate.system_at(Sim.now_h()).kind, x.temp_c, x.dew_c, x.wind_text(), x.vis_sm, x.ceiling_ft, x.cover, x.high, x.precip, x.precip_rate, x.wetness, x.snow_mm, x.altimeter, Sim.weather.tendency()[1], (Time.get_ticks_msec() - t) / 1000])
	return []
