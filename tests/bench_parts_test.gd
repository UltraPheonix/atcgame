extends "res://tests/bench_test.gd"
## The speed test with many more things to switch, one step of the drawing each: --suite=bench_parts --blind --level=high --views=tower --off=aa_no_msaa,ssao_half,mod_aircraft,sh_glass
## a+b switches two at once, mod_X hides a whole module of core/main.gd, n_X the nodes with that name, sh_X everything whose shader has X in its path. Without a window it does nothing.
class More extends "res://core/bench.gd":
	## another text for a shader while it is measured: [path, from, to, from, to ...]
	const CODE := {
		"trees_edge": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", ""],
		"trees_solid": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "ALPHA_SCISSOR_THRESHOLD = 0.42;", "", "ALPHA = ", "float al = ", "ALPHA *=", "al *=", "if (ALPHA < 0.42) discard;", ""],
		"trees_none_drawn": ["res://world/trees.gdshader", "v_sun = cloud_shade(o.xz);", "v_sun = cloud_shade(o.xz); VERTEX = vec3(0.0, -900.0, 0.0);"],      # only the corners are worked out
		"trees_gone": ["res://world/trees.gdshader", "vec2 gx = dFdx(UV)", "discard; vec2 gx = dFdx(UV)"],                             # every card is put on the screen, nothing is painted
		"trees_unlit": ["res://world/trees.gdshader", "alpha_to_coverage, ", "unshaded, ", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", ""],
		"trees_noshade": ["res://world/trees.gdshader", "specular_disabled;", "specular_disabled, shadows_disabled;"],
		"trees_noamb": ["res://world/trees.gdshader", "specular_disabled;", "specular_disabled, ambient_light_disabled;"],
		"trees_blank": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode world_vertex_coords; void vertex() { VERTEX = vec3(0.0, -900.0, 0.0); }"],
		"trees_plain": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); }"],
		"trees_nolod": ["res://world/trees.gdshader", "v_sun = cloud_shade(o.xz);", "v_sun = 1.0;"],
		"p_light": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); } void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI; } "],
		"p_vary": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; varying flat vec3 v_r; varying flat vec3 v_f; varying flat vec4 v_c; varying float v_h; varying vec3 v_s; void vertex() { v_r = VERTEX; v_f = VERTEX.zxy; v_c = INSTANCE_CUSTOM; v_h = UV.y; v_s = VERTEX.xxy; } void fragment() { ALBEDO = v_r * v_f + v_c.rgb + v_h + v_s; }"],
		"p_scissor": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); ALPHA = UV.x; ALPHA_SCISSOR_THRESHOLD = 0.3; }"],
		"p_cover": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled, alpha_to_coverage; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); ALPHA = UV.x; ALPHA_SCISSOR_THRESHOLD = 0.3; ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0); }"],
		"p_discard": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); if (UV.x < 0.3) discard; }"],
		"p_ao": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled; void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); AO = 0.6; AO_LIGHT_AFFECT = 0.5; }"],
		"p_turn": ["res://world/trees.gdshader", "*", "shader_type spatial; render_mode cull_disabled, world_vertex_coords; void vertex() { vec3 o = MODEL_MATRIX[3].xyz; float w = length(MODEL_MATRIX[0].xyz); float h = length(MODEL_MATRIX[1].xyz); vec3 f = CAMERA_POSITION_WORLD - o; f.y = 0.0; f = normalize(f + vec3(1e-5, 0.0, 0.0)); vec3 r = vec3(f.z, 0.0, -f.x); VERTEX = o + r * (UV.x - 0.5) * w + vec3(0.0, 1.0 - UV.y, 0.0) * h; NORMAL = f; } void fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); }"],
		"t_nolight": ["res://world/trees.gdshader", "@light", ""],
		"t_nolight_noedge": ["res://world/trees.gdshader", "@light", "", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", ""],
		"e_same": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", ""],
		"e_light_simple": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "@light", "void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI; }"],
		"e_light_sun": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "@light", "void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }"],
		"e_light_noatt": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "(LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, 0.85) : ATTENUATION)", "ATTENUATION"],
		"e_nodiscard": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "if (ALPHA < 0.42) discard;", ""],
		"e_noao": ["res://world/trees.gdshader", "alpha_to_coverage, ", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);", "", "AO = 0.45 + 0.55 * smoothstep(0.0, 0.7, v_h); AO_LIGHT_AFFECT = 0.55;", ""],
		"s_nodiscard": ["res://world/trees.gdshader", "if (ALPHA < 0.42) discard;", ""],
		"s_nosway": ["res://world/trees.gdshader", "sin(sway * (1.3", "sin(3.0 * (1.3"],
		"plant_edge": ["res://airfield/plant.gdshader", ", alpha_to_coverage", "", "ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * tex_px;", ""],
	}
	func _code(d: Array, on: bool) -> bool:
		var sh: Shader = load(d[0]); if on: sh.code = _keep[d[0]]; return true
		_keep[d[0]] = sh.code; if d[1] == "*": sh.code = d[2]; return true
		var c := sh.code; for i in range(1, d.size(), 2):
			if d[i] == "@light": c = c.substr(0, c.find("void light()")) + d[i + 1]; continue
			if not c.contains(d[i]): bad.append("not in %s: %s" % [d[0], d[i]])
			c = c.replace(d[i], d[i + 1])
		sh.code = c; return true
	## --pairs=3: every switch is measured right beside its own "with", three times by turns, so that what drifts (the sun, a camera that films, the heat of the computer) falls out; --shots=FOLDER keeps a picture of each
	func _pairs(view: String, off: PackedStringArray) -> void:
		for w in off:
			var with := PackedFloat32Array(); var without := PackedFloat32Array(); var n := int(a.get("pictures", "40")); var m := Meter.new(vp)
			for i in int(a.pairs):
				await m.run(n, 4); with.append_array(m.frame); if i == 0: _shot(view + "__with");
				_switch(w, false); await m.run(n, 4); without.append_array(m.frame); if i == 0: _shot(view + "__" + w);
				_switch(w, true)
			_say("PAIR %-8s %-52s %6.2f  %6.2f  (%+.2f)" % [view, w, Meter.at(with, 0.4), Meter.at(without, 0.4), Meter.at(without, 0.4) - Meter.at(with, 0.4)])
	func _shot(n: String) -> void:
		if a.has("shots"): DirAccess.make_dir_recursive_absolute(a.shots); vp.get_texture().get_image().save_png("%s/%s.png" % [a.shots, n.replace("*", "")])
	func _views(level: String) -> void:
		if not a.has("pairs"): await super(level); return
		var off: String = a.get("off", ""); a.off = ""; var want: PackedStringArray = a.get("views", "tower").split(","); var was: String = a.get("pictures", "40")
		for v in want: a.views = v; a.pictures = "60"; await super(level); a.pictures = was; await _pairs(v, off.split(",", false))
	func _mod(w: String) -> Array: var m: Node = Game.main.mods.get(w); return [m] if m != null else []
	func _by(f: Callable) -> Array: return Game.main.find_children("*", "GeometryInstance3D", true, false).filter(f)
	func _shader(g: GeometryInstance3D, words: Array) -> bool:
		var ms := [g.material_override]; if g is MeshInstance3D and g.mesh != null: for i in g.mesh.get_surface_count(): ms.append(g.get_active_material(i))
		for m: Variant in ms: if m is ShaderMaterial and m.shader != null and words.any(func(x: String) -> bool: return m.shader.resource_path.contains(x)): return true
		return false
	func _switch(w: String, on: bool) -> bool:
		var env: Environment = Game.world.env; var R := RenderingServer
		if "+" in w:
			var all := Array(w.split("+")); if on: all.reverse()
			return all.all(func(x: String) -> bool: return _switch(x, on))
		if w.begins_with("some_"):      # some_50_trees_3: only so many per cent of that list
			for n: MultiMeshInstance3D in Game.main.find_children(w.get_slice("_", 2) + "_" + w.get_slice("_", 3), "MultiMeshInstance3D", true, false): _set_all([n.multimesh], "visible_instance_count", int(n.multimesh.instance_count * float(w.get_slice("_", 1)) / 100.0), on)
			return true
		if w.begins_with("back_"): for n: GeometryInstance3D in Game.main.find_children(w.substr(5), "GeometryInstance3D", true, false): _set_all([n], "sorting_offset", -50000.0, on)
		if w.begins_with("back_"): return true
		if CODE.has(w): return _code(CODE[w], on)
		if w.begins_with("n_"): _set_all(Game.main.find_children(w.substr(2), "", true, false), "visible", false, on); return true
		if w.begins_with("mod_"): _set_all(_mod(w.substr(4)), "visible", false, on); return true
		if w.begins_with("sh_"): _set_all(_by(func(g: GeometryInstance3D) -> bool: return _shader(g, [w.substr(3)])), "visible", false, on); return true
		match w:
			"aa_none": for p: Array in [["msaa_3d", Viewport.MSAA_DISABLED], ["screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED]]: _set_all([vp], p[0], p[1], on)
			"aa_no_smaa": _set_all([vp], "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED, on)
			"aa_fxaa": _set_all([vp], "screen_space_aa", Viewport.SCREEN_SPACE_AA_FXAA, on)
			"aa_no_msaa": _set_all([vp], "msaa_3d", Viewport.MSAA_DISABLED, on)
			"aa_4x": _set_all([vp], "msaa_3d", Viewport.MSAA_4X, on)
			"ssao_half": R.environment_set_ssao_quality(R.ENV_SSAO_QUALITY_MEDIUM, not on, 0.5, 2, 50.0, 300.0)
			"ssao_low": R.environment_set_ssao_quality(R.ENV_SSAO_QUALITY_MEDIUM if on else R.ENV_SSAO_QUALITY_LOW, not on, 0.5, 2, 50.0, 300.0)
			"ssil_low": R.environment_set_ssil_quality(R.ENV_SSIL_QUALITY_MEDIUM if on else R.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50.0, 300.0)
			"ssil_vlow": R.environment_set_ssil_quality(R.ENV_SSIL_QUALITY_MEDIUM if on else R.ENV_SSIL_QUALITY_VERY_LOW, true, 0.5, 2 if not on else 4, 50.0, 300.0)
			"screen_all": for p in ["ssao_enabled", "ssil_enabled", "ssr_enabled"]: _set_all([env], p, false, on)
			"ssr_half": R.environment_set_ssr_half_size(not on)
			"ssr_20": _set_all([env], "ssr_max_steps", 20, on)
			"atlas_4k": R.directional_shadow_atlas_set_size(8192 if on else 4096, true)
			"filter_low": R.directional_soft_shadow_filter_set_quality(R.SHADOW_QUALITY_SOFT_HIGH if on else R.SHADOW_QUALITY_SOFT_LOW)
			"filter_hard": R.directional_soft_shadow_filter_set_quality(R.SHADOW_QUALITY_SOFT_HIGH if on else R.SHADOW_QUALITY_HARD)
			"blend_off": _set_all([Game.world.sun, Game.world.moon], "directional_shadow_blend_splits", false, on)
			"splits_2": _set_all([Game.world.sun, Game.world.moon], "directional_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, on)
			"sky_steps": Game.world.sky_mat.set_shader_parameter("steps", 46 if on else 23)
			"sky_gone": _set_all([env], "background_mode", Environment.BG_COLOR, on)
			"lod_2": _set_all([vp], "mesh_lod_threshold", 2.0, on)
			"decals": _set_all(Game.world._decals, "visible", false, on)
			"fog": _set_all([env], "fog_enabled", false, on)
			"aniso": _set_all([vp], "anisotropic_filtering_level", Viewport.ANISOTROPY_2X, on)
			"small": _set_all([vp], "scaling_3d_scale", 0.5, on)
			"empty": _set_all(Game.main.mods.values().filter(func(m: Variant) -> bool: return m is Node3D and m != Game.world), "visible", false, on)
			"rad_rest": _set_all([Game.world._sky], "process_mode", Sky.PROCESS_MODE_QUALITY, on)
			"rad_small": _set_all([Game.world._sky], "radiance_size", Sky.RADIANCE_SIZE_32, on)
			"world_rest": _set_all([Game.world], "process_mode", Node.PROCESS_MODE_DISABLED, on)
			"no_sun": _set_all([Game.world.sun, Game.world.moon], "visible", false, on)
			"views": for v: SubViewport in Game.main.find_children("*", "SubViewport", true, false): _set_all([v], "render_target_update_mode", SubViewport.UPDATE_DISABLED, on)
			"cams": _set_all([TowerCameras.it], "process_mode", Node.PROCESS_MODE_DISABLED, on)
			_: return super(w, on)
		return true
func run() -> Array:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; if DisplayServer.get_name() == "headless": return []
	Settings.data["gfx/preset"] = a.get("level", "high").get_slice(",", 0); RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); if main.mods.has("menu"): main.mods.menu.hide_all()
	for i in 3: await tree.process_frame
	RenderingServer.render_loop_enabled = not a.has("blind"); var bad: Array = await More.new().run(main, a); main.queue_free(); await tree.process_frame; return bad
