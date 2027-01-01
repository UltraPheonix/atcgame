extends RefCounted
## The small tower as one stands in it: the island, the room, the one desk with its live screens, planes outside. --out= takes pictures, --only= picks them, --min= how long the day has run, --hour=.
var tree: SceneTree
var bad: Array[String] = []
var n := 0
func ok(c: bool, what: String) -> void: n += 1; if not c: bad.append(what)
func _wait(k: int) -> void: for i in k: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); var a := {}
	for q in OS.get_cmdline_user_args(): if q.begins_with("--"): a[q.trim_prefix("--").get_slice("=", 0)] = q.get_slice("=", 1)
	var out := str(a.get("out", "")); var hour := float(a.get("hour", "9.5")); await tree.process_frame
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world"}; Sim.hour = hour; Sim.wx = WeatherState.from_preset(str(a.get("wx", "fair"))); RenderingServer.render_loop_enabled = false; tree.root.add_child(main); await _wait(3)
	Game.state = Game.State.SHIFT; Sim.running = false
	var st := SmallStation.new(); st.running = false; tree.root.add_child(st); st.begin(int(a.get("seed", "3")), 8.0); var p := SmallPlayer.new(st.field)
	var scene := str(a.get("scene", "")); if a.has("built"): st.field.built = ["runway_lights", "apron_regional", "small_tower", "stands_ga", "waiting_room", "fuel_farm", "isl_approach", "isl_hangar", "isl_radar"]
	if scene != "":          # a plane that has come down with a dead engine, or gulls on the runway
		var kept := st.field.built; st.field.day(int(a.get("seed", "3")), 7.0, {"waves": [[7.3, 3, true], [7.9, 4]], "large": [], "trouble": [scene], "closes": 21.0}); st.field.built = kept; p = SmallPlayer.new(st.field)
		for i in 40000:
			if scene == "engine" and st.field.planes.any(func(q: SmallPlane) -> bool: return q.phase == &"stuck" and st.field.engine.p.distance_to(q.p) < float(a.get("near", "150"))) or scene == "birds" and st.field.birds_there(): break
			p.step()
		print("scene: ", SmallField.clock(st.field.t), " ", st.field.planes.map(func(q: SmallPlane) -> String: return "%s %s %s" % [q.cs, q.phase, q.p.round()]), st.field.engine.p.round(), st.field.birds)
	else: for i in int(float(a.get("min", "70")) * 600.0): p.step()
	for i in 20000 if scene == "" else 0:          # then a moment with something to look at
		if st.field.planes.filter(func(q: SmallPlane) -> bool: return q.alt > 5.0 and q.p.length() < 3500.0).size() >= 1 and st.field.planes.filter(func(q: SmallPlane) -> bool: return q.alt < 1.0).size() >= 2: break
		p.step()
	var pl := SmallPlace.new(); tree.root.add_child(pl); pl.build(st); Game.tower = pl.room; await _wait(3)
	var cam := Camera3D.new(); cam.near = 0.04; cam.far = 90000.0; tree.root.add_child(cam); cam.current = true
	ok(pl.room.panels.size() == 2, "two live screens"); ok(pl.room.node.has("needle_dir") and pl.room.node.has("handset") and pl.room.node.has("chair"), "the things that move are parts of their own")
	ok(pl._shown.size() >= 1, "planes are outside: %d" % pl._shown.size()); pl.room.switch(0, true); await _wait(2); ok(st.field.lamps and pl._level[0] == 1.0, "the switch on the desk lights the runway"); pl.room.switch(0, hour < 7.5 or hour > 17.0)
	if hour < 7.5 or hour > 17.0: for i in [1, 2, 3]: pl.room.switch(i, true)
	var f := Airport.CAB_FLOOR_Y; var r: Node3D = pl.room
	var views := {"seat": [r.seat_transform(&"ONE", true), 75.0], "stand": [r.spawn_transform(), 75.0], "desk": [Transform3D(Basis.looking_at(Vector3(0.10, -0.52, -1.0)), r.global_position + Vector3(-0.05, f + 1.45, -1.25)), 62.0], "east": [Transform3D(Basis.looking_at(Vector3(1.0, -0.22, -0.25)), r.global_position + Vector3(-2.3, f + 1.65, 0.6)), 75.0], "bed": [Transform3D(Basis.looking_at(Vector3(-0.85, -0.42, 0.75)), r.global_position + Vector3(-0.35, f + 1.62, -0.35)), 62.0], "office": [Transform3D(Basis.looking_at(Vector3(1.0, -0.42, 0.42)), r.global_position + Vector3(0.75, f + 1.62, 0.45)), 62.0], "book": [Transform3D(Basis.looking_at(Vector3(0.48, -0.86, 0.0), Vector3(1, 0, 0)), r.global_position + Vector3(2.48, f + 1.24, 1.20)), 55.0], "clock": [Transform3D(Basis.looking_at(Vector3(-1.0, -0.35, -0.35)), r.global_position + Vector3(-2.35, f + 0.78, 0.82)), 40.0],
		"south": [Transform3D(Basis.looking_at(Vector3(0.35, -0.2, 1.0)), r.global_position + Vector3(-0.8, f + 1.65, -1.9)), 75.0],
		"tower": [Transform3D(Basis.looking_at(Vector3(-0.55, 0.16, 1.0)), SmallPlace.world(Vector2(-42, 138), 1.8)), 55.0], "air": [Transform3D(Basis.looking_at(Vector3(0.55, -0.34, -1.0)), SmallPlace.world(Vector2(-330, 520), 210.0)), 60.0], "apron": [Transform3D(Basis.looking_at(Vector3(0.7, -0.05, 0.55)), SmallPlace.world(Vector2(-10, 140), 2.0)), 60.0], "window": [Transform3D(Basis.looking_at(Vector3(0.75, -0.10, -0.55)), r.global_position + Vector3(0.6, f + 1.6, -1.3)), 60.0]}
	var look := func(from: Vector2, h: float, to: Vector2, th: float, fov: float) -> Array: var o := SmallPlace.world(from, h); return [Transform3D(Basis.looking_at(SmallPlace.world(to, th) - o), o), fov]
	views.merge({"cafe": look.call(Vector2(146, 190), 1.7, Vector2(126, 216), 2.0, 62.0), "hangar": look.call(Vector2(262, 172), 2.2, Vector2(304, 212), 3.2, 64.0), "mast": look.call(Vector2(-92, 182), 1.7, Vector2(-126, 150), 7.5, 62.0), "lamps": look.call(Vector2(1120, 26), 9.0, Vector2(800, 0), 0.0, 55.0), "stands": look.call(Vector2(150, 110), 14.0, Vector2(232, 200), 0.0, 62.0)})
	if scene == "engine": for q in st.field.planes: if q.phase == &"stuck": var e: Vector2 = q.p; views["trouble"] = look.call(e + Vector2(-34, 22), 2.2, e, 1.2, 50.0); views["trouble_tower"] = look.call(Vector2(0, 176), 13.7, e, 0.0, 22.0)
	if scene == "birds": views["birds"] = look.call(Vector2(st.field.birds.x - 24.0, 15), 1.5, Vector2(st.field.birds.x, 0), 0.3, 40.0)
	if a.has("up"): st.field.birds.until = -1.0; pl._up = float(a.up); pl._flock.visible = true; views["birds"] = look.call(Vector2(st.field.birds.x - 46.0, 30), 2.0, Vector2(st.field.birds.x, -30), 14.0, 50.0)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out); var only := str(a.get("only", "")).split(",", false); var v: Window = tree.root
		for k: String in views:
			if not only.is_empty() and not k in only: continue
			cam.global_transform = views[k][0]; cam.fov = views[k][1]; (r as SmallRoom).chair.transform = Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.05, f, -1.15)) if k != "seat" else Transform3D(Basis(), Vector3(-0.08, f, -1.52)); RenderingServer.render_loop_enabled = true; await _wait(int(a.get("frames", "40"))); await RenderingServer.frame_post_draw
			var im := v.get_texture().get_image(); if im != null: im.save_png(out.path_join(k + ".png")); print("SHOT ", k); RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; pl.queue_free(); cam.queue_free(); st.queue_free(); main.queue_free(); Game.tower = null; Game.state = Game.State.MENU; await _wait(3); return bad
