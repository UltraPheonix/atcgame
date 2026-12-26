extends RefCounted
## Renders the airfield alone under a simple stand-in sky, several cameras per launch. Needs a display; does nothing headless.
##   ... res://tests/runner.tscn -- --suite=airfield_view --out=/dir --time=day|dusk|night|rain --cams=name:x,y,z,yaw,pitch,fov;...
var root: Node3D
var args := {}

func run() -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if DisplayServer.get_name() == "headless": print("airfield_view: skipped (headless)"); return []
	var tree: SceneTree = Engine.get_main_loop()
	await tree.process_frame
	root = Node3D.new(); tree.root.add_child(root)
	var time: String = args.get("time", "day")
	_env(time)
	Game.config = Game.DEFAULT_CONFIG.duplicate(true)
	if args.has("mock"): load("res://core/mock_traffic.gd").populate()
	Sim.hour = {"day": 10.0, "dusk": 19.6, "night": 23.0, "rain": 11.0}[time]
	Sim.wx = WeatherState.from_preset(args.get("wx", "rain" if time == "rain" else "fair"))
	var fails := []; var shots := 0
	var af = load("res://airfield/airfield.gd").new(); root.add_child(af)
	if af.lights == null or af.landside == null: return ["the airfield did not build"]
	var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; root.add_child(cam); cam.make_current()
	for i in 4: await tree.process_frame
	for c in String(args.get("cams", "tower:0,81.7,92,0,-8,60")).split(";"):
		var nm := c.get_slice(":", 0); var v := c.get_slice(":", 1).split_floats(",")
		cam.global_position = Vector3(v[0], v[1], v[2]); cam.rotation_degrees = Vector3(v[4], -v[3], 0); cam.fov = v[5]
		for i in int(args.get("frames", "2")): await tree.process_frame
		await RenderingServer.frame_post_draw
		var img := tree.root.get_texture().get_image()
		if img.save_png("%s/%s.png" % [args.get("out", "/tmp"), nm]) != OK: fails.append("cannot write " + nm)
		shots += 1
		print("SHOT ", nm, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	root.queue_free()
	if shots == 0: fails.append("no pictures were taken")
	return fails

func _env(time: String) -> void:
	var night := {"day": 0.0, "dusk": 0.62, "night": 1.0, "rain": 0.1}.get(time, 0.0) as float
	var wet := 1.0 if time == "rain" or args.has("wet") else 0.0
	var vis := 4800.0 if time == "rain" else 40000.0
	RenderingServer.global_shader_parameter_set("g_night", night); RenderingServer.global_shader_parameter_set("g_wetness", wet)
	RenderingServer.global_shader_parameter_set("g_visibility_m", vis); RenderingServer.global_shader_parameter_set("g_wind", Vector2(6, 1.5))
	var we := WorldEnvironment.new(); var e := Environment.new(); we.environment = e
	var sm := ProceduralSkyMaterial.new(); var sky := Sky.new(); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_128; e.sky = sky; e.background_mode = Environment.BG_SKY
	var k: float = {"day": 1.0, "dusk": 0.25, "night": 0.012, "rain": 0.55}[time]
	sm.sky_top_color = Color(0.20, 0.40, 0.72); sm.sky_horizon_color = Color(0.66, 0.76, 0.86)
	if time == "rain": sm.sky_top_color = Color(0.45, 0.48, 0.52); sm.sky_horizon_color = Color(0.60, 0.63, 0.66)
	if time == "dusk": sm.sky_top_color = Color(0.12, 0.2, 0.42); sm.sky_horizon_color = Color(0.95, 0.55, 0.32)
	sm.ground_horizon_color = sm.sky_horizon_color; sm.ground_bottom_color = Color(0.2, 0.2, 0.2); sm.energy_multiplier = k
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.25 if time != "night" else 1.6
	e.fog_enabled = true; e.fog_light_color = sm.sky_horizon_color * k; e.fog_density = 3.0 / vis * (1.0 if time == "rain" else 0.35); e.fog_sky_affect = 0.2
	e.glow_enabled = true; e.glow_intensity = 0.5; e.glow_bloom = 0.0; e.glow_hdr_threshold = 1.0
	root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 215 if time != "dusk" else 100, 0)
	if time == "dusk": sun.rotation_degrees.x = -5
	sun.light_energy = {"day": 1.5, "dusk": 0.35, "night": 0.012, "rain": 0.12}[time]; sun.light_color = Color(1, 0.95, 0.86) if time != "dusk" else Color(1, 0.6, 0.35)
	sun.shadow_enabled = time != "rain" and time != "night"; sun.directional_shadow_max_distance = 900.0; root.add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(4700, 1950); g.mesh = pm; g.position = Vector3(0, -0.06, -325)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.24, 0.31, 0.13); gm.roughness = 1.0; g.material_override = gm; root.add_child(g)
	var w := MeshInstance3D.new(); var wm := PlaneMesh.new(); wm.size = Vector2(40000, 40000); w.mesh = wm; w.position.y = -6.1
	var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color(0.05, 0.10, 0.13); wmat.roughness = 0.15; w.material_override = wmat; root.add_child(w)
