extends RefCounted
## Pictures of the co-workers in the real tower (needs a display). --shots=name,name@22 --hour=13 --out=DIR --wx=fair
##   name: [who, what he does, camera (right, up, forward of the person), looks at (same), fov]
const SHOTS := {
	"gnd_type": ["samuel", "type", Vector3(1.9, 1.25, 0.55), Vector3(0, 0.95, 0.1), 50], "gnd_radio": ["samuel", "radio", Vector3(1.2, 1.35, 1.0), Vector3(0, 1.1, 0.05), 45], "gnd_back": ["samuel", "scan", Vector3(0.9, 1.65, -2.2), Vector3(0, 0.9, 0.2), 55],
	"del_type": ["noor", "type", Vector3(1.7, 1.25, 0.7), Vector3(0, 0.9, 0.1), 50], "del_drink": ["noor", "drink", Vector3(1.1, 1.3, 0.9), Vector3(0, 1.0, 0.0), 45], "app_scan": ["ingrid", "scan", Vector3(1.7, 1.5, -0.3), Vector3(0, 0.95, 0.15), 55], "app_touch": ["ingrid", "touch", Vector3(-1.4, 1.4, 0.6), Vector3(0, 1.0, 0.2), 50],
	"ramp": ["helena", "window", Vector3(1.7, 1.5, 0.3), Vector3(0, 1.0, 0.1), 50], "sys": ["bea", "type", Vector3(-1.5, 1.5, 0.2), Vector3(0, 0.95, 0.15), 52], "lounge": ["samuel", "lounge", Vector3(1.9, 1.35, 0.3), Vector3(0, 0.95, 0.0), 50], "stretch": ["noor", "stretch", Vector3(1.9, 1.4, 0.5), Vector3(0, 1.1, 0.0), 55],
	"stand": ["walter", "stand", Vector3(0.7, 1.6, 2.2), Vector3(0, 1.0, 0), 50], "talk": ["walter", "talk", Vector3(0.9, 1.6, 1.3), Vector3(0, 1.25, 0), 45], "point": ["walter", "point", Vector3(1.6, 1.6, 1.5), Vector3(0, 1.1, 0.2), 55],
	"walk": ["walter", "walk", Vector3(1.6, 1.5, 1.6), Vector3(0, 0.9, 0), 55], "tools": ["olav", "carry", Vector3(1.2, 1.5, 2.0), Vector3(0, 0.9, 0), 55], "bench": ["walter", "bench", Vector3(0.9, 1.4, 2.0), Vector3(0, 0.8, 0), 50], "rise": ["samuel", "rise", Vector3(1.8, 1.4, 0.8), Vector3(0, 0.85, 0), 52], "stairs": ["helena", "stairs", Vector3(0.4, 1.5, 2.4), Vector3(0, 0.8, 0), 55],
}
const VIEWS := {"room": [Vector3(3.72, 51.68, 2.38), Vector3(-3.0, 50.6, -7.0), 75], "from_twr": [Vector3(1.05, 51.25, -5.2), Vector3(-1.6, 50.9, -5.3), 65], "radar": [Vector3(3.6, 47.2, 1.6), Vector3(-1.2, 46.2, -5.5), 72], "boss": [Vector3(0.0, 51.75, 0.6), Vector3(-1.0, 50.7, -6.0), 72]}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var hour := float(a.get("hour", "13")); RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,tower,player,people")}; Sim.hour = hour; Sim.wx = WeatherState.from_preset(a.get("wx", "fair")); tree.root.add_child(main); for i in 5: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": hour, "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.0}); var P := People.it; var t: Node3D = Game.tower; var bad := []
	var cam := Camera3D.new(); cam.near = 0.04; cam.far = 60000.0; main.add_child(cam); cam.make_current(); for i in 60: await tree.process_frame
	var list: String = a.get("shots", "room,gnd_type")
	if FileAccess.file_exists(str(a.get("out", "")) + "/list.txt"): list = FileAccess.get_file_as_string(str(a.out) + "/list.txt").strip_edges()
	for full in list.split(",", false):
		var n: String = full.get_slice("@", 0); var h := float(full.get_slice("@", 1)) if full.contains("@") else float(a.get("hour", "13"))
		if absf(Sim.hour - h) > 0.4: Sim.hour = h; for i in 150: await tree.process_frame
		a.tag = "%02d" % int(h)
		if VIEWS.has(n):
			var v: Array = VIEWS[n]; cam.fov = v[2]; cam.global_position = t.to_global(v[0]); cam.look_at(t.to_global(v[1])); cam.make_current(); for i in 200: await tree.process_frame
			await _snap(tree, cam, n, a); continue
		if not SHOTS.has(n): bad.append("no shot " + n); continue
		var s: Array = SHOTS[n]; var p := People.get_person(s[0]); var secs := 2.6; var follow := false
		match s[1]:
			"stand", "talk", "point": p.stop(); p.seat = {}; p.set_meta("order", {"job": "x"}); p.place(Vector3(2.4, 50.0, -1.0), 0.9); p.act = s[1]; p.act_t = 60.0; p._enter_act(Vector3(-6, 51.0, -8)); secs = 1.6 if s[1] == "talk" else 2.6; if s[1] == "talk": p.say("The wind is turning, I think. We change the runway soon.")
			"walk", "carry":
				p.stop(); p.place(Vector3(3.4, 50.0, 2.4), 0.0); if s[1] == "carry": p.then([{"do": "take", "prop": "toolbox", "hand": 1}])
				p.set_meta("order", {"job": "x"}); p.then([{"do": "walk", "to": Vector3(4.6, 50.0, -2.8)}]); secs = 2.2 if s[1] == "carry" else 1.55
			"bench": var b := P.bench(0); p.stop(); p.place(b.stand, b.yaw); p.set_meta("order", {"job": "x"}); p.then([{"do": "sit", "seat": b}, {"do": "act", "act": "lounge", "secs": 60.0}]); secs = 4.5
			"rise": p.stop(); p.then(P._get_up(p)); secs = 2.0
			"stairs": p.stop(); p.seat = {}; p.set_meta("order", {"job": "x"}); p.place(Vector3(3.3, 50.0, 3.45), PI * 0.5); p.then([{"do": "walk", "to": Vector3(-5.0, 45.5, 1.5)}]); secs = 2.5
			"radio": p.act = ""; P._on_air({"from": "ATC", "pos": p.desk, "dur": 9.0, "text": "x"}); secs = 1.4
			_: p.stop(); p.act = s[1]; p.act_t = 30.0; p._enter_act()
		_aim(cam, p, s, t); cam.make_current()
		for i in int(secs * 60.0): _aim(cam, p, s, t); await tree.process_frame
		await _snap(tree, cam, n, a)
	RenderingServer.render_loop_enabled = true; main.queue_free(); return bad

func _aim(cam: Camera3D, p: Coworker, s: Array, t: Node3D) -> void:
	var b := Basis(Vector3.UP, p.yaw); var c: Vector3 = s[2]; var l: Vector3 = s[3]; cam.fov = s[4]; cam.global_position = t.to_global(p.at + b * Vector3(c.x, c.y, -c.z)); cam.look_at(t.to_global(p.at + b * Vector3(l.x, l.y, -l.z)))

func _snap(tree: SceneTree, cam: Camera3D, n: String, a: Dictionary) -> void:
	cam.make_current(); RenderingServer.render_loop_enabled = true; Engine.time_scale = 0.02
	for i in 6: await tree.process_frame
	await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/t_%s_%s.png" % [a.get("out", "user://"), n, a.get("tag", "day")]); print("SHOT ", n); RenderingServer.render_loop_enabled = false; Engine.time_scale = 1.0
