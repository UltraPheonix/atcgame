extends RefCounted
## Photographs of the co-workers on a small empty stage with the tower's light, for judging faces, hands and clothes (needs a display, skipped when headless):
##   AGENT=people tools/gd.sh raw --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=people_booth --out=DIR --who=samuel --shots=face,side,hands --light=day
const LIGHT := {
	"day": {"sky": Vector3(1.28, 1.26, 1.22), "room": Vector3(0.36, 0.32, 0.26), "lamp": Vector3(0.05, 0.034, 0.02), "level": Vector3(0.62, 0.30, 0.08), "sun": 0.0, "bg": Color(0.62, 0.68, 0.72)},
	"sunset": {"sky": Vector3(1.10, 0.86, 0.68), "room": Vector3(0.25, 0.22, 0.18), "lamp": Vector3(0.45, 0.31, 0.19), "level": Vector3(0.62, 0.30, 0.25), "sun": 2.2, "bg": Color(0.55, 0.38, 0.28)},
	"night": {"sky": Vector3(0.05, 0.06, 0.09), "room": Vector3(0.10, 0.088, 0.072), "lamp": Vector3(0.93, 0.65, 0.39), "level": Vector3(0.62, 0.30, 0.45), "sun": 0.0, "bg": Color(0.03, 0.035, 0.05)},
}
const SHOTS := {"face": [Vector3(0.12, 0.0, -1.2), Vector3(0, -0.01, 0), 20.0], "three": [Vector3(0.75, 0.03, -0.94), Vector3(0, -0.01, 0), 20.0], "side": [Vector3(1.2, 0.0, 0.0), Vector3(0, -0.01, 0.03), 20.0], "back": [Vector3(-0.6, 0.12, 1.05), Vector3(0, -0.03, 0.04), 22.0], "eye": [Vector3(0.05, 0.0, -0.5), Vector3(0.0, -0.005, 0), 14.0],
	"body": [Vector3(0.9, -0.35, -3.2), Vector3(0, -0.72, 0), 34.0], "bust": [Vector3(0.45, 0.02, -1.7), Vector3(0, -0.20, 0), 24.0], "rear": [Vector3(-0.9, -0.2, 3.2), Vector3(0, -0.72, 0), 34.0], "chest": [Vector3(0.3, -0.25, -1.0), Vector3(0, -0.38, 0), 24.0], "shoes": [Vector3(0.6, -1.0, -1.3), Vector3(0, -1.5, -0.05), 24.0]}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	tree.root.msaa_3d = Viewport.MSAA_4X
	var st := Node3D.new(); tree.root.add_child(st); var cam := Camera3D.new(); cam.near = 0.02; st.add_child(cam); cam.make_current(); var we := WorldEnvironment.new(); var e := Environment.new(); e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.background_mode = Environment.BG_COLOR; we.environment = e; st.add_child(we)
	var sun := DirectionalLight3D.new(); sun.light_color = Color(1.0, 0.60, 0.32); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 6.0; st.add_child(sun); sun.look_at_from_position(Vector3(-2.0, 0.55, -1.6), Vector3.ZERO)
	for who in a.get("who", "walter,ingrid,samuel,noor").split(","):
		if not PeopleLook.ready_to_use(who): continue
		var o := PeopleLook.build(who); st.add_child(o.root); o.root.position.y = 50.0
		var sk: Skeleton3D = o.skeleton; var eye := (sk.get_bone_global_rest(sk.find_bone("eyeL")).origin + sk.get_bone_global_rest(sk.find_bone("eyeR")).origin) * 0.5 + Vector3(0, 50.0, 0)
		for f in o.far: f.visible = a.has("far")
		for f in o.near: f.visible = not a.has("far")
		for x in ["L", "R"]:       # arms down
			var g := 1.0 if x == "L" else -1.0; sk.set_bone_pose_rotation(sk.find_bone("uarm" + x), Quaternion(Vector3(0, 0, 1), g * 0.72)); sk.set_bone_pose_rotation(sk.find_bone("farm" + x), Quaternion(Vector3(1, 0, 0), 0.25))
		for kv in a.get("shape", "").split(",", false): var q: PackedStringArray = kv.split(":"); for mi in o.near: var i: int = mi.find_blend_shape_by_name(q[0]); if i >= 0: mi.set_blend_shape_value(i, float(q[1]))
		for l in a.get("light", "day").split(","):
			var L: Dictionary = LIGHT[l]; e.background_color = L.bg; sun.visible = L.sun > 0.0; sun.light_energy = L.sun
			for k in o.mats: var m: ShaderMaterial = o.mats[k]; m.set_shader_parameter("sky_l", L.sky); m.set_shader_parameter("room_l", L.room); m.set_shader_parameter("room_l2", L.room); m.set_shader_parameter("lamp_l", L.lamp)
			for mi in o.near + o.far: mi.set_instance_shader_parameter("level", L.level); mi.set_instance_shader_parameter("window", Vector3(-0.55, 0.12, -0.8).normalized() * 0.85); mi.set_instance_shader_parameter("lamp", Vector3(0.3, -0.5, -0.8))
			for n in a.get("shots", "face").split(","):
				var s: Array = SHOTS[n]; cam.fov = s[2]; cam.look_at_from_position(eye + s[0], eye + s[1])
				for i in 3: await tree.process_frame
				await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/%s_%s_%s%s.png" % [a.get("out", "user://"), who, n, l, "_far" if a.has("far") else ""]); print("SHOT ", who, " ", n, " ", l)
		o.root.queue_free()
	st.queue_free(); return []
