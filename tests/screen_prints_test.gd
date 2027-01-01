extends RefCounted
## The fingerprints on a monitor (core/screen.gdshader) are placed once for the whole glass, not in every pixel, and the picture is the same as if they were. The first half looks at the text of the shader;
## the second draws a monitor both ways and compares every pixel. It needs a display and is skipped when headless:
##   xvfb-run godot --resolution 320x180 ... res://tests/runner.tscn -- --suite=screen_prints [--old=FILE: compares and times against the text of an older shader]
const ONE := "prints += finger(m * 0.4, tip[i]);"
const EACH := "{ float a = hash(vec2(float(i), 9.0)) * 2.0 - 1.0; prints += finger(m * 0.4, vec4(vec2(hash(vec2(float(i), 2.0)), 0.25 + 0.7 * hash(vec2(float(i), 5.0))) * vec2(res.x / res.y, 1.0) * 0.4, cos(a), sin(a))); }"
var f := []

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var c := FileAccess.get_file_as_string("res://core/screen.gdshader"); var frag := c.substr(c.find("void fragment()"))
	if not ONE in frag or "hash(vec2(float(i)" in frag: f.append("every pixel works out the place of the fingerprints again")
	if not f.is_empty() or DisplayServer.get_name() == "headless": return f
	var old := ""; for s in OS.get_cmdline_user_args(): if s.begins_with("--old="): old = FileAccess.get_file_as_string(s.get_slice("=", 1))
	tree.root.disable_3d = true; var vp := SubViewport.new(); vp.size = Vector2i(960, 540); vp.use_hdr_2d = true; vp.own_world_3d = true; vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; tree.root.add_child(vp)
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.background_mode = Environment.BG_COLOR; we.environment.background_color = Color(0.3, 0.35, 0.4); we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; we.environment.ambient_light_color = Color(0.8, 0.85, 1.0); vp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 20, 0); sun.light_energy = 3.0; vp.add_child(sun); var lamp := OmniLight3D.new(); lamp.position = Vector3(0.1, 0.1, 0.35); lamp.light_energy = 2.0; vp.add_child(lamp)
	var img := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	for y in 48: for x in 64: img.set_pixel(x, y, Color(0.04, 0.05, 0.05) if (x / 8 + y / 8) % 2 == 0 else Color(0.1, 0.4, 0.2))
	var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.52, 0.39); mi.mesh = q; vp.add_child(mi); var cam := Camera3D.new(); cam.near = 0.02; cam.fov = 50.0; vp.add_child(cam); cam.make_current(); var mats := []
	for t: String in [old if old != "" else c.replace(ONE, EACH), c]:
		var sh := Shader.new(); sh.code = t; var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("tex", ImageTexture.create_from_image(img)); m.set_shader_parameter("smudge", 1.0); mats.append(m)
	for d: float in [0.15, 0.46, 0.9]:
		for s: float in [0.0, 7.0] if old == "" else [7.0]:
			cam.position = Vector3(0.06, -0.05, d); cam.force_update_transform(); var ms := [[], []]; var pic := [null, null]; for m: ShaderMaterial in mats: m.set_shader_parameter("seed", s)
			for r in 2 if old == "" else 11: for k in 2:
				mi.material_override = mats[k]; vp.render_target_update_mode = SubViewport.UPDATE_ONCE; var t := Time.get_ticks_usec(); RenderingServer.force_draw(false); pic[k] = vp.get_texture().get_image(); if r > 1: ms[k].append((Time.get_ticks_usec() - t) / 1000.0)
			var n := 0; var none := true; var a: PackedByteArray = pic[0].get_data(); var b: PackedByteArray = pic[1].get_data(); none = a.size() < 1000 or a.count(a[0]) == a.size()
			if a != b: for i in a.size(): n += int(a[i] != b[i])
			if old != "": for k in 2: ms[k].sort()
			print("  from %.2f m, seed %.0f: %d of %d bytes differ%s" % [d, s, n, a.size(), "" if old == "" else "; before %.1f / %.1f ms, after %.1f / %.1f ms (smallest / middle)" % [ms[0][0], ms[0][4], ms[1][0], ms[1][4]]])
			if d == 0.46 and s == 7.0: pic[1].convert(Image.FORMAT_RGB8); if old != "": pic[1].save_png("user://prints.png")
			if none: f.append("nothing was drawn from %.2f m" % d)
			if n > 0: f.append("from %.2f m the fingerprints are not the same: %d bytes differ" % [d, n])
	vp.queue_free(); tree.root.disable_3d = false; await tree.process_frame; return f
