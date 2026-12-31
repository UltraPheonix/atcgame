extends "res://tests/talk_test.gd"
## The radio glass of a desk on the desk itself, with its metal: from the chair and leaning in (needs a display). The moments are those of talk_test.gd.
## --out=DIR --desk=TWR [--shots=1,TAKEOFF.heading,5,long] [--views=sit,seat,focus] [--hour=17] [--preset=ultra] [--mods=world,airfield,...] [--lite] the whole tower, about 8 GB
## --bare  only the desk and its screens in a plain light: quick, 2 GB, right for places, sizes and letters
var home: Node3D; var screens := {}; var seat: Callable

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	desk = StringName(a.get("desk", "TWR")); var k := String(desk).to_lower(); RenderingServer.render_loop_enabled = false
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	if a.has("bare"): Game.building = Building.new(); _field = AirportSystems.new(); tree.root.add_child(_field); home = Node3D.new(); tree.root.add_child(home)
	else: home = load("res://core/main.gd").new(); home.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,systems,field,interior,composer")}; tree.root.add_child(home); await _frames(3)
	var all := {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	Game.start_shift({"seed": 21, "hour": float(a.get("hour", "17")), "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": all}); Sim.running = false
	_run(float(a.get("at", "1240"))); Game.staffing = all.duplicate(); Game.staffing[desk] = "PLAYER"; Bus.staffing_changed.emit(); Game.set_active_position(desk); Game.select(null)
	if a.has("bare"): _bare(k)
	else: screens = Game.tower.panels; brain = UiKit.composer(); seat = Game.tower.seat_transform
	page = screens["work_" + k].content; talk = screens["talk_" + k].content.page; await _frames(40)
	Settings.set_v("game/help", a.get("help_level", "trainee"), false); var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; home.add_child(cam); cam.make_current()
	if a.has("lite") and not a.has("bare"): await PictureLite.apply(tree, a.lite)
	shot = func(n: String) -> void:
		for v: String in a.get("views", "sit,focus").split(","):
			cam.fov = 60.0; cam.global_transform = screens["talk_" + k].focus_transform(60.0, 16.0 / 9.0) if v == "focus" else seat.call(desk, v == "sit"); cam.make_current()
			RenderingServer.render_loop_enabled = true; await _fresh_page(); await _frames(int(a.get("settle", "45"))); cam.make_current(); await _frames(2); await RenderingServer.frame_post_draw
			tree.root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a.get("out", "user://"), k, n, v]); print("SHOT ", n, " ", v, " ", Game.selected.callsign if Game.selected else "-", " ", talk.said); RenderingServer.render_loop_enabled = false
	for s: String in a.get("shots", "1").split(","):
		if s == "long": await _long(); continue
		var x := await _stage(s, a); if x == null and s != "0": print("nobody found for ", s); continue
		await shot.call(s); Settings.set_v("game/help", a.get("help_level", "trainee"), false)
	RenderingServer.render_loop_enabled = true; Game.select(null); home.queue_free()
	if a.has("bare"): brain.queue_free(); _field.queue_free()
	return f

## The desk, its three screens and a lamp in a dim room.
func _bare(k: String) -> void:
	brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); var L := preload("res://tower/layout.gd"); var P := preload("res://tower/station_places.gd")
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.32, 0.36, 0.40); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.9, 0.95, 1.0); e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; home.add_child(we); HwKit.light(Vector3(0.30, 0.36, 0.42), Vector3(0.30, 0.26, 0.21))
	home.add_child(StationDesk.new().setup(String(desk))); var at: Transform3D = P.at(P.DESKS[String(desk)])
	var lamp := SpotLight3D.new(); lamp.position = at * Vector3(0.3, 2.6, 0.9); home.add_child(lamp); lamp.look_at(at * Vector3(0.0, 0.8, -0.7)); lamp.spot_range = 7.0; lamp.spot_angle = 50.0; lamp.light_energy = 3.0
	for id: String in ["voice_" + k, "work_" + k, "talk_" + k]: var p := PanelScreen.new().setup(id); home.add_child(p); p.transform = P.at(L.PANELS[id]); screens[id] = p
	seat = func(d: StringName, sits: bool) -> Transform3D: return P.at(L.SEATS[String(d)]["sit" if sits else "stand"])
