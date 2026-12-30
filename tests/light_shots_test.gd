extends RefCounted
## Light before and after, in one run of the whole game, for review. Does nothing headless:
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=light_shots --out=/tmp/x --set="name|hour|preset|level|from|to|fov;..."
## level: 12, 11, 10, 9, 8, B or ext; from and to: x,y,z from the floor of that level (ext: from the foot of the tower). "to" and "fov" may be two, before~after.
## Every item gives name_a.png (the light this game had before) and name_b.png (now). Level "cards": a dark screen page with grey fields.
## --surf= and --screen=: files with the shaders of the rooms and of the screens as they were.
var env: Environment
var w: Node3D
var fl: Node
var a := {}
var card: MeshInstance3D
var _now := {}

func run() -> Array:
	var dry := DisplayServer.get_name() == "headless"; if dry and not OS.get_cmdline_user_args().has("--dry"): return []      # --dry: everything but the pictures, to try a list of shots
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	for s in FileAccess.get_file_as_string(a.out + "/args.txt").split("\n", false): a[s.get_slice("=", 0)] = s.substr(s.find("=") + 1)      # options may also stand in this file, one a line
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var vp := tree.root.get_viewport(); RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,airfield,aircraft,vehicles,tower,panels,systems,interior,floors,player"}; tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": 12.0, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.9}); if Sim.has_method("warp"): Sim.warp(300.0)
	w = Game.world; env = w.env; fl = main.mods.get("floors"); var field: Node = main.mods.get("airfield"); var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); card = _cards(); cam.add_child(card); card.position = Vector3(0, 0, -0.35)
	for i in 20: await tree.process_frame
	Sim.running = false; Game.player.set_physics_process(false); Game.player.visible = false
	for it: String in a.set.split(";"):
		var p := it.split("|"); Sim.hour = float(p[1]); Sim.wx = WeatherState.from_preset(p[2]); card.visible = p[3] == "cards"; var l: StringName = &"12" if p[3] in ["ext", "cards"] else StringName(p[3]); fl.go(l)
		var base: Vector3 = Airport.TOWER_POS + Vector3(0, 0.0 if p[3] == "ext" else fl.FLOOR[l], 0)
		for k in ["a", "b"]:
			var n := 0 if k == "a" else -1; cam.fov = float(p[6].split("~")[n]); cam.global_position = base + _v(p[4]); cam.look_at(base + _v(p[5].split("~")[n])); Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0)
			_light(false); w.set_process(true); fl.set_process(true); Game.tower.set_process(true); field.set_process(true); w._snap = true
			for i in 25: cam.make_current(); await tree.process_frame
			field.lights.snap(); field.buildings.set_floods(field.lights.level[AfLights.APRON], Settings.quality())
			if k == "a": _light(true)
			RenderingServer.render_loop_enabled = true; vp.scaling_3d_scale = 0.2
			for i in 12: cam.make_current(); await tree.process_frame
			vp.scaling_3d_scale = 1.0
			for i in 3: cam.make_current(); await tree.process_frame
			if dry: print("dry ", p[0], "_", k, " level ", fl.level, " fog ", env.fog_light_color, " ssao ", env.ssao_radius, " flood ", field.buildings.floods[3].light_energy); continue
			await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, p[0], k]); RenderingServer.render_loop_enabled = false; print("shot ", p[0], "_", k, " at ", Time.get_ticks_msec() / 1000, " s")
	RenderingServer.render_loop_enabled = true; return []

static func _v(s: String) -> Vector3: var c := s.split_floats(","); return Vector3(c[0], c[1], c[2])

## A dark page as the desks show it: background, two layers, middle grey, white, with the values the designers wrote down.
func _cards() -> MeshInstance3D:
	var img := Image.create(320, 180, false, Image.FORMAT_RGBA8); img.fill(Color8(6, 7, 8)); var c := [[16, 18, 20], [26, 29, 32], [60, 64, 70], [120, 120, 120], [200, 200, 200], [255, 255, 255], [255, 170, 30], [40, 200, 90], [230, 60, 40], [70, 150, 230]]
	for i in 10: img.fill_rect(Rect2i(8 + (i % 5) * 62, 14 + (i / 5) * 82, 56, 70), Color8(c[i][0], c[i][1], c[i][2]))
	img.generate_mipmaps(); var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.62, 0.35); m.mesh = q; var s := ShaderMaterial.new(); s.shader = load("res://core/screen.gdshader")
	s.set_shader_parameter("tex", ImageTexture.create_from_image(img)); s.set_shader_parameter("res", Vector2(320, 180)); m.material_override = s; return m

func _code(shader: String, file: String, old: bool) -> void:
	if file == "": return
	var s: Shader = load(shader); if not _now.has(shader): _now[shader] = s.code
	s.code = FileAccess.get_file_as_string(file) if old else _now[shader]

func _light(old: bool) -> void:
	_code("res://core/screen.gdshader", a.get("screen", ""), old); _code("res://tower/surf_in.gdshader", a.get("surf", ""), old)
	WorldGraphics.apply(w.get_viewport(), env, w.sun, w.moon); w.sun.directional_shadow_blend_splits = not old; w.moon.directional_shadow_blend_splits = not old; var t: TowerContacts = Game.tower.get_node("Contacts"); t.visible = not old
	for c: Node3D in Game.tower.chairs.values(): if c.has_node("Contact"): c.get_node("Contact").visible = not old
	env.tonemap_agx_contrast = 1.5 if old else WorldTone.CONTRAST; env.adjustment_contrast = 1.04 if old else 1.0; env.adjustment_saturation = 1.10 if old else WorldTone.SATURATION
	var floods: Array = Game.main.mods.airfield.buildings.floods
	if not _now.has("floods"): _now.floods = floods.map(func(s: SpotLight3D) -> Array: return [s.rotation_degrees.x, s.spot_range, s.spot_angle, s.spot_attenuation, s.spot_angle_attenuation, s.light_color])
	for i in floods.size(): var n: Array = _now.floods[i]; var s: SpotLight3D = floods[i]; s.rotation_degrees.x = n[0]; s.spot_range = n[1]; s.spot_angle = n[2]; s.spot_attenuation = n[3]; s.spot_angle_attenuation = n[4]; s.light_color = n[5]
	if not old: return
	for n: Node in [w, fl, Game.tower, Game.main.mods.airfield]: n.set_process(false)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM); env.ssil_enabled = false; env.ssao_radius = 1.6; env.ssao_intensity = 1.8; RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	for l in [w.sun, w.moon]: l.directional_shadow_max_distance = 1700.0; l.directional_shadow_split_1 = 14.0 / 1700.0; l.directional_shadow_split_2 = 230.0 / 1700.0; l.directional_shadow_split_3 = 620.0 / 1700.0
	var hz: Color = w.haze_color; var v := Vector3(hz.r, hz.g, hz.b); w.sky_mat.set_shader_parameter("haze_away", v); w.sky_mat.set_shader_parameter("haze_sun", v)
	env.fog_light_color = hz.linear_to_srgb(); env.fog_aerial_perspective *= 0.55 / 0.85; env.fog_sun_scatter *= 0.4; var dark := smoothstep(0.2, 1.0, w.night); env.ambient_light_energy = lerpf(1.0, 2.3, dark); w.moon.light_energy *= 0.34 / 0.18
	for s: SpotLight3D in Game.main.mods.airfield.buildings.floods: s.rotation_degrees.x = -38.0; s.spot_range = 135.0; s.spot_angle = 66.0; s.spot_attenuation = 0.9; s.spot_angle_attenuation = 0.55; s.light_color = Color(1.0, 0.90, 0.76); s.shadow_enabled = false; s.light_energy *= 95.0 / 163.0
	var warm := {&"11": Vector3(1.0, 0.88, 0.72) * 0.50, &"9": Vector3(1.0, 0.86, 0.68) * 0.70}
	if warm.has(fl.level): for q in ["room_l", "room_l2"]: fl.mats.set_in(q, warm[fl.level])
	elif fl.level == &"12": Game.tower.mats.set_in("room_l", Vector3(1.0, 0.88, 0.72) * (lerpf(0.30, 0.05, w.night) + 0.06))
