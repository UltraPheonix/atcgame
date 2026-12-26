extends Node3D
## Developer tool: contact sheets of the models. Run res://aircraft/dev/turntable.tscn with -- --out=DIR --types=A320:MBA,B738:SKL --views=q,side,front,rear,top --hour=day|dusk|night --lod=0 [--gear=0 --flaps=1]
const VIEWS := {"q": [-38.0, 7.0, 1.0], "side": [-90.0, 2.0, 1.02], "sider": [90.0, 2.0, 1.02], "front": [-4.0, 4.0, .92], "rear": [-150.0, 12.0, 1.0], "top": [-89.0, 88.0, 1.15], "nose": [-48.0, 6.0, .30], "tail": [-120.0, 10.0, .42], "eng": [-32.0, 3.0, .30], "belly": [-50.0, -14.0, .9], "gearv": [-55.0, 3.0, .32], "wing": [-140.0, 24.0, .45]}
func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--"): var kv := s.substr(2).split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var hour: String = a.get("hour", "day"); var env := Environment.new(); var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); sky.sky_material = pm; env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 1.1
	var sun := DirectionalLight3D.new(); add_child(sun); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 260.0
	match hour:
		"day": pm.sky_top_color = Color(.20, .38, .66); pm.sky_horizon_color = Color(.68, .78, .88); pm.ground_horizon_color = Color(.55, .58, .56); pm.ground_bottom_color = Color(.22, .23, .22); sun.light_energy = 1.7; sun.light_color = Color(1, .95, .87); sun.rotation_degrees = Vector3(-42, -62, 0)
		"dusk": pm.sky_top_color = Color(.12, .18, .36); pm.sky_horizon_color = Color(.95, .55, .32); pm.ground_horizon_color = Color(.35, .25, .22); pm.ground_bottom_color = Color(.08, .08, .09); sun.light_energy = .9; sun.light_color = Color(1, .55, .28); sun.rotation_degrees = Vector3(-6, -70, 0); RenderingServer.global_shader_parameter_set("g_night", .6)
		"night": pm.sky_top_color = Color(.006, .009, .018); pm.sky_horizon_color = Color(.03, .035, .05); pm.ground_horizon_color = Color(.03, .03, .035); pm.ground_bottom_color = Color(.01, .01, .012); sun.light_energy = .05; sun.rotation_degrees = Vector3(-42, -62, 0); RenderingServer.global_shader_parameter_set("g_night", 1.0)
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var gm := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(3000, 3000); gm.mesh = pl; var gmat := StandardMaterial3D.new(); gmat.albedo_color = Color(.23, .235, .24); gmat.roughness = .9; gm.material_override = gmat; add_child(gm)
	var cam := Camera3D.new(); add_child(cam); cam.fov = 22; cam.far = 5000; cam.make_current()
	for t in String(a.get("types", "A320:MBA")).split(","):
		var q := t.split(":"); var code := q[1] if q.size() > 1 else ""
		var v = AircraftVisual.new(); v.setup_static(q[0], code, float(a.get("seed", "0.37"))); add_child(v); v.set_lod(int(a.get("lod", "0"))); v.pose(float(a.get("gear", "1")), float(a.get("flaps", "0")), float(a.get("spoil", "0")), float(a.get("rev", "0")), float(a.get("rpm", "0")), hour != "day")
		var L: float = AircraftData.D[q[0]].L; gm.visible = float(a.get("gear", "1")) > .5
		for vw in String(a.get("views", "q,side,front,rear")).split(","):
			var p: Array = VIEWS[vw]; var az := deg_to_rad(p[0]); var el := deg_to_rad(p[1]); var d: Dictionary = AircraftData.D[q[0]]
			var mid := Vector3(0, d.C * .95, L * .5 - d.mlg)
			match vw:
				"nose": mid = Vector3(0, d.C + d.R * .1, -d.mlg + d.R * 1.6)
				"tail": mid = Vector3(0, d.C + d.R * 1.6, L * .88 - d.mlg)
				"eng": mid = Vector3(-d.eng[0][0] if d.eng.size() else 0.0, d.eng[0][1] if d.eng.size() else 1.5, (d.eng[0][2] if d.eng.size() else 1.0) - d.mlg + 1.5); mid.x = -absf(mid.x)
				"gearv": mid = Vector3(-1, 1.6, 0)
				"wing": mid = Vector3(-d.tip[0] * .5, d.C * .8, 1.0)
			var dist: float = maxf(L, d.tip[0] * 1.6) * p[2] / (2.0 * tan(deg_to_rad(11.0)) * 1.55); cam.position = mid + Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)) * dist
			if cam.position.y < .4 and gm.visible: cam.position.y = .4
			cam.look_at(mid, Vector3.UP if absf(p[1]) < 80 else Vector3(0, 0, -1))
			await get_tree().process_frame; await get_tree().process_frame; await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s_%s.png" % [a.get("out", "/tmp"), q[0], code, hour, vw]); print("ok ", q[0], " ", vw, " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		v.queue_free()
	get_tree().quit()
