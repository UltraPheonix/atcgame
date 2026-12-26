extends RefCounted
## Pictures of the airfield screen, the telephone screen and the warning strip in every state, for looking at (needs a display; skipped when headless).
##   xvfb-run godot res://tests/runner.tscn -- --suite=field_desk_shots --out=/dir --only=fine,storm,snow,fog,broken,ask,line,strip
var out := ""; var only := []; var tree: SceneTree; var f: AirportField

func run() -> Array:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return []
	tree = Engine.get_main_loop(); await tree.process_frame; RenderingServer.render_loop_enabled = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7).split(",")
	Game.start_shift({"seed": 7, "hour": 18.2, "weather": "fair", "traffic": 0.8, "minutes": 60.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}})
	Sim.time = 900.0; load("res://core/mock_traffic.gd").populate(); Sim.running = false
	for n in ["fine", "ask", "work", "storm", "snow", "fog", "broken", "stands", "journal", "tap", "line", "line_quiet", "line_ring", "strip", "patched"]: if only.is_empty() or n in only: await call("_" + n, n)
	return []

func _wait(n: int) -> void: for i in n: await tree.process_frame
func _field(mood := 0) -> void:
	f = AirportField.new(5, Airport.stands.keys()); f.hour = Sim.hour; Game.field = f; f.wind_dir = 260.0; f.wind_kt = 11.0; f.active = {"arr": ["27R"], "dep": ["27L"]}
	for i in 40: f.step(1.0)
	match mood:
		1: f.thunder = true; f.rain = 0.9; f.wind_kt = 21.0; f.gust_kt = 33.0; f.vis_sm = 2.0; f.rvr_ft = 4200.0; _go(500.0); f.start_burst(Vector2(1250, -700), 34.0); _go(90.0)
		2: f.temp_c = -5.0; f.dew_c = -5.0; f.snow = 0.9; f.wind_dir = 330.0; f.rvr_ft = 3600.0; _go(1700.0); f.surface["09R/27L"][0].ice = 1.0; for a in _parked(5): f.deice(a.id); _go(1.0)
		3: f.rvr_ft = 800.0; f.vis_sm = 0.2; f.ceiling_ft = 100.0; f.wind_kt = 3.0; _go(60.0)
		4: f.rain = 0.7; for x in ["loc_27R_1", "gp_27L_2", "reg_taxi/A", "wind_27L", "rvr_09L/27R_2", "pump_A", "feed_south", "truck_1", "belt_2", "bridge_12", "drain_09R/27L_1", "radar", "smr", "reg_stopbars/B"]: f.break_part(x); f.drop_debris("09L/27R", 0.62); f.debris["09L/27R"].known = true; f.start_drone(Vector2(-900, -560)); f.call_fire(1); _go(700.0)
func _parked(n: int) -> Array: return Sim.aircraft.filter(func(a): return a.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.PUSHBACK]).slice(0, n)
func _go(s: float) -> void: var t := 0.0; while t < s: f.step(1.0); t += 1.0
func _inbound(rwy: String, nms: Array) -> void:
	Sim.aircraft = Sim.aircraft.filter(func(a): return not a.has_meta("mine")); var r: Dictionary = Airport.RWY[rwy]; var i := 0
	for a in Sim.aircraft: if a.is_arrival and not a.on_ground: a.approach_runway = ""
	for nm in nms: var a := Aircraft.new(); a.set_meta("mine", true); a.id = 900 + Sim.aircraft.size(); a.callsign = ["MBA214", "SKY81", "HLD7", "NOR330"][i % 4]; i += 1; a.is_arrival = true; a.phase = Aircraft.Phase.FINAL; a.on_ground = false; a.gs = 140.0; a.heading = r.hdg; a.approach_runway = rwy; a.pos = r.thr + Vector3(nm * 1852.0 * (1.0 if rwy.begins_with("27") else -1.0), nm * 97.0, 0); Sim.aircraft.append(a)

func _shot(name: String, id: String, steps := []) -> void:
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_DISABLED; v.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); await _wait(14)
	for s in steps: s.call(c, v); await _wait(10)
	c.tick(0.6); await _wait(8); v.render_target_update_mode = SubViewport.UPDATE_ONCE; RenderingServer.render_loop_enabled = true; await tree.process_frame; await RenderingServer.frame_post_draw; await tree.process_frame; await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png("%s/%s.png" % [out, name]); RenderingServer.render_loop_enabled = false; print("SHOT ", name); v.queue_free(); await _wait(2)

func _fine(n: String) -> void: _field(); _inbound("27R", [3.2, 9.5]); await _shot(n, "airport")
func _ask(n: String) -> void: _field(); _inbound("27R", [10.5, 16.0]); f.order_job("inspect", "09L/27R"); f.order_job("lamps", "09R/27L"); _go(85.0); await _shot(n, "airport")
func _work(n: String) -> void:
	_field(); _inbound("27R", [7.5, 13.0]); f.order_job("sweep", "09L/27R"); _go(100.0); f.permit(f.asking()[0].id); _go(120.0); f.order_job("inspect", "09R/27L"); _go(30.0); await _shot(n, "airport")
func _storm(n: String) -> void: _field(1); _inbound("27R", [4.0]); await _shot(n, "airport")
func _snow(n: String) -> void: _field(2); _inbound("27R", [6.0, 14.0]); f.order_job("plough", "09L/27R"); _go(97.0); f.permit(f.asking()[0].id); _go(170.0); await _shot(n, "airport")
func _fog(n: String) -> void: _field(3); _inbound("27R", [5.0]); await _shot(n, "airport", [func(c, _v): c.open_page("Fog")])
func _broken(n: String) -> void: _field(4); await _shot(n, "airport", [func(c, _v): c.open_page("Fog")])
func _stands(n: String) -> void:
	_field(2); _go(400.0); for a in Sim.aircraft.filter(func(x): return x.phase == Aircraft.Phase.TAXI_OUT).slice(0, 2): f.treated[a.id] = 340.0
	f.close_stand("7", "work"); await _shot(n, "airport", [func(c, _v): c.open_page("Stands")])
func _journal(n: String) -> void: _field(4); f.order_job("inspect", "09L/27R"); _go(60.0); await _shot(n, "airport", [func(c, _v): c.open_page("Journal")])
func _tap(n: String) -> void:
	_field(4); await _shot(n, "airport", [func(c, _v): var e := InputEventMouseButton.new(); e.button_index = 1; e.pressed = true; e.position = Vector2(1300, 118); c.map._gui_input(e)])
func _line(n: String) -> void: _field(); f.order_job("inspect", "09L/27R"); _go(60.0); Hotline.main().lift(); await _shot(n, "airport_line", [func(c, _v): c._shown = 999.0])
func _line_quiet(n: String) -> void: _field(); Hotline.main(); await _shot(n, "airport_line")
func _line_ring(n: String) -> void: _field(); Hotline.main(); f.start_drone(Vector2(200, -700)); f.order_job("inspect", "09L/27R"); _go(60.0); await _shot(n, "airport_line")
func _strip(n: String) -> void:
	var v := SubViewport.new(); v.size = Vector2i(1024, 700); v.disable_3d = true; tree.root.add_child(v); var bg := ColorRect.new(); bg.color = UiKit.BG; bg.size = v.size; v.add_child(bg); v.msaa_2d = Viewport.MSAA_4X; var y := 10.0
	for m in [0, 1, 2, 3, 4]:
		_field(m); if m == 4: f.break_part("wind_27R"); f.step(1.0)
		for w in [1000.0, 480.0]: var s: Control = load("res://panels/airport_strip.gd").new(); s.position = Vector2(12, y); s.size = Vector2(w, 52); s.frozen = true; v.add_child(s); s.update(); y += 60.0
	v.render_target_update_mode = SubViewport.UPDATE_ONCE; RenderingServer.render_loop_enabled = true; await tree.process_frame; await RenderingServer.frame_post_draw; await tree.process_frame; await RenderingServer.frame_post_draw; v.get_texture().get_image().save_png("%s/%s.png" % [out, n]); RenderingServer.render_loop_enabled = false; print("SHOT ", n); v.queue_free()
## The screens of others with field/patches/desk_*.patch applied
func _patched(n: String) -> void: _field(4); _inbound("27R", [4.0]); f.break_part("wind_27R"); _go(5.0); Game.selected = null; await _shot(n + "_weather", "weather_twr" if PanelRegistry.P.has("weather_twr") else "weather"); for id in PanelRegistry.P: if PanelRegistry.P[id].script.ends_with("/command.gd") and PanelRegistry.P[id].ctx.get("position", "") == "TWR": await _shot(n + "_command", id); break
