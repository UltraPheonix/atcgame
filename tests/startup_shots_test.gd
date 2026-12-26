extends RefCounted
## Pictures of the station console, the isolator and the checklists in the real tower (needs a display, skipped when headless):
##   xvfb-run godot ... res://tests/runner.tscn -- --suite=startup_shots --out=DIR --shots=console,dark:console,radios --hour=6
## "dark:" = before the first switch, "half:" = power, computers and radios are on, nothing in front = open. Eye height is a standing person's.
const VIEWS := {
	"console": [Vector3(-5.05, 47.18, -1.74), Vector3(-6.9, 46.72, -1.74), 62], "wall": [Vector3(-3.4, 47.18, 0.3), Vector3(-6.9, 46.6, -1.6), 70],
	"radios": [Vector3(-6.15, 47.0, -1.2), Vector3(-6.8, 46.93, -1.2), 60], "radar": [Vector3(-6.1, 46.98, -2.05), Vector3(-6.8, 46.9, -2.05), 60],
	"slope": [Vector3(-6.05, 47.1, -1.5), Vector3(-6.6, 46.35, -1.5), 66], "slope2": [Vector3(-6.05, 47.1, -2.15), Vector3(-6.6, 46.35, -2.15), 60],
	"lists": [Vector3(-6.2, 47.0, -0.78), Vector3(-6.96, 46.85, -0.78), 55], "isolator": [Vector3(-1.47, 47.15, 5.35), Vector3(-1.47, 46.85, 4.2), 60], "list_room": [Vector3(2.75, 47.12, 5.0), Vector3(2.75, 47.05, 4.17), 50],
	"gear": [Vector3(1.6, 47.18, 6.0), Vector3(-0.6, 46.7, 4.2), 78], "cab_panels": [Vector3(4.2, 51.5, -3.6), Vector3(5.3, 50.8, -4.3), 66], "hud": [Vector3(-4.7, 47.18, -0.9), Vector3(-6.9, 46.75, -1.7), 70]}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "tower,systems,field")}; Sim.hour = float(a.get("hour", "6")); tree.root.add_child(main)
	var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); var bad := []; var was: String = "-"
	for i in 5: await tree.process_frame
	for n: String in a.get("shots", "console").split(",", false):
		var how: String = n.get_slice(":", 0) if ":" in n else ""; var v: String = n.get_slice(":", 1) if ":" in n else n
		if not VIEWS.has(v): bad.append("no view " + v); continue
		if how != was:
			was = how; Game.start_shift({"seed": 3, "hour": float(a.get("hour", "6")), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.5, "cold_start": how != ""}); Sim.running = false
			var s: TowerSystems = main.mods.systems; var u := s.startup
			if how == "half":
				u._all_on(); u.is_open = false; for g in ["sensors", "atis_done", "synced", "lamps_tested", "recorder", "obstruction", "turning"]: u.set(g, false)
				u.radar_tx = "WARM"; u.radar_heat = 0.45; u.rpm = 0.0; u.act.APP = "118.000"; u.stb.APP = "124.350"; for r in Startup.REGS: u.regs[r] = 0
				if Game.field != null: Game.field.ils[Startup.landing()].on = false
			for i in 40: Sim.time += 0.1; s._sim_t = Sim.time; s.advance(0.1); s.frame(0.1)
		cam.fov = VIEWS[v][2]; cam.make_current(); cam.global_position = VIEWS[v][0] + Airport.TOWER_POS; cam.look_at(VIEWS[v][1] + Airport.TOWER_POS)
		for i in int(a.get("wait", "20")): await tree.process_frame
		main.mods.systems.boards.poll(); RenderingServer.render_loop_enabled = true
		for i in int(a.get("frames", "8")): await tree.process_frame
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), n.replace(":", "_")]); RenderingServer.render_loop_enabled = false; print("SHOT ", n)
	RenderingServer.render_loop_enabled = true; main.queue_free(); await tree.process_frame; return bad
