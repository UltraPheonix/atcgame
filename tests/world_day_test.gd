extends RefCounted
## The same window view through the endless weather, for the eye: sky, light, wet ground, snow, fog, a front coming. Needs a display:
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=world_day --out=/tmp/x --begin=fog --season=autumn --hour=6 --step=2 --n=12
## Options: --seed=3, --view=yaw,pitch,fov, --at="6;7.5;30@185,20,75" (clock hours after midnight of the first day and if you like another view, instead of step and n), --airfield, --q=medium,
##   --panels=radar_twr,weather (the same moments on these screens)
func run() -> Array:
	if DisplayServer.get_name() == "headless": return await _smooth()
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
		for id in str(a.get("panels", "")).split(",", false): await _screen(tree, id, "%s/%02d_%s.png" % [a.out, i, id])
	return []

func _screen(tree: SceneTree, id: String, file: String) -> void:
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(v); v.add_child(PanelScreen.make_content(id)); for k in 8: await tree.process_frame
	await RenderingServer.frame_post_draw; v.get_texture().get_image().save_png(file); v.queue_free()

## Headless: two and a half days at eight times the speed. No number that the sky, the light and the ground are made of may jump from one second to the next.
func _smooth() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var out := []; var most := {}; var where := {}
	for q in [["fog", "autumn", 14, 40.0], ["snow", "winter", 5, 20.0], ["storm", "summer", 3, 14.0]]:
		Sim.reset({"endless": true, "minutes": 0.0, "dynamic_weather": true, "seed": q[2], "weather": q[0], "season": q[1], "hour": 5.0, "day_speed": 8.0, "traffic": 0.0, "events": false, "ai": false}); Sim.running = false
		var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w); w.set_process(false); Game.set_state(Game.State.SHIFT); w.set("_snap", true); w._process(0.0); var was := {}
		for i in int(q[3] * 3600.0 / 8.0):
			Sim._tick(1.0); Sim.weather.step(1.0); w._process(1.0); if w.flash > 0.0: w.flash = 0.0
			var s: Dictionary = w.state; var m: ShaderMaterial = w.sky_mat; var walls := 0.0; for v in m.get_shader_parameter("walls"): walls += v.z * v.w
			var now := {"night": w.night, "cover": s.cover, "stratus": s.stratus, "wetness": s.wetness, "snow": s.snow, "high": s.high, "rain": s.rain, "visibility": log(s.vis_m) * 0.5, "sun": w.sun.light_energy * float(w.sun.visible) / 4.0, "moon": w.moon.light_energy * float(w.moon.visible) / 0.34, "haze": log(maxf(s.haze.y, 0.001)) * 0.5,
				"sky from above": log(maxf(m.get_shader_parameter("amb_top").y, 0.001)) * 0.5, "ground haze": s.fog_top / 520.0, "windows": s.window_light, "walls": walls, "bow": s.bow, "stars": m.get_shader_parameter("star_vis"), "wind": s.wind_ms / 15.0}
			for k in now: if was.has(k) and absf(now[k] - was[k]) > most.get(k, 0.0): most[k] = absf(now[k] - was[k]); where[k] = "%s %s, %s" % [q[0], UiKit.clock(), Sim.weather.climate.system_at(Sim.now_h()).kind]
			was = now
		w.queue_free(); await tree.process_frame
	print("  the biggest steps within one real second at 8 times the speed (1 = from nothing to everything):")
	for k in most: print("  %-15s %.3f  %s" % [k, most[k], where[k]]); if most[k] > 0.12: out.append("%s jumps by %.2f in a second (%s)" % [k, most[k], where[k]])
	Game.set_state(Game.State.MENU); return out
