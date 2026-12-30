extends RefCounted
## The curved desks of the four stations: every screen stands on its desk, faces the chair, overlaps no other and hides neither runway; the metal strips lie on the wood side of the glass.
## --out=DIR [--shots=seat,room,back] pictures of one desk alone with its real screens (needs a display). --desk=TWR
const P := preload("res://tower/station_places.gd")
var f := []
func ok(c: bool, t: String) -> void: if not c: f.append(t)

func run() -> Array:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for st: String in P.DESKS:
		var base := P.at(P.DESKS[st]); var eye := base * Vector3(0, P.EYE, 0); var boxes := []
		for k: String in P.SCREENS[st]:
			var id: String = P.SCREENS[st][k]; ok(PanelRegistry.P.has(id), "%s: no screen %s in the registry" % [st, id]); ok(TowerLayout.PANELS.has(id), "%s: %s has no place" % [st, id])
			if not PanelRegistry.P.has(id) or not TowerLayout.PANELS.has(id): continue
			var t := TowerLayout.xf(TowerLayout.PANELS[id]); var sz: Vector2 = PanelRegistry.P[id].size; var to := (eye - t.origin); var turn := rad_to_deg(to.normalized().angle_to(t.basis.z))
			ok(turn < (62.0 if k.begins_with("bar") else 42.0), "%s: %s is seen from %.0f degrees aside" % [st, id, turn]); ok(to.length() < 1.45 and to.length() > 0.7, "%s: %s is %.2f m away" % [st, id, to.length()])
			var res: Vector2i = PanelRegistry.P[id].res; ok(absf(float(res.x) / res.y - sz.x / sz.y) < 0.02, "%s: %s is stretched" % [st, id])
			for y in [-0.5, 0.5]: var c := base.affine_inverse() * (t * Vector3(0, y * sz.y, 0)); var down := rad_to_deg(atan2(P.EYE - c.y, Vector2(c.x, c.z).length())); ok(down > 10.5, "%s: %s reaches %.1f degrees below the horizon, it hides the runway" % [st, id, down])
			boxes.append([id, t, sz])
		for i in boxes.size(): for j in range(i + 1, boxes.size()):
			var l: Transform3D = boxes[i][1].affine_inverse() * boxes[j][1]
			for x in [-0.5, 0.0, 0.5]: for y in [-0.5, 0.0, 0.5]:
				var q: Vector3 = l * Vector3(x * boxes[j][2].x, y * boxes[j][2].y, 0.0); ok(not (absf(q.x) < boxes[i][2].x * 0.5 and absf(q.y) < boxes[i][2].y * 0.5 and absf(q.z) < 0.02), "%s: %s lies in %s" % [st, boxes[j][0], boxes[i][0]])
		if st != "APP": # from the cab both runways, over the desk, along their whole middle part
			for rw: String in ["27L", "27R"]:
				var r: Dictionary = Airport.RWY[rw]; var e := eye + Airport.TOWER_POS; var down := rad_to_deg(atan2(e.y, absf(e.z - (r.thr.z + r.width * 0.5)))); ok(down < 13.0 - 1.5 or st == "DEL", "%s: the desk covers runway %s, %.1f degrees down" % [st, rw, down])
		await _strips(st, base)
	if a.has("out") and DisplayServer.get_name() != "headless": await _pictures(a)
	return f

## The metal strips with the real controls rest on the slope: above the wood, clear of each other.
func _strips(st: String, base: Transform3D) -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var l := []
	for k: String in ["voice", "planes", "large", "second", "talk"]:
		var id: String = P.SCREENS[st][k]; var p := PanelScreen.new().setup(id); tree.root.add_child(p); p.transform = TowerLayout.xf(TowerLayout.PANELS[id]); await tree.process_frame
		if p.strip != null:
			var g: Transform3D = p.transform * p.strip.transform; var b := []
			for x: float in [-0.5, 0.5]: for y: float in [-0.5, 0.5]: var c := base.affine_inverse() * (g * Vector3(p.strip.width * x, p.strip.high * y, -0.010)); b.append(c); ok(c.y > P.TOP + 0.002, "%s: the strip of %s sinks %.0f mm into the wood" % [st, id, (P.TOP - c.y) * 1000.0])
			l.append([id, g, Vector2(p.strip.width, p.strip.high)])
		else: ok(false, "%s: no controls under %s" % [st, id])
		p.queue_free()
	for i in l.size(): for j in l.size():
		if i == j: continue
		for x in [-0.5, -0.25, 0.0, 0.25, 0.5]: for y in [-0.5, 0.0, 0.5]:
			var q: Vector3 = (l[i][1] as Transform3D).affine_inverse() * (l[j][1] * Vector3(l[j][2].x * x, l[j][2].y * y, 0.0)); ok(not (absf(q.x) < l[i][2].x * 0.5 and absf(q.y) < l[i][2].y * 0.5 and absf(q.z) < 0.03), "%s: the strips of %s and %s touch" % [st, l[i][0], l[j][0]])

func _pictures(a: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var st: String = a.get("desk", "TWR"); var root := Node3D.new(); tree.root.add_child(root); Game.building = Building.new()
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false
	for i in 3000: Sim.step(0.1)
	var d := StationDesk.new().setup(st); root.add_child(d); var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.62, 0.70); env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX; root.add_child(env)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(8, 8); fl.mesh = pl; var m := StandardMaterial3D.new(); m.albedo_color = Color(0.20, 0.19, 0.18); fl.material_override = m; fl.transform = d.transform; root.add_child(fl)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-42, 150, 0); sun.light_energy = 0.8; root.add_child(sun)
	for k: String in P.SCREENS[st]: var id: String = P.SCREENS[st][k]; var p := PanelScreen.new().setup(id); root.add_child(p); p.transform = TowerLayout.xf(TowerLayout.PANELS[id])
	var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	for i in 30: await tree.process_frame
	for v: String in a.get("shots", "seat,room").split(","):
		var q: Array = {"seat": [Vector3(0, P.EYE, 0.05), Vector3(0, 0.93, -0.95), 72.0], "room": [Vector3(1.55, 1.75, 1.35), Vector3(0, 0.80, -0.70), 52.0], "back": [Vector3(-1.4, 1.7, -2.6), Vector3(0, 0.75, -0.70), 50.0], "left": [Vector3(0.1, 1.40, 0.0), Vector3(-0.75, 0.85, -0.55), 60.0]}[v]
		cam.global_transform = d.transform * Transform3D(Basis.IDENTITY, q[0]).looking_at(q[1]); cam.fov = q[2]
		for i in 6: await tree.process_frame
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, st, v]); print("SHOT ", v)
	root.queue_free(); await tree.process_frame
