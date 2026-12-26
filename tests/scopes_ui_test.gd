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
	if ended < 8: fails.append("only %d of 8 parts ran to the end (script error?)" % ended)
	return fails

func _all() -> void:
	tree = Engine.get_main_loop(); await _wait(2)
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}, "events": false, "dynamic_weather": false})
	load("res://core/mock_traffic.gd").populate(); Sim.running = false
	_routes(); _tags(); _weather()
	await _composer(); await _desk(); await _radar(); await _surface()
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
func _key(k: int) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = true; Input.parse_input_event(e); Input.flush_buffered_events()

func _composer() -> void:
	var c = load("res://ui/composer.gd").new(); c.overlay_mode = &"always"; tree.root.add_child(c); c.Fake.force = true; await _wait()
	var P := Aircraft.Phase; var sent := []; Bus.command_executed.connect(func(a, cmd): sent.append([a, cmd]))
	# every aircraft, every position it can be with: build the grid, open every editor, preview words
	for a: Aircraft in Sim.aircraft:
		var own := a.controller
		for p in Airport.POSITIONS:
			a.controller = p; Game.select(null); Game.select(a)
			ok(c.is_open() and c.pos == p, "%s with %s: composer not open" % [a.callsign, p])
			for d in c.descs:
				if not d.enabled: continue
				c.stack = []; c.pick(d.t)
				ok(not c.pending_cmd(d.t).is_empty(), "%s: %s not added" % [a.callsign, d.t])
				if not d.params.is_empty(): ok(c.editing == d.t and c.overlay.edit.get_child_count() > 1, "%s: no controls for %s" % [a.callsign, d.t])
				ok(c.preview().length() > 3, "%s: no words for %s" % [a.callsign, d.t]); c.close_editor(false)
			c.stack = []; c.changed()
		a.controller = own
	await _wait()
	# conflicts, order, drafts
	var arr := _find(P.ARRIVAL, &"APP"); var fin := _find(P.FINAL, &"TWR")
	Game.select(arr); c.pick("APPROACH"); c.pick("HEADING"); c.pick("ALTITUDE"); ok(c.stack.map(func(q): return q.t) == ["HEADING", "ALTITUDE", "APPROACH"], "order spoken")
	c.pick("DIRECT"); ok(c.pending_cmd("HEADING").is_empty() and c.stack.size() == 3, "direct replaces heading")
	Game.select(fin); ok(c.stack.is_empty(), "new aircraft starts empty"); c.pick("LAND"); Game.select(arr); ok(c.stack.size() == 3, "draft kept"); Game.select(fin); ok(c.stack.size() == 1 and c.stack[0].t == "LAND", "second draft kept")
	c.pick("GO_AROUND"); ok(c.stack.size() == 1 and c.stack[0].t == "GO_AROUND", "go around replaces landing clearance"); c.remove("GO_AROUND"); ok(c.stack.is_empty(), "removed")
	# propose from the scopes
	Game.select(arr); c.stack = []; c.close_editor(false); ok(c.propose({"t": "HEADING", "hdg": 240, "turn": ""}) and int(c.pending_cmd("HEADING").hdg) == 240 and c.editing == "HEADING", "propose heading")
	ok(c.propose({"t": "HEADING", "hdg": 95, "turn": "L"}) and c.stack.size() == 1 and int(c.pending_cmd("HEADING").hdg) == 95 and c.pending_cmd("HEADING").turn == "L", "propose again updates")
	ok(not c.propose({"t": "PUSHBACK", "face": "E"}), "propose something impossible")
	# keys, transmit
	c.stack = []; c.close_editor(false); c.changed(); _key(KEY_V); await _wait(1); ok(not c.pending_cmd("HEADING").is_empty(), "key opens heading"); _key(KEY_ESCAPE); await _wait(1); ok(c.editing == "" and Game.selected == arr, "Escape goes back first")
	_key(KEY_SPACE); await _wait(1); ok(c.stack.is_empty(), "Space transmits"); ok(c._replies.has(arr.id) and c._replies[arr.id].atc != "", "words remembered")
	_key(KEY_ESCAPE); await _wait(1); ok(Game.selected == null, "Escape deselects"); ok(not c.wants_mouse(), "closed")
	# correcting
	Game.select(arr); c._replies[arr.id] = {"wait": true, "text": "", "atc": "x", "msg": {}, "can_correct": false}
	c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Turning.", "kind": "READBACK"}); ok(c._replies[arr.id].can_correct and not c._replies[arr.id].wait, "a readback can be challenged")
	c._replies[arr.id] = {"wait": true, "text": "", "atc": "x", "msg": {}, "can_correct": false}
	c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Unable.", "kind": "UNABLE"}); ok(not c._replies[arr.id].can_correct, "unable is not a readback")
	c._replies[arr.id].wait = true; c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Checking in.", "kind": "CHECKIN"}); ok(c._replies[arr.id].wait, "its own call is not the answer")
	# not ours
	Game.staffing[&"APP"] = "AI"; Bus.staffing_changed.emit(); await _wait(1); ok(c.pos == &"" and c.descs.is_empty() and c.stack.is_empty(), "computer has it: nothing offered"); ok(not c.propose({"t": "HEADING", "hdg": 10}), "no proposals for others' traffic")
	Game.staffing[&"APP"] = "PLAYER"; Bus.staffing_changed.emit(); await _wait(1); ok(c.pos == &"APP" and not c.descs.is_empty(), "taken over again")
	# a mouse-only round trip on real button positions
	Game.select(null); await _wait(1); Game.select(fin); await _wait(16)
	var land: Control = null
	for b in c.overlay.grid.get_children(): if b.get_meta("t", "") == "LAND": land = b
	ok(land != null, "no landing button")
	if land: _click(tree.root, land.global_position + land.size * 0.5); await _wait(2); ok(not c.pending_cmd("LAND").is_empty(), "clicking the button adds it"); _click(tree.root, c.overlay.send.global_position + c.overlay.send.size * 0.5); await _wait(2); ok(c.stack.is_empty(), "clicking Transmit sends it")
	c.queue_free(); Game.select(null); await _wait()
	ended += 1

## The desk screens: two of them at once, always showing the same transmission.
func _desk() -> void:
	var b = load("res://ui/composer.gd").new(); b.overlay_mode = &"auto"; tree.root.add_child(b); b.Fake.force = true
	var made := []
	for p in [&"TWR", &"APP"]:
		var v := SubViewport.new(); v.size = Vector2i(1000, 1300); v.disable_3d = true; v.gui_embed_subwindows = true; tree.root.add_child(v)
		var c = load("res://ui/composer_desk.gd").new(); c.size = Vector2(1000, 1300); c.setup({"position": p}); v.add_child(c); made.append([v, c])
	await tree.create_timer(0.6).timeout
	ok(b.overlay == null, "the window over the view goes away once desks have their own"); ok(not b.wants_mouse() and b.at_desk(), "shortcuts work at the desk")
	var d = made[0][1]; var row := -1
	for i in d._rows.size(): if d._rows[i].ac.phase == Aircraft.Phase.FINAL and not d._rows[i].has("plain"): row = i; break
	ok(row >= 0, "callers are listed on the desk screen"); if row < 0: return
	var k: float = d.root.scale.x; var at: Vector2 = (d.list.position + d._rows[row].r.get_center()) * k; var want: Aircraft = d._rows[row].ac
	_click(made[0][0], at); await _wait(2); ok(Game.selected == want, "touching a caller selects it")
	await tree.create_timer(0.4).timeout
	var land: Control = null
	for q in d.win.grid.get_children(): if q.get_meta("t", "") == "LAND": land = q
	ok(land != null, "commands on the desk screen")
	if land: _click(made[0][0], land.get_global_transform() * (land.size * 0.5)); await _wait(2); ok(not b.pending_cmd("LAND").is_empty(), "touching a command adds it")
	ok(made[1][1].win.chips.get_child_count() == b.stack.size() and b.stack.size() > 0, "the other desk shows the same transmission")
	# a screen that is switched on while an aircraft is already selected has to show its commands too
	var lv := SubViewport.new(); lv.size = Vector2i(1000, 1300); lv.disable_3d = true; tree.root.add_child(lv)
	var late = load("res://ui/composer_desk.gd").new(); late.size = Vector2(1000, 1300); late.setup({"position": &"GND"}); lv.add_child(late); await tree.create_timer(0.3).timeout
	ok(late.win.grid.get_child_count() == d.win.grid.get_child_count() and d.win.grid.get_child_count() > 3, "late screen shows the commands (%d, not %d)" % [late.win.grid.get_child_count(), d.win.grid.get_child_count()])
	ok(late.win.chips.get_child_count() == b.stack.size(), "late screen shows the transmission"); lv.queue_free()
	_click(made[0][0], d.win.send.get_global_transform() * (d.win.send.size * 0.5)); await _wait(2); ok(b.stack.is_empty(), "Transmit works on the desk screen")
	for m in made: m[0].queue_free()
	b.queue_free(); Game.select(null); await _wait()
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
	var comp = load("res://ui/composer.gd").new(); comp.overlay_mode = &"always"; tree.root.add_child(comp); comp.Fake.force = true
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
	var comp = load("res://ui/composer.gd").new(); comp.overlay_mode = &"always"; tree.root.add_child(comp); comp.Fake.force = true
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
