extends RefCounted
## Pictures of the equipment room and of every panel on a simple stage, without the rest of the world. Needs a display, skipped when headless:
##   xvfb-run godot ... res://tests/runner.tscn -- --suite=plant_shots --out=DIR --shots=door,main,dark:main,p:alarm_panel --size=960x540
## "dark:" = mains gone, only the room's own battery lamps; "torch:" = the same with the torch in the hand; "gen:" = running on the generator; "open:" = all doors open; "p:<panel>" = straight on.
const VIEWS := {   ## from, to, field of view (tower coordinates)
	"door": [Vector3(4.42, 47.18, 2.35), Vector3(1.0, 46.55, 6.0), 72], "main": [Vector3(3.05, 47.18, 5.45), Vector3(-1.6, 46.35, 5.2), 74], "gear": [Vector3(1.2, 47.15, 6.0), Vector3(0.35, 46.6, 4.2), 78], "racks": [Vector3(-0.9, 47.18, 4.85), Vector3(0.7, 46.5, 6.6), 74],
	"bench": [Vector3(2.3, 47.18, 4.95), Vector3(4.2, 46.45, 6.0), 72], "gen": [Vector3(-1.35, 47.15, 5.45), Vector3(-3.2, 46.3, 5.4), 72], "ceiling": [Vector3(2.6, 46.9, 5.6), Vector3(-0.6, 48.4, 5.3), 74], "floor": [Vector3(2.3, 47.0, 5.4), Vector3(0.9, 45.5, 5.2), 70],
	"in": [Vector3(4.45, 47.18, 1.0), Vector3(4.45, 46.6, 3.0), 60], "rack_close": [Vector3(-0.72, 46.75, 5.15), Vector3(-0.72, 46.62, 6.1), 60], "book": [Vector3(3.55, 47.02, 5.12), Vector3(3.75, 46.41, 5.55), 50], "console": [Vector3(-0.95, 47.0, 4.95), Vector3(-0.72, 46.4, 5.7), 55], "swing": [Vector3(0.5, 47.15, 5.3), Vector3(1.27, 46.9, 4.3), 62],
	"kitchen": [Vector3(4.2, 51.55, 3.4), Vector3(5.6, 50.7, 4.6), 60], "smoke": [Vector3(1.9, 47.4, 4.4), Vector3(1.4, 48.5, 5.0), 60]}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var out: String = a.get("out", "user://"); var bad := []; var stage := Node3D.new(); tree.root.add_child(stage)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.02, 0.022, 0.026); e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.adjustment_enabled = true; e.adjustment_saturation = 1.10; e.adjustment_contrast = 1.04; e.ssao_enabled = true; e.ssao_radius = 0.5; e.ssao_intensity = 1.6; e.ssao_light_affect = 0.08
	e.glow_enabled = true; e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; e.glow_intensity = 0.34; e.glow_strength = 0.95; e.glow_hdr_threshold = 1.35; e.glow_hdr_scale = 1.6
	for i in 7: e.set_glow_level(i, [0.0, 0.7, 1.0, 0.7, 0.35, 0.0, 0.0][i])
	we.environment = e; stage.add_child(we); Game.reset_lighting()
	var b := Building.new(); for i in 100: b.step(0.1)
	var room := SystemRoom.new().setup(b); stage.add_child(room); var cam := Camera3D.new(); cam.near = 0.02; cam.far = 200.0; stage.add_child(cam); cam.make_current()
	# the panels upstairs: daylight and a ceiling lamp as in the cab, plus one lamp for the shine
	var sun := OmniLight3D.new(); sun.omni_range = 6.0; sun.light_energy = 0.35; sun.light_color = Color(0.9, 0.95, 1.0); stage.add_child(sun)
	for i in 10: await tree.process_frame
	print("PLANT meshes ", stage.find_children("*", "MeshInstance3D", true, false).size())
	for n in a.get("shots", "door").split(",", false):
		var q := Array(n.split(":")); var v: String = q.pop_back(); b = Building.new(); for i in 60: b.step(0.1)
		room.use_building(b); b.info.radar_a.load = 0.6
		if v == "p": v = q.pop_back()
		var panel := v if SystemPlaces.PANELS.has(v) and not VIEWS.has(v) else ""
		if "dark" in q or "torch" in q or "gen" in q: b.fail_mains(); for i in (20 if not "gen" in q else 300): b.step(0.1)
		if "fault" in q: b.break_part("flight_a"); b.trip("lift"); b.trip("glass_heat"); for i in 5: b.step(0.1)
		for id in ["board_door", "rack_a_door", "rack_b_door", "console", "fridge_door", "crash_cover", "door"]:
			var p: RoomPart = room.parts[id]; var want: bool = ("open" in q or (id == "door" and v in ["in", "door"])) and not (id == "console" and v != "console") and not (id == "crash_cover" and not "open" in q); p.open(want); for i in 30: p._process(0.05)
		if room.console != null: room.console.visible = room.parts.console.opened
		if panel != "":
			var t := SystemPlaces.xf(SystemPlaces.PANELS[panel].at); var h: float = {"switchboard": 2.1, "distribution": 1.4, "battery": 1.75, "rack_a": 2.15, "rack_b": 2.15, "radio": 2.15, "cooling": 2.1, "bench": 2.0, "gen_panel": 1.1, "generator": 2.4, "door": 2.2, "light_desk": 0.5, "alarm_panel": 0.42, "power_panel": 0.5, "window_panel": 0.5, "climate_panel": 0.5, "crash_box": 0.34, "fridge": 0.85}.get(panel, 0.30)
			var mid: Vector3 = {"switchboard": Vector3(0, 1.0, 0.4), "distribution": Vector3(0, 1.35, 0.2), "battery": Vector3(0, 0.82, 0.6), "rack_a": Vector3(0, 1.03, 0.9), "rack_b": Vector3(0, 1.03, 0.9), "radio": Vector3(0, 1.03, 0.9), "cooling": Vector3(0, 1.0, 0.55), "bench": Vector3(0, 1.1, 0.4), "generator": Vector3(0, 1.1, 0.5), "door": Vector3(0.45, 1.05, 0), "crash_box": Vector3(0, 0.12, 0.05), "fridge": Vector3(0, 0.38, 0.03), "fire_equipment": Vector3(0, 0.12, 0), "fire_radar": Vector3(0, 0.12, 0), "fire_cab": Vector3(0, 0.12, 0), "alarm_panel": Vector3(0, 0.02, 0.10)}.get(panel, Vector3.ZERO)
			var tilt := deg_to_rad(-34.0) if panel == "alarm_panel" else 0.0; var nz := (t.basis * Basis(Vector3.RIGHT, tilt)).z; var c := t * mid; cam.fov = 40.0; var dist := h * 0.5 / tan(deg_to_rad(20.0)) * 1.06
			dist = minf(dist, {"switchboard": 2.35, "distribution": 2.2, "battery": 1.95, "rack_a": 1.5, "rack_b": 1.5, "radio": 1.5, "cooling": 1.9, "gen_panel": 1.5}.get(panel, 9.0)); if dist < h * 0.5 / tan(deg_to_rad(20.0)): cam.fov = rad_to_deg(2.0 * atan(h * 0.53 / dist))
			var up := (t.basis * Basis(Vector3.RIGHT, tilt)).y; cam.global_transform = Transform3D(Basis.looking_at(-nz, up), c + nz * dist); sun.global_position = c + nz * 0.9 + t.basis.x * -0.7 + Vector3(0, 0.9, 0)
		elif VIEWS.has(v): var w: Array = VIEWS[v]; cam.fov = w[2]; cam.global_position = w[0]; cam.look_at(w[1]); sun.global_position = Vector3(4.6, 52.6, 3.4)
		else: bad.append("no view " + v); continue
		sun.visible = panel != "" and not SystemRoom.in_room(panel) or v == "kitchen"
		room.mats_out.light(Vector3(0.62, 0.72, 0.85) * (0.12 if "dark" in q else 0.8), Vector3(1.0, 0.88, 0.72) * (0.0 if "dark" in q else 0.45), Vector3(1.0, 0.70, 0.42) * 0.25)
		for m in [HwKit.body(), HwKit.printing(), HwKit.digits()]: m.set_shader_parameter("sky_l", Vector3(0.62, 0.72, 0.85) * (0.12 if "dark" in q else 0.8)); m.set_shader_parameter("room_l", Vector3(1.0, 0.88, 0.72) * (0.0 if "dark" in q else 0.45)); m.set_shader_parameter("room_l2", Vector3(0.80, 0.90, 1.0) * 0.6); m.set_shader_parameter("lamp_l", Vector3(1.0, 0.70, 0.42) * 0.25)
		var torch: RoomPart = room.parts.torch
		if "torch" in q: if not torch.taken: torch.take()
		elif torch.taken: torch.put_back()
		if v == "book": b.trip("lift"); b.set_breaker("lift", true); b.note("Spare module fitted: Radar tracking B"); room.log_book.refresh()
		if v == "kitchen": room.put("music", true); room.put("microwave", true)
		if v == "racks" or panel == "radio": room._on_talk({"from": "ATC", "pos": &"TWR"}, true)
		for i in 30: room._process(0.05); await tree.process_frame
		room._probe_key = ""; room._tubes(0.5); for i in 16: await tree.process_frame
		RenderingServer.render_loop_enabled = true; for i in int(a.get("frames", "9")): await tree.process_frame
		await RenderingServer.frame_post_draw
		var im := tree.root.get_texture().get_image(); im.save_png("%s/%s.png" % [out, n.replace(":", "_")]); RenderingServer.render_loop_enabled = false
		print("SHOT ", n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)); room._on_talk({"from": "ATC", "pos": &"TWR"}, false)
	stage.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; Game.reset_lighting(); return bad
