extends RefCounted
## The wall screens, the cameras, the live table and the flow desk: they build, live through real traffic without a script error (with and without a building and an
## airfield), answer to touch and stay cheap. With a display and --out=dir they are also photographed: --only=wall_wind,table  --set=busy|quiet|bad
const IDS := ["wall_wind", "wall_rwy", "wall_arr", "wall_dep", "wall_field", "wall_sys", "wall_cctv", "boss_sys", "boss_cctv", "ramp_cctv", "flow", "flow_field", "sys_log", "big_air", "table"]
var tree: SceneTree; var fails := []; var out := ""; var only := []; var sets := ["busy"]
var boxes := {}        ## panel id -> [SubViewport, Control]

func ok(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7).split(",")
		if a.begins_with("--set="): sets = a.substr(6).split(",")
	if out != "": await _pictures(); return fails
	_start(); Game.building = Building.new(); Game.field = AirportField.new(3); _link(); var cams := TowerCameras.new(); tree.root.add_child(cams)
	for id in IDS: _open(id)
	await _live(60.0, 6)
	await _touches()
	await _costs()
	# nothing behind them any more
	Game.building = null; Game.field = null; await _live(5.0, 3)
	Sim.aircraft.clear(); Sim.vehicles.clear(); Game.select(null); await _live(1.0, 3)
	for id in IDS: ok(is_instance_valid(boxes[id][1]), "%s is gone" % id)
	_close(); cams.queue_free(); await tree.process_frame; ok(TowerCameras.it == null, "the cameras stay behind"); return fails

func _start(cfg := {}) -> void:
	var c := {"seed": 7, "hour": 17.4, "weather": "fair", "traffic": 0.9, "minutes": 60.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}
	c.merge(cfg, true); Game.start_shift(c); Sim.running = false; _warp(420.0)

func _link() -> void:
	var f: AirportField = Game.field; f.active = {"arr": Sim.rwy_config.arr.duplicate(), "dep": Sim.rwy_config.dep.duplicate()}; f.wind_dir = Sim.wx.wind_dir; f.wind_kt = Sim.wx.wind_kt; f.hour = Sim.hour; Game.building.hour = Sim.hour; for i in 20: f.step(1.0)

func _warp(sec: float) -> void:
	var t := 0.0
	while t < sec: Sim.step(0.1); t += 0.1

func _open(id: String) -> void:
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS if out != "" else SubViewport.UPDATE_DISABLED
	tree.root.add_child(v); var c: Control = PanelScreen.make_content(id); v.add_child(c); boxes[id] = [v, c]; ok(c != null and c.get_script() != null, "%s does not build" % id)

func _close() -> void:
	for id in boxes: boxes[id][0].queue_free()
	boxes.clear()

func _live(sec: float, frames: int) -> void:
	for i in frames:
		_warp(sec / frames)
		if Game.building: for k in int(sec / frames): Game.building.step(1.0)
		if Game.field: for k in int(sec / frames): Game.field.step(1.0)
		for id in boxes: var c: Control = boxes[id][1]; c._process(1.0); c.queue_redraw()
		for k in 2: await tree.process_frame

func _touch(id: String, p: Vector2) -> void:
	for down in [true, false]: var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = MOUSE_BUTTON_LEFT; b.pressed = down; boxes[id][0].push_input(b, true)

func _touches() -> void:
	# a row of the arrivals board
	Game.select(null); var w: Control = boxes.wall_arr[1]
	ok(not w.hits.is_empty(), "the arrivals board has nothing to touch")
	if not w.hits.is_empty(): _touch("wall_arr", w.hits[0][0].get_center()); ok(Game.selected != null, "touching a flight on the board does not select it")
	# the cameras: next, grid, one of the four
	w = boxes.wall_cctv[1]; var first: String = w.cam; _touch("wall_cctv", Vector2(1100, 300)); ok(w.cam != first, "the camera does not change"); _touch("wall_cctv", Vector2(560, 300)); ok(w.grid, "no four pictures"); w._process(1.0); await tree.process_frame; await tree.process_frame
	_touch("wall_cctv", Vector2(100, 100)); ok(not w.grid, "a small picture does not open")
	# the table: a plane, a runway, its orders
	var t: Control = boxes.table[1]; Game.select(null); t._process(1.0); await tree.process_frame; await tree.process_frame; var any: Aircraft = null
	for a in Sim.aircraft: if a.phase == Aircraft.Phase.TAXI_OUT or a.phase == Aircraft.Phase.TAXI_IN or a.phase == Aircraft.Phase.HOLD_SHORT: any = a
	if any: _touch("table", t.place(any)); ok(Game.selected != null, "touching a plane on the table does not select it")
	var pair := "09L/27R"; t.hits_live.clear(); _touch("table", t.band(pair).position + Vector2(500, 20)); ok(t.sel == pair, "touching a runway does not open its orders")
	t._slow = 0.0; t._process(1.0); await tree.process_frame; await tree.process_frame; ok(t.hits_dock.size() >= 6, "only %d orders for a runway" % t.hits_dock.size())
	for h in t.hits_dock: ok(h[0].size.x >= 80.0 and h[0].size.y >= 90.0, "a button of the table is too small: %s" % h[0].size)
	var n: int = Game.field.jobs.size(); _touch("table", t.hits_dock[0][0].get_center()); ok(Game.field.jobs.size() == n + 1, "the inspection was not ordered")
	var lv: int = Game.lighting.rwy[pair]; t._light(pair, -1); ok(Game.lighting.rwy[pair] == lv - 1, "the lights do not step down")
	t._toggle(pair, true); ok(Sim.closed_runways.has(pair), "the runway is not closed"); t._toggle(pair, false); ok(not Sim.closed_runways.has(pair), "the runway does not open")
	for i in 90: Game.field.step(1.0)
	ok(not Game.field.asking().is_empty(), "the team does not ask"); var j: Dictionary = Game.field.jobs[0]; t._let_on(j.id, j.name); for i in 3: Game.field.step(1.0)
	ok(Game.field.jobs[0].state == "working", "the team is not let on: %s" % Game.field.jobs[0].state); t._clear(); for i in 60: Game.field.step(1.0)
	ok(Game.field.on_runway(pair).is_empty(), "the runway is not cleared")
	# alarms on the logbook
	Game.building.fail_mains(); for i in 8: Game.building.step(1.0)
	w = boxes.sys_log[1]; w._process(1.0); await tree.process_frame; await tree.process_frame; var open: Array = Game.building.alarms.values().filter(func(a): return not a.ack and a.level != "info")
	if not open.is_empty(): ok(not w.hits.is_empty(), "no button for the alarm"); w.hits[0][1].call(); ok(Game.building.alarms.values().all(func(a): return a.ack), "the alarm stays open")

## What one redraw costs: while a screen is being drawn it is drawn 20 times more, with a watch running. The still plan of the table is drawn only once in the game.
var _us := {}
func _costs() -> void:
	var line := ""
	for id in boxes:
		var c: Control = boxes[id][1]; _us = {}; var parts := [c] if c.has_method("_draw") else []
		for k in c.get_children(): if k is Control and k.has_method("_draw"): parts.append(k)
		c._process(1.0); await tree.process_frame; await tree.process_frame
		for k in parts: k.draw.connect(_again.bind(k, parts.find(k)), CONNECT_ONE_SHOT); k.queue_redraw()
		await tree.process_frame; await tree.process_frame; ok(_us.size() == parts.size(), "%s was not drawn" % id)
		var words := []; var worst := 0.0
		for k in _us: words.append("%.2f" % _us[k]); if not (id == "table" and k == 0): worst = maxf(worst, _us[k])
		line += "%s %s | " % [id, " ".join(words)]; ok(worst < 6.0, "%s needs %.1f ms for one redraw" % [id, worst])
	print("COST ms per redraw: ", line)

func _again(k: Control, i: int) -> void:
	var t0 := Time.get_ticks_usec()
	for n in 20: k._draw()
	_us[i] = (Time.get_ticks_usec() - t0) / 20000.0

# ================================================================== pictures
func _pictures() -> void:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return
	for set_ in sets:
		if set_ == "quiet": _start({"hour": 5.6, "traffic": 0.2})
		elif set_ == "bad": _start({"hour": 21.0, "weather": "storm", "traffic": 1.0})
		else: _start()
		Game.building = Building.new(); Game.field = AirportField.new(3); _link(); for i in 30: Game.building.step(1.0)
		if set_ == "bad": _trouble()
		var world := _world()
		for id in IDS:
			if only.is_empty() or only.has(id): _open(id)
		for i in 40:
			Sim.step(0.1); Sim.step(0.1); Sim.step(0.1); Sim.step(0.1)
			if i % 3 == 0: Game.building.step(1.0); Game.field.step(1.0)
			for id in boxes: boxes[id][1]._process(0.4)
			if i % 8 == 0: await tree.process_frame
		if boxes.has("table") and OS.get_cmdline_user_args().has("--orders"): boxes.table[1].open_runway("09R/27L")
		elif boxes.has("table") and OS.get_cmdline_user_args().has("--pick"): for a in Sim.aircraft: if a.phase == Aircraft.Phase.TAXI_OUT: Game.select(a)
		for id in boxes: boxes[id][1]._process(1.0)
		for i in 3: await tree.process_frame
		await RenderingServer.frame_post_draw
		for id in boxes: boxes[id][0].get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, set_]); print("SHOT ", id, " ", set_)
		_close(); world.queue_free(); await tree.process_frame

## A plain stand-in for the airport, enough to see that the cameras film: sky, sun, grass, runways and a box for every plane.
func _world() -> Node3D:
	var n := Node3D.new(); tree.root.add_child(n); var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_SKY; env.environment.sky = Sky.new(); env.environment.sky.sky_material = ProceduralSkyMaterial.new(); n.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-28, 60, 0); n.add_child(sun)
	var add := func(p: Vector3, size: Vector3, col: Color) -> void:
		var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; var mat := StandardMaterial3D.new(); mat.albedo_color = col; b.material = mat; mi.mesh = b; mi.position = p; n.add_child(mi)
	add.call(Vector3(0, -0.6, -300), Vector3(9000, 1, 5000), Color("5d7043"))
	for k in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[k]; add.call(Vector3((q.x0 + q.x1) * 0.5, 0, q.z), Vector3(q.x1 - q.x0, 0.2, 45), Color("4a4d50"))
	for a in Sim.aircraft: if a.on_ground: add.call(a.pos + Vector3(0, 4, 0), Vector3(30, 5, 5), Color("e8ecef"))
	var cams := TowerCameras.new(); n.add_child(cams); return n

func _trouble() -> void:
	var f: AirportField = Game.field; var b: Building = Game.building
	f.rain = 1.0; for i in 3: f.surface["09L/27R"][i].water = 1.5 + i * 1.6; f.surface["09R/27L"][i].water = 0.6
	f.order_job("inspect", "09L/27R"); f.order_job("sweep", "09R/27L"); for i in 100: f.step(1.0)
	b.faults["gen_start"] = true; b.fail_mains(); for i in 12: b.step(1.0)
	for a in Sim.aircraft: if a.is_arrival and not a.on_ground: a.emergency = "engine"; break
	Bus.alert_raised.emit({"text": "Two planes too close on final 27R", "level": "alert"})
