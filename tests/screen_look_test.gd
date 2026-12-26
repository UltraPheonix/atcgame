extends RefCounted
## Photographs the in-game computers: xvfb-run godot res://tests/runner.tscn -- --suite=screen_look --out=/some/folder   Also checks how a machine behaves.
func run() -> Array:
	var f := []; var tree: SceneTree = Engine.get_main_loop(); var out := ""
	await tree.process_frame      # the root is still adding the runner itself
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--out="): out = x.substr(6)
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	Sim.reset(Game.DEFAULT_CONFIG.merged({"seed": 5, "traffic": 0.8, "events": false, "dynamic_weather": false}, true)); Sim.running = true
	for i in 1500: Sim.step(0.1)
	Sim.running = false
	var root := Node3D.new(); tree.root.add_child(root)
	var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_SKY; var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.10, 0.16, 0.30); sm.sky_horizon_color = Color(0.75, 0.45, 0.28); sm.ground_bottom_color = Color(0.03, 0.03, 0.04); sm.ground_horizon_color = Color(0.25, 0.17, 0.13); sm.energy_multiplier = 0.5
	sky.sky_material = sm; env.sky = sky; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.glow_enabled = true; env.glow_intensity = 0.35; we.environment = env; root.add_child(we)
	var desk := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = Vector3(3.4, 0.04, 0.9); desk.mesh = bx; var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.20, 0.13, 0.08); dm.roughness = 0.45; desk.material_override = dm; desk.position = Vector3(0, -0.36, 0.25); root.add_child(desk)
	var lamp := OmniLight3D.new(); lamp.light_color = Color(1.0, 0.78, 0.5); lamp.light_energy = 0.5; lamp.omni_range = 2.5; lamp.position = Vector3(1.25, 0.55, 0.65); root.add_child(lamp)
	var ps := {}
	for d in [["asde_twr", -0.62, 16.0], ["radar_twr", 0.12, 0.0], ["weather", 0.72, -14.0]]:
		var p := PanelScreen.new().setup(d[0]); root.add_child(p); p.position = Vector3(d[1], 0, absf(d[2]) * 0.006); p.rotation_degrees = Vector3(-8, d[2], 0); ps[d[0]] = p
		var b := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(p.size_m.x + 0.03, p.size_m.y + 0.03, 0.03); b.mesh = bm; var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color(0.03, 0.03, 0.035); bmat.roughness = 0.5; b.material_override = bmat; b.position.z = -0.0165; p.add_child(b)
	var cam := Camera3D.new(); cam.fov = 42.0; root.add_child(cam); cam.current = true
	# ---- behaviour
	var m: Machine = ps.radar_twr.machine; var p: PanelScreen = ps.radar_twr
	m.boot(true)
	if not m.busy(): f.append("a starting machine lets the panel through")
	for i in 100: m._process(0.1)
	if m.state != Machine.S.SIGN_ON: f.append("after starting it should wait for sign-on, is %s" % Machine.S.keys()[m.state])
	p.pointer_button(Vector2(500, 700), MOUSE_BUTTON_LEFT, true)
	if m.state != Machine.S.RUN: f.append("touching the sign-on page does not open the position")
	m.freeze(1.0); for i in 90: m._process(0.1)
	if m.state != Machine.S.BOOT and m.state != Machine.S.RUN: f.append("a frozen machine never comes back: %s" % Machine.S.keys()[m.state])
	m.run(); m.lag = 0.2; var got := [0]; p.content.gui_input.connect(func(_e): got[0] += 1)
	p.pointer_button(Vector2(550, 550), MOUSE_BUTTON_LEFT, true); var at_once: int = p._late.size(); p._process(0.25)
	if at_once == 0 or not p._late.is_empty(): f.append("the slow machine is not late: %d waiting, %d after" % [at_once, p._late.size()])
	m.lag = 0.0; m.run()
	if out == "" or DisplayServer.get_name() == "headless": root.queue_free(); return f
	# ---- pictures
	var shots := [
		["row", Vector3(0.05, 0.10, 1.75), Vector3(0.05, -0.02, 0), func(): pass],
		["close", Vector3(0.26, 0.10, 0.17), Vector3(0.16, 0.05, 0), func(): p.set_spec({"smudge": 1.0})],
		["side", Vector3(-1.35, 0.12, 0.62), Vector3(-0.1, 0.0, 0.0), func(): pass],
		["start", Vector3(0.05, 0.10, 1.75), Vector3(0.05, -0.02, 0), func():
			ps.asde_twr.machine.boot(); ps.asde_twr.machine._process(2.1); m.sign_on_page(); ps.weather.set_spec({"kind": "tube", "age": 0.6})],
		["trouble", Vector3(0.05, 0.10, 1.75), Vector3(0.05, -0.02, 0), func():
			ps.asde_twr.machine.run(); ps.asde_twr.set_fault(0.7); m.lose_signal(60.0); ps.weather.machine.crash(9.0)],
	]
	for s in shots:
		s[3].call(); cam.position = s[1]; cam.look_at(s[2])
		for i in 4: await tree.process_frame
		await RenderingServer.frame_post_draw
		tree.root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]]); print("SHOT ", s[0])
	root.queue_free()
	return f
