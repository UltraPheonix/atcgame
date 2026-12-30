extends RefCounted
## Light before and after, in one run, for review. Does nothing headless:
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=light_shots --out=/tmp/x --set="name|hour|preset|yaw,pitch,fov|x,y,z;..." [--old=/tmp/screen_before.gdshader]
## Every item gives name_a.png (the settings this game had before) and name_b.png (now). "cards" is a dark screen page with grey fields.
var env: Environment
var w: Node3D

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var vp := tree.root.get_viewport()
	RenderingServer.render_loop_enabled = false
	w = load("res://world/world.gd").new(); tree.root.add_child(w); env = w.env
	var land: Array = a.set.split(";"); var field: Node3D = null
	if land.any(func(x: String) -> bool: return not x.begins_with("cards")):
		field = load("res://airfield/airfield.gd").new(); tree.root.add_child(field); load("res://core/mock_traffic.gd").populate(); tree.root.add_child(load("res://aircraft/aircraft_layer.gd").new())
	var cam := Camera3D.new(); tree.root.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current(); Game.set_state(Game.State.SHIFT); Sim.running = false
	var card := _cards(); card.visible = false; cam.add_child(card); card.position = Vector3(0, 0, -0.35)
	for it: String in land:
		var p: PackedStringArray = it.split("|"); Sim.hour = float(p[1]); Sim.wx = WeatherState.from_preset(p[2]); card.visible = p[0] == "cards"
		var e := p[4].split(",") if p.size() > 4 else PackedStringArray(["0", "81.7", "92"]); cam.position = Vector3(float(e[0]), float(e[1]), float(e[2]))
		for k in ["a", "b"]:
			var v: PackedStringArray = p[3].split("/")[0 if k == "a" else -1].split(","); cam.rotation_degrees = Vector3(float(v[1]), -float(v[0]), 0); cam.fov = float(v[2])
			w._snap = true; w.set_process(true); await tree.process_frame; await tree.process_frame; w.set_process(false)
			if field: field.lights.snap(); field.buildings.set_floods(field.lights.level[AfLights.APRON], Settings.quality())
			_old(k == "a", field, card, a.get("old", ""))
			RenderingServer.render_loop_enabled = true; vp.scaling_3d_scale = 0.12
			for i in 13: await tree.process_frame
			vp.scaling_3d_scale = 1.0
			for i in 2: await tree.process_frame
			await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, p[0], k]); RenderingServer.render_loop_enabled = false; print("shot ", p[0], "_", k)
	return []

## A dark page as the desks show it: background, two layers, middle grey, white, with the values the designers wrote down.
func _cards() -> MeshInstance3D:
	var img := Image.create(320, 180, false, Image.FORMAT_RGBA8); img.fill(Color8(6, 7, 8)); var c := [[16, 18, 20], [26, 29, 32], [60, 64, 70], [120, 120, 120], [200, 200, 200], [255, 255, 255], [255, 170, 30], [40, 200, 90], [230, 60, 40], [70, 150, 230]]
	for i in 10: img.fill_rect(Rect2i(8 + (i % 5) * 62, 14 + (i / 5) * 82, 56, 70), Color8(c[i][0], c[i][1], c[i][2]))
	img.generate_mipmaps(); var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.62, 0.35); m.mesh = q; var s := ShaderMaterial.new(); s.shader = load("res://core/screen.gdshader")
	s.set_shader_parameter("tex", ImageTexture.create_from_image(img)); s.set_shader_parameter("res", Vector2(320, 180)); m.material_override = s; return m

func _old(on: bool, field: Node3D, card: MeshInstance3D, code: String) -> void:
	WorldGraphics.apply(w.get_viewport(), env, w.sun, w.moon); w.sun.directional_shadow_blend_splits = not on; w.moon.directional_shadow_blend_splits = not on
	env.tonemap_agx_contrast = 1.5 if on else WorldTone.CONTRAST; env.adjustment_contrast = 1.04 if on else 1.0; env.adjustment_saturation = 1.10 if on else WorldTone.SATURATION
	if not on: return
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM); env.ssil_enabled = false
	for l in [w.sun, w.moon]: l.directional_shadow_max_distance = 1700.0; l.directional_shadow_split_1 = 14.0 / 1700.0; l.directional_shadow_split_2 = 230.0 / 1700.0; l.directional_shadow_split_3 = 620.0 / 1700.0
	var hz: Color = w.haze_color; var v := Vector3(hz.r, hz.g, hz.b); w.sky_mat.set_shader_parameter("haze_color", v); w.sky_mat.set_shader_parameter("haze_sun", v)
	env.fog_light_color = hz.linear_to_srgb(); env.fog_aerial_perspective *= 0.55 / 0.85; env.fog_sun_scatter *= 0.4; var dark := smoothstep(0.2, 1.0, w.night); env.ambient_light_energy = lerpf(1.0, 2.3, dark); w.moon.light_energy *= 0.34 / 0.18
	if field:
		for s: SpotLight3D in field.buildings.floods: s.rotation_degrees.x = -38.0; s.spot_range = 135.0; s.spot_angle = 66.0; s.spot_attenuation = 0.9; s.spot_angle_attenuation = 0.55; s.light_color = Color(1.0, 0.90, 0.76); s.shadow_enabled = false; s.light_energy *= 95.0 / 163.0
	if code != "": var sh := Shader.new(); sh.code = FileAccess.get_file_as_string(code); (card.material_override as ShaderMaterial).shader = sh
