extends RefCounted
## The airfield screen, the telephone screen and the warning strip without a picture: they open in every state, every button and every spot on the map orders
## what it says, all words on buttons fit, and nothing is placed outside its room.
var bad := []; var tree: SceneTree; var f: AirportField; var c: Control
const N := "09L/27R"; const S := "09R/27L"
func ok(v: bool, what: String) -> void: if not v: bad.append(what)
func eq(a: Variant, b: Variant, what: String) -> void: if a != b: bad.append("%s: got %s, wanted %s" % [what, a, b])
func go(s: float) -> void: for i in int(s): f.step(1.0)
func look() -> void: for i in 3: c.tick(0.5)
func press(b: BaseButton) -> void: b.pressed.emit(); look()

func fresh(mood := 0) -> void:
	f = AirportField.new(5, Airport.stands.keys()); f.hour = 14.0; Game.field = f; f.wind_dir = 260.0; f.wind_kt = 11.0; f.active = {"arr": ["27R"], "dep": ["27L"]}; Sim.aircraft = []; go(40)
	match mood:
		1: f.thunder = true; f.rain = 0.9; f.wind_kt = 21.0; f.gust_kt = 33.0; f.rvr_ft = 4200.0; go(500); f.start_burst(Vector2(1250, -700), 34.0); go(90)
		2: f.temp_c = -5.0; f.dew_c = -5.0; f.snow = 0.9; f.rvr_ft = 3600.0; go(1700); for i in 9: f.deice(100 + i)
		3: f.rvr_ft = 800.0; f.vis_sm = 0.2; f.ceiling_ft = 100.0; go(60)
		4:
			f.rain = 0.7; f.temp_c = 4.0
			for x in ["loc_27R_1", "gp_27L_2", "reg_taxi/A", "wind_27L", "rvr_09L/27R_2", "pump_A", "feed_south", "truck_1", "belt_2", "bridge_12", "drain_09R/27L_1", "radar", "smr", "reg_stopbars/B"]: f.break_part(x)
			f.drop_debris(N, 0.62); f.debris[N].known = true; f.start_drone(Vector2(-900, -560)); f.call_fire(1); go(700)
	if c != null: c.fresh(); look()

func lander(rw: String, nm: float) -> void:
	var a := Aircraft.new(); a.id = 900 + Sim.aircraft.size(); a.callsign = "MBA%d" % a.id; a.is_arrival = true; a.phase = Aircraft.Phase.FINAL; a.on_ground = false; a.gs = 140.0; a.approach_runway = rw; a.pos = Airport.RWY[rw].thr + Vector3(nm * 1852.0, nm * 97.0, 0); Sim.aircraft.append(a)

func _fits(where: String) -> void:
	for b in c.find_children("*", "BaseButton", true, false):
		if not b.is_visible_in_tree() or not "fs" in b and not "text" in b: continue
		var r := Rect2(b.global_position, b.size); if not Rect2(-1, -1, c.size.x + 2, c.size.y + 2).encloses(r) and not _scrolled(b): bad.append("%s: button '%s' sticks out: %s" % [where, b.text, r])
		if b.size.y < 33.5 or b.size.x < 33.5: bad.append("%s: button '%s' is small: %s" % [where, b.text, b.size])
func _scrolled(b: Node) -> bool:
	var p := b.get_parent()
	while p != null:
		if p is PanelCommon.Scroller: return true
		p = p.get_parent()
	return false

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var old := Sim.aircraft
	c = PanelScreen.make_content("airport"); tree.root.add_child(c); c.size = Vector2(1600, 1000); await tree.process_frame; await tree.process_frame
	Game.field = null; look()                                                              # before the first shift
	for m in 5:
		fresh(m)
		for p in ["Teams", "Stands", "Fog", "Journal"]: c.open_page(p); look(); await tree.process_frame; c.queue_redraw(); for q in c.find_children("*", "Control", true, false): q.queue_redraw()
		await tree.process_frame; for p in ["Teams", "Stands", "Fog"]: c.open_page(p); look(); _fits("mood %d, %s" % [m, p])
	_gap(); _teams(); _attention(); await _map(); _fog(); await _line(); _strip(); _cost()
	Game.field = null; look(); c.free(); Sim.aircraft = old; return bad

func _gap() -> void:
	fresh(); lander("27R", 9.0); var l: Object = c.lanes[N]; look(); eq(l.state, "", "quiet"); eq(l.yes.text, "Inspect it", "a quiet runway can be inspected"); press(l.yes); eq(f.jobs.size(), 1, "one press sends Ops 1"); eq(l.state, "comes", "they are on their way"); ok(not l.yes.visible and l.no.visible, "only turning back is offered")
	go(80); Sim.aircraft.clear(); lander("27R", 15.0); look(); eq(l.state, "asks", "they ask"); eq(l.yes.text, "Let them on", "the large answer"); ok(l.g.left > 200.0 and not l.g.next.is_empty(), "the next landing is known: %s" % l.g.left); ok(l.g.verdict in ["fits", "part"], "long gap: " + l.g.verdict)
	press(l.no); ok(Hotline.main().held.has(f.jobs[0].id), "not yet: they wait"); eq(l.no.text, "They wait", "and the button shows it"); Sim.aircraft.clear(); lander("27R", 2.0); look(); eq(l.g.verdict, "no", "a landing in a minute: " + l.g.words); Sim.aircraft.clear(); look()
	press(l.yes); go(2); eq(f.jobs[0].state, "working", "let on"); look(); eq(l.state, "works", "they work"); eq(l.yes.text, "Call them off", "and can be called off"); lander("27R", 5.0); look(); ok(l.g.call_off > 0.0, "with time left for it"); press(l.yes); ok(f.jobs.is_empty() or f.jobs[0].state == "leaving", "called off"); go(120); look(); eq(l.state, "", "quiet again")
	f.snow = 0.9; f.temp_c = -5.0; go(1200); look(); eq(l.yes.text, "Clear snow", "snow lies there: the button offers the plough"); press(l.yes); ok(f.jobs.any(func(j): return j.kind == "plough" and j.pair == N), "and sends it"); f.snow = 0.0

func _teams() -> void:
	fresh(); c.open_page("Teams"); var t: Object = c.pages.Teams; t.pick(S); eq(c.map.selected, S, "picking a runway marks it on the map")
	for k in t.btn:
		if k == "repair": continue
		fresh(); t.pick(S)
		if k == "drain": press(t.btn[k]); eq(f.jobs.size(), 0, "no drain is blocked: nobody drives out"); f.break_part("drain_%s_1" % S); look()
		press(t.btn[k]); ok(f.jobs.any(func(j): return j.kind == k and j.pair == S), "button %s orders it on the south runway" % k); look(); ok(t.btn[k].on, "%s is marked" % k)
		var team: String = AirportField.JOBS[k][1]; ok(t.off[team].visible, "%s can be called back" % team); press(t.off[team]); ok(f.jobs.is_empty() or f.jobs[0].state == "leaving", "and turns round"); go(200)
	fresh(); press(t.btn.repair); eq(f.jobs.size(), 0, "nothing to repair"); f.break_part("pump_A"); look(); press(t.btn.repair); ok(f.jobs.any(func(j): return j.kind == "repair" and j.target == "pump_A"), "repair takes the broken pump")

func _attention() -> void:
	var seen := {}
	for m in [1, 2, 3, 4]:
		fresh(m); c.list.update(); ok(not c.list.items.is_empty(), "mood %d has something to say" % m)
		for i in mini(c.list.items.size(), 30):
			fresh(m); c.list.update(); if i >= c.list.items.size(): continue
			var a: Dictionary = c.list.items[i]; ok(a.text.length() < 95, "short: " + a.text); if not a.step.has("label"): ok(a.step.has("note"), "%s: a button or a note" % a.id); continue
			var key: String = a.id + a.step.label; if seen.has(key): continue
			seen[key] = true; var before := _state(); press(c.list.rows[i].b); ok(_state() != before or a.step.has("tab"), "'%s' on '%s' does something" % [a.step.label, a.text])
	print("  %d different things to do in the attention list" % seen.size())
	fresh(4); press(c.list.all); ok(f.alarms.values().all(func(a): return a.ack), "seen all"); 

func _state() -> String: return var_to_str([f.jobs, f.ils, f.low_vis, f.grid, f.fuel_stop, f.trucks.map(func(t): return t.state), f.stands, f.alarms.keys().map(func(k): return f.alarms[k].ack)])

func _map() -> void:
	var seen := {}; fresh(4); f.start_drone(Vector2(-900, -560)); f.flocks = [{"id": 777, "pos": Vector2(200, -800), "n": 20, "kind": "gulls", "away": false, "t": 0.0, "v": Vector2(1, 0)}]; lander("27R", 6.0); f.order_job("inspect", S); go(75); look(); await _draws()
	var all: Array = c.map._hits_l + c.map._hits_c
	for h in all:
		if seen.has(h.kind) and h.kind != "third" and h.kind != "stand": continue
		ok(Rect2(-8, -8, 1616, 496).encloses(h.r), "%s %s lies on the map: %s" % [h.kind, h.id, h.r]); var e := InputEventMouseButton.new(); e.button_index = 1; e.pressed = true; e.position = h.r.get_center(); var hit: Dictionary = c.map.hit(e.position); c.map._gui_input(e)
		if hit.kind != h.kind: continue
		seen[h.kind] = true; ok(c.map.card.visible, "a card for %s %s" % [h.kind, h.id]); ok(Rect2(0, 0, 1600, 480).encloses(Rect2(c.map.card.position, c.map.card.size)), "the card of %s stays on the map: %s" % [h.kind, Rect2(c.map.card.position, c.map.card.size)])
		if c.map.card.info.has("run") and not seen.has("run " + h.kind):
			var before := _state(); seen["run " + h.kind] = true; c.map.card.btn.pressed.emit(); ok(_state() != before, "the button of the %s card does something" % h.kind); ok(not c.map.card.visible, "and closes the card")
	for k in ["third", "rvr", "ils", "wind", "stand", "fire", "fuel", "power", "team", "birds", "drone", "debris"]: ok(seen.has(k) or k == "rvr", "%s can be tapped" % k)
	fresh(3); look(); await _draws(); ok(c.map._hits_c.any(func(h): return h.kind == "rvr"), "in fog the visibility of each third is shown")
	for t in ["ops", "winter", "electric"]: for k in AirportCommon.TEAM_JOBS[t]: for p in AirportField.PAIRS: # teams stay on the map wherever they are
		fresh(); if k == "repair": f.break_part("loc_27R_1")
		f.order_job(k, "" if k == "repair" else p, "loc_27R_1" if k == "repair" else ""); var steps := 0; var last := Vector2.INF
		while not f.jobs.is_empty() and steps < 900:
			steps += 1; f.step(1.0); if f.jobs.is_empty(): break
			if f.jobs[0].state == "asks": f.permit(f.jobs[0].id)
			var q: Vector2 = c.map.w(AirportMap.team_at(f, f.jobs[0])); ok(Rect2(0, 0, 1600, 480).has_point(q), "%s stays on the map: %s" % [k, q]); if last != Vector2.INF and q.distance_to(last) > 60.0: bad.append("%s %s jumps %d px (%s)" % [k, p, q.distance_to(last), f.jobs[0].state]); 
			last = q

func _draws() -> void: c.map._cond.queue_redraw(); c.map._live.queue_redraw(); await tree.process_frame; await tree.process_frame

func _fog() -> void:
	fresh(3); c.open_page("Fog"); look(); var p: Object = c.pages.Fog; eq(p.end, "27R", "the end in use"); var turns := 0
	while turns < 12:
		turns += 1; var i := -1
		for k in p.items.size(): if p.items[k].label != "" and p.bs[k].visible: i = k; break
		if i < 0: break
		press(p.bs[i]); go(60); look()
	ok(f.approach("27R").kind == "CAT III", "working down the checklist makes the runway ready: %s after %d presses" % [f.approach("27R"), turns]); ok(f.usable("27R").ok, "and landings go on")

func _line() -> void:
	fresh(); var l := PanelScreen.make_content("airport_line"); tree.root.add_child(l); l.size = Vector2(800, 600); await tree.process_frame; l.tick(0.1); ok(not l._b[0].visible, "nobody calls"); f.order_job("inspect", N); go(80); l.tick(0.1); ok(l._b[0].visible and l._b[0].text.contains("Ops"), "Ops calls: " + l._b[0].text); c.tick(0.5); ok(c._phone.visible, "the airfield screen says so too")
	l._b[0].pressed.emit(); ok(Hotline.main().up, "answered"); l.tick(0.1); eq(l._b[0].text, "Yes, enter now", "the first answer"); l._b[0].pressed.emit(); eq(f.jobs[0].state, "working", "they enter"); l._up.pressed.emit(); ok(not Hotline.main().up, "hung up"); l.queue_redraw(); await tree.process_frame; l.free()

func _strip() -> void:
	fresh(1); f.active.arr = ["27R"]; var s := AirportStrip.new(); s.size = Vector2(1000, 52); tree.root.add_child(s); s.update(); ok(s.visible, "the strip shows"); eq(s._d.runways.size(), 2, "both runways in use"); eq(s._d.runways[0].codes, f.told_codes("27R"), "the codes crews are told")
	fresh(4); s.update(); ok(s._d.warn != "", "the worst thing first: " + s._d.warn); f.break_part("wind_27L"); go(1); var d := AirportStrip.read(f, ["27L"]); ok(d.runways[0].stuck and d.runways[0].sensor != "27L", "a stuck sensor is replaced by a good one: %s" % d.runways[0]); Game.field = null; s.update(); ok(not s.visible, "no airfield, no strip"); s.free()

func _cost() -> void:
	fresh(4); for i in 4: lander("27R", 4.0 + i * 5.0)
	var t := Time.get_ticks_usec(); for i in 40: c.tick(0.12)
	var ms := (Time.get_ticks_usec() - t) / 40000.0; print("  one refresh of the airfield screen: %.2f ms of script here, 8 a second = %.3f ms a frame at 110" % [ms, ms * 8.0 / 110.0]); ok(ms < 12.0, "cheap: %.2f ms" % ms)
