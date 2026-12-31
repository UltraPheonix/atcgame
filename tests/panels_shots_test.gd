extends RefCounted
## Pictures of the console panels in many states, for looking at (needs a display; skipped when headless).
##   xvfb-run godot res://tests/runner.tscn -- --suite=panels_shots --out=/dir --only=strips[,voice_live]
var out := ""; var only := []; var tree: SceneTree
var _scene := ""
const PH := Aircraft.Phase

func run() -> Array:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return []
	tree = Engine.get_main_loop(); await _wait(2)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7).split(",")
	for g in [_strips, _delivery, _voice, _atis, _lighting, _runways, _emergency, _staffing, _choices]: await g.call()
	return []

func _want(n: String) -> bool:
	return only.is_empty() or only.any(func(o): return n.begins_with(o) or o.begins_with(n + "_"))

func _wait(n := 12) -> void:
	for i in n: await tree.process_frame

func _start(mock := true, cfg := {}) -> void:
	var c := {"seed": 7, "hour": 10.0, "weather": "fair", "traffic": 0.8, "minutes": 60.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}}
	c.merge(cfg, true); Game.start_shift(c)
	Sim.time = 900.0 if mock else Sim.time
	if mock: load("res://core/mock_traffic.gd").populate()
	Sim.running = false

func _warp(s: float) -> void:
	var t := 0.0
	while t < s: Sim.step(0.1); t += 0.1

func _find(ph: int, own := &"") -> Aircraft:
	for a in Sim.aircraft:
		if a.phase == ph and (own == &"" or a.controller == own): return a
	return null

static func mouse(v: SubViewport, p: Vector2, button := 0, pressed := false, mask := 0) -> void:
	if button == 0:
		var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; m.button_mask = mask; v.push_input(m, true)
	else:
		var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = button; b.pressed = pressed; v.push_input(b, true)

static func click(v: SubViewport, p: Vector2, button := 1) -> void:
	mouse(v, p); mouse(v, p, button, true); mouse(v, p, button, false)

## Presses the first visible button whose words begin like this.
static func press(c: Node, words: String) -> bool:
	for b in c.find_children("*", "BaseButton", true, false):
		if "text" in b and str(b.text).begins_with(words) and b.is_visible_in_tree() and not b.disabled: b.pressed.emit(); return true
	print("no button ", words); return false

## One panel in its own viewport; steps are Callables taking (panel, viewport), a few frames apart.
func _shot(name: String, id: String, steps := [], settle := 40) -> void:
	if not _want(name): return
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.gui_embed_subwindows = true; v.render_target_update_mode = SubViewport.UPDATE_DISABLED; v.msaa_2d = Viewport.MSAA_4X
	tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); await _wait(20)
	for s in steps: s.call(c, v); await _wait(12)
	await _wait(settle); v.render_target_update_mode = SubViewport.UPDATE_ONCE; await _wait(1); await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png("%s/%s.png" % [out, name]); print("saved ", name); v.queue_free(); await _wait(2)

func _strips() -> void:
	if not _want("strips"): return
	if only != ["strips_ai"]: await _strips_mock()
	if _want("strips_ai"): # everything staffed by the AI on a busy day, with the panels only watching
		_start(false, {"traffic": 1.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
		for i in 9000: Sim.step(0.1)
		for id in ["strips_twr", "strips_gnd", "strips_app", "voice_app", "staffing"]: await _shot("strips_ai_" + id, id)

func _strips_mock() -> void:
	_start()
	for a in Sim.aircraft: a.request_time = Sim.time - float((a.id * 37) % 150); a.sched_time = Sim.time + 60.0 * (a.id % 9)
	await _shot("strips_del", "strips_del", [func(_c, _v): Game.select(_find(PH.PARKED, &"DEL"))])
	await _shot("strips_gnd", "strips_gnd")
	Sim.separation.dep_log["09R/27L"] = {"time": Sim.time - 30.0, "id": 1, "wake": "H", "type": "B77W", "callsign": "MBA214"}
	var f := _find(PH.FINAL, &"TWR"); f.cleared_land = true
	await _shot("strips_twr", "strips_twr", [func(_c, _v): Game.select(_find(PH.HOLD_SHORT))])
	Sim.raise_alert("alert", "runway incursion", "Runway incursion 27L: %s" % _find(PH.HOLD_SHORT).callsign, [_find(PH.HOLD_SHORT)], "x1")
	await _shot("strips_twr_alert", "strips_twr", [func(c, _v): c._toggle_block("09L/27R"); c._toggle_block("09R/27L"),
		func(c, v):
			var s: FlightStrip = c.strips[f.id]; click(v, s.global_position + Vector2(300, 20), 2)
			var h: FlightStrip = c.strips[_find(PH.HOLD_SHORT).id]; h.cocked = true])
	Sim.clear_alert("x1"); PanelCommon.blocked.clear()
	var em := _find(PH.ARRIVAL, &"APP"); em.emergency = "engine"; em.request = &"CHECKIN"; em.request_time = Sim.time - 130.0
	await _shot("strips_app", "strips_app")
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	await _shot("strips_empty", "strips_twr")
	if _want("strips_live"):
		_start(false); _warp(900.0)
		for id in ["strips_del", "strips_gnd", "strips_twr", "strips_app"]: await _shot("strips_live_" + id.substr(7), id)


## Take-off slots, the fog rules in steps and a quiet night, where the player sees them
func _choices() -> void:
	if not _want("choices"): return
	var f := AirportSystems.new(); tree.root.add_child(f); _start(false, {"living": true, "hour": 22.6, "flow": "WEST", "traffic": 0.9}); f.rebuild(Sim.cfg)
	for x: Dictionary in Sim.weather.frames: x.dir = 80.0; x.wind_kt = 6.0; x.gust_kt = 0.0
	for i in 5000: Sim.step(0.1); f.advance(0.1)
	var c: Choices = Life.it.choices; var n := 0
	for a: Aircraft in Sim.aircraft:
		if a.is_arrival or not a.on_ground or a.airline == "" or n > 4: continue
		if a.tags.has("slot"): c.slots._on_gone(a)
		c.slots.give(a, Sim.time + [200.0, -200.0, 500.0, -20.0, 60.0][n]); n += 1
	for id in ["strips_gnd", "strips_twr", "strips_del", "departures_del"]: await _shot("choices_" + id, id)
	if not c.is_open("quiet"): c.quiet._ask(6.0, "WEST")
	for id: int in Life.it.calls.open.keys(): Life.it.calls._done(id, true, true)
	await _shot("choices_runways", "runway_config")
	for q in ["none", "ready", "force"]:
		if q != "none": c.fog.step = FogSteps.READY; c.fog.ready_t = Sim.time
		if q == "force": f.f.set_low_vis(true); c.fog.second()
		await _shot("choices_fog_" + q, "airport", [func(d, _v): d.open_page("Fog")])
	f.queue_free(); await _wait(2)

func _delivery() -> void:
	if not _want("delivery"): return
	_start(false, {"traffic": 1.0}); _warp(240.0)
	await _shot("delivery_draft", "delivery")
	var a: Aircraft = null
	for x in Sim.aircraft:
		if x.request == &"CLEARANCE" and not x.plan_errors.is_empty(): a = x
	if a == null:
		for x in Sim.aircraft: if x.request == &"CLEARANCE": a = x
		var f: Dictionary = Airport.DEP_FIXES; for k in f: if k != a.fix: a.sid = f[k].sid
	Game.select(a); await _shot("delivery_error", "delivery")
	await _shot("delivery_heard", "delivery", [func(c, _v): c.read(); _run_radio(60.0, func(): return c.job().stage == "heard"); _run_radio(9.0), func(c, _v):
		var w: Dictionary = c.job()
		if w.stage != "heard": print("stage is ", w.stage)
		w.heard["alt"] = 6000; w.text = w.text if w.text != "" else "cleared"; c.tick(0.1)])
	await _shot("delivery_done", "delivery", [func(c, _v): c.read(); _run_radio(40.0), func(c, _v): c.accept()])
	Settings.set_v("game/help", "controller", false); Game.select(Sim.aircraft.filter(func(x): return x.request == &"CLEARANCE")[0])
	await _shot("delivery_blank", "delivery", [func(c, _v): c._set_value("sid", "SALTY2"); c._set_value("alt", 6000)]); Settings.set_v("game/help", "trainee", false)
	for x in Sim.aircraft.duplicate(): Sim.remove_aircraft(x)
	await _shot("delivery_empty", "delivery")

func _run_radio(sec: float, until := func(): return false) -> void:
	var t := 0.0
	while t < sec and not until.call(): Sim.step(0.1); Radio._process(0.1); t += 0.1

func _voice() -> void:
	if not _want("voice"): return
	_start(false, {"traffic": 0.9, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}})
	await _shot("voice_empty", "voice_twr")
	for i in 700: Sim.step(0.5); Radio.step(0.5)
	Radio.set_monitor(&"GND", true); Game.select(_find(PH.FINAL))
	await _shot("voice_twr", "voice_twr", [func(c, _v): c.hotline(&"GND"), func(c, _v): c.replay()], 6)
	Radio.log.append({"time": Sim.time - 3.0, "pos": &"APP", "freq": "", "from": "PILOT", "callsign": "MBA214", "ac_id": 1, "text": "Mayday, mayday, mayday, Meridian 214, engine failure", "spoken": "", "dur": 4.0, "kind": "EMERGENCY", "player": false, "error": null})
	await _shot("voice_alert", "voice_gnd", [func(c, _v): c.step(1)], 6)

func _atis() -> void:
	if not _want("atis"): return
	_start(false, {"weather": "rain"}); _warp(5.0)
	await _shot("atis_ok", "atis")
	Sim.set_runway_config({"flow": "EAST", "arr": ["09L"], "dep": ["09R"]}); Sim.wx.vis_sm = 1.5; Sim.wx.altimeter -= 0.08; Sim.atis_mod._chk = 0.0; Sim.atis_mod.step(0.1)
	await _shot("atis_stale", "atis", [func(c, _v): press(c, "Birds"); press(c, "Delays"); press(c, "Listen")])

func _lighting() -> void:
	if not _want("lighting"): return
	_start(true, {"hour": 22.0}); await _shot("lighting_night", "lighting")
	await _shot("lighting_manual", "lighting", [func(c, _v): c._knobs["rwy:09L/27R"].turn_to(1); c._knobs["twy:"].turn_to(0)])
	_start(true, {"hour": 13.0}); await _shot("lighting_day", "lighting")
	Sim.wx.vis_sm = 0.5; await _shot("lighting_fog", "lighting", [func(c, _v): press(c, "Low vis")])
	if "building" in Game:
		var old = Game.building; Game.building = Building.new(); Game.building.step(0.1); Game.building.set_breaker("lights_n", false); await _shot("lighting_power", "lighting"); Game.building = old

func _runways() -> void:
	if not _want("runway_config"): return
	_start(true); await _shot("runway_config_now", "runway_config")
	await _shot("runway_config_review", "runway_config", [func(c, _v): press(c, "South only"), func(c, _v): press(c, "Review")])
	await _shot("runway_config_bad", "runway_config", [func(c, _v): Sim.weather.mean_dir = 280.0; Sim.weather.mean_kt = 18.0; Sim.weather.mean_gust = 27.0; press(c, "East")])
	await _shot("runway_config_change", "runway_config", [func(c, _v): Sim.weather.mean_kt = 3.0; press(c, "East"), func(c, _v): press(c, "Review"), func(c, _v): press(c, "Confirm")])

func _emergency() -> void:
	if not _want("emergency"): return
	_start(true); await _shot("emergency_quiet", "emergency")
	var a := _find(PH.FINAL); a.emergency = "engine"; a.on_fire = true; a.fuel_min = 38.0; var b := _find(PH.ARRIVAL); b.emergency = "fuel"; b.fuel_min = 11.0; Game.select(a)
	await _shot("emergency_open", "emergency", [func(c, v): click(v, c._centre())])
	await _shot("emergency_called", "emergency", [func(c, v): click(v, c._centre()), func(c, v): click(v, c._centre()); press(c, "09L")])

func _staffing() -> void:
	if not _want("staffing"): return
	_start(false, {"traffic": 0.9, "title": "Morning rush"}); _warp(420.0); Sim.score.points = 1240; Sim.score.streak = 6; Sim.score.landings = 7; Sim.score.takeoffs = 5
	await _shot("staffing_board", "staffing")
	await _shot("staffing_take", "staffing", [func(c, _v): c.ask(&"APP")])
	await _shot("staffing_end", "staffing", [func(c, _v): press(c, "End shift")])
