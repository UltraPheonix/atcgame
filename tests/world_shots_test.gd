extends RefCounted
## Renders the world on its own for review. Does nothing headless. Needs a display:
##   godot --rendering-method forward_plus --resolution 640x360 res://tests/runner.tscn -- --suite=world_shots --out=/tmp/x --set="13|fair|0,-3,60;13|fair|90"
## Options: --q=low|medium|high|ultra, --airfield (with the airport on it), --planes (with frozen traffic), --bolt (lightning), --glass (rain on a pane in front of the eye)
## Each item: hour|weather preset|yaw[,pitch[,fov]][|x,y,z of the eye]
func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	Settings.data["gfx/preset"] = a.get("q", "medium"); Settings.data["gfx/vsync"] = false
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w)
	if a.has("airfield") and ResourceLoader.exists("res://airfield/airfield.gd"): tree.root.add_child(load("res://airfield/airfield.gd").new())
	if a.has("planes"): load("res://core/mock_traffic.gd").populate(); tree.root.add_child(load("res://aircraft/aircraft_layer.gd").new())   # frozen traffic at the stands, on the taxiways and on final
	var cam := Camera3D.new(); tree.root.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current()
	Game.set_state(Game.State.SHIFT); Sim.running = false
	var pane: ShaderMaterial = null
	if a.has("glass"): # a cab window 1.3 m in front of the eye
		var g := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(2.6, 1.6); g.mesh = qm; pane = ShaderMaterial.new(); pane.shader = load("res://world/rain_glass.gdshader"); pane.set_shader_parameter("size_m", qm.size); g.material_override = pane; g.position.z = -1.3; cam.add_child(g)
	var i := 0; var vp := tree.root.get_viewport(); var last := ""
	for it in a.set.split(";"):
		var p: PackedStringArray = it.split("|"); var v: PackedStringArray = p[2].split(",")
		Sim.hour = float(p[0]); Sim.wx = WeatherState.from_preset(p[1])
		if p[1] == "snow": Sim.wx = WeatherState.from_preset("overcast"); Sim.wx.precip = "snow"; Sim.wx.precip_rate = 0.7; Sim.wx.vis_sm = 2.5; Sim.wx.temp_c = -2.0
		if pane: pane.set_shader_parameter("rain", Sim.wx.precip_rate if Sim.wx.precip == "rain" else 0.0)
		cam.position = Vector3(0, 81.7, 92)
		if p.size() > 3: var e := p[3].split(","); cam.position = Vector3(float(e[0]), float(e[1]), float(e[2]))
		cam.rotation_degrees = Vector3(float(v[1]) if v.size() > 1 else 0.0, -float(v[0]), 0); cam.fov = float(v[2]) if v.size() > 2 else 60.0
		var key := p[0] + p[1]
		if key != last:
			w.set("_snap", true); vp.scaling_3d_scale = 0.12 # reflections need a dozen cheap frames to settle
			for k in int(a.get("warm", "13")): await tree.process_frame
			vp.scaling_3d_scale = 1.0; last = key
		if a.has("bolt"): Bus.thunder.emit(Vector3(1500, 0, -4200))
		for k in int(a.get("frames", "2")): await tree.process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/%02d.png" % [a.out, i]); i += 1
		print("shot ", it, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " vram=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, " ms=", Time.get_ticks_msec())
	return []
