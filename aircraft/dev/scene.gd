extends Node3D
## Development shots of the aircraft layer on a plain airfield: --mock traffic, simple sun and sky.
## AGENT=x T=300 xvfb godot ... aircraft/dev/scene.tscn -- --out=a.png --cam=x,y,z --look=x,y,z --fov=30 --hour=15 [--night=1] [--sec=3] [--wx=wet|humid|fog|low] [--set=<index>:<key>=<value>;...] [--time=<s>]

func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): if s.begins_with("--"): var k := s.substr(2).split("=", true, 1); a[k[0]] = k[1] if k.size() > 1 else "1"
	var hour := float(a.get("hour", "14")); var night := clampf(float(a.get("night", "1" if hour < 5.5 or hour > 20.0 else "0")), 0, 1); Sim.hour = hour
	RenderingServer.global_shader_parameter_set("g_night", night)
	var env := Environment.new(); var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); sky.sky_material = pm; env.sky = sky; env.background_mode = Environment.BG_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = lerpf(1.0, 1.15, night)
	pm.sky_top_color = Color(.18, .36, .70).lerp(Color(.004, .006, .014), night); pm.sky_horizon_color = Color(.62, .72, .82).lerp(Color(.02, .024, .035), night); pm.ground_horizon_color = pm.sky_horizon_color; pm.ground_bottom_color = Color(.12, .13, .11).lerp(Color(.004, .004, .005), night); pm.energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.glow_enabled = true; env.glow_intensity = .5; env.fog_enabled = a.has("wx") and a.wx in ["fog", "low"]; env.fog_density = .0012; env.fog_light_color = Color(.6, .65, .7).lerp(Color(.02, .02, .025), night); var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.light_energy = lerpf(1.7, .04, night); sun.light_color = Color(1, .95, .87).lerp(Color(.6, .7, 1), night); sun.shadow_enabled = night < .5; sun.directional_shadow_max_distance = 900; sun.rotation_degrees = Vector3(float(a.get("sunel", "-38")), float(a.get("sunaz", "35")), 0); add_child(sun)
	var g := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(30000, 30000); g.mesh = pl; var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.20, .205, .21); gm.roughness = .35 if a.get("wx", "") == "wet" else .92; g.material_override = gm; add_child(g)
	for z in [-22.5, 22.5]: var ln := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(3000, .02, .9); ln.mesh = b; ln.position = Vector3(0, .01, -400 + z); add_child(ln)
	match a.get("wx", ""):
		"wet": Sim.wx.wetness = 1.0; Sim.wx.precip = "rain"
		"humid": Sim.wx.temp_c = 12.0; Sim.wx.dew_c = 11.5
		"fog": Sim.wx.vis_sm = 1.0
		"low": Sim.wx.cover = 1.0; Sim.wx.ceiling_ft = float(a.get("ceil", "300"))
	var cam := Camera3D.new(); cam.far = 60000; cam.near = .3; cam.fov = float(a.get("fov", "40")); add_child(cam); var v := func(k: String, d: Vector3) -> Vector3: var q: PackedStringArray = a.get(k, "").split(","); return Vector3(float(q[0]), float(q[1]), float(q[2])) if q.size() == 3 else d
	if a.has("vehicles"): _vehicle_sheet(a, cam, night); return
	load("res://core/mock_traffic.gd").populate()
	for one in a.get("set", "").split(";", false):
		var q: PackedStringArray = one.split(":"); var ac: Aircraft = Sim.aircraft[int(q[0])]; var kv: PackedStringArray = q[1].split("="); var cur = ac.get(kv[0]); var val: Variant = str_to_var(kv[1]); ac.set(kv[0], val if val != null else kv[1])
	var L = load("res://aircraft/aircraft_layer.gd").new(); add_child(L); cam.make_current()
	if a.has("contrail"):
		for k in 3: L.overflights._launch(.35 + .15 * k)
	cam.look_at_from_position(v.call("cam", Vector3(0, 52, 95)), v.call("look", Vector3(0, 0, -100)))
	_aim(a, cam)
	Sim.running = true; Sim.time_scale = 1.0; Sim.set_process(false); Sim.set_physics_process(false); L.set_process(false)
	if a.has("crash"): var ca: Aircraft = Sim.aircraft[int(a.crash)]; ca.phase = Aircraft.Phase.CRASHED; ca.on_fire = true; ca.gs = 0; ca.lights = {}; Bus.crash.emit(ca, null, ca.pos)
	for i in int(float(a.get("sec", "3")) / .05): _sim_step(.05, a); L._process(.05)
	_aim(a, cam)
	if a.has("t"): L.t = float(a.t)
	L._process(.0001)
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a.get("out", "/tmp/scene.png")); print("SHOT draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)); get_tree().quit()

func _aim(a: Dictionary, cam: Camera3D) -> void:
	if not a.has("follow"): return
	var q: PackedStringArray = a.get("rel", "-30,6,40").split(","); var ac: Aircraft = Sim.aircraft[int(a.follow)]; var tgt: Vector3 = ac.pos + Vector3(0, 4, 0) - Units.dir(ac.heading) * float(a.get("aft", "0")); cam.look_at_from_position(tgt + Vector3(float(q[0]), float(q[1]), float(q[2])), tgt)

func _sim_step(dt: float, a: Dictionary) -> void:
	if not a.has("move"): return
	for ac in Sim.aircraft: if ac.gs > 1.0: ac.pos += Units.dir(ac.track) * ac.gs * Units.MS_PER_KT * dt + Vector3(0, ac.vs / 196.85 * dt, 0); if ac.pos.y <= 0.0 and not ac.on_ground: ac.pos.y = 0.0; ac.on_ground = true; ac.vs = 0.0

## --vehicles[=kind,kind]: every ground vehicle in rows, three-quarter view; --turn=<deg>
func _vehicle_sheet(a: Dictionary, cam: Camera3D, night: float) -> void:
	var V = load("res://vehicles/ground_vehicle.gd"); var x := 0.0; var z := 0.0; var n := 0; var kinds: Array = VehicleData.D.keys() if a.vehicles == "1" else Array(a.vehicles.split(","))
	for k in kinds:
		var g = V.new(); g.setup(k); g.position = Vector3(x, 0, z); g.rotation.y = deg_to_rad(float(a.get("turn", "215"))); add_child(g); g.set_close(true); g.lamps(night, night * .4, 1.0 if night > .5 else 0.0, night)
		if k in ["belt", "catering", "loader", "stairs"]: g.raise({"belt": 2.2, "catering": 3.4, "loader": 2.8, "stairs": 3.4}[k], 1.0)
		if k == "person": g.stride(1.2, 1.0, Vector2(0, 130), Vector2(40, 10))
		x += 11.0; n += 1
		if n % 6 == 0: x = 0.0; z += 13.0
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if a.has("ortho") else Camera3D.PROJECTION_PERSPECTIVE; var cx := minf(kinds.size() - 1, 5) * 5.5; cam.fov = float(a.get("fov", "24")); cam.look_at_from_position(Vector3(cx, float(a.get("ch", "42")), z + float(a.get("cd", "105"))), Vector3(cx, 1.2, z * .5))
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a.get("out", "/tmp/scene.png")); get_tree().quit()
