extends RefCounted
## Flaws of the tower and its rooms that were found by hunting or by the owner, each with the check that finds it again.
var f := []
var tree: SceneTree
var main: Node3D
var p: Node3D
var t: Node3D

func check(ok: bool, what: String) -> void: if not ok and not f.has(what): f.append(what)
func frames(n: int) -> void: for i in n: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; await frames(6); p = Game.player; t = Game.tower
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.0, "dynamic_weather": false}); await frames(6)
	for part in ["stairs", "chair", "answers", "quiet", "machines", "promised"]:
		var was := f.size(); var t0 := Time.get_ticks_msec(); await call("_" + part); print("  %-12s %s, %d ms" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was), Time.get_ticks_msec() - t0])
	Game.to_menu(); await frames(2); main.queue_free(); await frames(2)
	return f

func key(k: Key) -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); Input.flush_buffered_events(); await frames(2)

# ------------------------------------------------------------------ keys
## In the chair: Esc pauses and leaves him in it, and the number of his own desk does not make him get up.
func _chair() -> void:
	p.go_to_position(&"TWR"); await frames(100); p.sit(t.chairs[&"TWR"]); await frames(100); check(p.seated != null, "he does not sit"); if p.seated == null: return
	check(absf(p.seated.get_child(0).rotation.y) < 0.01, "the chair is askew under him")
	for id in t.chairs:
		var ch: TowerChair = t.chairs[id]; if ch.occupied or ch is FloorChair: continue
		check(absf(ch.get_child(0).rotation.y - clampf(angle_difference(ch.transform.basis.get_euler().y, ch._desk.basis.get_euler().y), -0.2, 0.2)) < 0.02, "%s does not start turned towards its desk" % id)
	await key(KEY_3); await frames(60); check(p.seated != null and p.seated.pos_id == &"TWR", "the key of his own desk makes him get up")
	await key(KEY_ESCAPE); check(Game.state == Game.State.PAUSED, "Esc in the chair does not pause"); check(p.seated != null, "Esc makes him get up")
	if Game.state != Game.State.SHIFT: await key(KEY_ESCAPE)
	await frames(4); check(Game.state == Game.State.SHIFT, "Esc does not go on with the shift"); p.stand_up(); await frames(60)

## + and - zoom while he leans in to a screen: then they are no answer to a crew.
func _answers() -> void:
	var s := AirportSystems.it; check(s != null, "no airport"); if s == null: return
	var l := LinkPrompt.new(); l.sys = s; s.add_child(l)      # without a screen the game makes none
	var had: Array = s.questions.duplicate(); s.questions.clear(); s.questions.append({"id": 991, "text": "May we go on the runway?", "note": "", "yes": "Let them on", "no": "Not now", "urgent": false, "t": 60.0, "left": 60.0, "done": Callable()}); var here: bool = s.prompt_here; s.prompt_here = true
	l._process(0.1); var e := InputEventKey.new(); e.physical_keycode = KEY_EQUAL; e.pressed = true
	p.focused_panel_id = "radar_twr"; l._unhandled_key_input(e); check(s.questions.any(func(q: Dictionary) -> bool: return q.id == 991), "zooming in on a screen lets a crew on the runway"); p.focused_panel_id = ""
	l._unhandled_key_input(e); check(not s.questions.any(func(q: Dictionary) -> bool: return q.id == 991), "on his feet + is no answer any more"); l.free()
	s.questions.assign(had); s.prompt_here = here; check(Controls.sign_on(KEY_EQUAL) != "" and Controls.sign_on(KEY_BRACKETRIGHT).length() == 1, "no sign for a key")

## In the pause and under the report nothing howls and no telephone rings.
func _quiet() -> void:
	var fx: Node = Game.main.mods.systems.room.fx; var h := Hotline.main(); check(h != null, "no telephone"); if h == null: return
	h.calls.append({"id": 990, "rings": true, "urgent": true, "who": "fire", "text": "", "t": h.field.time, "line": "fire", "topic": "fire", "job": 0}); var d: DeskPhone = tree.root.find_children("*", "DeskPhone", true, false)[0]
	Game.state = Game.State.PAUSED; fx._process(0.05); d._rings = 0; d._ring = 0.0
	for n in fx._loops: check(fx._loops[n] == null or fx._loops[n].stream_paused, "%s goes on in the pause" % n)
	for i in 60: d._state(h, 0.15)
	check(d._rings == 0, "the telephone rings in the pause"); Game.state = Game.State.SHIFT; fx._process(0.05); for n in fx._loops: check(fx._loops[n] == null or not fx._loops[n].stream_paused, "%s stays silent after the pause" % n)
	h.calls = h.calls.filter(func(c: Dictionary) -> bool: return c.get("id", 0) != 990)

# ------------------------------------------------------------------ machines
func _machines() -> void:
	var win: Dictionary = SystemPlaces.ALARM_WINDOWS; check("transformer" in win.machines.alarms and not "transformer" in win.mains.alarms, "a warm transformer says that the mains failed")
	# every trouble that somebody can be sent for says so in the monitoring centre
	var w: TowerWorks = Game.main.mods.systems.works; check(w != null, "no machines"); if w == null: return
	for kind: String in ["server_hang", "cooling_fails", "power_cut_gen_fails"]:
		var had: Dictionary = w.active.duplicate(); w.active[kind] = {"kind": kind}; var ids := []
		for k in w.parts: for q in w.parts[k].status(): if TowerWorks._about(kind, q.id) and w.active[kind].get("part", "house") == k: ids.append(q.id)
		check(not ids.is_empty(), "nobody can be sent for %s" % kind); w.active = had

	# the things in the basement are solid: one could walk through the red pipe, the trolleys and the shelves
	var sp := t.get_world_3d().direct_space_state; TowerFloors.it._show(&"B"); await tree.physics_frame; await tree.physics_frame
	for q in [["pipe", Vector3(3.34, -34.6, 0.83)], ["trolley", Vector3(8.15, -35.5, 0.48)], ["cupboard", Vector3(2.46, -35.4, 5.72)], ["shelf", Vector3(-2.0, -35.0, 4.45)]]:
		var o := PhysicsPointQueryParameters3D.new(); o.position = t.to_global(q[1]); check(not sp.intersect_point(o).is_empty(), "one walks through the %s in the basement" % q[0])
	TowerFloors.it._show(&"12")

# ------------------------------------------------------------------ what the menu promises
func _promised() -> void:
	var cfg: Dictionary = {}; for q: Dictionary in preload("res://ui/main_menu.gd").SCENARIOS: if q.id == "night": cfg = q.cfg.duplicate(true)
	check(cfg.get("event", "") == "engine", "Night freight promises no engine"); cfg.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}      # somebody has to let them take off
	for sd in [5, 11]:
		cfg.seed = sd; Game.start_shift(cfg.duplicate(true)); await frames(2); Sim.running = false; var first := ""
		for i in 8000:
			Sim.step(0.25); if not Sim.events.history.is_empty(): first = Sim.events.history[0].kind; break
		check(first == "engine", "the first thing to happen in Night freight is '%s'" % first); print("    seed %d: the bad engine after %.0f of %.0f minutes" % [sd, Sim.time / 60.0, float(cfg.minutes)])

# ------------------------------------------------------------------ the stairs between the top room and the radar room
const TOP := Vector3(2.9, 50.0, 3.48)            ## the edge of the top step, the landing, the last step (tools/make_tower.py)
const WAY := [Vector3(4.2, 50, 3.48), TOP, Vector3(0.04, 47.84, 3.48), Vector3(-0.96, 47.84, 3.48), Vector3(-4.32, 45.5, 3.48), Vector3(-4.6, 45.5, 3.4)]
const RAYS := 220
var solid := []                                  ## [name, TriangleMesh, corners, tower -> mesh, which faces are left out: 0 the backs, 2 none, box in the tower, pane, node]

## Everything that is drawn in the two rooms, as triangles. What throws nothing but a shadow and what one can look through is not a wall.
func _solids() -> void:
	for mi: MeshInstance3D in tree.root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		var to: Transform3D = mi.global_transform.affine_inverse() * t.global_transform; var box: AABB = to.affine_inverse() * mi.get_aabb(); if not box.intersects(AABB(Vector3(-9, 44, -9), Vector3(18, 11, 18))): continue
		var m: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0); var cull := 0; var pane := false
		if m is ShaderMaterial and m.shader != null:
			var file: String = m.shader.resource_path.get_file(); pane = file in ["glass.gdshader", "rain_glass.gdshader"] or file == "clear.gdshader" and mi.get_parent().name == "door"      # the balcony door is a window as well
			if not pane and ("blend_premul_alpha" in m.shader.code or "blend_add" in m.shader.code): continue
			cull = 2 if "cull_disabled" in m.shader.code else 0
		elif m is StandardMaterial3D:
			if m.transparency > 0: continue
			cull = 2 if m.cull_mode == BaseMaterial3D.CULL_DISABLED else 0
		var tm: TriangleMesh = mi.mesh.generate_triangle_mesh(); if tm != null: solid.append([String(mi.name), tm, tm.get_faces(), to, cull, box.grow(0.01), pane, mi])

## The first face that is drawn, seen from here: [distance, name], and how far a window is. Faces seen from behind are not drawn, so one looks through them.
func _first(e: Vector3, d: Vector3, here: Array) -> Array:
	var best := INF; var what := ""; var pane := INF
	for q: Array in here:
		if not (q[5] as AABB).has_point(e) and not (q[5] as AABB).intersects_ray(e, d): continue
		var to: Transform3D = q[3]; var b := (to.basis * d).normalized(); var h: Dictionary = (q[1] as TriangleMesh).intersect_ray(to * e, b); var n := 0; var v: PackedVector3Array = q[2]
		while not h.is_empty() and n < 60:
			n += 1; var i: int = int(h.face_index) * 3
			if q[6] or q[4] == 2 or (v[i] - v[i + 2]).cross(v[i] - v[i + 1]).dot(b) < 0.0:
				var s := e.distance_to(to.affine_inverse() * (h.position as Vector3))
				if q[6]: pane = minf(pane, s)
				elif s < best: best = s; what = q[0]
				break
			h = (q[1] as TriangleMesh).intersect_ray(h.position + b * 0.0005, b)
	return [best, what, pane]

## "The carpet goes over the stairs" and "when you walk down the stairs you can see through the tower".
func _stairs() -> void:
	_solids(); check(solid.size() > 100, "only %d things in the rooms" % solid.size()); var near := solid.filter(func(q: Array) -> bool: return (q[5] as AABB).intersects(AABB(Vector3(-1.5, 45, 2.95), Vector3(4.35, 5.2, 1.05))) and not q[6] and "dyn_" not in q[0])
	# nothing lies in the opening, nor hangs over a step where a head goes
	var x := -1.4
	while x < 2.86:
		for z: float in [3.04, 3.2, 3.48, 3.76, 3.92]:
			var a := _first(Vector3(x, 50.4, z), Vector3.DOWN, near); check(a[0] > 0.5, "%s lies in the opening of the stairs at %.2f %.2f" % [a[1], x, z])
			var step: float = 50.4 - a[0]; if a[0] < INF: var b := _first(Vector3(x, step + 0.05, z), Vector3.UP, near); check(b[0] > 1.8, "%s hangs %.2f m over the step at %.2f %.2f" % [b[1], b[0], x, z])
		x += 0.13
	# the whole way down, half a metre at a time: every look ends at something that is drawn, or goes out through a window
	var g := PI * (3.0 - sqrt(5.0)); var places := 0
	for i in WAY.size() - 1:
		var n := ceili((WAY[i] as Vector3).distance_to(WAY[i + 1]) / 0.5)
		for k in n + int(i == WAY.size() - 2):
			var e: Vector3 = (WAY[i] as Vector3).lerp(WAY[i + 1], float(k) / n) + Vector3(0, 1.68, 0); var seen: Dictionary = t.seen_from(e); places += 1; var gone := 0; var where := ""
			check(e.x > 2.9 or e.x < -4.0 or seen.cab and seen.radar, "on the steps at %.1v one of the two rooms is not drawn" % e)
			var here := solid.filter(func(q: Array) -> bool: return not (not seen.cab and q[7] in t.in_room.cab or not seen.radar and q[7] in t.in_room.radar))
			for r in RAYS:
				var y := 1.0 - 2.0 * (r + 0.5) / RAYS; var w := sqrt(1.0 - y * y); var d := Vector3(cos(g * r + places) * w, y, sin(g * r + places) * w); var a := _first(e, d, here)
				if (a[0] == INF or (a[1] as String).begins_with("ext__")) and a[2] == INF: gone += 1; where = "%.2v" % d
			check(gone == 0, "from the stairs at %.1v one sees out of the tower without a window: %d of %d looks, for example %s" % [e, gone, RAYS, where])
	check(places > 20, "only %d places on the stairs" % places)
