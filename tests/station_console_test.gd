extends RefCounted
## The curved desks of the four stations: every screen stands on its desk, faces the chair, overlaps no other and hides neither runway; the metal strips lie on the wood side of the glass.
## --out=DIR [--shots=seat,room,back] pictures of one desk alone with its real screens (needs a display). --desk=TWR
## --states=calm,rush,picked,emergency,storm,fault  one set of pictures for each, with you at the desk.  --flat  every screen for itself as well, pixel for pixel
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

const STATES := {"calm": 240.0, "rush": 1900.0, "picked": 1950.0, "emergency": 2000.0, "storm": 1500.0, "fault": 1500.0, "mixed": 1700.0, "blind": 1500.0, "standby": 900.0, "asked": 900.0}      ## seconds into the shift
const EVERY := ["DEL", "GND", "TWR", "APP"]
func _run(s: float) -> void: var d := 0.25 if s > 100.0 else 0.1; for i in int(s / d): Sim.step(d); Radio._process(d)
func _staff(who: String) -> void:
	var d := {}; for p in EVERY: d[StringName(p)] = who
	Game.staffing = d; Bus.staffing_changed.emit()
func _begin(weather: String, hour: float) -> void:
	Game.building = Building.new(); Game.start_shift({"seed": 21, "hour": hour, "weather": weather, "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false

## Lets the shift run up to the state that is asked for. The last minute the player has all desks: callers wait.
func _to(state: String, st: String) -> void:
	if state in ["asked", "emergency"] and Sim.events != null and Sim.events.current.has("step"): _trouble(state); return      # the same crew, a little later
	const WX := {"storm": "storm", "fault": "rain", "mixed": "fair", "blind": "fog"}
	if WX.has(state) or Sim.time > STATES[state]: _begin(WX.get(state, "fair"), 16.0 if WX.has(state) else 17.0)
	if state == "mixed": Sim.set_runway_config({"flow": "WEST", "arr": ["27R", "27L"], "dep": ["27R", "27L"]})
	_staff("AI"); _run(maxf(0.0, STATES[state] - 60.0 - Sim.time)); _staff("PLAYER"); Game.set_active_position(StringName(st)); Game.select(null); _run(60.0)
	match state:
		"picked":
			var pick: Aircraft = null
			for n in 40: # until somebody calls this desk
				for x: Aircraft in Sim.aircraft: if x.request != &"" and x.controller == StringName(st) and (pick == null or x.phase == Aircraft.Phase.HOLD_SHORT): pick = x
				if pick != null: break
				_run(10.0)
			Game.select(pick); _run(2.0)
		"standby", "asked", "emergency": # a crew that only said "stand by" / one that has declared and was asked two things, chosen / one that has declared, nobody chosen. --kind=engine
			var kinds: Array = ["gear", "engine", "medical", "fuel"]; for q in OS.get_cmdline_user_args(): if q.begins_with("--kind="): kinds = [q.trim_prefix("--kind=")]
			for k in kinds: if Sim.events.trigger(k, {"fire": true}): break
			_run(8.0); _trouble(state)
		"storm": PanelCommon.set_closed("09R/27L", true, "lightning damage"); _run(20.0)
		"blind": # no radar, no ground radar, no flight data
			for k in ["radar_a", "radar_b", "surface", "flight_a", "flight_b"]: Game.building.break_part(k)
			for i in 900: Game.building.step(0.1); Sim.step(0.1); Radio._process(0.1)
		"fault": Game.building.break_part("radio_main"); Game.building.fail_mains(); for i in 40: Game.building.step(0.1)

func _trouble(state: String) -> void:
	var a: Aircraft = Sim.events.current.ac
	if state != "standby" and float(Sim.events.current.get("declared", -1.0)) < 0.0: trouble_called(a, _run)
	Game.select(a if state != "emergency" else null); print("trouble: ", a.callsign, " ", Sim.events.current.kind, " with ", a.controller, ", said: ", Sim.events.current.get("said", {}))

## Runs on until the crew has called for help and has answered two questions.
static func trouble_called(a: Aircraft, run: Callable) -> void:
	var n := 0
	while float(Sim.events.current.get("declared", -1.0)) < 0.0 and n < 40: n += 1; run.call(5.0)
	run.call(12.0)
	for w in ["nature", "souls"]: Radio.transmit(a.controller, a, [{"t": "ASK", "what": w}]); run.call(16.0)

func _pictures(a: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var st: String = a.get("desk", "TWR"); var root := Node3D.new(); tree.root.add_child(root); RenderingServer.render_loop_enabled = false
	var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); var field := AirportSystems.new(); tree.root.add_child(field); _begin("fair", 17.0); var list: Array = a.get("states", "calm").split(",")
	var d := StationDesk.new().setup(st); root.add_child(d); var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.62, 0.70); env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX; root.add_child(env)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(8, 8); fl.mesh = pl; var m := StandardMaterial3D.new(); m.albedo_color = Color(0.20, 0.19, 0.18); fl.material_override = m; fl.transform = d.transform; root.add_child(fl)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-42, 150, 0); sun.light_energy = 0.8; root.add_child(sun)
	for k: String in P.SCREENS[st]: var id: String = P.SCREENS[st][k]; var p := PanelScreen.new().setup(id); root.add_child(p); p.transform = TowerLayout.xf(TowerLayout.PANELS[id])
	var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	for state: String in list:
		_to(state, st)
		for i in 40: await tree.process_frame
		RenderingServer.render_loop_enabled = true
		for i in 8: await tree.process_frame
		if a.has("flat"): for p in root.get_children(): if p is PanelScreen: p.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var q := 0
		for v: String in a.get("shots", "seat,room").split(",", false): q += 1; await _shoot(tree, cam, d, "%s/%s_%s_%s.png" % [a.out, st, state, v], v)
		if a.has("flat"):
			for i in 3: await tree.process_frame
			await RenderingServer.frame_post_draw
			for p in root.get_children(): if p is PanelScreen: p.viewport.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, p.id, state])
		RenderingServer.render_loop_enabled = false; print("STATE ", state, " ", q)
	RenderingServer.render_loop_enabled = true; Game.select(null); brain.queue_free(); field.queue_free(); root.queue_free(); await tree.process_frame

func _shoot(tree: SceneTree, cam: Camera3D, d: Node3D, to: String, v: String) -> void:
	var q: Array = {"seat": [Vector3(0, P.EYE, 0.05), Vector3(0, 0.93, -0.95), 72.0], "room": [Vector3(1.55, 1.75, 1.35), Vector3(0, 0.80, -0.70), 52.0], "back": [Vector3(-1.4, 1.7, -2.6), Vector3(0, 0.75, -0.70), 50.0], "left": [Vector3(0.1, 1.40, 0.0), Vector3(-0.75, 0.85, -0.55), 60.0]}[v]
	cam.global_transform = d.transform * Transform3D(Basis.IDENTITY, q[0]).looking_at(q[1]); cam.fov = q[2]
	for i in 2: await tree.process_frame
	await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png(to); print("SHOT ", v)
