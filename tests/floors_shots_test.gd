extends RefCounted
## Pictures of the floors below the cab (needs a display, skipped when headless):
##   xvfb-run godot ... res://tests/runner.tscn -- --suite=floors_shots --out=DIR --shots=9:-2/1.7/3>0/1.2/-6@75,focus:mon_net,seat:MON_NET --hour=13
## A shot is LEVEL:from>to@fov with positions measured from the floor of that level, "focus:PANEL", "sit:SEAT" or "ext:from>to@fov" from the foot of the tower node.
func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}; var bad := []
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	if a.has("q"): Settings.data["gfx/preset"] = a.q
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,panels,systems,interior,floors,player")}
	Sim.hour = float(a.get("hour", "13")); Sim.wx = WeatherState.from_preset(a.get("wx", "fair"))
	RenderingServer.render_loop_enabled = false
	tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": float(a.get("hour", "13")), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.8})
	Sim.warp(float(a.get("warp", "400"))) if Sim.has_method("warp") else null
	var fl: Node = main.mods.get("floors"); if fl == null: return ["no floors module"]
	var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam)
	for i in int(a.get("wait", "30")): await tree.process_frame
	if a.has("light"):          # needs far less memory: small shadow maps, no smoothing of edges
		RenderingServer.directional_shadow_atlas_set_size(2048, true); tree.root.positional_shadow_atlas_size = 1024; tree.root.msaa_3d = Viewport.MSAA_DISABLED; tree.root.use_taa = false; tree.root.scaling_3d_scale = 1.0
	for n: String in a.get("shots", "").split(",", false):
		var k: String = n.get_slice(":", 0); var r: String = n.substr(k.length() + 1); var l: StringName = &"12"; cam.fov = 72.0
		if k == "focus" or k == "sit":
			for q in FloorLayout.F: if FloorLayout.F[q].PANELS.has(r) or FloorLayout.F[q].SEATS.has(r): l = fl.FILES.find_key(q)
			fl.go(l); await tree.process_frame; await tree.process_frame
			if k == "sit": cam.global_transform = Game.tower.seat_transform(StringName(r), true)
			else: cam.fov = 60.0; cam.global_transform = Game.tower.panels[r].focus_transform(60.0, 16.0 / 9.0)
		else:
			var q: PackedStringArray = r.replace("@", ">").split(">"); var v: Array[Vector3] = []
			for i in 2: var c := q[i].split_floats("/"); v.append(Vector3(c[0], c[1], c[2]))
			if q.size() > 2: cam.fov = float(q[2])
			var up := 0.0
			if k == "ext": fl.go(&"12")
			else: l = StringName(k); fl.go(l); up = fl.FLOOR[l]
			cam.global_position = v[0] + Airport.TOWER_POS + Vector3(0, up, 0); cam.look_at(v[1] + Airport.TOWER_POS + Vector3(0, up, 0))
		if Game.player != null: Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0); Game.player.set_physics_process(false); Game.player.visible = false
		for i in 12: await tree.process_frame; cam.make_current()
		RenderingServer.render_loop_enabled = true
		for i in int(a.get("frames", "5")): await tree.process_frame; cam.make_current()
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), n.replace("/", "_").replace(":", "_").replace(">", "-")]); print("SHOT ", n, " level ", fl.level, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true
	return bad
