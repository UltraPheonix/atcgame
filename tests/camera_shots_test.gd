extends RefCounted
## Pictures of the security cameras as they hang on the wall, 640 x 400 and with the look of a real camera on them, to compare before and after a change. Does nothing headless:
##   godot --rendering-method forward_plus --resolution 320x200 res://tests/runner.tscn -- --suite=camera_shots --out=DIR --mods=world,airfield,aircraft,tower,floors --set="gates@12;runway_n@22;roof@12@rain;equipment@12@fair@dark,door"
## Instead of a name of TowerCameras: fx/fy/fz>x/y/z^fov, a camera that the boss turns. The noise is the same in every run. Prints what the card drew for each.
var a := {}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("set") or not a.has("out"): return []
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; Settings.data["gfx/preset"] = a.get("q", "medium"); Settings.data["gfx/vsync"] = false; RenderingServer.render_loop_enabled = false; tree.root.disable_3d = true
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,floors")}; tree.root.add_child(main); for i in 3: await tree.process_frame
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
	seed(5); Game.start_shift({"seed": 7, "hour": 12.0, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.8, "minutes": 600.0, "staffing": staff}); for i in 6000: Sim.step(0.1)
	if TowerCameras.it == null: main.add_child(TowerCameras.new())
	var cam := Camera3D.new(); main.add_child(cam); cam.global_position = Airport.TOWER_POS + Vector3(1.9, 51.3, -5.0); cam.look_at(Airport.TOWER_POS + Vector3(0, 40, -60)); cam.make_current()
	for i in 20: await tree.process_frame
	Sim.running = false; await PictureLite.apply(tree, a.get("lite", "textures,screen")); tree.root.disable_3d = true; var c := TowerCameras.it; c.set_process(false); var n := 0
	for it: String in a.set.split(";", false):
		var p := it.split("@"); var who := p[0]; Sim.hour = float(p[1]) if p.size() > 1 else 12.0; Sim.wx = WeatherState.from_preset(p[2] if p.size() > 2 else "fair"); n += 1
		if who.contains(">"): var q := who.replace("^", ">").split(">"); var f := q[0].split_floats("/"); var t := q[1].split_floats("/"); who = "boss%d" % (n % 7); c.custom[who] = {"from": Vector3(f[0], f[1], f[2]), "at": Vector3(t[0], t[1], t[2]), "fov": float(q[2])}
		if p.size() > 3 and Game.building != null: Game.building.main_breaker = not p[3].contains("dark"); Game.tower.open_door(p[3].contains("door")); for i in 60: Sim.step(0.1)      # the emergency lamps, the open door
		if "_snap" in Game.world: Game.world._snap = true
		for i in 25: cam.make_current(); await tree.process_frame
		if Game.tower != null: Game.tower._update_light(true)
		var k := 0
		for i in int(a.get("frames", 3)): # the first ones are drawn with programs that are not ready yet
			c._t = 50.0; c._aim.erase(who); k = c._next; c._film(who, 1.0); RenderingServer.render_loop_enabled = true; await tree.process_frame; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false
		var id := c._vps[k].get_viewport_rid(); var info := []
		for t in 2: for what in [RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME]: info.append(RenderingServer.viewport_get_render_info(id, t, what))
		var name := it.replace("/", "_").replace("@", "_").replace(">", "-").replace("^", "-"); c._vps[k].get_texture().get_image().save_png("%s/%s.raw.png" % [a.out, name])
		c._hang(c._pending); c._pending = []; c._peek(false); RenderingServer.render_loop_enabled = true; await tree.process_frame; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false
		c.view(who).get_image().save_png("%s/%s.png" % [a.out, name]); print("SHOT %-24s seen %7d in %4d draws, shadow %7d in %4d draws, at %d s" % ([name] + info + [Time.get_ticks_msec() / 1000]))
	RenderingServer.render_loop_enabled = true; tree.root.disable_3d = false; main.queue_free(); await tree.process_frame; return []
