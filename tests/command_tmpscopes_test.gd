extends RefCounted
## Headless tests of the command builder, the taxi route builder, the data block layout and the scopes' pointer handling, on frozen traffic.
var fails: Array = []
var ended := 0   ## parts that ran to their last line: a script error stops a part without failing it
var tree: SceneTree
const Tags := preload("res://panels/radar_tags.gd")

func ok(cond: bool, what: String) -> void:
	if not cond: fails.append(what)

func run() -> Array:
	await _all()
	if ended < 6: fails.append("only %d of 6 parts ran to the end (script error?)" % ended)
	return fails

func _all() -> void:
	tree = Engine.get_main_loop(); await _wait(2)
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}, "events": false, "dynamic_weather": false})
	load("res://core/mock_traffic.gd").populate(); Sim.running = false
	_routes(); _tags(); _weather()
	await _radar(); await _surface()
	Game.select(null)
	ended += 1

func _wait(n := 3) -> void:
	for i in n: await tree.process_frame

func _find(ph: int, own := &"") -> Aircraft:
	for a in Sim.aircraft:
		if a.phase == ph and (own == &"" or a.controller == own): return a
	return null

# ------------------------------------------------------------------ routes
func _routes() -> void:
	var n := 0
	for st in Airport.stands:
		for en in ["A1", "A2"]:
			for via in [[], ["K", "T", "A"], ["H", "B", "A"], ["G", "A"], ["F", "B", "T", "A"]]:
				var r := SurfaceRoute.ordered("K_S" + st, "H_" + en, via); n += 1
				if r.is_empty():
					if via.is_empty(): ok(false, "no route from %s to %s" % [st, en])
					continue
				ok(r[0] == "K_S" + st and r[-1] == "H_" + en, "route ends wrong")
				for i in r.size() - 1: ok(Airport.edges.has(r[i] + ">" + r[i + 1]), "gap in route %s" % [r])
				var names := SurfaceRoute.say_names(r); var last := -1
				for v in via:
					var at := names.find(v, last + 1); ok(at > last, "%s to %s via %s came out as %s" % [st, en, via, names]); last = maxi(last, at)
				if via.size() > 1 and via[0] != "K": ok(names.size() <= via.size() + 2, "%s to %s via %s is a detour: %s" % [st, en, via, names])
				ok(Airport.route_crossings(r).is_empty(), "taxi to 27L should not cross a runway: %s" % [names])
	ok(n > 200, "too few routes tested")
	var a := _find(Aircraft.Phase.TAXI_OUT, &"GND"); var c := {"t": "TAXI", "runway": "27L", "entry": "A1"}
	ok(SurfaceRoute.fill(a, c, []) and c.route[-1] == "H_A1" and not c.via.is_empty(), "fill")
	ok(SurfaceRoute.taxiway_at(Airport.nodes["H_A1"].p).name == "A1", "taxiway_at a holding point")

# ------------------------------------------------------------------ data blocks
	ended += 1
func _tags() -> void:
	var t := Tags.new(); var rng := RandomNumberGenerator.new(); rng.seed = 5
	var items := []
	for i in 14: items.append({"key": i, "p": Vector2(500 + rng.randf_range(-190, 190), 500 + rng.randf_range(-190, 190)), "size": Vector2(118, 50), "prio": 0.0})
	var b := Rect2(0, 0, 1000, 1000); var out := {}
	for k in 60: out = t.place(items, b, [34.0, 60.0, 90.0, 130.0], 0.1, 12.0)
	var hit := 0; var rs: Array = out.values()
	for i in rs.size():
		var r: Rect2 = rs[i] if rs[i] is Rect2 else rs[i].rect
		ok(b.grow(1).encloses(r), "block off the screen")
		for j in range(i + 1, rs.size()):
			var q: Rect2 = rs[j] if rs[j] is Rect2 else rs[j].rect
			if r.intersects(q): hit += 1
	ok(hit <= 1, "%d of 14 crowded blocks overlap" % hit)
	ended += 1

func _weather() -> void:
	var W: GDScript = load("res://panels/weather.gd"); Sim.wx = WeatherState.from_preset("fair"); Sim.wx.set_meta("storm", {})
	var m: String = W.metar({"dir": 273.0, "kt": 9.2, "gust": 0.0})
	ok(m.begins_with("KHDB 15") and m.contains(" 27009KT 10SM ") and m.contains(" A3001"), "METAR: " + m)
	Sim.wx.vis_sm = 0.5; Sim.wx.rvr_ft = 2400.0; Sim.wx.cover = 1.0; Sim.wx.ceiling_ft = 200.0; Sim.wx.temp_c = -3.0; Sim.wx.dew_c = -4.0
	m = W.metar({"dir": 5.0, "kt": 18.0, "gust": 29.0}); ok(m.contains(" 1/2SM R27R/2400FT FG OVC002 M03/M04 ") and m.contains("18G29KT"), "METAR in fog: " + m)
	ok(W.shear() == "", "wind shear alert without a reason"); Sim.wx.set_meta("storm", {"pos": Airport.final_point("27R", 1.0), "radius_nm": 2.0, "strength": 0.9}); ok(W.shear() != "", "storm on final should raise wind shear")
	Sim.wx = WeatherState.from_preset("fair"); Sim.wx.set_meta("storm", {})

# ------------------------------------------------------------------ composer
	ended += 1
func _click(v: Viewport, p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse(v, p); _mouse(v, p, button, true); _mouse(v, p, button, false)

static func _mouse(v: Viewport, p: Vector2, button := 0, pressed := false, mask := 0) -> void:
	if button == 0:
		var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; m.button_mask = mask; v.push_input(m, true)
	else:
		var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = button; b.pressed = pressed; b.button_mask = 1 << (button - 1) if pressed else 0; v.push_input(b, true)

func _drag(v: Viewport, a: Vector2, b: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse(v, a); _mouse(v, a, button, true)
	for i in 6: _mouse(v, a.lerp(b, (i + 1) / 6.0), 0, false, 1 << (button - 1))
	_mouse(v, b, button, false)

func _panel(id: String) -> Array:
	var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; v.gui_embed_subwindows = true; tree.root.add_child(v)
	var c := PanelScreen.make_content(id); v.add_child(c); await _wait(4); return [v, c]

# ------------------------------------------------------------------ radar
func _radar() -> void:
	var comp = load("res://ui/composer.gd").new(); tree.root.add_child(comp); comp.Fake.force = true
	var q: Array = await _panel("radar_app"); var v: SubViewport = q[0]; var r = q[1]
	var a := _find(Aircraft.Phase.ARRIVAL, &"APP"); Game.select(null)
	ok(r.tracks.has(a.id), "arrival has a track"); if not r.tracks.has(a.id): return
	await tree.create_timer(0.3).timeout; var p: Vector2 = r.tl.position + r._px(a.pos)
	_click(v, p); await _wait(1); ok(Game.selected == a, "clicking a target selects it")
	var want := 240.0; _drag(v, p, p + Vector2(0, -260).rotated(deg_to_rad(want))); await _wait(1)
	var h: Dictionary = comp.pending_cmd("HEADING"); ok(not h.is_empty() and absf(Units.turn(float(h.get("hdg", 0)), want)) < 6.0, "dragging from the target gives a heading, got %s" % [h])
	var z: float = r.map.range_nm; for i in 3: _mouse(v, Vector2(900, 900), MOUSE_BUTTON_WHEEL_UP, true)
	await _wait(1); ok(r.map.range_nm < z, "wheel zooms in")
	for i in 40: _mouse(v, Vector2(900, 900), MOUSE_BUTTON_WHEEL_DOWN, true)
	await _wait(1); ok(is_equal_approx(r.map.range_nm, 60.0), "zoom stops at 60, is %s" % r.map.range_nm)
	for i in 60: _mouse(v, Vector2(900, 900), MOUSE_BUTTON_WHEEL_UP, true)
	await _wait(1); ok(is_equal_approx(r.map.range_nm, 6.0), "zoom stops at 6, is %s" % r.map.range_nm)
	var ctr: Vector2 = r.map.ctr; _drag(v, Vector2(700, 1300), Vector2(900, 1200)); await _wait(1); ok(r.map.ctr != ctr, "dragging empty scope pans")
	ok(Game.selected == a, "panning keeps the selection")
	v.queue_free(); comp.queue_free(); await _wait()

# ------------------------------------------------------------------ surface
	ended += 1
func _surface() -> void:
	var comp = load("res://ui/composer.gd").new(); tree.root.add_child(comp); comp.Fake.force = true
	var q: Array = await _panel("asde_gnd"); var v: SubViewport = q[0]; var s = q[1]; var mv = s.main_view
	var a := _find(Aircraft.Phase.TAXI_OUT, &"GND"); Game.select(null)
	var at := func(pt: Vector3) -> Vector2: return mv.global_position + mv.m(pt)
	_click(v, at.call(a.pos)); await _wait(2); ok(Game.selected == a, "clicking an aircraft on the map selects it")
	var hb: Vector3 = Airport.nodes["H_A2"].p
	var tp := Vector3.ZERO
	for k in Airport.edges:
		if Airport.edges[k].name == "T": tp = (Airport.nodes[Airport.edges[k].a].p + Airport.nodes[Airport.edges[k].b].p) * 0.5
	_click(v, at.call(tp)); await _wait(1); ok(not s.plan.is_empty() and s.plan.via.has("T"), "clicking a taxiway starts a route: %s" % [s.plan.get("via", [])])
	_click(v, at.call(hb)); await _wait(1); ok(str(s.plan.get("cmd", {}).get("entry", "")) == "A2", "clicking a holding point sets the goal")
	_click(v, at.call(tp), MOUSE_BUTTON_RIGHT); await _wait(2)
	var c: Dictionary = comp.pending_cmd("TAXI"); ok(not c.is_empty() and c.entry == "A2" and c.via.has("T") and c.route[-1] == "H_A2", "right click hands the route over: %s" % [c.get("via", [])])
	v.queue_free(); comp.queue_free(); await _wait()
	for id in ["asde_twr", "radar_twr", "weather", "weather_app"]:
		q = await _panel(id); ok(q[1] != null, id); q[0].queue_free(); await _wait(1)
	ended += 1
