extends RefCounted
## World module: astronomy, light levels, weather blending and shader/asset loading.
func run() -> Array:
	var f := []
	for h in [0.0, 5.5, 6.2, 6.8, 7.5, 9.0, 13.0, 17.0, 18.2, 18.6, 19.0, 20.0, 23.0]:
		var d := WorldAtmos.sun(h); var alt := rad_to_deg(asin(d.y)); var az := Units.hdg_of(d); var m := WorldAtmos.moon(h)
		var z := WorldAtmos.scatter(Vector3(0, 1, 0), d, 1.2); var hz := WorldAtmos.scatter(Vector3(0, 0.04, -1).normalized(), d, 1.2); var t := WorldAtmos.transmittance(60, d.y, 1.2)
		print("%5.1fh sun alt %6.1f az %5.0f | moon alt %6.1f az %4.0f | T %.3v | zenith %.5v | north horizon %.5v" % [h, alt, az, rad_to_deg(asin(m.y)), Units.hdg_of(m), t, z, hz])
	var a := rad_to_deg(asin(WorldAtmos.sun(12.5).y))
	if absf(a - 38.4) > 0.5: f.append("noon altitude %.1f" % a)
	if absf(rad_to_deg(asin(WorldAtmos.sun(6.83).y))) > 1.0: f.append("sunrise is not at 6:50")
	if WorldAtmos.sun(9.0).x < 0.0: f.append("the morning sun must be in the east")
	await _module(f)
	return f

## The whole module, headless: loads, follows the weather smoothly, survives settings changes and lightning.
func _module(f: Array) -> void:
	for a in ["world.res", "cloud3d.png", "cloudmap.png", "detail.png", "land_near.png", "land_far.png", "mask_near.png", "mask_far.png", "sea.png", "waves.png", "trees.png", "trees_n.png", "moon.png"]:
		if load("res://assets/world/" + a) == null: f.append("asset does not load: " + a)
	for s in DirAccess.get_files_at("res://world"):
		if s.ends_with(".gdshader") and load("res://world/" + s) == null: f.append("shader does not load: " + s)
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var hour0 := Sim.hour; var wx0 := Sim.wx; var preset0 = Settings.data.get("gfx/preset"); var state0 := Game.state
	var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w); await tree.process_frame
	if w.hour < w.BACKDROP_HOUR - 0.01 or w.hour > w.BACKDROP_HOUR + w.BACKDROP_SPAN + 0.01: f.append("no golden hour behind the menu: %.2f" % w.hour)
	Game.state = Game.State.SHIFT; Sim.hour = 12.0; Sim.wx = WeatherState.from_preset("clear"); w._snap = true; w._process(0.016)
	if w.night > 0.01: f.append("noon is not day: night = %.2f" % w.night)
	var seen := {}
	for p in ["clear", "fair", "overcast", "rain", "fog", "storm"]:
		Sim.wx = WeatherState.from_preset(p); w._snap = true; w._process(0.016); seen[p] = w.state.duplicate()
	if seen.rain.wetness < 0.3 or seen.rain.rain < 0.1: f.append("rain is dry")
	if not (seen.fog.vis_m < 2500.0 and seen.fog.vis_m < seen.rain.vis_m and seen.rain.vis_m < seen.clear.vis_m): f.append("visibility order is wrong")
	if seen.storm.storm < 0.9: f.append("a storm is not a storm")
	# storm to fair by itself: no jump from one frame to the next, and it gets there
	Sim.wx = WeatherState.from_preset("fair"); var last: float = w.state.stratus; var step := 0.0
	for i in 600: w._process(0.25); step = maxf(step, absf(w.state.stratus - last)); last = w.state.stratus
	if step > 0.05: f.append("weather jumps: %.3f in one frame" % step)
	if absf(w.state.stratus - seen.fair.stratus) > 0.05: f.append("weather never arrives")
	Sim.hour = 23.0; w._process(0.25)
	if w.night < 0.95 or w.sun.visible: f.append("23:00 is not night")
	Bus.thunder.emit(Vector3(2000, 0, -5000)); w._process(0.016)
	if w.flash < 0.2: f.append("no flash on thunder")
	for i in 200: w._process(0.05)
	if w.flash > 0.05: f.append("the flash never ends")
	for q in ["low", "high", "ultra", "medium"]: Settings.data["gfx/preset"] = q; Bus.settings_changed.emit(); await tree.process_frame
	_trifles(f, w)
	# nothing solid of ours stands on the airfield
	var bad := 0; var dat: WorldData = load("res://assets/world/world.res")
	for k in ["trees", "b_box", "b_gable", "lights"]:
		var b: PackedFloat32Array = dat.buffers[k]; var st := int(dat.info[k].stride)
		for i in b.size() / st:
			if absf(b[i * st + 3]) < 2300.0 and b[i * st + 11] > -1250.0 and b[i * st + 11] < 420.0: bad += 1
	if bad > 0: f.append("%d scenery instances inside the airfield" % bad)
	w.queue_free(); await tree.process_frame
	Sim.hour = hour0; Sim.wx = wx0; Game.state = state0; if preset0 != null: Settings.data["gfx/preset"] = preset0

## A setting that has nothing to do with the picture sets nothing up again. Every counted call did: 10 ms, and on Windows the picture stood still while the chain of pictures to the screen was made anew.
func _trifles(f: Array, w: Node3D) -> void:
	var had := Settings.data.duplicate(true); var vp := w.get_viewport(); var rain: Mesh = w.fx._rain.mesh; var snow: Mesh = w.fx._snow.mesh
	for k: Array in [["game/clean_calls", {"LAND": 3}], ["game/learnt", {"lean": 1}], ["audio/ambience", 0.31], ["gfx/fov", 71.0], ["gfx/show_fps", not had["gfx/show_fps"]]]:
		vp.mesh_lod_threshold = 9.0; Settings.set_v(k[0], k[1], false); if vp.mesh_lod_threshold != 9.0: f.append("%s sets the whole picture up again" % k[0])
	w._on_settings(true); if vp.mesh_lod_threshold == 9.0: f.append("the speed test cannot have the picture set up again")
	vp.mesh_lod_threshold = 9.0; Settings.set_v("gfx/steady", not had["gfx/steady"], false); if vp.mesh_lod_threshold == 9.0: f.append("the steady picture is switched and nothing happens")
	if w.fx._rain.mesh != rain or w.fx._snow.mesh != snow: f.append("rain and snow are made again although the level is the same")
	Settings.set_v("gfx/render_scale", 0.7, false); if not is_equal_approx(vp.scaling_3d_scale, 0.7): f.append("the resolution scale does not arrive: %.2f" % vp.scaling_3d_scale)
	Settings.set_v("gfx/preset", "low", false); if not is_equal_approx(vp.mesh_lod_threshold, 2.0) or w.env.ssil_enabled: f.append("another level does not arrive")
	if w.fx._rain.mesh == rain or w.fx._snow.mesh == snow or w.fx._rain.mesh.surface_get_array_len(0) >= rain.surface_get_array_len(0): f.append("another level leaves the rain or the snow as it was")
	Settings.data = had; Bus.settings_changed.emit(); if w.fx._rain.mesh.surface_get_array_len(0) != rain.surface_get_array_len(0): f.append("back at the old level the rain is another one")
