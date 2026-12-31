extends RefCounted
## Several pictures of the tower in one run (needs a display, skipped when headless). Used while building the tower:
##   xvfb-run godot ... res://tests/runner.tscn -- --suite=tower_shots --out=DIR --shots=name,name --hour=13 --wx=fair --mods=tower [--lite]
## --lite needs far less memory (tests/picture_lite.gd): good for looking at shapes, places and light levels, NOT for judging shadow edges, reflections or how sharp a texture is.
## --preset=low|medium|high|ultra: other than the player's own, to save memory.
## A shot is one of SHOTS or "seat:TWR", "sit:TWR", "focus:radar_twr", or "x/y/z>x/y/z@fov".
const SHOTS := {
	"ramp": [Vector3(-4.2, 51.7, -0.9), Vector3(-7.2, 50.5, -1.1), 78], "east2": [Vector3(3.9, 51.7, -0.8), Vector3(7.0, 50.6, -0.9), 78], "ops": [Vector3(0.6, 47.3, 1.8), Vector3(0.0, 46.7, -7.0), 82], "ops_flow": [Vector3(-2.3, 47.1, -2.3), Vector3(-5.0, 46.5, -5.0), 72], "ops_sys": [Vector3(2.3, 47.1, -2.3), Vector3(5.2, 46.4, -4.6), 72], "board2": [Vector3(5.0, 47.0, 1.45), Vector3(6.9, 46.85, 1.45), 60], "shaft": [Vector3(-30, 18, 30), Vector3(0, 32, 0), 60],
	"room": [Vector3(3.72, 51.68, 2.38), Vector3(-3.0, 50.8, -7.5), 80], "room2": [Vector3(-3.9, 51.68, 2.0), Vector3(2.6, 50.7, -6.0), 80], "boss": [Vector3(0.0, 51.45, 1.25), Vector3(0.0, 50.75, -5.0), 78], "table": [Vector3(1.55, 51.85, -0.75), Vector3(-0.45, 50.9, -2.7), 75], "museum": [Vector3(3.35, 51.6, 0.9), Vector3(4.9, 50.85, 1.2), 62], "lounge": [Vector3(-1.8, 51.65, 1.9), Vector3(-6.0, 50.3, 4.2), 78], "cafe": [Vector3(3.6, 51.65, 2.3), Vector3(6.6, 50.9, 6.0), 78], "brief": [Vector3(-3.2, 51.6, -1.2), Vector3(-6.0, 50.5, 1.4), 72], "nw": [Vector3(-3.0, 51.65, -3.2), Vector3(-6.2, 50.8, -6.0), 75], "north": [Vector3(0.0, 51.68, -3.9), Vector3(0.0, 51.0, -8.0), 80], "up": [Vector3(0.6, 51.3, 1.3), Vector3(-0.2, 53.6, -2.4), 85],
	"spawn": [Vector3(1.7, 51.68, 1.6), Vector3(0.0, 50.7, -9), 78], "back": [Vector3(0.5, 51.7, -5.0), Vector3(-0.2, 50.6, 5), 78], "west": [Vector3(3.5, 51.6, 0.5), Vector3(-7, 50.4, -0.5), 75], "east": [Vector3(-3.0, 51.6, 0.6), Vector3(7, 50.6, 1.5), 75],
	"kitchen": [Vector3(2.6, 51.6, 1.7), Vector3(5.6, 50.6, 5.2), 70], "ceiling": [Vector3(-2.5, 51.2, 2.4), Vector3(1.5, 53.2, -5), 80], "stairs": [Vector3(3.6, 51.5, 3.5), Vector3(-3, 47.6, 3.5), 75], "stairs_up": [Vector3(-4.8, 47.1, 3.4), Vector3(2, 49.6, 3.5), 75],
	"radar": [Vector3(3.6, 47.3, 1.6), Vector3(-1.2, 46.3, -5.5), 75], "radar_back": [Vector3(-1.5, 47.2, -3.6), Vector3(3.0, 46.6, 3.5), 75], "catwalk": [Vector3(-4.2, 50.75, 7.1), Vector3(-9.5, 50.2, -8), 75],
	"ext": [Vector3(24, 44, -38), Vector3(0, 49.5, 0), 38], "ext_low": [Vector3(-46, 21, -60), Vector3(0, 38, 0), 48], "ext_near": [Vector3(-13.5, 53.5, -14.5), Vector3(0, 51.0, 0), 58], "roof": [Vector3(-13, 62, -11), Vector3(0, 55, 0), 55],
	"desk": [Vector3(1.9, 51.35, -5.0), Vector3(0.5, 50.75, -6.7), 55], "desk_gnd": [Vector3(-0.6, 51.4, -4.9), Vector3(-1.7, 50.75, -6.7), 60], "desk_ne": [Vector3(3.0, 51.45, -3.4), Vector3(5.0, 50.7, -5.0), 65], "desk_nw": [Vector3(-3.0, 51.45, -3.4), Vector3(-5.0, 50.7, -5.0), 65],
}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): if s.begins_with("--set="): return await load("res://tests/light_shots_test.gd").new().run()      # several hours in one run
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "tower")}
	Sim.hour = float(a.get("hour", "13")); Sim.wx = WeatherState.from_preset(a.get("wx", "fair"))
	# headless-like speed: nothing is drawn until a picture is wanted (the renderer here is a slow CPU one)
	RenderingServer.render_loop_enabled = false
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset      # for this run only: lighter pictures while trying things out
	main.args.erase("shot"); tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": float(a.get("hour", "13")), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.7})
	if a.has("mocked"): load("res://core/mock_traffic.gd").populate()
	Sim.running = false; _mem("started")
	if a.has("warp"): # --warp=1200 --pick=TWR: the computer works that many seconds first (the player the last one of them), then a plane that waits at a desk is chosen
		var was: Dictionary = Game.staffing.duplicate(); var n := int(float(a.warp) * 10.0); for k in was: Game.staffing[k] = "AI"
		Bus.staffing_changed.emit()
		for i in n:
			if i == n - 600: Game.staffing = was; Bus.staffing_changed.emit()
			Sim.step(0.1); Radio._process(0.1)
		for x: Aircraft in Sim.aircraft: if a.has("pick") and Game.selected == null and x.controller == StringName(a.pick) and x.request != &"": Game.select(x)
	if a.has("long"): _long(a)
	if a.has("lamps"): Game.tower.set_lamps(a.lamps)
	if a.has("blinds"): for i in [0, 7]: Game.tower.set_blind(i, float(a.blinds))
	if a.has("door"): Game.tower.open_door(true)
	if a.has("room"): Game.tower.set_room_light(float(a.room))
	var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam)
	for i in int(a.get("wait", "40")): await tree.process_frame
	if a.has("lite"): await PictureLite.apply(tree, a.lite)
	_mem("waited")
	var bad := []
	for n in a.get("player", "").split(",", false): # what the player sees: bino, gun, mug, phone, focus-<panel>, view
		var p := Game.player; if p == null: bad.append("no player"); break
		p.unfocus(); p.set_binoculars(false); p.put_light_gun(); p.go_to_position(&"TWR"); await tree.create_timer(1.6).timeout
		p.yaw = -0.12; p.pitch = -0.03
		match n.get_slice("-", 0):
			"bino": p.zoom = 9.0; p.set_binoculars(true); p.bino_readout = true
			"gun": p.take_light_gun(); p.gun_signal = 2; p.shining = true
			"mug": p.drink_coffee(); await tree.create_timer(1.9).timeout
			"phone": p.crash_phone(); await tree.create_timer(0.6).timeout
			"focus": p.focus_panel(n.get_slice("-", 1))
		await tree.create_timer(1.1).timeout
		if n == "gun": p.shining = true
		p.camera.make_current(); RenderingServer.render_loop_enabled = true
		for i in 4: await tree.process_frame
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("%s/p_%s.png" % [a.get("out", "user://"), n]); print("SHOT player ", n); RenderingServer.render_loop_enabled = false
	for n in a.get("shots", "" if a.has("player") else "spawn").split(",", false):
		if n.contains(":"):
			var q: PackedStringArray = n.split(":"); cam.fov = 72.0
			if q[0] == "focus": cam.fov = 60.0; cam.global_transform = Game.tower.panels[q[1]].focus_transform(60.0, 16.0 / 9.0)
			else: cam.global_transform = Game.tower.seat_transform(StringName(q[1]), q[0] == "sit")
		elif n.contains(">"):
			var q: PackedStringArray = n.replace("@", ">").split(">"); var v := []
			for k in 2: var c := q[k].split_floats("/"); v.append(Vector3(c[0], c[1], c[2]))
			cam.fov = float(q[2]) if q.size() > 2 else 60.0; cam.global_position = v[0] + Airport.TOWER_POS; cam.look_at(v[1] + Airport.TOWER_POS)
		elif SHOTS.has(n): var s: Array = SHOTS[n]; cam.fov = s[2]; cam.global_position = s[0] + Airport.TOWER_POS; cam.look_at(s[1] + Airport.TOWER_POS)
		else: bad.append("no shot " + n); continue
		cam.make_current(); RenderingServer.render_loop_enabled = true
		for i in 4: await tree.process_frame; cam.make_current()
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), n.replace("/", "_").replace(":", "_").replace(">", "-")])
		_mem("drawn"); print("SHOT ", n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true
	main.queue_free(); return bad

## --long: the long glass of the Tower desk (panels/work.gd) in front of the old one, until the desk is made for it. The air radar moves to the right face, the bars go.
func _long(_a: Dictionary) -> void:
	var t := Game.tower; var at: Transform3D = t.panels.asde_twr.transform; var side: Transform3D = t.panels.command_twr.transform; var home: Node = t.panels.asde_twr.get_parent()
	for id in ["strips_twr", "asde_twr", "radar_twr", "command_twr", "bar_twr_l", "bar_twr", "bar_twr_r"]: t.panels[id].free()
	at.origin += at.basis.z.normalized() * 0.15; t.add_panel("work_twr", at, home); t.add_panel("radar_twr", side, home)

## Where the memory goes, in MB, and the time since the start.
func _mem(what: String) -> void:
	print("MEM %s: %.0f s, own %d, textures %d, buffers %d, objects %d" % [what, Time.get_ticks_msec() / 1000.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576, Performance.get_monitor(Performance.OBJECT_COUNT)])
