extends "res://tests/talk_test.gd"
## The radio glass of a desk in the real tower, with its metal: from the chair and leaning in (needs a display and about 8 GB). The moments are those of talk_test.gd.
## --out=DIR --desk=TWR [--shots=1,TAKEOFF.heading,5,long] [--views=sit,seat,focus] [--hour=17] [--preset=ultra] [--mods=world,airfield,...] [--lite]

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	desk = StringName(a.get("desk", "TWR")); var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,systems,field,interior,composer")}; RenderingServer.render_loop_enabled = false
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	tree.root.add_child(main); await _frames(3); var all := {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	Game.start_shift({"seed": 21, "hour": float(a.get("hour", "17")), "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": all}); Sim.running = false
	_run(float(a.get("at", "1240"))); Game.staffing = all.duplicate(); Game.staffing[desk] = "PLAYER"; Bus.staffing_changed.emit(); Game.set_active_position(desk); Game.select(null)
	var k := String(desk).to_lower(); page = Game.tower.panels["work_" + k].content; talk = Game.tower.panels["talk_" + k].content.page; brain = UiKit.composer(); await _frames(40)
	Settings.set_v("game/help", a.get("help_level", "trainee"), false); var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); cam.make_current(); var words_of := func() -> String: return "%s %s" % [Game.selected.callsign if Game.selected else "-", talk.said]
	if a.has("lite"): await PictureLite.apply(tree, a.lite)
	shot = func(n: String) -> void:
		for v: String in a.get("views", "sit,focus").split(","):
			cam.fov = 60.0; cam.global_transform = Game.tower.panels["talk_" + k].focus_transform(60.0, 16.0 / 9.0) if v == "focus" else Game.tower.seat_transform(desk, v == "sit"); cam.make_current()
			RenderingServer.render_loop_enabled = true; await _fresh_page(); await _frames(int(a.get("settle", "45"))); cam.make_current(); await _frames(2); await RenderingServer.frame_post_draw
			tree.root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a.get("out", "user://"), k, n, v]); print("SHOT ", n, " ", v, " ", words_of.call()); RenderingServer.render_loop_enabled = false
	for s: String in a.get("shots", "1").split(","):
		if s == "long": await _long(); continue
		var x := await _stage(s, a); if x == null and s != "0": print("nobody found for ", s); continue
		await shot.call(s); Settings.set_v("game/help", a.get("help_level", "trainee"), false)
	RenderingServer.render_loop_enabled = true; Game.select(null); main.queue_free(); return f
