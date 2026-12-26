extends RefCounted
## Pictures of the scopes builder's screens in many states, for looking at (needs a display; skipped when headless).
##   xvfb-run godot res://tests/runner.tscn -- --suite=scopes_shots --out=/dir [--only=composer] [--big]
var out := ""; var tree: SceneTree; var vp: Viewport
func run() -> Array:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return []
	tree = Engine.get_main_loop(); vp = tree.root; var only := ""
	await _wait(2)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7)
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}, "events": false, "dynamic_weather": false})
	load("res://core/mock_traffic.gd").populate(); Sim.running = false
	if only == "" or only == "composer": await _composer()
	if only == "" or only == "radar": await _radar()
	if only == "" or only == "surface": await _surface()
	if only == "" or only == "weather": await _weather()
	if only == "" or only == "desk": await _desk()
	if only == "live": await _live()
	return []

func _wait(n := 12) -> void:
	for i in n: await tree.process_frame

func _find(ph: int, own := &"") -> Aircraft:
	for a in Sim.aircraft:
		if a.phase == ph and (own == &"" or a.controller == own): return a
	return null

func _composer() -> void:
	var c = load("res://ui/composer.gd").new(); c.overlay_mode = &"always"; c.name = "Composer"; tree.root.add_child(c); c.Fake.force = true
	var P := Aircraft.Phase
	var shots := [
		[_find(P.HOLD_SHORT), ["LUAW"]], [_find(P.FINAL, &"TWR"), ["LAND", "EXIT"]], [_find(P.ARRIVAL), ["HEADING"]], [_find(P.ARRIVAL), ["HEADING", "ALTITUDE"]],
		[_find(P.ARRIVAL), ["SPEED"]], [_find(P.ARRIVAL), ["APPROACH"]], [_find(P.TAXI_OUT), ["TAXI"]], [_find(P.PARKED, &"DEL"), ["CLEARANCE"]], [_find(P.ARRIVAL), []], [_find(P.PARKED, &"GND"), ["PUSHBACK"]],
	]
	var sheet := Image.create(400 * 5, 822 * 2, false, Image.FORMAT_RGB8); var i := 0
	for s in shots:
		c._drafts.clear(); Game.select(null); await _wait(2); Game.select(s[0]); await _wait(2)
		for t in s[1]:
			c.close_editor(false); c.pick(t)
		if i == 2: c.overlay.edit.get_child(0)._apply(300.0)
		await _wait(16)
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGB8); var k := img.get_height() / 900.0
		var r := img.get_region(Rect2i(int(img.get_width() - 400 * k), int(78 * k), int(400 * k), int(822 * k))); r.resize(400, 822)
		sheet.blit_rect(r, Rect2i(0, 0, 400, 822), Vector2i((i % 5) * 400, (i / 5) * 822)); i += 1
	sheet.save_png(out + "/composer_sheet.png")
	c.queue_free(); Game.select(null)

## One panel in its own viewport, with scripted pointer input: steps are Callables taking (panel, viewport).
func _panel(id: String, steps: Array, name: String) -> void:
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.gui_embed_subwindows = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.msaa_2d = Viewport.MSAA_4X
	tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); await _wait(8)
	for s in steps: s.call(c, v); await _wait(8)
	await _wait(12); await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png("%s/%s.png" % [out, name]); v.queue_free(); await _wait(2)

static func mouse(v: SubViewport, p: Vector2, button := 0, pressed := false, mask := 0) -> void:
	if button == 0:
		var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; m.button_mask = mask; v.push_input(m, true)
	else:
		var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = button; b.pressed = pressed; v.push_input(b, true)

static func drag(v: SubViewport, a: Vector2, b: Vector2, release := true, button := 1) -> void:
	mouse(v, a); mouse(v, a, button, true)
	for i in range(1, 6): mouse(v, a.lerp(b, i / 5.0), 0, false, 1)
	if release: mouse(v, b, button, false)

func _radar() -> void:
	var P := Aircraft.Phase
	Sim.alerts = {1: {"id": 1, "kind": "SEPARATION", "level": "alert", "text": "Separation", "ac": [_find(P.CLIMB, &"APP")], "time": 0.0}}
	Game.select(_find(P.ARRIVAL))
	await _panel("radar_app", [func(c, v): drag(v, c.tl.position + c._px(Game.selected.pos), c.tl.position + c._px(Game.selected.pos) + Vector2(-260, 90), false)], "radar_app")
	Game.select(null); Sim.wx.precip_rate = 0.6; Sim.wx.precip = "rain"
	await _panel("radar_twr", [], "radar_twr"); await _panel("radar_app", [func(c, _v): c._toggle("mva"); c._toggle("routes"); c._toggle_brite(); c._sync_buttons(), func(c, v): var t = c.tracks.values(); drag(v, c.tl.position + t[0].px, c.tl.position + t[t.size() - 1].px)], "radar_app_rain")
	Sim.wx.precip_rate = 0.0; Sim.alerts = {}

func _surface() -> void:
	var P := Aircraft.Phase; var a := _find(P.TAXI_OUT); load("res://ui/composer_fake.gd").force = true
	Sim.vehicles = [{"id": 1, "kind": "tug", "pos": Vector3(-440, 0, 30), "heading": 90.0, "speed": 3.0, "lights": true}, {"id": 2, "kind": "ops", "pos": Vector3(900, 0, -150), "heading": 270.0, "speed": 8.0, "lights": true}]
	Game.select(a)
	var at := func(c, p: Vector3) -> Vector2: return c.main_view.position + c.main_view.m(p)
	await _panel("asde_gnd", [func(c, v):
		for p in [Vector3(1200, 0, -180), Vector3(700, 0, -145), Vector3(1300, 0, -305)]: mouse(v, at.call(c, p), 1, true); mouse(v, at.call(c, p), 1, false)], "surface_gnd")
	Game.select(_find(P.HOLD_SHORT))
	Sim.alerts = {1: {"id": 1, "kind": "INCURSION", "level": "alert", "text": "Runway incursion 27L: MBA564 and SKL490", "ac": [_find(P.LINED_UP), _find(P.HOLD_SHORT)], "time": 0.0}}
	await _panel("asde_twr", [], "surface_twr"); Sim.alerts = {}
	await _panel("asde_gnd", [func(c, _v): c.show_low = false; c._layout(); c.main_view.look("west"); c.main_view.s = 2.2; c.main_view.refresh()], "surface_zoom")
	load("res://ui/composer_fake.gd").force = false; Sim.vehicles = []; Game.select(null)

func _weather() -> void:
	var w: GDScript = load("res://panels/weather.gd"); var rg := RandomNumberGenerator.new(); rg.seed = 3
	Sim.wx = WeatherState.from_preset("storm"); Sim.wx.wind_dir = 238.0; Sim.atis = {"letter": "C", "text": "", "stale": true}; Sim.wx.set_meta("storm", {"pos": Airport.final_point("27R", 2.5), "radius_nm": 3.0, "strength": 0.9})
	w._shared.clear(); w._shared_next = 1e9
	for i in 200: w._shared.append([238.0 + rg.randfn(0, 9), 17.0 + 4.0 * sin(i * 0.05) + maxf(0.0, rg.randfn(0, 4.5))])
	await _panel("weather", [], "weather_storm")
	Sim.wx = WeatherState.from_preset("fair"); Sim.atis = {"letter": "D", "text": ""}; w._shared.clear(); w._shared_next = -1.0
	await _panel("weather", [], "weather_fair"); await _panel("radar_app", [], "radar_calm")

## The real thing after some minutes of computer-run traffic (needs the real Sim).
func _live() -> void:
	var secs := 900.0; var wx := "fair"; var seed_ := 4
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="): secs = float(a.substr(7))
		if a.begins_with("--wx="): wx = a.substr(5)
		if a.begins_with("--seed="): seed_ = int(a.substr(7))
	Game.start_shift({"seed": seed_, "hour": 9.0, "weather": wx, "traffic": 0.8, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}, "events": false, "dynamic_weather": wx != "fair"})
	Sim.running = false
	var pn := []; for id in ["radar_app", "asde_gnd", "radar_twr", "weather"]:
		var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_DISABLED; v.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); pn.append([id, v, c])
	var t := 0.0; var n := 0
	while t < secs:
		for k in 10: Sim.step(0.1)
		t += 1.0; n += 1
		if n % 5 == 0 and t > secs - 60.0: await _wait(1)
	for p in Airport.POSITIONS: Game.staffing[p] = "PLAYER"
	Bus.staffing_changed.emit()
	var pick: Aircraft = null
	for a in Sim.aircraft: if a.phase == Aircraft.Phase.ARRIVAL and a.controller == &"APP": pick = a
	Game.select(pick)
	for q in pn: q[1].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _wait(6); await RenderingServer.frame_post_draw
	for q in pn: q[1].get_texture().get_image().save_png("%s/live_%s.png" % [out, q[0]]); q[1].queue_free()
	Game.select(null); await _wait(2)
	var c = load("res://ui/composer.gd").new(); c.overlay_mode = &"always"; tree.root.add_child(c); c.Fake.force = false; await _wait(2)
	var sheet := Image.create(400 * 5, 822 * 2, false, Image.FORMAT_RGB8); var i := 0; var done := {}
	var list := Sim.aircraft.duplicate(); list.sort_custom(func(a, b): return (a.request != &"") and b.request == &"")
	for a: Aircraft in list:
		var key := "%s %s" % [a.controller, a.phase_name()]
		if done.has(key) or a.controller == &"CTR" or a.controller == &"" or i >= 10: continue
		done[key] = true; Game.select(a); await _wait(2)
		if i % 2 == 1:
			for d in c.descs: if d.primary or (not d.params.is_empty() and d.enabled and i % 4 == 3): c.close_editor(false); c.pick(d.t); break
		await _wait(14); await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGB8); var k := img.get_height() / 900.0
		var r := img.get_region(Rect2i(int(img.get_width() - 400 * k), int(78 * k), int(400 * k), int(822 * k))); r.resize(400, 822)
		sheet.blit_rect(r, Rect2i(0, 0, 400, 822), Vector2i((i % 5) * 400, (i / 5) * 822)); i += 1
	sheet.save_png(out + "/live_composer.png"); c.queue_free(); Game.select(null)

func _desk() -> void:
	var b = load("res://ui/composer.gd").new(); b.overlay_mode = &"never"; tree.root.add_child(b); b.Fake.force = true
	Sim.alerts["x"] = {"id": "x", "level": "alert", "kind": "spacing", "text": "ALB638 is too close behind MBA527", "ac": [_find(Aircraft.Phase.FINAL)], "time": 0.0}
	for a in Sim.aircraft: a.request_time = Sim.time - (a.id % 7) * 13.0
	for j in [[&"TWR", _find(Aircraft.Phase.FINAL, &"TWR"), ["LAND"]], [&"APP", _find(Aircraft.Phase.ARRIVAL), ["HEADING"]], [&"GND", null, []]]:
		var v := SubViewport.new(); v.size = Vector2i(1000, 1300); v.disable_3d = true; v.gui_embed_subwindows = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(v)
		var c = load("res://ui/composer_desk.gd").new(); c.size = Vector2(1000, 1300); c.setup({"position": j[0]}); v.add_child(c); await _wait(4)
		Game.select(j[1]); await _wait(2)
		for t in j[2]: b.pick(t)
		await _wait(20); await RenderingServer.frame_post_draw
		v.get_texture().get_image().save_png("%s/desk_%s.png" % [out, String(j[0]).to_lower()]); v.queue_free()
	Sim.alerts.erase("x"); b.queue_free(); Game.select(null); await _wait(2)
