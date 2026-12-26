extends RefCounted
## Pictures of the machine rooms in the real shells of the floors (or a plain box while those are missing). Needs a display, skipped when headless:
##   xvfb-run godot ... res://tests/runner.tscn -- --suite=machines_shots --out=DIR --shots=hall,telecom,p:strings,ill:water,dark:plant
## "p:<panel>" = straight on, "ill:" = with every trouble at once, "dark:" = no electricity but the batteries, "card:" / "battery:" = something in the hand.
const VIEWS := {   ## level, from, to, field of view (tower coordinates)
	"hall": ["10", Vector3(-1.0, 42.88, 0.9), Vector3(0.6, 41.9, -4.0), 74], "hall_b": ["10", Vector3(4.6, 42.88, 0.4), Vector3(-2.4, 41.9, -4.2), 74], "aisle": ["10", Vector3(-4.3, 42.85, -3.4), Vector3(2.0, 42.1, -3.4), 72], "hall_back": ["10", Vector3(0.0, 42.85, -6.2), Vector3(-1.6, 42.0, 1.0), 76],
	"telecom": ["10", Vector3(1.55, 42.88, 2.75), Vector3(5.4, 42.0, 4.2), 76], "telecom_b": ["10", Vector3(5.6, 42.88, 4.4), Vector3(1.6, 42.0, 2.6), 76], "battery": ["10", Vector3(-0.6, 42.88, 4.35), Vector3(-0.8, 41.9, 6.8), 78],
	"plant": ["B", Vector3(-4.6, -34.32, 1.9), Vector3(1.0, -35.0, -4.0), 76], "plant_b": ["B", Vector3(8.2, -34.32, 0.2), Vector3(-2.0, -35.0, -4.6), 76], "plant_c": ["B", Vector3(-0.6, -34.32, 5.6), Vector3(-1.2, -35.0, -3.0), 78], "west": ["B", Vector3(-2.0, -34.32, -0.6), Vector3(-8.0, -35.0, -3.4), 74],
	"workshop": ["B", Vector3(3.5, -34.32, 2.5), Vector3(7.6, -35.0, 4.4), 78], "leak": ["B", Vector3(2.6, -34.4, -2.6), Vector3(3.0, -35.8, -5.6), 66]}

class _Stand extends Node3D:
	var mats: TowerMaterials

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var out: String = a.get("out", "user://"); var bad := []; var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "systems"}; tree.root.add_child(main)
	for i in 4: await tree.process_frame
	var sys: TowerSystems = main.mods.systems; var stage := Node3D.new(); main.add_child(stage)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.02, 0.022, 0.026); e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.adjustment_enabled = true; e.adjustment_saturation = 1.10; e.adjustment_contrast = 1.04; e.ssao_enabled = true; e.ssao_radius = 0.5; e.ssao_intensity = 1.6; e.ssao_light_affect = 0.08
	e.glow_enabled = true; e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; e.glow_intensity = 0.34; e.glow_strength = 0.95; e.glow_hdr_threshold = 1.35; e.glow_hdr_scale = 1.6
	for i in 7: e.set_glow_level(i, [0.0, 0.7, 1.0, 0.7, 0.35, 0.0, 0.0][i])
	we.environment = e; stage.add_child(we); Game.reset_lighting()
	var shell := _shell(stage); var m := MachineRooms.new().setup(Game.building, stage, sys); if m.get_parent() == null: stage.add_child(m)
	var cam := Camera3D.new(); cam.near = 0.03; cam.far = 200.0; stage.add_child(cam); cam.make_current(); var probe := ReflectionProbe.new(); probe.box_projection = true; probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; probe.update_mode = ReflectionProbe.UPDATE_ONCE; probe.max_distance = 60.0; stage.add_child(probe)
	for n in a.get("shots", "hall").split(",", false):
		var q := Array(n.split(":")); var v: String = q.pop_back(); Game.start_shift({"seed": 3, "hour": 14.0, "events": false, "dynamic_weather": false, "empty": true, "trouble": 0.0}); Sim.running = false; m._follow(); var w: TowerWorks = sys.works
		if "dark" in q: sys.b.set_gen_mode("OFF"); sys.b.set_gen2_mode("OFF"); w.power.line_ok = {"A": false, "B": false}; w.power._line_t = {"A": 900.0, "B": 900.0}
		if "ill" in q:
			for p in w.parts: if p != "house": for k in SystemTrouble.KINDS: if SystemTrouble.KINDS[k].get("part", "") == p and not w.active.has(k) and w.can(k, p): w.begin({"kind": k, "part": p, "opts": {}})
			w.water.puddle = 0.6
		if "gen" in q: sys.b.set_gen2_mode("RUN")
		for i in (240 if "gen" in q else 20): Sim.time += 0.5; sys._sim_t = Sim.time; sys.advance(0.5)
		if "card" in q: m.show_level("10"); m.touch("spare_card")
		if "battery" in q: m.show_level("10"); m.touch("spare_battery")
		var l := "10"
		if MachinePlaces.PANELS.has(v):
			var p: Dictionary = MachinePlaces.PANELS[v]; l = p.level; var t := MachineRooms.xf(p.at); var box := AABB(); var first := true
			for mi in m.panels[v].find_children("*", "MeshInstance3D", true, false): var bb: AABB = m.panels[v].global_transform.affine_inverse() * mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb(); box = bb if first else box.merge(bb); first = false
			var mid := box.get_center(); var h := maxf(box.size.y, box.size.x * 9.0 / 16.0) * 1.06; cam.fov = 44.0; var dist := h * 0.5 / tan(deg_to_rad(22.0)); mid.z = box.end.z; var nz := t.basis.z.normalized(); cam.global_transform = Transform3D(Basis.looking_at(-nz, t.basis.y.normalized()), t * mid + nz * dist)
		elif VIEWS.has(v): var w2: Array = VIEWS[v]; l = w2[0]; cam.fov = w2[3]; cam.global_position = w2[1]; cam.look_at(w2[2])
		else: bad.append("no view " + v); continue
		m.show_level(l); for k in shell: if k != "mats": shell[k].visible = k == l
		var y: float = MachineRooms.LEVELS[l]; var r := (MachineRooms.COOL if l == "10" else MachineRooms.WARM) * (0.0 if "dark" in q else 1.0); probe.position = Vector3(0, y + 1.6, -2.9 if cam.position.z < 1.3 or l == "B" else 4.3); probe.size = Vector3(18.3, 4.4, 14.3) if l == "B" else Vector3(14.7, 3.1, 8.75 if cam.position.z < 1.3 else 5.9); probe.max_distance = 60.0 + randf()
		if shell.has("mats"): shell.mats.set_in("sky_l", Vector3.ZERO); for k in ["room_l", "room_l2"]: shell.mats.set_in(k, r + Vector3(0.7, 0.8, 1.0) * (0.035 if "dark" in q else 0.0))
		if shell.has("mats"): shell.mats.set_in("lamp_l", Vector3(1.0, 0.76, 0.5) * 0.3 * (0.0 if "dark" in q else 1.0)); shell.mats.set_glow("downlight", r * 5.5)
		m.mats_up.light(Vector3(0.62, 0.72, 0.85) * 0.5, Vector3(1.0, 0.88, 0.72) * 0.8, Vector3(1.0, 0.70, 0.42) * 0.3); m.mats_up.get_mat("body")
		for i in 26: m._process(0.1); m.poll(); m.light(); if i % 3 == 0: await tree.process_frame
		for i in 12: await tree.process_frame
		cam.make_current(); RenderingServer.render_loop_enabled = true; for i in int(a.get("frames", "8")): await tree.process_frame
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("%s/%s.png" % [out, n.replace(":", "_")]); RenderingServer.render_loop_enabled = false
		print("SHOT ", n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	Game.to_menu(); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; Game.reset_lighting(); return bad

## The rooms of tools/make_floors.py with their own materials, or two grey boxes.
func _shell(stage: Node3D) -> Dictionary:
	var o := {}
	if ResourceLoader.exists("res://assets/floors/l10.glb") and ResourceLoader.exists("res://floors/floors.gd"):
		var fl: Node = load("res://floors/floors.gd").new(); fl.mats = TowerMaterials.new(); if "tower" in fl and Game.tower != null: fl.tower = Game.tower
		if Game.tower == null: fl.tower = _Stand.new(); fl.tower.mats = TowerMaterials.new()
		fl._own_materials(); o.mats = fl.mats
		for l in {"10": "l10", "B": "lb"}:
			var root := Node3D.new(); stage.add_child(root); o[l] = root
			for q in fl._meshes({"10": "l10", "B": "lb"}[l]):
				if q[0] in ["glass", "veil", "ext"]: q[2].free(); continue
				root.add_child(q[2]); fl._dress(q[2], q[1], fl.mats)
		fl.free(); return o
	for l in ["10", "B"]:
		var c := CSGBox3D.new(); c.size = Vector3(14.6, 3.0, 14.6) if l == "10" else Vector3(18, 4.2, 14); c.flip_faces = true; c.position.y = MachineRooms.LEVELS[l] + c.size.y * 0.5; var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.5, 0.5, 0.5); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; c.material = mt; stage.add_child(c); o[l] = c
	return o
