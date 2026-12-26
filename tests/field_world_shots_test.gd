extends RefCounted
## Photographs of the airfield's moving world. Does nothing headless. Needs a display:
##   godot --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=field_world_shots --out=/tmp/x --do="plough" --set="13|snow|0,-3,60;..."
## --do = scene set up in stage(); --t = seconds of work before the picture; each item: hour|weather|yaw,pitch,fov[|x,y,z of the eye | @unit,distance,height,side]
var w: FieldWorld
var f: AirportField
var a := {}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var root := tree.root; var world: Node3D = load("res://world/world.gd").new()
	if not a.has("bare"): root.add_child(world); root.add_child(load("res://airfield/airfield.gd").new())
	if a.has("aircraft"): var al: Node = load("res://aircraft/aircraft_layer.gd").new(); root.add_child(al)
	var cam := Camera3D.new(); root.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current(); Game.set_state(Game.State.SHIFT); Sim.running = false; w = FieldWorld.new(); root.add_child(w); w.set_process(false); var vp := root.get_viewport(); var last := ""; var i := 0
	if a.has("bare"): var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-38, 30, 0); l.light_energy = 2.0; l.shadow_enabled = true; root.add_child(l); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .62, .70); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.7, .75, .8); e.ambient_light_energy = 0.7; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; root.add_child(we)
	for it in a.set.split(";"):
		var p: PackedStringArray = it.split("|"); var v: PackedStringArray = p[2].split(","); var key := p[0] + p[1]
		Sim.hour = float(p[0]); Sim.wx = WeatherState.from_preset(p[1] if not p[1] in ["snow", "frost"] else "overcast")
		if p[1] == "snow": Sim.wx.precip = "snow"; Sim.wx.precip_rate = 0.5; Sim.wx.vis_sm = 3.0; Sim.wx.temp_c = -3.0
		if p[1] == "frost": Sim.wx = WeatherState.from_preset("fair"); Sim.wx.temp_c = -5.0
		if last == "": cam.position = Vector3(0, 51.7, 92); stage(a.get("do", ""))
		cam.position = Vector3(0, 51.7, 92); cam.rotation_degrees = Vector3(float(v[1]) if v.size() > 1 else 0.0, -float(v[0]), 0); cam.fov = float(v[2]) if v.size() > 2 else 60.0
		if p.size() > 3 and p[3].begins_with("@"): aim(cam, p[3].substr(1).split(","))
		elif p.size() > 3: var e := p[3].split(","); cam.position = Vector3(float(e[0]), float(e[1]), float(e[2]))
		if p.size() > 4: var g := p[4].split(","); cam.look_at(Vector3(float(g[0]), float(g[1]), float(g[2])))
		if key != last:
			world.set("_snap", true); vp.scaling_3d_scale = 0.12
			for k in int(a.get("warm", "13")): w.advance(0.02); await tree.process_frame
			vp.scaling_3d_scale = 1.0; last = key
		for k in 3: w.advance(0.04); await tree.process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/%02d.png" % [a.out, i]); i += 1; print("shot ", it, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " mine=", w.census())
	return []

## Seconds of simulated time, the drawn world in small steps at the end.
func go(s: float) -> void:
	for i in int(s):
		f.step(1.0)
		for k in (4 if i < int(s) - 12 else 20): w.advance(0.25 if i < int(s) - 12 else 0.05)

func aim(cam: Camera3D, q: PackedStringArray) -> void:                 ## unit number, metres away, height, degrees round it (0 = from the front), look-at height
	var u: Vector3; var h := 0.0; var n := q[0]
	if n.begins_with("d"): var t: FieldRamp.Truck = w.ramp.trucks[int(n.substr(1))]; u = t.v.pos; h = t.v.heading
	else: var t: FieldCrews.Team = w.crews.teams[0]; u = t.units[mini(int(n), t.units.size() - 1)].v.pos; h = t.units[mini(int(n), t.units.size() - 1)].v.heading
	cam.position = u + Units.dir(h + float(q[3])) * float(q[1]) + Vector3(0, float(q[2]), 0); cam.look_at(u + Vector3(0, float(q[4]) if q.size() > 4 else 1.6, 0))

func stage(what: String) -> void:
	f = AirportField.new(3, Airport.stands.keys()); var wx: WeatherState = Sim.wx; f.temp_c = wx.temp_c; f.rain = wx.precip_rate if wx.precip == "rain" else 0.0; f.snow = wx.precip_rate if wx.precip == "snow" else 0.0; f.wind_dir = wx.wind_dir; f.wind_kt = wx.wind_kt; Game.field = f; w.advance(0.0)
	var pair: String = a.get("pair", "09R/27L"); var t := float(a.get("t", "60"))
	for s in f.surface[pair]:
		if a.has("mm"): s.snow = float(a.mm)
		if a.has("water"): s.water = float(a.water)
		if a.has("ice"): s.ice = float(a.ice)
		if a.has("slush"): s.slush = float(a.slush)
	if a.has("drain"): f.break_part("drain_%s_%s" % [pair, a.drain]); f.surface[pair][int(a.drain)].water = 6.0
	w.surface.reset(); w.advance(0.0)
	for k in what.split("+"):
		match k:
			"plough", "sweep", "deice", "rubber", "lamps", "birds", "inspect", "debris":
				if k == "lamps": f.lamps["edge_" + pair] = 0.4
				f.order_job(k, pair); var j: Dictionary = f.jobs[-1]
				while j.state in ["queued", "driving"]: go(1.0)
				if t < 0.0: go(-t); continue
				f.permit(j.id)
				while j.state == "asks": go(1.0)
				go(t)
			"flocks": for q in 4: f.flocks.append({"id": 90 + q, "pos": Vector2(-500 + q * 330, -330 - 60 * (q % 2)), "kind": "gulls" if q < 3 else "geese", "n": [40, 55, 26, 24][q], "away": false, "t": 0.0})
			"burst": f.start_burst(Vector2(700, -900)); go(maxf(t, 70.0))
			"drone": f.start_drone(Vector2(150, -120)); go(10.0)
			"radar": f.break_part("radar")
			"sheet": sheet()
	go(2.0)

## All vehicles in a row on an empty floor.
func sheet() -> void:
	var x := 0.0; var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); fl.mesh = pm; var fm := StandardMaterial3D.new(); fm.albedo_color = Color(.24, .25, .26); fl.material_override = fm; w.add_child(fl)
	for k in a.get("kinds", "plough,sweeper,sprayer,van,deicer,kneeler,hydrant,drone").split(","): var v := FieldVehicle.new().setup(k); w.add_child(v); v.detail(true); v.lamps(1.0, 1.0, 1.0, 0.5); v.place(Vector3(x, 0, 0), float(a.get("turn", "0")), 0.0); v.tools(float(a.get("work", "0")), 0.0); x += float(a.get("gap", "8"))
